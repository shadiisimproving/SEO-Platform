import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'kw_common.dart';
import 'kw_widgets.dart';

/// Refresh: the sheet that picks engines, depth and tools and shows what it costs (POST refresh/preview), then the runs
/// followed until they end (GET refresh/runs/{id}), with Stop. The same flow as the web's Refresh dialog and tray
/// (keywords-real.js openRefresh, follow, finishTray). One block per run: several can run at once.

class RunEntry {
  RunEntry({required this.run, required this.ids, required this.engines, required this.started});
  Map<String, Object?> run;
  final Set<int> ids;
  final List<String> engines;
  final DateTime started;
  bool finished = false, lost = false, stopping = false;
  String lostWhy = '';
  ({List<String> up, List<String> down, List<String> top10, List<String> left10, Set<String> rows})? moves;

  int get done => (run['done'].integer ?? 0) + (run['failed'].integer ?? 0) + (run['not_run'].integer ?? 0);
  int get total => run['total'].integer ?? 0;
  String get status => run['status'].str ?? 'queued';
}

/// Every Refresh followed on this phone, by run id. A run started elsewhere (another phone, the web, the daily check) joins
/// when Keywords opens (GET refresh/runs), as the web's tray does.
class KwRuns extends Notifier<Map<int, RunEntry>> {
  @override
  Map<int, RunEntry> build() => {};

  void _touch() => state = Map.of(state);

  void follow(Map<String, Object?> run, {Iterable<int> ids = const [], List<String> engines = const []}) {
    final id = run['id'].integer;
    if (id == null || (state.containsKey(id) && !state[id]!.finished)) return;
    // Finished blocks give way to the new one, as the web's tray does; running ones stay.
    final next = {for (final e in state.entries) if (!e.value.finished || e.value.moves != null || (e.value.run['failed'].integer ?? 0) > 0) e.key: e.value};
    next.removeWhere((k, v) => v.finished && v.moves == null && (v.run['failed'].integer ?? 0) == 0);
    next[id] = RunEntry(run: run, ids: {...ids}, engines: [...engines.isEmpty ? [for (final e in run['engines'].list) '$e'] : engines], started: DateTime.now());
    state = next;
    _poll(id);
  }

  Future<void> _poll(int id) async {
    try {
      await for (final run in poll('refresh/runs/$id', first: const Duration(seconds: 1), slowest: const Duration(seconds: 15), done: (r) => r['status'] != 'queued' && r['status'] != 'running')) {
        final e = state[id];
        if (e == null) return;
        e.run = run;
        _touch();
      }
      await _finish(id);
    } on ApiError catch (err) {
      final e = state[id];
      if (e == null) return;
      e
        ..lost = true
        ..finished = true
        ..lostWhy = err.status == 404 ? '' : err.message;
      _touch();
    }
  }

  Future<void> _finish(int id) async {
    final e = state[id];
    if (e == null) return;
    e.finished = true;
    ref.invalidate(apiGet(toolsReq));
    ref.invalidate(apiGet(rankingsReq));
    ref.read(kwChangedProvider.notifier).bump();
    _touch();
    if ((e.run['done'].integer ?? 0) > 0 && e.ids.isNotEmpty) {
      try {
        final data = await ref.read(apiGet(rankingsReq).future);
        e.moves = _movesOf(data, e);
        if (e.moves!.rows.isEmpty) e.moves = null;
      } catch (_) {/* the list shows its own error */}
    }
    _touch();
    final quiet = e.status == 'done' && (e.run['failed'].integer ?? 0) == 0 && e.moves == null && e.run['stop_reason'] == null;
    if (quiet) Timer(const Duration(seconds: 8), () => close(id));
  }

  /// Up, down (Change: the same tool only) and in or out of the top 10, on the keywords this run checked.
  ({List<String> up, List<String> down, List<String> top10, List<String> left10, Set<String> rows}) _movesOf(Object? data, RunEntry e) {
    final up = <String>[], down = <String>[], top10 = <String>[], left10 = <String>[], rows = <String>{};
    final since = DateTime.now().difference(e.started).inMilliseconds + 120000;
    for (final r in data.map['rows'].list) {
      final row = KwRow(r.map);
      if (!e.ids.contains(row.keywordId)) continue;
      for (final en in e.engines) {
        final v = row.view(en), m = v.main;
        final age = m?['age_days'].number;
        if (m == null || m['status'] != 'ok' || age == null || age * 864e5 > since) continue;
        if (v.goesUp) (up..add(row.id), rows.add(row.id));
        if (v.goesDown) (down..add(row.id), rows.add(row.id));
        final s = v.top10Step;
        if (s > 0) (top10..add(row.id), rows.add(row.id));
        if (s < 0) (left10..add(row.id), rows.add(row.id));
      }
    }
    return (up: up, down: down, top10: top10, left10: left10, rows: rows);
  }

