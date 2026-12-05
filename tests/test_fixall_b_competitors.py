"""Track B fixes of the expert test (2026-12-05) on Competitors: ranking moves kept out of the Changes total and named by
engine, All sites never fewer than one site, They beat you on ordered by searches, one count for the profile header and
its Keywords tab, no French in English, and titles saved as "?" never shown as "?"."""
import re
from datetime import date, timedelta
from pathlib import Path

from sqlalchemy import text

from seo.collectors.common import digest
from seo.competitors import collective, profile, quality
from seo.core import charset
from seo.serp import volumes
from tests.test_competitors_backend import add_page_change, add_rival, scalar, second_site, seed, world  # noqa: F401  (world is a fixture)

MOCKUPS = Path(__file__).resolve().parent.parent / "design" / "mockups"


def _two_checks(world, keyword, engine_name, before, after, tool="Bright Data"):
    """Two checks of the same keyword by one tool: the rival moves from `before` to `after` (lists of addresses)."""
    seed(world.engine, world.own, keyword, before, tool=tool, search_engine=engine_name)
    seed(world.engine, world.own, keyword, after, tool=tool, search_engine=engine_name)


# ---- M5: Changes total, engine names, All sites ---------------------------------------------------

def test_ranking_moves_stay_out_of_changes_unless_a_fresh_google_check_found_them(world):
    add_rival(world)
    add_page_change(world, "rival.example")
    _two_checks(world, "seville tapas", "duckduckgo", ["https://rival.example/a", "https://other.example/"], ["https://other.example/", "https://x.example/", "https://rival.example/a"])
    answer = collective.moves(world.engine)
    rank = answer["rank_moves"]
    assert rank["total"] == 1 and rank["counted"] == 0 and rank["down"] == 1
    assert rank["engines"] == {"duckduckgo": {"up": 0, "down": 1, "ai": 0}}
    assert answer["page_changes"] == 1 and answer["total"] == 1 and answer["all"] == 2  # the move is listed, not counted
    moved = next(m for m in answer["moves"] if m["kind"].startswith("rank_"))
    assert moved["engine"] == "duckduckgo" and moved["counted"] is False

    _two_checks(world, "seville flamenco", "google", ["https://x.example/", "https://y.example/", "https://rival.example/b"], ["https://rival.example/b"], tool="SerpApi")
    answer = collective.moves(world.engine)
    assert answer["rank_moves"]["counted"] == 1 and answer["total"] == 2 and answer["all"] == 3
    assert answer["rank_moves"]["engines"]["google"]["up"] == 1

    with world.engine.begin() as conn:  # an old Google check no longer counts in Changes
        conn.execute(text("UPDATE serp_checks SET checked_at = UTC_TIMESTAMP(3) - INTERVAL :d DAY"), {"d": collective.FRESH_GOOGLE_DAYS + 2})
    answer = collective.moves(world.engine)
    assert answer["rank_moves"]["total"] == 2 and answer["rank_moves"]["counted"] == 0 and answer["total"] == 1


def test_all_sites_counts_every_move_even_past_the_rows_sent(world, monkeypatch):
    two = second_site(world)
    add_rival(world)
    add_rival(world, site_id=two)
    for n in range(3):
        add_page_change(world, "rival.example", kind=("title", "h1", "content")[n])
    _two_checks(world, "seville tapas", "duckduckgo", ["https://rival.example/a"], ["https://x.example/", "https://y.example/", "https://rival.example/a"])
    one = collective.moves(world.engine, world.own)
    monkeypatch.setattr(collective, "MOVE_ROWS", 2)  # All sites lists far more than it can send
    every = collective.moves(world.engine)
    assert len(every["moves"]) == 2
    assert every["rank_moves"]["total"] >= one["rank_moves"]["total"] == 1
    assert every["page_changes"] >= one["page_changes"] == 3


# ---- M10: They beat you on, by searches -----------------------------------------------------------

def test_they_beat_you_on_puts_search_volume_first_then_impressions(world, monkeypatch):
    add_rival(world)
    for word in ("seville quiet", "seville seen", "seville searched", "seville crowded"):
        seed(world.engine, world.own, word, ["https://rival.example/a", "https://me.example/a"])
    seed(world.engine, world.own, "seville crowded", ["https://rival.example/a", "https://rival-two.example/", "https://me.example/a"])
    day = date(2026, 10, 1)
    with world.engine.begin() as conn:
        volumes.save(conn, "seville searched", "file", "volumes.csv", "FR", "fr", "2026-09", 900, None)
        for query, shown in (("seville seen", 300), ("Séville seen", 40)):  # every spelling adds up when one is tracked
            conn.execute(
                text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, 1, :i, 4)"),
                {"s": world.own, "d": day, "h": digest(query), "q": query, "i": shown},
            )
    monkeypatch.setattr(collective, "_demand_windows", lambda engine, sites: {s["id"]: (day - timedelta(days=27), day) for s in sites})
    answer = collective.keywords(world.engine, world.own)
    order = [k["keyword"] for k in answer["keywords"]]
    assert order[:2] == ["seville searched", "seville seen"]
    by = {k["keyword"]: k["demand"] for k in answer["keywords"]}
    assert by["seville searched"] == {"value": 900, "source": "volume", "from": "volumes.csv", "month": "2026-09"}
    assert by["seville seen"] == {"value": 340, "source": "impressions", "days": collective.DEMAND_DAYS}
    assert by["seville quiet"] is None and answer["order"] == "mixed"


