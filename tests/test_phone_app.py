"""The phone app's server side: /api/boot (the start-up data as JSON) and the app's own files at /app/."""
import pytest

from seo.accounts import service
from seo.web import create_app

PASSWORD = "correct horse battery"


@pytest.fixture
def screens(tmp_path):
    (tmp_path / "index.html").write_text("<html>web app</html>")
    (tmp_path / "login.html").write_text("<html>login</html>")
    app_dir = tmp_path / "app"
    app_dir.mkdir()
    (app_dir / "index.html").write_text("<html>phone app</html>")
    (app_dir / "main.dart.js").write_text("console.log('app')")
    return tmp_path


@pytest.fixture
def app(engine, screens):
    return create_app(engine=engine, secret_key="test-secret-key", screens_dir=screens)


def _signed_in(app, engine):
    service.create_user(engine, "boss@example.com", "Boss", "admin", password=PASSWORD, must_change=False)
    client = app.test_client()
    reply = client.post("/api/auth/login", json={"email": "boss@example.com", "password": PASSWORD})
    assert reply.status_code == 200
    return client, reply.get_json()["csrf"]


def test_boot_is_closed_without_a_session(app):
    reply = app.test_client().get("/api/boot")
    assert reply.status_code == 401 and reply.get_json()["signed_out"] is True


def test_boot_answers_what_boot_js_has_plus_the_token(app, engine):
    client, csrf = _signed_in(app, engine)
    data = client.get("/api/boot").get_json()
    for key in ("served", "today", "sites", "search_through", "team", "admins", "assignees", "user", "every_site", "summaries_on"):
        assert key in data, key
    assert data["csrf"] == csrf
    assert data["user"]["email"] == "boss@example.com" and data["user"]["access"] is None
    # The web app's /boot.js carries the same data.
    script = client.get("/boot.js").get_data(as_text=True)
    assert script.startswith("window.BOOT = ") and '"boss@example.com"' in script


def test_the_app_files_open_without_signing_in(app):
    client = app.test_client()
    assert client.get("/app").status_code == 302
    page = client.get("/app/")
    assert page.status_code == 200 and b"phone app" in page.data
    assert b"console.log" in client.get("/app/main.dart.js").data


def test_a_packed_twin_is_sent_as_is_to_a_browser_that_takes_gzip(app, screens):
    import gzip
    (screens / "app" / "main.dart.js.gz").write_bytes(gzip.compress(b"console.log('app')"))
    client = app.test_client()
    packed = client.get("/app/main.dart.js", headers={"Accept-Encoding": "gzip, br"})
    assert packed.headers["Content-Encoding"] == "gzip" and packed.mimetype == "text/javascript"
    assert gzip.decompress(packed.data) == b"console.log('app')"
    plain = client.get("/app/main.dart.js")
    assert "Content-Encoding" not in plain.headers and b"console.log" in plain.data


def test_a_screen_address_inside_the_app_opens_the_app(app):
    page = app.test_client().get("/app/keywords")
    assert page.status_code == 200 and b"phone app" in page.data


def test_the_web_app_still_needs_signing_in(app):
    assert app.test_client().get("/").status_code == 302


def test_the_android_download_needs_signing_in(app):
    reply = app.test_client().get("/app/download/seo-cc.apk")
    assert reply.status_code == 302
