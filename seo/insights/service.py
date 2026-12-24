"""Reading findings for the Insights screen and Today, and the owner's choices on them (Not useful)."""
from __future__ import annotations

import json
from datetime import date, timedelta

from sqlalchemy import Engine, bindparam, text

from seo.accounts import access
from seo.collectors.common import digest
from seo.core.errors import NotFound, Refused
from seo.insights import rules

GROUPS = ("first", "changed", "decline", "wins", "leads", "technical", "impact", "mix")
# The screen's three tabs (owner, 2026-12-24), each a question; the groups above stay as stored (search_findings.grp) and
# as filters inside a tab. Every finding is in exactly one tab:
#   falling  what lost clicks: everything in What changed and Slow decline, and the losses (LOSS_KINDS) of the other groups
#   win      what can be won: the rest of Quick wins, Leads, Technical and Rank and clicks
#   worked   did my fixes work: the results of done tasks and dated notes (impact)
TABS = ("falling", "win", "worked")
FIRST_SHOWN = 15
LIST_ROWS = 300
UNCERTAIN_SQL = "COALESCE(JSON_VALUE(f.evidence, '$.uncertain'), 'false') = 'true'"

# Findings that restate the site's own change (a country, brand searches, one day, data gaps): their clicks are already in
# the findings about its queries and pages, so the total at stake leaves them out.
SITE_WIDE = frozenset({"change", "segment", "brand_split", "odd_day", "data_gaps", "long_drop"})
# Findings about clicks already lost; the rest are clicks that could be won.
LOSS_KINDS = frozenset({"page_down", "dropped_out", "query_down", "ctr_drop", "decay", "slide", "shown_broken", "lead_page", "rank_drop", "rival_passed", "page_switch"})
# Kinds that count no clicks a month by design (their "Clicks a month" shows "—"), with the site-wide ones, whose clicks
# are left out of the totals. They can't be judged by clicks, so their severity says whether they are small.
NO_STAKE = SITE_WIDE | frozenset({"duplicate", "wrong_domain", "no_leads", "questions", "track", "page_up", "rank_rise", "no_demand", "task_result", "note_result"})

_TAB_SQL = {
    "falling": "AND f.grp <> 'impact' AND (f.grp IN ('changed', 'decline') OR f.kind IN :loss) ",
    "win": "AND f.grp NOT IN ('changed', 'decline', 'impact') AND f.kind NOT IN :loss ",
    "worked": "AND f.grp = 'impact' ",
}
# A smaller finding (rules.LIST_MIN_STAKE): its kind counts clicks and it is worth under 10 a month, or its kind counts
# none and it is only information. Never one that raises an alert (big), and never the result of a task or note.
_SMALL_SQL = "(f.severity <> 'big' AND f.grp <> 'impact' AND ((f.kind IN :nostake AND f.severity = 'info') OR (f.kind NOT IN :nostake AND f.at_stake < :min_stake)))"


def tab_of(row) -> str:
    """The tab a finding is listed under: the same rule as _TAB_SQL, for rows already read."""
    if row["grp"] == "impact":
        return "worked"
    return "falling" if row["grp"] in ("changed", "decline") or row["kind"] in LOSS_KINDS else "win"


def is_small(row) -> bool:
    """The same rule as _SMALL_SQL, for rows already read."""
    if row["severity"] == "big" or row["grp"] == "impact":
        return False
    if row["kind"] in NO_STAKE:
        return row["severity"] == "info"
    return float(row["at_stake"] or 0) < rules.LIST_MIN_STAKE


def _sites(engine: Engine, site_id) -> list[int]:
    with engine.connect() as conn:
        if site_id in (None, "", "all"):
            return access.own_site_ids(conn)  # "all sites" is all of *their* sites
        try:
            wanted = int(site_id)
        except (TypeError, ValueError) as exc:
            raise Refused("That site isn't one of yours.") from exc
        if not conn.execute(text("SELECT 1 FROM sites WHERE id = :i AND kind = 'own'"), {"i": wanted}).first():
            raise Refused("That site isn't one of yours.")
        access.require_site(wanted)  # chosen access: one of their sites
        return [wanted]


