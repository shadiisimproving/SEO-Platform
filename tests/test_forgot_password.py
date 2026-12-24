"""A forgotten password: the emailed link, and that nobody else can use it, guess it, or learn who has an account."""
import re
import threading

import pytest
from sqlalchemy import text

from seo.accounts import service
from seo.accounts.__main__ import main as command
from seo.core import mail
from seo.core.errors import Refused
from seo.web import create_app

OLD, NEW = "correct horse battery", "a brand new password"


@pytest.fixture
def world(engine, monkeypatch):
    monkeypatch.setenv("APP_URL", "https://app.example")
    monkeypatch.setattr(mail, "ready", lambda: True)
    app = create_app(engine=engine, secret_key="test-secret-key")
    app.sent = []
    monkeypatch.setattr(mail, "send", lambda *a: app.sent.append(a))
    service.create_user(engine, "boss", "Boss", "admin", password=OLD, must_change=False)
    app.uid = service.list_users(engine)[0]["id"]
    return app


def ask(app, who, **more):
    reply = app.test_client().post("/api/auth/forgot", json={"email": who}, **more)
    for thread in threading.enumerate():
        if thread.name == "forgot-password":
            thread.join(10)
    return reply


def token_of(app):
    return re.search(r"https://app\.example/login#reset=([\w-]+)", app.sent[-1][2]).group(1)


def sign_in(app, who, password):
    client = app.test_client()
    reply = client.post("/api/auth/login", json={"email": who, "password": password})
    return client, reply


def use(app, token, new=NEW):
    client = app.test_client()
    return client, client.post("/api/auth/reset", json={"token": token, "new": new})


def test_the_link_goes_to_the_recovery_email_and_sets_a_new_password_once(world, engine):
    service.set_recovery_email(engine, world.uid, "Me@Example.com", OLD)
    old_session, _ = sign_in(world, "boss", OLD)
    assert ask(world, "BOSS ").status_code == 200
    assert world.sent[0][0] == "me@example.com"
    token = token_of(world)
    with engine.connect() as conn:  # the database holds a fingerprint only
        assert token not in str(conn.execute(text("SELECT * FROM password_resets")).all())
    assert use(world, token, "short")[1].status_code == 400  # and the link still works
    client, reply = use(world, token)
    assert reply.status_code == 200 and client.get("/api/links/sites").status_code == 200
    assert old_session.get("/api/links/sites").status_code == 401
    assert sign_in(world, "boss", OLD)[1].status_code == 401 and sign_in(world, "boss", NEW)[1].status_code == 200
    again = use(world, token, "yet another password")[1]
    assert again.status_code == 400 and again.get_json()["error"] == service.BAD_LINK


def test_the_answer_never_says_whether_the_account_exists(world, engine):
    known, unknown = ask(world, "boss"), ask(world, "nobody@example.com")
    assert known.status_code == unknown.status_code == 200 and known.get_json() == unknown.get_json()
    assert world.sent == []  # a username with no recovery email has nowhere to send to


def test_an_email_sign_in_needs_no_recovery_email_and_a_recovery_email_can_be_typed(world, engine):
    service.create_user(engine, "ana@example.com", "Ana", password=OLD)
    ask(world, "ana@example.com")
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    ask(world, "me@example.com")
    assert [m[0] for m in world.sent] == ["ana@example.com", "me@example.com"]


def test_an_expired_or_made_up_link_is_refused(world, engine):
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    ask(world, "boss")
    with engine.begin() as conn:
        conn.execute(text("UPDATE password_resets SET expires_at = UTC_TIMESTAMP(3) - INTERVAL 1 SECOND"))
    for token in (token_of(world), "made-up", "", None, 5):
        assert use(world, token)[1].status_code == 400
    assert sign_in(world, "boss", OLD)[1].status_code == 200