  Future<void> stop(int id) async {
    final e = state[id];
    if (e == null) return;
    e.stopping = true;
    _touch();
    try {
      await Api.instance.post('refresh/runs/$id/cancel', {});
    } catch (_) {/* the next look says how it ended */}
  }

  void close(int id) {
    if (!state.containsKey(id)) return;
    state = {...state}..remove(id);
  }

  /// Joins the runs already going (once per app start).
  bool _joined = false;
  Future<void> joinRunning() async {
    if (_joined) return;
    _joined = true;
    try {
      final Object? a = await Api.instance.get('refresh/runs');
      for (final r in a.map['runs'].list) {
        follow(r.map);
      }
    } catch (_) {/* nothing to join */}
  }
}

final kwRunsProvider = NotifierProvider<KwRuns, Map<int, RunEntry>>(KwRuns.new);

/// Bumped when keywords changed (a run ended, keywords added or removed): open detail pages and other tabs ask again.
class KwChanged extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final kwChangedProvider = NotifierProvider<KwChanged, int>(KwChanged.new);

/// "This Refresh": the rows a finished run moved, for the chip of that name.
class RunFilter extends Notifier<Set<String>> {
  @override
  Set<String> build() => const {};
  void set(Set<String> v) => state = v;
}

final kwRunFilterProvider = NotifierProvider<RunFilter, Set<String>>(RunFilter.new);

String movedWords(({List<String> up, List<String> down, List<String> top10, List<String> left10, Set<String> rows}) m) {
  final bits = <String>[
    if (m.up.isNotEmpty) trf('{n} up', {'n': Fmt.n(m.up.length)}),
    if (m.down.isNotEmpty) trf('{n} down', {'n': Fmt.n(m.down.length)}),
    if (m.top10.isNotEmpty) Words.lang == 'fr' && m.top10.length == 1 ? '1 nouveau dans le top 10' : trf('{n} new in top 10', {'n': Fmt.n(m.top10.length)}),
    if (m.left10.isNotEmpty) Words.lang == 'fr' && m.left10.length == 1 ? '1 sorti du top 10' : trf('{n} dropped out of top 10', {'n': Fmt.n(m.left10.length)}),
  ];
  return bits.join(' · ');
}

