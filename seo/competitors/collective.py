"""All my competitors together, across my sites or narrowed to one. Read-only, and it never spends a search credit.

The counting rules are the point of this file:
- A rival is only compared on keywords of the sites it's linked to, against the best of those sites.
- A keyword counts once, however many of my sites track it and however many engines checked it.
- Positions are only compared inside one check, so tool, location and depth always match. No averages: they would mix them.
- Not in the results checked is not "doesn't rank", and no checks at all is None, not 0.
"""
from __future__ import annotations

import json
from datetime import timedelta
from sqlalchemy import Engine, text

from seo.accounts import access
from seo.competitors import change_facts, gap_relevance, gaps, profile, quality
from seo.competitors import pairs as pairs_mod
from seo.crawl.store import SMALL_EDIT_WORDS
from seo.competitors.keywords import _iso, require_own
from seo.core import charset
from seo.links.service import OWN
from seo.metrics import weight
from seo.serp import store

KEYWORD_ROWS = 200
MOVE_ROWS = 2000  # "as much data as possible" (2026-11-10): the screen pages through them, so far more than fit at once
LINK_ROWS = 500
MOVE_DAYS = 30
MOVE_PERIODS = (7, 30, 90, 365)


def _sites(conn, site_id: int | None) -> list[dict]:
    if site_id is not None:
        site = require_own(conn, site_id)
        return [{"id": site["id"], "host": site["host"]}]
    visible = set(access.own_site_ids(conn))  # "all sites" is all of *their* sites: totals and "best of mine" count only those
    return [dict(r) for r in conn.execute(text("SELECT id, host FROM sites WHERE kind = :k ORDER BY id"), {"k": OWN}).mappings() if r["id"] in visible]


def _rivals(conn, sites: list[dict]) -> list[dict]:
    """Each rival once, with the sites in scope it's linked to. Hosts aren't merged: blog.x.com and x.com stay two rows."""
    hosts = {s["id"]: s["host"] for s in sites}
    if not hosts:
        return []
    marks = ",".join(str(int(i)) for i in hosts)
    rivals: dict[int, dict] = {}
    rows = conn.execute(text(f"SELECT s.id, s.host, sc.site_id FROM site_competitors sc JOIN sites s ON s.id = sc.competitor_id WHERE sc.site_id IN ({marks}) AND sc.tracking = 'on' ORDER BY s.host, sc.site_id")).mappings()
    for row in rows:
        rival = rivals.setdefault(row["id"], {"id": row["id"], "host": row["host"], "display": store.to_display_host(row["host"]), "sites": []})
        rival["sites"].append({"id": row["site_id"], "host": hosts[row["site_id"]]})
    return list(rivals.values())


def _tracked_by(conn, sites: list[dict]) -> dict[int, set[int]]:
    """Which sites in scope track each keyword."""
    if not sites:
        return {}
    marks = ",".join(str(int(s["id"])) for s in sites)
    tracked: dict[int, set[int]] = {}
    for keyword_id, site_id in conn.execute(text(f"SELECT keyword_id, site_id FROM site_keywords WHERE site_id IN ({marks})")):
        tracked.setdefault(keyword_id, set()).add(site_id)
    return tracked


def _coverage(checks: list[store.Check], tracked: dict[int, set[int]]) -> dict:
    """What the numbers rest on, said once at the top of the page."""
    dates = sorted(c.checked_at for c in checks)
    return {
        # keywords: different keywords; tracked_rows: one per site that tracks each, as Keywords' Tracked counts them
        # (a keyword on two sites is one here, two there), so a screen can say why the two differ.
        "keywords": len(tracked), "tracked_rows": sum(len(sites) for sites in tracked.values()), "checked": len({c.keyword_id for c in checks}), "tools": sorted({c.tool for c in checks}),
        "newest": _iso(dates[-1]) if dates else None, "oldest": _iso(dates[0]) if dates else None,
    }


def _best_of_mine(check: store.Check, site_ids: set[int], hosts: dict[int, str]) -> tuple[store.Row | None, int | None]:
    """My best place in this check among these sites. A tie goes to the older site, so the answer doesn't change between calls."""
    best, best_site = None, None
    for site_id in sorted(site_ids):
        row = check.best_on(hosts[site_id])
        if row is not None and (best is None or row.position < best.position):
            best, best_site = row, site_id
    return best, best_site


