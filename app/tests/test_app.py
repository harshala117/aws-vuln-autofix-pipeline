from app import app

def test_health():
    resp = app.test_client().get("/health")
    assert resp.status_code == 200
    assert resp.get_json() == {"status": "ok"}

def test_version(monkeypatch):
    monkeypatch.setenv("APP_VERSION", "abc123")
    resp = app.test_client().get("/version")
    assert resp.get_json() == {"version": "abc123"}