/// The runs' blocks: progress, Stop, how it ended, Show them, Refresh the failed ones, Close.
class RunTray extends ConsumerWidget {
  const RunTray({super.key, this.onShowMoved});
  final VoidCallback? onShowMoved;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runs = ref.watch(kwRunsProvider);
    if (runs.isEmpty) return const SizedBox.shrink();
    final access = ref.watch(accessProvider);
    final canStop = ['keywords', 'competitors', 'ai'].any(access.canEdit);
    final me = ref.watch(bootProvider)?.user.name;
    final c = C.of(context);
    return Column(children: [
      for (final e in runs.values)
        Panel(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
          child: Semantics(
            liveRegion: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                  !e.finished ? LucideIcons.refreshCw : (e.lost || (e.run['failed'].integer ?? 0) > 0 || e.status == 'stopped' ? LucideIcons.triangleAlert : LucideIcons.circleCheck),
                  size: 17,
                  color: !e.finished ? c.blue : (e.lost || (e.run['failed'].integer ?? 0) > 0 || e.status == 'stopped' ? c.warn : c.up),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(_title(e), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
                if (!e.finished) Text('${Fmt.n(e.done)} / ${Fmt.n(e.total)}', style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
              if (!e.finished)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: e.total == 0 ? null : e.done / e.total, minHeight: 6, backgroundColor: c.track, color: c.blue)),
                ),
              if (_message(e, me).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_message(e, me), style: TextStyle(fontSize: 12.5, color: c.text2))),
              if (e.finished) ..._failures(context, e),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 8, runSpacing: 4, children: [
                  if (!e.finished && canStop)
                    OutlinedButton(onPressed: e.stopping ? null : () => ref.read(kwRunsProvider.notifier).stop(e.run['id'].integer!), child: Text(tr(e.stopping ? 'Stopping…' : 'Stop'))),
                  if (e.finished && e.moves != null)
                    FilledButton(
                      onPressed: () {
                        ref.read(kwRunFilterProvider.notifier).set(e.moves!.rows);
                        onShowMoved?.call();
                        if (onShowMoved == null) context.go('/keywords');
                      },
                      child: Text(tr('Show them')),
                    ),
                  if (e.finished && _failedIds(e).isNotEmpty && access.canSpend())
                    OutlinedButton.icon(
                      icon: const Icon(LucideIcons.refreshCw, size: 15),
                      onPressed: () => openRefreshSheet(context, ref, ids: _failedIds(e), engines: _failedEngines(e)),
                      label: Text('${tr('Refresh')} (${Fmt.n(_failedIds(e).length)})'),
                    ),
                  if (e.finished) TextButton(onPressed: () => ref.read(kwRunsProvider.notifier).close(e.run['id'].integer!), child: Text(tr('Close'))),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }

  static String _title(RunEntry e) {
    if (e.lost) return tr('Lost track of this Refresh');
    if (!e.finished) return tr('Refreshing');
    final saved = '${Fmt.n(e.run['done'].integer ?? 0)} ${tr('saved')}${(e.run['failed'].integer ?? 0) > 0 ? ' · ${Fmt.n(e.run['failed'].number)} ${tr('failed')}' : ''}';
    if (e.moves != null) {
      return '${tr(e.status == 'done' ? 'Finished' : 'Stopped')} · ${movedWords(e.moves!)}${(e.run['failed'].integer ?? 0) > 0 ? ' · ${Fmt.n(e.run['failed'].number)} ${tr('failed')}' : ''}';
    }
    if (e.status == 'cancelled') return '${tr('Stopped')} · $saved';
    if (e.status == 'stopped') return '${tr(RegExp('No free tools left').hasMatch(e.run['stop_reason'].str ?? '') ? 'Stopped: no free tools left' : 'Stopped')} · $saved';
    return '${tr('Finished')} · $saved';
  }

  static String _message(RunEntry e, String? me) {
    if (e.lost) return e.lostWhy.isEmpty ? tr('Progress is saved. Reload to see it.') : '${tr(e.lostWhy)} ${tr('Progress is saved. Reload to see it.')}';
    if (e.finished) {
      final why = e.run['stop_reason'].str;
      if (why != null && why.isNotEmpty) return sentences(why);
      if (e.moves != null) return '${Fmt.n(e.run['done'].number)} ${tr('saved')}';
      if (e.status == 'done' && (e.run['failed'].integer ?? 0) == 0 && e.ids.isNotEmpty) return tr('Nothing moved');
      return '';
    }
    final r = e.run;
    final kws = r['keywords'].list;
    final moved = r['moved'].map;
    return [
      if (kws.length == 1) '${kws.first}',
      if (moved.isNotEmpty) '${tr(moved['from'].str ?? '')} ${tr(moved['why'].str ?? 'stopped working')}, ${tr('continuing with')} ${tr(moved['to'].str ?? '')}',
      if (r['by'] != null && r['by'] != me) r['by'] == autoBy ? tr('Automatic DuckDuckGo check') : '${tr('started by')} ${r['by']}',
    ].join(' · ');
  }

  static List<int> _failedIds(RunEntry e) => <int>{for (final f in e.run['failures'].list) ?f.map['keyword_id'].integer}.toList();
  static List<String> _failedEngines(RunEntry e) => <String>{for (final f in e.run['failures'].list) ?f.map['engine'].str}.toList();

  /// Which searches failed and why: one line per tool and error with its count, then the keywords (20 at most).
  static List<Widget> _failures(BuildContext context, RunEntry e) {
    final fails = e.run['failures'].list;
    if (fails.isEmpty) return const [];
    final c = C.of(context);
    final groups = <String, List<Map<String, Object?>>>{};
    for (final f in fails) {
      groups.putIfAbsent('${f.map['tool'] ?? ''}|${f.map['error'] ?? ''}', () => []).add(f.map);
    }
    var left = 20; // keyword rows shown, as on the web; each line's count still covers every one
    final shown = <String, List<Map<String, Object?>>>{};
    for (final g in groups.entries) {
      shown[g.key] = g.value.take(left < 0 ? 0 : left).toList();
      left -= shown[g.key]!.length;
    }
    return [
      for (final g in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            if ((g.value.first['tool'].str ?? '').isNotEmpty && hasBrandLogo(g.value.first['tool'].str!)) Padding(padding: const EdgeInsets.only(right: 6), child: BrandLogo(g.value.first['tool'].str!, size: 14)),
            Expanded(child: Text('${sentences((g.value.first['error'].str ?? '').isEmpty ? 'The search failed.' : g.value.first['error'].str!)}${g.value.length > 1 ? ' ×${Fmt.n(g.value.length)}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text, fontWeight: FontWeight.w600))),
          ]),
        ),
        if (g.value.any((f) => f['timed_out'] == true)) Text(tr('May have been charged: a Retry spends again.'), style: TextStyle(fontSize: 12, color: c.warn)),
        for (final f in shown[g.key]!)
          Padding(
            padding: const EdgeInsets.only(left: 8, top: 2),
            child: Row(children: [
              Expanded(child: Text(f['keyword'].str ?? '', style: TextStyle(fontSize: 12.5, color: c.text2))),
              if (f['engine'] != null) BrandLogo(f['engine'].str!, size: 12),
            ]),
          ),
        if (g.value.length > shown[g.key]!.length) Text('+${Fmt.n(g.value.length - shown[g.key]!.length)}', style: TextStyle(fontSize: 12, color: c.muted)),
      ],
      if ((e.run['spent'].number ?? 0) > 0) Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Only successful searches were charged.'), style: TextStyle(fontSize: 12, color: c.muted))),
    ];
  }
}

