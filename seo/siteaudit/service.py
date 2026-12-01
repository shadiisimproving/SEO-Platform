"""The Site audit: a whole-site crawl, in the manner of Screaming Frog, of any site in the system or any public address.

A pasted address that is a site in the system is tied to that site, so the team's access applies to it; any other
address is audited on its own (site_id NULL), and only people who see every site can start or read those.

It runs in chunks on the crawl lane, like the health test, and carries on where it was:
  crawl    read every page the links reach (robots.txt, crawl delay and the daily request budget, as everywhere)
  sitemap  read the sitemap; listed pages the links never reached are read too, so orphan pages are found
  images   ask for up to MOST_IMAGES images, only to learn their size
  done     judge every page together (seo.siteaudit.checks) and save the summary
Stop ends the crawl and judges what was read, so a stopped audit still has its results.
"""
from __future__ import annotations

import csv
import hashlib
import io
import json
import time
from urllib.parse import urljoin

from flask import g, has_request_context
from sqlalchemy import Engine, text
from sqlalchemy.exc import OperationalError

from seo.accounts import access
from seo.core import budget
from seo.core.errors import Conflict, NotFound, Refused
from seo.crawl import sitemap as sitemaps
from seo.crawl.guard import is_public_url
from seo.links import saved_state, service as links_service
from seo.links.checker import CrawlState, run_scan
from seo.links.urls import host_key, normalize_url, page_key
from seo.siteaudit import checks, page as page_reader
from seo.worker import queue
from seo.worker.runner import Retry, RunAgain, handler

LANE = "crawl"
JOB_KIND = "siteaudit.run"
KIND = "siteaudit"  # in crawl_states
PAGE_CHOICES = (100, 500, 2000, 10000)
OTHER_SITES_PAGES = 500  # a competitor or a pasted address, unless asked for more
MOST_IMAGES = 500
MOST_SITEMAP_PAGES = 50_000
KEEP_AUDITS = 5  # per host: older ones are removed when a new one starts
PAGE_SIZES = (25, 50, 100, 200)
SORTS = {
    "url": "p.url", "status": "p.status_code", "title": "p.title", "words": "p.words", "depth": "p.depth", "links_in": "p.links_in",
    "issues": "p.issue_count", "seconds": "p.seconds", "bytes": "p.bytes", "title_len": "CHAR_LENGTH(p.title)", "meta_len": "CHAR_LENGTH(p.meta)",
}
COLUMNS = ("url", "answer", "status_code", "indexable", "title", "meta", "h1", "h1_count", "canonical", "lang", "words", "depth", "links_in",
           "links_out", "schema_types", "seconds", "bytes", "redirect_to", "issue_count")


def _user_id() -> int | None:
    return (g.get("user") or {}).get("id") if has_request_context() else None


def _key_hash(key: str) -> str:
    return hashlib.sha256(key.encode("utf-8")).hexdigest()


def _visible(conn, values: dict) -> str:
    """Audits this person may see: their sites, and free-standing ones only when they see every site."""
    who = access.current()
    if who.full or who.every_site(conn):
        return ""
    return access.site_clause("a.site_id", values, conn)  # drops site_id NULL too


# ---- starting ---------------------------------------------------------------------------------------------------

def targets(engine: Engine) -> list[dict]:
    """The sites in the system this person may audit, own sites first."""
    values: dict = {}
    with engine.connect() as conn:
        clause = access.site_clause("s.id", values, conn)
        rows = conn.execute(text(f"SELECT s.id, s.host, s.start_url, s.kind FROM sites s WHERE 1 = 1{clause} ORDER BY s.kind <> 'own', s.host"), values).mappings().all()
    return [dict(row) for row in rows]


