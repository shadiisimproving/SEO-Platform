"""Automatic keyword checks with the main tool (owner, 2026-12-07): "an option for keywords to be checked automatically with
the main tool once per week, or once per day".

Who is checked: each site has a setting for its keywords (sites.keyword_auto: off, daily or weekly), and one keyword can
take its own (site_keywords.auto_check; NULL follows the site). A keyword is due when the main tool has no fresh result for
it on the site's engines: Daily after DAILY_HOURS, Weekly after WEEKLY_HOURS.

How: from collect-due (hourly cron), at most one run a day per site (its token names the day), with the main tool alone, as
an ordinary Refresh run started by "Scheduled", so the Keywords tray follows it and Stop works. Engines: the ones the
site's keywords are already checked on that the main tool searches. DuckDuckGo stays with its own free daily check
(seo/serp/auto_ddg.py). No main tool chosen: nothing runs, and the screen says why.

Money: free searches first, as in every run. Paid searches only within the month's limit (serp_settings auto_check_limit,
dollars, held as a run's limit is: euros at connections.EUR_IN_USD), and only for a tool whose own paid switch is on. The
limit is shared by every site: what this month's scheduled runs spent, and what running ones may still spend, is held
back. 0: free searches only.
"""
from __future__ import annotations

from datetime import datetime, timezone
from decimal import Decimal

from sqlalchemy import Engine, bindparam, text

from seo.core.errors import Conflict, NotFound, Refused
from seo.serp import connections, refresh

BY = "Scheduled"
CHOICES = ("off", "daily", "weekly")
DAILY_HOURS = 20  # a little under a day, so the hourly pass doesn't slip a day each time
WEEKLY_HOURS = 156  # six and a half days, for the same reason
DEPTH = 10  # the Refresh dialog's default: checks are only compared at the same depth
AUTO_ENGINES = ("google", "bing", "yandex")  # DuckDuckGo has its own daily free check


def _now() -> datetime:
    return datetime.now(timezone.utc)


def _choice(value) -> str:
    if value not in CHOICES:
        raise Refused("Choose Off, Daily or Weekly.")
    return value


def _own_site(conn, site_id: int) -> dict:
    row = conn.execute(text("SELECT id, host, keyword_auto FROM sites WHERE id = :s AND kind = 'own'"), {"s": site_id}).mappings().first()
    if row is None:
        raise NotFound("That website doesn't exist.")
    return dict(row)


# ---- the settings -----------------------------------------------------------------------------------------------------

def set_site(engine: Engine, site_id: int, value) -> str:
    value = _choice(value)
    with engine.begin() as conn:
        _own_site(conn, site_id)
        conn.execute(text("UPDATE sites SET keyword_auto = :v WHERE id = :s"), {"v": value, "s": site_id})
    return value


def set_keywords(engine: Engine, site_id: int, keyword_ids, value) -> int:
    """These keywords' own choice on this site. "site" puts them back on the site's setting."""
    if not isinstance(keyword_ids, list) or not keyword_ids or any(type(k) is not int for k in keyword_ids):
        raise Refused("Choose at least one keyword.")
    stored = None if value == "site" else _choice(value)
    with engine.begin() as conn:
        _own_site(conn, site_id)
        return conn.execute(
            text("UPDATE site_keywords SET auto_check = :v WHERE site_id = :s AND keyword_id IN :ids").bindparams(bindparam("ids", expanding=True)),
            {"v": stored, "s": site_id, "ids": list(dict.fromkeys(keyword_ids))},
        ).rowcount


def limit(engine: Engine) -> Decimal:
    return Decimal(connections.get_setting(engine, "auto_check_limit") or "0")


def month_spent(engine: Engine) -> tuple[Decimal, Decimal]:
    """This month's scheduled runs: what they spent, and what the ones still running may yet spend (held back)."""
    with engine.connect() as conn:
        row = conn.execute(
            text(
                "SELECT COALESCE(SUM(spent), 0) AS spent, "
                "COALESCE(SUM(CASE WHEN status IN ('queued', 'running') AND allow_paid = 1 THEN GREATEST(COALESCE(paid_cap, 0) - spent, 0) END), 0) AS held "
                "FROM rank_runs WHERE by_name = :by AND created_at >= DATE_FORMAT(UTC_DATE(), '%Y-%m-01')"
            ),
            {"by": BY},
        ).mappings().first()
    return Decimal(str(row["spent"])), Decimal(str(row["held"]))


# ---- what's due -------------------------------------------------------------------------------------------------------

def _engines(conn, site_id: int, main: str) -> list[str]:
    """The site's engines the main tool searches: the ones its keywords are already checked on, else Google."""
    searches = set(getattr(connections.TOOLS[main].cls, "engines", ())) & set(AUTO_ENGINES)
    used = {row[0] for row in conn.execute(
        text("SELECT DISTINCT t.engine FROM serp_targets t JOIN site_keywords sk ON sk.keyword_id = t.keyword_id WHERE sk.site_id = :s AND t.device = 'desktop'"),
        {"s": site_id},
    ).all()}
    chosen = [name for name in AUTO_ENGINES if name in searches and name in used]
    return chosen or (["google"] if "google" in searches else [])


