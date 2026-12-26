from fastapi.testclient import TestClient

from main import APP_VERSION, app

client = TestClient(app)


def test_healthz():
    r = client.get("/healthz")
    assert r.status_code == 200
    assert r.json() == {"status": "ok"}


def test_version():
    r = client.get("/version")
    assert r.status_code == 200
    body = r.json()
    assert body["version"] == APP_VERSION
    assert "build_sha" in body