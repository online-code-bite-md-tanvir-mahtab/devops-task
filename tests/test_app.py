from fastapi.testclient import TestClient

from app.main import app

client = TestClient(app)


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    body = response.json()
    assert body["message"] == "Hello from DevOps Task!"
    assert body["status"] == "running"
    assert body["version"]


def test_health():
    assert client.get("/health").json() == {"status": "ok"}


def test_metrics():
    client.get("/health")
    text = client.get("/metrics").text
    assert "http_requests_total" in text
    assert "http_errors_total" in text
    assert "http_request_duration_seconds_bucket" in text


def test_unknown_path_uses_bounded_label():
    assert client.get("/nope").status_code == 404
    assert 'path="unmatched"' in client.get("/metrics").text