def _my_move(earlier: list[store.Check], check: store.Check, site_ids: set[int], hosts: dict[int, str]) -> dict | None:
    """When my best place on this keyword last changed. Only checks of the same tool, location and depth are compared,
    so a change of tool can't look like a move. None means there's nothing to compare with yet."""
    def place(one: store.Check) -> int | None:
        row, _ = _best_of_mine(one, site_ids, hosts)
        return row.position if row else None

    same_kind = [past for past in earlier if past.same_kind_as(check) and past.id != check.id]
    if not same_kind:
        return None
    current, since = place(check), check
    for past in reversed(same_kind):  # newest first
        was = place(past)
        if was != current:
            return {"changed": True, "was": was, "at": _iso(since.checked_at)}
        since = past
    return {"changed": False, "was": current, "at": _iso(since.checked_at)}


def _site_ids(rival: dict) -> set[int]:
    return {s["id"] for s in rival["sites"]}


def _mine(conn, sites: list[dict]) -> list[dict]:
    """My own sites' page edits, counted exactly as a rival's, so the two compare. reading_since is the first page ever read:
    the count can't reach further back than that, however long the period."""
    if not sites:
        return []
    ids = [int(s["id"]) for s in sites]
    crawls = profile.crawl_states(conn, ids)
    edits = profile.edits_last_30_days(conn, OWN)
    marks = ",".join(str(i) for i in ids)
    since = dict(conn.execute(text(f"SELECT s.id, MIN(p.first_seen_at) FROM sites s JOIN domains d ON d.host = s.host JOIN pages p ON p.domain_id = d.id WHERE s.id IN ({marks}) GROUP BY s.id")).all())
    # The edits themselves, newest first, for the Competitors table's "See your edits" (2026-11-12): the same 30 days and rule as the count.
    recent: dict[int, list[dict]] = {}
    rows = conn.execute(text(
        "SELECT s.id AS site_id, e.id, e.kind, e.detected_at, e.before_value, e.after_value, e.changed_words, p.url FROM sites s "
        "JOIN domains d ON d.host = s.host JOIN change_events e ON e.domain_id = d.id JOIN pages p ON p.id = e.page_id "
        f"WHERE s.id IN ({marks}) AND e.hidden = 0 AND e.detected_at > UTC_TIMESTAMP(3) - INTERVAL 30 DAY ORDER BY e.detected_at DESC, e.id DESC"
    )).mappings().all()
    for r in rows:
        held = recent.setdefault(r["site_id"], [])
        if len(held) < MINE_EDITS:
            held.append({"id": r["id"], "kind": r["kind"], "at": _iso(r["detected_at"]), "url": r["url"], "before": r["before_value"], "after": r["after_value"], "changed_words": r["changed_words"]})
    return [{**site, "display": store.to_display_host(site["host"]), "edits_30d": int(edits.get(site["id"], 0)), "reading_since": _iso(since.get(site["id"])), "crawl": crawls[site["id"]],
             "recent_edits": recent.get(site["id"], [])} for site in sites]


MINE_EDITS = 200  # the newest of my own edits sent with the count; the count itself stays exact


def _card_facts(conn, hosts: list[str]) -> dict[str, dict]:
    """For the Competitors cards (2026-11-16, the owner's benchmark screenshot): what each site says about itself on its home
    page (its title and meta description), and its last 30 days split into pages added and pages edited. Two queries for
    any number of sites. A page coming or going isn't an edit (insights.EDIT_SKIP), so removed pages are counted apart."""
    names = {f"h{n}": host.lower() for n, host in enumerate(dict.fromkeys(hosts))}
    out = {host: {"about": None, "added_30d": 0, "edited_30d": 0, "removed_30d": 0, "moved_30d": 0} for host in names.values()}
    if not names:
        return out
    marks = ",".join(":" + k for k in names)
    # Pages, not change rows: a rewrite saves a title, a meta and a text change and is still one page edited (SEO review #11).
    # A move to another address is counted apart, never as an edit (N3). "Added" isn't counted from the events: it's the
    # profile's rule, by the pages' own dates (insights.added_counts, N1).
    what = "CASE e.kind WHEN 'new_page' THEN 'new_events' WHEN 'page_gone' THEN 'removed_30d' WHEN 'redirect' THEN 'moved_30d' ELSE 'edited_30d' END"
    rows = conn.execute(text(
        f"SELECT d.host, {what} AS what, COUNT(DISTINCT e.page_id) AS n FROM change_events e JOIN domains d ON d.id = e.domain_id "
        f"WHERE d.host IN ({marks}) AND e.hidden = 0 AND e.detected_at > UTC_TIMESTAMP(3) - INTERVAL 30 DAY GROUP BY d.host, {what}"
    ), names).mappings()
    for r in rows:
        held = out.get(str(r["host"]).lower())
        if held is None or r["what"] == "new_events":
            continue
        held[r["what"]] += int(r["n"])
    from seo.competitors import insights  # here: insights imports this module's neighbours

    for host, n in insights.added_counts(conn, list(names.values())).items():
        out[host]["added_30d"] = n
    # The home page is the shortest address read on that host that has a title: / beats /fr/ beats /fr/about.
    pages = conn.execute(text(
        "SELECT d.host, p.url, p.title, p.meta_description FROM pages p JOIN domains d ON d.id = p.domain_id "
        f"WHERE d.host IN ({marks}) AND p.title IS NOT NULL AND p.title <> '' ORDER BY d.host, LENGTH(p.url), p.id"
    ), names).mappings()
    for r in pages:
        held = out.get(str(r["host"]).lower())
        if held is not None and held["about"] is None:
            # A title saved as "?" before the tables held every script is cut or left out, never shown as "?" (seo.core.charset).
            held["about"] = {"url": r["url"], "title": charset.readable(r["title"]), "description": charset.readable(r["meta_description"]) or None}
    return out