def test_emails_are_limited_and_a_disabled_account_gets_none(world, engine):
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    for _ in range(service.MAX_RESETS_PER_ACCOUNT + 2):
        assert ask(world, "boss").status_code == 200
    assert len(world.sent) == service.MAX_RESETS_PER_ACCOUNT
    ana, _ = service.create_user(engine, "ana@example.com", "Ana")
    ask(world, "ana@example.com")
    token = token_of(world)
    service.update_user(engine, ana["id"], {"disabled": True})
    count = len(world.sent)
    ask(world, "ana@example.com")
    assert len(world.sent) == count and use(world, token)[1].status_code == 400


def test_changing_the_password_or_the_address_kills_links_already_sent(world, engine):
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    ask(world, "boss")
    service.set_recovery_email(engine, world.uid, "other@example.com", OLD)
    assert use(world, token_of(world))[1].status_code == 400
    ask(world, "boss")
    service.change_password(engine, world.uid, OLD, "changed in the app")
    assert use(world, token_of(world))[1].status_code == 400


def test_a_reset_opens_a_locked_account(world, engine):
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    for _ in range(service.MAX_FAILURES):
        sign_in(world, "boss", "nope")
    assert sign_in(world, "boss", OLD)[1].status_code == 401
    ask(world, "boss")
    use(world, token_of(world))
    assert sign_in(world, "boss", NEW)[1].status_code == 200


def test_the_recovery_email_needs_the_password_and_the_team_list_hides_it(world, engine):
    client, reply = sign_in(world, "boss", OLD)
    csrf = {"X-CSRF-Token": reply.get_json()["csrf"]}
    url = "/api/auth/recovery-email"
    assert client.post(url, json={"email": "me@example.com", "current": OLD}).status_code == 403  # no CSRF token
    assert client.post(url, json={"email": "me@example.com", "current": "nope"}, headers=csrf).status_code == 400
    assert client.post(url, json={"email": "not an address", "current": OLD}, headers=csrf).status_code == 400
    assert client.post(url, json={"email": "me@example.com", "current": OLD}, headers=csrf).get_json()["user"]["recovery_email"] == "me@example.com"
    assert "me@example.com" not in client.get("/api/team").get_data(as_text=True)


def test_the_servers_command_sets_the_address(world, engine, monkeypatch, capsys):
    monkeypatch.setattr("seo.accounts.__main__.make_engine", lambda: engine)
    assert command(["recovery-email", "--username", "boss", "--to", "me@example.com"]) == 0
    assert command(["recovery-email", "--username", "nobody", "--to", "me@example.com"]) == 1
    ask(world, "boss")
    assert world.sent[0][0] == "me@example.com"


def test_the_link_uses_the_apps_own_address_never_the_requests(world, engine):
    service.set_recovery_email(engine, world.uid, "me@example.com", OLD)
    ask(world, "boss", headers={"Host": "evil.example"})
    assert "evil" not in world.sent[0][2] and token_of(world)


def test_the_email_is_handed_to_the_servers_mail_program(monkeypatch, tmp_path):
    out = tmp_path / "mail"
    program = tmp_path / "sendmail"
    program.write_text(f'#!/bin/sh\necho "$@" > {out}\ncat >> {out}\n')
    program.chmod(0o755)
    monkeypatch.setenv("APP_URL", "https://app.example/")
    monkeypatch.setattr(mail, "SENDMAIL", str(program))
    assert mail.ready() is True
    mail.send("me@example.com", "Hello", "https://app.example/login#reset=abc")
    sent = out.read_text()
    assert sent.startswith("-t -i -f no-reply@app.example") and "To: me@example.com" in sent and "login#reset=abc" in sent
    with pytest.raises(ValueError):
        mail.send("me@example.com\nBcc: x@example.com", "Hello", "x")


def test_a_bad_address_is_refused(engine, world):
    with pytest.raises(Refused):
        service.set_recovery_email(engine, world.uid, "me@example.com\nBcc: x@y.z", OLD)
