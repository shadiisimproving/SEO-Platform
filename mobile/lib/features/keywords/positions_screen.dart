import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/access.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/top_bar.dart' show RoundButton;
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart' hide Facts;
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'add_keywords_sheet.dart';
import 'bucket_view.dart';
import 'kw_common.dart';
import 'kw_places.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';
import 'queries_view.dart';
import 'volumes_sheet.dart';

/// Keywords → Positions, the approved phone mockup's Keywords screen: when the last check ran and with which tool, Refresh
/// and Add keywords, the engine buttons, Tracked / Top 10 / Cited by AI, Positions · By bucket · Queries, the chips with
/// their counts, search and Sort, then one card per keyword. Long-press picks keywords (Refresh them, a task).
/// The rules are keywords-real.js's: what the chips count, what a blank means, which positions are compared.
class PositionsScreen extends ConsumerStatefulWidget {
  const PositionsScreen({super.key});
  @override
  ConsumerState<PositionsScreen> createState() => _PositionsScreenState();
}

const _chipDefs = [('all', 'All'), ('top3', 'Top 3'), ('top10', 'Top 10'), ('up', 'Up'), ('down', 'Down'), ('none', 'Not ranked'), ('cited', 'Cited by AI'), ('two', 'Two pages')];

/// Case and Latin accents don't matter in a search (the web's TP.fold).
String fold(String s) {
  const from = 'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőřśšșţťțùúûüūůűųýÿźżž';
  const to = 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorssstttuuuuuuuuyyzzz';
  final low = s.toLowerCase();
  final b = StringBuffer();
  for (final ch in low.split('')) {
    final i = from.indexOf(ch);
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString().replaceAll('œ', 'oe').replaceAll('æ', 'ae');
}

class _PositionsScreenState extends ConsumerState<PositionsScreen> with AutomaticKeepAliveClientMixin {
  String _engine = 'google', _view = 'positions', _filter = 'all', _q = '';
  SortState _sort = const SortState('vol', true);
  final Set<String> _selected = {};
  bool _allPages = false;
  Timer? _checkingPoll;
  final _search = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(kwRunsProvider.notifier).joinRunning());
  }

  @override
  void dispose() {
    _checkingPoll?.cancel();
    _search.dispose();
    super.dispose();
  }

  String get _e => _engine == 'all' ? 'google' : _engine;

  bool _passes(KwRow r, String e, String src, Set<String> runRows) {
    final v = r.view(e), p = v.good;
    switch (_filter) {
      case 'top3':
        return p != null && p <= 3;
      case 'top10':
        return p != null && p <= 10;
      case 'up':
        return movedOf(r, e, src) > 0;
      case 'down':
        return movedOf(r, e, src) < 0;
      case 'none':
        return v.notRanked;
      case 'cited':
        return r.aiState == 'cited';
      case 'two':
        return r.twoPages;
      case 'run':
        return runRows.contains(r.id);
      default:
        return true;
    }
  }

  List<KwRow> _searched(List<KwRow> rows, bool allSites) {
    final q = fold(_q.trim());
    if (q.isEmpty) return rows;
    return rows.where((r) => fold('${r.keyword} ${r.page ?? ''} ${allSites ? r.site : ''}').contains(q)).toList();
  }

  List<KwRow> _sorted(List<KwRow> rows, String e, bool worldCol) {
    Object? value(KwRow r) {
      final v = r.view(e);
      switch (_sort.id) {
        case 'k':
          return r.keyword.toLowerCase();
        case 'own':
          return worldCol ? (r.ownCountry?['position']).number : v.own;
        case 'world':
          return v.own;
        case 'pos':
          return v.main?['status'] == 'ok' ? v.main!['p'].number : null;
        case 'chg':
          return v.move == 'lost' ? -1000 : (v.move == 'new' ? 1000 : v.change);
        case 'vol':
          return r.impressionsOf(e);
        case 'sv':
          return r.volume?['searches'].number;
      }
      return null;
    }

    final sign = _sort.descending ? -1 : 1;
    final list = [...rows];
    list.sort((a, b) {
      final x = value(a), y = value(b);
      if (x == null) return y == null ? 0 : 1; // unknowns go last, whichever way it's sorted
      if (y == null) return -1;
      if (x is String) return x.compareTo(y as String) * sign;
      return ((x as num) - (y as num)).sign.toInt() * sign;
    });
    return list;
  }

  void _toggle(String id) => setState(() {
        if (!_selected.remove(id)) _selected.add(id);
        if (_selected.isEmpty) _allPages = false;
      });

  void _openRow(KwRow r) {
    if (_selected.isNotEmpty) {
      _toggle(r.id);
      return;
    }
    context.push('/keywords/keyword/${r.keywordId}?site_id=${r.siteId}&engine=$_e');
  }

  void _scheduleChecking(List<KwRow> rows) {
    if (!rows.any((r) => r.checking != null)) return;
    if (_checkingPoll?.isActive ?? false) return;
    // New keywords wait for their first free check: ask again every few seconds until each has a result.
    _checkingPoll = Timer(const Duration(seconds: 4), () {
      if (mounted) reload(ref, rankingsReq);
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final host = ref.watch(siteHostProvider);
    final access = ref.watch(accessProvider);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    final v = ref.watch(apiGet(rankingsReq));
    final runRows = ref.watch(kwRunFilterProvider);
    ref.listen(kwRunFilterProvider, (_, next) {
      if (next.isNotEmpty) {
        setState(() {
          _filter = 'run';
          _view = 'positions';
        });
      }
    });
    final body = v.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => const [Loading(blocks: 5)],
      error: (e, _) => [Failed(e, onRetry: () => ref.invalidate(apiGet(rankingsReq)))],
      data: (data) {
        if (sites.isEmpty) return [Empty(tr('Add a site first'), detail: tr('Keywords belong to a site.'))];
        final all = rowsOf(data, host);
        _scheduleChecking(all);
        if (all.isEmpty) {
          return [
            _head(context, data, all, access),
            const RunTray(),
            Empty(tr('No keywords yet'), detail: tr('Add the keywords to follow.'), action: access.canEdit('keywords') ? tr('Add keywords') : null, onAction: () => openAddKeywords(context, ref)),
          ];
        }
        return _content(context, data, all, host == null, access, runRows);
      },
    );
    return Stack(children: [
      RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(apiGet(toolsReq));
          await reload(ref, rankingsReq);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(top: 4, bottom: _selected.isEmpty ? 24 : 120),
          children: body,
        ),
      ),
      if (_selected.isNotEmpty) Positioned(left: 0, right: 0, bottom: 0, child: _selectionBar(context, v.value, host, access)),
    ]);
  }

  // ---- the head: the last check, Refresh and Add -------------------------------------------------------------------
  Widget _head(BuildContext context, Object? data, List<KwRow> all, Access access) {
    final c = C.of(context);
    final only = _engine == 'all' ? shownEngines(all).map((e) => e.$1).toList() : [_engine];
    Map<String, Object?>? newest;
    for (final r in all) {
      for (final e in only) {
        final m = r.view(e).main;
        final a = m?['age_days'].number;
        if (a != null && (newest == null || a < newest['age_days'].number!)) newest = m;
      }
    }
    final through = data.map['data_through'].str;
    final parts = <String>[
      if ((_engine == 'google' || _engine == 'all') && Day.valid(through)) '${tr('Search Console')}, ${trf('through {day}', {'day': Fmt.dayShort(through!)})}',
      if (newest == null) tr('No check yet') else _lastCheck(data, newest),
    ];
    final filtered = _sorted(_searched(all, ref.read(siteHostProvider) == null).where((r) => _passes(r, _e, ref.read(rankSourceProvider), ref.read(kwRunFilterProvider))).toList(), _e, false);
    final aioN = all.where((r) => r.aiState == 'not-captured').length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
      child: Row(children: [
        Expanded(child: Text(parts.join(' · '), style: TextStyle(fontSize: 12.5, color: c.muted))),
        if (access.canSpend() && all.isNotEmpty)
          RoundButton(
            icon: LucideIcons.refreshCw,
            tooltip: tr('Refresh'),
            onTap: () => openRefreshSheet(context, ref, ids: {for (final r in _selected.isNotEmpty ? all.where((r) => _selected.contains(r.id)) : filtered) r.keywordId}.toList(), engines: [_e]),
          ),
        if (access.canEdit('keywords')) ...[const SizedBox(width: 8), RoundButton(icon: LucideIcons.plus, tooltip: tr('Add keywords'), onTap: () => openAddKeywords(context, ref))],
        const SizedBox(width: 8),
        RoundButton(
          icon: LucideIcons.ellipsis,
          tooltip: tr('More'),
          onTap: () async {
            final pick = await pickOne<String>(context, title: tr('Keywords'), options: [
              ('volumes', tr('Volumes')),
              if (_engine == 'google' && aioN > 0 && access.canSpend()) ('aio', '${tr('Check AI Overviews')} (${Fmt.n(aioN)})'),
            ], leading: (v) => Icon(v == 'volumes' ? LucideIcons.activity : LucideIcons.sparkles, size: 20));
            if (!context.mounted) return;
            if (pick == 'volumes') openVolumes(context, ref, all);
            if (pick == 'aio') openRefreshSheet(context, ref, ids: {for (final r in all.where((r) => r.aiState == 'not-captured')) r.keywordId}.toList(), engines: ['google'], aio: true);
          },
        ),
      ]),
    );
  }

  String _lastCheck(Object? data, Map<String, Object?> newest) {
    final last = data.map['last_refresh'].str;
    final tool = newest['tool'].str;
    final at = last == null ? null : DateTime.tryParse(last);
    final age = newest['age_days'].number!;
    final refreshAge = at == null ? null : DateTime.now().difference(at).inMinutes / 1440;
    final local = at?.toLocal();
    final stamp = local == null ? '' : '${Fmt.dayShort(Day.iso(local))} ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    final words = refreshAge != null && (age - refreshAge).abs() <= 1 / 24 ? '${tr('Refreshed')} $stamp' : '${tr('Last check')} ${ageWords(age)}';
    return tool == null ? words : '$words ${trf('with {tool}', {'tool': tr(tool)})}';
  }

  // ---- the screen ---------------------------------------------------------------------------------------------------
  List<Widget> _content(BuildContext context, Object? data, List<KwRow> all, bool allSites, Access access, Set<String> runRows) {
    final c = C.of(context);
    final engines = shownEngines(all);
    final tabs = engines.length > 1 ? [...engines, ('all', tr('All engines'))] : <(String, String)>[];
    if (!tabs.any((t) => t.$1 == _engine)) _engine = 'google';
    final e = _e;
    final src = ref.watch(rankSourceProvider);
    final tools = ref.watch(apiGet(toolsReq)).value;
    final toolList = [for (final t in tools.map['tools'].list) t.map];
    final found = _searched(all, allSites);
    num? good(KwRow r) => r.view(e).good;
    // Up / Down follow the chosen ranking (moves.py): with Search Console, gsc_move. When Search Console's data doesn't
    // reach back to the first 7 days of 28 for any keyword, nothing was compared: the chips show no number, never 0.
    final gscMoves = e == 'google' && src == 'gsc';
    final noGscCompare = gscMoves && !found.any((r) => r.gscMove != null);
    final counts = <String, int?>{
      'all': found.length,
      'top3': found.where((r) => (good(r) ?? 99) <= 3).length,
      'top10': found.where((r) => (good(r) ?? 99) <= 10).length,
      'up': noGscCompare ? null : found.where((r) => movedOf(r, e, src) > 0).length,
      'down': noGscCompare ? null : found.where((r) => movedOf(r, e, src) < 0).length,
      'none': found.where((r) => r.view(e).notRanked).length,
      'cited': found.where((r) => r.aiState == 'cited').length,
      'two': found.where((r) => r.twoPages).length,
      'run': found.where((r) => runRows.contains(r.id)).length,
    };
    final googleChips = _engine == 'google' || _engine == 'all';
    final chips = [
      for (final d in _chipDefs)
        if (googleChips || (d.$1 != 'cited' && d.$1 != 'two')) ChipItem(d.$1, tr(d.$2), count: counts[d.$1]),
      if (runRows.isNotEmpty) ChipItem('run', tr('This Refresh'), count: counts['run']),
    ];
    if (!chips.any((x) => x.id == _filter)) _filter = 'all';
    final worldCol = _engine != 'all' && e == 'google' && all.any((r) => r.ownCountry != null);
    final shown = _sorted(found.where((r) => _passes(r, e, src, runRows)).toList(), e, worldCol);
    var compared = 0, change = 0;
    for (final r in all) {
      if (r.view(e).move == null) continue;
      compared++;
      change += r.view(e).top10Step;
    }
    final top10 = all.where((r) => (good(r) ?? 99) <= 10).length;
    final cited = all.where((r) => r.aiState == 'cited').length;

    return [
      _head(context, data, all, access),
      RunTray(onShowMoved: () => setState(() {
            _filter = 'run';
            _view = 'positions';
          })),
      if (tabs.isNotEmpty)
        ChipRow(
          items: [for (final t in tabs) ChipItem(t.$1, t.$2, leading: t.$1 == 'all' ? null : BrandLogo(t.$1, size: 18))],
          selected: _engine,
          onSelect: (id) => setState(() {
            _engine = id;
            _selected.clear();
          }),
        ),
      if (_engine == 'duckduckgo')
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: TapTip(
            message: tr('DuckDuckGo has no tool for site owners, so the app checks its positions by itself every day, oldest first, on free searches only. Refresh and Refresh data check them now.'),
            child: Row(children: [Icon(LucideIcons.info, size: 15, color: c.muted), const SizedBox(width: 6), Expanded(child: Text(tr('Checked daily by itself, on free searches.'), style: TextStyle(fontSize: 12.5, color: c.text2)))]),
          ),
        ),
      _Strip(cells: [
        (tr('Tracked'), Text(Fmt.n(all.length)), null),
        (
          tr('Top 10'),
          Row(mainAxisSize: MainAxisSize.min, children: [Text(Fmt.n(top10)), if (compared > 0 && change != 0) Padding(padding: const EdgeInsets.only(left: 6), child: Change(change))]),
          compared > 0 ? '${Fmt.n(compared)} ${tr('compared')}' : (_engine == 'all' ? tr('Google only') : tr('our checks')),
        ),
        if (googleChips)
          (tr('Cited by AI'), Text(Fmt.n(cited)), '${tr('of')} ${Fmt.n(all.length)}')
        else
          (tr('Ranked'), Text(Fmt.n(all.where((r) => good(r) != null).length)), '${tr('of')} ${Fmt.n(all.length)}'),
      ]),
      Seg<String>(
        items: [('positions', tr('Positions')), ('bucket', tr('By bucket')), ('queries', tr('Queries'))],
        value: _view,
        onChanged: (v) => setState(() => _view = v),
      ),
      if (_view == 'bucket') BucketView(rows: all, engine: e, allSites: allSites),
      if (_view == 'queries') QueriesView(engine: e, rows: all, allSites: allSites),
      if (_view == 'positions') ...[
        // Which ranking the arrows, Up and Down follow: the same switch as By bucket (rankSourceProvider).
        if (e == 'google' && _engine != 'all')
          Seg<String>(items: [('gsc', tr('Search Console')), ('checks', tr('Our checks'))], value: src, onChanged: (v) => ref.read(rankSourceProvider.notifier).set(v)),
        ChipRow(items: chips, selected: _filter, onSelect: (id) => setState(() {
              _filter = id;
              if (id != 'run') ref.read(kwRunFilterProvider.notifier).set(const {});
            })),
        if (_filter == 'up' || _filter == 'down') _ruleLine(context, e, src, noGscCompare),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            Expanded(child: SearchField(hint: tr('Find a keyword'), controller: _search, onChanged: (s) => setState(() => _q = s))),
            const SizedBox(width: 8),
            SortButton(options: _sortOptions(worldCol), value: _sort, onChanged: (s) => setState(() => _sort = s)),
          ]),
        ),
        ..._outOfChecks(context, all, toolList, e),
        if (_noTool(all, toolList))
          Empty(trf('{engine} isn\'t checked: no tool can search it.', {'engine': engineName(_engine)}), detail: tr('Connect one in Settings, then press Refresh.'), icon: LucideIcons.searchX)
        else if (shown.isEmpty)
          _q.trim().isNotEmpty
              ? Empty(tr('No keyword matches.'), detail: _q.trim(), action: tr('Clear search'), onAction: () => setState(() {
                    _q = '';
                    _search.clear();
                  }))
              : (_filter == 'up' || _filter == 'down') && noGscCompare
                  ? Empty(tr("No comparison: Search Console doesn't keep that far back."), action: tr('Our checks'), onAction: () => ref.read(rankSourceProvider.notifier).set('checks'))
                  : Empty(tr('No keyword matches'), detail: tr('Try another filter.'), action: tr('Show all'), onAction: () => setState(() => _filter = 'all'))
        else ...[
          if (_selected.isNotEmpty && !_allPages && shown.length > _selected.length)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: OutlinedButton.icon(
                icon: const Icon(LucideIcons.listChecks, size: 16),
                onPressed: () => setState(() {
                  _allPages = true;
                  _selected.addAll(shown.map((r) => r.id));
                }),
                label: Text(trf('Select all {n} keywords', {'n': Fmt.n(shown.length)})),
              ),
            ),
          GrowingList<KwRow>(
            items: shown,
            row: (context, r, i) => _KwCard(
              row: r,
              engine: _engine,
              e: e,
              src: src,
              worldCol: worldCol,
              allSites: allSites,
              engines: engines,
              selected: _selected.contains(r.id),
              onTap: () => _openRow(r),
              onLongPress: () => _toggle(r.id),
            ),
          ),
          _sourceLine(context, shown, e),
        ],
      ],
    ];
  }

  Widget _ruleLine(BuildContext context, String e, String src, bool noGscCompare) {
    final gsc = e == 'google' && src == 'gsc';
    if (noGscCompare) return const SizedBox.shrink(); // nothing to list: the empty card below says why
    final words = _filter == 'up'
        ? (gsc ? 'Search Console: up 1 place or more, last 7 days against the first 7 of 28, or newly shown.' : 'Our checks: up 1 place or more since the check before, or newly found.')
        : (gsc ? 'Search Console: down 1 place or more, last 7 days against the first 7 of 28, or lost (not shown now).' : 'Our checks: down 1 place or more since the check before, or lost (not found now).');
    return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr(words), style: TextStyle(fontSize: 12.5, color: C.of(context).text2)));
  }

  /// Which tool read the cards on show, and how long ago, said once under them ("Checked by: SerpApi · 14 min – 2 d").
  Widget _sourceLine(BuildContext context, List<KwRow> rows, String e) {
    if (_engine == 'all') return const SizedBox.shrink();
    final mains = [for (final r in rows) ?r.view(e).main];
    if (mains.isEmpty) return const SizedBox.shrink();
    final tools = {for (final m in mains) tr('${m['tool']}')};
    final ages = [for (final m in mains) ?m['age_days'].number]..sort();
    final when = ages.isEmpty ? '' : (ageWords(ages.first) == ageWords(ages.last) ? ageWords(ages.first) : '${ageWords(ages.first)} – ${ageWords(ages.last)}');
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text('${tr('Checked by')}: ${tools.join(', ')}${when.isEmpty ? '' : ' · $when'}', style: TextStyle(fontSize: 12.5, color: C.of(context).muted)),
    );
  }

  List<SortOption> _sortOptions(bool worldCol) => [
        if (ownTool.containsKey(_e) && _engine != 'all') const SortOption('vol', 'Impressions', descending: true),
        const SortOption('pos', 'Our check', descending: false),
        const SortOption('chg', 'Change', descending: false),
        if (ownTool.containsKey(_e) && _engine != 'all') SortOption('own', ownTool[_e]!, descending: false),
        if (worldCol) const SortOption('world', 'All countries', descending: false),
        const SortOption('sv', 'Volume', descending: false),
        const SortOption('k', 'Keyword', descending: false),
      ];

  /// An engine no connected tool can search, with nothing checked on it and no webmaster numbers: one card, not rows.
  bool _noTool(List<KwRow> all, List<Map<String, Object?>> tools) {
    if (_engine == 'all' || tools.isEmpty) return false;
    if (tools.any((t) => t['connected'] == true && t['engines'].list.contains(_engine))) return false;
    return !all.any((r) => r.view(_engine).known());
  }

  /// When every connected tool for this engine has no free checks left, it says so where the unchecked rows are.
  List<Widget> _outOfChecks(BuildContext context, List<KwRow> all, List<Map<String, Object?>> tools, String e) {
    final list = tools.where((t) => t['connected'] == true && t['engines'].list.contains(e) && t['manual_only'] != true).toList();
    if (list.isEmpty || list.any((t) => t['left'] == null || (t['left'].number ?? 0) > 0)) return const [];
    final waiting = all.where((r) => r.view(e).main == null).length;
    final refill = list.every((t) => t['refills'] == 'one-time') ? tr("They don't refill; connect another tool in Settings.") : tr('They refill monthly, or connect another tool in Settings.');
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: NoteLine('${tr('No free checks left for')} ${engineName(e)}. ${waiting > 0 ? '${Fmt.n(waiting)} ${tr(waiting == 1 ? 'keyword stays Not checked.' : 'keywords stay Not checked.')} ' : ''}$refill', warn: true),
      ),
    ];
  }

  Widget _selectionBar(BuildContext context, Object? data, String? host, Access access) {
    final rows = data == null ? <KwRow>[] : rowsOf(data, host);
    final picked = rows.where((r) => _selected.contains(r.id)).toList();
    return SelectionBar(
      count: _selected.length,
      onClear: () => setState(() {
        _selected.clear();
        _allPages = false;
      }),
      actions: [
        if (access.canSpend())
          TextButton(
            onPressed: () => openRefreshSheet(context, ref, ids: {for (final r in picked) r.keywordId}.toList(), engines: [_e]),
            child: Text(tr('Refresh')),
          ),
        if (access.canEdit('tasks'))
          TextButton(
            onPressed: () {
              final sitesOf = {for (final r in picked) r.siteId};
              final words = {for (final r in picked) r.keyword}.toList();
              showNewTask(
                context,
                ref,
                title: '${tr('Keywords')}: ${picked.take(3).map((r) => r.keyword).join(', ')}${picked.length > 3 ? ' +${picked.length - 3}' : ''}',
                siteId: sitesOf.length == 1 ? sitesOf.first : null,
                about: TaskAbout(
                  keywords: words.take(50).toList(),
                  main: 'keyword',
                  source: {'type': 'keyword', 'label': '${Fmt.n(picked.length)} ${tr('keywords')}', 'facts': words.take(10).toList(), 'link': '#keywords'},
                ),
              );
            },
            child: Text(tr('Create task')),
          ),
      ],
    );
  }
}