def start(engine: Engine, site_id=None, url=None, max_pages="default", is_allowed=is_public_url) -> int:
    if (site_id is None) == (url is None or url == ""):
        raise Refused("Pick a website or paste an address, not both.")
    with engine.connect() as conn:
        if site_id is not None:
            if not isinstance(site_id, int) or isinstance(site_id, bool):
                raise Refused("A site ID is a number.")
            site = conn.execute(text("SELECT id, host, start_url, kind FROM sites WHERE id = :i"), {"i": site_id}).mappings().first()
            if site is None:
                raise NotFound("No such website.")
            start_url, host, kind = site["start_url"], site["host"], site["kind"]
        else:
            raw = str(url).strip()
            if "://" not in raw:
                raw = f"https://{raw}"
            start_url = normalize_url(raw)
            host = host_key(start_url)
            if not start_url or "." not in host or " " in raw or len(start_url) > 2000:
                raise Refused("Not a website address.")
            if not is_allowed(start_url):
                raise Refused("Not a public website.")
            site = conn.execute(text("SELECT id, kind FROM sites WHERE host = :h"), {"h": host}).mappings().first()
            site_id, kind = (site["id"], site["kind"]) if site else (None, None)
            if site_id is not None and not access.current().sees_site(site_id):
                raise access.NoAccess(access.NO_ACCESS)
            if site_id is None and not access.current().full and not access.current().every_site(conn):
                raise access.NoAccess(access.NO_ACCESS)
    if max_pages == "default":
        max_pages = None if kind == "own" else OTHER_SITES_PAGES
    if max_pages is not None and max_pages not in PAGE_CHOICES:
        raise Refused(f"Pages: {', '.join(str(n) for n in PAGE_CHOICES)} or the whole site.")
    with engine.begin() as conn:
        if conn.execute(text("SELECT 1 FROM site_audits WHERE host = :h AND status IN ('queued', 'running') LIMIT 1"), {"h": host}).first():
            raise Conflict("An audit of this website is already running.")
        old = conn.execute(text("SELECT id FROM site_audits WHERE host = :h ORDER BY id DESC LIMIT 100 OFFSET :k"), {"h": host, "k": KEEP_AUDITS - 1}).scalars().all()
        for audit_id in old:
            conn.execute(text("DELETE FROM site_audit_pages WHERE audit_id = :i"), {"i": audit_id})
            conn.execute(text("DELETE FROM site_audits WHERE id = :i"), {"i": audit_id})
        audit_id = conn.execute(
            text("INSERT INTO site_audits (site_id, host, start_url, max_pages, created_by) VALUES (:s, :h, :u, :m, :b)"),
            {"s": site_id, "h": host, "u": start_url, "m": max_pages, "b": _user_id()},
        ).lastrowid
    job = queue.enqueue(engine, LANE, JOB_KIND, payload={"audit_id": audit_id}, dedupe_key=f"siteaudit|{host}", max_attempts=links_service.MAX_JOB_ATTEMPTS)
    if job is None:
        with engine.begin() as conn:
            conn.execute(text("DELETE FROM site_audits WHERE id = :i"), {"i": audit_id})
        raise Conflict("An audit of this website is already running.")
    return audit_id


# ---- the job ----------------------------------------------------------------------------------------------------

def _row_for(url: str, result, fields, facts) -> dict:
    key = page_key(url)
    row = {
        "url": url[:16000], "page_key": key, "answer": result.status, "status_code": result.http_status, "redirect_to": None, "hops": result.hops,
        "seconds": round(result.request_seconds or result.seconds or 0, 3), "bytes": result.bytes or None, "title": None, "meta": None, "h1": None,
        "h1_count": 0, "canonical": None, "robots": None, "lang": None, "words": None, "links_out": 0, "schema_types": None, "facts": None,
    }
    if fields is not None:
        canonical = fields.canonical
        try:
            canonical_key = page_key(urljoin(url, canonical)) if canonical else ""
        except ValueError:
            canonical_key = ""
        facts["canonical_key"] = canonical_key
        facts["xrobots"] = result.x_robots_tag or ""
        for pair in facts["hreflang"]:
            pair["key"] = page_key(pair["url"]) if pair["url"] else ""
        googlebot = (fields.extras or {}).get("googlebot") or ""
        types = sorted({item["type"] for item in facts["schema"]} | set(facts["microdata"]))
        row.update({
            "title": fields.title[:2000], "meta": fields.meta_description[:4000], "h1": (fields.h1[0] if fields.h1 else "")[:2000], "h1_count": len(fields.h1),
            "canonical": canonical[:4000] or None, "robots": ", ".join(v for v in (fields.robots_meta, googlebot) if v)[:500] or None, "lang": fields.lang or None,
            "words": fields.word_count, "links_out": len(facts["links"]), "schema_types": ", ".join(types)[:500] or None, "facts": facts,
        })
    return row


