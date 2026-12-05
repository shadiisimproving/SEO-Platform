"""One competitor, everything we know, in one place. Moves only compare like with like."""
from __future__ import annotations

import json
from sqlalchemy import Engine, text

from seo.competitors import change_facts, insights, pairs, reading
from seo.competitors.keywords import _iso, require_own
from seo.competitors.suggest import domain_of, tracked_competitors
from seo.core import charset
from seo.crawl import noise
from seo.serp import store

MOVE_AT_LEAST = 2  # smaller moves are mostly noise
TIMELINE_LIMIT = 300


def _crawl_state(conn, competitor_id: int) -> dict:
    return crawl_states(conn, [competitor_id])[competitor_id]


def crawl_states(conn, ids) -> dict[int, dict]:
    """How each site's read stands, for many at once in a fixed number of queries (F85)."""
    ids = list(dict.fromkeys(int(i) for i in ids))
    if not ids:
        return {}
    marks = ",".join(str(i) for i in ids)
    rows = {r["competitor_id"]: dict(r) for r in conn.execute(text(f"SELECT * FROM competitor_crawls WHERE competitor_id IN ({marks})")).mappings()}
    facts = reading.facts_many(conn, rows)
    # Pages read and still there: the count the competitor's own page shows as "theirs" (insights._pages). pages_known is
    # what its sitemap lists, which can include a page that's gone since (a card said 9, the page 8: 2026-12-04).
    now = dict(conn.execute(text(
        "SELECT s.id, COUNT(p.id) FROM sites s JOIN domains d ON d.host IN (s.host, CONCAT('www.', s.host)) JOIN pages p ON p.domain_id = d.id "
        f"WHERE s.id IN ({marks}) AND p.content_hash IS NOT NULL AND (p.last_status IS NULL OR p.last_status NOT IN ('gone', 'moved')) GROUP BY s.id"
    )).all())
    out = {}
    for competitor_id in ids:
        row = rows.get(competitor_id)
        if row is None:
            out[competitor_id] = {"status": "none"}
            continue
        state = {
            "status": row["status"], "pages_known": row["pages_known"], "pages_read": row["pages_read"], "pages_now": int(now.get(competitor_id, 0)), "message": row["message"],
            "baseline_done": bool(row["baseline_done"]), "started_at": _iso(row["started_at"]), "finished_at": _iso(row["finished_at"]),
            **facts[competitor_id],
        }
        if state.pop("read_stopped"):  # its job died: say so, instead of "reading" until tomorrow
            state.update(status="failed", message=reading.STOPPED_READ)
        out[competitor_id] = state
    return out


def reading_state(engine: Engine, site_id: int, competitor_id: int) -> dict:
    """Only how the read stands, for the reading box to follow a Firecrawl run without loading the whole profile (F60)."""
    from seo.competitors import tracking  # tracking imports keywords like this file: imported late

    with engine.connect() as conn:
        require_own(conn, site_id)
        pairs._competitor(conn, site_id, competitor_id)
        mode = tracking.of_site(conn, site_id).get(competitor_id, tracking.ON)
        return {"id": competitor_id, "tracking": mode, "crawl": _crawl_state(conn, competitor_id)}


def edits_last_30_days(conn, kind: str = "competitor") -> dict[int, int]:
    """By site of that kind. A competitor's count belongs to the competitor, not to one of my sites: never add it up across sites."""
    return dict(conn.execute(text(
        # Pages edited, as the cards count them (SEO review 2026-11-17, W5): a new or removed page isn't an edit, and a
        # rewrite saving a title, a meta and a text change is one page edited.
        "SELECT s.id, COUNT(DISTINCT e.page_id) FROM sites s JOIN domains d ON d.host = s.host JOIN change_events e ON e.domain_id = d.id "
        f"WHERE s.kind = :kind AND e.hidden = 0 AND e.kind NOT IN {noise.NOT_EDITS} AND e.detected_at > UTC_TIMESTAMP(3) - INTERVAL 30 DAY GROUP BY s.id"
    ), {"kind": kind}).all())


def overview(engine: Engine, site_id: int) -> list[dict]:
    """Each tracked competitor with its headline numbers."""
    with engine.connect() as conn:
        site = require_own(conn, site_id)
        tracked = tracked_competitors(conn, site_id)
        crawls = crawl_states(conn, [c["id"] for c in tracked])
        edits = edits_last_30_days(conn)
    checks = store.latest_checks(engine, site_id)
    out = []
    for competitor in tracked:
        shared = they_ahead = i_ahead = theirs_only = 0
        for check in store.one_per_keyword(checks):
            mine, theirs = check.best_on(site["host"]), check.best_on(competitor["host"])
            if theirs is None:
                continue
            if mine is None:
                theirs_only += 1
            else:
                shared += 1
                if theirs.position < mine.position:
                    they_ahead += 1
                elif mine.position < theirs.position:
                    i_ahead += 1
        out.append({
            "id": competitor["id"], "host": competitor["host"], "display": store.to_display_host(competitor["host"]), "source": competitor["source"],
            "added_at": _iso(competitor["created_at"]), "shared": shared, "they_ahead": they_ahead, "i_ahead": i_ahead, "theirs_only": theirs_only,
            "edits_30d": int(edits.get(competitor["id"], 0)), "crawl": crawls[competitor["id"]],
        })
    return sorted(out, key=lambda c: (-(c["shared"] + c["theirs_only"]), c["host"]))


