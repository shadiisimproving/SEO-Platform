"""Expert test fixes 2026-12-05, track D: page counts named by source, the AI search question list, the closest page of
mine beside a competitor's questions, Social's post language and the Queries & pages summary PDF. Made-up sites only."""
import json
import subprocess
from collections import Counter
from datetime import date, timedelta
from pathlib import Path

import pytest
from sqlalchemy import text

from seo.accounts.endpoints import EXPORT_SECTIONS
from seo.collectors import common
from seo.competitors import gap_relevance, insights
from seo.exports import fmt, pdf_out, registry
from seo.metrics import ai_search, service
from seo.pages import counts
from seo.serp import store
from seo.social import service as social

ROOT = Path(__file__).resolve().parent.parent
D1, D2 = date(2026, 10, 1), date(2026, 10, 2)


@pytest.fixture
def own(engine) -> int:
    with engine.begin() as conn:
        return conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES ('shop-one.test', 'https://shop-one.test/', 'own')")).lastrowid


def _pages(engine, host, rows):
    """rows: (path, read, lang)."""
    with engine.begin() as conn:
        domain = conn.execute(text("INSERT INTO domains (host) VALUES (:h)"), {"h": host}).lastrowid
        for path, read, lang in rows:
            url = f"https://{host}{path}"
            conn.execute(text("INSERT INTO pages (domain_id, url, url_hash, content_hash, lang) VALUES (:d, :u, :h, :c, :l)"),
                         {"d": domain, "u": url, "h": common.digest(url), "c": "h" if read else None, "l": lang})


def _keywords(engine, site_id, words):
    with engine.begin() as conn:
        for keyword in words:
            kid = conn.execute(text("INSERT INTO keywords (keyword, keyword_hash, country, language) VALUES (:k, :h, 'ES', 'es')"), {"k": keyword, "h": store.keyword_hash(keyword)}).lastrowid
            conn.execute(text("INSERT INTO site_keywords (site_id, keyword_id) VALUES (:s, :k)"), {"s": site_id, "k": kid})


# ---- M7: each page count, named by where it comes from ------------------------------------------------------------


def test_page_sources_name_every_count_and_leave_unknown_ones_empty(engine, own):
    with engine.connect() as conn:
        empty = counts.page_sources(conn, {own: "shop-one.test"})
    assert empty == {"reader": None, "health": None, "health_day": None, "sitemap": None, "on_google": None, "gsc": None}
    _pages(engine, "shop-one.test", [("/", True, "fr"), ("/visa/", True, "fr"), ("/tax/", True, "fr"), ("/draft/", False, None)])
    today = date.today()
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO health_audits (site_id, status, pages_read, counts, finished_at) VALUES (:s, 'complete', 5, :c, '2026-11-20 08:00:00')"),
                     {"s": own, "c": json.dumps({"pages_seen": 5, "sitemap": {"listed": 4}})})
        conn.execute(text("INSERT INTO health_audits (site_id, status, pages_read) VALUES (:s, 'running', 9)"), {"s": own})  # not finished: not counted
        for n, url in enumerate(("https://shop-one.test/", "https://shop-one.test/visa/")):
            conn.execute(text("INSERT INTO gsc_inspections (site_id, url_hash, url, verdict, coverage) VALUES (:s, :h, :u, 'PASS', 'Submitted and indexed')"), {"s": own, "h": f"i{n}", "u": url})
        for page in ("https://shop-one.test/", "https://shop-one.test/?x=1", "https://shop-one.test/visa/"):
            conn.execute(text("INSERT INTO gsc_page (site_id, day, page_hash, page, clicks, impressions) VALUES (:s, :d, :h, :p, 1, 10)"), {"s": own, "d": today, "h": common.digest(page), "p": page})
    with engine.connect() as conn:
        got = counts.page_sources(conn, {own: "shop-one.test"}, (today - timedelta(days=7)).isoformat(), today.isoformat())
    assert got == {"reader": 3, "health": 5, "health_day": "2026-11-20", "sitemap": 4, "on_google": 2, "gsc": 3}


# ---- AI search: Questions to win -----------------------------------------------------------------------------------


def test_junk_questions_are_dropped():
    assert ai_search.junk_question("12345")
    assert ai_search.junk_question("???")
    assert ai_search.junk_question("very well but they can say that every single condition must be met before the flamenco show starts")
    assert not ai_search.junk_question("flamenco lessons seville")
    assert not ai_search.junk_question("tapas tour")


TWELVE = [f"flamenco {w} seville" for w in ("lessons", "shoes", "dress", "show", "school", "festival")] + [
    "guitar lessons seville", "guitar shop seville", "guitar repair seville", "guitar tickets seville", "concert tickets seville", "opera tickets seville"]