def _row(row) -> dict:
    evidence = row["evidence"] if isinstance(row["evidence"], dict) else json.loads(row["evidence"] or "{}")
    return {
        "id": row["id"], "key": row["finding_key"], "site_id": row["site_id"], "host": row["host"], "kind": row["kind"], "group": row["grp"],
        "query": row["query"], "page": row["page"], "severity": row["severity"], "at_stake": row["at_stake"], "status": row["status"],
        "evidence": evidence, "data_through": row["data_through"].isoformat() if row["data_through"] else None,
        "first_seen": row["first_seen"].isoformat() + "Z", "task": row.get("task_status"),
    }


_SELECT = (
    "SELECT f.*, s.host, (SELECT t.status FROM tasks t WHERE t.deleted_at IS NULL AND JSON_UNQUOTE(JSON_EXTRACT(t.source, '$.type')) = 'search' "
    "AND JSON_UNQUOTE(JSON_EXTRACT(t.source, '$.key')) = f.finding_key ORDER BY t.id DESC LIMIT 1) task_status "
    "FROM search_findings f JOIN sites s ON s.id = f.site_id "
)


def _fetch(engine: Engine, where: str, values: dict, lists: tuple[str, ...] = ()) -> list[dict]:
    statement = text(_SELECT + where)
    for name in ("sites", *lists):
        statement = statement.bindparams(bindparam(name, expanding=True))
    with engine.connect() as conn:
        return [_row(r) for r in conn.execute(statement, values).mappings().all()]


def _one_per_subject(rows: list[dict]) -> list[dict]:
    """To do first names each query or page once: its biggest finding, with the others counted on it."""
    kept, by_subject = [], {}
    for row in rows:
        subject = (row["site_id"], row["query"] or row["page"] or row["key"])
        if subject in by_subject:
            by_subject[subject]["also"].append(row["kind"])
            continue
        row["also"] = []
        by_subject[subject] = row
        kept.append(row)
    return kept


def listing(engine: Engine, site_id, group: str = "first", status: str = "open", small: bool = False) -> dict:
    """One tab (TABS) or one stored group (GROUPS) of findings. Open findings leave the smaller ones out (rules.LIST_MIN_STAKE):
    `hidden` says how many, and with `small` they come too, apart, in `smaller`. The other states list everything."""
    if group not in GROUPS and group not in TABS:
        raise Refused("That isn't a group of insights.")
    if status not in ("open", "dismissed", "gone", "done"):
        raise Refused("That isn't a state of an insight.")
    sites = _sites(engine, site_id)
    if not sites:
        return {"group": group, "rows": [], "counts": {}, "summary": None, "hidden": 0, "min_stake": rules.LIST_MIN_STAKE}
    where = "WHERE f.site_id IN :sites AND f.status = :st AND f.kind <> 'change' "
    values = {"sites": sites, "st": status}
    lists: tuple[str, ...] = ()
    if group in TABS:
        where += _TAB_SQL[group]
        if ":loss" in _TAB_SQL[group]:
            values["loss"], lists = sorted(LOSS_KINDS), ("loss",)
    elif group == "first":
        where += "AND f.severity <> 'info' "
    else:
        where += "AND f.grp = :g "
        values["g"] = group
    # A drop that could be chance comes last, whatever its clicks at stake.
    order = f"ORDER BY {UNCERTAIN_SQL}, f.at_stake DESC, f.id LIMIT {LIST_ROWS}"
    hidden, smaller = 0, None
    if status == "open":
        small_values = {**values, "nostake": sorted(NO_STAKE), "min_stake": rules.LIST_MIN_STAKE}
        rows = _fetch(engine, where + f"AND NOT {_SMALL_SQL} " + order, small_values, (*lists, "nostake"))
        if small:
            smaller = _fetch(engine, where + f"AND {_SMALL_SQL} " + order, small_values, (*lists, "nostake"))
            hidden = len(smaller)
        if smaller is None or len(smaller) >= LIST_ROWS:  # the count is the true one, past what a list holds
            statement = text(f"SELECT COUNT(*) FROM search_findings f {where}AND {_SMALL_SQL}")
            for name in ("sites", *lists, "nostake"):
                statement = statement.bindparams(bindparam(name, expanding=True))
            with engine.connect() as conn:
                hidden = int(conn.execute(statement, small_values).scalar() or 0)
    else:
        rows = _fetch(engine, where + order, values, lists)
    if group == "first":
        rows = _one_per_subject(rows)[:FIRST_SHOWN]
    found = {
        "group": group, "status": status, "rows": rows, "counts": counts(engine, sites), "summary": summary(engine, sites),
        "hidden": hidden, "min_stake": rules.LIST_MIN_STAKE,
    }
    if smaller is not None:
        found["smaller"] = smaller
    if group == "mix":
        from seo.insights import mix

        found["coverage"] = mix.coverage(engine, sites)
    return found


