"""The web app: its APIs, and the screens when a folder is given. Login guards everything, unless a test switches it off."""
from __future__ import annotations

import hashlib
import json
import re
from functools import lru_cache
from pathlib import Path
from typing import Callable

from flask import Flask, jsonify, send_from_directory
from sqlalchemy import Engine

from seo import config
from seo.core.errors import Refused
from seo.crawl.guard import is_public_url
from seo.web import timings


MAX_REQUEST_BYTES = 26 * 1024 * 1024
# Routes whose answer keeps its own Cache-Control. Only a site's logo image (/api/logos/<domain>): the list of known logos,
# a logo not found, and every other API answer stay no-store.
KEEPS_OWN_CACHING = frozenset({"logos_api.image"})


@lru_cache(maxsize=1024)
def content_stamp(path: str, changed_ns: int, size: int) -> str:
    """A file's address stamp, from what's in it. The time and size only say when to read it again: every upload gives all
    files a new time, so a stamp made of the time had each browser download the whole app again (owner, 2026-12-24)."""
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()[:16]


def create_app(engine: Engine | None = None, url_allowed: Callable[[str], bool] = is_public_url, screens_dir: str | Path | None = None, auth: bool = True, secret_key: str | None = None) -> Flask:
    from seo.core.db import make_engine
    from seo.metrics import backlink_traffic
    from seo.web.competitors_api import competitors_api
    from seo.web.health_api import health_api
    from seo.web.keywords_api import keywords_api
    from seo.web.links_api import links_api
    from seo.web.logos_api import logos_api
    from seo.web.metrics_api import metrics_api
    from seo.web.sources_api import sources_api
    from seo.web.tasks_api import tasks_api
    from seo.web.pages_api import pages_api
    from seo.web.backlinks_api import backlinks_api
    from seo.web.uptime_api import uptime_api
    from seo.web.search_api import search_api
    from seo.web.insights_api import insights_api
    from seo.web.notifications_api import notifications_api
    from seo.web.push_api import push_api
    from seo.web.exports_api import exports_api
    from seo.web.ai_brand_api import ai_brand_api
    from seo.web.content_api import content_api
    from seo.web.social_api import social_api
    from seo.web.social_transcripts_api import social_transcripts_api
    from seo.web.site_audit_api import site_audit_api

    backlink_traffic.install()
    app = Flask(__name__, static_folder=None)
    app.config["ENGINE"] = engine if engine is not None else make_engine()
    timings.install(app)  # first, so its clock starts before sign-in checks and its line is written after every other step
    app.config["URL_ALLOWED"] = url_allowed
    app.register_blueprint(links_api)
    app.register_blueprint(competitors_api)
    app.register_blueprint(keywords_api)
    app.register_blueprint(health_api)
    app.register_blueprint(logos_api)
    app.register_blueprint(tasks_api)
    app.register_blueprint(pages_api)
    app.register_blueprint(backlinks_api)
    app.register_blueprint(uptime_api)
    app.register_blueprint(sources_api)
    app.register_blueprint(metrics_api)
    app.register_blueprint(search_api)
    app.register_blueprint(insights_api)
    app.register_blueprint(notifications_api)
    app.register_blueprint(push_api)
    app.register_blueprint(exports_api)
    app.register_blueprint(ai_brand_api)
    app.register_blueprint(content_api)
    app.register_blueprint(social_api)
    app.register_blueprint(social_transcripts_api)
    app.register_blueprint(site_audit_api)
    app.config["AUTH_ON"] = auth
    if auth:
        from seo.core import crypto
        from seo.web.auth import install

        install(app, secret_key or crypto.derived_secret("session"), https=config.get("SEO_HTTPS", "") == "1")

    # The largest thing anyone sends is a note's file. Past that, nothing is read into memory.
    app.config["MAX_CONTENT_LENGTH"] = MAX_REQUEST_BYTES

    @app.errorhandler(413)
    def too_large(_error):
        return jsonify(error=f"That upload is too large. The limit is {MAX_REQUEST_BYTES // (1024 * 1024)} MB."), 413

    @app.errorhandler(Refused)
    def refused(error: Refused):
        from seo.accounts.access import NoAccess
        if isinstance(error, NoAccess):
            return jsonify(error=str(error), no_access=True), 403
        return jsonify(error=str(error)), error.http

    # One answer for every error under /api/: a sentence a person can read, never Flask's HTML page or a trace (F166).
    @app.errorhandler(Exception)
    def any_error(error: Exception):
        from flask import request
        from werkzeug.exceptions import HTTPException

        if isinstance(error, HTTPException):
            if request.path.startswith("/api/"):
                words = API_ERROR_WORDS.get(error.code or 500, "That didn't work. Try again.")
                return jsonify(error=words), error.code
            if error.code == 404 and screens_dir:
                return not_found_page(), 404
            return error
        app.logger.exception("Unhandled error on %s", request.path)
        if request.path.startswith("/api/"):
            return jsonify(error=API_ERROR_WORDS[500]), 500
        return error_page(), 500

    if screens_dir:
        folder = str(screens_dir)
        files = Path(folder)

        def versioned(page: str) -> str:
            """The page with ?v=<stamp of its content> on its scripts and styles, so a browser keeps each one until a deploy changes that file."""
            html = (files / page).read_text(encoding="utf-8")

            def stamp(match: re.Match) -> str:
                name = match.group(2)
                try:
                    info = (files / name).stat()
                    version = content_stamp(str(files / name), info.st_mtime_ns, info.st_size)
                except OSError:
                    return match.group(0)
                return f'{match.group(1)}="{name}?v={version}"'

            return re.sub(r'\b(src|href)="([\w./-]+\.(?:js|css))"', stamp, html)

        def html_answer(page: str):
            from flask import Response
            return Response(versioned(page), mimetype="text/html")

        @app.get("/")
        def index():
            return html_answer("index.html")

        @app.get("/boot.js")
        def boot():
            """Runs before the screens, so they know they're served and which sites are real, with no wait and no flash of sample data."""
            from flask import Response

            from seo.web.boot import boot_data
            return Response(f"window.BOOT = {json.dumps(boot_data()).replace('<', chr(92) + 'u003c')};", mimetype="text/javascript")

        # The phone app (Flutter, built into design/mockups/app/): its files are public (no data in them; it signs in through
        # /api/auth/login), served at /app/ with its own index so deep links like /app/keywords open the app.
        app_dir = files / "app"

        @app.get("/app")
        @app.get("/app/")
        def phone_app():
            from flask import redirect, request
            if request.path == "/app":
                return redirect("app/")
            return send_from_directory(str(app_dir), "index.html")

        @app.get("/app/<path:name>")
        def phone_app_file(name):
            from flask import request
            if (app_dir / name).is_file():
                packed = app_dir / f"{name}.gz"
                if "gzip" in request.headers.get("Accept-Encoding", "").lower() and packed.is_file() and not name.endswith(".gz"):
                    # The build's own .gz twin (mobile/tool/build_web.sh): sent as is, never squeezed again per visit.
                    import mimetypes
                    reply = send_from_directory(str(app_dir), f"{name}.gz", mimetype=mimetypes.guess_type(name)[0] or "application/octet-stream")
                    reply.headers["Content-Encoding"] = "gzip"
                    reply.vary.add("Accept-Encoding")
                    return reply
                return send_from_directory(str(app_dir), name)
            return send_from_directory(str(app_dir), "index.html")  # a screen's own address: the app routes it

        @app.get("/login")
        def login_page():
            return html_answer("login.html")

        @app.get("/<path:name>")
        def screen_file(name):
            return send_from_directory(folder, name)

    @app.after_request
    def caching(response):
        """The API, the pages and boot.js are never kept. A script or style asked for with ?v= is kept a year: its address changes
        with the file. Anything else is checked each time (an answer of 304 when it hasn't changed).
        One API answer keeps the header its route set: a site's logo (a day). With no-store, every redraw downloaded each logo again."""
        from flask import request
        path = request.path
        if request.endpoint in KEEPS_OWN_CACHING and response.status_code < 400 and "Cache-Control" in response.headers:
            return response
        if path.startswith("/api/") or path in ("/", "/login", "/boot.js") or path.endswith(".html") or response.status_code >= 400:
            response.headers["Cache-Control"] = "no-store"
        elif request.args.get("v"):
            response.headers["Cache-Control"] = "public, max-age=31536000, immutable"
        else:
            response.headers["Cache-Control"] = "no-cache"
        return response

    @app.after_request
    def squeeze(response):
        """Gzip text answers (2026-11-16, the owner: "the app is very slow"). Nothing was compressed, so the live site sent
        Competitors' moves raw (5 to 8 MB a site) on every start, plus the scripts. JSON and scripts shrink by about 85 to 90%."""
        return gzipped(response)

    return app