def rivals(engine: Engine, site_id: int | None = None) -> dict:
    with engine.connect() as conn:
        sites = _sites(conn, site_id)
        tracked = _tracked_by(conn, sites)
        found = _rivals(conn, sites)
        crawls = profile.crawl_states(conn, [r["id"] for r in found])
        edits = profile.edits_last_30_days(conn)
        my_sites = _mine(conn, sites)
        cards = _card_facts(conn, [r["host"] for r in found] + [s["host"] for s in my_sites])
    for site in my_sites:
        site.update(cards.get(site["host"].lower(), {}))
    hosts = {s["id"]: s["host"] for s in sites}
    checks = store.one_per_keyword(store.latest_checks_many(engine, list(hosts)))
    out = []
    for rival in found:
        linked = _site_ids(rival)
        compared = ranks_on = they_ahead = i_ahead = level = not_found = 0
        for check in checks:
            mine_here = tracked.get(check.keyword_id, set()) & linked
            if not mine_here:
                continue
            compared += 1
            theirs = check.best_on(rival["host"])
            if theirs is None:
                continue
            ranks_on += 1
            mine, _ = _best_of_mine(check, mine_here, hosts)
            if mine is None:
                not_found += 1
            elif theirs.position < mine.position:
                they_ahead += 1
            elif mine.position < theirs.position:
                i_ahead += 1
            else:
                level += 1
        counts = {"ranks_on": ranks_on, "they_ahead": they_ahead, "i_ahead": i_ahead, "level": level, "not_found": not_found} if compared else {"ranks_on": None, "they_ahead": None, "i_ahead": None, "level": None, "not_found": None}
        out.append({**rival, "compared": compared, **counts, "edits_30d": int(edits.get(rival["id"], 0)), "crawl": crawls[rival["id"]], **cards.get(rival["host"].lower(), {})})
    out.sort(key=lambda r: (-((r["they_ahead"] or 0) + (r["not_found"] or 0)), -(r["ranks_on"] or 0), -len(r["sites"]), r["host"]))
    return {"sites": sites, "coverage": _coverage(checks, tracked), "rivals": out, "mine": my_sites}


def keywords(engine: Engine, site_id: int | None = None) -> dict:
    """Keywords where a rival beats me. Each rival is compared with the sites it's linked to, so these rows add up to the rivals table."""
    with engine.connect() as conn:
        sites = _sites(conn, site_id)
        tracked = _tracked_by(conn, sites)
        found = _rivals(conn, sites)
    hosts = {s["id"]: s["host"] for s in sites}
    checks = store.one_per_keyword(store.latest_checks_many(engine, list(hosts)))
    earlier: dict[int, list[store.Check]] = {}
    for past in store.history_many(engine, list(hosts)):
        earlier.setdefault(past.target_id, []).append(past)
    out = []
    for check in checks:
        mine_all = tracked.get(check.keyword_id, set())
        ahead = []
        for rival in found:
            mine_here = mine_all & _site_ids(rival)
            theirs = check.best_on(rival["host"]) if mine_here else None
            if theirs is None:
                continue
            mine, mine_site = _best_of_mine(check, mine_here, hosts)
            if mine is None or theirs.position < mine.position:
                ahead.append({
                    "id": rival["id"], "host": rival["host"], "display": rival["display"], "position": theirs.position, "url": theirs.url,
                    "my_position": mine.position if mine else None, "my_host": hosts[mine_site] if mine_site else None,
                })
        if not ahead:
            continue
        best, best_site = _best_of_mine(check, mine_all, hosts)
        out.append({
            "keyword_id": check.keyword_id, "keyword": check.keyword, "country": check.country, "engine": check.engine, "tool": check.tool, "location": check.real_location,
            "depth": check.depth, "checked_at": _iso(check.checked_at), "my_sites": [hosts[i] for i in sorted(mine_all)],
            "my_best": {"position": best.position, "url": best.url, "host": hosts[best_site]} if best else None,
            "my_move": _my_move(earlier.get(check.target_id, []), check, mine_all, hosts),
            "rivals_ahead": sorted(ahead, key=lambda a: (a["position"], a["host"])),
        })
    demand = _demand(engine, sites, tracked, out)
    for row in out:
        row["demand"] = demand.get(row["keyword_id"])
    # Worth first (expert test 2026-12-05, M10): search volume when a source has it, else our Search Console impressions
    # (labelled as such on screen), then the keywords with neither; most competitors ahead breaks ties.
    rank = {"volume": 0, "impressions": 1}
    out.sort(key=lambda k: (rank.get((k["demand"] or {}).get("source"), 2), -((k["demand"] or {}).get("value") or 0), -len(k["rivals_ahead"]), k["keyword"].casefold(), k["country"]))
    sources = {(k["demand"] or {}).get("source") for k in out} - {None}
    order = "volume" if sources == {"volume"} else "impressions" if sources == {"impressions"} else "mixed" if sources else "ahead"
    return {"sites": sites, "coverage": _coverage(checks, tracked), "total": len(out), "order": order, "keywords": out[:KEYWORD_ROWS]}


