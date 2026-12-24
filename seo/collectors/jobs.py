"""Queues and runs collectors. Cron starts them on hosting; on the Mac they run by hand or from Refresh data.

A key that stopped working is a person's to fix, so it says so once and stays quiet. A limit reached means today's data is
partial and tomorrow carries on. A passing outage tries again later.
"""
from __future__ import annotations

import json
from datetime import datetime, timedelta

from sqlalchemy import Engine, text

from seo.accounts import access
from seo.collectors import common, ga4, gsc, others
from seo.collectors.http import SourceError
from seo.core.errors import NotFound
from seo.sources import credentials, service
from seo.worker import queue
from seo.worker.runner import Retry, RunAgain, handler

LANE = "collectors"
COLLECTORS = {
    "gsc": gsc.collect, "ga4": ga4.collect, "bing": others.collect_bing,
    "clarity": others.collect_clarity, "pagespeed": others.collect_pagespeed,
}
# Hours before a source is read again. Search Console goes every hourly cron run (50 minutes, so a run that started a little
# late isn't skipped): only its spine and not-final days are read.
EVERY_HOURS = {"gsc": 50 / 60, "pagespeed": 24 * 7}
# Google Analytics, Bing and Clarity are read three times in the owner's working day (09:00 to 18:00 in Dubai,
# owner 2026-11-24): by the first cron run after 09:00, 13:00 and 17:00 Dubai time, which is UTC+4 all year. Hours in UTC.
# Clarity: a pass is 2 of the 10 requests a project allows per UTC day, so three passes are 6, and a pass that failed waits
# for the next of these hours, never an hourly retry.
WORK_READS_UTC = (5, 9, 13)
WORK_SOURCES = ("ga4", "bing", "clarity")
# A source that failed is tried again after this, not after its usual wait. A fixed key (an API switched on, access given)
# then shows its numbers within the hour, while a broken one costs at most one call an hour.
RETRY_FAILED_HOURS = 1
ALERT_KIND = "source_failing"
NAMES = {"gsc": "Search Console", "ga4": "Google Analytics", "bing": "Bing Webmaster", "clarity": "Clarity", "pagespeed": "PageSpeed Insights"}


_KNOWN = ", ".join(f"'{name}'" for name in COLLECTORS)


def ready_to_run(row) -> bool:
    """Has what it needs. A site that doesn't use a source, or hasn't set it up, isn't a problem to report."""
    if row["not_used"]:
        return False
    if row["source"] in ("gsc", "ga4"):
        return bool(row["connection_id"] and row["property"])
    if row["source"] == "clarity":
        return bool(row["secret"])
    if row["source"] == "bing":
        return bool(row["has_key"])
    return True


def _rows(engine: Engine, site_id: int | None = None):
    clause, values = ("AND s.id = :s", {"s": site_id}) if site_id is not None else ("", {})
    with engine.begin() as conn:
        # PageSpeed works with no key and no setup, so every site gets a row for it.
        conn.execute(text(f"INSERT IGNORE INTO site_sources (site_id, source) SELECT s.id, 'pagespeed' FROM sites s WHERE s.kind = 'own' {clause}"), values)
        return conn.execute(
            text(
                f"SELECT ss.*, UTC_TIMESTAMP(3) AS now_utc, DATE(ss.last_attempt_at) = UTC_DATE() AS tried_today, "
                f"(ss.source = 'bing' AND EXISTS (SELECT 1 FROM connections c WHERE c.tool = 'Bing Webmaster')) AS has_key "
                # Only sources that still have a collector: a stored row of a removed one (Yandex) is never read again.
                f"FROM site_sources ss JOIN sites s ON s.id = ss.site_id WHERE s.kind = 'own' AND ss.source IN ({_KNOWN}) {clause}"
            ),
            values,
        ).mappings().all()


def enqueue_one(engine: Engine, site_id: int, source: str) -> int | None:
    return queue.enqueue(engine, LANE, "collect", {"site_id": site_id, "source": source}, dedupe_key=f"collect|{site_id}|{source}")


