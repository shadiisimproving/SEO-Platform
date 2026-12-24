"""Insights lists (owner, 2026-12-24): three tabs in place of eight, and findings worth under 10 clicks a month left out
of the lists and tab counts but kept one click away. Findings are written straight into the table: the detectors have
their own tests."""
import json

import pytest
from sqlalchemy import text

from seo.core.errors import Refused
from seo.insights import rules, service
from seo.web import create_app
from tests.test_insights import site  # noqa: F401  (a fixture)


def add(engine, site_id, kind, grp, at_stake=0.0, severity="normal", query=None, page=None, status="open", evidence=None):
    with engine.begin() as conn:
        n = conn.execute(text("SELECT COUNT(*) FROM search_findings")).scalar()
        return conn.execute(
            text(
                "INSERT INTO search_findings (site_id, kind, grp, finding_key, query, page, severity, at_stake, evidence, status, data_through) "
                "VALUES (:s, :k, :g, :key, :q, :p, :sev, :a, :e, :st, '2026-11-01')"
            ),
            {"s": site_id, "k": kind, "g": grp, "key": f"key-{n}", "q": query or (None if page else f"{kind} {n}"), "p": page, "sev": severity, "a": at_stake,
             "e": json.dumps(evidence or {}), "st": status},
        ).lastrowid


def kinds(rows):
    return sorted(r["kind"] for r in rows)


@pytest.fixture
def findings(engine, site):  # noqa: F811
    """One of each case the rules name."""
    made = {
        "big_loss": add(engine, site, "page_down", "changed", 40, page="https://shop-one.test/a"),
        "small_loss": add(engine, site, "query_down", "changed", 9.9),
        "edge_loss": add(engine, site, "ctr_drop", "changed", 10),  # 10 is not under 10
        "info_loss": add(engine, site, "page_down", "changed", 2, "info", page="https://shop-one.test/b"),
        "gain": add(engine, site, "page_up", "changed", 0, "info", page="https://shop-one.test/c"),
        "site_wide": add(engine, site, "segment", "changed", 4, "normal", evidence={"down": True}),  # counts no stake: its severity decides
        "site_wide_info": add(engine, site, "odd_day", "changed", 0, "info", evidence={"low": False}),
        "decay": add(engine, site, "decay", "decline", 25, page="https://shop-one.test/d"),
        "win": add(engine, site, "almost", "wins", 30),
        "small_win": add(engine, site, "top3", "wins", 5),
        "questions": add(engine, site, "questions", "wins", 0, "info", page="https://shop-one.test/q"),  # no stake, only information
        "technical": add(engine, site, "duplicate", "technical", 0, "normal", page="https://shop-one.test/e"),  # no stake by design: stays
        "broken": add(engine, site, "shown_broken", "technical", 12, page="https://shop-one.test/f"),  # a loss, found by a technical check
        "no_leads": add(engine, site, "no_leads", "leads", 0, "normal", page="https://shop-one.test/g"),
        "lead_big": add(engine, site, "lead_page", "leads", 4, "big", page="https://shop-one.test/h"),  # raises an alert: never hidden
        "lead_low": add(engine, site, "lead_low", "leads", 6, "normal", page="https://shop-one.test/i"),
        "rank_drop": add(engine, site, "rank_drop", "mix", 15),
        "rival_gap": add(engine, site, "rival_gap", "mix", 20),
        "track": add(engine, site, "track", "mix", 0, "info"),
        "task_result": add(engine, site, "task_result", "impact", 0, "info"),  # the result of my work is never a "smaller finding"
        "gone": add(engine, site, "almost", "wins", 2, "info", status="gone"),
    }
    return made


def test_the_floor_is_ten_clicks_a_month_and_today_keeps_its_own():
    assert rules.LIST_MIN_STAKE == 10 and rules.TODAY_MIN_STAKE == 5


def test_three_tabs_hold_every_open_finding_once(engine, site, findings):  # noqa: F811
    assert service.TABS == ("falling", "win", "worked")
    seen = []
    for tab in service.TABS:
        got = service.listing(engine, site, tab, small=True)
        seen += [r["id"] for r in got["rows"]] + [r["id"] for r in got["smaller"]]
    open_ids = [i for name, i in findings.items() if name != "gone"]
    assert sorted(seen) == sorted(open_ids)  # nothing is lost, nothing is listed twice


def test_falling_is_what_lost_clicks_and_can_win_the_rest(engine, site, findings):  # noqa: F811
    falling = service.listing(engine, site, "falling", small=True)
    assert kinds(falling["rows"]) == ["ctr_drop", "decay", "lead_page", "page_down", "rank_drop", "segment", "shown_broken"]
    assert kinds(falling["smaller"]) == ["odd_day", "page_down", "page_up", "query_down"]
    win = service.listing(engine, site, "win", small=True)
    assert kinds(win["rows"]) == ["almost", "duplicate", "no_leads", "rival_gap"]
    assert kinds(win["smaller"]) == ["lead_low", "questions", "top3", "track"]
    worked = service.listing(engine, site, "worked", small=True)
    assert kinds(worked["rows"]) == ["task_result"] and worked["smaller"] == []
    # The stored group stays on each row: the screen's Technical, Leads and Rank and clicks filters read it.
    assert {r["kind"]: r["group"] for r in falling["rows"]}["shown_broken"] == "technical"
    assert {r["kind"]: r["group"] for r in win["rows"]}["rival_gap"] == "mix"