// ---- the Refresh sheet ------------------------------------------------------------------------------------------------

/// Opens Refresh for these keywords. [deeper] is Check deeper's one keyword and the tools that missed it; [aio] checks
/// AI Overviews with the tools that read them (mode "ai": Semscraper first, SerpApi the fallback).
Future<void> openRefreshSheet(
  BuildContext context,
  WidgetRef ref, {
  required List<int> ids,
  List<String>? engines,
  int depth = 10,
  String mode = 'auto',
  List<String> picked = const [],
  ({String keyword, List<String> tools})? deeper,
  bool aio = false,
}) async {
  final access = ref.read(accessProvider);
  if (!access.canSpend()) {
    toast(context, tr("You don't have access to this."));
    return;
  }
  Object? toolsData;
  try {
    toolsData = await ref.read(apiGet(toolsReq).future);
  } on ApiError catch (e) {
    if (context.mounted) toast(context, e.message);
    return;
  }
  if (!context.mounted) return;
  final rows = rowsOf(ref.read(apiGet(rankingsReq)).value ?? const {}, ref.read(siteHostProvider));
  final plan = await openSheet<_Plan>(context, title: tr(aio ? 'Check AI Overviews for all keywords' : deeper != null ? 'Check deeper' : 'Refresh keywords'), tall: true, builder: (ctx) => _RefreshForm(
        ids: {...ids}.toList(),
        engines: engines ?? ['google'],
        depth: depth,
        mode: aio ? 'ai' : mode,
        picked: picked,
        deeper: deeper,
        aio: aio,
        toolsData: toolsData,
        offered: offeredEngines(rows, [for (final t in toolsData.map['tools'].list) t.map]),
      ));
  if (plan == null || !context.mounted) return;
  // Anything that spends credits (free searches with a limit, or money) is said once more before it runs.
  final p = plan.preview;
  final spends = (p['cost'].number ?? 0) > 0 || (p['cost_eur'].number ?? 0) > 0 || p['tools'].list.any((t) => (t.map['checks'].integer ?? 0) > 0 && t.map['left'] != null);
  if (spends) {
    final ok = await confirmSpend(context, title: tr(aio ? 'Check AI Overviews' : deeper != null ? 'Check deeper' : 'Refresh keywords'), lines: plan.lines, cost: plan.cost, confirm: plan.label);
    if (!ok || !context.mounted) return;
  }
  try {
    final Object? run = await Api.instance.post('refresh/runs', {...plan.body, 'token': plan.token});
    ref.read(kwRunsProvider.notifier).follow(run.map, ids: plan.body['keyword_ids'] as List<int>, engines: plan.body['engines'] as List<String>);
    final excluded = run.map['excluded'].list;
    if (context.mounted) {
      toast(context, excluded.isEmpty
          ? tr('Refresh started')
          : '${tr('Already refreshing:')} ${excluded.take(3).map((x) => '${x.map['keyword']}${x.map['by'] != null ? ' (${x.map['by'] == autoBy ? tr('automatic check') : x.map['by']})' : ''}').join(', ')}');
    }
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
  }
}

class _Plan {
  _Plan(this.body, this.token, this.preview, this.lines, this.cost, this.label);
  final Map<String, Object?> body;
  final String token;
  final Map<String, Object?> preview;
  final List<String> lines;
  final String? cost;
  final String label;
}

class _RefreshForm extends StatefulWidget {
  const _RefreshForm({required this.ids, required this.engines, required this.depth, required this.mode, required this.picked, required this.deeper, required this.aio, required this.toolsData, required this.offered});
  final List<int> ids;
  final List<String> engines;
  final int depth;
  final String mode;
  final List<String> picked;
  final ({String keyword, List<String> tools})? deeper;
  final bool aio;
  final Object? toolsData;
  final List<(String, String)> offered;
  @override
  State<_RefreshForm> createState() => _RefreshFormState();
}

class _RefreshFormState extends State<_RefreshForm> {
  late final Set<String> _engines = {...widget.engines};
  late int _depth = widget.depth;
  late String _mode = widget.mode;
  late final Set<String> _picked = {...widget.picked};
  late bool _recent = widget.aio;
  bool _paid = false;
  int _cap = 5;
  bool _allTools = false;
  final String _token = runToken();
  Map<String, Object?>? _preview;
  String? _error;
  int _asked = 0;
  bool _loading = true;

  List<Map<String, Object?>> get _tools => [for (final t in widget.toolsData.map['tools'].list) t.map];
  Map<String, List<String>> get _order => {for (final e in widget.toolsData.map['order'].map.entries) e.key: [for (final x in e.value.list) '$x']};
  Map<String, Object?>? _tool(String name) => _tools.where((t) => t['name'] == name).firstOrNull;

