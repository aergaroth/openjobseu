import threading

import pytest
from fastapi.testclient import TestClient

import app.main as main

# Any non-exempt path: 404 means the request got past the readiness gate.
GATED_PATH = "/no-such-route"


@pytest.fixture
def bootstrap_release(monkeypatch):
    """Replace DB bootstrap with one that blocks until the returned event is set."""
    release = threading.Event()
    monkeypatch.setattr(main, "_run_db_bootstrap_once", lambda: release.wait(timeout=10))
    yield release
    release.set()


def test_request_during_cold_start_is_held_until_ready(bootstrap_release):
    with TestClient(main.app) as client:
        timer = threading.Timer(0.2, bootstrap_release.set)
        timer.start()
        try:
            resp = client.get(GATED_PATH)
        finally:
            timer.cancel()

    assert resp.status_code == 404


def test_request_gets_503_when_bootstrap_exceeds_wait_timeout(bootstrap_release, monkeypatch):
    monkeypatch.setattr(main, "READINESS_WAIT_TIMEOUT_SECONDS", 0.05)

    with TestClient(main.app) as client:
        resp = client.get(GATED_PATH)
        # The timeout must not cancel bootstrap: once it finishes, requests pass.
        bootstrap_release.set()
        monkeypatch.setattr(main, "READINESS_WAIT_TIMEOUT_SECONDS", 5.0)
        later = client.get(GATED_PATH)

    assert resp.status_code == 503
    assert resp.json() == {"ready": False, "detail": "service_initializing"}
    assert later.status_code == 404
