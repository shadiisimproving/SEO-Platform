"""The whole site faster (owner, 2026-12-24: "overall website speed is too bad"): the Google updates card reads a site's
history once with the same answers as before, and an upload only makes browsers download the files that changed."""
import os
import re
from datetime import date, timedelta

import pytest
from sqlalchemy import text

from seo.collectors.common import digest
from seo.metrics import google_updates as gu
from seo.metrics.service import Scope
from seo.web import create_app

END = date(2026, 11, 7)
UPDATES = [("u-early", date(2026, 11, 5), None), ("u-rolling", date(2026, 11, 1), None), ("u-core", date(2026, 9, 1), date(2026, 9, 10)),
           ("u-spam", date(2026, 7, 6), date(2026, 7, 8)), ("u-old", date(2026, 1, 12), date(2026, 1, 20)), ("u-first", date(2025, 6, 3), date(2025, 6, 9))]


def _site(engine, host, drop_from, missing=()):
    """About 17 months of days with a weekly rhythm, a brand query, a fall, and days Search Console never sent."""
    with engine.begin() as conn:
        site = conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES (:h, :u, 'own')"), {"h": host, "u": f"https://{host}/"}).lastrowid
        conn.execute(text("INSERT INTO site_sources (site_id, source, data_through) VALUES (:s, 'gsc', :d)"), {"s": site, "d": END})
        conn.execute(text("INSERT INTO site_rules (site_id, kind, pattern) VALUES (:s, 'brand', :p)"), {"s": site, "p": "shop café"})
        daily, queries, day, n = [], [], date(2025, 6, 1), 0
        while day <= END:
            clicks = (60 if day >= drop_from else 100) + day.weekday() * 3 + n % 11
            if day not in missing:
                daily.append({"s": site, "d": day, "c": clicks, "i": clicks * 20, "p": 5 + n % 4})
                queries += [{"s": site, "d": day, "h": digest(q), "q": q, "c": c} for q, c in (("Shop Cafe dubai", 5 + n % 7), ("company setup", 30))]
            day, n = day + timedelta(days=1), n + 1
        conn.execute(text("INSERT INTO gsc_daily (site_id, day, clicks, impressions, position) VALUES (:s, :d, :c, :i, :p)"), daily)
        conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, :c, 100, 4)"), queries)
    return site


@pytest.fixture
def two_sites(engine):
    first = _site(engine, "speed-one.test", date(2026, 9, 11))
    second = _site(engine, "speed-two.test", date(2026, 7, 9), missing={date(2026, 7, 1), date(2025, 9, 5)})
    with engine.begin() as conn:
        for key, began, ended in UPDATES:
            conn.execute(text("INSERT INTO google_updates (id, name, kind, began, ended, url, read_at) VALUES (:i, :i, 'core', :b, :e, 'https://status.search.google.com/x', UTC_TIMESTAMP())"), {"i": key, "b": began, "e": ended})
    return first, second


def _reads(monkeypatch):
    seen, real = [], gu.Days.__init__
    monkeypatch.setattr(gu.Days, "__init__", lambda self, *a: seen.append(a) or real(self, *a))
    return seen


def test_one_site_reads_its_history_once_with_the_same_answers(engine, two_sites, monkeypatch):
    verdicts = set()
    for site in two_sites:
        with engine.connect() as conn:
            saved = {r["id"]: dict(r) for r in conn.execute(text("SELECT * FROM google_updates")).mappings()}
        seen = _reads(monkeypatch)
        got = gu.listing(engine, site, read=False)["updates"]
        assert len(seen) == 1 and len(got) >= 5
        alone = [gu.effect(Scope(engine, site, "2000-01-01", "2000-01-01"), saved[u["id"]]) for u in got]
        assert got == alone
        verdicts |= {u["verdict"] for u in got}
        assert any(u["before"]["brand_clicks"] for u in got if "before" in u)
    assert {"early", "lost", "no_data", "normal"} <= verdicts  # the sample covers each kind of answer


