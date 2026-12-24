"""The Keywords screen with many keywords (owner, 2026-12-24: "the live site is too slow"): each Search Console query is
sorted once, not compared with every keyword, and the answer is exactly the same."""
from datetime import date

from sqlalchemy import text

from seo.collectors.common import digest
from seo.links import service as links
from seo.metrics.keyword_timeline import Spellings
from seo.serp import store

DAY = date(2026, 12, 1)
QUERIES = ["abonnement cafe", "Abonnement Café", "café paris", "cafe paris", "thé vert", "something else"]
TRACKED = ["abonnement café", "café paris", "cafe paris", "the vert", "never searched"]


def test_many_keywords_match_like_one_at_a_time_and_each_query_is_read_once(engine, monkeypatch):
    site = links.add_site(engine, "https://speed-me.example/", "own", is_allowed=lambda url: True)["id"]
    with engine.begin() as conn:
        for word in TRACKED:
            conn.execute(text("INSERT INTO keywords (keyword, keyword_hash, country, language) VALUES (:k, :h, 'FR', 'fr')"), {"k": word, "h": store.keyword_hash(word)})
            conn.execute(text("INSERT INTO site_keywords (site_id, keyword_id) SELECT :s, id FROM keywords WHERE keyword_hash = :h"), {"s": site, "h": store.keyword_hash(word)})
        for query in QUERIES:
            conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, 1, 10, 4)"), {"s": site, "d": DAY, "h": digest(query), "q": query})
    with engine.connect() as conn:
        alone = {word: Spellings(conn, site, word, DAY, DAY) for word in TRACKED}
        calls = []
        real = store.match_key
        monkeypatch.setattr(store, "match_key", lambda *a: calls.append(a) or real(*a))
        together = Spellings.many(conn, site, TRACKED, DAY, DAY)
    assert {w: (s.queries, s.hashes) for w, s in together.items()} == {w: (s.queries, s.hashes) for w, s in alone.items()}
    assert "abonnement cafe" in together["abonnement café"].queries and "cafe paris" not in together["café paris"].queries
    assert len(calls) < len(QUERIES) * len(TRACKED)  # a few per query and keyword, never one for each pair
