"""The long view: are Google clicks far below where they were? (expert test 2026-12-05, C4)

The biggest fact about a site can be a fall that happened months ago and never came back (2,300–3,000 clicks a month to
400–550 from one April on). Every screen compares a period with the one just before it, so once the fall is older than
the period, nothing says it any more. This check looks further back, on Search Console's final daily totals:

- the last 90 days against the same 90 days a year earlier (52 weeks back, the same weekdays), when they are stored;
- the last 90 days against the best 90 days of the last 16 months (what Google keeps).

Far below the best (FAR_BELOW % or more, on a best stretch of at least MIN_BEST clicks) is said on Today, on the Search
dashboard and as an Insights finding: "Google clicks are 80% below Jan – Mar 2026".
"""
from __future__ import annotations

from datetime import date, timedelta

from sqlalchemy import Engine, text

WINDOW = 90  # days compared on each side
LOOK_BACK = 486  # 16 months of days, what Search Console keeps
YEAR = 364  # 52 weeks: the same weekdays a year earlier
FAR_BELOW = 40  # % below the best 90 days that is said
MIN_BEST = 100  # clicks in the best 90 days: fewer, and a fall is too small to call
MIN_DAYS = 85  # days with data a 90-day window needs to count (a missing day or two doesn't spoil it)
MONTH = 30 / WINDOW  # 90 days of clicks → clicks a month


def _last_final(conn, site_id: int) -> date | None:
    return conn.execute(
        text("SELECT MAX(day) FROM gsc_daily WHERE site_id = :s AND day < COALESCE((SELECT fresh_from FROM site_sources WHERE site_id = :s AND source = 'gsc'), '9999-12-31')"),
        {"s": site_id},
    ).scalar()


def check(engine: Engine, site_id: int, end: date | None = None) -> dict | None:
    """The long view of one site, or None when there aren't 90 days of Google clicks. far_below says whether to raise it."""
    with engine.connect() as conn:
        end = end or _last_final(conn, site_id)
        if end is None:
            return None
        start = end - timedelta(days=LOOK_BACK - 1)
        rows = conn.execute(text("SELECT day, SUM(clicks) c FROM gsc_daily WHERE site_id = :s AND day BETWEEN :a AND :b GROUP BY day"), {"s": site_id, "a": start, "b": end}).all()
    clicks = {day: int(c or 0) for day, c in rows}
    if not clicks:
        return None
    days = [start + timedelta(days=n) for n in range(LOOK_BACK)]
    # Running totals of clicks and of days with data, so every 90-day window is two subtractions.
    total, have = [0], [0]
    for day in days:
        total.append(total[-1] + clicks.get(day, 0))
        have.append(have[-1] + (day in clicks))

    def window(last: int) -> tuple[int, int] | None:
        """Clicks of the 90 days ending on days[last], None unless MIN_DAYS of them have data."""
        first = last - WINDOW + 1
        if first < 0:
            return None
        count = have[last + 1] - have[first]
        return (total[last + 1] - total[first], count) if count >= MIN_DAYS else None

    now = window(len(days) - 1)
    if now is None:
        return None
    year = window(len(days) - 1 - YEAR)
    best_at, best = None, None
    for last in range(WINDOW - 1, len(days)):
        found = window(last)
        if found and (best is None or found[0] > best):
            best_at, best = last, found[0]
    best_from, best_to = days[best_at - WINDOW + 1], days[best_at]
    below_best = round((best - now[0]) / best * 100) if best else 0
    vs_year = round((now[0] - year[0]) / year[0] * 100) if year and year[0] else None
    return {
        "site_id": site_id, "now": now[0], "from": (end - timedelta(days=WINDOW - 1)).isoformat(), "to": end.isoformat(),
        "year": year[0] if year else None, "year_from": (end - timedelta(days=YEAR + WINDOW - 1)).isoformat() if year else None,
        "year_to": (end - timedelta(days=YEAR)).isoformat() if year else None, "vs_year": vs_year,
        "best": best, "best_from": best_from.isoformat(), "best_to": best_to.isoformat(), "below_best": max(0, below_best),
        "far_below": bool(best and best >= MIN_BEST and below_best >= FAR_BELOW),
        "stake": round(max(0, best - now[0]) * MONTH),  # clicks a month the site would have at its best
    }


def for_sites(engine: Engine, site_ids: list[int]) -> list[dict]:
    """The sites far below their best, the biggest fall first, each with its host."""
    if not site_ids:
        return []
    with engine.connect() as conn:
        hosts = {r[0]: r[1] for r in conn.execute(text("SELECT id, host FROM sites WHERE kind = 'own'")).all()}
    found = []
    for site_id in site_ids:
        view = check(engine, site_id)
        if view and view["far_below"] and site_id in hosts:
            found.append({**view, "host": hosts[site_id]})
    return sorted(found, key=lambda v: -v["stake"])


def words(view: dict) -> dict:
    """The sentence parts the screens put into the reader's language: an English key and its values."""
    title = ["Google clicks are {pct}% below {best_from_month} – {best_to_month}", {"pct": view["below_best"], "best_from_month": view["best_from"], "best_to_month": view["best_to"]}]
    if view["year"] is not None:
        detail = ["Last 90 days: {now} clicks, {year} the same days a year before, {best} at best", {"now": view["now"], "year": view["year"], "best": view["best"]}]
    else:
        detail = ["Last 90 days: {now} clicks, {best} at best", {"now": view["now"], "best": view["best"]}]
    return {"title": title, "detail": detail}
