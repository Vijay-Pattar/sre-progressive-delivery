"""
SRE Progressive Delivery — demo service.

This is intentionally a *small* app. Its job is to be a realistic target for a
progressive-delivery platform: it exposes the RED metrics (Rate, Errors,
Duration) that Prometheus scrapes and that Argo Rollouts analyses to decide
whether a canary is healthy enough to promote — or must be rolled back.

Two "reliability knobs" (set via environment variables) let us simulate a
healthy release vs. a bad one, so we can *prove* automatic rollback:

    APP_VERSION   e.g. "1.0.0" / "2.0.0"  — shown in responses & metric labels
    ERROR_RATE    0.0 .. 1.0              — fraction of requests that return 500
    EXTRA_LATENCY_MS  integer            — artificial latency added to /work

A "good" v2 sets ERROR_RATE=0 and low latency; a "bad" v2 sets ERROR_RATE=0.4
(40% of requests fail). The platform sees the error spike and reverts — no human.

Endpoints:
    GET /            -> service info (version, uptime)
    GET /health      -> liveness probe (is the process alive?)
    GET /ready       -> readiness probe (should it receive traffic?)
    GET /work        -> simulated unit of work (this is what load + canary hit)
    GET /api/tasks   -> list in-memory tasks
    POST /api/tasks  -> create a task {"title": "..."}
    GET /metrics     -> Prometheus exposition (RED metrics)
"""
from __future__ import annotations

import os
import random
import time
from threading import Lock

from flask import Flask, jsonify, request
from prometheus_client import (
    CONTENT_TYPE_LATEST,
    Counter,
    Gauge,
    Histogram,
    generate_latest,
)

# ---------------------------------------------------------------------------
# Configuration (the "reliability knobs")
# ---------------------------------------------------------------------------
APP_VERSION = os.getenv("APP_VERSION", "1.0.0")

# Fraction of requests to /work that should fail with HTTP 500. A "bad" build
# sets this high so the canary analysis detects an error-rate breach.
ERROR_RATE = float(os.getenv("ERROR_RATE", "0.0"))

# Extra artificial latency (milliseconds) added to /work — used to simulate a
# slow release that breaches a p95-latency SLO.
EXTRA_LATENCY_MS = int(os.getenv("EXTRA_LATENCY_MS", "0"))

START_TIME = time.time()

app = Flask(__name__)

# ---------------------------------------------------------------------------
# Prometheus metrics — the RED method
#   R ate     -> app_http_requests_total (a Counter; rate() gives req/s)
#   E rrors   -> same counter, filtered by http_status=~"5.."
#   D uration -> app_http_request_duration_seconds (a Histogram; p95 via quantile)
#
# Every series is labelled with `version` so the canary (new version) and the
# stable (old version) can be compared side-by-side in a single query.
# ---------------------------------------------------------------------------
REQUEST_COUNT = Counter(
    "app_http_requests_total",
    "Total HTTP requests",
    ["method", "endpoint", "http_status", "version"],
)
REQUEST_LATENCY = Histogram(
    "app_http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["endpoint", "version"],
    # Buckets tuned around a sub-second SLO so histogram_quantile is meaningful.
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)
BUILD_INFO = Gauge(
    "app_build_info",
    "Build/version info (value is always 1; read the label)",
    ["version"],
)
BUILD_INFO.labels(version=APP_VERSION).set(1)

# ---------------------------------------------------------------------------
# OpenTelemetry tracing (optional).
#
# Metrics (above) tell you *that* something is slow/failing across many
# requests. Traces tell you *where* time went WITHIN a single request. This is
# the difference between the "metrics" and "traces" pillars of observability.
#
# Tracing only activates when OTEL_EXPORTER_OTLP_ENDPOINT is set (i.e. in the
# cluster, where the OpenTelemetry Collector runs). With no endpoint this whole
# block is skipped, so local dev and unit tests stay fast and dependency-free.
# ---------------------------------------------------------------------------
def _init_tracing(flask_app) -> None:
    endpoint = os.getenv("OTEL_EXPORTER_OTLP_ENDPOINT")
    if not endpoint:
        return  # tracing disabled — nothing to do
    try:
        from opentelemetry import trace
        from opentelemetry.exporter.otlp.proto.grpc.trace_exporter import (
            OTLPSpanExporter,
        )
        from opentelemetry.instrumentation.flask import FlaskInstrumentor
        from opentelemetry.sdk.resources import Resource
        from opentelemetry.sdk.trace import TracerProvider
        from opentelemetry.sdk.trace.export import BatchSpanProcessor

        resource = Resource.create(
            {"service.name": "sre-demo-app", "service.version": APP_VERSION}
        )
        provider = TracerProvider(resource=resource)
        provider.add_span_processor(
            BatchSpanProcessor(OTLPSpanExporter(endpoint=endpoint, insecure=True))
        )
        trace.set_tracer_provider(provider)
        # Auto-instrument Flask: every request becomes a span automatically.
        FlaskInstrumentor().instrument_app(flask_app)
    except Exception as exc:  # pragma: no cover - never let tracing break the app
        # Observability must never take down the service it observes.
        flask_app.logger.warning("tracing disabled: %s", exc)


