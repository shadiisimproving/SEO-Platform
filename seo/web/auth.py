"""Login on every page and API, CSRF tokens on every change, and the Team API.

The session is a signed cookie holding the account id and a session version kept in the database, so changing a
password or disabling someone ends their sessions at once. Everything is refused by default: a new blueprint is
protected without having to remember to be.
"""
from __future__ import annotations

import hmac
import secrets
import threading
from datetime import timedelta

from flask import Blueprint, current_app, g, jsonify, redirect, request, session

from seo.accounts import service
from seo.core import mail
from seo.core.errors import Forbidden, Refused

auth_api = Blueprint("auth_api", __name__, url_prefix="/api")
SAFE = {"GET", "HEAD", "OPTIONS"}
# The login page needs these before anyone has signed in. Nothing else is public.
PUBLIC_FILES = ("login.html", "login.js", "mockup.css", "look-clear.css", "purify.min.js")
PUBLIC_APIS = {"/api/auth/login", "/api/auth/forgot", "/api/auth/reset"}


def is_phone_app(path: str) -> bool:
    """The phone app's own files (/app/...). They hold no data and sign in through /api/auth/login, like the login page.
    The Android download is the one exception: only someone signed in gets the app file."""
    return (path == "/app" or path.startswith("/app/")) and not path.startswith("/app/download/")


def _engine():
    return current_app.config["ENGINE"]


def _body() -> dict:
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        raise Refused("Send a JSON object.")
    return body


def _start_session(user: dict, version: int) -> None:
    session.clear()  # a new session id's worth of state: nothing from before login carries over
    session.permanent = True
    session["uid"] = user["id"]
    session["sv"] = version
    session["csrf"] = secrets.token_urlsafe(24)


def install(app, secret_key: str, https: bool = False) -> None:
    app.secret_key = secret_key
    app.config.update(
        SESSION_COOKIE_NAME="seo_cc_session",
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=https,
        PERMANENT_SESSION_LIFETIME=timedelta(days=14),
    )
    app.register_blueprint(auth_api)

    @app.before_request
    def guard():
        path = request.path
        if path in PUBLIC_APIS or path == "/login" or path.lstrip("/") in PUBLIC_FILES or path.startswith("/fonts/") or is_phone_app(path):
            return None
        if path.startswith("/api/social/bot/") and request.blueprint == "social_api":
            return None  # the Social helpers sign in with their site's token, checked in seo.web.social_api's own before_request
        user = service.session_user(_engine(), session.get("uid"), session.get("sv"))
        if user is None:
            session.clear()
            if path.startswith("/api/"):
                return jsonify(error="Please sign in.", signed_out=True), 401
            return redirect("/login")  # from the root: a relative address loops on a nested path such as /a/b
        g.user = user
        if path.startswith("/api/") and request.method not in SAFE:
            sent = request.headers.get("X-CSRF-Token", "")
            if not hmac.compare_digest(sent, session.get("csrf", "")):
                return jsonify(error="Page out of date. Reload and try again."), 403
        if user["must_change_password"] and not path.startswith("/api/auth/"):
            if path.startswith("/api/"):
                return jsonify(error="Change your temporary password first.", must_change=True), 403
            return redirect("login?change=1")
        if path.startswith("/api/"):
            from seo.accounts.access import NoAccess, check
            try:
                check(_engine(), request)
            except NoAccess as refusal:
                return jsonify(error=str(refusal), no_access=True), 403
        return None

    @app.after_request
    def harden(response):
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("Referrer-Policy", "same-origin")
        return response


def require_admin() -> None:
    user = getattr(g, "user", None)
    # With login switched off for a test harness there is no account to check.
    if current_app.config.get("AUTH_ON") and (user is None or user["role"] != "admin"):
        raise Forbidden("Only an admin can do that.")


def current_name() -> str | None:
    user = getattr(g, "user", None)
    return user["name"] if user else None


@auth_api.post("/auth/login")
def login():
    body = _body()  # JSON only: a form on another site can't send this
    # The address the connection really came from. A forwarded header could be anything the sender likes.
    found = service.login(_engine(), body.get("email"), body.get("password"), request.remote_addr or "")
    if found is None:
        return jsonify(error=service.WRONG), 401
    user, version = found
    _start_session(user, version)
    return jsonify(user=user, csrf=session["csrf"])


