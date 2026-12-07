"""Automatic keyword checks with the main tool (owner, 2026-12-07): a site's keywords Daily or Weekly, a keyword's own choice
over its site's, one run a day per site, and a monthly limit for paid searches."""
from datetime import datetime, timedelta, timezone

import pytest
from sqlalchemy import text

from seo.core.errors import Refused
from seo.serp import auto_main, connections, refresh
from tests.test_refresh import Fake, save, track, world  # noqa: F401  (world is a fixture)

MAIN = connections.SERPAPI


def runs(world):
    with world.engine.connect() as conn:
        return [dict(r) for r in conn.execute(text("SELECT id, by_name, mode, allow_paid, paid_cap, engines FROM rank_runs ORDER BY id")).mappings()]


def items(world, run_id):
    with world.engine.connect() as conn:
        return sorted(r[0] for r in conn.execute(text("SELECT keyword_id FROM rank_run_items WHERE run_id = :r"), {"r": run_id}).all())


@pytest.fixture
def main_tool(world):
    world.tools["google"] = [Fake(MAIN, free_monthly=250)]
    connections.save_setting(world.engine, "main_tool", MAIN)
    return world


def test_nothing_runs_while_every_keyword_is_off(main_tool):
    track(main_tool, "visa dubai", "banque dubai")
    assert auto_main.enqueue_due(main_tool.engine) == []
    assert runs(main_tool) == []


def test_a_weekly_site_is_checked_once_with_the_main_tool(main_tool):
    ids = track(main_tool, "visa dubai", "banque dubai")
    auto_main.set_site(main_tool.engine, main_tool.site, "weekly")
    assert auto_main.enqueue_due(main_tool.engine) == [main_tool.site]
    [run] = runs(main_tool)
    assert run["by_name"] == auto_main.BY and run["mode"] == "pick" and not run["allow_paid"]  # no limit set: free searches only
    assert items(main_tool, run["id"]) == sorted(ids)
    assert auto_main.enqueue_due(main_tool.engine) == []  # the same day: the same run, never a second
    main_tool.drain()
    assert len(main_tool.tools["google"][0].calls) == 2


def test_fresh_results_wait_for_their_week(main_tool):
    fresh, old = track(main_tool, "fresh", "old")
    auto_main.set_site(main_tool.engine, main_tool.site, "weekly")
    now = datetime.now(timezone.utc).replace(tzinfo=None)
    save(main_tool, fresh, tool=MAIN, at=now - timedelta(days=2))
    save(main_tool, old, tool=MAIN, at=now - timedelta(days=7))
    assert auto_main.due(main_tool.engine, main_tool.site, MAIN, ["google"]) == [old]


def test_another_tools_result_does_not_count(main_tool):
    [kw] = track(main_tool, "visa dubai")
    auto_main.set_site(main_tool.engine, main_tool.site, "daily")
    save(main_tool, kw, tool=connections.BRIGHT, at=datetime.now(timezone.utc).replace(tzinfo=None))
    assert auto_main.due(main_tool.engine, main_tool.site, MAIN, ["google"]) == [kw]


def test_a_keyword_choice_beats_its_site(main_tool):
    daily, off, follows = track(main_tool, "daily one", "off one", "follows")
    auto_main.set_site(main_tool.engine, main_tool.site, "weekly")
    auto_main.set_keywords(main_tool.engine, main_tool.site, [daily], "daily")
    auto_main.set_keywords(main_tool.engine, main_tool.site, [off], "off")
    now = datetime.now(timezone.utc).replace(tzinfo=None)
    for kw in (daily, off, follows):
        save(main_tool, kw, tool=MAIN, at=now - timedelta(days=1, hours=1))
    assert auto_main.due(main_tool.engine, main_tool.site, MAIN, ["google"]) == [daily]
    status = auto_main.status(main_tool.engine, main_tool.site)
    assert status["counts"] == {"off": 1, "daily": 1, "weekly": 1} and status["own_choice"] == 2
    auto_main.set_keywords(main_tool.engine, main_tool.site, [off], "site")
    assert auto_main.choices(main_tool.engine, main_tool.site) == {daily: "daily"}


def test_no_main_tool_no_run(world):
    track(world, "visa dubai")
    auto_main.set_site(world.engine, world.site, "daily")
    assert auto_main.enqueue_due(world.engine) == []
    assert auto_main.status(world.engine, world.site)["main_tool"] is None


def test_paid_searches_only_within_the_months_limit(main_tool):
    track(main_tool, "visa dubai")
    auto_main.set_site(main_tool.engine, main_tool.site, "daily")
    connections.save_setting(main_tool.engine, "auto_check_limit", "5")
    with main_tool.engine.begin() as conn:  # an earlier scheduled run this month spent $1.50
        conn.execute(text("INSERT INTO rank_runs (site_id, by_name, engines, depth, mode, allow_paid, paid_cap, spent, status) VALUES (:s, :b, '[\"google\"]', 10, 'pick', 1, 5, 1.5, 'done')"), {"s": main_tool.site, "b": auto_main.BY})
    auto_main.enqueue_due(main_tool.engine)
    run = runs(main_tool)[-1]
    assert run["allow_paid"] and float(run["paid_cap"]) == 3.5


def test_the_settings_refuse_nonsense(main_tool):
    with pytest.raises(Refused):
        auto_main.set_site(main_tool.engine, main_tool.site, "hourly")
    with pytest.raises(Refused):
        connections.save_setting(main_tool.engine, "auto_check_limit", "-1")
    assert connections.save_setting(main_tool.engine, "auto_check_limit", "12.5") == "12.50"


def test_the_routes(main_tool):
    [kw] = track(main_tool, "visa dubai")
    client, site = main_tool.client, main_tool.site
    assert client.put(f"/api/keywords/auto?site_id={site}", json={"every": "weekly"}).get_json()["site"] == "weekly"
    answer = client.put(f"/api/keywords/auto/keywords?site_id={site}", json={"keyword_ids": [kw], "every": "daily"}).get_json()
    assert answer["choices"] == {str(kw): "daily"} and answer["status"]["counts"]["daily"] == 1
    assert client.get(f"/api/keywords/auto?site_id={site}").get_json()["main_tool"] == MAIN