def _save_row(conn, audit_id: int, row: dict) -> None:
    values = {**row, "a": audit_id, "h": _key_hash(row["page_key"]), "data": json.dumps(row["facts"], ensure_ascii=False) if row["facts"] is not None else None}
    conn.execute(
        text(
            "INSERT INTO site_audit_pages (audit_id, url_hash, url, page_key, answer, status_code, redirect_to, hops, seconds, bytes, title, meta, h1, h1_count, "
            "canonical, robots, lang, words, links_out, schema_types, data) VALUES (:a, :h, :url, :page_key, :answer, :status_code, :redirect_to, :hops, :seconds, "
            ":bytes, :title, :meta, :h1, :h1_count, :canonical, :robots, :lang, :words, :links_out, :schema_types, :data) ON DUPLICATE KEY UPDATE "
            "url = VALUES(url), answer = VALUES(answer), status_code = VALUES(status_code), redirect_to = VALUES(redirect_to), hops = VALUES(hops), "
            "seconds = VALUES(seconds), bytes = VALUES(bytes), title = VALUES(title), meta = VALUES(meta), h1 = VALUES(h1), h1_count = VALUES(h1_count), "
            "canonical = VALUES(canonical), robots = VALUES(robots), lang = VALUES(lang), words = VALUES(words), links_out = VALUES(links_out), "
            "schema_types = VALUES(schema_types), data = VALUES(data)"
        ),
        values,
    )


def store_page(engine: Engine, audit_id: int, url: str, result) -> None:
    """One address the crawl asked about. A redirect is two rows, as Screaming Frog lists them: the address that
    redirects, and the page it lands on (unless it left the site or never landed)."""
    landed = result.final_url or url
    gone_away = result.status in ("left_scope", "too_many_redirects")
    moved = page_key(landed) != page_key(url) and (result.hops > 0 or gone_away)
    rows = []
    if moved:
        rows.append({**_row_for(url, result, None, None), "answer": result.status if gone_away else "redirect", "status_code": None,
                     "redirect_to": page_key(landed), "bytes": None})
    if not (moved and gone_away):
        fields = facts = None
        if result.status == "ok" and result.body is not None:
            try:
                fields, facts = page_reader.read(result.body, landed, result.charset)
            except (ValueError, RecursionError):  # one page the reader can't take must not end the audit
                fields = facts = None
        rows.append({**_row_for(landed if moved else url, result, fields, facts), "hops": 0 if moved else result.hops})
    with engine.begin() as conn:
        for row in rows:
            _save_row(conn, audit_id, row)


def _finish(engine: Engine, audit_id: int, status: str, error: str | None = None) -> None:
    with engine.begin() as conn:
        conn.execute(
            text("UPDATE site_audits SET status = :s, phase = 'done', error = :e, finished_at = UTC_TIMESTAMP(3), paused_until = NULL WHERE id = :i"),
            {"s": status, "e": error, "i": audit_id},
        )
        saved_state.forget(conn, KIND, audit_id)


def _load_rows(engine: Engine, audit_id: int) -> list[dict]:
    with engine.connect() as conn:
        rows = conn.execute(
            text("SELECT id, url, page_key, answer, status_code, redirect_to, hops, seconds, bytes, title, meta, h1, h1_count, canonical, robots, words, data "
                 "FROM site_audit_pages WHERE audit_id = :a"),
            {"a": audit_id},
        ).mappings().all()
    out = []
    for row in rows:
        item = dict(row)
        item["facts"] = json.loads(item.pop("data")) if row["data"] else None
        out.append(item)
    return out


def judge(engine: Engine, audit_id: int, start_url: str, sitemap_keys: set[str], images: dict[str, str], status: str = "complete") -> dict:
    rows = _load_rows(engine, audit_id)
    summary = checks.analyse(rows, page_key(start_url), sitemap_keys, images)
    with engine.begin() as conn:
        for row in rows:
            conn.execute(
                text("UPDATE site_audit_pages SET issues = :i, issue_count = :n, depth = :d, links_in = :l, indexable = :x, data = :data WHERE id = :id"),
                {"i": json.dumps(row["issues"]), "n": len(row["issues"]), "d": row["depth"], "l": row["links_in"], "x": row["indexable"],
                 "data": json.dumps(row["facts"], ensure_ascii=False) if row["facts"] is not None else None, "id": row["id"]},
            )
        conn.execute(text("UPDATE site_audits SET summary = :s WHERE id = :i"), {"s": json.dumps(summary), "i": audit_id})
    _finish(engine, audit_id, status)
    return summary


