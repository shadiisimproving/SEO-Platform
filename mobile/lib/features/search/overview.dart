import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/period.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'overview_chart.dart';
import 'search_common.dart';
import 'traffic.dart' show siteOf;

/// Search → Overview (the web's overview-view.js in its simpler, Cobalt form): where the numbers come from, four number
/// cards that pick the chart's line, the chart with Google update bands and notes, what moved, Google updates, Keywords by
/// ranking, then Queries / Pages / Countries / Devices / Opportunities. A row opens its own page (search_detail.dart).

const _metrics = [('clicks', 'Clicks'), ('impressions', 'Impressions'), ('click_rate', 'Click rate'), ('position', 'Average position')];
const _tabs = [('query', 'Queries'), ('page', 'Pages'), ('country', 'Countries'), ('device', 'Devices'), ('opportunities', 'Opportunities')];
const _shows = [('all', 'All'), ('gaining', 'Gaining clicks'), ('losing', 'Losing clicks'), ('new', 'New'), ('lost', 'Lost'), ('top3', 'Top 3'), ('4-10', 'Positions 4–10'), ('11-20', 'Positions 11–20'), ('21+', 'Positions 21+')];
const _opps = [
  ('almost', 'Almost on page 1', 'Positions 11–20, close to page 1.'),
  ('low_ctr', 'Low click rate', 'Clicked less than usual: rewrite the title and description.'),
  ('compete', 'Two pages compete', 'Two or more of your pages split the impressions.'),
  ('lost', 'Lost queries', 'Had clicks before, now gone.'),
];
const _modes = [('contains', 'Contains'), ('not', "Doesn't contain"), ('exact', 'Exactly'), ('regex', 'Matches regex')];
const _numberFilters = [('min_clicks', 'Min clicks'), ('min_impressions', 'Min impressions'), ('pos_from', 'Position from'), ('pos_to', 'Position to')];
const _blockedStates = {'no_sites', 'not_connected', 'not_used', 'failing', 'waiting'};

String fmtMetric(String id, num? v) => switch (id) { 'click_rate' => ratePct(v), 'position' => dec1(v), _ => Fmt.n(v) };

class _Filter {
  String q = '', mode = 'contains';
  final Map<String, String> nums = {};
  bool get on => q.trim().isNotEmpty || nums.values.any((v) => v.trim().isNotEmpty);
  int get numbersOn => nums.values.where((v) => v.trim().isNotEmpty).length;
  Map<String, Object?> args() => !on ? {} : {'q': q.trim(), if (q.trim().isNotEmpty) 'q_mode': mode, for (final e in nums.entries) if (e.value.trim().isNotEmpty) e.key: e.value.trim()};
  void clear() {
    q = '';
    mode = 'contains';
    nums.clear();
  }
}

// The app's one choice of ranking (rankSourceProvider) lives in lib/core/state.dart, shared with Today and Keywords.

class OverviewScreen extends ConsumerStatefulWidget {
  const OverviewScreen({super.key});
  @override
  ConsumerState<OverviewScreen> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<OverviewScreen> with AutomaticKeepAliveClientMixin, KeepTab {
  String _metric = 'clicks';
  String _tab = 'query', _show = 'all', _brand = 'all', _opp = 'almost';
  final _filters = {'query': _Filter(), 'page': _Filter()};
  SortState? _sort;
  final Set<String> _picked = {};
  bool _table = false;
  String? _onlyPage;
  ({String dim, String q})? _includeFresh;
  String? _openUpdate;
  String? _appliedRoute;
  bool _polling = false;
  final _qBox = TextEditingController();
  final _debounce = Debounce();
  String _rtTab = 'top';
  bool _rtMore = false;
  final _tableKey = GlobalKey();
  bool _wantTable = false;

  @override
  void dispose() {
    _debounce.dispose();
    _qBox.dispose();
    super.dispose();
  }

  /// The bell's "new search" (?query=), Today's "See page" (?page=) and an update (?update=) arrive in the address.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Uri? uri;
    try {
      uri = GoRouterState.of(context).uri;
    } catch (_) {
      return;
    }
    final key = uri.toString();
    if (key == _appliedRoute) return;
    _appliedRoute = key;
    final p = uri.queryParameters;
    final query = p['query']?.trim(), page = p['page']?.trim(), update = p['update'];
    if (update != null && update.isNotEmpty) _openUpdate = update;
    if (query != null && query.isNotEmpty) {
      _tab = 'query';
      _show = 'all';
      _brand = 'all';
      _sort = null;
      _picked.clear();
      _filters['query']!
        ..clear()
        ..q = query
        ..mode = 'exact';
      _qBox.text = query;
      _includeFresh = (dim: 'query', q: query);
      final day = p['day'];
      if (Day.valid(day)) WidgetsBinding.instance.addPostFrameCallback((_) => _holdDay(day!));
      _wantTable = true;
    } else if (page != null && page.isNotEmpty) {
      _tab = 'page';
      _show = 'all';
      _sort = null;
      _filters['page']!
        ..clear()
        ..q = page
        ..mode = 'exact';
      _qBox.text = page;
      _includeFresh = (dim: 'page', q: page);
      _onlyPage = page;
      _wantTable = true;
    }
  }

  /// A period that holds the new search's day: the shared period grows only if it has to (OV.openQuery).
  void _holdDay(String day) {
    final back = DateTime.now().difference(Day.parse(day)).inDays + 2;
    const spans = [('7d', 7), ('28d', 28), ('3m', 90), ('6m', 180), ('12m', 365), ('16m', 486)];
    final p = ref.read(periodProvider);
    final now = p.preset == 'custom' ? ((p.to ?? '').compareTo(day) >= 0 ? Day.count(p.from!, p.to!) + 3 : 0) : p.preset == '24h' ? 1 : (p.preset == 'tm' || p.preset == 'lm') ? 0 : spans.firstWhere((s) => s.$1 == p.preset, orElse: () => ('', 0)).$2;
    if (now < back || p.preset == '24h') {
      final pick = spans.firstWhere((s) => s.$2 >= back, orElse: () => spans.last).$1;
      ref.read(periodProvider.notifier).set(Period(preset: pick, compare: p.compare == 'custom' ? 'prev' : p.compare));
    }
  }

  /// Arriving from the bell or Today: once the tabs card is drawn, bring it into view (OV.toTable).
  /// The cards above it (updates, rankings) load on their own and push it down, so it looks again a moment later.
  void _scrollToTable() {
    if (!_wantTable) return;
    final ctx = _tableKey.currentContext;
    if (ctx == null) return;
    _wantTable = false;
    Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
    Future<void>.delayed(const Duration(milliseconds: 1500), () {
      final again = _tableKey.currentContext;
      if (mounted && again != null && again.mounted) Scrollable.ensureVisible(again, duration: const Duration(milliseconds: 300));
    });
  }

  Map<String, Object?> get _base => {...ref.watch(periodProvider).search(), ...siteOf(ref)};
  String? get _onlyPageNow => _onlyPage;
  Req get _ovReq => Req('search/overview', {..._base, if (_onlyPageNow != null) 'only_page': _onlyPageNow});
  _Filter? get _filter => _filters[_tab];
  bool get _freshWanted {
    final w = _includeFresh, f = w == null ? null : _filters[w.dim];
    return w != null && _tab == w.dim && f != null && f.mode == 'exact' && f.q.trim() == w.q;
  }

  Req get _bdReq => Req('search/breakdown', {..._base, 'dim': _tab, 'show': _show, 'brand': _tab == 'query' ? _brand : 'all', ...?_filter?.args(), if (_freshWanted) 'include_fresh': 1});
  Req get _oppReq => Req('search/opportunities', {..._base, 'kind': _opp});
  Req get _guReq => Req('search/google-updates', {'site_id': ref.watch(siteProvider) ?? ''});

  Future<void> _reloadAll() async {
    ref.invalidate(apiGet(_guReq));
    ref.invalidate(apiGet(Req('rank-trends', siteOf(ref))));
    await Future.wait([reload(ref, _ovReq), reload(ref, _tab == 'opportunities' ? _oppReq : _bdReq)]);
  }

