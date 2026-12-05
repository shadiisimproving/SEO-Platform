"""Expert test 2026-12-05, track A: lead events, the long view, Done by you, Keywords on page 1, site problems in Do these
first, Today's visits as Traffic's, Clarity grouped and dead clicks. Made-up sites only; numbers worked out by hand."""
import json
from datetime import date, timedelta

import pytest
from sqlalchemy import text

from seo.collectors import common, others
from seo.insights import service as insights
from seo.metrics import ga4_checks, google_updates, leads as lead_rules, long_view, service, today

END = date(2026, 11, 16)


@pytest.fixture
def site(engine):
    with engine.begin() as conn:
        site_id = conn.execute(text("INSERT INTO sites (host, start_url, kind) VALUES ('shop-one.test', 'https://shop-one.test/', 'own')")).lastrowid
        conn.execute(text("INSERT INTO google_connections (label, kind, secret, last4) VALUES ('T', 'robot', 'x', 'y')"))
        for source, prop in (("gsc", "sc-domain:shop-one.test"), ("ga4", "1")):
            conn.execute(text("INSERT INTO site_sources (site_id, source, connection_id, property, data_through) VALUES (:s, :c, 1, :p, :d)"), {"s": site_id, "c": source, "p": prop, "d": END})
    return site_id


def _visits(engine, site_id, day, sessions, key_events=0, leads=0):
    with engine.begin() as conn:
        conn.execute(
            text("INSERT INTO ga4_source_daily (site_id, day, row_hash, channel, source, medium, sessions, users, key_events, leads) VALUES (:s, :d, :h, 'Organic Search', 'google', 'organic', :x, :x, :k, :l)"),
            {"s": site_id, "d": day, "h": common.digest("o"), "x": sessions, "k": key_events, "l": leads},
        )
        conn.execute(text("INSERT IGNORE INTO coverage (site_id, source, day, `rows`) VALUES (:s, 'ga4', :d, 1)"), {"s": site_id, "d": day})


def _event(engine, site_id, day, name, count, sessions=None):
    with engine.begin() as conn:
        conn.execute(
            text("INSERT INTO ga4_key_event_daily (site_id, day, report, row_hash, event_hash, event_name, key_events, sessions) VALUES (:s, :d, 'source', :h, :e, :n, :k, :x)"),
            {"s": site_id, "d": day, "h": common.digest(name, "o"), "e": common.digest(name), "n": name, "k": count, "x": sessions if sessions is not None else count},
        )


def _pick(engine, site_id, name):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO site_rules (site_id, kind, pattern) VALUES (:s, :k, :p)"), {"s": site_id, "k": lead_rules.RULE, "p": name})


def _switch(engine, site_id, until=END):
    """1 Aug - END, 100 visits a day. "page_seen" is sent on 80 visits a day until 31 Oct, then never; "booking_made" on
    2 visits a day all along. Key events: 82 a day, then 2."""
    day = date(2026, 8, 1)
    while day <= until:
        seen = 80 if day <= date(2026, 10, 31) else 0
        _visits(engine, site_id, day, 100, seen + 2)
        if seen:
            _event(engine, site_id, day, "page_seen", seen)
        _event(engine, site_id, day, "booking_made", 2)
        day += timedelta(days=1)


# ---- C1: one key event stopping is named, and no "Losing leads" rests on key events --------------------------------


def test_one_key_event_stopping_is_named_and_the_total_change_is_left_out(engine, site):
    _switch(engine, site)
    changes = ga4_checks.tracking_changes(engine, site, lead_rules.KEY_EVENTS)
    named = [c for c in changes if c.get("event")]
    assert ("2026-11-01", "stopped", "page_seen") in [(c["day"], c["kind"], c["event"]) for c in named]
    # The total fell the same day: the named change says it better, so no unnamed change within a week of it.
    stop = date(2026, 11, 1)
    assert not [c for c in changes if not c.get("event") and abs((date.fromisoformat(c["day"]) - stop).days) <= 7]


