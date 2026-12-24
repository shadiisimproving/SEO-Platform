"""Fix-all track B (2026-12-05, SEO-expert tests C2 / #5 / #6): rank trust, Tools disagree, check age, same search spelt
twice, every Search Console query, and the app's own AI Overview check offered on a finding.

Made-up sites and keywords only (.example, Seville themes): real data stays in the live database.
"""
import importlib.util
import pathlib

from sqlalchemy import text

from seo.serp import connections, rankings, store
from seo.serp.tools import Answer, Found
from tests.test_refresh import ME, row_of, save, track, world  # noqa: F401  (world is a fixture)


def age(world, check_id, days):
    with world.engine.begin() as conn:
        conn.execute(text("UPDATE serp_checks SET checked_at = UTC_TIMESTAMP(3) - INTERVAL :d DAY WHERE id = :i"), {"d": days, "i": check_id})


def tile(world):
    return rankings.listing(world.engine, world.site)["tiles"]["google"]


# ---- which positions Top 3 / Top 10 may count ------------------------------------------------------------------------


def test_a_fresh_main_tool_check_is_sure_and_an_old_one_alone_is_not(world):
    [k] = track(world, "tapas seville")
    connections.save_setting(world.engine, "main_tool", "SerpApi")
    check = save(world, k, tool="SerpApi", position=2)
    assert row_of(world, k)["trust"] == "main"
    assert (tile(world)["top10"], tile(world)["top3"], tile(world)["top10_any"]) == (1, 1, 1)
    age(world, check, 20)  # older than store.MAIN_MAX_AGE_DAYS, and no other tool or Search Console to back it
    assert row_of(world, k)["trust"] is None
    t = tile(world)
    assert (t["top10"], t["top3"], t["top10_any"]) == (0, 0, 1)  # still shown and ranked, not counted as sure
    assert 19.9 < t["newest_age_days"] < 20.1  # the cards say how old the numbers are


def test_without_a_main_tool_two_tools_agreeing_make_it_sure(world):
    [k] = track(world, "flamenco seville")
    save(world, k, tool="Searlo", position=4)
    assert row_of(world, k)["trust"] is None  # one tool, no main tool, no Search Console: not sure
    save(world, k, tool="HasData", position=6)  # within the gap (3) of #4, the same days
    view = row_of(world, k)
    assert view["trust"] == "agree" and view["main"]["p"] == 6
    assert tile(world)["top10"] == 1 and tile(world)["top10_trust"]["agree"] == 1


def test_search_console_roughly_agreeing_makes_it_sure_and_far_off_does_not(world):
    from seo.collectors import common

    near, far = track(world, "orange seville", "cathedral seville")
    save(world, near, tool="Searlo", position=3)
    save(world, far, tool="Searlo", position=1)
    with world.engine.begin() as conn:
        for words, position in (("orange seville", 6.5), ("cathedral seville", 17.2)):
            conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, UTC_DATE() - INTERVAL 5 DAY, :h, :q, 3, 100, :p)"),
                         {"s": world.site, "h": common.digest(words), "q": words, "p": position})
    assert row_of(world, near)["trust"] == "search_console"  # #3 vs 6.5: within 5 places
    assert row_of(world, far)["trust"] is None  # #1 vs 17.2: Search Console says otherwise
    assert tile(world)["top10"] == 1 and tile(world)["top3"] == 1 and tile(world)["top10_any"] == 2


def test_tools_that_disagree_with_nothing_to_settle_it_are_never_counted(world):
    """Even the owner's main tool, fresh: #1 against #29 the same day means the cell says "Tools disagree"."""
    [k] = track(world, "alcazar seville")
    connections.save_setting(world.engine, "main_tool", "Semscraper")
    save(world, k, tool="SerpApi", depth=30, position=29)
    save(world, k, tool="Semscraper", position=1)
    view = row_of(world, k)
    assert view["main"]["tool"] == "Semscraper" and view["disagree"]["also"]["p"] == 29 and view["disagree"]["also"]["tool"] == "SerpApi"
    assert view["trust"] is None
    assert tile(world)["top10"] == 0 and tile(world)["top10_any"] == 1


