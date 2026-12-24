"""Search → Insights: what the code found in Search Console data. See seo/insights/."""
from __future__ import annotations

from flask import Blueprint, current_app, jsonify, request

from seo.core.errors import Refused
from seo.insights import engine as insights_engine, service

insights_api = Blueprint("insights_api", __name__, url_prefix="/api/insights")


def _engine():
    return current_app.config["ENGINE"]


@insights_api.get("")
def listing():
    args = request.args
    # small=1: the smaller findings too (under 10 clicks a month, rules.LIST_MIN_STAKE), apart, in `smaller`.
    return jsonify(service.listing(_engine(), args.get("site_id"), args.get("group", "first"), args.get("status", "open"), small=args.get("small") == "1"))


@insights_api.get("/coverage")
def coverage():
    """How many tracked keywords have a fresh rank check: said above the Rank and clicks filter, so a thin list reads as thin data."""
    from seo.insights import mix

    sites = service._sites(_engine(), request.args.get("site_id"))
    return jsonify(mix.coverage(_engine(), sites) if sites else {})


@insights_api.get("/<int:finding_id>")
def one(finding_id: int):
    return jsonify(service.one(_engine(), finding_id))


@insights_api.get("/<int:finding_id>/rivals")
def rivals(finding_id: int):
    """Who passed me and what they changed: one card per followed page above mine (seo/competitors/rival_changes.py)."""
    from seo.competitors import rival_changes

    return jsonify(rival_changes.for_finding(_engine(), finding_id))


@insights_api.post("/<int:finding_id>/rivals")
def rivals_again(finding_id: int):
    """A site above me was just followed: look at the pages above me again now, instead of after the next insights run."""
    from seo.competitors import rival_changes

    return jsonify(rival_changes.look_again(_engine(), finding_id))


@insights_api.post("/<int:finding_id>/dismiss")
def dismiss(finding_id: int):
    body = request.get_json(silent=True) or {}
    return jsonify(service.dismiss(_engine(), finding_id, undo=bool(body.get("undo"))))


@insights_api.post("/run")
def run():
    """Run again now, for one site: the first time after setup, or after changing brand words. It reads saved days only."""
    body = request.get_json(silent=True) or {}
    sites = service._sites(_engine(), body.get("site_id"))
    if not sites:
        raise Refused("Add a site first")
    return jsonify([insights_engine.run(_engine(), site_id) for site_id in sites])


# ---- AI on insights (seo/extras/ai.py) -----------------------------------------------------------


@insights_api.get("/ai")
def ai_settings():
    from seo.extras import ai

    from seo.accounts import access

    answer = ai.settings(_engine())
    if not access.current().full:
        # Chosen access: only their sites, and not what the whole account spends.
        with _engine().connect() as conn:
            mine = set(access.own_site_ids(conn))
        answer = {**answer, "sites": [s for s in answer.get("sites", []) if s.get("id") in mine]}
        answer.pop("spent", None)
        answer.pop("requests", None)
    return jsonify(answer)


@insights_api.put("/ai")
def save_ai_settings():
    from seo.extras import ai
    from seo.web.auth import require_admin

    require_admin()
    return jsonify(ai.save_settings(_engine(), request.get_json(silent=True) or {}))


@insights_api.post("/<int:finding_id>/ai")
def ask_ai(finding_id: int):
    """Only a click asks. An answer already kept for this finding, language and provider comes back free."""
    from seo.extras import ai

    body = request.get_json(silent=True) or {}
    return jsonify(ai.on_finding(_engine(), finding_id, str(body.get("purpose") or ""), str(body.get("lang") or "en"), again=bool(body.get("again"))))