DEMAND_DAYS = 28  # Search Console impressions over the shared period, as Keywords' Impressions column counts them


def _demand_windows(engine: Engine, sites: list[dict]) -> dict[int, tuple]:
    """Per site, the first and last day of Search Console's shared period (seo.metrics.period.for_site)."""
    from seo.metrics import period

    windows = {}
    for site in sites:
        try:
            scope, _ = period.for_site(engine, site["id"], DEMAND_DAYS)
        except Exception:  # noqa: BLE001 - a site with no Search Console yet: no window, no impressions
            continue
        windows[site["id"]] = (scope.start, scope.end)
    return windows


def _demand(engine: Engine, sites: list[dict], tracked: dict[int, set[int]], rows: list[dict]) -> dict[int, dict]:
    """Per keyword id: {"value", "source", ...}. Search volume when a source has it (seo/serp/volumes.py), else my sites'
    Search Console impressions over the last DEMAND_DAYS final days, every spelling of the keyword added up (store.keyword_key).
    Impressions are never written as volume: the source says which it is."""
    from seo.serp import volumes

    if not rows:
        return {}
    windows = _demand_windows(engine, sites)
    out: dict[int, dict] = {}
    with engine.connect() as conn:
        found = volumes.lookup(conn, [{"keyword": r["keyword"], "country": r["country"]} for r in rows])
        for r in rows:
            hit = volumes.of_row(found, r["keyword"], r["country"])
            if hit and hit.get("searches") is not None:
                out[r["keyword_id"]] = {"value": int(hit["searches"]), "source": "volume", "from": hit.get("name") or hit.get("source"), "month": hit.get("month")}
        shown: dict[int, int] = {}
        for site_id, (first, last) in windows.items():
            # A site tracking two spellings of one search gets each its exact query, as Keywords' Impressions column does.
            shared = store.shared_keys([w for (w,) in conn.execute(text("SELECT k.keyword FROM site_keywords sk JOIN keywords k ON k.id = sk.keyword_id WHERE sk.site_id = :s"), {"s": site_id}).all()])
            wanted = {store.match_key(r["keyword"], shared): r for r in rows if r["keyword_id"] not in out and site_id in tracked.get(r["keyword_id"], set())}
            if not wanted:
                continue
            for query, impressions in conn.execute(
                text("SELECT query, SUM(impressions) FROM gsc_query WHERE site_id = :s AND day BETWEEN :a AND :b GROUP BY query_hash, query"),
                {"s": site_id, "a": first, "b": last},
            ).all():
                row = wanted.get(store.match_key(query, shared))
                if row is not None:
                    shown[row["keyword_id"]] = shown.get(row["keyword_id"], 0) + int(impressions or 0)
        for keyword_id, value in shown.items():
            if value:
                out[keyword_id] = {"value": value, "source": "impressions", "days": DEMAND_DAYS}
    return out