def test_findings_under_ten_clicks_are_left_out_of_the_list_and_counted(engine, site, findings):  # noqa: F811
    falling = service.listing(engine, site, "falling")
    assert "smaller" not in falling and falling["hidden"] == 4 and falling["min_stake"] == 10
    assert all(r["at_stake"] >= 10 or r["kind"] in service.NO_STAKE or r["severity"] == "big" for r in falling["rows"])
    ids = {r["id"] for r in falling["rows"]}
    assert findings["edge_loss"] in ids and findings["small_loss"] not in ids
    assert findings["site_wide"] in ids  # counts no stake, severity normal: stays
    assert findings["lead_big"] in ids  # 4 clicks a month, but it raises an alert
    assert findings["gain"] not in ids and findings["info_loss"] not in ids and findings["site_wide_info"] not in ids


def test_kinds_that_count_no_clicks_stay_unless_they_are_only_information(engine, site, findings):  # noqa: F811
    win = service.listing(engine, site, "win")
    ids = {r["id"] for r in win["rows"]}
    assert findings["technical"] in ids and findings["no_leads"] in ids  # at stake "—", severity normal
    assert findings["questions"] not in ids and findings["track"] not in ids  # at stake "—", only information
    assert win["hidden"] == 4


def test_tab_counts_leave_the_smaller_ones_out_and_say_how_many(engine, site, findings):  # noqa: F811
    counts = service.counts(engine, [site])
    assert (counts["falling"]["open"], counts["falling"]["small"]) == (7, 4)
    assert (counts["win"]["open"], counts["win"]["small"]) == (4, 4)
    assert (counts["worked"]["open"], counts["worked"]["small"]) == (1, 0)
    assert counts["win"]["small_by"] == {"wins": 2, "leads": 1, "mix": 1}
    assert counts["falling"]["small_by"] == {"changed": 4}
    assert (counts["technical"]["open"], counts["technical"]["small"]) == (2, 0)  # the stored groups are counted the same way
    assert (counts["wins"]["open"], counts["wins"]["small"]) == (1, 2)


def test_the_smaller_ones_stay_reachable(engine, site, findings):  # noqa: F811
    got = service.listing(engine, site, "win", small=True)
    assert {r["id"] for r in got["smaller"]} == {findings["small_win"], findings["questions"], findings["lead_low"], findings["track"]}
    assert got["hidden"] == len(got["smaller"]) == 4
    assert service.one(engine, findings["small_win"])["id"] == findings["small_win"]  # #insights/<id> still opens it
    with engine.connect() as conn:
        assert conn.execute(text("SELECT COUNT(*) FROM search_findings")).scalar() == len(findings)  # nothing is deleted


def test_the_totals_on_top_still_count_the_smaller_findings(engine, site, findings):  # noqa: F811
    summary = service.listing(engine, site, "falling")["summary"]
    # page_down 40, ctr_drop 10, query_down 9.9, decay 25, shown_broken 12, lead_page 4, rank_drop 15 lost; almost 30, top3 5, lead_low 6, rival_gap 20 to win.
    assert summary["to_recover"] == round(40 + 10 + 9.9 + 25 + 12 + 4 + 15)
    assert summary["to_win"] == 30 + 5 + 6 + 20
    assert summary["open"] == 14  # every open finding that isn't only information, smaller ones too


def test_the_other_states_list_everything(engine, site, findings):  # noqa: F811
    gone = service.listing(engine, site, "win", "gone")
    assert [r["id"] for r in gone["rows"]] == [findings["gone"]] and gone["hidden"] == 0  # 2 clicks, only information: still listed


def test_the_stored_groups_still_answer_and_follow_the_same_rule(engine, site, findings):  # noqa: F811
    first = service.listing(engine, site, "first")
    assert all(r["at_stake"] >= 10 or r["kind"] in service.NO_STAKE or r["severity"] == "big" for r in first["rows"]) and first["rows"]
    wins = service.listing(engine, site, "wins")
    assert kinds(wins["rows"]) == ["almost"] and wins["hidden"] == 2
    assert kinds(service.listing(engine, site, "wins", small=True)["smaller"]) == ["questions", "top3"]
    with pytest.raises(Refused):
        service.listing(engine, site, "everything")


def test_today_keeps_its_own_floor_of_five(engine, site):  # noqa: F811
    six, four = add(engine, site, "almost", "wins", 6), add(engine, site, "top3", "wins", 4)
    assert [r["id"] for r in service.today_rows(engine, site)] == [six]  # 6 clicks a month: over Today's 5
    win = service.listing(engine, site, "win", small=True)
    assert win["rows"] == [] and {r["id"] for r in win["smaller"]} == {six, four}  # and under the lists' 10


def test_the_api_takes_the_tabs_and_small(engine, site, findings):  # noqa: F811
    client = create_app(engine=engine, auth=False).test_client()
    plain = client.get(f"/api/insights?site_id={site}&group=win").get_json()
    assert "smaller" not in plain and plain["hidden"] == 4 and plain["counts"]["win"]["open"] == 4
    more = client.get(f"/api/insights?site_id={site}&group=win&small=1").get_json()
    assert len(more["smaller"]) == 4 and [r["id"] for r in more["rows"]] == [r["id"] for r in plain["rows"]]
    assert client.get(f"/api/insights?site_id={site}&group=nope").status_code == 400
    assert client.get(f"/api/insights/coverage?site_id={site}").get_json()["tracked"] == 0