def stake_total(rows) -> float:
    """Clicks a month at stake, each lost or winnable click counted once (code review F7).

    Several findings can be about the same clicks: a page losing clicks, its main query losing places, the same query
    "close to the top 3", the page "bringing leads". So each query counts once, at its biggest estimate; a page counts
    once, at the bigger of its own biggest estimate and the sum of its queries' ones; site-wide findings count nothing.
    """
    queries: dict = {}
    pages: dict = {}
    for row in rows:
        stake, kind = float(row["at_stake"] or 0), row["kind"]
        if kind in SITE_WIDE or stake <= 0:
            continue
        site = row["site_id"]
        if row["query"]:
            key = (site, row["query"])
            if key not in queries or stake > queries[key][0]:
                queries[key] = (stake, row["page"])
        else:
            key = (site, row["page"] or row.get("finding_key") or kind)
            pages[key] = max(stake, pages.get(key, 0.0))
    by_page: dict = {}
    total = 0.0
    for (site, _query), (stake, page) in queries.items():
        if page:
            by_page[(site, page)] = by_page.get((site, page), 0.0) + stake
        else:
            total += stake
    for key in set(by_page) | set(pages):
        total += max(by_page.get(key, 0.0), pages.get(key, 0.0))
    return total


def _stake_rows(engine: Engine, sites: list[int], where: str) -> list[dict]:
    statement = text(
        f"SELECT site_id, kind, grp, query, page, finding_key, at_stake, severity FROM search_findings WHERE site_id IN :sites AND status = 'open' AND kind <> 'change' {where}"
    ).bindparams(bindparam("sites", expanding=True))
    with engine.connect() as conn:
        return [dict(r) for r in conn.execute(statement, {"sites": sites}).mappings().all()]


# Good news: its going away is no work done, so "Went away by themselves" leaves it out.
GOOD_NEWS = frozenset({"page_up", "rank_rise", "unstable", "task_result", "note_result"})
# A task made from the finding and marked done: a finding that then went away was fixed by someone, not by itself.
_DONE_TASK = (
    "EXISTS (SELECT 1 FROM tasks t WHERE t.deleted_at IS NULL AND t.status = 'done' AND JSON_UNQUOTE(JSON_EXTRACT(t.source, '$.type')) = 'search' "
    "AND JSON_UNQUOTE(JSON_EXTRACT(t.source, '$.key')) = g.finding_key)"
)

def recover_and_win(rows: list[dict]) -> tuple[int, int]:
    """The two figures on top. A query or page counted as a loss isn't counted again as something to win."""
    lost = [r for r in rows if r["kind"] in LOSS_KINDS]
    taken = {(r["site_id"], r["query"]) for r in lost if r["query"]} | {(r["site_id"], r["page"]) for r in lost if r["page"]}
    win = [r for r in rows if r["kind"] not in LOSS_KINDS and (r["site_id"], r["query"]) not in taken and (r["site_id"], r["page"]) not in taken]
    return round(stake_total(lost)), round(stake_total(win))


def _days(engine: Engine, change: dict) -> list[dict]:
    """Clicks day by day over both periods, for the small graph beside the sentence."""
    e = change["evidence"]
    with engine.connect() as conn:
        rows = conn.execute(text("SELECT day, clicks FROM gsc_daily WHERE site_id = :s AND day BETWEEN :a AND :b ORDER BY day"), {"s": change["site_id"], "a": e["before_from"], "b": e["to"]}).mappings().all()
    return [{"day": r["day"].isoformat(), "clicks": int(r["clicks"] or 0)} for r in rows]