def _check_facts(check: store.Check, row, mine_hosts) -> dict:
    """Where and how the check was made, the title of their result, and my best place in that same check."""
    facts = {"country": check.country, "language": check.language, "device": check.device, "location": check.real_location, "depth": check.depth, "results": len(check.results)}
    if row is not None and getattr(row, "title", None):
        facts["title"] = charset.readable(row.title)  # a title saved as "?" before the tables held every script: never shown as "?"
    if mine_hosts:
        places = [(hit.position, hit.url, host) for host in mine_hosts if (hit := check.best_on(host)) is not None]
        best = min(places) if places else None
        facts["mine"] = {"position": best[0], "url": best[1], "host": best[2]} if best else {"position": None, "host": mine_hosts[0]}
    return facts


def _ranking_timeline(history: list[store.Check], host: str, mine_hosts: list[str] | None = None) -> list[dict]:
    """Moves between two checks of the same keyword by the same tool, from the same place, at the same depth."""
    events: list[dict] = []
    previous: dict[tuple, store.Check] = {}
    for check in history:
        key = (check.target_id, check.tool, check.real_location, check.depth)
        before = previous.get(key)
        previous[key] = check
        if before is None:
            continue
        was, now = before.best_on(host), check.best_on(host)
        at = _iso(check.checked_at)
        common = {"at": at, "keyword": check.keyword, "keyword_id": check.keyword_id, "tool": check.tool, "engine": check.engine, **_check_facts(check, now or was, mine_hosts)}
        if was is None and now is not None:
            events.append({**common, "kind": "rank_new", "to": now.position, "url": now.url, "depth": check.depth})
        elif was is not None and now is None:
            events.append({**common, "kind": "rank_lost", "from": was.position, "url": was.url, "depth": check.depth})
        elif was is not None and now is not None and abs(was.position - now.position) >= MOVE_AT_LEAST:
            events.append({**common, "kind": "rank_up" if now.position < was.position else "rank_down", "from": was.position, "to": now.position, "url": now.url})
        had_ai, has_ai = before.cites(host), check.cites(host)
        if before.ai_state != "not_captured" and check.ai_state != "not_captured" and had_ai != has_ai:
            events.append({**common, "kind": "ai_cited" if has_ai else "ai_dropped"})
    return events


def _keyword_tables(checks: list[store.Check], history: list[store.Check], site_host: str, their_host: str) -> tuple[list[dict], list[dict]]:
    current, current_ids = [], set()
    for check in checks:
        mine, theirs = check.best_on(site_host), check.best_on(their_host)
        if mine is None and theirs is None:
            continue
        if theirs is not None:
            current_ids.add(check.target_id)
        current.append({
            "keyword": check.keyword, "keyword_id": check.keyword_id, "country": check.country, "engine": check.engine, "tool": check.tool, "location": check.real_location, "depth": check.depth,
            "checked_at": _iso(check.checked_at), "my_position": mine.position if mine else None, "my_url": mine.url if mine else None,
            "their_position": theirs.position if theirs else None, "their_url": theirs.url if theirs else None,
            "status": "shared" if mine and theirs else "theirs_only" if theirs else "mine_only",
        })
    # Past: an earlier check showed them, and the latest check of the same kind no longer does. Another tool's list
    # going deeper or looking from elsewhere says nothing about whether they dropped out.
    latest_of = {check.target_id: check for check in checks}
    past: dict[int, dict] = {}
    for check in history:
        theirs = check.best_on(their_host)
        latest = latest_of.get(check.target_id)
        if theirs is not None and latest is not None and check.target_id not in current_ids and check.same_kind_as(latest):
            past[check.target_id] = {
                "keyword": check.keyword, "keyword_id": check.keyword_id, "engine": check.engine, "last_position": theirs.position, "last_url": theirs.url,
                "last_seen": _iso(check.checked_at), "tool": check.tool,
            }
    return (
        sorted(current, key=lambda r: ({"shared": 0, "theirs_only": 1, "mine_only": 2}[r["status"]], r["keyword"])),
        sorted(past.values(), key=lambda r: r["keyword"]),
    )