def test_without_volume_or_impressions_most_competitors_ahead_still_leads(world):
    add_rival(world)
    seed(world.engine, world.own, "seville one", ["https://rival.example/a", "https://me.example/a"])
    answer = collective.keywords(world.engine, world.own)
    assert answer["order"] == "ahead" and answer["keywords"][0]["demand"] is None


# ---- the profile: header and tab, one computation -------------------------------------------------

def test_profile_header_counts_the_same_rows_as_its_keywords_tab(world):
    rival = add_rival(world)
    seed(world.engine, world.own, "seville map", ["https://me.example/a"], search_engine="google")
    seed(world.engine, world.own, "seville map", ["https://me.example/a"], search_engine="duckduckgo", tool="Bright Data")
    seed(world.engine, world.own, "seville bus", ["https://rival.example/a", "https://me.example/b"], search_engine="google")
    seed(world.engine, world.own, "seville bus", ["https://me.example/b", "https://rival.example/a"], search_engine="duckduckgo", tool="Bright Data")
    p = profile.profile(world.engine, world.own, rival)
    assert len(p["keywords"]) == 4  # every engine's row is still sent
    counted = [k for k in p["keywords"] if k["counted"]]
    assert {(k["keyword"], k["engine"]) for k in counted} == {("seville map", "google"), ("seville bus", "google")}
    for status in ("shared", "theirs_only", "mine_only"):
        assert p["compare"][status] == sum(1 for k in counted if k["status"] == status)
    assert p["compare"]["mine_only"] == 1 and p["compare"]["shared"] == 1


# ---- French in English ----------------------------------------------------------------------------

def test_no_french_text_is_handed_to_t_as_the_english_words():
    """t("…") takes the English words; French goes in the FR maps. "of 36 aperçu IA" showed in English (expert test)."""
    accents = "àâçéèêëîïôûùœ"
    ternary = re.compile(r'\bt\([^()]*\?\s*"[^"]*"\s*:\s*"[^"]*[' + accents + r'][^"]*"')
    plain = re.compile(r'\bt\("[^"]*[' + accents + r'][^"]*"\)')
    found = [f"{path.name}:{n}" for path in MOCKUPS.glob("*.js") for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1) if ternary.search(line) or plain.search(line)]
    assert found == []


# ---- titles saved as "?" --------------------------------------------------------------------------

def test_a_title_latin1_turned_into_question_marks_is_cut_or_left_out():
    assert charset.readable("??? ????? | Seville Tours") == "… Seville Tours"
    assert charset.readable("??????? ?????? ????") is None
    assert charset.readable("Federal Tax Office of Seville and Andalusia - ?????? ????????? ???????") == "Federal Tax Office of Seville and Andalusia - …"
    assert charset.readable("What?? Really") == "What?? Really" and not charset.damaged("What?? Really")
    assert charset.readable("Севилья | Туры") == "Севилья | Туры" and charset.readable(None) is None


def test_link_domains_with_a_lost_title_have_it_read_again(world):
    world.pages["seville-ru.example/"] = "<html><head><meta charset='utf-8'><title>Севилья — туры</title></head><body>Привет</body></html>"
    with world.engine.begin() as conn:
        conn.execute(text("INSERT INTO link_domains (domain, quality, page_title) VALUES ('seville-ru.example', 'good', '??????? ? ????')"))
        conn.execute(text("INSERT INTO link_domains (domain, quality, page_title) VALUES ('seville-fine.example', 'good', 'Seville, fine')"))
    assert quality.queue_title_reads(world.engine) is not None
    quality.run_title_reads(None, world.engine)
    assert scalar(world.engine, "SELECT page_title FROM link_domains WHERE domain = 'seville-ru.example'") == "Севилья — туры"
    assert scalar(world.engine, "SELECT quality FROM link_domains WHERE domain = 'seville-ru.example'") == "good"  # the verdict stays
    assert quality.queue_title_reads(world.engine) is None  # nothing lost any more