  Map<String, Object?> _exportParams() => {
        ..._base,
        'dim': _tab,
        if (_tab == 'opportunities') 'kind': _opp else ...{'show': _show, if (_tab == 'query') 'brand': _brand},
        ...?_filter?.args(),
        if (_sort != null) ...{'sort': _sort!.id, 'dir': _sort!.descending ? 'desc' : 'asc'},
      };

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final req = _ovReq;
    final v = ref.watch(apiGet(req));
    // Google's list was just read: the chart came first, so it's asked again to draw the update bands.
    ref.listen(apiGet(_guReq), (_, next) {
      if (next.value.map['read_now'] == true) ref.invalidate(apiGet(req));
    });
    final canTrack = ref.watch(accessProvider).canEdit('keywords');
    return Stack(children: [
      RefreshIndicator(
        onRefresh: _reloadAll,
        child: ListView(padding: EdgeInsets.only(bottom: _picked.isEmpty ? 32 : 96), children: [
          v.when(
            skipLoadingOnReload: true,
            loading: () => const Loading(blocks: 4),
            error: (e, _) => Failed(e, onRetry: () => ref.invalidate(apiGet(req))),
            data: (raw) => _page(context, raw.map),
          ),
        ]),
      ),
      if (_picked.isNotEmpty && canTrack)
        Positioned(
          left: 0, right: 0, bottom: 0,
          child: SelectionBar(
            count: _picked.length,
            onClear: () => setState(_picked.clear),
            actions: [
              TextButton(
                onPressed: () async {
                  final ok = await showTrack(context, ref, _picked.toList(), host: ref.read(siteHostProvider), market: v.value?.map['market'].map);
                  if (ok) {
                    setState(_picked.clear);
                    reload(ref, _bdReq);
                  }
                },
                child: Text(tr('Track them')),
              ),
            ],
          ),
        ),
    ]);
  }

  // ---- the head: where the numbers come from ----------------------------------------------------------
  Widget _head(BuildContext context, J? d) {
    String? chip;
    var warn = false;
    if (d != null && !(_blockedStates.contains(d['state']) && d['totals'] == null)) {
      final verify = d['verify'].map;
      if (verify.isNotEmpty && verify['ok'] != true) {
        chip = tr('Search Console · differs');
        warn = true;
      } else if (d['origin'] == 'live') {
        chip = '${tr('Search Console · live')} ✓';
      } else {
        chip = '${tr('Search Console · saved data')}${d['last_pull'] != null ? ' ${Fmt.ago(d['last_pull'].str)}' : ''}';
        warn = d['live_error'] != null;
      }
    }
    return SourceLine(
      logo: 'search console',
      text: chip ?? tr('Search Console'),
      warn: warn,
      onTap: d == null || chip == null ? null : () => _checkSheet(context, d),
      actions: [
        if (_polling)
          const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
        else if (d != null && !_blockedStates.contains(d['state']))
          RefreshButton(after: () async {
            try {
              await Api.instance.get('search/overview', query: {..._ovReq.query, 'fresh': 1});
            } catch (_) {/* the screen asks again below */}
            await _reloadAll();
          }),
        ExportButton(view: 'overview', params: _exportParams, table: _tab),
      ],
    );
  }

  String _noCompareWhy(J d) {
    final u = d['compare_unavailable'];
    if (u == 'google') return tr('No comparison: Google keeps 16 months of data.');
    if (u == 'history' || u == 'rows_history') {
      return Day.valid(d['history_from'].str) ? trf('No comparison: stored data starts on {day}.', {'day': Fmt.day(d['history_from'].str!)}) : tr("No comparison: the earlier period isn't stored yet.");
    }
    return '';
  }

  Widget _page(BuildContext context, J d) {
    final c = C.of(context);
    final head = _head(context, d);
    if (_blockedStates.contains(d['state']) && d['totals'] == null) {
      return Column(children: [head, ga4Blocked(context, d, source: 'Search Console') ?? Empty(tr('No data in this period.'))]);
    }
    final from = d['from'].str, to = d['to'].str;
    final period = d['hourly'] == true
        ? tr('Last 24 hours')
        : [if (Day.valid(from) && Day.valid(to)) Fmt.range(from!, to!), if (Day.valid(d['compare_from'].str) && Day.valid(d['compare_to'].str)) '${tr('vs')} ${Fmt.range(d['compare_from'].str!, d['compare_to'].str!)}'].join(' ');
    final info = [
      period,
      if (Day.valid(d['fresh_from'].str) && to != null && d['fresh_from'].str!.compareTo(to) <= 0) '${tr('Days from')} ${Fmt.dayShort(d['fresh_from'].str!)} ${tr("aren't final yet")}',
      _noCompareWhy(d),
      if (d['week_left_out'] is Map) trf('Drawn in whole weeks ending on the last day. The first {n} days are counted in the totals, not drawn.', {'n': Fmt.n(d['week_left_out'].map['days'].number)}),
      if (d['hourly'] == true) tr('Tables below show the last 2 whole days.'),
    ].where((s) => s.isNotEmpty).join(' · ');
    final notes = <Widget>[
      if (d['origin'] != 'live' && d['live_error'] != null)
        NoteLine('${tr('These are the last saved numbers.')} Search Console: ${d['live_error']}', warn: true, action: tr('Open the Google connection'), onAction: () => context.go('/more/settings')),
      if (d['saved_days'] is Map) NoteLine(_savedDays(d), icon: LucideIcons.clock),
      if (d['page'] != null)
        NoteLine('${tr('Numbers and chart for this page only:')} ${pathOf(d['page'].str)}', icon: LucideIcons.funnel, action: tr('Show the whole site'), onAction: () => setState(() {
              _onlyPage = null;
              _filters['page']!.clear();
              if (_tab == 'page') _qBox.clear();
              _includeFresh = null;
            })),
    ];
    if (d['totals'] == null) {
      return Column(children: [head, Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(info, style: TextStyle(fontSize: 12.5, color: c.muted))), ...notes, Empty(tr('No data in this period.'), detail: tr('Pick a longer or earlier period.'), icon: LucideIcons.calendarX)]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: Text(info, style: TextStyle(fontSize: 12.5, color: c.muted))),
      ...notes,
      _cards(d),
      _chartCard(context, d),
      ?_whatMoved(context, d),
      _updatesCard(context),
      _rankCard(context),
      KeyedSubtree(key: _tableKey, child: _tabsCard(context, d)),
    ]);
  }

  String _savedDays(J d) {
    final s = d['saved_days'].map;
    final fresh = Day.valid(d['fresh_from'].str) && Day.valid(s['from'].str) && d['fresh_from'].str!.compareTo(s['from'].str!) <= 0;
    return trf(fresh ? 'Hours need the live connection to Google. These are the last {n} saved days, {from} – {to}, not final yet.' : 'Hours need the live connection to Google. These are the last {n} saved days, {from} – {to}.', {
      'n': Fmt.n(s['days'].number), 'from': Day.valid(s['from'].str) ? Fmt.dayShort(s['from'].str!) : '', 'to': Day.valid(s['to'].str) ? Fmt.day(s['to'].str!) : '',
    });
  }

  // ---- four numbers, each picks the chart's line ----------------------------------------------------------
  Widget _cards(J d) {
    final series = d['series'].list, was = d['compare_series'].list;
    final t = d['totals'].map, b = d['before'].map;
    return NumGrid(cards: [
      for (final m in _metrics)
        NumCard(
          label: tr(m.$2),
          value: fmtMetric(m.$1, t[m.$1].number),
          change: ChangePill(now: t[m.$1].number, before: b[m.$1].number, unit: switch (m.$1) { 'click_rate' => 'pts', 'position' => 'places', _ => '%' }),
          now: [for (final p in series) p.map[m.$1].number],
          was: was.isEmpty ? null : [for (var i = 0; i < series.length; i++) i < was.length ? was[i].map[m.$1].number : null],
          invert: m.$1 == 'position',
          selected: _metric == m.$1,
          onTap: () => setState(() => _metric = m.$1),
        ),
    ]);
  }

  // ---- the chart ------------------------------------------------------------------------------------------
  Widget _chartCard(BuildContext context, J d) {
    final c = C.of(context);
    final pts = d['series'].list.map((e) => e.map).toList();
    final was = d['compare_series'].list.map((e) => e.map).toList();
    final days = [for (final p in pts) '${p['day']}'];
    final freshAt = pts.indexWhere((p) => p['fresh'] == true);
    int markAt(String day) {
      var at = -1;
      for (var i = 0; i < days.length; i++) {
        if (days[i].substring(0, 10).compareTo(day) <= 0) at = i;
      }
      return at;
    }

    final markers = d['markers'].list.map((e) => e.map).toList();
    final bands = <(int, int, String)>[];
    final marks = <(int, String)>[];
    final markRows = <J>[];
    for (final m in markers) {
      final day = m['day'].str ?? '';
      if (m['kind'] == 'google') {
        final at = markAt(day) < 0 ? 0 : markAt(day);
        final end = m['end'] == null ? days.length - 1 : markAt(m['end'].str!).clamp(0, days.length - 1);
        bands.add((at, end, googleUpdateName('${m['text']}')));
      } else {
        final at = markAt(day);
        if (at >= 0) {
          marks.add((at, '${m['text']}'));
          markRows.add(m);
        }
      }
    }
    final title = tr(const {'hour': 'Hour by hour', 'week': 'Week by week', 'day': 'Day by day'}[d['granularity']] ?? 'Day by day');
    final metric = _metrics.firstWhere((m) => m.$1 == _metric);
    final canNote = d['single_site'] == true && ref.watch(accessProvider).canEdit('overview');
    final hasWas = was.isNotEmpty;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(title, trailing: canNote ? TextButton.icon(onPressed: () => _noteSheet(context, d), icon: const Icon(LucideIcons.plus, size: 15), label: Text(tr('Add a note'))) : null),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(tr(metric.$2), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text2))),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 14, 0),
          child: pts.isEmpty
              ? SizedBox(height: 160, child: Center(child: Text(tr('No data in this period.'), style: TextStyle(color: c.muted))))
              : OvChart(
                  days: days,
                  now: [for (final p in pts) p[_metric].number],
                  was: hasWas ? [for (var i = 0; i < pts.length; i++) i < was.length ? was[i][_metric].number : null] : null,
                  invert: _metric == 'position',
                  freshAt: freshAt,
                  bands: bands,
                  marks: marks,
                  fmt: _metric == 'click_rate' ? (v) => ratePct(v) : _metric == 'position' ? (v) => dec1(v) : null,
                  semantic: '${tr('Chart')}: ${tr(metric.$2)}',
                ),
        ),
        Legend(before: hasWas, extra: [
          if (freshAt >= 0) _key(c, Container(width: 14, height: 2, color: c.blue.withValues(alpha: .5)), tr('Not final yet')),
          if (marks.isNotEmpty) _key(c, Container(width: 2, height: 12, color: c.text2), tr('Notes and finished tasks')),
          if (bands.isNotEmpty) _key(c, Container(width: 12, height: 12, color: c.warn.withValues(alpha: .18)), tr('Google update')),
        ]),
        for (final m in markRows)
          ListTile(
            dense: true,
            leading: Icon(m['kind'] == 'task' ? LucideIcons.circleCheck : LucideIcons.pencil, size: 16, color: c.muted),
            title: Text('${m['text']}', style: const TextStyle(fontSize: 13.5)),
            subtitle: Text(Day.valid(m['day'].str) ? Fmt.day(m['day'].str!) : '', style: TextStyle(fontSize: 12, color: c.muted)),
            trailing: m['kind'] == 'note' && canNote
                ? IconButton(
                    tooltip: tr('Delete the note'),
                    icon: const Icon(LucideIcons.x, size: 18),
                    onPressed: () async {
                      if (await attempt(context, () => Api.instance.delete('search/notes/${m['id']}'), done: tr('Note deleted'))) reload(ref, _ovReq);
                    },
                  )
                : null,
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: TextButton(onPressed: () => setState(() => _table = !_table), child: Text(tr(_table ? 'Hide table' : 'Show table'))),
          ),
        ),
        if (_table)
          for (var i = pts.length - 1; i >= 0; i--)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
              child: Row(children: [
                Expanded(child: Text('${OvChart.label(days[i])}${pts[i]['fresh'] == true ? ' · ${tr('not final')}' : ''}', style: TextStyle(fontSize: 13, color: c.text2))),
                Text(fmtMetric(_metric, pts[i][_metric].number), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                if (hasWas) SizedBox(width: 70, child: Text(i < was.length ? fmtMetric(_metric, was[i][_metric].number) : '—', textAlign: TextAlign.right, style: TextStyle(color: c.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
              ]),
            ),
      ]),
    );
  }

  Widget _key(C c, Widget mark, String label) => Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 6), Text(label, style: TextStyle(fontSize: 12, color: c.text2))]);

  // ---- what moved: the biggest gains or losses, or the top query and page ---------------------------------
  Widget? _whatMoved(BuildContext context, J d) {
    final a = d['answer'].map;
    if (a.isEmpty) return null;
    final c = C.of(context);
    void open(String dim, String name) => context.push(Uri(path: '/search/detail', queryParameters: {'dim': dim, 'value': name}).toString());
    if (a['kind'] == 'summary') {
      final rows = [
        if (a['top_query'] != null) (tr('Top query'), 'query', '${a['top_query']}'),
        if (a['top_page'] != null) (tr('Top page'), 'page', '${a['top_page']}'),
      ];
      if (rows.isEmpty) return null;
      return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('What moved')),
        for (final r in rows) RowTile(title: Text(r.$3 == '' ? '—' : (r.$2 == 'page' ? pathOf(r.$3) : '“${r.$3}”')), sub: Text(r.$1), onTap: () => open(r.$2, r.$3)),
      ]));
    }
    final drivers = a['drivers'].list.map((e) => e.map).toList();
    if (a['kind'] == 'steady' || drivers.isEmpty) return null;
    final up = a['kind'] == 'up';
    final top = drivers.fold<num>(1, (m, x) => (x['change'].number ?? 0).abs() > m ? (x['change'].number ?? 0).abs() : m);
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PanelHead(tr('What moved')),
      Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(tr(up ? 'Biggest gains in clicks' : 'Biggest losses in clicks'), style: TextStyle(fontSize: 12.5, color: c.text2))),
      for (final x in drivers)
        InkWell(
          onTap: () => open('${x['dim']}', '${x['name']}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(x['dim'] == 'page' ? pathOf(x['name'].str) : '${x['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
                Change(x['change'].number),
              ]),
              const SizedBox(height: 5),
              ShareBar(((x['change'].number ?? 0).abs() / top).toDouble()),
            ]),
          ),
        ),
      const SizedBox(height: 6),
    ]));
  }

  // ---- Google updates ----------------------------------------------------------------------------------------
  static const _verdicts = {
    'lost': ('down', 'Lost clicks'), 'gained': ('up', 'Gained clicks'), 'normal': ('info', 'Within your usual ups and downs'), 'season': ('warn', 'Probably the season'),
    'little': ('info', 'Too few clicks to tell'), 'early': ('info', 'Too early to tell'), 'no_data': ('info', 'No data from before it'),
  };

  Widget _verdict(BuildContext context, J u, {bool short = false}) {
    final c = C.of(context);
    final v = _verdicts[u['verdict']] ?? _verdicts['no_data']!;
    final pct = u['clicks_pct'].number;
    final withPct = (u['verdict'] == 'lost' || u['verdict'] == 'gained') && pct != null;
    final words = withPct ? '${short ? '' : '${tr(v.$2)} '}${pct > 0 ? '+' : ''}${dec1(pct)}%' : tr(v.$2);
    final (fg, bg, icon) = switch (v.$1) {
      'down' => (c.down, c.downPale, LucideIcons.arrowDown),
      'up' => (c.up, c.upPale, LucideIcons.arrowUp),
      'warn' => (c.warn, c.warnPale, LucideIcons.sun),
      _ => (c.text2, c.track, LucideIcons.minus),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 2, 8, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 12, color: fg), const SizedBox(width: 3), Flexible(child: Text(words, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)))]),
    );
  }

  Widget _updatesCard(BuildContext context) {
    final c = C.of(context);
    final v = ref.watch(apiGet(_guReq));
    final head = PanelHead(tr('Google updates'), trailing: TapTip(
      message: tr("Google's confirmed ranking updates, from its Search Status Dashboard. Each compares your clicks after it with the same weekdays before it, without brand searches, and only calls it a loss or a gain when the change is bigger than your usual ups and downs. A match in time, not proof: the season, a change on your site or a competitor can move the same numbers."),
      child: Padding(padding: const EdgeInsets.all(10), child: Icon(LucideIcons.info, size: 16, color: c.muted)),
    ));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        v.when(
          skipLoadingOnReload: true,
          loading: () => const Padding(padding: EdgeInsets.all(14), child: LinearProgressIndicator(minHeight: 2)),
          error: (e, _) => Padding(padding: const EdgeInsets.all(14), child: Text(e is ApiError ? e.message : tr("That didn't load."), style: TextStyle(color: c.muted))),
          data: (raw) {
            final list = raw.map['updates'].list.map((e) => e.map).toList();
            if (list.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Text(tr('No Google update since your Search Console data begins.'), style: TextStyle(color: c.muted)));
            return Column(children: [
              for (var i = 0; i < list.length; i++) ...[if (i > 0) Divider(height: 1, color: c.line), _updateRow(context, list[i])],
            ]);
          },
        ),
      ]),
    );
  }

  Widget _updateRow(BuildContext context, J u) {
    final c = C.of(context);
    final id = '${u['id']}';
    final open = _openUpdate == id;
    final can = const ['lost', 'gained', 'normal', 'season'].contains(u['verdict']);
    final began = u['began'].str, ended = u['ended'].str;
    final dates = '${Day.valid(began) ? (ended == null ? Fmt.day(began!) : Fmt.dayShort(began!)) : ''} – ${Day.valid(ended) ? Fmt.day(ended!) : tr('still rolling out')}';
    final sites = u['sites'].list.map((e) => e.map).toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(onTap: () => openAddress(u['url'].str), child: Text(googleUpdateName('${u['name']}'), style: TextStyle(fontWeight: FontWeight.w600, color: c.blueText))),
              Text(dates, style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
          ),
        ]),
        const SizedBox(height: 6),
        if (u['sites'] != null)
          // One site per line: a long verdict ("Within your usual ups and downs") wraps inside its pill instead of running
          // past the card's edge at phone width.
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in sites)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, right: 6),
                child: Row(children: [
                  DomainLogo('${s['host']}', size: 14, them: false),
                  const SizedBox(width: 4),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 170), child: Text('${s['host']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                  const SizedBox(width: 6),
                  Flexible(child: _verdict(context, s, short: true)),
                ]),
              ),
          ])
        else ...[
          Align(alignment: Alignment.centerLeft, child: _verdict(context, u)),
          ..._guFacts(c, u),
        ],
        if (u['sites'] != null)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Pick a site to see what moved'), style: TextStyle(fontSize: 12.5, color: c.muted)))
        else if (can)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _openUpdate = open ? null : id),
              icon: Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16),
              label: Text(tr(open ? 'Hide' : 'What moved')),
            ),
          ),
        if (open && can && u['sites'] == null) _updateDetail(context, u),
      ]),
    );
  }

  List<Widget> _guFacts(C c, J u) {
    if (u['before'] is! Map) return const [];
    final b = u['before'].map, a = u['after'].map;
    final pos = b['position'] != null && a['position'] != null ? ' · ${tr('Position')} ${dec1(b['position'].number)} → ${dec1(a['position'].number)}' : '';
    final span = trf(u['rolling'] == true ? '{n} days before vs {n} days since it began' : '{n} days before vs {n} days after', {'n': u['days']});
    final extra = [
      if (u['usual_swing'] != null) trf('Usually moves ±{n}', {'n': '${dec1(u['usual_swing'].number)}%'}),
      if (u['verdict'] == 'season' && u['last_year_pct'] != null) trf('Same weeks last year: {n}', {'n': '${dec1(u['last_year_pct'].number)}%'}),
      if (u['recovery'] is Map) (u['recovery'].map['pct'].number ?? 0) >= 10 ? trf('Since then: {n} of the loss back', {'n': '${(u['recovery'].map['pct'].number!).clamp(0, 100)}%'}) : tr('Not recovered yet'),
    ];
    final style = TextStyle(fontSize: 12, color: c.muted);
    return [
      Padding(padding: const EdgeInsets.only(top: 4), child: Text('${tr(u['brand_out'] == true ? 'Clicks without brand' : 'Clicks')} ${Fmt.n(b['clicks'].number)} → ${Fmt.n(a['clicks'].number)}$pos · $span', style: style)),
      if (extra.isNotEmpty) Text(extra.join(' · '), style: style),
    ];
  }

  Widget _updateDetail(BuildContext context, J u) {
    final c = C.of(context);
    final req = Req('search/google-update', {'site_id': ref.watch(siteProvider) ?? '', 'id': '${u['id']}'});
    return ref.watch(apiGet(req)).when(
          loading: () => const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator(minHeight: 2)),
          error: (e, _) => Text(e is ApiError ? e.message : tr("That didn't load."), style: TextStyle(color: c.muted)),
          data: (raw) {
            final d = raw.map;
            final edits = d['edits'].map, rivals = d['rivals'].map;
            final small = TextStyle(fontSize: 12.5, color: c.text2);
            Widget fact(IconData icon, String text) => Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 15, color: c.muted), const SizedBox(width: 6), Expanded(child: Text(text, style: small))]),
                );
            final editWords = edits['count'] == null
                ? (Day.valid(edits['reading_since'].str) ? trf("Your own edits in these weeks aren't known: the app reads your site since {day}.", {'day': Fmt.day(edits['reading_since'].str!)}) : tr("Your own edits aren't known: the app hasn't read your site yet."))
                : edits['count'] == 0
                    ? tr("You didn't edit your pages in these weeks.")
                    : trf(edits['count'] == 1 ? 'You edited 1 of your pages in these weeks' : 'You edited {n} of your pages in these weeks', {'n': Fmt.n(edits['count'].number)});
            final rivalWords = (rivals['checked'].number ?? 0) == 0
                ? tr("No rank checks on both sides of this update, so who took your place isn't known.")
                : rivals['items'].list.isEmpty
                    ? trf('No website rose where you fell ({n} keywords checked).', {'n': Fmt.n(rivals['checked'].number)})
                    : '${tr('Rose where you fell')}: ${rivals['items'].list.map((x) => '${x.map['domain']} (${trf(x.map['count'] == 1 ? '1 keyword' : '{n} keywords', {'n': x.map['count']})})').join(', ')}';
            final where = <String>[
              for (final r in d['sections'].map['down'].list.take(3)) '${r.map['name']} ${signed(r.map['change'].number ?? 0)}',
              for (final r in d['devices'].map['down'].list.take(3)) '${deviceName(r.map['name'].str)} ${signed(r.map['change'].number ?? 0)}',
              for (final r in d['countries'].map['down'].list.take(3)) '${countryName(r.map['code'].str ?? r.map['name'].str)} ${signed(r.map['change'].number ?? 0)}',
            ];
            const why = {'position_down': 'position fell', 'position_up': 'position rose', 'searched_less': 'searched less', 'searched_more': 'searched more', 'click_rate': 'click rate changed'};
            Widget movers(String title, J moved, String kind) {
              Widget list(List<Object?> l) => l.isEmpty
                  ? Padding(padding: const EdgeInsets.fromLTRB(0, 2, 0, 6), child: Text(tr('None'), style: TextStyle(color: c.muted, fontSize: 12.5)))
                  : Column(children: [
                      for (final m in l.map((e) => e.map))
                        InkWell(
                          onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': kind, 'value': '${m['name']}'}).toString()),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(children: [
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(kind == 'page' ? pathOf(m['name'].str) : '${m['name']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                                  Text('${Fmt.n(m['clicks_before'].number)} → ${Fmt.n(m['clicks_after'].number)} ${tr('clicks')}${m['position_before'] != null && m['position_after'] != null ? ' · ${tr('pos.')} ${dec1(m['position_before'].number)} → ${dec1(m['position_after'].number)}' : ''} · ${tr(why[m['why']] ?? '')}', style: TextStyle(fontSize: 12, color: c.muted)),
                                ]),
                              ),
                              if (kind == 'page' && (m['change'].number ?? 0) < 0 && ref.watch(accessProvider).canEdit('tasks'))
                                TextButton(
                                  onPressed: () => _taskAbout(context, title: trf('Check {page} after the {update}', {'page': pathOf(m['name'].str), 'update': googleUpdateName('${u['name']}')}), pages: ['${m['name']}'], source: {'type': 'search', 'label': '${u['name']}', 'key': 'gu|${u['id']}|${m['name']}', 'facts': ['${Fmt.n(m['clicks_before'].number)} → ${Fmt.n(m['clicks_after'].number)} ${tr('clicks')}']}),
                                  child: Text(tr('Task')),
                                ),
                            ]),
                          ),
                        ),
                    ]);
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 10, bottom: 2), child: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w700))),
                Row(children: [Icon(LucideIcons.arrowDown, size: 13, color: c.down), const SizedBox(width: 4), Text(tr('Lost the most'), style: TextStyle(fontSize: 12.5, color: c.down, fontWeight: FontWeight.w600))]),
                list(moved['down'].list),
                Row(children: [Icon(LucideIcons.arrowUp, size: 13, color: c.up), const SizedBox(width: 4), Text(tr('Gained the most'), style: TextStyle(fontSize: 12.5, color: c.up, fontWeight: FontWeight.w600))]),
                list(moved['up'].list),
              ]);
            }

            return Container(
              margin: const EdgeInsets.only(top: 4, right: 6),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                fact(LucideIcons.pencil, editWords),
                for (final p in edits['items'].list.map((e) => e.map)) Padding(padding: const EdgeInsets.only(left: 21, top: 2), child: Text('${pathOf(p['url'].str)} · ${Day.valid(p['last'].str) ? Fmt.dayShort(p['last'].str!) : ''}', style: TextStyle(fontSize: 12, color: c.muted))),
                fact(LucideIcons.users, rivalWords),
                if (where.isNotEmpty) fact(LucideIcons.arrowDown, '${tr('Lost most in')} ${where.join(' · ')} ${tr('clicks')}'),
                if (d['brand_out'] != true) fact(LucideIcons.info, tr('Brand searches are counted too.')),
                if (d['brand_out'] != true && ref.watch(accessProvider).canEdit('overview'))
                  Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => _brandSheet(context), child: Text(tr('Add your brand words')))),
                movers('Pages', d['pages'].map, 'page'),
                movers('Keywords', d['queries'].map, 'query'),
              ]),
            );
          },
        );
  }

  Future<void> _taskAbout(BuildContext context, {required String title, List<String> pages = const [], List<String> keywords = const [], Map<String, Object?>? source}) {
    return showNewTaskSimple(context, ref, title: title, pages: pages, keywords: keywords, source: source);
  }

  // ---- Keywords by ranking (rank-trends.js) --------------------------------------------------------------------
  Widget _rankCard(BuildContext context) {
    final c = C.of(context);
    final req = Req('rank-trends', siteOf(ref));
    final v = ref.watch(apiGet(req));
    if (v.hasError && v.error is ApiError && (v.error as ApiError).status == 403) return const SizedBox.shrink();
    final source = ref.watch(rankSourceProvider);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Keywords by ranking'), trailing: TextButton.icon(
          onPressed: () async {
            final pick = await pickOne<String>(context, title: tr('Ranking'), options: [('checks', tr('Our checks')), ('gsc', tr('Search Console'))], current: source);
            if (pick != null) ref.read(rankSourceProvider.notifier).set(pick);
          },
          icon: const Icon(LucideIcons.chevronDown, size: 15),
          label: Text(tr(source == 'gsc' ? 'Search Console' : 'Our checks')),
        )),
        v.when(
          skipLoadingOnReload: true,
          loading: () => const Padding(padding: EdgeInsets.all(14), child: LinearProgressIndicator(minHeight: 2)),
          error: (e, _) => Empty(tr("Couldn't load the rankings"), action: tr('Try again'), onAction: () => ref.invalidate(apiGet(req))),
          data: (raw) {
            final found = raw.map[source].map;
            final counts = found['counts'].map;
            final ok = found['state'] == 'ok';
            final rows = found[_rtTab].list.map((e) => e.map).toList();
            final shown = _rtMore ? rows : rows.take(5).toList();
            final many = ref.watch(siteProvider) == null;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (ok)
                ChipRow(
                  items: [ChipItem('top', tr('Top'), count: counts['top'].number), ChipItem('up', tr('Trending up'), count: counts['up'].number), ChipItem('down', tr('Trending down'), count: counts['down'].number)],
                  selected: _rtTab,
                  onSelect: (t) => setState(() {
                    _rtTab = t;
                    _rtMore = false;
                  }),
                ),
              if (!ok || rows.isEmpty)
                _rankEmpty(source, found)
              else
                for (var i = 0; i < shown.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.line),
                  RowTile(
                    title: Text('${shown[i]['keyword']}'),
                    sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (shown[i]['similar'].list.isNotEmpty)
                        Text('${tr('Similar keywords')}: ${shown[i]['similar'].list.map((s) => '${s.map['keyword']} ${s.map['now'] == null ? tr('Lost') : '#${dec1(s.map['now'].number)}'}').join(', ')}${(shown[i]['similar_count'].number ?? 0) > shown[i]['similar'].list.length ? ' +${(shown[i]['similar_count'].number! - shown[i]['similar'].list.length)}' : ''}'),
                      if (many) HostTag(shown[i]['host'].str),
                    ]),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [_rankMove(c, shown[i]), const SizedBox(width: 8), Text(shown[i]['now'] == null ? '—' : '#${dec1(shown[i]['now'].number)}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: [FontFeature.tabularFigures()]))]),
                    onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'query', 'value': '${shown[i]['keyword']}'}).toString()),
                  ),
                ],
              if (ok && rows.length > 5) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6), child: TextButton(onPressed: () => setState(() => _rtMore = !_rtMore), child: Text(_rtMore ? tr('Show fewer') : trf('Show {n} more', {'n': rows.length - 5}))))),
              if (ok) Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 12), child: Text(_rankNote(source, found), style: TextStyle(fontSize: 12, color: c.muted))),
            ]);
          },
        ),
      ]),
    );
  }

  Widget _rankMove(C c, J row) {
    if (row['move'] == 'lost' || row['move'] == 'new') {
      final lost = row['move'] == 'lost';
      return Semantics(
        label: lost ? trf('Lost: was #{was}, not found now', {'was': dec1(row['was'].number)}) : tr('New: not found before'),
        excludeSemantics: true,
        child: Text(tr(lost ? 'Lost' : 'New'), style: TextStyle(color: lost ? c.down : c.up, fontWeight: FontWeight.w700, fontSize: 12.5)),
      );
    }
    final p = row['places'].number;
    if (p == null || p == 0) return Text('–', style: TextStyle(color: c.muted));
    return Change(p);
  }

  Widget _rankEmpty(String source, J found) {
    final s = found['state'];
    (String, String) say;
    if (source == 'checks') {
      say = switch (s) {
        'no_keywords' => ('No keywords followed yet', 'Add the keywords to follow, and their ranking shows here.'),
        'not_checked' => ('No rank check yet', 'Refresh in Keywords runs the first one.'),
        'not_ranked' => ('Not found in the results checked', "Your site wasn't in the results for any keyword followed."),
        _ => _rtTab == 'up'
            ? ('No keyword went up', 'By a place or more, or newly found, since the check before by the same tool.')
            : _rtTab == 'down'
                ? ('No keyword went down', 'By a place or more, or lost, since the check before by the same tool.')
                : ('Nothing to show', ''),
      };
    } else {
      say = switch (s) {
        'not_connected' => ("Search Console isn't connected", ''),
        'no_rows' => ('Too few searches in the last 7 days', 'A query counts from 10 impressions in the week.'),
        _ => _rtTab == 'up'
            ? ('No query went up', 'By a place or more, or newly shown: the last 7 days against the first 7 of the last 28.')
            : _rtTab == 'down'
                ? ('No query went down', 'By a place or more, or lost: the last 7 days against the first 7 of the last 28.')
                : ('Nothing to show', ''),
      };
    }
    final toKeywords = source == 'checks' && (s == 'no_keywords' || s == 'not_checked');
    return Empty(tr(say.$1), detail: say.$2.isEmpty ? null : tr(say.$2), action: toKeywords ? tr('Open Keywords') : null, onAction: toKeywords ? () => context.go('/keywords') : null, icon: LucideIcons.listOrdered);
  }

  String _rankNote(String source, J f) {
    String day(Object? v) => Day.valid(v.str?.substring(0, 10)) ? Fmt.dayShort(v.str!.substring(0, 10)) : '';
    if (source == 'gsc') {
      return '${tr('Search Console average position, all countries')} · ${trf('{a} – {b} against {c} – {d}', {'a': day(f['from']), 'b': day(f['through']), 'c': day(f['before_from'] ?? f['from']), 'd': day(f['before_through'] ?? f['through'])})}';
    }
    return ['Google · ${f['tools'].list.join(', ')}', if (f['last_check'] != null) '${tr('latest check')} ${day(f['last_check'])}', tr('moves: against the check before, same tool')].join(' · ');
  }

  // ---- the tabs: Queries, Pages, Countries, Devices, Opportunities ---------------------------------------------
  Widget _tabsCard(BuildContext context, J d) {
    final c = C.of(context);
    final queries = d['queries'].number;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      ChipRow(
        items: [for (final t in _tabs) ChipItem(t.$1, tr(t.$2), count: t.$1 == 'query' ? queries : null)],
        selected: _tab,
        onSelect: (t) => setState(() {
          _tab = t;
          _show = 'all';
          _sort = null;
          _picked.clear();
          _qBox.text = _filters[t]?.q ?? '';
        }),
      ),
      if (_tab == 'opportunities') _oppBody(context, d) else _breakdownBody(context, d),
      if (d['hourly'] == true) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr('Tables below show the last 2 whole days.'), style: TextStyle(fontSize: 12, color: c.muted))),
    ]);
  }

  bool _compareOn(J d) {
    final rowsShort = d['compare_from'] != null && d['rows_compare'] is Map && d['rows_compare'].map[_tab] == false;
    return d['compare'] != 'none' && d['compare_from'] != null && !rowsShort;
  }

  Widget _controls(BuildContext context, J d, J? b) {
    final c = C.of(context);
    final compare = _compareOn(d);
    final counts = b?['counts'].map ?? const <String, Object?>{};
    final choices = _shows.where((s) => (compare || !const ['gaining', 'losing', 'new', 'lost'].contains(s.$1)) && (_tab == 'query' || _tab == 'page' || const ['all', 'gaining', 'losing'].contains(s.$1))).toList();
    if (!choices.any((s) => s.$1 == _show)) _show = 'all';
    final f = _filter;
    final canEditBrand = ref.watch(accessProvider).canEdit('overview');
    String label(String id) {
      final s = choices.firstWhere((x) => x.$1 == id, orElse: () => _shows.first);
      final n = counts[id];
      return '${tr(s.$2)}${n != null ? ' (${Fmt.n(n.number)})' : ''}';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () async {
              final pick = await pickOne<String>(context, title: tr('Show'), options: [for (final s in choices) (s.$1, label(s.$1))], current: _show);
              if (pick != null) setState(() => _show = pick);
            },
            icon: const Icon(LucideIcons.listFilter, size: 16),
            label: Text('${tr('Show')}: ${label(_show)}'),
          ),
          if (_tab == 'query' && d['has_brand'] == true)
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [ButtonSegment(value: 'all', label: Text(tr('All'))), ButtonSegment(value: 'non_brand', label: Text(tr('Non-brand'))), ButtonSegment(value: 'brand', label: Text(tr('Brand')))],
              selected: {_brand},
              onSelectionChanged: (s) => setState(() {
                _brand = s.first;
                _picked.clear();
              }),
            ),
          if (_tab == 'query' && canEditBrand)
            TextButton(onPressed: () => _brandSheet(context), child: Text(tr(d['has_brand'] == true ? 'Brand words' : 'Add your brand words'))),
        ]),
      ),
      if (f != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Row(children: [
            Expanded(
              child: SearchField(
                controller: _qBox,
                hint: tr(_tab == 'page' ? 'Filter pages' : 'Filter queries'),
                onChanged: (v) => _debounce(350, () => setState(() {
                  f.q = v;
                  _picked.clear();
                })),
              ),
            ),
            const SizedBox(width: 8),
            _sortButton(f),
          ]),
        )
      else
        Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Align(alignment: Alignment.centerLeft, child: _sortButton(null))),
      if (f != null && f.on)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
          child: Row(children: [
            Expanded(child: Text([if (f.q.trim().isNotEmpty) '${tr(_modes.firstWhere((m) => m.$1 == f.mode).$2)} “${f.q.trim()}”', for (final n in _numberFilters) if ((f.nums[n.$1] ?? '').trim().isNotEmpty) '${tr(n.$2)} ${f.nums[n.$1]}'].join(' · '), style: TextStyle(fontSize: 12.5, color: c.text2))),
            TextButton(onPressed: () => setState(() {
                  if (_tab == 'page') _onlyPage = null;
                  f.clear();
                  _qBox.clear();
                  _picked.clear();
                }), child: Text(tr('Clear filters'))),
          ]),
        ),
      if (b != null) ...[
        if (_tab == 'query' && d['queries'] != null)
          _hint(c, '${Fmt.n(d['queries'].number)} ${tr('queries with impressions')}${d['queries_before'] != null ? ' · ${Fmt.n(d['queries_before'].number)} ${tr('before')}' : ''}. ${tr('Google leaves out rare searches, so queries never add up to the total clicks.')}'),
        if ((b['small_hidden'].number ?? 0) > 0) _hint(c, '${Fmt.n(b['small_hidden'].number)} ${tr('small ones hidden (under 3 clicks and 50 impressions).')}'),
        if (b['fresh_included'] is Map && b['fresh_included'].map['from'] != null)
          _hint(c, '${tr('Includes not-final days')} (${Fmt.range(b['fresh_included'].map['from'].str!, b['fresh_included'].map['to'].str ?? b['fresh_included'].map['from'].str!)})'),
        ?_rowsShortNote(c, d),
      ],
    ]);
  }

  Widget? _rowsShortNote(C c, J d) {
    final rowsFrom = d['rows_from'] is Map ? d['rows_from'].map[_tab].str : null;
    final rowsShort = d['compare_from'] != null && d['rows_compare'] is Map && d['rows_compare'].map[_tab] == false;
    const own = {'page': 'Page data starts on {day}: too soon to compare pages.', 'country': 'Country data starts on {day}: too soon to compare countries.', 'device': 'Device data starts on {day}: too soon to compare devices.'};
    const part = {'country': "Country data starts on {day}: days before aren't counted.", 'device': "Device data starts on {day}: days before aren't counted."};
    final dataFrom = d['history_from'] != null && '${d['history_from']}'.compareTo('${d['from']}') > 0 ? '${d['history_from']}' : '${d['from']}';
    if (part[_tab] != null && Day.valid(rowsFrom) && d['hourly'] != true && rowsFrom!.compareTo(dataFrom) > 0) return _hint(c, trf(part[_tab]!, {'day': Fmt.day(rowsFrom)}));
    if (rowsShort) return _hint(c, Day.valid(rowsFrom) ? trf(own[_tab] ?? 'Detail starts on {day}: too soon to compare these rows.', {'day': Fmt.day(rowsFrom!)}) : tr('Not stored far enough back to compare these rows.'));
    return null;
  }

  Widget _hint(C c, String text) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Padding(padding: const EdgeInsets.only(top: 2), child: Icon(LucideIcons.info, size: 13, color: c.muted)), const SizedBox(width: 6), Expanded(child: Text(text, style: TextStyle(fontSize: 12, color: c.muted)))]),
      );

  /// Sort, and (Queries, Pages) the text match and number filters, in one sheet.
  Widget _sortButton(_Filter? f) {
    final opts = _tab == 'opportunities'
        ? switch (_opp) {
            'low_ctr' => [SortOption('click_rate', tr('Click rate'), descending: false), SortOption('expected_rate', tr('Usual rate')), SortOption('position', tr('Position'), descending: false)],
            'compete' => [SortOption('impressions', tr('Impressions')), SortOption('pages', tr('Pages sharing it'))],
            'lost' => [SortOption('clicks_before', tr('Clicks before')), SortOption('impressions_before', tr('Impressions before')), SortOption('position_before', tr('Position before'), descending: false)],
            _ => [SortOption('position', tr('Position'), descending: false), SortOption('impressions', tr('Impressions')), SortOption('clicks', tr('Clicks'))],
          }
        : [SortOption('clicks', tr('Clicks')), SortOption('impressions', tr('Impressions')), SortOption('position', tr('Position'), descending: false), SortOption('name', tr(const {'query': 'Query', 'page': 'Page', 'country': 'Country', 'device': 'Device'}[_tab] ?? 'Name'), descending: false)];
    return SortButton(
      options: opts,
      value: _sort ?? const SortState('', true),
      onChanged: (s) => setState(() => _sort = s),
      extra: f == null
          ? null
          : (ctx, setSheet) {
              final boxes = {for (final n in _numberFilters) n.$1: TextEditingController(text: f.nums[n.$1] ?? '')};
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('More filters'), style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: f.mode,
                    decoration: InputDecoration(labelText: tr('How the text matches')),
                    items: [for (final m in _modes) DropdownMenuItem(value: m.$1, child: Text(tr(m.$2)))],
                    onChanged: (v) => setSheet(() => f.mode = v ?? 'contains'),
                  ),
                  const SizedBox(height: 10),
                  Wrap(spacing: 10, runSpacing: 10, children: [
                    for (final n in _numberFilters)
                      SizedBox(
                        width: (MediaQuery.sizeOf(ctx).width - 50) / 2,
                        child: TextField(controller: boxes[n.$1], keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr(n.$2))),
                      ),
                  ]),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        for (final n in _numberFilters) {
                          final v = boxes[n.$1]!.text.trim();
                          if (RegExp(r'^\d+(\.\d+)?$').hasMatch(v)) {
                            f.nums[n.$1] = v;
                          } else {
                            f.nums.remove(n.$1);
                          }
                        }
                        _picked.clear();
                      });
                      Navigator.pop(ctx);
                    },
                    child: Text(tr('Apply')),
                  ),
                ]),
              );
            },
    );
  }

  List<J> _sorted(List<J> rows) {
    final s = _sort;
    if (s == null || s.id.isEmpty) return rows;
    final list = [...rows];
    Object? get(J r) => s.id == 'pages' ? r['pages'].list.length : s.id == 'name' ? (r['name'] ?? r['code']) : r[s.id];
    list.sort((a, b) {
      final x = get(a), y = get(b);
      if (x == null) return 1;
      if (y == null) return -1;
      final cmp = x is num && y is num ? x.compareTo(y) : '$x'.compareTo('$y');
      return s.descending ? -cmp : cmp;
    });
    return list;
  }

  Widget _breakdownBody(BuildContext context, J d) {
    final req = _bdReq;
    final v = ref.watch(apiGet(req));
    final b = v.value is Map ? v.value.map : null;
    final compare = _compareOn(d);
    final f = _filter;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _controls(context, d, b),
      v.when(
        skipLoadingOnReload: true,
        loading: () => const Loading(blocks: 2),
        error: (e, _) => Empty(e is ApiError ? e.message : tr("That didn't load."), action: f != null && f.on ? tr('Clear filters') : tr('Try again'), onAction: () => f != null && f.on ? setState(() {
              f.clear();
              _qBox.clear();
            }) : ref.invalidate(apiGet(req))),
        data: (raw) {
          if (_wantTable) WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToTable());
          final rows = _sorted(raw.map['rows'].list.map((e) => e.map).toList());
          final total = raw.map['total'].integer ?? rows.length;
          if (rows.isEmpty) {
            if (f != null && f.on) {
              return Empty(tr(_tab == 'page' ? 'No pages match these filters.' : 'No queries match these filters.'), action: tr('Clear filters'), onAction: () => setState(() {
                  f.clear();
                  _qBox.clear();
                }));
            }
            return Empty(tr('Nothing for this choice.'), icon: LucideIcons.searchX);
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            GrowingList<J>(items: rows, row: (context, r, i) => _row(context, r, compare)),
            if (total > rows.length) _hint(C.of(context), tr('First %n shown. Filter to see the rest.').replaceAll('%n', Fmt.n(rows.length))),
          ]);
        },
      ),
    ]);
  }

  Widget _row(BuildContext context, J r, bool compare) {
    final c = C.of(context);
    final name = '${r['name'] ?? r['code'] ?? ''}';
    final tracked = r['tracked'] == true;
    final canPick = _tab == 'query' && !tracked && ref.watch(accessProvider).canEdit('keywords');
    final picked = _picked.contains(name);
    Widget? pos() {
      final p = r['position'].number, pb = r['position_before'].number;
      if (!compare || p == null || pb == null) return null;
      final dd = ((p - pb) * 10).round() / 10;
      if (dd == 0) return null;
      return Text('${dd < 0 ? '↑' : '↓'}${dec1(dd.abs())}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: dd < 0 ? c.up : c.down));
    }

    String delta(num? now, num? before) {
      if (!compare || now == null || before == null) return '';
      final dd = now - before;
      return dd == 0 ? '' : ' (${signed(dd)})';
    }

    final title = switch (_tab) {
      'page' => pathOf(r['name'].str),
      'country' => countryName(r['code'].str ?? r['name'].str),
      'device' => deviceName(r['name'].str),
      _ => name,
    };
    final clicksNow = r['clicks'].number, clicksBefore = r['clicks_before'].number;
    final diff = compare && clicksNow != null && clicksBefore != null ? clicksNow - clicksBefore : null;
    return RowTile(
      selected: picked,
      leading: _tab == 'country' ? Flag(twoLetters(r['code'].str ?? r['name'].str), size: 18) : (_tab == 'device' ? Icon(_deviceIcon(r['name'].str), size: 18, color: c.muted) : null),
      title: Row(children: [
        Flexible(child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis)),
        if (tracked) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(LucideIcons.check, size: 14, color: c.up, semanticLabel: tr('Tracked in Keywords'))),
      ]),
      sub: Wrap(spacing: 10, children: [
        Text('${tr('Impressions')} ${Fmt.n(r['impressions'].number)}${delta(r['impressions'].number, r['impressions_before'].number)}'),
        Row(mainAxisSize: MainAxisSize.min, children: [Text('${tr('Position')} ${dec1(r['position'].number)} '), ?pos()]),
      ]),
      trailing: BigNumber(Fmt.n(clicksNow), change: diff == null || diff == 0 ? null : Text(signed(diff), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: diff > 0 ? c.up : c.down))),
      onLongPress: canPick ? () => setState(() => picked ? _picked.remove(name) : _picked.add(name)) : null,
      onTap: _picked.isNotEmpty && canPick
          ? () => setState(() => picked ? _picked.remove(name) : _picked.add(name))
          : () => _openRow(context, r, title),
    );
  }

  IconData _deviceIcon(String? n) => switch ((n ?? '').toUpperCase()) { 'MOBILE' => LucideIcons.smartphone, 'TABLET' => LucideIcons.tablet, _ => LucideIcons.monitor };

  void _openRow(BuildContext context, J r, String title) {
    final dim = _tab == 'opportunities' ? 'query' : _tab;
    final value = dim == 'country' ? '${r['code'] ?? r['name']}' : '${r['name']}';
    final facts = <String, String>{
      'dim': dim, 'value': value, 'title': title,
      for (final k in const ['clicks', 'impressions', 'position', 'click_rate', 'clicks_before', 'impressions_before', 'position_before']) if (r[k] != null) k: '${r[k]}',
    };
    context.push(Uri(path: '/search/detail', queryParameters: facts).toString());
  }

  Widget _oppBody(BuildContext context, J d) {
    final c = C.of(context);
    final o = _opps.firstWhere((x) => x.$1 == _opp);
    final req = _oppReq;
    final v = ref.watch(apiGet(req));
    final canEditBrand = ref.watch(accessProvider).canEdit('overview');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChipRow(items: [for (final x in _opps) ChipItem(x.$1, tr(x.$2))], selected: _opp, onSelect: (k) => setState(() {
            _opp = k;
            _sort = null;
          })),
      _hint(c, tr(o.$3)),
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Align(alignment: Alignment.centerLeft, child: _sortButton(null))),
      v.when(
        skipLoadingOnReload: true,
        loading: () => const Loading(blocks: 2),
        error: (e, _) => Failed(e, onRetry: () => ref.invalidate(apiGet(req))),
        data: (raw) {
          final data = raw.map;
          if (data['needs'] == 'brand_words') {
            return Empty(tr('Needs your brand words.'), detail: tr("Brand searches are clicked far more, so they'd make every other query look weak."), action: canEditBrand ? tr('Add your brand words') : null, onAction: () => _brandSheet(context));
          }
          if (data['needs'] == 'more_data') return Empty(tr('Not enough queries yet.'), detail: tr("Not enough queries yet to know this site's usual click rate at each position."));
          final rows = _sorted(data['rows'].list.map((e) => e.map).toList());
          if (rows.isEmpty) return Empty(tr('Nothing for this choice.'), icon: LucideIcons.searchX);
          return GrowingList<J>(
            items: rows,
            row: (context, r, i) {
              final (String sub, String big) = switch (_opp) {
                'low_ctr' => ('${tr('Usual rate')} ${ratePct(r['expected_rate'].number)} · ${tr('Position')} ${dec1(r['position'].number)}', ratePct(r['click_rate'].number)),
                'compete' => (r['pages'].list.map((p) => '${pathOf(p.map['page'].str)} ${Fmt.n(p.map['share'].number)}% · ${tr('pos.')} ${dec1(p.map['position'].number)}').join('\n'), Fmt.n(r['impressions'].number)),
                'lost' => ('${tr('Impressions before')} ${Fmt.n(r['impressions_before'].number)} · ${tr('Position before')} ${dec1(r['position_before'].number)}', Fmt.n(r['clicks_before'].number)),
                _ => ('${tr('Impressions')} ${Fmt.n(r['impressions'].number)} · ${tr('Clicks')} ${Fmt.n(r['clicks'].number)}', dec1(r['position'].number)),
              };
              return RowTile(
                title: Row(children: [Flexible(child: Text('${r['name']}')), if (r['tracked'] == true) Padding(padding: const EdgeInsets.only(left: 6), child: Icon(LucideIcons.check, size: 14, color: c.up, semanticLabel: tr('Tracked in Keywords')))]),
                sub: Text(sub),
                trailing: BigNumber(big, muted: true),
                onTap: () => _openRow(context, r, '${r['name']}'),
              );
            },
          );
        },
      ),
    ]);
  }

  // ---- sheets: brand words, a note on the chart, the Search Console check ---------------------------------------
  Future<void> _brandSheet(BuildContext context) async {
    await openSheet<void>(context, title: tr('Brand words'), tall: true, builder: (ctx) => _BrandForm(siteId: ref.read(siteProvider), sites: {for (final s in ref.read(bootProvider)?.sites ?? const <Site>[]) s.id: s.host}));
    ref.invalidate(apiGet(_ovReq));
    ref.invalidate(apiGet(_bdReq));
    ref.invalidate(apiGet(_oppReq));
    ref.invalidate(apiGet(_guReq));
  }

  Future<void> _noteSheet(BuildContext context, J d) async {
    final from = d['from'].str!, to = d['to'].str!, newest = d['newest'].str ?? to;
    var day = to;
    final text = TextEditingController();
    String? error;
    final saved = await openSheet<bool>(context, title: tr('Add a note'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
          final c = C.of(ctx);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Mark a change, like new titles, to see what followed.'), style: TextStyle(color: c.text2, fontSize: 13)),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(LucideIcons.calendar, size: 16),
              label: Text('${tr('Day')}: ${Fmt.day(day)}'),
              onPressed: () async {
                final picked = await showDatePicker(context: ctx, firstDate: Day.parse(from), lastDate: Day.parse(newest), initialDate: Day.parse(day));
                if (picked != null) setSheet(() => day = Day.iso(picked));
              },
            ),
            const SizedBox(height: 12),
            TextField(controller: text, autofocus: true, maxLength: 300, decoration: InputDecoration(labelText: tr('Note'))),
            if (error != null) Text(error!, style: TextStyle(color: c.down)),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () async {
                try {
                  await Api.instance.post('search/notes', {'site_id': ref.read(siteProvider), 'day': day, 'text': text.text});
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiError catch (e) {
                  setSheet(() => error = e.message);
                }
              },
              child: Text(tr('Save note')),
            ),
          ]);
        }));
    if (saved == true) {
      if (context.mounted) toast(context, tr('Note added'));
      reload(ref, _ovReq);
    }
  }

  Future<void> _checkSheet(BuildContext context, J d) async {
    final v = d['verify'] is Map ? d['verify'].map : null;
    final fixable = v != null && v['ok'] != true && v['fixable'] == true;
    final compare = d['single_site'] == true && d['origin'] == 'live';
    final pick = await openSheet<String>(context, title: tr('Search Console check'), tall: true, builder: (ctx) {
      final c = C.of(ctx);
      Widget line(IconData icon, Color color, String words) => Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(children: [Icon(icon, size: 16, color: color), const SizedBox(width: 8), Expanded(child: Text(words))]));
      Widget diffs(String title, List<Object?> rows, String label) => rows.isEmpty
          ? const SizedBox.shrink()
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(padding: const EdgeInsets.only(top: 12, bottom: 4), child: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w700))),
              Row(children: [Expanded(child: Text(tr(label), style: TextStyle(color: c.muted, fontSize: 12))), SizedBox(width: 90, child: Text('Search Console', textAlign: TextAlign.right, style: TextStyle(color: c.muted, fontSize: 12))), SizedBox(width: 80, child: Text(tr('Saved here'), textAlign: TextAlign.right, style: TextStyle(color: c.muted, fontSize: 12)))]),
              for (final r in rows.map((e) => e.map))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text(Day.valid(r['day'].str) ? Fmt.day(r['day'].str!) : '${r['name']}', overflow: TextOverflow.ellipsis)),
                    SizedBox(width: 90, child: Text('${Fmt.n(r['google'].map['clicks'].number)} / ${Fmt.n(r['google'].map['impressions'].number)}', textAlign: TextAlign.right)),
                    SizedBox(width: 80, child: Text('${Fmt.n(r['saved'].map['clicks'].number)} / ${Fmt.n(r['saved'].map['impressions'].number)}', textAlign: TextAlign.right)),
                  ]),
                ),
            ]);
      final checked = v?['checked_at'] != null ? ' · ${tr('checked')} ${Fmt.ago(v!['checked_at'].str)}' : '';
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Your Google results, from Search Console'), style: TextStyle(color: c.text2, fontSize: 13)),
        const SizedBox(height: 8),
        d['origin'] == 'live'
            ? line(LucideIcons.circleCheck, c.up, tr('Live from Search Console'))
            : line(LucideIcons.clock, c.muted, '${tr('Saved data')}${d['last_pull'] != null ? ' · ${tr('last pulled')} ${Fmt.ago(d['last_pull'].str)}' : ''}'),
        if (Day.valid(d['fresh_from'].str) && d['fresh_from'].str!.compareTo('${d['to']}') <= 0) line(LucideIcons.clock, c.muted, '${tr('Days from')} ${Fmt.dayShort(d['fresh_from'].str!)} ${tr("aren't final yet")}'),
        if (v == null)
          line(LucideIcons.info, c.muted, tr('Not compared with Search Console yet.'))
        else if (v['ok'] == true)
          line(LucideIcons.circleCheck, c.up, '${tr('Matches Search Console')}$checked')
        else
          line(LucideIcons.triangleAlert, c.warn, '${tr('Differs from Search Console')}$checked'),
        if (v != null && v['ok'] != true) ...[
          const SizedBox(height: 6),
          Text(tr(v['fixable'] == true ? 'Google changed some days after saving. Reading them again fixes it.' : "Every day matches. Google's range totals differ from its days; a new pull can't change that.")),
          Text('${tr('Last 28 days')}. ${tr('Clicks / impressions.')}', style: TextStyle(color: c.muted, fontSize: 12.5)),
          diffs('Days', v['days'].list, 'Date'),
          diffs('Queries', v['queries'].list, 'Query'),
          diffs('Pages', v['pages'].list, 'Page'),
        ],
        const SizedBox(height: 16),
        if (fixable) FilledButton(onPressed: () => Navigator.pop(ctx, 'fix'), child: Text(tr('Read those days again'))),
        if (compare) Padding(padding: const EdgeInsets.only(top: 8), child: fixable ? OutlinedButton(onPressed: () => Navigator.pop(ctx, 'run'), child: Text(tr('Compare with Search Console'))) : FilledButton(onPressed: () => Navigator.pop(ctx, 'run'), child: Text(tr('Compare with Search Console')))),
      ]);
    });
    if (!context.mounted || pick == null) return;
    final site = ref.read(siteProvider);
    if (pick == 'run') {
      try {
        toast(context, tr('Comparing…'));
        final Object? r = await Api.instance.post('search/verify', {'site_id': site});
        if (context.mounted) toast(context, tr(r.map['ok'] == true ? 'It matches Search Console.' : 'It differs from Search Console. See the warning.'));
        reload(ref, _ovReq);
      } on ApiError catch (e) {
        if (context.mounted) toast(context, e.message);
      }
    } else if (pick == 'fix') {
      try {
        await Api.instance.post('search/verify', {'site_id': site, 'fix': true});
        if (context.mounted) toast(context, tr('Re-reading those days. Updates here when done.'));
        if (context.mounted) _pollPull(context, d['last_pull'].str);
      } on ApiError catch (e) {
        if (context.mounted) toast(context, e.message);
      }
    }
  }

  /// After "Read those days again": looks every 5 s, for 2 minutes, for a newer pull (OV.startPolling).
  Future<void> _pollPull(BuildContext context, String? before) async {
    setState(() => _polling = true);
    final started = DateTime.now();
    try {
      while (mounted && DateTime.now().difference(started) < const Duration(minutes: 2)) {
        await Future<void>.delayed(const Duration(seconds: 5));
        final Object? now = await Api.instance.get('search/overview', query: _ovReq.query);
        if (now.map['last_pull'] != null && now.map['last_pull'].str != before) {
          if (context.mounted) toast(context, tr('Search Console data updated.'));
          await _reloadAll();
          return;
        }
      }
      if (context.mounted) toast(context, tr("Still reading. Numbers update here when it's done."));
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _polling = false);
    }
  }
}