def profile(engine: Engine, site_id: int, competitor_id: int) -> dict:
    with engine.connect() as conn:
        site = require_own(conn, site_id)
        competitor = pairs._competitor(conn, site_id, competitor_id)
        link = conn.execute(text("SELECT source, created_at FROM site_competitors WHERE site_id = :s AND competitor_id = :c"), {"s": site_id, "c": competitor_id}).mappings().first()
        crawl = _crawl_state(conn, competitor_id)
        host = competitor["host"]
        changes = conn.execute(
            text(
                "SELECT e.id, e.page_id, e.kind, e.before_value, e.after_value, e.changed_words, e.detected_at, e.summaries, p.url FROM change_events e JOIN pages p ON p.id = e.page_id "
                "JOIN domains d ON d.id = e.domain_id WHERE d.host = :h AND e.hidden = 0 ORDER BY e.id DESC LIMIT :n"
            ),
            {"h": host, "n": TIMELINE_LIMIT},
        ).mappings().all()
        page_events = change_facts.attach(conn, [
            {"id": row["id"], "page_id": row["page_id"], "kind": row["kind"], "at": _iso(row["detected_at"]), "url": row["url"], "before": row["before_value"], "after": row["after_value"], "changed_words": row["changed_words"], "summaries": json.loads(row["summaries"]) if isinstance(row["summaries"], str) else row["summaries"]}
            for row in changes
        ])
        page_stats = {}
        for name, value in (("mine", site["host"]), ("theirs", host)):
            row = conn.execute(
                text(
                    # New pages are the ones the timeline calls new. A first read finds every page, and none of those is new.
                    "SELECT COUNT(*) AS pages, AVG(p.word_count) AS words, "
                    "(SELECT COUNT(*) FROM change_events e WHERE e.domain_id = MAX(d.id) AND e.kind = 'new_page' AND e.hidden = 0 AND e.detected_at > UTC_TIMESTAMP(3) - INTERVAL 30 DAY) AS new_pages, "
                    "MAX(p.last_changed_at) AS last_changed FROM pages p JOIN domains d ON d.id = p.domain_id WHERE d.host = :h AND p.content_hash IS NOT NULL"
                ),
                {"h": value},
            ).mappings().first()
            page_stats[name] = {
                "pages": int(row["pages"] or 0), "average_words": round(float(row["words"])) if row["words"] else None,
                # The cards' and the Activity tab's rule (N1), so "New pages in 30 days" is the same number everywhere.
                "new_pages_30d": insights.added_counts(conn, [value])[value], "last_changed": _iso(row["last_changed"]),
            }
    checks = store.latest_checks(engine, site_id)
    past_checks = store.history(engine, site_id)
    keywords, past = _keyword_tables(checks, past_checks, site["host"], host)
    timeline = page_events + _ranking_timeline(past_checks, host, [site["host"]])
    timeline.sort(key=lambda e: e["at"], reverse=True)

    # The headline numbers count each keyword once, however many engines checked it: the row of the engine that speaks for
    # it (store.one_per_keyword) carries "counted", and the Keywords tab counts the same rows, so the header and the tab's
    # Shared / Only them / Only you always agree (expert test 2026-12-05: "Only you 36" over a tab of 127).
    speaks = {(c.keyword_id, c.engine) for c in store.one_per_keyword(checks)}
    for row in keywords:
        row["counted"] = (row["keyword_id"], row["engine"]) in speaks
    counted = [row for row in keywords if row["counted"]]
    shared = [row for row in counted if row["status"] == "shared"]
    my_positions = [row["my_position"] for row in shared]
    their_positions = [row["their_position"] for row in shared]
    ai_checks = [c for c in checks if c.ai_state == "present"]
    return {
        "id": competitor_id, "host": host, "display": store.to_display_host(host), "domain": domain_of(host), "source": link["source"], "added_at": _iso(link["created_at"]),
        "site": {"id": site_id, "host": site["host"]}, "crawl": crawl,
        "compare": {
            "shared": len(shared),
            "they_ahead": sum(1 for row in shared if row["their_position"] < row["my_position"]),
            "i_ahead": sum(1 for row in shared if row["my_position"] < row["their_position"]),
            "level": sum(1 for row in shared if row["my_position"] == row["their_position"]),
            "theirs_only": sum(1 for row in counted if row["status"] == "theirs_only"),
            "mine_only": sum(1 for row in counted if row["status"] == "mine_only"),
            "my_average": round(sum(my_positions) / len(my_positions), 1) if my_positions else None,
            "their_average": round(sum(their_positions) / len(their_positions), 1) if their_positions else None,
            "ai_cited_me": sum(1 for c in ai_checks if c.cites(site["host"])),
            "ai_cited_them": sum(1 for c in ai_checks if c.cites(host)),
            "ai_overviews": len(ai_checks),
            "pages": page_stats,
        },
        "keywords": keywords,
        "past_keywords": past,
        "timeline": timeline[:TIMELINE_LIMIT],
        "pairs": pairs.list_pairs(engine, site_id, competitor_id),
    }