_init_tracing(app)

# ---------------------------------------------------------------------------
# Tiny in-memory "database" (thread-safe). No external storage on purpose.
# ---------------------------------------------------------------------------
_tasks: list[dict] = []
_tasks_lock = Lock()
_next_id = 1


@app.before_request
def _start_timer() -> None:
    request._start_time = time.time()  # type: ignore[attr-defined]


@app.after_request
def _record_metrics(response):
    endpoint = request.endpoint or "unknown"
    latency = time.time() - getattr(request, "_start_time", time.time())
    REQUEST_LATENCY.labels(endpoint=endpoint, version=APP_VERSION).observe(latency)
    REQUEST_COUNT.labels(
        method=request.method,
        endpoint=endpoint,
        http_status=response.status_code,
        version=APP_VERSION,
    ).inc()
    return response


@app.route("/")
def index():
    return jsonify(
        service="sre-progressive-delivery",
        version=APP_VERSION,
        uptime_seconds=round(time.time() - START_TIME, 2),
        error_rate=ERROR_RATE,
        extra_latency_ms=EXTRA_LATENCY_MS,
    )


@app.route("/health")
def health():
    """Liveness probe — is the process up? Kept dead-simple on purpose: a
    liveness probe should test 'is the process wedged', not 'is my dependency
    healthy' (that belongs in readiness)."""
    return jsonify(status="ok"), 200


@app.route("/ready")
def ready():
    """Readiness probe — should this pod receive traffic right now?"""
    return jsonify(status="ready"), 200


@app.route("/work")
def work():
    """A simulated unit of business work.

    This is the endpoint the load generator and the canary analysis focus on,
    because it's where we inject failures/latency:

      * EXTRA_LATENCY_MS  -> sleeps, inflating the latency histogram (p95 SLO).
      * ERROR_RATE        -> randomly returns 500 (error-rate SLO).

    A healthy build leaves both at their defaults and returns 200 quickly.
    """
    # Baseline work: a small, always-present processing cost (~5-15ms).
    time.sleep(random.uniform(0.005, 0.015))  # nosec B311 - not security-sensitive

    # Optional injected latency to simulate a slow release.
    if EXTRA_LATENCY_MS > 0:
        time.sleep(EXTRA_LATENCY_MS / 1000.0)

    # Optional injected failures to simulate a broken release.
    # random.random() is fine here: this is a load/latency simulation, not crypto.
    if ERROR_RATE > 0 and random.random() < ERROR_RATE:  # nosec B311
        return jsonify(error="simulated failure", version=APP_VERSION), 500

    return jsonify(result="ok", version=APP_VERSION), 200


@app.route("/api/tasks", methods=["GET"])
def list_tasks():
    with _tasks_lock:
        return jsonify(tasks=list(_tasks), count=len(_tasks))


@app.route("/api/tasks", methods=["POST"])
def create_task():
    global _next_id
    payload = request.get_json(silent=True) or {}
    title = (payload.get("title") or "").strip()
    if not title:
        return jsonify(error="'title' is required"), 400

    with _tasks_lock:
        task = {"id": _next_id, "title": title, "done": False}
        _tasks.append(task)
        _next_id += 1
    return jsonify(task), 201


@app.route("/metrics")
def metrics():
    return generate_latest(), 200, {"Content-Type": CONTENT_TYPE_LATEST}


if __name__ == "__main__":  # pragma: no cover
    port = int(os.getenv("PORT", "8000"))
    # Binding to all interfaces is required so the service is reachable from
    # outside its container/pod. Access is controlled at the network/ingress
    # layer. nosec B104
    app.run(host="0.0.0.0", port=port)  # nosec B104
