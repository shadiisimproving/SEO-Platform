"""Use only this tool (owner, 2026-12-24): with it on, every check of my keywords that nobody chose a tool for is the main
tool's, and no other tool takes over when it stops. Choose tools still offers them all."""
import pytest

from seo.competitors import keywords
from seo.core.errors import Refused
from seo.serp import connections, refresh
from tests.test_refresh import Fake, ask, run_now, track, world  # noqa: F401  (world is a fixture)

MAIN, OTHER = connections.SEMSCRAPER, connections.SERPAPI


@pytest.fixture
def two(world):
    world.main, world.other = Fake(MAIN, free_monthly=1000), Fake(OTHER, free_monthly=250)
    world.other.gives_ai = True
    world.bing = Fake(connections.BROWSER, free_monthly=5000)
    world.tools.update(google=[world.other, world.main], bing=[world.bing])
    connections.save_setting(world.engine, "main_tool", MAIN)
    connections.save_setting(world.engine, "main_only", "1")
    return world


def test_off_by_default_and_on_or_off_only(world):
    assert connections.get_setting(world.engine, "main_only") == "0" and connections.main_only(world.engine) == ""
    with pytest.raises(Refused):
        connections.save_setting(world.engine, "main_only", "yes")


def test_new_keywords_are_checked_by_the_main_tool_only(two):
    run = keywords.upload(two.engine, two.site, "visa dubai\nbanque dubai", "FR", "fr")
    two.drain()
    assert keywords.run_dict(two.engine, run["id"])["status"] == "complete"
    assert len(two.main.calls) == 2 and two.other.calls == [] and two.bing.calls == []


def test_a_list_waits_when_the_main_tool_stops_and_nothing_else_takes_over(two):
    two.main.stop_after = 1
    run = keywords.upload(two.engine, two.site, "visa dubai\nbanque dubai", "FR", "fr")
    two.drain()
    assert keywords.run_dict(two.engine, run["id"])["status"] == "waiting"
    assert len(two.main.calls) == 1 and two.other.calls == [] and two.bing.calls == []


def test_an_automatic_refresh_stays_on_the_main_tool_even_when_it_fails(two):
    two.main.fail = {"bad"}
    run = run_now(two, track(two, "good", "bad"))
    assert run["done"] == 1 and run["failed"] == 1 and two.other.calls == []
    plan = refresh.preview(two.engine, ask(track(two, "good")))
    assert [t["name"] for t in plan["tools"]] == [MAIN]


def test_choose_tools_still_uses_another_tool(two):
    run = run_now(two, track(two, "visa dubai"), mode="pick", picked=[OTHER])
    assert run["done"] == 1 and len(two.other.calls) == 1 and two.main.calls == []


def test_without_a_main_tool_or_switched_off_the_others_take_over_as_before(two):
    two.main.stop_after = 0
    connections.save_setting(two.engine, "main_only", "0")
    run = run_now(two, track(two, "visa dubai"))
    assert run["done"] == 1 and len(two.other.calls) == 1
    connections.save_setting(two.engine, "main_only", "1")
    connections.save_setting(two.engine, "main_tool", "")
    assert connections.main_only(two.engine) == ""
    assert {t.name for t in connections.tools_for_checks(two.engine, "google")} == {MAIN, OTHER}