# Text worth squeezing. Images, fonts and files people attached are already packed, or are sent as they are.
SQUEEZED_TYPES = frozenset({"application/json", "text/javascript", "application/javascript", "text/css", "text/html", "text/plain", "text/csv", "image/svg+xml"})
SQUEEZE_FROM = 1400  # bytes: below one network packet, gzip saves nothing


def gzipped(response):
    import gzip

    from flask import request
    if (
        response.status_code != 200 or response.is_streamed and not response.direct_passthrough
        or "Content-Encoding" in response.headers or response.mimetype not in SQUEEZED_TYPES
        or "gzip" not in request.headers.get("Accept-Encoding", "").lower()
    ):
        return response
    response.direct_passthrough = False  # a file from send_from_directory is read here, once
    body = response.get_data()
    if len(body) < SQUEEZE_FROM:
        return response
    response.set_data(gzip.compress(body, compresslevel=6))
    response.headers["Content-Encoding"] = "gzip"
    response.vary.add("Accept-Encoding")
    return response


API_ERROR_WORDS = {
    400: "Couldn't read that request. Reload and try again.",
    401: "Please sign in.",
    403: "You can't do that with this account.",
    404: "That address isn't part of the app.",
    405: "That address doesn't take this kind of request.",
    409: "Someone else changed this meanwhile. Reload and try again.",
    413: f"That upload is too large. The limit is {MAX_REQUEST_BYTES // (1024 * 1024)} MB.",
    429: "Too many requests. Try again in a minute.",
    500: "Something went wrong on the server. Try again, or tell your admin.",
    502: "The server didn't answer. Try again in a minute.",
    503: "Server busy. Try again in a minute.",
}

