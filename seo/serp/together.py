"""A Refresh's searches sent together, for a tool that takes many at once (Semscraper; owner, 2026-12-24: "make the scraping faster").

One at a time, each search waited about 4 minutes for the one before, and a slow one was given up though it was paid for. Here:
1. send: up to PER_CALL searches go in one call. Each is written down as paid before it goes, like every other search.
2. collect: every tick asks for all the answers still out, and saves those that are ready. Asking is free.
A search is "sent" in between, with its task id saved, so a restart collects it and never pays for it twice.
"""
from __future__ import annotations

import random
import time
from decimal import Decimal

from sqlalchemy import Engine, text

from seo.serp import connections, store
from seo.serp.tools import SearchFailed, TimedOut, ToolStopped, most_cost

PER_CALL = 100
PER_ASK = 25  # answers in one reply: three pages each make it heavy
MOST_OUT = 1000  # searches out at once in one run
WAIT_HOURS = 6  # Semscraper's own status page has shown delays of 2 hours
HALF_READY_MINUTES = 30  # positions are there and only some addresses are missing: taken as it is after this long
TRIES = 3
WRONG = ("failed", "error", "deleted", "cancelled", "canceled")
TOO_LATE = "{tool} didn't finish this search within {hours} hours. It wasn't tried again, because it may already have been charged."


def out(engine: Engine, run_id: int) -> int:
    with engine.connect() as conn:
        return int(conn.execute(text("SELECT COUNT(*) FROM rank_run_items WHERE run_id = :r AND status = 'sent'"), {"r": run_id}).scalar())


def _book(engine: Engine, picker, run, item, tool, amount: int, cost: Decimal, why: str | None) -> None:
    """A change to what this search costs: in the ledger, and against the run's limit."""
    from seo.serp.refresh import _add_spent
    connections.count_use(engine, tool.name, amount, paid=True, cost=cost, run_id=run["id"], keyword_id=item["keyword_id"], search_engine=item["engine"], note=why)
    _add_spent(engine, picker, run["id"], cost, tool)


def _give_back(engine: Engine, picker, run, item, tool, estimate: int, error: str | None) -> None:
    """Not charged. It waits again; with an error, this tool isn't asked for it a second time."""
    _book(engine, picker, run, item, tool, -estimate, -connections.price(tool, estimate), "not charged")
    with engine.begin() as conn:
        conn.execute(text("UPDATE rank_run_items SET status = 'pending', error = :e, task_id = NULL, task_cost = NULL, sent_at = NULL WHERE id = :i"),
                     {"e": error[:500] if error else None, "i": item["id"]})


def _post(tool, items: list, depth: int) -> list:
    """What came back for each item: (task id, price), or the SearchFailed that refused it. One bad search never costs the others."""
    searches = [(item["keyword"], item["country"], item["language"]) for item in items]
    for attempt in range(TRIES):
        try:
            return [got or SearchFailed(f"{tool.name} didn't take the search.") for got in tool.send_many(searches, "desktop", depth)]
        except TimedOut:
            raise  # it may have been taken, and charged
        except SearchFailed as exc:
            failed = exc
            if 400 <= getattr(exc, "status", 0) < 500:
                break  # something in the call is refused: asking again won't help
            if attempt < TRIES - 1:
                tool.sleep(2.0)
    if len(items) > 1 and 400 <= getattr(failed, "status", 0) < 500:
        half = len(items) // 2
        return _post(tool, items[:half], depth) + _post(tool, items[half:], depth)
    return [failed] * len(items)


def send(engine: Engine, picker, run, deadline: float) -> bool:
    """Sends what it can. True when it stopped early (time, or enough are out), so there may be more to send."""
    from seo.serp.refresh import _settle_item
    while True:
        room = MOST_OUT - out(engine, run["id"])
        if room <= 0 or time.monotonic() >= deadline:
            return True
        with engine.connect() as conn:
            if conn.execute(text("SELECT cancel_requested FROM rank_runs WHERE id = :r"), {"r": run["id"]}).scalar():
                return False
            waiting = conn.execute(
                text(
                    "SELECT i.id, i.keyword_id, i.engine, i.tool, i.used_tool, i.error, k.keyword, k.country, k.language FROM rank_run_items i "
                    "JOIN keywords k ON k.id = i.keyword_id WHERE i.run_id = :r AND i.status = 'pending' AND i.engine = 'google' AND i.error IS NULL ORDER BY (i.tool <=> :many) DESC, i.id LIMIT :n"
                ),
                {"r": run["id"], "many": next((t.name for t in picker.line("google") if getattr(t, "takes_many", False)), None), "n": min(PER_CALL, room)},
            ).mappings().all()
        chosen, tool = [], None
        for item in waiting:
            pick, paid = picker.named("google", item["tool"]) if item["tool"] else picker.next("google")
            if pick is None or not paid or not getattr(pick, "takes_many", False):
                if item["tool"]:
                    continue  # ticked by hand for another tool: it does its own
                break  # the next one in line is another tool's, or nobody's: the one-by-one loop takes it from here
            tool, estimate = pick, most_cost(pick, run["depth"])
            with engine.begin() as conn:
                conn.execute(text("UPDATE rank_run_items SET status = 'running', used_tool = :t WHERE id = :i"), {"t": tool.name, "i": item["id"]})
            _book(engine, picker, run, item, tool, estimate, connections.price(tool, estimate), None)
            chosen.append(item)
        if not chosen:
            return False
        try:
            answers = _post(tool, chosen, run["depth"])
        except TimedOut as exc:
            for item in chosen:
                store.save_failed_check(engine, item["keyword_id"], "google", tool.name, str(exc))
                _settle_item(engine, item["id"], "timeout", tool.name, error=f"{exc} It wasn't tried again, because it may already have been charged.", run_id=run["id"], field="failed")
            picker.drop(tool.name, f"{tool.name} didn't answer, so this tool stopped.")
            return False
        except ToolStopped as exc:  # refused before anything was taken
            for item in chosen:
                _give_back(engine, picker, run, item, tool, estimate, None)
            connections.note_error(engine, tool.name, str(exc))
            picker.drop(tool.name, str(exc))
            return False
        taken = 0
        for item, answer in zip(chosen, answers):
            if isinstance(answer, SearchFailed):
                store.save_failed_check(engine, item["keyword_id"], "google", tool.name, str(answer))
                _give_back(engine, picker, run, item, tool, estimate, str(answer))
                continue
            taken += 1
            with engine.begin() as conn:
                conn.execute(text("UPDATE rank_run_items SET status = 'sent', task_id = :t, task_cost = :c, sent_at = UTC_TIMESTAMP(3) WHERE id = :i"),
                             {"t": answer[0], "c": answer[1], "i": item["id"]})
        if not taken:
            picker.drop(tool.name, f"{tool.name} failed {len(chosen)} searches in a row.")
            return False


