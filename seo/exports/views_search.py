"""Search: Overview (Search Console), Insights and Keywords."""
from __future__ import annotations

from seo.exports import registry
from seo.exports.build import C, change, diff
from seo.exports.model import MAX_ROWS, Chart, Report, Series, Table, Tile
from seo.exports.registry import view

NO_MATCH = "Nothing matches these filters."
DIM_TITLES = {"query": "Queries", "page": "Pages", "country": "Countries", "device": "Devices"}
DIM_FIRST = {"query": ("Query", "text"), "page": ("Page", "url"), "country": ("Country", "text"), "device": ("Device", "text")}
SHOW_WORDS = {"gaining": "Gaining", "losing": "Losing", "new": "New", "lost": "Lost", "top3": "Top 3", "4-10": "Positions 4–10", "11-20": "Positions 11–20", "21+": "Positions 21+"}
MODE_WORDS = {"contains": "contains", "not": "doesn't contain", "exact": "is exactly", "regex": "matches"}


def _volume_source(volume: dict | None) -> str | None:
    """"Bing", or "From file: <name>", with its month: the same words as the Volume column's tag."""
    if not volume:
        return None
    where = "Bing" if volume.get("source") == "bing" else f"From file: {volume.get('name') or ''}"
    return f"{where}, {volume['month']}" if volume.get("month") else where


def _breakdown_table(search, scope, dim: str, show: str, brand: str, filters: dict | None, compare: bool) -> Table:
    data = search.breakdown(scope, dim, show, brand, filters, limit=MAX_ROWS + 1)
    first, kind = DIM_FIRST[dim]
    columns = [C("name", first, kind, width=5.2 if dim in ("query", "page") else 3), C("clicks", "Clicks", "int")]
    if compare:
        columns += [C("clicks_before", "Clicks before", "int"), C("clicks_change", "Change", "delta", get=lambda r: diff(r.get("clicks"), r.get("clicks_before")))]
    columns += [C("impressions", "Impressions", "int"), C("click_rate", "Click rate", "pct100"), C("position", "Position", "position")]
    if compare:
        columns.append(C("position_before", "Position before", "position"))
    if dim == "query" and data.get("has_brand"):
        columns.append(C("brand", "Brand", "bool"))
    picked = filters or {}
    narrowed = show != "all" or brand not in ("all", "", None) or bool(picked.get("q")) or any(picked.get(k) is not None for k in ("min_clicks", "min_impressions", "pos_from", "pos_to"))
    return Table(dim, DIM_TITLES[dim], columns, data["rows"], total=data.get("total"), empty=NO_MATCH if narrowed else "Nothing to show for this period.")