  @override
  void initState() {
    super.initState();
    // A tool paid on every search, switched on in Settings and leading this Refresh: paid use starts ticked.
    bool leads(Map<String, Object?> t) => _mode == 'pick' ? _picked.contains(t['name']) : _engines.any((e) => (_order[e] ?? const []).firstOrNull == t['name']);
    _paid = _tools.any((t) => t['always_paid'] == true && t['paid_on'] == true && t['connected'] == true && t['engines'].list.any(_engines.contains) && leads(t));
    if (widget.aio) {
      final sem = _tool('Semscraper');
      _paid = sem?['connected'] == true && sem?['paid_on'] == true;
    }
    _ask();
  }

  Map<String, Object?> _body({bool confirming = false}) {
    final cap = widget.aio ? (confirming ? ((((_preview?['cap_units'].number ?? 0) * 100) + 1e-9).ceil() / 100).clamp(0.01, double.infinity) : 1000) : _cap;
    return {
      'keyword_ids': widget.ids,
      'engines': [..._engines],
      'depth': _depth,
      'mode': _mode,
      'picked': [..._picked],
      'include_recent': _recent,
      'allow_paid': _paid,
      if (_paid) 'paid_cap': cap,
    };
  }

  Future<void> _ask() async {
    final asked = ++_asked;
    if (_engines.isEmpty || (_mode == 'pick' && _picked.isEmpty)) {
      setState(() {
        _preview = null;
        _loading = false;
        _error = null;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final Object? a = await Api.instance.post('refresh/preview', _body());
      if (asked != _asked || !mounted) return;
      setState(() {
        _preview = a.map;
        _error = null;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (asked != _asked || !mounted) return;
      setState(() {
        _error = tr(e.message);
        _loading = false;
      });
    }
  }

  List<Map<String, Object?>> get _ordered {
    final order = _order[_engines.firstOrNull ?? 'google'] ?? const [];
    int place(Map<String, Object?> t) {
      final at = order.indexOf('${t['name']}');
      return at < 0 ? 99 : at;
    }

    return [..._tools]..sort((a, b) => place(a) - place(b));
  }

  String _credit(Map<String, Object?> t) {
    if (t['always_paid'] == true) return '${tr('Paid on every search')} · ${tr('${t['price'] ?? ''}')}${t['paid_on'] == true ? '' : ' · ${tr('paid use off')}'}';
    if (t['left'] == null) return tr('No credits needed');
    return '${Fmt.n(t['left'].number)}/${Fmt.n(t['of'].number)} ${tr('left')} · ${tr(t['refills'] == 'one-time' ? 'Never refills' : 'Refills monthly')}${t['price'] != null ? ' · ${tr('then')} ${tr('${t['price']}')}' : ''}';
  }

  static String _money(num n) => NumberFormat.simpleCurrency(locale: Words.lang == 'fr' ? 'fr_FR' : 'en_US', name: 'USD').format(n);
  static String _euro(num n, {bool tiny = false}) => NumberFormat.currency(locale: Words.lang == 'fr' ? 'fr_FR' : 'en_IE', symbol: '€', decimalDigits: tiny && n < 0.01 ? 4 : 2).format(n);
  static String _aboutEuro(num n) => n > 0 && n < 0.005 ? trf('less than {money}', {'money': _euro(0.01)}) : trf('about {money}', {'money': _euro(n)});
  static String _plural(num n, String one, String many, [Map<String, Object?> v = const {}]) => trf(n == 1 ? one : many, {'n': Fmt.n(n), ...v});

  String _moneyBoth(Map<String, Object?> a) => [
        if ((a['cost'].number ?? 0) > 0) _money(a['cost'].number!),
        if ((a['cost_eur'].number ?? 0) > 0) _euro(a['cost_eur'].number!, tiny: true),
      ].join(' + ');

  /// One plain line per tool: what it spends from its free searches, what is paid.
  List<String> _costParts(Map<String, Object?> a) => [
        for (final p in a['tools'].list.map((x) => x.map).where((p) => (p['checks'].integer ?? 0) > 0)) ...[
          if (p['left'] == null) _plural(p['checks'].number!, '{n} {tool} search, no credits needed', '{n} {tool} searches, no credits needed', {'tool': tr('${p['name']}')}),
          if (p['left'] != null && (p['credits'].integer ?? 0) > 0) _plural(p['credits'].number!, 'Uses {n} of your {left} free {tool} search', 'Uses {n} of your {left} free {tool} searches', {'tool': tr('${p['name']}'), 'left': Fmt.n(p['left'].number)}),
          if ((p['paid_credits'].integer ?? 0) > 0) _plural(p['paid_credits'].number!, '{n} paid {tool} search', '{n} paid {tool} searches', {'tool': tr('${p['name']}')}),
        ],
      ];

  String _confirmWords(Map<String, Object?> a) {
    final used = a['tools'].list.map((x) => x.map).where((p) => (p['checks'].integer ?? 0) > 0).toList();
    final n = used.fold<num>(0, (s, p) => s + (p['left'] == null ? p['checks'].number! : ((p['credits'].number ?? 0) + (p['paid_credits'].number ?? 0) == 0 ? p['checks'].number! : (p['credits'].number ?? 0) + (p['paid_credits'].number ?? 0))));
    final label = widget.deeper != null || widget.aio
        ? (used.length == 1 ? _plural(n, 'Check with {tool} · {n} search', 'Check with {tool} · {n} searches', {'tool': tr('${used.first['name']}')}) : _plural(n, 'Check · {n} search', 'Check · {n} searches'))
        : _plural(n, 'Refresh · {n} search', 'Refresh · {n} searches');
    if (widget.aio && (a['cost_eur'].number ?? 0) > 0) return '$label · ${_aboutEuro(a['cost_eur'].number!)}';
    return (a['cost'].number ?? 0) > 0 || (a['cost_eur'].number ?? 0) > 0 ? trf('{label} · up to {money}', {'label': label, 'money': _moneyBoth(a)}) : label;
  }

  void _go() {
    final a = _preview!;
    final parts = _costParts(a);
    final money = (a['cost'].number ?? 0) > 0 || (a['cost_eur'].number ?? 0) > 0;
    Navigator.pop(
      context,
      _Plan(
        _body(confirming: true),
        _token,
        a,
        [
          widget.deeper != null ? widget.deeper!.keyword : _plural(widget.ids.length, '{n} keyword', '{n} keywords'),
          ...parts,
          if (a['runs_out_after'] != null) '${tr('Runs out after')} ${_plural(a['runs_out_after'].number!, '{n} check', '{n} checks')}.',
        ],
        money ? trf('Up to {money}.', {'money': _moneyBoth(a)}) : null,
        _confirmWords(a),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final a = _preview;
    final only = widget.deeper != null && !_allTools ? widget.deeper!.tools.toSet() : null;
    final anyPaid = _tools.any((t) => t['paid_on'] == true && t['connected'] == true);
    final euroTool = _tools.any((t) => t['paid_on'] == true && t['connected'] == true && t['currency'] == 'EUR');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.aio) ..._aioLines(context, a) else ...[
        if (widget.deeper != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(children: [BrandLogo(_engines.first, size: 16), const SizedBox(width: 8), Expanded(child: Text(widget.deeper!.keyword, style: const TextStyle(fontWeight: FontWeight.w700)))]),
          )
        else ...[
          Text(_plural(widget.ids.length, '{n} keyword', '{n} keywords'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          Text(tr('Engines'), style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final e in widget.offered)
              FilterChip(
                avatar: BrandLogo(e.$1, size: 16),
                label: Text(e.$2),
                selected: _engines.contains(e.$1),
                showCheckmark: false,
                onSelected: (v) {
                  setState(() => v ? _engines.add(e.$1) : _engines.remove(e.$1));
                  _ask();
                },
              ),
          ]),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: _depth,
          decoration: InputDecoration(labelText: tr('Depth')),
          items: [for (final d in const [10, 20, 30, 50]) DropdownMenuItem(value: d, child: Text('${tr('Top')} $d'))],
          onChanged: (v) {
            setState(() => _depth = v ?? 10);
            _ask();
          },
        ),
        const SizedBox(height: 12),
        if (widget.deeper != null)
          Row(children: [
            Expanded(child: Text(tr(only != null ? 'Tools that missed it' : 'Tools'), style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600))),
            if (only != null) TextButton(onPressed: () => setState(() => _allTools = true), child: Text(tr('All tools'))),
          ])
        else
          Seg<String>(
            padding: EdgeInsets.zero,
            items: [('auto', tr('Automatic: free first')), ('pick', tr('Choose tools'))],
            value: _mode,
            onChanged: (v) {
              setState(() => _mode = v);
              _ask();
            },
          ),
        const SizedBox(height: 6),
        for (final t in _ordered.where((t) => only == null || only.contains(t['name']))) _toolRow(context, t, a),
        if (anyPaid) ...[
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            value: _paid,
            title: Text(tr('Use paid credits after free ones'), style: const TextStyle(fontSize: 14)),
            onChanged: (v) {
              setState(() => _paid = v == true);
              _ask();
            },
          ),
          if (_paid)
            TextFormField(
              initialValue: '$_cap',
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: '${tr('Limit to')} \$'),
              onChanged: (v) {
                _cap = int.tryParse(v) ?? 5;
                _ask();
              },
            ),
          if (euroTool) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('Euro prices count at \$1.20 per €1 toward this limit.'), style: TextStyle(fontSize: 12, color: c.muted))),
        ],
        ..._notes(context, a),
      ],
      if (_error != null) NoteLine(_error!, warn: true),
      const SizedBox(height: 14),
      FilledButton(
        onPressed: _loading || a == null || (a['checks'].integer ?? 0) == 0 ? null : _go,
        child: _loading ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.onInk)) : Text(a != null && (a['checks'].integer ?? 0) > 0 ? _confirmWords(a) : tr(widget.aio ? 'Check AI Overviews' : widget.deeper != null ? 'Check deeper' : 'Refresh'), textAlign: TextAlign.center),
      ),
      if (a != null && (a['checks'].integer ?? 0) > 0 && _footWords(a).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_footWords(a), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: c.muted))),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
    ]);
  }

  String _footWords(Map<String, Object?> a) {
    final used = a['tools'].list.map((x) => x.map).where((p) => (p['checks'].integer ?? 0) > 0).toList();
    if (widget.aio) return (a['cost_eur'].number ?? 0) == 0 && (a['cost'].number ?? 0) == 0 ? tr('No charge.') : '';
    return used.isNotEmpty && used.every((p) => p['left'] == null && (p['paid_credits'].integer ?? 0) == 0) ? tr('Free tools only') : '';
  }

  Widget _toolRow(BuildContext context, Map<String, Object?> t, Map<String, Object?>? a) {
    final c = C.of(context);
    final name = '${t['name']}';
    final planned = a?['tools'].list.map((x) => x.map).where((x) => x['name'] == name).firstOrNull;
    final fits = _engines.any((e) => t['engines'].list.contains(e));
    final usable = t['connected'] == true && fits, pick = _mode == 'pick';
    final rest = a?['blocked'].list.map((x) => x.map).where((b) => b['name'] == name).firstOrNull;
    final checks = planned?['checks'].integer ?? 0;
    final words = t['connected'] != true
        ? (t['manual_only'] == true ? '' : tr('Not connected'))
        : !fits
            ? tr('Not for these engines')
            : !pick && t['manual_only'] == true
                ? tr('Only if picked')
                : rest != null && !pick
                    ? tr('Skipped: bot check')
                    : checks > 0
                        ? '${Fmt.n(checks)} ${tr(checks == 1 ? 'check' : 'checks')}${(planned?['paid_credits'].integer ?? 0) > 0 ? ' · ${Fmt.n(planned!['paid_credits'].number)} ${tr('paid')}' : ''}'
                        : '';
    final off = !usable || (!pick && t['manual_only'] == true);
    return Opacity(
      opacity: off ? .55 : 1,
      child: CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: _picked.contains(name),
        onChanged: !pick || !usable
            ? null
            : (v) {
                setState(() => v == true ? _picked.add(name) : _picked.remove(name));
                _ask();
              },
        secondary: Text(words, style: TextStyle(fontSize: 12, color: rest != null ? c.warn : c.text2, fontWeight: FontWeight.w600)),
        title: Row(children: [
          if (hasBrandLogo(name)) Padding(padding: const EdgeInsets.only(right: 8), child: BrandLogo(name, size: 18)),
          Flexible(child: Text(tr(name), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        ]),
        subtitle: Text(_credit(t), style: TextStyle(fontSize: 12, color: c.text2)),
      ),
    );
  }

  List<Widget> _notes(BuildContext context, Map<String, Object?>? a) {
    if (_engines.isEmpty) return [NoteLine(tr('Pick an engine.'))];
    if (_mode == 'pick' && _picked.isEmpty) return [NoteLine(tr('Pick a tool.'))];
    if (a == null) return const [];
    final c = C.of(context);
    final parts = _costParts(a);
    final end = (a['cost'].number ?? 0) > 0 || (a['cost_eur'].number ?? 0) > 0 ? trf('Up to {money}.', {'money': _moneyBoth(a)}) : tr('No charge.');
    final recent = a['recent'].list;
    final running = a['running'].list;
    return [
      Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text((a['checks'].integer ?? 0) > 0 ? '${parts.join(' · ')}${parts.isNotEmpty ? '. ' : ''}$end' : tr('Nothing to check.'), style: TextStyle(fontSize: 13, color: c.text, fontWeight: FontWeight.w500)),
      ),
      if (a['no_tools_for'].list.isNotEmpty) NoteLine('${tr('No tool can search')} ${a['no_tools_for'].list.map((e) => engineName('$e')).join(', ')}. ${tr('It will be skipped.')} ${tr('Connect one in Settings.')}', warn: true),
      if (_mode == 'pick')
        for (final b in a['blocked'].list.map((x) => x.map).where((b) => _picked.contains(b['name'])))
          NoteLine('${tr('${b['name']}')} ${tr('hit a bot check')} ${Fmt.ago(b['at'].str)}, ${tr('so it will probably stop at once.')}', warn: true),
      if (a['runs_out_after'] != null) NoteLine('${tr('Runs out after')} ${_plural(a['runs_out_after'].number!, '{n} check', '{n} checks')}.', warn: true),
      if (running.isNotEmpty)
        NoteLine('${tr('Already refreshing:')} ${running.take(5).map((x) => '${x.map['keyword']}${x.map['by'] != null ? ' (${x.map['by'] == autoBy ? tr('automatic check') : '${tr('by')} ${x.map['by']}'})' : ''}').join(', ')}${running.length > 5 ? ' +${running.length - 5}' : ''}'),
      if (recent.isNotEmpty || _recent) ...[
        if (recent.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('${tr('Checked within')} ${Fmt.n(a['just_checked_hours'].number)} ${tr('h, left out:')} ${recent.take(5).map((x) => x.map['keyword']).join(', ')}${recent.length > 5 ? ' +${recent.length - 5}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2)),
          ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _recent,
          title: Text(tr('Refresh them too'), style: const TextStyle(fontSize: 14)),
          onChanged: (v) {
            setState(() => _recent = v == true);
            _ask();
          },
        ),
      ],
      if (_mode == 'pick' && _picked.contains('Browser on this Mac')) NoteLine(tr('Uses a real browser on this Mac; stops at the first captcha.')),
    ];
  }

  /// Check AI Overviews: which tool, how many keywords, the price in euros and the free searches left.
  List<Widget> _aioLines(BuildContext context, Map<String, Object?>? a) {
    final c = C.of(context);
    final none = !_tools.any((t) => t['gives_ai'] == true && t['engines'].list.contains('google') && t['connected'] == true);
    final lines = <Widget>[
      Text(_plural(widget.ids.length, '{n} keyword has no AI Overview check yet.', '{n} keywords have no AI Overview check yet.'), style: const TextStyle(fontWeight: FontWeight.w700)),
      if (none) NoteLine(tr('Connect a tool that reads AI Overviews in Settings first.'), warn: true),
    ];
    if (none || a == null) return lines;
    final used = a['tools'].list.map((x) => x.map).where((p) => (p['checks'].integer ?? 0) > 0).toList();
    final main = used.firstOrNull;
    final sem = _tool('Semscraper');
    TextStyle s = TextStyle(fontSize: 13, color: c.text2);
    if (main == null) {
      lines.add(Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Nothing to check.'), style: s)));
    } else {
      lines.add(Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          main['always_paid'] == true
              ? _plural(main['checks'].number!, '{tool} checks {n} keyword: {money}.', '{tool} checks {n} keywords: {money}.', {'tool': tr('${main['name']}'), 'money': _aboutEuro(a['cost_eur'].number ?? 0)})
              : _plural(main['checks'].number!, '{tool} checks {n} keyword, free: uses {c} of your {left} free searches.', '{tool} checks {n} keywords, free: uses {c} of your {left} free searches.', {'tool': tr('${main['name']}'), 'c': Fmt.n(main['credits'].number), 'left': Fmt.n(main['left'].number ?? 0)}),
          style: TextStyle(fontSize: 13.5, color: c.text, fontWeight: FontWeight.w500),
        ),
      ));
      if (main['always_paid'] == true && main['free_serps_left'] != null) {
        lines.add(Padding(padding: const EdgeInsets.only(top: 6), child: Text(trf("About {n} of the first {of} free Semscraper searches left, by the app's count. Free ones cost nothing.", {'n': Fmt.n(main['free_serps_left'].number), 'of': Fmt.n(main['free_serps_of'].number ?? 1000)}), style: s)));
      }
      if (used.length > 1) lines.add(Padding(padding: const EdgeInsets.only(top: 6), child: Text(_plural(used[1]['checks'].number!, '{tool} checks the last {n}.', '{tool} checks the last {n}.', {'tool': tr('${used[1]['name']}')}), style: s)));
      if (main['always_paid'] != true && sem != null) {
        if (sem['connected'] != true) {
          lines.add(NoteLine(tr('Semscraper reads AI Overviews for €0.30 per 1,000. Paste its key in Settings to use it first.')));
        } else if (a['paid_off'].list.contains('Semscraper')) {
          lines.add(NoteLine(tr("Semscraper's paid use is off, so SerpApi checks them for free.")));
        } else if (a['blocked'].list.any((b) => b.map['name'] == 'Semscraper')) {
          lines.add(NoteLine(tr('Semscraper is resting after a block, so SerpApi checks them.'), warn: true));
        }
      }
      if (main['always_paid'] == true && _tool('SerpApi')?['connected'] == true) lines.add(NoteLine(tr('If Semscraper fails, SerpApi takes over, on its free searches.')));
    }
    if (a['runs_out_after'] != null) lines.add(NoteLine('${tr('Runs out after')} ${Fmt.n(a['runs_out_after'].number)} ${tr(a['runs_out_after'] == 1 ? 'check' : 'checks')}.', warn: true));
    return lines;
  }
}