def test_without_lead_events_today_asks_to_pick_them_and_never_says_losing_leads(engine, site):
    _switch(engine, site)
    todo = today.today(engine, site)["todo"]
    assert not [row for row in todo if row["kind"] == "leads_drop"]
    row = next(row for row in todo if row["kind"] == "pick_leads")
    assert row["reason"] == "setup" and row["link"] == "#settings" and row["severity"] == "warn"
    assert row["words"]["title"] == ["Pick your lead events", {}]
    # The named change is said as the likely cause.
    assert row["words"]["cause"] == ["“{event}” stopped being sent on {day}", {"event": "page_seen", "day": "2026-11-01"}]


def test_with_lead_events_picked_there_is_nothing_to_pick(engine, site):
    _switch(engine, site)
    _pick(engine, site, "booking_made")
    assert not [row for row in today.today(engine, site)["todo"] if row["kind"] == "pick_leads"]


def test_key_events_by_name_list_each_event_with_the_period_before(engine, site):
    _switch(engine, site)
    _pick(engine, site, "booking_made")
    scope = service.Scope(engine, site, "2026-11-01", "2026-11-14", "2026-10-18", "2026-10-31")
    events = {e["name"]: e for e in service.conversions(scope)["events"]}
    # 14 days each: booking_made 2 a day both times; page_seen 0 now, 80 a day before.
    assert events["booking_made"]["key_events"] == 28 and events["booking_made"]["key_events_before"] == 28 and events["booking_made"]["lead"] is True
    assert events["page_seen"]["key_events"] == 0 and events["page_seen"]["key_events_before"] == 1120 and events["page_seen"]["lead"] is False


# ---- C4: the long view ---------------------------------------------------------------------------------------------


def _clicks(engine, site_id, first, last, per_day):
    with engine.begin() as conn:
        day = first
        while day <= last:
            conn.execute(text("INSERT INTO gsc_daily (site_id, day, clicks, impressions, position) VALUES (:s, :d, :c, :i, 8)"), {"s": site_id, "d": day, "c": per_day, "i": per_day * 20})
            day += timedelta(days=1)


def test_long_view_compares_the_last_90_days_with_the_best_and_a_year_before(engine, site):
    start = END - timedelta(days=long_view.LOOK_BACK - 1)
    fall = END - timedelta(days=200)
    _clicks(engine, site, start, fall, 50)  # 50 a day for months
    _clicks(engine, site, fall + timedelta(days=1), END, 10)  # then 10 a day
    view = long_view.check(engine, site, END)
    assert view["now"] == 900 and view["best"] == 4500 and view["below_best"] == 80 and view["far_below"] is True
    # A year before (52 weeks back) was still 50 a day: 4,500, so −80%.
    assert view["year"] == 4500 and view["vs_year"] == -80
    assert view["stake"] == round((4500 - 900) * 30 / 90)
    said = long_view.words(view)
    assert said["title"][0] == "Google clicks are {pct}% below {best_from_month} – {best_to_month}" and said["title"][1]["pct"] == 80
    assert [v["host"] for v in long_view.for_sites(engine, [site])] == ["shop-one.test"]


def test_long_view_is_quiet_when_clicks_are_near_their_best(engine, site):
    _clicks(engine, site, END - timedelta(days=300), END, 40)
    view = long_view.check(engine, site, END)
    assert view["below_best"] == 0 and view["far_below"] is False
    assert long_view.for_sites(engine, [site]) == []


def test_long_view_needs_90_days(engine, site):
    _clicks(engine, site, END - timedelta(days=30), END, 40)
    assert long_view.check(engine, site, END) is None


