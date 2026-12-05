"""How many pages each part of the app counts, in one place (expert test 2026-12-05, M7).

One site showed 178 on Pages, 151 on Content, 172 on the site map, 177 read by the health test, 173 checked on Google,
171 in the sitemap and 522 addresses in Search Console. They are different counts, not one count gone wrong: each has its
own name on screen, and the Pages card's tip lists them all from here, so they can be read side by side."""
from __future__ import annotations

import json
from datetime import date

from sqlalchemy import text


def _load(value) -> dict:
    if not value:
        return {}
    try:
        return value if isinstance(value, dict) else json.loads(value)
    except ValueError:
        return {}


def page_sources(conn, sites: dict[int, str], gsc_from: str | None = None, gsc_to: str | None = None) -> dict:
    """Per kind of count, the sum over the sites (site id -> host). A count nobody has made yet is None, not 0.

    reader       pages our page reader has read (the site map draws these)
    health       pages the last finished health test read, and that test's day
    sitemap      pages listed in the sitemap, as the last health test found it
    on_google    pages Google was asked about (Search Console, page by page)
    gsc          addresses Search Console showed in the period (with their ?x= and #x spellings, so often the most)"""
    out: dict = {"reader": None, "health": None, "health_day": None, "sitemap": None, "on_google": None, "gsc": None}
    if not sites:
        return out

    def add(key: str, value) -> None:
        if value is None:
            return
        out[key] = (out[key] or 0) + int(value)

    marks = ", ".join(str(int(s)) for s in sites)
    for host in sites.values():
        add("reader", conn.execute(text(
            "SELECT COUNT(*) FROM pages p JOIN domains d ON d.id = p.domain_id WHERE d.host IN (:h, :w) AND p.content_hash IS NOT NULL"
        ), {"h": host, "w": f"www.{host}"}).scalar() or None)
    for site in sites:
        last = conn.execute(text(
            "SELECT pages_read, counts, COALESCE(finished_at, created_at) AS day FROM health_audits "
            "WHERE site_id = :s AND status = 'complete' AND pages_read > 0 ORDER BY id DESC LIMIT 1"
        ), {"s": site}).mappings().first()
        if not last:
            continue
        counts = _load(last["counts"])
        add("health", counts.get("pages_seen", last["pages_read"]))
        listed = (counts.get("sitemap") or {}).get("listed") if isinstance(counts.get("sitemap"), dict) else None
        add("sitemap", listed)
        day = last["day"].date().isoformat() if hasattr(last["day"], "date") else str(last["day"])[:10]
        out["health_day"] = max(out["health_day"] or day, day)
    add("on_google", conn.execute(text(f"SELECT COUNT(DISTINCT url) FROM gsc_inspections WHERE site_id IN ({marks})")).scalar() or None)
    if gsc_from and gsc_to:
        add("gsc", conn.execute(text(
            f"SELECT COUNT(DISTINCT site_id, page_hash) FROM gsc_page WHERE site_id IN ({marks}) AND day BETWEEN :a AND :b"
        ), {"a": date.fromisoformat(gsc_from), "b": date.fromisoformat(gsc_to)}).scalar() or None)
    return out