def counts(engine: Engine, sites: list[int]) -> dict:
    """Open findings per stored group and per tab: `open` is what the list shows, `small` the smaller findings it leaves
    out (rules.LIST_MIN_STAKE). `at_stake` stays the clicks of all of them, as the cards on top count them."""
    rows = _stake_rows(engine, sites, "")
    found: dict = {}

    def entry(mine: list[dict]) -> dict:
        small = sum(1 for r in mine if is_small(r))
        return {"open": len(mine) - small, "small": small, "at_stake": round(stake_total(mine))}

    for grp in sorted({r["grp"] for r in rows}):
        found[grp] = entry([r for r in rows if r["grp"] == grp])
    for tab in TABS:
        mine = [r for r in rows if tab_of(r) == tab]
        found[tab] = entry(mine)
        by: dict = {}  # the smaller ones by stored group, for the count under a filter (Technical, Leads, Rank and clicks)
        for r in mine:
            if is_small(r):
                by[r["grp"]] = by.get(r["grp"], 0) + 1
        found[tab]["small_by"] = by
    return found


def summary(engine: Engine, sites: list[int]) -> dict:
    """The sentence on top (the change breakdown of each site), the three numbers, and when it last ran."""
    changes = _fetch(engine, "WHERE f.site_id IN :sites AND f.kind = 'change' AND f.status IN ('open', 'dismissed', 'done')", {"sites": sites})
    # "Fixed in 30 days" counted findings that went away by themselves with the ones done: 281 gone, 0 done, 0 tasks read
    # as work done (expert test 2026-12-05, M3). Done by you is the number; went away is said apart, and good news that
    # ran out (a rank rise, an unstable search settling) isn't counted at all.
    good_news = ", ".join(f"'{kind}'" for kind in sorted(GOOD_NEWS))
    statement = text(
        "SELECT COUNT(*) n, "
        f"(SELECT COUNT(*) FROM search_findings g WHERE g.site_id IN :sites AND g.kind <> 'change' AND COALESCE(g.gone_at, g.last_seen) > UTC_TIMESTAMP(3) - INTERVAL 30 DAY "
        f"AND (g.status = 'done' OR (g.status = 'gone' AND {_DONE_TASK}))) done, "
        f"(SELECT COUNT(*) FROM search_findings g WHERE g.site_id IN :sites AND g.kind NOT IN ('change', {good_news}) AND g.status = 'gone' AND g.gone_at > UTC_TIMESTAMP(3) - INTERVAL 30 DAY "
        f"AND NOT {_DONE_TASK}) went_away, "
        "(SELECT MAX(ran_at) FROM search_finding_runs r WHERE r.site_id IN :sites AND r.error IS NULL) ran_at "
        "FROM search_findings WHERE site_id IN :sites AND status = 'open' AND kind <> 'change' AND severity <> 'info'"
    ).bindparams(bindparam("sites", expanding=True))
    with engine.connect() as conn:
        row = conn.execute(statement, {"sites": sites}).mappings().first()
        needs = {}
        for r in conn.execute(
            text("SELECT r.counts FROM search_finding_runs r JOIN (SELECT MAX(id) id FROM search_finding_runs WHERE site_id IN :sites AND error IS NULL GROUP BY site_id) last ON last.id = r.id").bindparams(bindparam("sites", expanding=True)),
            {"sites": sites},
        ).all():
            found = r[0] if isinstance(r[0], dict) else json.loads(r[0] or "{}")
            needs.update(found.get("needs") or {})
    serious = _stake_rows(engine, sites, "AND severity <> 'info'")
    to_recover, to_win = recover_and_win(serious)
    from seo.metrics import long_view

    return {
        # Google clicks far below their best 90 days (C4): pinned on the Search dashboard, as on Today.
        "long_view": [{**view, "words": long_view.words(view)} for view in long_view.for_sites(engine, sites)],
        "technical_elsewhere": technical_elsewhere(engine, sites),
        "changes": changes, "open": int(row["n"]), "at_stake": round(stake_total(serious)), "fixed": int(row["done"] or 0), "done": int(row["done"] or 0), "went_away": int(row["went_away"] or 0), "to_recover": to_recover, "to_win": to_win,
        "days": _days(engine, changes[0]) if len(changes) == 1 and changes[0]["evidence"].get("before_from") else [],
        "ran_at": row["ran_at"].isoformat() + "Z" if row["ran_at"] else None, "needs": needs, "sites": len(sites),
    }


# Health test checks that make a page broken for a searcher, as Insights → Technical reads them (technical.BROKEN).
_ELSEWHERE_CODES = ("broken_pages", "server_errors", "noindex", "canonical_elsewhere", "broken_links")


