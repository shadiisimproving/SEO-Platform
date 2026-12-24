"""A Refresh sends Semscraper its searches together and collects each when it's ready (owner, 2026-12-24)."""
from decimal import Decimal

import httpx
import pytest
from sqlalchemy import text

from seo.serp import connections, refresh, together
from seo.worker.runner import tick
from tests.test_semscraper import ledger, organic, semscraper, serp, track, used_tools, world  # noqa: F401 - world is a fixture


@pytest.fixture
def only(world, tmp_path):  # noqa: F811
    connections.save_setting(world.engine, "main_tool", "Semscraper")
    connections.set_paid(world.engine, "Semscraper", True)

    def again():
        """The next tick, without waiting for it."""
        with world.engine.begin() as conn:
            conn.execute(text("UPDATE jobs SET run_after = UTC_TIMESTAMP(3) - INTERVAL 1 SECOND"))
        tick(world.engine, "refresh", lock_dir=tmp_path, budget_seconds=20, db_wait_seconds=1)
    world.again = again
    return world


def start(world, ids, **extra):  # noqa: F811
    body = {"keyword_ids": ids, "engines": ["google"], "depth": 30, "mode": "pick", "picked": ["Semscraper"], "include_recent": True, "allow_paid": True, "paid_cap": 5, **extra}
    return refresh.start(world.engine, body)["id"]


def statuses(world, run_id):  # noqa: F811
    with world.engine.connect() as conn:
        return dict(conn.execute(text("SELECT k.keyword, i.status FROM rank_run_items i JOIN keywords k ON k.id = i.keyword_id WHERE i.run_id = :r"), {"r": run_id}).all())


def test_many_keywords_go_in_few_calls_and_all_come_back(only):
    run_id = start(only, track(only, *[f"k{n}" for n in range(230)]))
    only.drain()
    run = refresh.run_dict(only.engine, run_id)
    assert [len(p) for p in only.api.posts] == [100, 100, 30] and only.api.posts[0][0]["depth"] == 3
    assert (run["status"], run["done"], run["failed"]) == ("done", 230, 0)
    assert only.bright.calls == [] and only.serpapi.calls == []


def test_a_slow_search_doesnt_hold_the_others_and_is_never_paid_twice(only):
    only.api.slow, only.api.cost = {"slow one"}, "0.0007"
    run_id = start(only, track(only, "a", "slow one", "b"))
    only.drain()
    assert statuses(only, run_id) == {"a": "ok", "slow one": "sent", "b": "ok"}
    assert refresh.run_dict(only.engine, run_id)["status"] == "running"
    only.again()
    only.api.slow = set()
    only.again()
    run = refresh.run_dict(only.engine, run_id)
    assert run["status"] == "done" and run["done"] == 3 and len(only.api.posts) == 1
    amount, cost, _ = ledger(only, "Semscraper")
    assert amount == 9 and Decimal(str(cost)) == Decimal("0.0021") and run["spent"] == pytest.approx(0.0021 * 1.2)


def test_an_answer_that_never_comes_ends_as_a_timeout(only):
    only.api.slow = {"lost"}
    run_id = start(only, track(only, "lost"))
    only.drain()
    with only.engine.begin() as conn:
        conn.execute(text("UPDATE rank_run_items SET sent_at = UTC_TIMESTAMP(3) - INTERVAL :h HOUR"), {"h": together.WAIT_HOURS})
    only.again()
    run = refresh.run_dict(only.engine, run_id)
    assert run["status"] == "done" and run["failed"] == 1 and statuses(only, run_id) == {"lost": "timeout"}


def test_semscraper_out_of_reach_while_collecting_loses_nothing(only):
    only.api.get_status = 503
    run_id = start(only, track(only, "a", "b"))
    only.drain()
    assert set(statuses(only, run_id).values()) == {"sent"}
    only.api.get_status = 200
    only.again()
    assert refresh.run_dict(only.engine, run_id)["done"] == 2 and len(only.api.posts) == 1


def test_one_refused_keyword_doesnt_cost_the_others(only):
    only.api.refuses = {"bad"}
    run_id = start(only, track(only, "a", "b", "bad", "c", "d"))
    only.drain()
    found = statuses(only, run_id)
    assert found.pop("bad") == "failed" and set(found.values()) == {"ok"}
    assert ledger(only, "Semscraper")[0] == 12 - 8  # four taken, one page each billed at €0.0003; the refused one given back


def test_a_failed_search_goes_to_the_next_tool_only_when_tools_are_automatic(only):
    only.api.broken = {"x"}
    picked = start(only, track(only, "x"))
    only.drain()
    assert statuses(only, picked) == {"x": "failed"} and only.serpapi.calls == [] and only.bright.calls == []
    auto = start(only, track(only, "x"), mode="auto", picked=[])
    only.drain()
    assert statuses(only, auto) == {"x": "ok"} and used_tools(only, auto) != ["Semscraper"]


def test_the_spending_limit_holds_for_searches_still_out(only):
    names = [f"k{n}" for n in range(20)]
    only.api.slow = set(names)
    run_id = start(only, track(only, *names), paid_cap=0.01)  # €0.0007 each is $0.00084: 11 fit
    only.drain()
    found = list(statuses(only, run_id).values())
    assert found.count("sent") == 11 and found.count("stopped") == 9
    only.api.slow = set()
    only.again()
    run = refresh.run_dict(only.engine, run_id)
    assert run["status"] == "stopped" and run["done"] == 11 and "spending limit" in run["stop_reason"]


def test_cancel_sends_no_more_and_keeps_whats_paid(only, monkeypatch):
    monkeypatch.setattr(together, "MOST_OUT", 2)
    only.api.slow = {"a", "b"}
    run_id = start(only, track(only, "a", "b", "c", "d"))
    only.drain()
    assert sorted(statuses(only, run_id).values()) == ["pending", "pending", "sent", "sent"]
    refresh.cancel(only.engine, run_id)
    only.again()
    only.api.slow = set()
    only.again()
    run = refresh.run_dict(only.engine, run_id)
    assert run["status"] == "cancelled" and run["done"] == 2 and run["not_run"] == 2 and len(only.api.posts) == 1


def test_more_than_the_most_out_at_once_all_get_done(only, monkeypatch):
    monkeypatch.setattr(together, "MOST_OUT", 2)
    run_id = start(only, track(only, "a", "b", "c", "d", "e"))
    only.drain()
    for _ in range(4):
        only.again()
    assert refresh.run_dict(only.engine, run_id)["done"] == 5


def test_answers_in_another_order_go_to_the_right_keyword():
    def api(request):
        import json
        tasks = json.loads(request.content)
        return httpx.Response(201, json={"data": [{"id": f"id-{t['keyword']}", **t} for t in reversed(tasks)]})
    tool = semscraper(api)
    got = tool.send_many([("one", "AE", "en"), ("two", "AE", "en")], "desktop", 30)
    assert [g[0] for g in got] == ["id-one", "id-two"]


def test_an_answer_with_hidden_results_costs_only_itself(only):
    hidden = organic(10)
    hidden["items"][3].update(url_approx=True, goto_url="https://www.google.com/goto?url=CAES", domain="")
    only.api.result = serp([hidden])
    run_id = start(only, track(only, "a", "b"))
    only.drain()
    assert set(statuses(only, run_id).values()) == {"failed"} and refresh.run_dict(only.engine, run_id)["status"] == "done"