def totals(engine: Engine, site_id: int | None = None) -> dict:
    """All rivals together, each keyword once (competitors-exports W4): a sum over rivals counted a keyword two rivals share twice.

    shared: I rank and at least one rival ranks. i_ahead: I rank above every rival there. they_ahead: a rival above me, or a
    rival ranks where I don't, the same rule and the same rows as keywords() below."""
    with engine.connect() as conn:
        sites = _sites(conn, site_id)
        tracked = _tracked_by(conn, sites)
        found = _rivals(conn, sites)
    hosts = {s["id"]: s["host"] for s in sites}
    shared = i_ahead = they_ahead = 0
    for check in store.one_per_keyword(store.latest_checks_many(engine, list(hosts))):
        mine_all = tracked.get(check.keyword_id, set())
        beside = []  # (their row, my best among the sites that rival is linked to)
        for rival in found:
            mine_here = mine_all & _site_ids(rival)
            theirs = check.best_on(rival["host"]) if mine_here else None
            if theirs is not None:
                beside.append((theirs, _best_of_mine(check, mine_here, hosts)[0]))
        if not beside:
            continue
        if any(mine is None or theirs.position < mine.position for theirs, mine in beside):
            they_ahead += 1
        if any(mine is not None for _, mine in beside):
            shared += 1
            if all(mine is not None and mine.position < theirs.position for theirs, mine in beside):
                i_ahead += 1
    return {"shared": shared, "i_ahead": i_ahead, "they_ahead": they_ahead}


def moves(engine: Engine, site_id: int | None = None, days: int = MOVE_DAYS) -> dict:
    """What rivals did lately, newest first: their pages, then ranking moves, each counted once whichever sites watch them."""
    days = days if days in MOVE_PERIODS else MOVE_DAYS
    with engine.connect() as conn:
        sites = _sites(conn, site_id)
        tracked = _tracked_by(conn, sites)
        found = _rivals(conn, sites)
        crawls = profile.crawl_states(conn, [r["id"] for r in found])
        events: list[dict] = []
        page_changes = 0
        by_host = {rival["host"].lower(): rival for rival in found}
        if by_host:
            # Every rival at once (F85): only the newest MOVE_ROWS can be shown, so those are all that is read.
            names = {f"h{n}": host for n, host in enumerate(by_host)}
            recent = {**names, "days": days}
            where = (
                "FROM change_events e JOIN pages p ON p.id = e.page_id JOIN domains d ON d.id = e.domain_id "
                f"WHERE d.host IN ({','.join(':' + k for k in names)}) AND e.hidden = 0 AND e.detected_at > UTC_TIMESTAMP(3) - INTERVAL :days DAY"
            )
            page_changes = conn.execute(text(f"SELECT COUNT(*) {where}"), recent).scalar_one()
            changes = conn.execute(text(f"SELECT e.id, e.page_id, e.kind, e.before_value, e.after_value, e.changed_words, e.detected_at, e.summaries, p.url, d.host {where} ORDER BY e.detected_at DESC, e.id DESC LIMIT :n"), {**recent, "n": MOVE_ROWS}).mappings().all()
            events += [{"rival": by_host[r["host"].lower()], "id": r["id"], "page_id": r["page_id"], "kind": r["kind"], "at": _iso(r["detected_at"]), "url": r["url"], "before": r["before_value"], "after": r["after_value"], "changed_words": r["changed_words"], "summaries": json.loads(r["summaries"]) if isinstance(r["summaries"], str) else r["summaries"]} for r in changes if r["host"].lower() in by_host]
            change_facts.attach(conn, events)
        cutoff = conn.execute(text("SELECT UTC_TIMESTAMP(3) - INTERVAL :days DAY"), {"days": days}).scalar_one()
        now = conn.execute(text("SELECT UTC_TIMESTAMP(3)")).scalar_one()
    history = store.history_many(engine, [s["id"] for s in sites])
    start = _iso(cutoff)
    ranking_moves = 0
    rank = {"total": 0, "counted": 0, "up": 0, "down": 0, "ai": 0, "engines": {}, "fresh_days": FRESH_GOOGLE_DAYS}
    fresh_from = _iso(now - timedelta(days=FRESH_GOOGLE_DAYS))
    for rival in found:
        linked = _site_ids(rival)
        theirs = [check for check in history if tracked.get(check.keyword_id, set()) & linked]
        recent = [{"rival": rival, **event} for event in profile._ranking_timeline(theirs, rival["host"], [s["host"] for s in rival["sites"]]) if event["at"] >= start]
        ranking_moves += len(recent)
        for event in recent:
            _count_rank_move(rank, event, fresh_from)
        events += recent
    events.sort(key=lambda e: e["at"], reverse=True)
    events = events[:MOVE_ROWS]
    _attach_my_pages(engine, sites, events)
    rankings = _ranking_changes(engine, sites, tracked, found, history, cutoff)
    return {
        # rankings: one row per keyword whose ranking moved in the period, mine or a competitor's (owner, 2026-12-28: the
        # Competitors screen lists ranking changes, each with when it was last checked and my own edits before the move).
        "rankings": rankings[:RANKING_ROWS], "rankings_total": len(rankings),
        # total: what "Changes" counts. Their page changes, plus ranking moves only from a fresh Google check (expert test
        # 2026-12-05, M5: 1,621 of 1,886 "changes" were DuckDuckGo moves). Rank moves keep their own count (rank_moves) and
        # tab; all: every row there is, for "N of M" when the list is cut at MOVE_ROWS.
        "sites": sites, "days": days, "periods": list(MOVE_PERIODS), "total": page_changes + rank["counted"], "all": page_changes + ranking_moves,
        "page_changes": page_changes, "rank_moves": rank, "moves": events,
        "blocked": sorted(r["host"] for r in found if crawls[r["id"]]["status"] == "blocked"),
        "not_started": sorted(r["host"] for r in found if crawls[r["id"]]["status"] != "blocked" and not crawls[r["id"]].get("baseline_done")),
    }