def technical_elsewhere(engine: Engine, sites: list[int]) -> dict:
    """What Insights → Technical leaves out because Google didn't show those pages this week: pages the last health test
    flags, and pages URL Inspection says aren't on Google. So the tab never says "Good news" beside a 404, a 500 and a
    noindex page (expert review 2026-11-17). A page Google showed in the last week is left out (Technical lists it
    already), and a page with several problems counts once: "pages" is the one number the tab says."""
    from seo.insights.movement import NOT_ON_GOOGLE
    from seo.metrics.service import _path  # /gone and /gone/ are one page, as on Pages

    if not sites:
        return {"pages": 0, "critical": 0, "not_indexed": 0}
    flagged: set[tuple[int, str]] = set()
    critical: set[tuple[int, str]] = set()
    not_indexed: set[tuple[int, str]] = set()
    many = lambda sql: text(sql).bindparams(*(bindparam(n, expanding=True) for n in ("sites", "codes") if f":{n}" in sql))  # noqa: E731
    with engine.connect() as conn:
        rows = conn.execute(many(
            "SELECT a.site_id, i.code, i.pages FROM health_issues i JOIN health_audits a ON a.id = i.audit_id "
            "JOIN (SELECT MAX(id) id FROM health_audits WHERE site_id IN :sites AND status = 'complete' GROUP BY site_id) last "
            "ON last.id = i.audit_id WHERE i.code IN :codes AND i.page_count > 0"
        ), {"sites": sites, "codes": list(_ELSEWHERE_CODES)}).mappings().all()
        for r in conn.execute(many(f"SELECT site_id, url FROM gsc_inspections WHERE site_id IN :sites AND {NOT_ON_GOOGLE}"), {"sites": sites}).mappings():
            not_indexed.add((r["site_id"], _path(r["url"])))
        # Shown this week: as Technical's own rule (technical.shown_broken), the last BROKEN_DAYS days of each site's page table.
        shown = {(r["site_id"], _path(r["page"])) for r in conn.execute(many(
            "SELECT p.site_id, p.page FROM gsc_page p JOIN (SELECT site_id, MAX(day) last FROM gsc_page WHERE site_id IN :sites GROUP BY site_id) e "
            f"ON e.site_id = p.site_id WHERE p.day > e.last - INTERVAL {int(rules.BROKEN_DAYS)} DAY AND p.impressions > 0 GROUP BY p.site_id, p.page_hash, p.page"
        ), {"sites": sites}).mappings()}
    for r in rows:
        pages = r["pages"] if isinstance(r["pages"], list) else json.loads(r["pages"] or "[]")
        for url in pages:
            if isinstance(url, dict):
                url = url.get("url") or url.get("page")
            if isinstance(url, str):
                flagged.add((r["site_id"], _path(url)))
                if r["code"] in ("broken_pages", "server_errors", "broken_links"):
                    critical.add((r["site_id"], _path(url)))
    away = (flagged | not_indexed) - shown
    return {"pages": len(away), "critical": len(critical & away), "not_indexed": len(not_indexed & away)}


def one(engine: Engine, finding_id: int) -> dict:
    rows = _fetch(engine, "WHERE f.id = :i AND f.site_id IN :sites", {"i": finding_id, "sites": _sites(engine, None)})
    if not rows:
        raise NotFound("That insight doesn't exist any more.")
    row = rows[0]
    row["series"] = _series(engine, row)
    row["ai"] = _ai(engine, row)
    if row["kind"] in PAGE_DETAIL_KINDS and row["page"]:
        row["detail"] = page_detail(engine, row)
    row["rivals_from"] = _rivals_from(engine, row)
    return row


def _rivals_from(engine: Engine, row: dict) -> int | None:
    """The finding whose "Who passed you" block the panel shows (itself, or the rival finding on one of its searches), else None."""
    from seo.competitors import rival_changes

    if row["kind"] not in rival_changes.KINDS and row["kind"] not in ("page_down", "query_down"):
        return None
    return rival_changes.related(engine, row)


# A page row's panel (What changed): Google's indexing answer, my own last edit, the AI Overview on its searches, a link
# to the same view in Search Console. Read fresh when the panel opens, not kept on the finding.
PAGE_DETAIL_KINDS = frozenset({"page_down", "page_up", "dropped_out"})


