# syntax=docker/dockerfile:1
#
# Multi-stage, rootless runtime image.
#   Stage 1 (builder): install deps into an isolated virtualenv.
#   Stage 2 (runtime): copy only the venv + app code, run as non-root.
#
# Security posture (matches the Kubernetes securityContext):
#   - non-root user (uid 10001)
#   - no pip cache / no build tools in the final image
#   - designed to run with a read-only root filesystem (gunicorn writes to /tmp)

# ---------- Stage 1: builder ----------
FROM python:3.12-slim AS builder

ENV PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1

WORKDIR /build
RUN python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"

COPY app/requirements.txt .
RUN pip install -r requirements.txt

# ---------- Stage 2: runtime ----------
FROM python:3.12-slim AS runtime

# APP_VERSION is baked in at build time so each image knows its own version.
# We build three tags from this one Dockerfile: v1, v2-good, v2-bad — the
# behavioural difference (error rate / latency) is injected at *runtime* via
# env vars in the Kubernetes manifests, not baked into the image.
ARG APP_VERSION=1.0.0

RUN useradd --create-home --uid 10001 appuser

ENV PATH="/opt/venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 \
    PYTHONDONTWRITEBYTECODE=1 \
    PORT=8000 \
    APP_VERSION=${APP_VERSION}

WORKDIR /app
COPY --from=builder /opt/venv /opt/venv
COPY app/ /app/

USER appuser
EXPOSE 8000

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD python -c "import urllib.request,sys; sys.exit(0) if urllib.request.urlopen('http://localhost:8000/health').status==200 else sys.exit(1)"

# Gunicorn = production-style WSGI server (vs Flask's dev server).
CMD ["gunicorn", "--bind", "0.0.0.0:8000", "--workers", "2", "--threads", "4", "--access-logfile", "-", "app:app"]