RANKING_ROWS = 500
MY_EDIT_ROWS = 5000


def _ranking_changes(engine: Engine, sites: list[dict], tracked: dict[int, set[int]], found: list[dict], history: list[store.Check], cutoff) -> list[dict]:
    """Per keyword, where I and each competitor stood at the start of the period and where we stand in the latest check.

    Only two checks of the same tool, place and depth are compared (as everywhere). The start is the last check before the
    period began, else the first one inside it. A keyword whose latest check is older than the period has no move in it.
    A keyword checked by two tools speaks through the one checked last. `checked_at` is that latest check: the ranking's
    last update. `my_edits` are the changes the page reader saw on my ranking page between the two checks."""
    hosts = {s["id"]: s["host"] for s in sites}
    series: dict[tuple, list[store.Check]] = {}
    for check in history:  # oldest first
        if tracked.get(check.keyword_id):
            series.setdefault((check.target_id, check.tool, check.real_location, check.depth), []).append(check)
    newest: dict[int, list[store.Check]] = {}
    for checks in series.values():
        held = newest.get(checks[-1].keyword_id)
        if held is None or checks[-1].checked_at > held[-1].checked_at:
            newest[checks[-1].keyword_id] = checks
    rows = []
    for checks in newest.values():
        last = checks[-1]
        if len(checks) < 2 or last.checked_at < cutoff:
            continue
        before = [c for c in checks[:-1] if c.checked_at < cutoff]
        first = before[-1] if before else checks[0]
        mine_all = tracked[last.keyword_id]
        was, _ = _best_of_mine(first, mine_all, hosts)
        now, now_site = _best_of_mine(last, mine_all, hosts)
        moved = []
        for rival in found:
            if not mine_all & _site_ids(rival):
                continue
            theirs_was, theirs_now = first.best_on(rival["host"]), last.best_on(rival["host"])
            a, b = theirs_was.position if theirs_was else None, theirs_now.position if theirs_now else None
            if a != b:
                moved.append({"id": rival["id"], "host": rival["host"], "display": rival["display"], "from": a, "to": b, "url": (theirs_now or theirs_was).url, "site_id": min(mine_all & _site_ids(rival))})
        mine = {"from": was.position if was else None, "to": now.position if now else None, "url": (now or was).url if (now or was) else None,
                "host": hosts[now_site] if now_site else hosts[min(mine_all)], "site_id": now_site or min(mine_all)}
        if mine["from"] == mine["to"] and not moved:
            continue
        # The competitors that passed me, or that I passed, lead; then the biggest moves.
        moved.sort(key=lambda r: (-_places(r["from"], r["to"], last.depth), r["host"]))
        rows.append({
            "keyword_id": last.keyword_id, "keyword": last.keyword, "country": last.country, "engine": last.engine, "tool": last.tool, "location": last.real_location,
            "depth": last.depth, "checked_at": _iso(last.checked_at), "since": _iso(first.checked_at), "mine": mine, "rivals": moved, "my_edits": [],
        })
    _attach_my_edits(engine, sites, rows)
    # My own moves first, the biggest first; then the keywords where only competitors moved, the most movers first.
    rows.sort(key=lambda r: (-_places(r["mine"]["from"], r["mine"]["to"], r["depth"]), -len(r["rivals"]), r["keyword"].casefold(), r["country"]))
    return rows


def _places(a: int | None, b: int | None, depth: int) -> int:
    """How far a ranking moved, in places; coming into or falling out of the results checked counts from just past them."""
    out = (depth or 10) + 1
    return abs((a if a is not None else out) - (b if b is not None else out))


