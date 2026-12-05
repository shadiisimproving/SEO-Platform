"""Link gaps: automatic SEO-tool sites sort last and stay out of Add all; on-topic sites come first (SEO-expert test 2026-12-05)."""
from __future__ import annotations

from sqlalchemy import text

from seo.competitors import gap_relevance, gaps
from tests.test_competitors_backend import add_rival, track, world  # noqa: F401 - the shared world fixture


def test_tool_and_directory_sites_are_told_apart_by_name_or_title():
    assert gap_relevance.auto_site("bestseotoolbox.example", None)
    assert gap_relevance.auto_site("freebacklinkhub.example", "")
    assert gap_relevance.auto_site("plain.example", "PBN Backlinks Software: The Complete Guide To Building Authority")
    assert gap_relevance.auto_site("plain.example", "Web Visitors: A Complete Guide To Understanding, Tracking, And More")
    assert gap_relevance.auto_site("plain.example", "plain.example | Keyword Rankingss")
    assert gap_relevance.auto_site("plain.example", "Where to buy ? aged domains and backlinks ?")
    assert gap_relevance.auto_site("plain.example", "Plainsite - Annuaire web francophone (12 000 sites)")
    assert not gap_relevance.auto_site("cityguide.example", "City guide: where to eat in Seville")
    assert not gap_relevance.auto_site("frankfurt-news.example", "Frankfurt news")  # "rank" inside a word is not a ranking tool


def test_on_topic_needs_a_core_word_and_unknown_is_not_off_topic():
    words = {"seville", "empresa", "visado"}
    assert gap_relevance.on_topic("news.example", "Crear una empresa en Sevilla", words) is True
    assert gap_relevance.on_topic("seville-guide.example", None, words) is True  # the name says it
    assert gap_relevance.on_topic("shop.example", "Garden chairs on sale", words) is False
    assert gap_relevance.on_topic("blank.example", None, words) is None


def test_topic_words_keep_only_words_several_keywords_share(world):  # noqa: F811
    for keyword in ("empresa seville", "crear empresa seville", "empresa visado seville", "escuela seville"):
        track(world.engine, world.own, keyword)
    with world.engine.connect() as conn:
        words = gap_relevance.topic_words(conn, [world.own])
    assert {"empresa", "seville"} <= words and "escuela" not in words and "visado" not in words


def _title(engine, domain, title):
    with engine.begin() as conn:
        conn.execute(text("UPDATE link_domains SET page_title = :t WHERE domain = :d"), {"t": title, "d": domain})


def test_an_on_topic_site_beats_a_tool_site_that_links_to_every_competitor(world):  # noqa: F811
    for keyword in ("empresa seville", "crear empresa seville", "abrir empresa seville"):
        track(world.engine, world.own, keyword)
    first, second = add_rival(world), add_rival(world, "rival-two.example")
    gaps.import_referrers(world.engine, world.own, first, b"Source url,Toxic Score\nhttps://toolsite.example/a,2\nhttps://citynews.example/a,2\nhttps://quiet.example/a,1\n", "one.csv")
    gaps.import_referrers(world.engine, world.own, second, b"Source url,Toxic Score\nhttps://toolsite.example/b,2\nhttps://quiet.example/b,1\n", "two.csv")
    _title(world.engine, "toolsite.example", "Backlink Generator Software: Your Complete Guide To Growing Authority")
    _title(world.engine, "citynews.example", "Crear tu empresa en Seville: la guía")
    answer = gaps.link_gaps(world.engine, world.own)
    order = [g["domain"] for g in answer["gaps"] if g["domain"] in ("toolsite.example", "citynews.example", "quiet.example")]
    # On topic first (one competitor), then a plain one (two competitors), the tool site last though it links to both.
    assert order == ["citynews.example", "quiet.example", "toolsite.example"]
    tool = next(g for g in answer["gaps"] if g["domain"] == "toolsite.example")
    assert tool["auto_site"] is True and tool["quality"] == "good" and tool["tier"] == gap_relevance.AUTO_SITE  # the file still decides spam
    assert answer["funnel"]["auto_sites"] == 1 and answer["funnel"]["on_topic"] == 1
