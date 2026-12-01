"""Push notifications to the phone app: a phone signs up or leaves, and each person chooses what reaches their phone.
Sending happens in seo/notifications/push.py, from cron."""
from __future__ import annotations

from flask import Blueprint, current_app, g, jsonify, request

from seo.core.errors import Refused
from seo.notifications import push

push_api = Blueprint("push_api", __name__, url_prefix="/api")


def _engine():
    return current_app.config["ENGINE"]


def _user() -> dict:
    user = g.get("user")
    if not user:
        raise Refused("Sign in first.")
    return user


def _body() -> dict:
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        raise Refused("Send a JSON object.")
    return body


@push_api.get("/push/key")
def key():
    """The public key a browser subscribes with (Web Push), or null when the server has none yet."""
    return jsonify(key=push.vapid_public_key())


@push_api.post("/push/subscribe")
def subscribe():
    return jsonify(push.subscribe(_engine(), _user()["id"], _body()))


@push_api.delete("/push/subscribe")
def unsubscribe():
    return jsonify(push.unsubscribe(_engine(), _user()["id"], _body().get("endpoint", "")))


@push_api.get("/push/prefs")
def prefs():
    return jsonify(push.prefs(_engine(), _user()))


@push_api.put("/push/prefs")
def save_prefs():
    return jsonify(push.save_prefs(_engine(), _user(), _body()))