def test_core_words_leave_out_the_word_every_keyword_shares(engine, own):
    _keywords(engine, own, TWELVE)
    with engine.connect() as conn:
        core = gap_relevance.core_words(conn, [own])
    assert "seville" not in core and "flamenco" not in core  # in half the keywords or more: says where, not the subject
    assert {"guitar", "tickets"} <= core
    assert gap_relevance.on_topic("", "best tapas bar in seville", core) is not True
    assert gap_relevance.on_topic("", "guitar lessons for adults", core) is True


def test_few_keywords_keep_every_topic_word(engine, own):
    _keywords(engine, own, ["seville flamenco", "seville guitar", "seville tapas"])
    with engine.connect() as conn:
        assert "seville" in gap_relevance.core_words(conn, [own])


def _copilot_site(engine, own, queries):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO google_connections (label, kind, secret, last4) VALUES ('T', 'robot', 'x', 'y')"))
        for source, prop in (("gsc", "sc-domain:shop-one.test"), ("ga4", "1")):
            conn.execute(text("INSERT INTO site_sources (site_id, source, connection_id, property, data_through) VALUES (:s, :c, 1, :p, :d)"), {"s": own, "c": source, "p": prop, "d": D2})
        conn.execute(text("INSERT INTO clarity_reports (site_id, kind, period_start, period_end, data, uploaded_at) VALUES (:s, 'ai', :a, :b, :d, UTC_TIMESTAMP(3))"),
                     {"s": own, "a": D1, "b": D2, "d": json.dumps({"citations": 5, "queries": queries})})


def test_questions_to_win_say_whether_they_are_on_topic_and_drop_junk(engine, own):
    _keywords(engine, own, TWELVE)
    _copilot_site(engine, own, [
        {"query": "guitar lessons near me", "citations": 2, "share": 5.0},
        {"query": "best tapas in seville", "citations": 1, "share": 5.0},
        {"query": "1234", "citations": 1, "share": 5.0},
    ])
    scope = service.Scope(engine, "all", D1.isoformat(), D2.isoformat(), None, None)
    data = service.ai_search(scope)
    queries = {q["query"]: q for q in data["copilot"]["sites"][0]["queries"]}
    assert set(queries) == {"guitar lessons near me", "best tapas in seville"}
    assert queries["guitar lessons near me"]["on_topic"] is True
    assert queries["best tapas in seville"]["on_topic"] is not True
    faq = [a["query"] for a in data["next_actions"] if a["kind"] == "faq"]
    assert "best tapas in seville" not in faq and "1234" not in faq


def test_an_action_about_a_page_google_has_not_indexed_says_so(engine, own):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO gsc_inspections (site_id, url_hash, url, verdict, coverage) VALUES (:s, 'a', 'https://shop-one.test/tickets/', 'NEUTRAL', 'Crawled - currently not indexed')"), {"s": own})
        conn.execute(text("INSERT INTO gsc_inspections (site_id, url_hash, url, verdict, coverage) VALUES (:s, 'b', 'https://shop-one.test/shoes/', 'PASS', 'Submitted and indexed')"), {"s": own})

    class Scope:
        pass

    scope = Scope()
    scope.engine = engine
    actions = [
        {"kind": "cta", "host": "shop-one.test", "path": "/tickets/"},
        {"kind": "faq", "host": "shop-one.test", "page": {"path": "/shoes/"}},
        {"kind": "cta", "host": "shop-one.test", "path": "/never-checked/"},
        {"kind": "cta", "host": "other.example", "path": "/tickets/"},
    ]
    ai_search.mark_not_indexed(scope, {own: "shop-one.test"}, actions)
    assert [a.get("not_indexed", False) for a in actions] == [True, False, False, False]


# ---- Competitors: the closest page of mine needs a core word -------------------------------------------------------


def test_closest_page_needs_a_shared_word_few_of_my_headings_use():
    def page(n, heading):
        words = {insights._stem(w) for w in insights.topic_words.tokens(heading)}
        return {"url": f"https://shop-one.test/{n}/"}, words

    candidates = [page(n, f"Guide pratique {topic}") for n, topic in enumerate(("flamenco", "guitare", "tapas", "corrida", "azulejos", "patios"))]
    candidates.append(page("paella", "Guide pratique de la paella"))
    tally = Counter(w for _, words in candidates for w in words)
    # "guide" and "pratique" are in every heading: two shared words, but neither names a subject.
    assert insights._closest_page("Guide pratique des horaires de bus", candidates, set(), tally) is None
    # "paella" is in one heading only: a real match.
    assert insights._closest_page("Guide pratique pour la paella de Seville", candidates, set(), tally)["url"] == "https://shop-one.test/paella/"


# ---- Social: posts in the site's own language ----------------------------------------------------------------------