@view("overview", "Search overview")
def overview(engine, args) -> Report:
    from seo.metrics import search

    scope, window = search.scope_for(engine, args)
    data = search.overview(scope, window)
    totals, before = data.get("totals") or {}, data.get("before") or {}
    compare = scope.has_compare
    report = Report("overview", "Search overview", site=registry.site_host(engine, args.get("site_id")),
                    period=registry.days(window["from"], window["to"]),
                    compare=registry.days(window.get("compare_from"), window.get("compare_to")) if compare else None)
    report.tiles = [
        Tile("Clicks", totals.get("clicks"), "int", change(totals.get("clicks"), before.get("clicks"))),
        Tile("Impressions", totals.get("impressions"), "int", change(totals.get("impressions"), before.get("impressions"))),
        # As on screen: a click rate moves in percentage points, a position in places (lower is better), never in %.
        Tile("Click rate", totals.get("click_rate"), "pct100", diff(totals.get("click_rate"), before.get("click_rate")), change_kind="points"),
        Tile("Average position", totals.get("position"), "position", diff(totals.get("position"), before.get("position")), lower_is_better=True, change_kind="places"),
    ]
    if data.get("week_left_out"):
        report.notes.append(f"The first {data['week_left_out']['days']} days are counted in the totals, not drawn: a short week would look like a fall.")
    # Only the days the totals count: the not-final days drawn after the period on screen are left out of the file, so a
    # 28-day header never sits over 30 days of chart (competitors-exports W12).
    every = data.get("series") or []
    series, compared = [p for p in every if p.get("counted", True) is not False], data.get("compare_series") or []
    if len(series) < len(every):
        report.notes.append(f"The last {len(every) - len(series)} days aren't final yet in Google: they are left out of the charts and totals.")
    labels = [_short_day(p.get("day")) for p in series]
    for key, title in (("clicks", "Clicks"), ("impressions", "Impressions")):
        lines = [Series(title, [p.get(key) for p in series])]
        if compare and compared:
            lines.append(Series("Before", [p.get(key) for p in compared][: len(series)], dashed=True))
        report.charts.append(Chart(title, labels, lines))

    _period_notes(report, window)
    picked = args.get("dim", "query")
    show, brand = args.get("show", "all"), args.get("brand", "all")
    filters = search.filter_from(args)
    for dim in DIM_TITLES:
        mine = dim == picked
        # The chips and filters on screen belong to the table being looked at; the other tables come whole.
        report.tables.append(_breakdown_table(search, scope, dim, show if mine else "all", brand if mine and dim == "query" else "all", filters if mine else None, compare))
    for table in report.tables:
        if table.id in DIM_TITLES:
            table.note = _rows_note(window, table.id)
    if picked == "opportunities":
        report.tables.insert(0, _opportunities_table(search, scope, args.get("kind", "almost")))
        report.filters.append(("Opportunities", OPP_TITLES.get(args.get("kind", "almost"), "")))
    elif picked in DIM_TITLES:
        report.tables.sort(key=lambda t: t.id != picked)
        where = DIM_TITLES[picked]
        if show != "all":
            report.filters.append((where, SHOW_WORDS.get(show, show)))
        if brand in ("brand", "non_brand") and picked == "query":
            report.filters.append(("Brand", "Brand only" if brand == "brand" else "Without brand"))
        if picked in ("query", "page"):
            if filters.get("q"):
                report.filters.append((DIM_FIRST[picked][0], f"{MODE_WORDS.get(filters['q_mode'], filters['q_mode'])} “{filters['q']}”"))
            for key, label in (("min_clicks", "Min clicks"), ("min_impressions", "Min impressions"), ("pos_from", "Position from"), ("pos_to", "Position to")):
                if filters.get(key) is not None:
                    report.filters.append((label, f"{filters[key]:g}"))
    report.tables.append(_google_updates_table(engine, args))
    return report


# The summary PDF (expert test 2026-12-05: the full PDF of Queries & pages ran to 80 pages of rows). Two or three pages:
# the headline numbers, why clicks changed, the findings to act on first, the biggest gainers and losers. The full report
# stays one choice away ("overview").
WHY_PARTS = {
    "demand": ("More searches", "Fewer searches"), "ranking": ("Ranking higher", "Ranking lower"),
    "appeal": ("More clicks at the same position", "Fewer clicks at the same position"), "new": ("New queries", "New queries"),
    "lost": ("Lost queries", "Lost queries"), "hidden": ("Hidden searches", "Hidden searches"),
}
SUMMARY_FINDINGS = 8
SUMMARY_QUERIES = 8
SUMMARY_PAGES = 5


def _why_table(engine, site_id) -> Table:
    """Insights' split of the change in clicks, summed over the sites: each cause and its clicks, biggest first."""
    from seo.insights import service

    summary = service.listing(engine, site_id, "first", "open").get("summary") or {}
    totals: dict[str, int] = {}
    for change in summary.get("changes") or []:
        for name, value in ((change.get("evidence") or {}).get("parts") or {}).items():
            totals[name] = totals.get(name, 0) + int(round(value or 0))
    rows = [{"reason": WHY_PARTS[name][0 if value > 0 else 1], "clicks": value} for name, value in totals.items() if name in WHY_PARTS and value]
    rows.sort(key=lambda r: -abs(r["clicks"]))
    return Table("why", "Why clicks changed", [C("reason", "Reason", "text", width=4, translate=True), C("clicks", "Clicks", "delta")], rows,
                 empty="Insights hasn't split the change in clicks yet.",
                 note="From Insights: its last 28 days against the 28 days before. The parts add up to the change in clicks.")