def _attach_my_edits(engine: Engine, sites: list[dict], rows: list[dict]) -> None:
    """Each row gets the edits seen on my ranking page between its two checks, newest first: what I changed before the move."""
    held = [r for r in rows if r["mine"]["url"]]
    if not held or not sites:
        return
    marks = ",".join(str(int(s["id"])) for s in sites)
    with engine.connect() as conn:
        found = conn.execute(text(
            "SELECT e.id, e.kind, e.detected_at, e.changed_words, p.url FROM sites s JOIN domains d ON d.host = s.host "
            "JOIN change_events e ON e.domain_id = d.id JOIN pages p ON p.id = e.page_id "
            f"WHERE s.id IN ({marks}) AND e.hidden = 0 AND e.detected_at >= :since ORDER BY e.detected_at DESC, e.id DESC LIMIT :n"
        ), {"since": min(r["since"] for r in held)[:19].replace("T", " "), "n": MY_EDIT_ROWS}).mappings().all()
    by_page: dict[str, list[dict]] = {}
    for e in found:
        by_page.setdefault(_path_key(e["url"]), []).append({"id": e["id"], "kind": e["kind"], "at": _iso(e["detected_at"]), "changed_words": e["changed_words"], "url": e["url"]})
    for row in held:
        row["my_edits"] = [e for e in by_page.get(_path_key(row["mine"]["url"]), []) if row["since"] <= e["at"] <= row["checked_at"]]


FRESH_GOOGLE_DAYS = 7  # a Google check this recent can put its ranking moves in the Changes total
UP_KINDS, DOWN_KINDS = ("rank_up", "rank_new"), ("rank_down", "rank_lost")


def _count_rank_move(rank: dict, event: dict, fresh_from: str) -> None:
    """Adds one ranking or AI Overview move to the counts: by engine (the chips name it), and to "counted" when a fresh
    Google check found it. Counted over every move, not the MOVE_ROWS sent, so All sites never shows fewer than one site."""
    rank["total"] += 1
    engine_name = event.get("engine") or ""
    per = rank["engines"].setdefault(engine_name, {"up": 0, "down": 0, "ai": 0})
    side = "up" if event["kind"] in UP_KINDS else "down" if event["kind"] in DOWN_KINDS else "ai"
    rank[side] += 1
    per[side] += 1
    event["counted"] = engine_name == "google" and (event.get("at") or "") >= fresh_from
    if event["counted"]:
        rank["counted"] += 1


MINOR_KINDS = ("meta", "schema")  # the description under the result and structured data: rarely what moves a ranking


def is_minor(event: dict) -> bool:
    """A change a reader can skip at first: a tag few people see, or a text edit of a few words."""
    if event["kind"] in MINOR_KINDS:
        return True
    words = event.get("changed_words")
    return event["kind"] == "content" and words is not None and words < SMALL_EDIT_WORDS


def _attach_my_pages(engine: Engine, sites: list[dict], events: list[dict]) -> None:
    """Why a change matters to me (2026-11-20, "show the data so I can decide"): each row gets `my_page`, the page of mine it
    competes with and that page's Google clicks, and `minor`. A page change competes through its Page vs page pair (the pair
    sharing the most keywords speaks for the page, as on Today); a ranking move through my best page in the same check."""
    if not events or not sites:
        return
    hosts = {s["id"]: s["host"] for s in sites}
    site_of = {_host_key(host): site for site, host in hosts.items()}
    marks = ",".join(str(int(i)) for i in hosts)
    with engine.connect() as conn:
        pairs = conn.execute(text(
            f"SELECT id, site_id, my_url, their_url FROM page_pairs WHERE hidden = 0 AND site_id IN ({marks}) ORDER BY shared_keywords DESC, id"
        )).mappings().all()
        clicks = weight.page_clicks(conn, list(hosts), _path_key)
    beside: dict[str, dict] = {}
    for pair in pairs:
        beside.setdefault(_path_key(pair["their_url"]), pair)

    def mine(site: int, url: str, pair_id: int | None = None) -> dict:
        seen = clicks.get(site, {}).get(_path_key(url))
        return {"url": url, "host": hosts[site], "site_id": site, "pair_id": pair_id, "clicks": seen["clicks"] if seen else None, "clicks_before": seen["before"] if seen else None}

    for event in events:
        event["minor"] = is_minor(event)
        if event["kind"].startswith(("rank_", "ai_")):
            best = event.get("mine") or {}
            site = site_of.get(_host_key(best.get("host") or ""))
            event["my_page"] = mine(site, best["url"]) if site and best.get("url") else None
        else:
            pair = beside.get(_path_key(event["url"])) if event.get("url") else None
            event["my_page"] = mine(pair["site_id"], pair["my_url"], pair["id"]) if pair else None