def collect(engine: Engine, picker, run, deadline: float) -> None:
    """Saves every answer that's ready."""
    from seo.serp.refresh import _settle_item
    with engine.connect() as conn:
        items = conn.execute(
            text(
                "SELECT i.id, i.keyword_id, i.engine, i.used_tool, i.task_id, i.task_cost, k.keyword, k.country, k.language, "
                "TIMESTAMPDIFF(MINUTE, i.sent_at, UTC_TIMESTAMP(3)) AS minutes FROM rank_run_items i JOIN keywords k ON k.id = i.keyword_id "
                "WHERE i.run_id = :r AND i.status = 'sent' ORDER BY i.id"
            ),
            {"r": run["id"]},
        ).mappings().all()
    if not items:
        return
    tools = {tool.name: tool for tool in picker.line("google")}
    groups = [items[n:n + PER_ASK] for n in range(0, len(items), PER_ASK)]
    random.shuffle(groups)  # slow ones at the front mustn't keep the rest waiting when time runs out
    for group in groups:
        if time.monotonic() >= deadline:
            return
        tool = tools.get(group[0]["used_tool"])
        rows = {}
        if tool is not None:  # no key any more: they wait, then run out of time below
            try:
                rows = tool.collect_many([item["task_id"] for item in group])
            except (ToolStopped, SearchFailed):
                pass  # paid for and not lost: asked again at the next tick
        for item in group:
            row = rows.get(item["task_id"]) or {}
            status = str(row.get("status") or "").lower()
            if status in WRONG:
                why = f"{tool.name} couldn't do this search ({status})."  # a failed request isn't billed
                store.save_failed_check(engine, item["keyword_id"], "google", tool.name, why)
                _give_back(engine, picker, run, item, tool, most_cost(tool, run["depth"]), why)
            elif status == "done" or (status == "awaiting_goto" and item["minutes"] >= HALF_READY_MINUTES):
                _keep(engine, picker, run, item, tool, row)
            elif item["minutes"] >= WAIT_HOURS * 60:
                why = TOO_LATE.format(tool=item["used_tool"], hours=WAIT_HOURS)
                store.save_failed_check(engine, item["keyword_id"], "google", item["used_tool"], why)
                _settle_item(engine, item["id"], "timeout", error=why, run_id=run["id"], field="failed")


def _keep(engine: Engine, picker, run, item, tool, row) -> None:
    from seo.serp.refresh import _save_answer, _settle_item
    estimate = most_cost(tool, run["depth"])
    held = connections.price(tool, estimate)
    try:
        answer = tool.read(row, item["country"], run["depth"], item["task_cost"])
    except Exception as exc:  # noqa: BLE001 - one answer the app can't use: it stays paid, and the others are still read
        why = str(exc) if isinstance(exc, (ToolStopped, SearchFailed)) else f"{type(exc).__name__}: {exc}"
        store.save_failed_check(engine, item["keyword_id"], "google", tool.name, why)
        if item["task_cost"] is not None:
            _book(engine, picker, run, item, tool, 0, Decimal(str(item["task_cost"])) - held, "what the tool really charged")
        with engine.begin() as conn:  # another tool may still be asked, as after any failed search
            conn.execute(text("UPDATE rank_run_items SET status = 'pending', error = :e WHERE id = :i"), {"e": why[:500], "i": item["id"]})
        return
    check_id = _save_answer(engine, item, "google", answer)
    real = answer.real_cost if answer.real_cost is not None else connections.price(tool, answer.charged)
    if answer.charged != estimate or Decimal(str(real)) != held:
        _book(engine, picker, run, item, tool, answer.charged - estimate, Decimal(str(real)) - held, "what the tool really charged")
    connections.clear_blocked(engine, tool.name)
    _settle_item(engine, item["id"], "ok", tool.name, check_id, run_id=run["id"], field="done")
    if tool.name not in picker.noted:
        connections.note_ok(engine, tool.name)
        picker.noted.add(tool.name)
