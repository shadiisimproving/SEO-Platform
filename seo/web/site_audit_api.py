"""Site audit API (Site health → Site audit): a whole-site crawl of a site in the system, or of an address pasted in."""
from __future__ import annotations

from flask import Blueprint, Response, current_app, jsonify, request

from seo.core.errors import Refused
from seo.siteaudit import service

site_audit_api = Blueprint("site_audit_api", __name__, url_prefix="/api")


def _engine():
    return current_app.config["ENGINE"]


def _body(allowed: set[str]) -> dict:
    body = request.get_json(silent=True)
    if not isinstance(body, dict):
        raise Refused("Send a JSON object.")
    extra = sorted(set(body) - allowed)
    if extra:
        raise Refused(f"Only {', '.join(sorted(allowed))} are accepted. This request also sent: {', '.join(extra)}.")
    return body


def _filters() -> dict:
    args = request.args
    return {"issue": args.get("issue") or None, "area": args.get("area") or None, "q": args.get("q") or None, "answer": args.get("answer") or None}


@site_audit_api.get("/site-audits")
def audits():
    return jsonify(audits=service.audits(_engine()), targets=service.targets(_engine()), **service.catalogue())


@site_audit_api.post("/site-audits")
def start():
    body = _body({"site_id", "url", "max_pages"})
    pages = body.get("max_pages", "default")
    if pages not in ("default", None) and (not isinstance(pages, int) or isinstance(pages, bool)):
        raise Refused("Pages is a number, or null for the whole site.")
    audit_id = service.start(_engine(), site_id=body.get("site_id"), url=body.get("url"), max_pages=pages, is_allowed=current_app.config["URL_ALLOWED"])
    return jsonify(audit_id=audit_id), 202


@site_audit_api.get("/site-audits/<int:site_audit_id>")
def detail(site_audit_id: int):
    return jsonify(service.detail(_engine(), site_audit_id))


@site_audit_api.get("/site-audits/<int:site_audit_id>/pages")
def pages(site_audit_id: int):
    args = request.args
    try:
        page, size = int(args.get("page", 1)), int(args.get("size", 50))
    except ValueError as exc:
        raise Refused("Page and size are numbers.") from exc
    return jsonify(service.pages(_engine(), site_audit_id, sort=args.get("sort", "issues"), direction=args.get("dir", "desc"), page=page, size=size, **_filters()))


@site_audit_api.get("/site-audits/<int:site_audit_id>/pages/<int:page_id>")
def page_detail(site_audit_id: int, page_id: int):
    return jsonify(service.page_detail(_engine(), site_audit_id, page_id))


@site_audit_api.get("/site-audits/<int:site_audit_id>/export")
def export(site_audit_id: int):
    body, name = service.export_csv(_engine(), site_audit_id, **_filters())
    return Response("﻿" + body, mimetype="text/csv", headers={"Content-Disposition": f'attachment; filename="{name}"'})


@site_audit_api.post("/site-audits/<int:site_audit_id>/stop")
def stop(site_audit_id: int):
    service.stop(_engine(), site_audit_id)
    return jsonify(ok=True), 202


@site_audit_api.delete("/site-audits/<int:site_audit_id>")
def delete(site_audit_id: int):
    service.delete(_engine(), site_audit_id)
    return jsonify(ok=True)