def _top_findings_table(engine, site_id) -> Table:
    from seo.insights import service

    rows = (service.listing(engine, site_id, "first", "open").get("rows") or [])[:SUMMARY_FINDINGS]
    columns = [
        C("kind", "Finding", "text", width=2.6, get=lambda r: FINDING_NAMES.get(r.get("kind"), str(r.get("kind") or "").replace("_", " ").capitalize()), translate=True),
        C("subject", "Subject", "text", width=4.6, get=lambda r: r.get("query") or r.get("page") or ""),
        C("at_stake", "Clicks at stake", "int"),
    ]
    return Table("findings", "To do first", columns, rows, empty="No findings here.")


def _movers_table(search, scope, dim: str, show: str, count: int, title: str) -> Table:
    data = search.breakdown(scope, dim, show, limit=count)
    first, kind = DIM_FIRST[dim]
    columns = [C("name", first, kind, width=5.2), C("clicks", "Clicks", "int")]
    if show in ("gaining", "losing"):
        columns += [C("clicks_before", "Clicks before", "int"), C("clicks_change", "Change", "delta", get=lambda r: diff(r.get("clicks"), r.get("clicks_before")))]
    columns.append(C("position", "Position", "position"))
    return Table(f"{dim}_{show}", title, columns, (data.get("rows") or [])[:count])


@view("overview-summary", "Search summary")
def overview_summary(engine, args) -> Report:
    from seo.metrics import search

    full = overview(engine, args)
    scope, _window = search.scope_for(engine, args)
    report = Report("overview-summary", "Search summary", site=full.site, period=full.period, compare=full.compare)
    report.tiles = full.tiles
    report.charts = full.charts[:1]  # clicks, day by day: the impressions chart is in the full report
    report.notes = list(full.notes)
    site_id = args.get("site_id")
    from seo.accounts import access  # a login with Search but not Insights gets the numbers and the movers only

    if access.current().can("insights"):
        report.tables.append(_why_table(engine, site_id))
        report.tables.append(_top_findings_table(engine, site_id))
    if scope.has_compare:
        report.tables += [
            _movers_table(search, scope, "query", "gaining", SUMMARY_QUERIES, "Queries gaining clicks"),
            _movers_table(search, scope, "query", "losing", SUMMARY_QUERIES, "Queries losing clicks"),
            _movers_table(search, scope, "page", "gaining", SUMMARY_PAGES, "Pages gaining clicks"),
            _movers_table(search, scope, "page", "losing", SUMMARY_PAGES, "Pages losing clicks"),
        ]
    else:
        report.tables += [_movers_table(search, scope, "query", "all", SUMMARY_QUERIES, "Top queries"), _movers_table(search, scope, "page", "all", SUMMARY_PAGES, "Top pages")]
    report.notes.append("A summary: every query and page is in the full report and in the Excel file.")
    return report


GU_VERDICTS = {
    "lost": "Lost clicks", "gained": "Gained clicks", "normal": "Within your usual ups and downs", "season": "Probably the season",
    "little": "Too few clicks to tell", "early": "Too early to tell", "no_data": "No data from before it",
}


def _google_updates_table(engine, args) -> Table:
    """Google's confirmed updates and what each did to the clicks (seo/metrics/google_updates.py), one row per update and site."""
    from seo.metrics import google_updates

    answer = google_updates.listing(engine, args.get("site_id"), read=False)
    rows = []
    for u in answer["updates"]:
        for one in u.get("sites") or [u]:
            before, after = one.get("before") or {}, one.get("after") or {}
            rows.append({
                "name": u["name"], "began": u["began"], "ended": u["ended"] or "", "site": one.get("host") or "", "verdict": GU_VERDICTS.get(one["verdict"], one["verdict"]),
                "clicks_pct": one.get("clicks_pct"), "clicks_before": before.get("clicks"), "clicks_after": after.get("clicks"),
                "position_before": before.get("position"), "position_after": after.get("position"), "usual_swing": one.get("usual_swing"),
            })
    columns = [C("name", "Google update", "text", width=3), C("began", "Began", "text"), C("ended", "Ended", "text")]
    if answer.get("many"):
        columns.append(C("site", "Site", "text"))
    columns += [C("verdict", "Verdict", "text", translate=True), C("clicks_pct", "Change in clicks", "pct100"), C("clicks_before", "Clicks before", "int"), C("clicks_after", "Clicks after", "int"),
                C("position_before", "Position before", "position"), C("position_after", "Position after", "position"), C("usual_swing", "Usual swing", "pct100")]
    return Table("google_updates", "Google updates", columns, rows, empty="No Google update since your Search Console data begins.",
                 note="Clicks after each update against the same weekdays before it, without brand searches when brand words are set. A match in time, not proof.")