/// Tracked · Top 10 · Cited by AI, one band of three numbers (the mockup's strip).
class _Strip extends StatelessWidget {
  const _Strip({required this.cells});
  final List<(String, Widget, String?)> cells;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < cells.length; i++) ...[
            if (i > 0) VerticalDivider(width: 1, color: c.line),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cells[i].$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  DefaultTextStyle.merge(style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4, color: c.text, fontFeatures: const [FontFeature.tabularFigures()]), child: cells[i].$2),
                  if (cells[i].$3 != null) Text(cells[i].$3!, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// One keyword: its words and flag, its trend, its position and change on the right; then its page (a blue link),
/// Search Console's position, impressions and the AI Overview badge.
class _KwCard extends StatelessWidget {
  const _KwCard({required this.row, required this.engine, required this.e, required this.src, required this.worldCol, required this.allSites, required this.engines, required this.selected, required this.onTap, required this.onLongPress});
  final KwRow row;
  final String engine, e, src;
  final bool worldCol, allSites, selected;
  final List<(String, String)> engines;
  final VoidCallback onTap, onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = row.view(e);
    final m = v.main;
    final gscTrend = e == 'google' && src == 'gsc';
    final values = gscTrend ? row.gscDaily : [for (final x in v.trend) ?x['p'].number];
    final title = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Flexible(child: Text(row.keyword, textDirection: _dir(row.keyword))),
      if (row.country.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 5, top: 2), child: Flag(row.country, size: 13)),
    ]);
    final meta = <Widget>[
      if (allSites) Text(row.site, style: TextStyle(fontSize: 12, color: c.muted)),
      if (engine != 'all' && m?['url'] != null) ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text(pageLabel(m!['url'].str), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.blueText, fontWeight: FontWeight.w600))),
      if (e == 'google' && engine != 'all' && row.twoPages) Tag('+${Fmt.n(row.otherPages.isEmpty ? 1 : row.otherPages.length)}', tone: Tone.plain),
      if (engine != 'all' && v.urlChanged) Tag(tr('URL changed'), tone: Tone.warn),
      if (engine != 'all' && ownTool.containsKey(e)) _ownText(context, v),
      if (engine != 'all' && row.impressionsOf(e) != null) Text('${Fmt.n(row.impressionsOf(e))}${e == 'google' && row.otherSpellings ? '*' : ''} ${tr('impr.')}', style: TextStyle(fontSize: 12, color: c.text2)),
      if (engine != 'all' && m != null && (m['passed_over'] != null || m['old'] == true || (m['age_days'].number ?? 0) > oldDays))
        Tag(ageWords(m['passed_over'] != null ? m['passed_over'].map['age_days'].number : m['age_days'].number), tone: Tone.warn, icon: LucideIcons.clock),
      if (engine != 'all' && v.disagree != null) Tag(tr('Tools disagree'), tone: Tone.warn, icon: LucideIcons.triangleAlert),
      if (e == 'google') AioTag(row.aiState),
    ];
    return Semantics(
      selected: selected,
      child: RowTile(
        selected: selected,
        onTap: onTap,
        onLongPress: onLongPress,
        leading: selected ? Icon(LucideIcons.circleCheck, size: 20, color: c.blue) : null,
        title: title,
        sub: meta.isEmpty ? null : KwFacts(meta),
        below: engine == 'all' ? _allEngines(context) : null,
        trailing: engine == 'all'
            ? null
            : Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                if (values.length >= 2) Padding(padding: const EdgeInsets.only(top: 4, right: 10), child: Spark(values, width: 52, height: 22)),
                ConstrainedBox(constraints: const BoxConstraints(minWidth: 44), child: _position(context, v)),
              ]),
      ),
    );
  }

  static TextDirection? _dir(String s) => RegExp(r'[֐-ࣿ]').hasMatch(s) ? TextDirection.rtl : null;

  Widget _ownText(BuildContext context, KwView v) {
    final c = C.of(context);
    final local = e == 'google' ? row.ownCountry : null;
    final style = TextStyle(fontSize: 12, color: c.text2);
    final label = ownTool[e]!;
    final moved = _gscMode ? _gscChange() : null;
    if (local != null) {
      return TapTip(
        message: v.own == null ? tr("Search Console's average position in the keyword's own country.") : '${tr('All countries')}: ${dec1(v.own)}',
        child: Row(mainAxisSize: MainAxisSize.min, children: [Text('${tr(label)} ${dec1(local['position'].number)} ', style: style), Flag(local['country'].str, size: 12), if (moved != null) ...[const SizedBox(width: 5), moved]]),
      );
    }
    // A blank says nothing on the card (never 0); the details page says why.
    if (worldCol || v.own == null) return moved ?? const SizedBox.shrink();
    return Row(mainAxisSize: MainAxisSize.min, children: [Text('${tr(label)} ${dec1(v.own)}', style: style), if (moved != null) ...[const SizedBox(width: 5), moved]]);
  }

  Widget _position(BuildContext context, KwView v) {
    final c = C.of(context);
    final m = v.main;
    if (m == null) {
      final checking = row.checking;
      if (checking != null && (checking['engine'] == null || checking['engine'] == e)) {
        return Semantics(
          label: checking['tool'] != null ? trf('Checking with {tool}…', {'tool': tr('${checking['tool']}')}) : tr('Checking…'),
          child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: c.blue)),
        );
      }
      if (v.away.isNotEmpty) {
        final a = v.away.first;
        return TapTip(
          message: '${tr('Not compared with')} ${countryName(row.country)} · ${countryName(a['location'].str)}',
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [BigNumber(posText(a), muted: true), Text(tr('Another location'), style: TextStyle(fontSize: 11.5, color: c.muted))]),
        );
      }
      return Text(tr('Not checked'), style: TextStyle(fontSize: 12, color: c.muted));
    }
    final p = m['p'].number;
    final suspect = m['status'] == 'suspect';
    final number = BigNumber(posText(m), muted: p == null || suspect, change: _change(context, v));
    final words = p != null ? '${tr('Position')} ${Fmt.pos(p)}${suspect ? ', ${tr('Suspect result')}' : ''}' : (suspect ? tr("This check couldn't read every result, so it can't say whether you're there") : '${tr('Not in top')} ${m['depth']}');
    return Semantics(label: words, child: number);
  }

  /// The keyword's move on the chosen ranking: the one Up / Down counts (moves.py), so a row never shows ↑ where Up says 0.
  bool get _gscMode => e == 'google' && src == 'gsc' && engine != 'all';

  /// Search Console's move (gsc_move): +places / −places, New or Lost; nothing when it couldn't be compared.
  Widget? _gscChange() {
    final m = row.gscMove;
    final kind = m?['kind'];
    if (kind == 'up' || kind == 'down') return Change(m!['places'].number, decimals: 1);
    if (kind == 'new') return Tag(tr('New|move').split('|').first, tone: Tone.up, icon: LucideIcons.arrowUp);
    if (kind == 'lost') return Tag(tr('Lost|move').split('|').first, tone: Tone.down, icon: LucideIcons.arrowDown);
    return null;
  }

  Widget? _change(BuildContext context, KwView v) {
    if (_gscMode) return null; // the move shown is Search Console's, beside its number (_ownText)
    final ch = v.change;
    if (ch != null) return Change(ch);
    if (v.changeNote != null) return Tag(tr(v.changeNote!));
    if (v.move == 'lost') return Tag(tr('Lost|move').split('|').first, tone: Tone.down, icon: LucideIcons.arrowDown);
    if (v.move == 'new') return Tag(tr('New|move').split('|').first, tone: Tone.up, icon: LucideIcons.arrowUp);
    if (v.move == 'out') return Tag(tr('Still out'));
    return null;
  }

  /// All engines: each engine's last check side by side.
  Widget _allEngines(BuildContext context) {
    final c = C.of(context);
    return Wrap(spacing: 14, runSpacing: 6, children: [
      for (final en in engines)
        Row(mainAxisSize: MainAxisSize.min, children: [
          BrandLogo(en.$1, size: 15),
          const SizedBox(width: 5),
          Text(row.view(en.$1).main == null ? tr('Not checked') : posText(row.view(en.$1).main), style: TextStyle(fontSize: row.view(en.$1).main == null ? 12 : 14, fontWeight: FontWeight.w700, color: row.view(en.$1).main?['p'] == null ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
    ]);
  }
}