def test_all_sites_reads_each_history_once_with_the_same_answers(engine, two_sites, monkeypatch):
    with engine.connect() as conn:
        saved = {r["id"]: dict(r) for r in conn.execute(text("SELECT * FROM google_updates")).mappings()}
    seen = _reads(monkeypatch)
    got = gu.listing(engine, "all", read=False)["updates"]
    assert len(seen) == 2 and got
    for update in got:
        for row in update["sites"]:
            alone = gu.effect(Scope(engine, row["site_id"], "2000-01-01", "2000-01-01"), saved[update["id"]])
            assert (row["verdict"], row["clicks_pct"]) == (alone["verdict"], alone.get("clicks_pct"))


def test_an_upload_changes_only_the_addresses_of_files_that_changed(engine, tmp_path):
    (tmp_path / "index.html").write_text('<script src="one.js"></script><script src="two.js"></script><script src="gone.js"></script>')
    (tmp_path / "one.js").write_text("let a = 1;")
    (tmp_path / "two.js").write_text("let b = 1;")
    client = create_app(engine=engine, screens_dir=tmp_path, auth=False, secret_key="t").test_client()

    def stamps():
        return dict(re.findall(r'src="(\w+\.js)(?:\?v=(\w+))?"', client.get("/").get_data(as_text=True)))

    before = stamps()
    assert before["one.js"] and before["two.js"] and before["gone.js"] == ""
    for name in ("one.js", "two.js"):  # an upload: every file gets a new time
        os.utime(tmp_path / name, (2_000_000_000, 2_000_000_000))
    assert stamps() == before
    (tmp_path / "two.js").write_text("let b = 2;")  # same size, new content
    after = stamps()
    assert after["one.js"] == before["one.js"] and after["two.js"] != before["two.js"]
    assert "immutable" in client.get(f"/two.js?v={after['two.js']}").headers["Cache-Control"]


def test_todays_list_reads_each_history_once_then_keeps_it(engine, two_sites, monkeypatch):
    monkeypatch.setattr(gu, "TODAY_DAYS", 5000)
    gu._effects.clear()
    with engine.connect() as conn:
        saved = [dict(r) for r in conn.execute(text("SELECT * FROM google_updates WHERE ended IS NOT NULL ORDER BY began DESC")).mappings()]
    alone = [(u["id"], site, abs(round(e["clicks_pct"]))) for site in two_sites for u in saved
             if (e := gu.effect(Scope(engine, site, "2000-01-01", "2000-01-01"), u))["verdict"] == "lost"]
    seen = _reads(monkeypatch)
    rows = gu.today_rows(engine, None, list(two_sites))
    assert [(r["update_id"], r["site_id"], r["lost_pct"]) for r in rows] == alone and alone
    assert len(seen) == 2
    assert gu.today_rows(engine, None, list(two_sites)) == rows and len(seen) == 2  # kept
    with engine.begin() as conn:
        conn.execute(text("UPDATE site_rules SET pattern = 'company' WHERE site_id = :s AND kind = 'brand'"), {"s": two_sites[0]})
    gu.today_rows(engine, None, list(two_sites))
    assert len(seen) == 3  # new brand words: that site is worked out again, the other isn't


def test_brand_matching_gives_the_same_answers_as_the_plain_way():
    from itertools import product

    from seo.metrics import search

    def plain(query, words):
        import unicodedata
        def fold(v):
            clean = search.store.clean_keyword(v).casefold()
            return "".join(ch for ch in unicodedata.normalize("NFKD", clean) if not unicodedata.combining(ch))
        have = search._word_list(fold(query))
        return any((want := search._word_list(w)) and any(have[i:i + len(want)] == want for i in range(len(have) - len(want) + 1)) for w in words)

    queries = ["créer société Dubaï", "dubaihomes", "DUBAI  setup", "always-improving", "improving always", "always improving llc", "Straße 5", "strasse", "ＤＵＢＡＩ", "دبي visa", "", "a.b c", "K2 \u212a", "my_shop", "my shop"]
    brands = [["dubai"], ["always improving"], ["strasse"], ["creer societe"], ["دبي"], ["b c"], ["k"], ["my shop"], ["...", "k2"], [], ["shop", "dubai"]]
    for query, words in product(queries, brands):
        words = [search._fold(w) for w in words]
        assert search.is_brand(query, words) == plain(query, words), (query, words)