def test_posts_default_to_the_language_most_of_the_sites_pages_use(engine, own):
    with engine.connect() as conn:
        assert social.site_language(conn, own) == "ar"  # nothing read yet: the owner's default
    _pages(engine, "shop-one.test", [("/", True, "fr-FR"), ("/a/", True, "fr"), ("/b/", True, "en")])
    with engine.connect() as conn:
        assert social.site_language(conn, own) == "fr"
    with engine.begin() as conn:
        other = conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES ('seville.example', 'https://seville.example/', 'own')")).lastrowid
    _pages(engine, "seville.example", [("/", True, "de"), ("/a/", True, "de")])
    with engine.connect() as conn:
        assert social.site_language(conn, other) == "ar"  # a language posts aren't written in falls back too
    assert social.day_view(engine, own)["post_lang"] == "fr"


# ---- Queries & pages: the summary PDF ------------------------------------------------------------------------------


def test_summary_pdf_is_short_and_has_the_numbers_and_the_biggest_moves(engine, own, monkeypatch):
    end = date(2026, 11, 8)
    monkeypatch.setattr(common, "google_today", lambda engine, now=None: end + timedelta(days=1))
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO site_sources (site_id, source, data_through) VALUES (:s, 'gsc', :d)"), {"s": own, "d": end})
        for back in range(60):
            conn.execute(text("INSERT INTO gsc_daily (site_id, day, clicks, impressions, position) VALUES (:s, :d, 20, 500, 7.0)"), {"s": own, "d": end - timedelta(days=back)})
        for n in range(40):
            query = f"flamenco show {n}"
            for back, clicks in ((3, 10 + n), (55, 2)):
                conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, :c, 100, 5)"),
                             {"s": own, "d": end - timedelta(days=back), "h": common.digest(query), "q": query, "c": clicks})
    args = {"site_id": str(own), "range": "28d", "compare": "prev"}
    full = registry.build(engine, "overview", args)
    for lang in ("en", "fr"):
        fmt.MISSING.clear()
        summary = registry.build(engine, "overview-summary", args, lang)
        assert summary.tiles and summary.tiles[0].value == full.tiles[0].value
        ids = [t.id for t in summary.tables]
        assert ids[-4:] == ["query_gaining", "query_losing", "page_gaining", "page_losing"]
        gaining = summary.tables[ids.index("query_gaining")]
        assert len(gaining.rows) == 8 and gaining.rows[0]["name"] == "flamenco show 39"  # the biggest moves only
        assert pdf_out.write(summary).startswith(b"%PDF-")
        assert not fmt.MISSING, f"no French for: {sorted(fmt.MISSING)}"
    assert EXPORT_SECTIONS["overview-summary"] == EXPORT_SECTIONS["overview"]


# ---- the screens' own helpers (node) -------------------------------------------------------------------------------


def _node(ask: dict):
    done = subprocess.run(["node", str(ROOT / "tests" / "js" / "fixall_d.cjs")], input=json.dumps(ask), capture_output=True, text=True, timeout=60)
    assert done.returncode == 0, done.stderr
    return json.loads(done.stdout)


COMMANDS = [
    {"label": "Today", "words": "home start"},
    {"label": "Backlinks", "words": "links pointing to me"},
    {"label": "Site health", "words": "errors audit speed"},
    {"label": "Leads", "words": "conversions key events forms calls"},
    {"label": "Queries & pages", "words": "overview search console clicks impressions"},
    {"label": "Company formation in Seville", "words": "Page · /company-formation-seville/", "order": 8},
    {"label": "/emirates-id-renewal/", "words": "Page · /emirates-id-renewal/", "order": 8},
]


@pytest.mark.parametrize("typed, first", [
    ("backlnks", "Backlinks"), ("helth", "Site health"), ("leads", "Leads"), ("conversions", "Leads"), ("queries", "Queries & pages"),
    ("overveiw", "Queries & pages"), ("emirates-id", "/emirates-id-renewal/"), ("formation seville", "Company formation in Seville"),
])
def test_command_search_finds_screens_and_pages_and_forgives_typos(typed, first):
    assert _node({"ask": "rank", "commands": COMMANDS, "q": typed})[0] == first


def test_command_search_does_not_guess_on_short_or_unrelated_words():
    assert _node({"ask": "rank", "commands": COMMANDS, "q": "zzz"}) == []
    assert _node({"ask": "close", "pairs": [["bac", "tax"], ["helth", "health"], ["backlnks", "backlinks"]]}) == [False, True, True]


def test_small_counts_show_as_before_and_after_not_a_percentage():
    assert _node({"ask": "few", "pairs": [[5, 2], [40, 19], [40, 20], [40, None]]}) == ["2 → 5", "19 → 40", None, None]


def test_a_chart_with_few_points_is_drawn_straight_with_dots():
    got = _node({"ask": "straight"})
    assert got["few"] == 6
    assert got["path"].startswith("M") and "C" not in got["path"] and got["path"].count("L") == 2