def test_the_long_drop_is_a_row_on_today_and_can_rank_first(engine, site):
    start = END - timedelta(days=long_view.LOOK_BACK - 1)
    _clicks(engine, site, start, END - timedelta(days=200), 50)
    _clicks(engine, site, END - timedelta(days=199), END, 10)
    todo = today.today(engine, site)["todo"]
    row = next(row for row in todo if row["kind"] == "long_drop")
    assert row["rank"] == today.LOSING_RESULTS and row["words"]["title"][1]["pct"] == 80 and row["severity"] == "crit"
    assert todo.index(row) == 0  # nothing else is losing as much
    assert today.today(engine, site)["results"]["long_view"][0]["below_best"] == 80


# ---- C4: Google update "usual ups and downs" -----------------------------------------------------------------------


class _Days:
    """A stand-in for google_updates.Days: a window's clicks from a {day: clicks} map."""

    def __init__(self, clicks):
        self.clicks = clicks

    def window(self, span):
        days = [span[0] + timedelta(days=n) for n in range((span[1] - span[0]).days + 1)]
        if any(d not in self.clicks for d in days):
            return None
        return {"clicks": sum(self.clicks[d] for d in days)}


def test_usual_swing_skips_windows_another_update_touched_and_is_capped():
    began = date(2026, 6, 1)
    span = google_updates.windows(began, date(2026, 6, 14), date(2026, 8, 1))
    assert span is not None
    clicks, day = {}, date(2025, 6, 1)
    while day < began:
        clicks[day] = 100 + (10 if day.toordinal() % 14 < 7 else 0)  # a small steady wobble
        day += timedelta(days=1)
    calm = google_updates.usual_swing(_Days(clicks), span)
    # Another update's collapse in the weeks before: the steps across it would make the swing huge.
    crash = (date(2026, 3, 1), date(2026, 3, 14))
    wild = dict(clicks)
    for d in list(wild):
        if d >= crash[0]:
            wild[d] = 20 + (2 if d.toordinal() % 14 < 7 else 0)
    unshielded = google_updates.usual_swing(_Days(wild), span)
    shielded = google_updates.usual_swing(_Days(wild), span, [crash])
    assert calm is not None and calm <= google_updates.SWING_CAP
    assert unshielded is not None and unshielded <= google_updates.SWING_CAP  # never wider than the cap
    assert shielded is not None and shielded < 20 and shielded <= unshielded


# ---- M3: Done by you, Went away by themselves ----------------------------------------------------------------------


def _finding(engine, site_id, kind, key, status, page="https://shop-one.test/a/"):
    with engine.begin() as conn:
        conn.execute(
            text("INSERT INTO search_findings (site_id, kind, grp, finding_key, page, severity, at_stake, evidence, status, first_seen, gone_at) "
                 "VALUES (:s, :k, 'decline', :f, :p, 'big', 10, '{}', :st, UTC_TIMESTAMP(3) - INTERVAL 20 DAY, IF(:st = 'gone', UTC_TIMESTAMP(3) - INTERVAL 2 DAY, NULL))"),
            {"s": site_id, "k": kind, "f": key, "p": page, "st": status},
        )


def test_done_by_you_counts_only_work_done_and_good_news_ending_is_not_counted(engine, site):
    _finding(engine, site, "page_down", "gone-alone", "gone")
    _finding(engine, site, "page_down", "gone-after-task", "gone", page="https://shop-one.test/b/")
    _finding(engine, site, "decay", "marked-done", "done", page="https://shop-one.test/c/")
    _finding(engine, site, "page_up", "good-news-over", "gone", page="https://shop-one.test/d/")
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO tasks (title, status, site_id, source, completed_at) VALUES ('Fix /b/', 'done', :s, :src, UTC_TIMESTAMP(3))"),
                     {"s": site, "src": json.dumps({"type": "search", "key": "gone-after-task"})})
    s = insights.summary(engine, [site])
    assert s["done"] == 2 and s["fixed"] == 2  # marked done, and gone after a done task
    assert s["went_away"] == 1  # only /a/: /d/ was good news


# ---- M4: Keywords on page 1 ----------------------------------------------------------------------------------------