def _images_to_check(engine: Engine, audit_id: int, host: str) -> list[str]:
    """The images to size: this site's own first, each once, at most MOST_IMAGES."""
    seen: dict[str, None] = {}
    for row in _load_rows(engine, audit_id):
        for src in (row["facts"] or {}).get("images", []):
            seen.setdefault(src, None)
    ordered = sorted(seen, key=lambda src: host_key(src) != host)
    return ordered[:MOST_IMAGES]


@handler(JOB_KIND)
def run_audit(job, engine: Engine) -> None:
    """One chunk. Run twice or killed half way, it carries on from the last save."""
    audit_id = (job.payload or {}).get("audit_id")
    with engine.connect() as conn:
        row = conn.execute(text("SELECT * FROM site_audits WHERE id = :i"), {"i": audit_id}).mappings().first()
    if row is None or row["status"] not in ("queued", "running"):
        with engine.begin() as conn:
            saved_state.forget(conn, KIND, audit_id)
        return
    host, start_url, site_id = row["host"], row["start_url"], row["site_id"]
    used = row["requests_used"]
    last_poll = last_save = 0.0
    stop_seen = bool(row["stop_requested"])

    def should_stop() -> bool:
        nonlocal last_poll, stop_seen
        if not stop_seen and time.monotonic() - last_poll >= 1.0:
            last_poll = time.monotonic()
            with engine.connect() as conn:
                stop_seen = bool(conn.execute(text("SELECT stop_requested FROM site_audits WHERE id = :i"), {"i": audit_id}).scalar())
        return stop_seen

    def charge(requests: int) -> None:
        nonlocal used
        used += requests
        budget.charge(engine, requests)

    def on_progress(result, _external_left) -> None:
        nonlocal last_save
        if time.monotonic() - last_save >= 1.0:
            last_save = time.monotonic()
            with engine.begin() as conn:
                conn.execute(
                    text("UPDATE site_audits SET pages_read = :p, skipped_robots = :r, pages_not_read = :n, requests_used = :u WHERE id = :i"),
                    {"p": result.pages_read, "r": result.skipped_robots, "n": result.pages_not_read, "u": used, "i": audit_id},
                )

    saved = saved_state.load(engine, KIND, audit_id) or {}
    state = CrawlState.from_json(saved["crawl"]) if saved.get("crawl") else CrawlState()
    phase = saved.get("phase") or "crawl"
    sitemap_keys = set(saved.get("sitemap") or [])
    images: dict[str, str] = saved.get("images") or {}
    image_list: list[str] | None = saved.get("image_list")

    def save(next_phase: str) -> None:
        with engine.begin() as conn:
            saved_state.save(conn, KIND, audit_id, site_id, {
                "crawl": state.to_json(), "phase": next_phase, "sitemap": sorted(sitemap_keys), "images": images, "image_list": image_list,
                "sitemap_read": bool(saved.get("sitemap_read")),
            })
            conn.execute(
                text("UPDATE site_audits SET phase = :ph, pages_read = :p, skipped_robots = :r, pages_not_read = :n, requests_used = :u, stopped_at_limit = :l WHERE id = :i"),
                {"ph": next_phase, "p": state.result.pages_read, "r": state.result.skipped_robots, "n": len(state.queue), "u": used,
                 "l": state.result.stopped_at_limit, "i": audit_id},
            )

    fetcher = None
    try:
        with engine.begin() as conn:
            conn.execute(text("UPDATE site_audits SET status = 'running', started_at = COALESCE(started_at, UTC_TIMESTAMP(3)), paused_until = NULL WHERE id = :i"), {"i": audit_id})
        if stop_seen:
            judge(engine, audit_id, start_url, sitemap_keys, images, status="stopped")
            return
        if site_id is not None:
            links_service.keep_the_gap(engine, site_id, state)
        fetcher = links_service.fetcher_factory()
        time_up = links_service.time_up_factory()
        scan = None
        for _ in range(3):  # crawl, then the sitemap's unreached pages: at most twice round
            if phase == "crawl":
                scan = run_scan(
                    start_url, host, fetcher, max_pages=row["max_pages"], check_external=False, should_stop=should_stop,
                    budget_allows=lambda: budget.has_room(engine), charge=charge, on_progress=on_progress,
                    on_page=lambda url, result: store_page(engine, audit_id, url, result), state=state, time_up=time_up,
                )
                if scan.stopped:
                    save("crawl")
                    judge(engine, audit_id, start_url, sitemap_keys, images, status="stopped")
                    return
                if scan.paused:
                    save("crawl")
                    links_service.carry_on_later(engine, "site_audits", audit_id, scan)
                    return
                phase = "images" if saved.get("sitemap_read") else "sitemap"
            if phase == "sitemap":
                before = fetcher.requests
                found = sitemaps.discover(fetcher, start_url, max_pages=MOST_SITEMAP_PAGES)
                charge(fetcher.requests - before)
                sitemap_keys = {page_key(entry.url) for entry in found.entries if page_key(entry.url)}
                saved["sitemap_read"] = True
                room = None if row["max_pages"] is None else max(0, row["max_pages"] - state.result.pages_read)
                added = 0
                for entry in found.entries:
                    key = page_key(entry.url)
                    normal = normalize_url(entry.url)
                    if not key or not normal or key in state.seen_pages or host_key(normal) != host:
                        continue
                    if room is not None and added >= room:
                        break
                    state.seen_pages.add(key)
                    state.queue.append(normal)
                    added += 1
                phase = "crawl" if added else "images"
                save(phase)  # the sitemap is read once, whatever happens next
                if phase == "crawl":
                    fetcher.close()  # run_scan counts requests from a fetcher's first one: a fresh one isn't charged twice
                    fetcher = links_service.fetcher_factory()
                    continue
            break
        if phase == "images":
            if image_list is None:
                image_list = _images_to_check(engine, audit_id, host)
            for src in image_list:
                if src in images:
                    continue
                if should_stop() or not budget.has_room(engine) or time_up():
                    break
                before = fetcher.requests
                answer = fetcher.get(src, any_type=True, max_bytes=checks.LARGE_IMAGE_BYTES)
                charge(fetcher.requests - before)
                images[src] = "large" if answer.status == "too_large" else "ok" if answer.status == "ok" else "broken" if answer.status in ("gone", "http_error", "server_error") else ""
            if any(src not in images for src in image_list) and not should_stop():
                save("images")
                if not budget.has_room(engine):
                    with engine.begin() as conn:
                        conn.execute(text("UPDATE site_audits SET paused_until = UTC_TIMESTAMP(3) + INTERVAL :w SECOND WHERE id = :i"),
                                     {"w": budget.seconds_until_new_day(engine), "i": audit_id})
                    raise RunAgain(budget.seconds_until_new_day(engine))
                raise RunAgain(0)
        with engine.begin() as conn:
            conn.execute(
                text("UPDATE site_audits SET pages_read = :p, skipped_robots = :r, pages_not_read = :n, requests_used = :u, stopped_at_limit = :l WHERE id = :i"),
                {"p": state.result.pages_read, "r": state.result.skipped_robots, "n": len(state.queue), "u": used, "l": state.result.stopped_at_limit, "i": audit_id},
            )
        judge(engine, audit_id, start_url, sitemap_keys, images, status="stopped" if should_stop() else "complete")
        if state.result.pages_read == 0 and not _has_pages(engine, audit_id):
            _finish(engine, audit_id, "failed", error="No page could be read.")
    except (RunAgain, Retry):
        raise
    except OperationalError as exc:
        raise Retry(f"The database failed: {exc.orig}", links_service.DATABASE_RETRY_SECONDS) from exc
    except Exception as exc:  # noqa: BLE001 - an audit that crashes must say so, not stay running
        _finish(engine, audit_id, "failed", error=f"{type(exc).__name__}: {exc}"[:500])
    finally:
        if fetcher is not None:
            fetcher.close()