class _BrandForm extends StatefulWidget {
  const _BrandForm({required this.siteId, required this.sites});
  final int? siteId;
  final Map<int, String> sites;
  @override
  State<_BrandForm> createState() => _BrandFormState();
}

class _BrandFormState extends State<_BrandForm> {
  List<J>? _words;
  final _word = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final Object? w = await Api.instance.get('search/brand', query: {if (widget.siteId != null) 'site_id': widget.siteId});
      if (mounted) setState(() => _words = w.list.map((e) => e.map).toList());
    } catch (_) {
      if (mounted) setState(() => _words = []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Searches containing any of these count as brand. Case and accents ignored.'), style: TextStyle(color: c.text2, fontSize: 13)),
      const SizedBox(height: 8),
      if (_words == null) const LinearProgressIndicator(minHeight: 2),
      if (_words != null && _words!.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(tr('No brand words yet.'), style: TextStyle(color: c.muted))),
      for (final w in _words ?? const <J>[])
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${w['pattern']}'),
          subtitle: Text(w['site_id'] == null ? tr('All my sites') : (widget.sites[w['site_id'].integer] ?? '')),
          trailing: TextButton(
            onPressed: () async {
              if (await attempt(context, () => Api.instance.delete('rules/${w['id']}'), done: tr('Brand word removed'))) _load();
            },
            child: Text(tr('Remove')),
          ),
        ),
      const Divider(height: 24),
      TextField(controller: _word, decoration: InputDecoration(labelText: tr('Add a brand word'), hintText: tr('Company or site name'))),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: c.down))),
      const SizedBox(height: 12),
      FilledButton(
        onPressed: () async {
          try {
            await Api.instance.post('search/brand', {'word': _word.text, 'site_id': widget.siteId});
            _word.clear();
            setState(() => _error = null);
            if (context.mounted) toast(context, tr('Brand word added'));
            _load();
          } on ApiError catch (e) {
            setState(() => _error = e.message);
          }
        },
        child: Text(tr('Add')),
      ),
    ]);
  }
}