def _track(engine, site_id, keyword):
    with engine.begin() as conn:
        kid = conn.execute(text("INSERT INTO keywords (keyword, keyword_hash, country, language) VALUES (:k, :h, 'ES', 'es')"), {"k": keyword, "h": common.digest(keyword)}).lastrowid
        conn.execute(text("INSERT INTO site_keywords (site_id, keyword_id) VALUES (:s, :k)"), {"s": site_id, "k": kid})


def _query(engine, site_id, day, query, impressions, position):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO gsc_query (site_id, day, query_hash, query, clicks, impressions, position) VALUES (:s, :d, :h, :q, 1, :i, :p)"),
                     {"s": site_id, "d": day, "h": common.digest(query), "q": query, "i": impressions, "p": position})


def test_keywords_on_page_1_need_20_impressions_and_say_was_only_with_earlier_data(engine, site):
    for keyword in ("tapas seville", "flamenco tickets", "alcazar hours"):
        _track(engine, site, keyword)
    for back in range(28):
        day = END - timedelta(days=back)
        _query(engine, site, day, "tapas seville", 2, 4.0)  # 56 impressions at 4: page 1
        if back < 2:
            _query(engine, site, day, "flamenco tickets", 3, 2.0)  # 6 impressions: too few to say
        _query(engine, site, day, "alcazar hours", 1, 18.0)  # 28 impressions at 18: not page 1
    p = today.page_one(engine, site)
    assert p["value"] == 1 and p["of"] == 3 and p["counted"] == 2 and p["min_impressions"] == 20
    assert p["was"] is None  # nothing stored before these 28 days
    for back in range(28, 56):
        _query(engine, site, END - timedelta(days=back), "alcazar hours", 1, 8.0)  # page 1 the 28 days before
    assert today.page_one(engine, site)["was"] == 1


# ---- M9: site problems compete, whole sentences --------------------------------------------------------------------


def test_stale_rank_checks_and_broken_links_are_rows_in_do_these_first(engine, site):
    _track(engine, site, "tapas seville")
    with engine.begin() as conn:
        kid = conn.execute(text("SELECT id FROM keywords WHERE keyword = 'tapas seville'")).scalar()
        target = conn.execute(text("INSERT INTO serp_targets (keyword_id, engine, device) VALUES (:k, 'google', 'desktop')"), {"k": kid}).lastrowid
        conn.execute(text("INSERT INTO serp_checks (target_id, tool, real_location, depth, status, ai_state, checked_at) VALUES (:t, 'SerpApi', '', 10, 'ok', 'absent', UTC_TIMESTAMP(3) - INTERVAL 20 DAY)"), {"t": target})
        conn.execute(text("INSERT INTO link_scans (id, site_id, status, max_pages, check_external) VALUES (91, :s, 'complete', 10, 1)"), {"s": site})
        conn.execute(text("INSERT INTO link_issues (scan_id, category, target_url, reason, pages) VALUES (91, 'broken', 'https://shop-one.test/gone/', '404', '[\"https://shop-one.test/tours/\"]')"))
        conn.execute(text("INSERT INTO link_issues (scan_id, category, target_url, reason, pages) VALUES (91, 'broken', 'https://shop-one.test/old/', '404', '[\"https://shop-one.test/tours/\"]')"))
    rows = {row["kind"]: row for row in today.today(engine, site)["todo"]}
    stale = rows["stale_ranks"]
    assert stale["reason"] == "data_old" and stale["words"]["title"] == ["Google positions were last checked {n} days ago", {"n": 20}]
    broken = rows["broken_links"]
    assert broken["words"]["title"] == ["{n} broken links on your pages", {"n": 2}] and broken["words"]["detail"][1]["paths"] == "/tours/"