def _host_key(host: str) -> str:
    return host.lower().removeprefix("www.")


def _path_key(url: str) -> str:
    """One page however it's spelled: http or https, www or not, a last slash or not. Search Console's addresses, a pair's
    and a change's all meet on this."""
    return pairs_mod._page_id(url).rstrip("/")


def links(engine: Engine, site_id: int | None = None) -> dict:
    """Domains linking to my rivals and not to me. Quality is per site: good for one can be flagged for another, so each keeps its own state."""
    with engine.connect() as conn:
        sites = _sites(conn, site_id)
    merged: dict[str, dict] = {}
    with_data, rival_ids = set(), set()
    every_rival: dict[int, dict] = {}
    for site in sites:
        report = gaps._all_gaps(engine, site["id"])
        for competitor in report["competitors"]:
            rival_ids.add(competitor["id"])
            every_rival[competitor["id"]] = {"id": competitor["id"], "host": competitor["host"]}
            if competitor["has_data"]:
                with_data.add(competitor["id"])
        for gap in report["everything"]:
            entry = merged.setdefault(gap["domain"], {
                "domain": gap["domain"], "display": gap["display"], "title": gap["title"], "sample_url": gap["sample_url"], "rivals": {}, "sites": [],
                "authority": None, "authority_label": None, "top_percent": gap["top_percent"], "cc_rank": gap["cc_rank"], "sources": set(), "is_competitor": False,
                "app_flag": None, "auto_authority": gap["auto_authority"], "auto_authority_label": gap["auto_authority_label"], "authority_by_hand": gap["authority_by_hand"], "edit": gap["edit"],
            })
            for competitor in gap["competitors"]:
                entry["rivals"][competitor["id"]] = {"id": competitor["id"], "host": competitor["host"]}
            if gap["authority"] is not None:
                entry.setdefault("scores", []).append((gap["authority"], gap["authority_label"]))
            entry.setdefault("follows", []).append(gap["followed"])
            entry["sources"].update(gap["sources"])
            entry["is_competitor"] = entry["is_competitor"] or gap["is_competitor"]
            entry["app_flag"] = entry["app_flag"] or gap.get("app_flag")
            entry["sites"].append({
                "id": site["id"], "host": site["host"], "quality": gap["quality"], "reason_words": gap["reason_words"], "flagged_by": gap["flagged_by"],
                "in_consideration": gap["in_consideration"], "lost_link": gap["lost_link"], "kept": gap["kept"], "old_link": gap["old_link"],
            })
    gaps.pick_scores(merged.values())  # one tool's score per domain, never the biggest number of any tool (SEO review #7)
    for entry in merged.values():
        entry["followed"] = gaps.merge_followed(entry.pop("follows", []))
    everything = [
        {**entry, "rivals": sorted(entry["rivals"].values(), key=lambda r: r["host"]), "rival_count": len(entry["rivals"]), "sources": sorted(entry["sources"])}
        for entry in merged.values()
    ]
    with engine.connect() as conn:
        gap_relevance.mark(everything, gap_relevance.topic_words(conn, [s["id"] for s in sites]))
    scale = gaps.order_by_scale(everything, "rival_count")
    has = lambda gap, state: any(s["quality"] == state for s in gap["sites"])  # noqa: E731
    # A domain good for a site only through links last seen 6+ months before their file (gaps.old_link) is probably gone: it
    # is counted apart, as on Link gaps, and listed only when asked for (final re-check 2026-11-18, 3.4).
    current = lambda gap: any(s["quality"] == quality.GOOD and not s["old_link"] for s in gap["sites"])  # noqa: E731
    good = [g for g in everything if current(g)]
    old = [g for g in everything if not current(g) and has(g, quality.GOOD)]
    flagged = [g for g in everything if not has(g, quality.GOOD) and has(g, quality.SPAM)]
    return {
        "sites": sites, "gaps": good[:LINK_ROWS], "old": old[:LINK_ROWS], "flagged": flagged[:LINK_ROWS],
        "funnel": {"found": len(everything), "good": len(good), "old": len(old), "flagged": len(flagged), "checking": len(everything) - len(good) - len(old) - len(flagged),
                   "shared": sum(1 for g in good if g["rival_count"] >= 2),
                   # Good by the file's score, but the app's own check flagged them: never counted or listed as "good" on the
                   # dashboards (C3, expert test 2026-12-05). The Link gaps tab shows them with the flag.
                   "app_flagged": sum(1 for g in good if g["app_flag"])},
        "score_scale": scale, "rivals_total": len(rival_ids), "rivals_with_data": len(with_data), "rivals": sorted(every_rival.values(), key=lambda r: r["host"]),
    }