DIM_WORDS = {"query": "Query", "page": "Page", "country": "Country", "device": "Device"}


def _period_notes(report: Report, window: dict) -> None:
    """As the screen's head: no comparison, and why (Google's own 16 months, or the app's stored days starting later)."""
    if window.get("compare_unavailable") == "google":
        report.notes.append("No comparison: Google keeps 16 months of data.")
    elif window.get("compare_unavailable") == "history":
        report.notes.append(f"No comparison: stored data starts on {window['history_from']}." if window.get("history_from") else "No earlier period stored")


def _rows_note(window: dict, dim: str) -> str | None:
    """The screen's line above a table whose own stored days start later than the period (countries and devices came on
    9 Nov 2026 and fill in from Google): its rows count only the days after, or can't be compared (final review N2)."""
    rows_from = (window.get("rows_from") or {}).get(dim)
    start = window.get("from")
    data_from = window["history_from"] if window.get("history_from") and window["history_from"] > (start or "") else start
    if dim in ("country", "device") and rows_from and data_from and not window.get("hourly") and rows_from > data_from:
        return f"{DIM_WORDS[dim]} data starts on {rows_from}: days before aren't counted."
    if window.get("compare_from") and (window.get("rows_compare") or {}).get(dim) is False and rows_from:
        return f"{DIM_WORDS[dim]} data starts on {rows_from}: too soon to compare these rows."
    return None


OPP_TITLES = {"almost": "Almost on page 1", "low_ctr": "Low click rate", "compete": "Two pages compete", "lost": "Lost queries"}
_OPP_COLUMNS = {
    "almost": [C("position", "Position", "position"), C("impressions", "Impressions", "int"), C("clicks", "Clicks", "int")],
    "low_ctr": [C("click_rate", "Click rate", "pct100"), C("expected_rate", "Usual rate", "pct100"), C("position", "Position", "position"), C("impressions", "Impressions", "int")],
    "compete": [C("impressions", "Impressions", "int"), C("pages", "Pages sharing it", "text", width=6, get=lambda r: " | ".join(f"{p.get('page')} ({p.get('share')}%)" for p in r.get("pages") or []))],
    "lost": [C("clicks_before", "Clicks before", "int"), C("impressions_before", "Impressions before", "int"), C("position_before", "Position before", "position")],
}


def _opportunities_table(search, scope, kind: str) -> Table:
    data = search.opportunities(scope, kind, limit=MAX_ROWS + 1)
    columns = [C("name", "Query", "text", width=5.2), *_OPP_COLUMNS.get(kind, [])]
    return Table("opportunities", OPP_TITLES.get(kind, "Opportunities"), columns, data.get("rows") or [], total=data.get("total"))


def _short_day(value) -> str:
    text = str(value or "")
    return text[:13] if len(text) > 11 else text[:10]  # a day, or a day and its hour: the PDF writes it in words (pdf_out.day_label)