def _has_pages(engine: Engine, audit_id: int) -> bool:
    with engine.connect() as conn:
        return bool(conn.execute(text("SELECT 1 FROM site_audit_pages WHERE audit_id = :a AND answer = 'ok' LIMIT 1"), {"a": audit_id}).first())


# ---- reading ----------------------------------------------------------------------------------------------------

def _audit_dict(row) -> dict:
    out = {key: row[key] for key in ("id", "site_id", "host", "start_url", "status", "phase", "max_pages", "pages_read", "pages_not_read",
                                       "skipped_robots", "requests_used", "error")}
    out["stopped_at_limit"] = bool(row["stopped_at_limit"])
    out["stop_requested"] = bool(row["stop_requested"])
    out["summary"] = json.loads(row["summary"]) if isinstance(row["summary"], str) else row["summary"]
    for key in ("created_at", "started_at", "finished_at", "paused_until"):
        out[key] = row[key].isoformat() + "Z" if row[key] else None
    return out


def _get(conn, audit_id: int):
    values: dict = {"i": audit_id}
    row = conn.execute(text(f"SELECT a.* FROM site_audits a WHERE a.id = :i{_visible(conn, values)}"), values).mappings().first()
    if row is None:
        raise NotFound("No such audit.")
    return row


def audits(engine: Engine, limit: int = 30) -> list[dict]:
    values: dict = {"n": limit}
    with engine.connect() as conn:
        rows = conn.execute(text(f"SELECT a.* FROM site_audits a WHERE 1 = 1{_visible(conn, values)} ORDER BY a.id DESC LIMIT :n"), values).mappings().all()
    return [_audit_dict(row) for row in rows]