def last_work_read(now: datetime) -> datetime:
    """The start of the newest working-day read hour at or before now (WORK_READS_UTC): yesterday's last one before today's first."""
    day = now.replace(minute=0, second=0, microsecond=0)
    starts = [day.replace(hour=hour) for hour in WORK_READS_UTC]
    past = [start for start in starts if start <= now]
    return past[-1] if past else starts[-1] - timedelta(days=1)


def is_due(row, now: datetime) -> bool:
    """Is it time to read this source again? Never tried: yes."""
    tried = row["last_attempt_at"]
    if tried is None:
        return True
    source = row["source"]
    retry = bool(row["last_error"]) and source != "clarity" and now - tried >= timedelta(hours=RETRY_FAILED_HOURS)
    if source in WORK_SOURCES:
        return retry or tried < last_work_read(now)
    return retry or now - tried >= timedelta(hours=EVERY_HOURS[source])


def enqueue_due(engine: Engine, now: datetime | None = None) -> list[tuple[int, str]]:
    """now: the time to judge by, in UTC without a zone like the database's stamps. Left out, it's the database's clock."""
    queued = []
    for row in _rows(engine):
        if not ready_to_run(row) or not is_due(row, now or row["now_utc"]):
            continue
        if enqueue_one(engine, row["site_id"], row["source"]):
            queued.append((row["site_id"], row["source"]))
    return queued


def collect_now(engine: Engine, site_id: int) -> list[str]:
    """The Refresh data button. Clarity still goes once per UTC day, because a second pass would use up the day's requests."""
    return [entry["source"] for entry in collect_now_jobs(engine, site_id) if entry["new"]]


def collect_now_jobs(engine: Engine, site_id: int, only: list[str] | None = None) -> list[dict]:
    """Same, with each read's job, so the screen can wait for the reads to finish instead of guessing.

    A read already queued or running is followed too (new = False): pressing Refresh while one runs isn't "nothing to read".
    Sources it leaves out say why, so the screen never says "updated" about something it didn't read.
    only: read just these sources (AI search's "Refresh this one"), else every source the site has set up.
    """
    entries = []
    for row in _rows(engine, site_id):
        if not ready_to_run(row) or (only is not None and row["source"] not in only):
            continue
        if row["source"] == "clarity" and row["tried_today"]:
            entries.append({"source": "clarity", "job_id": None, "new": False, "skipped": "clarity_daily"})
            continue
        job_id = enqueue_one(engine, row["site_id"], row["source"])
        new = job_id is not None
        if not new:
            job_id = _active_job(engine, f"collect|{row['site_id']}|{row['source']}")
        entries.append({"source": row["source"], "job_id": job_id, "new": new})
    return entries


def _active_job(engine: Engine, key: str) -> int | None:
    with engine.connect() as conn:
        return conn.execute(text("SELECT id FROM jobs WHERE active_key = :k"), {"k": key}).scalar()


def job_states(engine: Engine, ids: list[int]) -> list[dict]:
    """Where each read is. "waiting" is a read that hit a passing problem and tries again later: the screen stops waiting for it.

    Only collector jobs, so this can't be used to look at other work.
    """
    if not ids:
        return []
    marks = ", ".join(f":i{n}" for n in range(len(ids)))
    values = {f"i{n}": int(i) for n, i in enumerate(ids)}
    with engine.connect() as conn:
        rows = conn.execute(
            text(f"SELECT id, kind, status, attempts, payload FROM jobs WHERE lane = :lane AND id IN ({marks})"), {**values, "lane": LANE}
        ).mappings().all()
    answer = []
    for row in rows:
        payload = row["payload"] if isinstance(row["payload"], dict) else json.loads(row["payload"] or "{}")
        if not access.current().sees_site(payload.get("site_id")):
            continue  # chosen access: only reads of their own sites
        status = row["status"]
        if status == "queued" and row["attempts"]:
            status = "waiting"
        entry = {"id": row["id"], "source": payload.get("source"), "site_id": payload.get("site_id"), "status": status}
        if status in ("done", "dead", "waiting") and payload.get("site_id") and payload.get("source"):
            src = common.source_row(engine, payload["site_id"], payload["source"])
            entry["error"] = src["last_error"] if src else None
        answer.append(entry)
    return answer