def test_a_check_on_another_results_page_is_noted_never_suspect_and_never_vouches(world):
    """The cross-tool rule no longer makes a check suspect (it disagreed, that's all): the note stays, and it can't make
    another check sure."""
    from tests.test_serp_accuracy import HONEST, WRONG, noted, put

    [k] = track(world, "giralda seville")
    put(world, k, "HasData", HONEST, hours_ago=3, mine_at=2)
    put(world, k, "Searlo", HONEST, hours_ago=2, mine_at=2)
    odd = put(world, k, "SerpApi", WRONG[:1] + HONEST[1:3] + WRONG[3:], hours_ago=1, mine_at=2)  # #2 too, on another page
    assert noted(world, odd)
    view = row_of(world, k)
    assert view["main"]["status"] == "ok" and view["suspects"] == []
    others = {o["tool"]: o for o in view["others"]}
    noted_view = view["main"] if view["main"]["check_id"] == odd else others["SerpApi"]
    assert noted_view["differs"]["kind"] == "cross" and noted_view["status"] == "ok"


def test_the_migration_makes_old_cross_rule_marks_usable_and_leaves_other_suspects(world):
    [k] = track(world, "triana seville")
    cross = save(world, k, tool="SerpApi", position=4, status="suspect")
    other = save(world, k, tool="HasData", position=5, status="suspect")
    with world.engine.begin() as conn:
        conn.execute(text("UPDATE serp_checks SET error = :e WHERE id = :i"), {"e": store.cross_reason("Searlo", "2026-11-11"), "i": cross})
        conn.execute(text("UPDATE serp_checks SET error = 'Google hid the address of 6 results in this check.' WHERE id = :i"), {"i": other})
    path = next((pathlib.Path(__file__).resolve().parent.parent / "migrations" / "versions").glob("*_d7f9b1c3e5a7_*.py"))
    spec = importlib.util.spec_from_file_location("m", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    with world.engine.begin() as conn:
        migration.op = type("Op", (), {"execute": staticmethod(lambda sql: conn.execute(text(sql)))})
        migration.upgrade()
        states = dict(conn.execute(text("SELECT id, status FROM serp_checks")).all())
    assert states == {cross: "ok", other: "suspect"}


# ---- the keyword panel: the same search spelt twice ------------------------------------------------------------------


def test_the_panel_names_the_same_search_spelt_with_other_accents_with_its_position(world):
    plain, accented, other = track(world, "cafe a seville", "café à Séville", "cafe seville centre")
    save(world, plain, tool="Searlo", position=1)
    save(world, accented, tool="Searlo", position=9)
    twins = rankings.detail(world.engine, world.site, plain, "google")["same_search"]
    assert [(t["keyword"], t["p"]) for t in twins] == [("café à Séville", 9)]
    assert rankings.detail(world.engine, world.site, other, "google")["same_search"] == []


# ---- Keywords → Queries: every query, the table pages them ------------------------------------------------------------


def test_queries_lists_every_search_console_query_not_the_first_500(world):
    from seo.collectors import common

    with world.engine.begin() as conn:
        for n in range(620):
            words = f"seville query {n}"
            conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, UTC_DATE() - INTERVAL 5 DAY, :h, :q, 1, 10, 8)"),
                         {"s": world.site, "h": common.digest(words), "q": words})
    assert len(rankings.queries(world.engine, world.site, "google")["rows"]) == 620


# ---- Insights: "check it for an AI Overview" with the app's own check -------------------------------------------------


def test_a_click_rate_finding_says_what_the_apps_own_ai_overview_check_found(world):
    from seo.insights import aio
    from seo.insights.finding import Finding

    seen, unchecked = track(world, "paella seville", "patio seville")
    store.save_check(world.engine, seen, "google", Answer("SerpApi", "FR", 10, [Found(1, "https://one.example/", "T")], "present", [], 1))
    found = [Finding("ctr_drop", "changed", q, query=q, page=None, at_stake=10.0) for q in ("Paella Seville", "patio seville", "bullring seville")]
    aio.mark_checks(world.engine, world.site, found)
    states = [f.evidence["aio"] for f in found]
    assert states[0]["state"] == "present" and states[0]["checked"]
    assert states[1] == {"state": "unchecked", "keyword_id": unchecked}  # tracked, never read: the screen offers the check
    assert states[2] == {"state": "untracked"}