def test_slow_real_visitors_and_dead_clicks_with_their_pages_are_rows(engine, site):
    with engine.begin() as conn:
        conn.execute(text("INSERT INTO cwv_runs (site_id, url, strategy, field_data, lcp_ms, inp_ms, ran_at) VALUES (:s, 'https://shop-one.test/', 'mobile', 1, 5200, 150, UTC_TIMESTAMP(3))"), {"s": site})
        for back in range(10):
            raw = [{"metricName": others.DEAD_CLICK_PAGES, "information": [{"url": "https://shop-one.test/book/", "dead_clicks": 5}, {"url": "https://shop-one.test/", "dead_clicks": 1}]}]
            conn.execute(text("INSERT INTO clarity_daily (site_id, day, sessions, dead_clicks, raw) VALUES (:s, :d, 10, 6, :r)"), {"s": site, "d": END - timedelta(days=back), "r": json.dumps(raw)})
    rows = {row["kind"]: row for row in today._site_problems(engine, site)}
    assert rows["slow_pages"]["words"]["title"] == ["Real visitors wait {s} s for your pages to show", {"s": 5.2}]
    dead = rows["dead_clicks"]
    assert dead["words"]["title"][1] == {"n": 60, "v": 100}
    assert dead["pages"] == ["https://shop-one.test/book/", "https://shop-one.test/"]


def test_dead_click_pages_are_read_from_clarity_split_by_url():
    payload = [{"metricName": "DeadClickCount", "information": [
        {"URL": "https://shop-one.test/a/", "subTotal": "3"}, {"URL": "https://shop-one.test/b/", "subTotal": "9"}, {"URL": "", "subTotal": "4"}, {"URL": "https://shop-one.test/c/", "subTotal": "0"},
    ]}]
    assert others.dead_click_pages(payload) == [{"url": "https://shop-one.test/b/", "dead_clicks": 9}, {"url": "https://shop-one.test/a/", "dead_clicks": 3}]


def test_every_finding_title_is_a_whole_sentence():
    base = {"query": "", "page": "https://shop-one.test/", "evidence": {}, "kind": "ctr_drop"}
    assert today._finding_title(base) == "{path} gets fewer clicks at the same position"
    for kind in today._FINDING_TITLES:
        title = today._finding_title({**base, "kind": kind, "query": "tapas"})
        assert title not in ("{path}", "{query}", "/") and " " in title
    assert today._finding_title({**base, "kind": "something_new"}) == "{path}: worth a look"


# ---- Clarity gaps, one row -----------------------------------------------------------------------------------------


def test_clarity_gaps_on_several_sites_are_one_row_naming_them():
    gaps = [{"site_id": 2, "host": "shop-two.test", "hours": 60}, {"site_id": 1, "host": "shop-one.test", "hours": 50}]
    rows = today._clarity_gap_rows(gaps)
    assert len(rows) == 1
    row = rows[0]
    assert row["words"]["title"] == ["Clarity data lost in {n} h on {count} sites", {"n": today.CLARITY_LIMIT_HOURS - 60, "count": 2}]
    assert row["words"]["detail"] == ["Clarity keeps only 3 days of data: {hosts}", {"hosts": "shop-one.test, shop-two.test"}]
    assert row["host"] is None and row["hosts"] == ["shop-one.test", "shop-two.test"]
    one = today._clarity_gap_rows(gaps[:1])[0]
    assert one["host"] == "shop-two.test" and one["words"]["detail"] == ["Clarity keeps only 3 days of data.", {}]


# ---- M7: Today's visits are Traffic's ------------------------------------------------------------------------------


def test_today_visits_match_traffic_over_the_same_window(engine, site):
    with engine.begin() as conn:
        for back in range(60):
            conn.execute(text("INSERT INTO gsc_daily (site_id, day, clicks, impressions, position) VALUES (:s, :d, 10, 200, 7)"), {"s": site, "d": END - timedelta(days=back)})
    for back in range(60):
        _visits(engine, site, END - timedelta(days=back), 50 + back % 7, 3)
    answer = today.today(engine, site)
    w = answer["results"]["window"]
    span = w.get("ga4") or w
    scope = service.Scope(engine, site, span["from"], span["to"])
    total = sum(row["sessions"] for row in service.channels(scope)["channels"])
    assert answer["results"]["visits"]["value"] == total