_PAGE = """<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title_en} · SEO Command Center</title>
<style>
  :root {{ --bg:#f6f7f9; --card:#fff; --ink:#1f2937; --sec:#4b5563; --main:#1d4ed8; --on-main:#fff; color-scheme: light; }}
  @media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{ --bg:#0f141b; --card:#18202b; --ink:#e5e9f0; --sec:#aab4c3; --main:#6b9bff; --on-main:#0b1220; color-scheme: dark; }} }}
  :root[data-theme="dark"] {{ --bg:#0f141b; --card:#18202b; --ink:#e5e9f0; --sec:#aab4c3; --main:#6b9bff; --on-main:#0b1220; color-scheme: dark; }}
  body {{ margin:0; min-height:100vh; display:grid; place-items:center; padding:16px; box-sizing:border-box; background:var(--bg); color:var(--ink); font:16px/1.5 system-ui, -apple-system, "Segoe UI", sans-serif; }}
  main {{ width:min(420px,100%); background:var(--card); border-radius:16px; padding:28px; box-shadow:0 1px 3px rgb(0 0 0 / .08), 0 12px 32px rgb(0 0 0 / .06); }}
  h1 {{ font-size:20px; margin:0 0 8px; }} p {{ margin:0 0 20px; color:var(--sec); }}
  a {{ display:inline-flex; align-items:center; min-height:40px; padding:0 16px; border-radius:10px; background:var(--main); color:var(--on-main); text-decoration:none; font-weight:600; }}
  a:focus-visible {{ outline:3px solid var(--ink); outline-offset:2px; }}
</style></head>
<body><main><h1 id="t">{title_en}</h1><p id="s">{body_en}</p><a href="{root}" id="home">Go to Today</a></main>
<script>
(function () {{
  var get = function (k) {{ try {{ return localStorage.getItem("seocc2-" + k); }} catch (e) {{ return null; }} }};
  var theme = get("theme"); if (theme === "dark" || theme === "light") document.documentElement.dataset.theme = theme;
  if (get("lang") === "fr") {{
    document.documentElement.lang = "fr"; document.title = "{title_fr} · SEO Command Center";
    document.getElementById("t").textContent = "{title_fr}"; document.getElementById("s").textContent = "{body_fr}";
    document.getElementById("home").textContent = "Aller à Aujourd'hui";
  }}
}})();
</script></body></html>"""


def _root() -> str:
    from flask import request
    return (request.script_root or "") + "/"


def not_found_page() -> str:
    return _PAGE.format(root=_root(), 
        title_en="This page doesn't exist", body_en="The address may be mistyped, or the page was moved. Today has everything else.",
        title_fr="Cette page n'existe pas", body_fr="L'adresse est peut-être mal saisie, ou la page a été déplacée. Aujourd'hui donne accès à tout le reste.",
    )


def error_page() -> str:
    return _PAGE.format(root=_root(), 
        title_en="Something went wrong", body_en="The server couldn't show this page. Try again in a minute.",
        title_fr="Un problème est survenu", body_fr="Le serveur n'a pas pu afficher cette page. Réessayez dans une minute.",
    )
