"""Unit tests for the demo service, including the reliability knobs."""
import pytest


@pytest.fixture()
def client():
    import app as app_module

    app_module.app.config.update(TESTING=True)
    with app_module.app.test_client() as c:
        yield c


def test_index(client):
    resp = client.get("/")
    assert resp.status_code == 200
    body = resp.get_json()
    assert body["service"] == "sre-progressive-delivery"
    assert "version" in body


def test_health(client):
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.get_json()["status"] == "ok"


def test_ready(client):
    resp = client.get("/ready")
    assert resp.status_code == 200
    assert resp.get_json()["status"] == "ready"


def test_work_ok_by_default(client):
    resp = client.get("/work")
    assert resp.status_code == 200
    assert resp.get_json()["result"] == "ok"


def test_metrics_endpoint(client):
    resp = client.get("/metrics")
    assert resp.status_code == 200
    # RED metric names are present in the exposition output.
    assert b"app_http_requests_total" in resp.data
    assert b"app_http_request_duration_seconds" in resp.data


def test_create_and_list_tasks(client):
    create = client.post("/api/tasks", json={"title": "ship a canary"})
    assert create.status_code == 201
    task = create.get_json()
    assert task["title"] == "ship a canary"
    assert task["done"] is False

    listing = client.get("/api/tasks")
    body = listing.get_json()
    assert body["count"] >= 1
    assert any(t["title"] == "ship a canary" for t in body["tasks"])


def test_create_task_validation(client):
    resp = client.post("/api/tasks", json={"title": "   "})
    assert resp.status_code == 400
    assert "error" in resp.get_json()


def test_error_rate_knob(client, monkeypatch):
    """With ERROR_RATE forced to 1.0 every /work call must fail with 500.

    We patch the module-level ERROR_RATE directly rather than reloading the
    module: reloading would re-register the Prometheus metrics in the global
    registry and raise a 'Duplicated timeseries' error. Patching the already
    imported value is both correct and closer to how the knob behaves at runtime.
    """
    import app as app_module

    monkeypatch.setattr(app_module, "ERROR_RATE", 1.0)
    for _ in range(5):
        resp = client.get("/work")
        assert resp.status_code == 500
        assert resp.get_json()["error"] == "simulated failure"


def test_work_latency_knob(client, monkeypatch):
    """EXTRA_LATENCY_MS should measurably slow down /work."""
    import time

    import app as app_module

    monkeypatch.setattr(app_module, "EXTRA_LATENCY_MS", 100)
    start = time.time()
    resp = client.get("/work")
    elapsed = time.time() - start
    assert resp.status_code == 200
    assert elapsed >= 0.1  # at least the injected 100ms