def page_detail(engine: Engine, row: dict) -> dict:
    from seo.backlinks import indexed

    e = row["evidence"]
    with engine.connect() as conn:
        answer = conn.execute(text("SELECT * FROM gsc_inspections WHERE site_id = :s AND url_hash = :h"), {"s": row["site_id"], "h": indexed.url_hash(row["page"])}).mappings().first()
        prop = conn.execute(text("SELECT property FROM site_sources WHERE site_id = :s AND source = 'gsc'"), {"s": row["site_id"]}).scalar()
    google = indexed.as_shown(answer) if answer else None
    return {
        "google": google, "edit": own_edit(engine, row["page"], e.get("since") or row["data_through"]),
        "aio": _aio_queries(engine, row["site_id"], [q.get("query") for q in e.get("queries") or []]),
        "console": console_link(prop, row["host"], row["page"], e, row["data_through"]),
    }


def _url_tries(url: str) -> list[str]:
    """The spellings of one address the page reader may have kept it under."""
    from urllib.parse import urlsplit

    parts = urlsplit(url)
    host, path = (parts.hostname or "").lower(), parts.path or "/"
    bare = host[4:] if host.startswith("www.") else host
    paths = dict.fromkeys([path, path.rstrip("/") or "/", path if path.endswith("/") else path + "/"])
    return list(dict.fromkeys([url, *(f"{scheme}://{h}{p}" for scheme in ("https", "http") for h in (bare, f"www.{bare}") for p in paths)]))


def own_edit(engine: Engine, page: str, since: str | None) -> dict:
    """My own page's last edit the page reader saw in the 14 days before the fall started (change_events), with what changed.
    read: whether the reader knows the page at all, so "no edit seen" is only said when it could have seen one."""
    from seo.competitors import pages

    hashes = [pages.url_hash(u) for u in _url_tries(page)]
    with engine.connect() as conn:
        page_id = conn.execute(text("SELECT id FROM pages WHERE url_hash IN :h ORDER BY last_checked_at DESC LIMIT 1").bindparams(bindparam("h", expanding=True)), {"h": hashes}).scalar()
        if page_id is None or not since:
            return {"read": page_id is not None, "since": since, "events": []}
        until = date.fromisoformat(since[:10]) + timedelta(days=1)
        rows = conn.execute(
            text(
                "SELECT kind, before_value, after_value, detected_at, changed_words FROM change_events WHERE page_id = :p AND detected_at >= :a AND detected_at < :b "
                "ORDER BY detected_at DESC LIMIT 6"
            ),
            {"p": page_id, "a": until - timedelta(days=rules.EDIT_BEFORE_DAYS + 1), "b": until},
        ).mappings().all()
    if rows:  # the last edit: every change seen on that same day
        day = rows[0]["detected_at"].date()
        rows = [r for r in rows if r["detected_at"].date() == day]
    return {
        "read": True, "since": since, "days": rules.EDIT_BEFORE_DAYS,
        "events": [{"kind": r["kind"], "before": (r["before_value"] or "")[:200], "after": (r["after_value"] or "")[:200], "at": r["detected_at"].date().isoformat(), "words": r["changed_words"]} for r in rows],
    }


def _aio_queries(engine: Engine, site_id: int, queries: list) -> dict:
    """The searches behind a page that are tracked keywords and whose last readable check saw an AI Overview (aio.py)."""
    from seo.insights import aio

    wanted = [q for q in queries if q]
    if not wanted:
        return {}
    seen = aio.states(engine, site_id)
    out = {}
    for q in wanted:
        latest = seen.get((site_id, aio._key(q)))
        if latest and latest[0]["state"] == "present":
            out[q] = {"cited": latest[0]["cited"], "checked": latest[0]["at"].date().isoformat()}
    return out