@view("insights", "Search insights")
def insights(engine, args) -> Report:
    from seo.insights import service

    status = args.get("status", "open")
    group = args.get("group", "first")
    data = service.listing(engine, args.get("site_id"), group, status)
    summary = data.get("summary") or {}
    report = Report("insights", "Search insights", site=registry.site_host(engine, args.get("site_id")))
    report.tiles = [Tile("Open findings", summary.get("open"), "int"), Tile("Clicks at stake", summary.get("at_stake"), "int"), Tile("Done by you in 30 days", summary.get("done", summary.get("fixed")), "int"), Tile("Went away by themselves", summary.get("went_away"), "int")]
    if group != "first":
        report.filters.append(("Group", GROUP_WORDS.get(group, group)))
    if status != "open":
        report.filters.append(("Status", STATUS_WORDS.get(status, status)))
    columns = [
        C("kind", "Finding", "text", width=2.6, get=lambda r: FINDING_NAMES.get(r.get("kind"), str(r.get("kind") or "").replace("_", " ").capitalize()), translate=True),
        C("subject", "Subject", "text", width=4.6, get=lambda r: r.get("query") or r.get("page") or ""),
        C("host", "Site", "text", width=2.4),
        C("group", "Group", "text", get=lambda r: GROUP_WORDS.get(r.get("group"), r.get("group")), translate=True, width=1.8),
        C("at_stake", "Clicks at stake", "int"),
        C("first_seen", "First seen", "date"),
        C("task", "Task", "text", translate=True, width=1.6),
    ]
    report.tables.append(Table("findings", "Findings", columns, data.get("rows") or [], empty="No findings here.", key="id"))
    return report


# As Insights names them on screen (insights-view.js KIND).
FINDING_NAMES = {'page_down': 'Losing clicks', 'page_up': 'Gaining clicks', 'dropped_out': 'Dropped out of Google', 'odd_day': 'Odd day', 'decay': 'Slowly losing clicks', 'almost': 'Almost on page 1', 'top3': 'Close to the top 3', 'low_ctr': 'Low click rate', 'no_click': 'Seen, never clicked', 'compete': 'Two pages compete', 'compete_pages': 'Pages compete', 'lead_low': 'Lead page ranks low', 'query_down': 'Query losing places', 'ctr_drop': 'Fewer clicks at the same position', 'segment': 'One device or country', 'unstable': 'Unstable ranking', 'brand_split': 'Brand hides a loss', 'slide': 'Slowly losing places', 'page_near': 'Near page 1 on many searches', 'no_page': 'No page of its own', 'questions': 'Question searches', 'topic': 'Topic without a strong page', 'track': 'Worth tracking', 'lead_page': 'Page that brings leads', 'no_leads': 'Clicks but no leads', 'duplicate': 'One page, several addresses', 'shown_broken': 'Shown but broken', 'wrong_domain': 'Links to the wrong domain', 'data_gaps': 'Data gaps', 'task_result': 'Task result', 'note_result': 'Note result', 'rank_drop': 'Just dropped', 'rank_rise': 'Just climbed', 'rival_passed': 'Rival passed you', 'rival_gap': 'Rivals lead, people search it', 'striking': 'Almost there, both agree', 'rank_no_click': 'Ranked, not clicked', 'page_switch': 'Another page shown', 'no_demand': 'Tracked, no searches'}
GROUP_WORDS = {"first": "To do first", "changed": "What changed", "decline": "Slow decline", "wins": "Quick wins", "leads": "Leads", "technical": "Technical", "impact": "Impact", "mix": "Rank and clicks",
               "falling": "Falling", "win": "Can win", "worked": "Did it work"}  # the screen's three tabs (seo/insights/service.TABS)
STATUS_WORDS = {"open": "Open", "dismissed": "Dismissed", "gone": "Gone", "done": "Done"}
ENGINE_NAMES = {"google": "Google", "bing": "Bing"}
_NOT_FOUND = "Empty position: not found in the results read."
_SUSPECT = "Empty position on a suspect check: it couldn't read every result."
KEYWORD_NOTES = {(True, False): _NOT_FOUND, (False, True): _SUSPECT, (True, True): "Empty position: not found in the results read, except on suspect checks, which couldn't read every result."}