MAIL_WORDS = {
    "en": ("Choose a new password", "Someone asked for a new password for your SEO Command Center account.\n\nChoose it here:\n{link}\n\n"
           "The link works once, for {minutes} minutes. If it wasn't you, ignore this email: your password stays the same.\n"),
    "fr": ("Choisissez un nouveau mot de passe", "Un nouveau mot de passe a été demandé pour votre compte SEO Command Center.\n\nChoisissez-le ici :\n{link}\n\n"
           "Le lien marche une seule fois, pendant {minutes} minutes. Si ce n'était pas vous, ignorez cet e-mail : votre mot de passe ne change pas.\n"),
}


@auth_api.post("/auth/forgot")
def forgot():
    """Emails a link, and answers the same at once whether or not the account exists: the work is done after the answer."""
    body = _body()
    app, who, source = current_app._get_current_object(), body.get("email"), request.remote_addr or ""
    subject, words = MAIL_WORDS["fr" if body.get("lang") == "fr" else "en"]

    def work():
        try:
            if not mail.ready():
                app.logger.error("Forgotten password: no APP_URL or no mail program, so no email was sent.")
                return
            found = service.forgot_password(app.config["ENGINE"], who, source)
            if found:
                # After the #, so the secret never reaches a server log or another site.
                mail.send(found[0], subject, words.format(link=f"{mail.app_url()}/login#reset={found[1]}", minutes=service.RESET_MINUTES))
        except Exception:
            app.logger.exception("Forgotten password: the email wasn't sent")

    threading.Thread(target=work, name="forgot-password").start()
    return jsonify(ok=True)


@auth_api.post("/auth/reset")
def use_reset():
    body = _body()
    user, version = service.use_reset(_engine(), body.get("token"), body.get("new"))
    _start_session(user, version)
    return jsonify(user=user, csrf=session["csrf"])


@auth_api.post("/auth/recovery-email")
def recovery_email():
    body = _body()
    service.set_recovery_email(_engine(), g.user["id"], body.get("email"), body.get("current"))
    return jsonify(user=service.get(_engine(), g.user["id"]))


@auth_api.post("/auth/logout")
def logout():
    user = getattr(g, "user", None)
    if user:
        service.end_sessions(_engine(), user["id"])
    session.clear()
    return jsonify(ok=True)


@auth_api.get("/auth/me")
def me():
    return jsonify(user=g.user, csrf=session.get("csrf"), team=service.team_names(_engine()))


@auth_api.get("/boot")
def boot():
    """/boot.js as JSON, for the phone app: sites, team, today, the user and their access, plus the change token."""
    from seo.web.boot import boot_data
    return jsonify(**boot_data(), csrf=session.get("csrf"))


@auth_api.post("/auth/password")
def change_password():
    body = _body()
    version = service.change_password(_engine(), g.user["id"], body.get("current"), body.get("new"))
    user = service.get(_engine(), g.user["id"])
    _start_session(user, version)
    return jsonify(user=user, csrf=session["csrf"])


@auth_api.get("/team")
def team():
    if g.get("user") and g.user["role"] != "admin":
        return jsonify(names=service.team_names(_engine()))
    return jsonify(users=service.list_users(_engine()), names=service.team_names(_engine()), owner_id=service.owner_id(_engine()))


@auth_api.post("/team")
def create_user():
    require_admin()
    body = _body()
    user, password = service.create_user(_engine(), body.get("email"), body.get("name"), body.get("role", "member"), access=body.get("access"))
    return jsonify(user=user, temporary_password=password), 201


@auth_api.patch("/team/<int:user_id>")
def update_user(user_id: int):
    require_admin()
    body = _body()
    service.guard_owner(_engine(), g.user["id"] if g.get("user") else None, user_id, body)
    return jsonify(service.update_user(_engine(), user_id, body))


@auth_api.post("/team/<int:user_id>/reset")
def reset_password(user_id: int):
    require_admin()
    service.guard_owner(_engine(), g.user["id"] if g.get("user") else None, user_id)
    return jsonify(temporary_password=service.reset_password(_engine(), user_id))