def catalogue() -> dict:
    return {
        "areas": [{"key": key, "label": label, "checks": [code for code, spec in checks.CHECKS.items() if spec[0] == key]} for key, label in checks.AREAS],
        "checks": {code: {"area": area, "label": label, "severity": severity} for code, (area, label, severity) in checks.CHECKS.items()},
        "page_choices": list(PAGE_CHOICES),
        "other_sites_pages": OTHER_SITES_PAGES,
    }


def detail(engine: Engine, audit_id: int) -> dict:
    with engine.connect() as conn:
        row = _get(conn, audit_id)
    return {"audit": _audit_dict(row)}


def _filters(audit_id: int, issue: str | None, area: str | None, q: str | None, answer: str | None) -> tuple[str, dict]:
    where = ["p.audit_id = :a"]
    values: dict = {"a": audit_id}
    if issue:
        if issue not in checks.CHECKS:
            raise Refused("Unknown problem.")
        where.append("JSON_CONTAINS(p.issues, JSON_QUOTE(:issue))")
        values["issue"] = issue
    if area:
        codes = [code for code, spec in checks.CHECKS.items() if spec[0] == area]
        if not codes:
            raise Refused("Unknown group.")
        parts = []
        for n, code in enumerate(codes):
            values[f"c{n}"] = code
            parts.append(f"JSON_CONTAINS(p.issues, JSON_QUOTE(:c{n}))")
        where.append(f"({' OR '.join(parts)})")
    if q:
        values["q"] = f"%{q.strip()[:200]}%"
        where.append("(p.url LIKE :q OR p.title LIKE :q OR p.h1 LIKE :q)")
    if answer:
        groups = {"ok": ("ok",), "redirect": checks.REDIRECT_ANSWERS, "error": (*checks.BROKEN_ANSWERS, "server_error"), "other": ("blocked", "robots", "not_html", "too_large", "network_error", "rate_limited")}
        if answer == "indexable":
            where.append("p.indexable = 1")
        elif answer in groups:
            names = groups[answer]
            for n, name in enumerate(names):
                values[f"w{n}"] = name
            where.append(f"p.answer IN ({', '.join(f':w{n}' for n in range(len(names)))})")
        else:
            raise Refused("Unknown answer.")
    return " AND ".join(where), values


def pages(engine: Engine, audit_id: int, issue=None, area=None, q=None, answer=None, sort="issues", direction="desc", page=1, size=50) -> dict:
    if sort not in SORTS:
        raise Refused("Unknown column.")
    if size not in PAGE_SIZES:
        size = 50
    page = max(1, int(page or 1))
    where, values = _filters(audit_id, issue, area, q, answer)
    order = f"{SORTS[sort]} {'ASC' if direction == 'asc' else 'DESC'}, p.id"
    with engine.connect() as conn:
        _get(conn, audit_id)
        total = conn.execute(text(f"SELECT COUNT(*) FROM site_audit_pages p WHERE {where}"), values).scalar()
        rows = conn.execute(
            text(f"SELECT p.id, {', '.join('p.' + c for c in COLUMNS)}, p.issues FROM site_audit_pages p WHERE {where} ORDER BY {order} LIMIT :lim OFFSET :off"),
            {**values, "lim": size, "off": (page - 1) * size},
        ).mappings().all()
    return {"total": total, "page": page, "size": size, "rows": [_page_row(row) for row in rows]}


def _page_row(row) -> dict:
    out = {key: row[key] for key in ("id", *COLUMNS)}
    out["indexable"] = bool(row["indexable"])
    out["issues"] = json.loads(row["issues"]) if isinstance(row["issues"], str) else (row["issues"] or [])
    return out