def _alert(engine: Engine, site_id: int, source: str, message: str) -> None:
    title = f"{NAMES[source]} stopped working"
    with engine.begin() as conn:
        exists = conn.execute(
            text("SELECT 1 FROM alerts WHERE site_id = :s AND kind = :k AND title = :t AND acknowledged_at IS NULL"), {"s": site_id, "k": ALERT_KIND, "t": title}
        ).first()
        if not exists:
            conn.execute(
                text("INSERT INTO alerts (site_id, kind, severity, title, detail) VALUES (:s, :k, 'crit', :t, :d)"),
                {"s": site_id, "k": ALERT_KIND, "t": title, "d": json.dumps({"error": message, "source": source}, ensure_ascii=False)},
            )


def _clear_alert(engine: Engine, site_id: int, source: str) -> None:
    with engine.begin() as conn:
        conn.execute(
            text("DELETE FROM alerts WHERE site_id = :s AND kind = :k AND title = :t AND acknowledged_at IS NULL"),
            {"s": site_id, "k": ALERT_KIND, "t": f"{NAMES[source]} stopped working"},
        )


@handler("collect")
def run(job: queue.ClaimedJob, engine: Engine) -> None:
    site_id, source = job.payload["site_id"], job.payload["source"]
    row = common.source_row(engine, site_id, source)
    if row is None or row["not_used"] or source not in COLLECTORS:
        return  # switched off or removed since it was queued (a Yandex read queued before Yandex was removed)
    common.started(engine, site_id, source)
    try:
        finished = COLLECTORS[source](engine, site_id)
    except credentials.CredentialsFailed as exc:
        common.failed(engine, site_id, source, str(exc))
        _alert(engine, site_id, source, str(exc))
        with engine.begin() as conn:
            conn.execute(text("UPDATE google_connections SET last_error = :e WHERE id = :i"), {"e": str(exc)[:500], "i": row["connection_id"]})
        return
    except ConnectionError as exc:
        common.failed(engine, site_id, source, str(exc))
        raise Retry(str(exc), 900, patient=True) from exc
    except NotFound as exc:
        common.failed(engine, site_id, source, str(exc))
        return
    except SourceError as exc:
        common.failed(engine, site_id, source, str(exc))
        if exc.kind == "auth":
            _alert(engine, site_id, source, str(exc))
            return
        if exc.kind == "quota":
            return  # stop for today: what was saved stays, the next run carries on from what's missing
        raise Retry(str(exc), 900, patient=True) from exc
    _clear_alert(engine, site_id, source)
    if finished:
        # A finished read with nothing new to save (every day already read) still proves the key works: an old error goes.
        common.succeeded(engine, site_id, source)
    if finished == ga4.LATER:
        raise RunAgain(ga4.BACKLOG_PAUSE_SECONDS)  # GA4's history read again, a batch an hour (#11)
    if not finished:
        raise RunAgain(0)
    if source == "gsc":
        from seo.metrics import search  # "Matches Search Console", after every finished pull

        search.verify_quietly(engine, site_id)
        from seo.notifications import new_queries  # the bell, for a search the site never showed up for before

        new_queries.enqueue(engine, site_id)
        from seo.insights import engine as insights  # Search insights, only when a new final day arrived

        insights.enqueue_if_new(engine, site_id)


@handler("collect-authority")
def run_authority(job: queue.ClaimedJob, engine: Engine) -> None:
    try:
        others.collect_authority(engine, job.payload["month"])
    except SourceError as exc:
        service.note_app_key(engine, "openpagerank", str(exc))
        if exc.kind == "temporary":
            raise Retry(str(exc), 3600, patient=True) from exc


def enqueue_authority(engine: Engine) -> int | None:
    if not service.app_key(engine, "openpagerank"):
        return None
    month = common.today(engine).strftime("%Y-%m")
    with engine.connect() as conn:
        # Any domain still missing this month, so a first run that stopped part-way gets finished.
        missing = conn.execute(
            text("SELECT 1 FROM (SELECT host AS d FROM sites UNION SELECT domain AS d FROM backlinks) known WHERE d NOT IN (SELECT domain FROM authority_monthly WHERE month = :m) LIMIT 1"),
            {"m": month},
        ).first()
        if not missing:
            return None
    return queue.enqueue(engine, LANE, "collect-authority", {"month": month}, dedupe_key=f"authority|{month}")