@view("keywords", "Keywords")
def keywords(engine, args) -> Report:
    from seo.serp import rankings

    raw_site = args.get("site_id", "")
    site_id = int(raw_site) if str(raw_site).isdigit() and len(str(raw_site)) <= 18 else None
    data = rankings.listing(engine, site_id)
    name = args.get("engine", "google")
    if name not in ENGINE_NAMES:
        name = "google"
    tiles = (data.get("tiles") or {}).get(name) or {}
    report = Report("keywords", "Keywords", site=registry.site_host(engine, site_id))
    report.filters.append(("Search engine", ENGINE_NAMES[name]))
    # Up / Down as the screen's chips counted them (seo/serp/moves.py): Search Console's when it was the chosen ranking.
    moved = tiles.get("search_console") if args.get("source") == "gsc" and tiles.get("search_console") else tiles
    report.tiles = [
        Tile("Keywords followed", tiles.get("tracked"), "int"), Tile("In the top 10", tiles.get("top10"), "int"),
        Tile("Moved up", moved.get("up"), "int"), Tile("Moved down", moved.get("down"), "int"),
    ]

    def of(row):
        return (row.get("engines") or {}).get(name) or {}

    def main(row):
        return of(row).get("main") or {}

    def position(row):
        """The position the screen shows: none for a suspect check (greyed on screen, it counts for nothing)."""
        found = main(row)
        return None if found.get("status") == "suspect" else found.get("p")

    def status(row):
        """Why a position needs a second look: a suspect check, or tools that disagree (rankings.engine_view)."""
        if main(row).get("status") == "suspect":
            return "Suspect"
        return "Tools disagree" if of(row).get("disagree") else ""

    def reading(found):
        if not found or not found.get("tool"):
            return None
        place = f"#{found['p']}" if found.get("p") else f">{found.get('depth')}"
        return f"{found['tool']} {place}"

    def also(row):
        """The answer the position column doesn't hold: the suspect check's own place, or the other tool's when nothing settled it."""
        if main(row).get("status") == "suspect" and main(row).get("p"):
            return reading(main(row))
        return reading((of(row).get("disagree") or {}).get("also"))

    columns = [
        C("keyword", "Keyword", "text", width=4),
        C("site", "Site", "text", width=2.4),
        C("country", "Country", "text", width=1.1),
        C("position", "Position", "int", get=position),
        C("check_status", "Check status", "text", width=1.6, get=status, translate=True),
        C("also_seen", "Also seen", "text", width=1.6, get=also),
        C("change", "Change", "delta", get=lambda r: of(r).get("change")),
        C("own", "Own tool average", "position", get=lambda r: of(r).get("own")),
        C("impressions", "Impressions, 28 days", "int", get=lambda r: of(r).get("impressions")),
        C("clicks", "Clicks, 28 days", "int", get=lambda r: of(r).get("clicks")),
        # The row's own Search Console impressions over 28 days (not search volume). On Google that is the column above.
        *([] if name == "google" else [C("gsc_impressions", "Google impressions, 28 days", "int", get=lambda r: r.get("impressions"))]),
        # Search volume only from a named source (seo/serp/volumes.py), never Search Console's impressions.
        C("search_volume", "Searches a month", "int", get=lambda r: (r.get("search_volume") or {}).get("searches")),
        C("volume_source", "Volume source", "text", width=1.8, get=lambda r: _volume_source(r.get("search_volume"))),
        # The page that ranked, from the check shown; Search Console's most-shown page is another fact, in its own column.
        C("page", "Ranking page", "url", width=4.2, get=lambda r: main(r).get("url")),
        C("gsc_page", "Most shown in Search Console", "url", width=4.2),
        C("tool", "Checked with", "text", width=1.6, get=lambda r: main(r).get("tool")),
        C("checked_at", "Checked", "datetime", get=lambda r: main(r).get("checked_at")),
    ]
    report.tables.append(Table("keywords", "Keywords", columns, data.get("rows") or [], empty="No keywords followed yet.", key="id"))

    def note(report: Report) -> None:  # once the table holds only the rows on screen
        # Only a check that read every result can say the site wasn't there. A suspect one says nothing either way.
        empty = {main(r).get("status") for r in report.tables[0].rows if main(r) and position(r) is None}
        if empty & {"ok", "suspect"}:
            report.tables[0].note = KEYWORD_NOTES[("ok" in empty, "suspect" in empty)]

    report.recount = note
    return report