def page_detail(engine: Engine, audit_id: int, page_id: int) -> dict:
    with engine.connect() as conn:
        _get(conn, audit_id)
        row = conn.execute(text(f"SELECT p.id, {', '.join('p.' + c for c in COLUMNS)}, p.issues, p.data, p.page_key FROM site_audit_pages p WHERE p.audit_id = :a AND p.id = :i"),
                           {"a": audit_id, "i": page_id}).mappings().first()
        if row is None:
            raise NotFound("No such page in this audit.")
        needle = json.dumps(row["page_key"], ensure_ascii=False)
        linking = conn.execute(
            text("SELECT url FROM site_audit_pages WHERE audit_id = :a AND data LIKE :n AND id <> :i ORDER BY depth IS NULL, depth, url LIMIT 50"),
            {"a": audit_id, "n": f"%{needle}%", "i": page_id},
        ).scalars().all()
    out = _page_row(row)
    facts = json.loads(row["data"]) if row["data"] else {}
    out["schema"] = facts.get("schema", [])
    out["schema_invalid"] = facts.get("schema_invalid", 0)
    out["microdata"] = facts.get("microdata", [])
    out["hreflang"] = [{**pair, "problem": page_reader.hreflang_problem(pair["code"])} for pair in facts.get("hreflang", [])]
    out["images"] = facts.get("images", [])[:50]
    out["images_no_alt"] = facts.get("images_no_alt", 0)
    out["http_links"], out["http_files"] = facts.get("http_links", 0), facts.get("http_files", 0)
    out["same_as"] = facts.get("same_as", {})
    out["linked_from"] = list(linking)
    return out


def export_csv(engine: Engine, audit_id: int, issue=None, area=None, q=None, answer=None) -> tuple[str, str]:
    where, values = _filters(audit_id, issue, area, q, answer)
    with engine.connect() as conn:
        audit = _get(conn, audit_id)
        rows = conn.execute(text(f"SELECT {', '.join('p.' + c for c in COLUMNS)}, p.issues FROM site_audit_pages p WHERE {where} ORDER BY p.url"), values).mappings().all()
    out = io.StringIO()
    writer = csv.writer(out)
    heads = ["Address", "Answer", "Status code", "Indexable", "Title", "Title length", "Meta description", "Meta length", "H1", "H1 count", "Canonical",
             "Language", "Words", "Clicks from start", "Links in", "Links out", "Structured data", "Seconds", "Bytes", "Redirects to", "Problems"]
    writer.writerow(heads)
    for row in rows:
        issues = json.loads(row["issues"]) if isinstance(row["issues"], str) else (row["issues"] or [])
        writer.writerow([
            row["url"], row["answer"], row["status_code"] or "", "yes" if row["indexable"] else "no", row["title"] or "", len(row["title"] or ""),
            row["meta"] or "", len(row["meta"] or ""), row["h1"] or "", row["h1_count"], row["canonical"] or "", row["lang"] or "", row["words"] if row["words"] is not None else "",
            row["depth"] if row["depth"] is not None else "", row["links_in"], row["links_out"], row["schema_types"] or "", row["seconds"] or "", row["bytes"] or "",
            row["redirect_to"] or "", "; ".join(checks.CHECKS[code][1] for code in issues if code in checks.CHECKS),
        ])
    return out.getvalue(), f"site-audit-{audit['host']}-{audit['id']}.csv"


def stop(engine: Engine, audit_id: int) -> None:
    with engine.begin() as conn:
        row = _get(conn, audit_id)
        if row["status"] not in ("queued", "running"):
            raise Conflict("This audit isn't running.")
        conn.execute(text("UPDATE site_audits SET stop_requested = 1 WHERE id = :i"), {"i": audit_id})
        if row["paused_until"] is not None:  # waiting for tomorrow's budget: its job may be hours away, so it goes now
            conn.execute(text("UPDATE jobs SET run_after = UTC_TIMESTAMP(3) WHERE active_key = :k AND status = 'queued'"), {"k": f"siteaudit|{row['host']}"})


def delete(engine: Engine, audit_id: int) -> None:
    with engine.begin() as conn:
        row = _get(conn, audit_id)
        if row["status"] in ("queued", "running"):
            raise Conflict("Stop this audit first.")
        conn.execute(text("DELETE FROM site_audit_pages WHERE audit_id = :i"), {"i": audit_id})
        conn.execute(text("DELETE FROM site_audits WHERE id = :i"), {"i": audit_id})