def due(engine: Engine, site_id: int, main: str, engines: list[str]) -> list[int]:
    """This site's keywords whose own or inherited choice is Daily or Weekly and whose main-tool result on one of these
    engines is missing or older than that, the longest waiting first."""
    if not engines:
        return []
    with engine.connect() as conn:
        every = {row[0]: row[1] for row in conn.execute(
            text("SELECT sk.keyword_id, COALESCE(sk.auto_check, s.keyword_auto) FROM site_keywords sk JOIN sites s ON s.id = sk.site_id WHERE sk.site_id = :s"),
            {"s": site_id},
        ).all()}
        last = {(row[0], row[1]): row[2] for row in conn.execute(
            text(
                "SELECT t.keyword_id, t.engine, MAX(c.checked_at) FROM site_keywords sk JOIN serp_targets t ON t.keyword_id = sk.keyword_id "
                "JOIN serp_checks c ON c.target_id = t.id WHERE sk.site_id = :s AND t.engine IN :engines AND t.device = 'desktop' "
                "AND c.tool = :tool AND c.status IN ('ok', 'suspect') GROUP BY t.keyword_id, t.engine"
            ).bindparams(bindparam("engines", expanding=True)),
            {"s": site_id, "tool": main, "engines": engines},
        ).all()}
    now = _now().replace(tzinfo=None)
    out = []
    for keyword_id, choice in every.items():
        hours = DAILY_HOURS if choice == "daily" else WEEKLY_HOURS if choice == "weekly" else None
        if hours is None:
            continue
        seen = [last.get((keyword_id, name)) for name in engines]
        oldest = None if None in seen else min(seen)  # an engine the main tool never checked makes it due
        if oldest is None or (now - oldest).total_seconds() >= hours * 3600:
            out.append((oldest or datetime.min, keyword_id))
    return [keyword_id for _, keyword_id in sorted(out)]


# ---- the hourly pass --------------------------------------------------------------------------------------------------

def queue_site(engine: Engine, site_id: int) -> dict | None:
    """Start today's scheduled check of this site's due keywords. None when nothing started; it never raises for that."""
    main = connections.main_tool(engine)
    if not main or main not in connections.TOOLS:
        return None
    with engine.connect() as conn:
        engines = _engines(conn, site_id, main)
    keyword_ids = due(engine, site_id, main, engines)
    if not keyword_ids:
        return None
    spent, held = month_spent(engine)
    room = min(limit(engine) - spent - held, Decimal(1000))
    body = {"keyword_ids": keyword_ids, "engines": engines, "depth": DEPTH, "mode": "pick", "picked": [main], "site_id": site_id,
            "include_recent": True, "token": f"auto-main-{site_id}-{_now():%Y%m%d}"}
    if room >= Decimal("0.01"):
        body.update(allow_paid=True, paid_cap=str(room.quantize(Decimal("0.01"))))
    try:
        run = refresh.start(engine, body, BY)
    except (Refused, Conflict):  # being checked already, or no tool can run
        return None
    return None if run.get("repeat") else run


def enqueue_due(engine: Engine) -> list[int]:
    """Today's scheduled checks, for each of my sites with a keyword on Daily or Weekly. Safe to call as often as cron likes."""
    with engine.connect() as conn:
        sites = [row[0] for row in conn.execute(
            text(
                "SELECT s.id FROM sites s WHERE s.kind = 'own' AND EXISTS (SELECT 1 FROM site_keywords sk WHERE sk.site_id = s.id "
                "AND COALESCE(sk.auto_check, s.keyword_auto) IN ('daily', 'weekly')) ORDER BY s.id"
            )
        ).all()]
    return [site_id for site_id in sites if queue_site(engine, site_id)]


# ---- what the Keywords screen shows -----------------------------------------------------------------------------------

def status(engine: Engine, site_id: int) -> dict:
    """The site's setting, how many keywords follow which choice, the main tool, the month's money and the last run."""
    main = connections.main_tool(engine)
    with engine.connect() as conn:
        site = _own_site(conn, site_id)
        counts = {row["every"]: row["n"] for row in conn.execute(
            text("SELECT COALESCE(sk.auto_check, s.keyword_auto) AS every, COUNT(*) AS n FROM site_keywords sk JOIN sites s ON s.id = sk.site_id WHERE sk.site_id = :s GROUP BY every"),
            {"s": site_id},
        ).mappings()}
        own = conn.execute(text("SELECT COUNT(*) FROM site_keywords WHERE site_id = :s AND auto_check IS NOT NULL"), {"s": site_id}).scalar()
        last = conn.execute(
            text("SELECT id, status, created_at, finished_at, total, stop_reason FROM rank_runs WHERE site_id = :s AND by_name = :by ORDER BY id DESC LIMIT 1"),
            {"s": site_id, "by": BY},
        ).mappings().first()
        engines = _engines(conn, site_id, main) if main in connections.TOOLS else []
    spent, held = month_spent(engine)
    return {
        "site": site["keyword_auto"], "main_tool": main or None, "engines": engines,
        "counts": {choice: int(counts.get(choice, 0)) for choice in CHOICES}, "own_choice": int(own or 0),
        "limit": float(limit(engine)), "spent": float(spent), "held": float(held),
        "last_run": None if last is None else {
            "id": last["id"], "status": last["status"], "total": last["total"], "stop_reason": last["stop_reason"],
            "at": last["created_at"].replace(tzinfo=timezone.utc).isoformat() if last["created_at"] else None,
        },
    }


def choices(engine: Engine, site_id: int | None) -> dict[int, str]:
    """keyword_id → its own choice on this site (only those with one), for the Keywords rows."""
    if site_id is None:
        return {}
    with engine.connect() as conn:
        return {row[0]: row[1] for row in conn.execute(
            text("SELECT keyword_id, auto_check FROM site_keywords WHERE site_id = :s AND auto_check IS NOT NULL"), {"s": site_id}
        ).all()}