def console_link(prop: str | None, host: str, page: str, e: dict, through: str | None) -> str:
    """Search Console's Performance report on this page, last 28 days against the 28 before, like the finding."""
    from urllib.parse import quote

    resource = prop or f"sc-domain:{host}"
    params = [f"resource_id={quote(resource, safe='')}", f"page=!{quote(page, safe='')}"]
    if through:
        end = date.fromisoformat(through)
        start = end - timedelta(days=rules.PERIOD_DAYS - 1)
        before_end = start - timedelta(days=1)
        before_start = before_end - timedelta(days=rules.PERIOD_DAYS - 1)
        day = lambda d: d.strftime("%Y%m%d")  # noqa: E731
        params += [f"start_date={day(start)}", f"end_date={day(end)}", f"compare_start_date={day(before_start)}", f"compare_end_date={day(before_end)}"]
    return "https://search.google.com/search-console/performance/search-analytics?" + "&".join(params)


def _ai(engine: Engine, row: dict) -> dict:
    """What AI can write for this finding, with the provider its site uses and the answers already kept (any language)."""
    from seo.extras import ai

    provider = ai.provider_of(engine, row["site_id"])
    with engine.connect() as conn:
        held = conn.execute(text("SELECT ai FROM search_findings WHERE id = :i"), {"i": row["id"]}).scalar()
    held = json.loads(held) if isinstance(held, str) else (held or {})
    kept = {}
    for slot, answer in held.items():
        purpose, lang, by = (slot.split("|") + ["", ""])[:3]
        if by == provider and answer.get("data_through") == row["data_through"]:
            kept.setdefault(lang, {})[purpose] = answer
    return {"provider": provider, "purposes": ai.purposes_for(row["kind"]), "kept": kept}


def _series(engine: Engine, row: dict) -> list[dict]:
    """Daily clicks and impressions of what the finding is about, for its chart: 16 weeks back from the data's last day."""
    end = date.fromisoformat(row["data_through"]) if row["data_through"] else None
    if end is None:
        return []
    start = end - timedelta(days=7 * rules.DECAY_WEEKS - 1)
    if row["query"]:
        sql, values = "SELECT day, clicks, impressions, position FROM gsc_query WHERE site_id = :s AND query_hash = :h AND day BETWEEN :a AND :b ORDER BY day", {"h": digest(row["query"])}
    elif row["page"]:
        sql, values = "SELECT day, clicks, impressions, position FROM gsc_page WHERE site_id = :s AND page_hash = :h AND day BETWEEN :a AND :b ORDER BY day", {"h": digest(row["page"])}
    else:
        sql, values = "SELECT day, clicks, impressions, position FROM gsc_daily WHERE site_id = :s AND day BETWEEN :a AND :b ORDER BY day", {}
    with engine.connect() as conn:
        found = conn.execute(text(sql), {"s": row["site_id"], "a": start, "b": end, **values}).mappings().all()
    return [{"day": r["day"].isoformat(), "clicks": int(r["clicks"] or 0), "impressions": int(r["impressions"] or 0), "position": round(r["position"], 1) if r["position"] is not None else None} for r in found]


def dismiss(engine: Engine, finding_id: int, undo: bool = False) -> dict:
    with engine.begin() as conn:
        row = conn.execute(text("SELECT id, status, at_stake FROM search_findings WHERE id = :i FOR UPDATE"), {"i": finding_id}).mappings().first()
        if row is None:
            raise NotFound("That insight doesn't exist any more.")
        if undo:
            if row["status"] == "dismissed":
                conn.execute(text("UPDATE search_findings SET status = 'open', dismissed_stake = NULL WHERE id = :i"), {"i": finding_id})
        elif row["status"] == "open":
            # At least 1 click, so one that comes back from nothing still needs to reach a real number.
            conn.execute(text("UPDATE search_findings SET status = 'dismissed', dismissed_stake = :d WHERE id = :i"), {"i": finding_id, "d": max(1.0, float(row["at_stake"]))})
        else:
            raise Refused("Only an open insight can be marked as not useful.")
    return one(engine, finding_id)


def today_rows(engine: Engine, site_id: int | None) -> list[dict]:
    """The biggest open findings for Today, one per query or page. Big ones already show there as alerts, so they're left out."""
    sites = _sites(engine, site_id)
    if not sites:
        return []
    rows = _fetch(
        engine,
        f"WHERE f.site_id IN :sites AND f.status = 'open' AND f.kind <> 'change' AND f.severity = 'normal' AND f.at_stake >= {rules.TODAY_MIN_STAKE} ORDER BY f.at_stake DESC LIMIT 60",
        {"sites": sites},
    )
    return _one_per_subject(rows)[: rules.TODAY_SHOWN]
