import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/screen.dart';
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'ai_brand.dart';
import 'ai_common.dart';
import 'ai_data.dart';
import 'ai_tabs.dart';

/// AI search: do AI assistants send me leads, and do AI answers cite me? The web's order (ai-search-view.js laid out by
/// ocean-ai-work.js): the answer, four number cards, AI visits per week with the assistants, next actions, you vs them,
/// one card of tabs (What AI says first), then Google's AI Overviews.
class AiSearchScreen extends ConsumerStatefulWidget {
  const AiSearchScreen({super.key});
  @override
  ConsumerState<AiSearchScreen> createState() => _AiSearchScreenState();
}

class _AiSearchScreenState extends ConsumerState<AiSearchScreen> {
  final tabsKey = GlobalKey();
  final scroll = ScrollController();
  String tab = 'brand';
  String? type; // Landing pages filtered to one page type
  String chart = 'ga4';
  bool reading = false;
  bool checking = false;

  void openTab(String id, {String? pageType}) {
    setState(() {
      tab = id;
      type = pageType;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = tabsKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), alignment: 0);
    });
  }

  void update(VoidCallback f) => setState(f);

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  /// Refresh data: reads the site's sources now (POST sites/{id}/collect), then follows the jobs until they end.
  Future<void> refreshData({List<String>? sources}) async {
    final boot = ref.read(bootProvider);
    final site = ref.read(siteProvider);
    final ids = site == null ? [for (final s in boot?.sites ?? const []) s.id] : [site];
    if (ids.isEmpty) return;
    setState(() => reading = true);
    try {
      final jobs = <int>[];
      var started = 0;
      for (final id in ids) {
        final a = asMap(await Api.instance.post('sites/$id/collect', sources == null ? {} : {'sources': sources}));
        started += a['started'].list.length;
        for (final j in a['jobs'].list) {
          final jid = j.map['id'].integer;
          if (jid != null) jobs.add(jid);
        }
      }
      if (mounted) toast(context, tr(started > 0 || jobs.isNotEmpty ? 'Reading the latest data…' : "Nothing to read: connect a data source, or it's already running."));
      if (jobs.isNotEmpty) {
        await for (final _ in poll('collect-jobs', query: {'ids': jobs.join(',')}, done: (a) => asMap(a)['jobs'].list.every((j) => const ['done', 'dead', 'waiting'].contains(j.map['status'])))) {}
      }
      forgetAll(ref);
      if (mounted) toast(context, tr('Up to date'));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => reading = false);
    }
  }

  /// Check AI Overviews now: the price first (refresh/preview), the run only on the person's yes, then followed to the end.
  Future<void> checkAio(Map<String, Object?> d) async {
    final o = d['ai_overviews'].map;
    final ids = o['keyword_ids'].list;
    if (ids.isEmpty) return;
    final body = {'keyword_ids': ids, 'engines': ['google'], 'depth': 10, 'mode': 'auto', 'picked': <String>[], 'include_recent': false};
    setState(() => checking = true);
    try {
      final p = asMap(await Api.instance.post('refresh/preview', body));
      if (!mounted) return;
      final checks = p['checks'].number ?? 0;
      if (checks == 0) {
        toast(context, trf('All checked in the last {h} hours', {'h': p['just_checked_hours']}));
        return;
      }
      final tools = p['tools'].list.map((e) => e.map).toList();
      final tool = tools.firstWhere((x) => (x['credits'].number ?? 0) > 0, orElse: () => tools.isEmpty ? <String, Object?>{} : tools.first);
      final left = tool['left'].number;
      final ok = await confirmSpend(context,
          title: tr('Check AI Overviews'),
          lines: [trf('This checks {k} on Google with {tool} and uses {c}.', {'k': plural(checks, '{n} keyword', '{n} keywords'), 'tool': tool['name'] ?? '', 'c': plural(p['credits'].number, '{n} credit', '{n} credits')})],
          cost: left == null ? trf('Check now · {n}', {'n': plural(checks, '{n} check', '{n} checks')}) : trf('Check now · uses {c} of {l} left', {'c': Fmt.n(p['credits'].number), 'l': Fmt.n(left)}),
          confirm: 'Check now');
      if (!ok || !mounted) return;
      final run = asMap(await Api.instance.post('refresh/runs', {...body, 'token': 'ai-${DateTime.now().millisecondsSinceEpoch}-${math.Random().nextInt(1 << 30)}'}));
      if (mounted) toast(context, trf('Checking {k} for AI Overviews. Updates when done.', {'k': plural(run['total'].number ?? 0, '{n} keyword', '{n} keywords')}));
      await for (final _ in poll('refresh/runs/${run['id']}', done: (r) => r['status'] != 'queued' && r['status'] != 'running', first: const Duration(seconds: 3), slowest: const Duration(seconds: 3), most: const Duration(minutes: 10))) {}
      forgetAll(ref);
      if (mounted) toast(context, tr('AI Overviews checked.'));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final req = aiReq(ref);
    final p = ref.watch(periodProvider);
    final w = p.window(ref.watch(lastDayProvider));
    final access = ref.watch(accessProvider);
    return MainScreen(
      title: tr('AI search'),
      sub: '${Fmt.range(w.from, w.to)} · ${w.compareLabel}',
      controller: scroll,
      onRefresh: () => reload(ref, req),
      actions: [
        if (access.canEdit('ai'))
          IconButton(
            tooltip: tr(reading ? 'Reading the latest data…' : 'Refresh data'),
            onPressed: reading ? null : () => refreshData(),
            icon: reading ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.refreshCw, size: 20),
          ),
      ],
      children: [
        Loaded(req, blocks: 5, data: (raw) {
          final d = raw.map;
          if (d['state'] == 'no_sites') return Empty(tr('No site yet'), detail: tr('Add a site to see its data.'), icon: LucideIcons.globe);
          return _Body(d: d, s: this);
        }),
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final second = secondLine(d);
    final (word, tone) = headSources(d);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // The answer.
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(answerLine(d), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600, height: 1.35, letterSpacing: -.2)),
          if (second != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(second, style: TextStyle(color: c.text2, fontSize: 14, height: 1.4))),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(99),
                onTap: () => _showSources(context, ref, d, s),
                child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 36), child: Center(widthFactor: 1, child: StatusPill('$word ›', tone: tone))),
              ),
            ),
            TextButton.icon(
              onPressed: () => s.openTab('brand'),
              icon: const Icon(LucideIcons.sparkles, size: 16),
              label: Text('${tr('What AI says about you')} ›'),
            ),
          ]),
          if (d['hid_rows'] == true)
            NoteLine(tr('Google Analytics hid some rows with few visits, so small numbers may be missing.'), padding: const EdgeInsets.only(top: 6)),
        ]),
      ),
      _Kpis(d: d),
      _Weeks(d: d, s: s),
      _Actions(d: d),
      _VsCard(d: d, s: s),
      KeyedSubtree(key: s.tabsKey, child: _TabsCard(d: d, s: s)),
      _AioLine(d: d, s: s),
    ]);
  }
}

// ---- four number cards ------------------------------------------------------------------------------------------------

class _Kpis extends StatelessWidget {
  const _Kpis({required this.d});
  final Map<String, Object?> d;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ga4 = stateOf(d, 'ga4');
    final wait = notReady(ga4);
    final off = notOn.contains(ga4['state']) || wait;
    final offWords = tr(wait ? 'Waiting for data' : 'Google Analytics not connected');
    final from = '${d['period'].map['from'] ?? ''}';
    final weeks = pairWeeks(d['weekly'].list, from);
    final before = d['before'].number;
    final visits = KpiTile(
      label: tr('AI visits'),
      value: off ? '—' : Fmt.n(d['sessions'].number),
      change: off || d['change'].number == null ? null : DeltaPill(d['change'].number),
      sub: Text(off ? offWords : before != null ? '${tr('was')} ${Fmt.n(before)}' : tr('No earlier period')),
      foot: !off && weeks.length > 1 ? MiniArea(now: [for (final w in weeks) w.now], was: [for (final w in weeks) w.was], height: 28) : null,
    );
    final ke = d['key_events_set_up'] == true;
    final bl = d['before_leads'].number;
    final leads = KpiTile(
      label: tr(leadWord('Leads', d)),
      value: off ? '—' : ke ? Fmt.n(d['leads'].number) : tr('Not set up'),
      word: !off && !ke,
      change: !off && ke && bl != null ? Change((d['leads'].number ?? 0) - bl) : null,
      sub: off ? null : Text(!ke ? tr('Mark forms as GA4 key events') : bl != null ? '${tr('was')} ${Fmt.n(bl)}' : ''),
    );
    final r = d['rate'].map, o = d['organic'].map;
    final rateOff = off || !ke;
    final rv = r['value'].number, ov = o['value'].number;
    final top = math.max(rv ?? 0, ov ?? 0) == 0 ? 1 : math.max(rv ?? 0, ov ?? 0);
    final rate = KpiTile(
      label: tr(leadWord('Lead rate', d)),
      value: rateOff || rv == null ? '—' : pctOf(rv),
      sub: rateOff ? null : rv == null ? Text(trf('needs {need} AI visits, {n} so far', {'need': Fmt.n(r['needs'].number), 'n': Fmt.n(r['visits'].number)})) : null,
      foot: rateOff
          ? null
          : rv == null
              ? ShareBar(((r['visits'].number ?? 0) / (r['needs'].number ?? 30) * 100).clamp(0, 100))
              : Column(children: [
                  _Prog(label: tr('AI'), value: pctOf(rv), share: rv / top * 100, color: c.blue),
                  if (ov != null) _Prog(label: tr('organic search'), value: pctOf(ov), share: ov / top * 100, color: c.prev),
                ]),
    );
    final cp = d['copilot'].map;
    final sites = cp['sites'].list;
    final one = sites.length == 1 ? sites.first.map : null;
    final cited = cp['citations'].number;
    final cb = one.map['before'].map['citations'].number;
    final share = cp['share'].number;
    final cite = KpiTile(
      label: tr('Copilot citations'),
      value: cited == null ? '—' : Fmt.n(cited),
      change: cited != null && cb != null ? Change(cited - cb) : null,
      sub: cited == null
          ? Text(tr('Upload a Clarity AI download'), style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600))
          : Text([if (share != null) '${tr('share')} ${shareOf(share)}', if (one != null) '${shortDayOf(one['period_start'])} – ${shortDayOf(one['period_end'])}'].join(' · ')),
      foot: cited != null && share != null ? ShareBar(share) : null,
      onTap: cited == null ? () => context.push('/settings/connection/clarity') : null,
    );
    return TileGrid([visits, leads, rate, cite]);
  }
}

class _Prog extends StatelessWidget {
  const _Prog({required this.label, required this.value, required this.share, required this.color});
  final String label, value;
  final num share;
  final Color color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 12, color: C.of(context).text2))),
            Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 3),
          ShareBar(share, color: color, height: 5),
        ]),
      );
}

// ---- AI visits per week ------------------------------------------------------------------------------------------------

class _Weeks extends StatelessWidget {
  const _Weeks({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ga4 = stateOf(d, 'ga4'), live = stateOf(d, 'clarity_live');
    final liveOn = !notOn.contains(live['state']);
    final pick = s.chart == 'clarity' && liveOn ? 'clarity' : 'ga4';
    final from = '${d['period'].map['from'] ?? ''}';
    final g = pairWeeks(d['weekly'].list, from);
    final cw = pairWeeks(d['clarity_weekly'].list, from);
    final so = d['second_opinion'].map;
    final info = !liveOn || d['second_opinion'] == null
        ? null
        : so['days'].number == 0 || so['days'] == null
            ? ['No Clarity live reads on these days yet to compare.']
            : [
                trf('Second opinion: Clarity live saw {c} on the {n} read; Google Analytics saw {g}.', {
                  'c': plural(so['clarity'].number, '{n} AI visit', '{n} AI visits'),
                  'n': so['days'].number == 1 ? tr('day') : trf('{n} days', {'n': so['days']}),
                  'g': Fmt.n(so['ga4'].number),
                }),
                "Same days for both. They count differently, so they're never added.",
              ];
    Widget body;
    if (pick == 'ga4') {
      if (notOn.contains(ga4['state'])) {
        body = Empty(tr('Connect Google Analytics to see AI visits.'), icon: LucideIcons.chartColumn, action: tr('Connect'), onAction: () => context.push('/settings/connection/google'));
      } else if (notReady(ga4)) {
        body = Empty('${tr('Connected. Waiting for data')}.', detail: tr('Arrives after the next run. Refresh data starts one now.'), icon: LucideIcons.hourglass, action: tr('Refresh data'), onAction: s.reading ? null : () => s.refreshData());
      } else if (!d['weekly'].list.any((w) => (w.map['sessions'].number ?? 0) > 0) || g.length < 2) {
        body = Empty(tr('No AI visits in these weeks.'), icon: LucideIcons.chartColumn);
      } else {
        final marks = d['key_events_set_up'] == true && g.any((x) => x.mark > 0);
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Big(total: d['sessions'].number, change: d['change'].number, was: d['before'].number),
          Columns(values: [for (final x in g) x.now ?? 0], second: [for (final x in g) x.was ?? 0], secondColor: c.prev, labels: [for (final x in g) Fmt.dayShort(x.start)], height: 170),
          _Legend(extra: marks ? trf('Weeks with a lead: {n}', {'n': g.where((x) => x.mark > 0).length}) : null),
        ]);
      }
    } else {
      final read = d['clarity_weekly'].list.fold<int>(0, (n, w) => n + (w.map['days'].integer ?? 0));
      if (live['state'] == 'not_connected') {
        body = Empty(tr('Connect Clarity for its own AI visit count.'), action: tr('Connect'), onAction: () => context.push('/settings/connection/clarity'));
      } else if (read == 0) {
        body = Empty(tr('Clarity not read these weeks yet.'), icon: LucideIcons.hourglass);
      } else if (!d['clarity_weekly'].list.any((w) => (w.map['sessions'].number ?? 0) > 0) || cw.length < 2) {
        body = Empty(trf('Clarity read {n}: no AI visits.', {'n': plural(read, '{n} day', '{n} days')}));
      } else {
        final sum = cw.fold<num>(0, (n, x) => n + (x.now ?? 0)), was = cw.fold<num>(0, (n, x) => n + (x.was ?? 0));
        final anyWas = cw.any((x) => x.was != null);
        body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _Big(total: sum, change: anyWas && was > 0 ? (sum - was) / was * 100 : null, was: anyWas ? was : null),
          Columns(values: [for (final x in cw) x.now ?? 0], second: [for (final x in cw) x.was ?? 0], secondColor: c.prev, labels: [for (final x in cw) Fmt.dayShort(x.start)], height: 170),
          const _Legend(),
          NoteLine(trf('Weeks count only the days read: {n} so far.', {'n': read}), padding: const EdgeInsets.only(top: 6)),
        ]);
      }
    }
    final src = d['sources'].list.map((e) => e.map).where((x) => (x['sessions'].number ?? 0) > 0).toList();
    return Panel(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SubHead(tr('AI visits per week'), padding: const EdgeInsets.fromLTRB(14, 6, 4, 0), trailing: info == null ? null : InfoButton(info)),
        if (liveOn)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [ButtonSegment(value: 'ga4', label: Text(tr('Google Analytics'))), ButtonSegment(value: 'clarity', label: Text(tr('Clarity live')))],
              selected: {pick},
              onSelectionChanged: (v) => s.update(() => s.chart = v.first),
            ),
          ),
        Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 0), child: body),
        if (!liveOn)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
            child: Row(children: [
              Expanded(child: Text('${tr('Clarity live')}: ${tr(live['state'] == 'not_used' ? 'not used' : 'not connected')}', style: TextStyle(color: c.text2, fontSize: 13))),
              if (live['state'] == 'not_connected') TextButton(onPressed: () => context.push('/settings/connection/clarity'), child: Text(tr('Connect'))),
            ]),
          ),
        const Divider(height: 20),
        SubHead(tr('Which assistants'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 2)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: src.isEmpty
              ? Text(tr(notOn.contains(ga4['state']) ? 'Connect Google Analytics to see which assistants send visits.' : 'No AI visits in this period.'), style: TextStyle(color: c.text2, fontSize: 13))
              : BarRows(rows: [for (final x in src.take(6)) BarRow('${x['source']}', x['sessions'].number ?? 0, leading: DomainLogo('${x['source']}', size: 16))]),
        ),
        if (src.length > 6) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6), child: TextButton(onPressed: () => s.openTab('assistants'), child: Text('${trf('All {n}', {'n': src.length})} ›')))),
      ]),
    );
  }
}

class _Big extends StatelessWidget {
  const _Big({required this.total, this.change, this.was});
  final num? total, change, was;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(Fmt.n(total), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.8, fontFeatures: [FontFeature.tabularFigures()])),
          if (change != null) DeltaPill(change),
          if (was != null) Text('${tr('vs')} ${Fmt.n(was)}', style: TextStyle(color: C.of(context).text2, fontSize: 13)),
        ]),
      );
}

class _Legend extends StatelessWidget {
  const _Legend({this.extra});
  final String? extra;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget k(Color col, String w) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 5),
          Text(w, style: TextStyle(fontSize: 12, color: c.text2)),
        ]);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 14, runSpacing: 4, children: [
        k(c.blue, tr('This period')),
        k(c.prev, tr('Period before')),
        if (extra != null) Text(extra!, style: TextStyle(fontSize: 12, color: c.text2)),
      ]),
    );
  }
}

// ---- next actions ------------------------------------------------------------------------------------------------------

/// The words of one next action, and what its Task carries (the web's actionText and taskFind).
({String title, String detail, IconData icon, Tone tone}) actionText(Map<String, Object?> a) {
  switch (a['kind']) {
    case 'cta':
      return (title: trf('{p}: {n} AI visits, no lead', {'p': a['path'], 'n': Fmt.n(a['visits'].number)}), detail: tr('Add a call to action high on the page.'), icon: LucideIcons.triangleAlert, tone: Tone.warn);
    case 'faq':
      final q = Words.lang == 'fr' ? '« ${a['query']} »' : '“${a['query']}”';
      final page = a['page'].map;
      return (
        title: trf("{q}: {s} share of Copilot's answers", {'q': q, 's': shareOf(a['share'].number)}),
        detail: page.isNotEmpty ? trf('Add an FAQ that answers it to {p}.', {'p': page['path']}) : tr('No page of yours ranks for it yet. Write one.'),
        icon: LucideIcons.info,
        tone: Tone.sec,
      );
    case 'compare':
      final rival = a['rivals'].list.isEmpty ? '' : '${a['rivals'].list.first}';
      return (title: trf("{r} is cited in AI Overview for “{k}”, you aren't.", {'r': rival, 'k': a['keyword']}), detail: tr("See what their page says that yours doesn't."), icon: LucideIcons.info, tone: Tone.sec);
    default:
      return (title: trf('Copilot cites {p} {n} but sends no visit', {'p': a['path'], 'n': plural(a['citations'].number, '{n} time', '{n} times')}), detail: tr('Give a reason to click: figures, a tool or a checklist.'), icon: LucideIcons.info, tone: Tone.sec);
  }
}

Future<void> actionTask(BuildContext context, WidgetRef ref, Map<String, Object?> a) {
  final w = actionText(a);
  final kind = a['kind'];
  final facts = kind == 'cta'
      ? ['${Fmt.n(a['visits'].number)} ${tr('AI visits')}', 'Google Analytics']
      : kind == 'faq'
          ? ['${tr('Share of authority')} ${shareOf(a['share'].number)}', 'Clarity']
          : kind == 'compare'
              ? [a['rivals'].list.join(', '), 'AI Overview']
              : ['${Fmt.n(a['citations'].number)} ${tr('citations')}', 'Clarity'];
  final page = a['path'] ?? a['page'].map['path'];
  final kw = a['keyword'] ?? a['query'];
  return showNewTask(context, ref,
      title: w.title,
      siteId: siteIdOfHost(ref, a['host']) ?? ref.read(siteProvider),
      description: w.detail,
      about: TaskAbout(
        pages: [if (page != null) '$page'],
        keywords: [if (kw != null) '$kw'],
        main: page != null ? 'page' : kw != null ? 'keyword' : 'general',
        source: {'type': 'search', 'label': w.title, 'host': a['host'], 'facts': facts, 'link': '#ai', 'key': a['key']},
      ));
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.d});
  final Map<String, Object?> d;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final list = d['next_actions'].list.map((e) => e.map).take(3).toList();
    final count = d['next_action_count'].number ?? list.length;
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Next actions'), trailing: count > list.length ? Padding(padding: const EdgeInsets.only(right: 10), child: Text(trf('{n} of {m}', {'n': list.length, 'm': Fmt.n(count)}), style: TextStyle(color: c.muted, fontSize: 12.5))) : null),
        if (list.isEmpty)
          Row(children: [
            Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(14, 4, 0, 12), child: Text(tr('Nothing to do right now.'), style: TextStyle(color: c.text2)))),
            InfoButton(const ["Ideas come from AI visits, Copilot's questions and AI Overviews."]),
          ]),
        for (final a in list)
          Builder(builder: (context) {
            final w = actionText(a);
            final col = w.tone == Tone.warn ? c.warn : c.text2;
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 10, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Padding(padding: const EdgeInsets.only(top: 2), child: Icon(w.icon, size: 17, color: col)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(w.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, height: 1.35)),
                    Padding(padding: const EdgeInsets.only(top: 2), child: Text(w.detail, style: TextStyle(color: c.text2, fontSize: 12.5))),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(spacing: 8, children: [
                        if (a['kind'] == 'compare') OutlinedButton(onPressed: () => context.go('/keywords?tab=ai-watch'), child: Text(tr('Compare'))),
                        if (canTask) OutlinedButton.icon(onPressed: () => actionTask(context, ref, a), icon: const Icon(LucideIcons.plus, size: 15), label: Text(tr('Task'))),
                      ]),
                    ),
                  ]),
                ),
              ]),
            );
          }),
      ]),
    );
  }
}

// ---- you vs them --------------------------------------------------------------------------------------------------------

class _VsCard extends StatelessWidget {
  const _VsCard({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final cp = d['copilot'].map, o = d['ai_overviews'].map;
    final share = cp['share'].number;
    final withO = o['with_overview'].number ?? 0, cited = o['cited_me'].number ?? 0;
    Widget part(String title, Widget body) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(height: 4), body]),
        );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('You vs them'), action: '${tr('What AI says about you')} ›', onAction: () => s.openTab('brand')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr('in AI answers'), style: TextStyle(color: c.muted, fontSize: 12.5))),
        part(
          tr("Copilot's answers"),
          share != null
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(trf('Cited {n} times', {'n': Fmt.n(cp['citations'].number ?? 0)}), style: TextStyle(color: c.text2, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  SplitBar(you: share, them: 100 - share, youWord: tr('You'), themWord: tr('Other sites')),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('No Copilot download yet.'), style: TextStyle(color: c.text2, fontSize: 13)),
                  TextButton(style: TextButton.styleFrom(padding: EdgeInsets.zero), onPressed: () => context.push('/settings/connection/clarity'), child: Text(tr('Upload a Clarity AI download'))),
                ]),
        ),
        part(
          tr('Google AI Overviews'),
          withO > 0
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(trf("You're cited in {m} of {o}", {'m': Fmt.n(cited), 'o': Fmt.n(withO)}), style: TextStyle(color: c.text2, fontSize: 12.5)),
                  const SizedBox(height: 6),
                  SplitBar(you: cited, them: withO - cited, youWord: tr('Cite you'), themWord: tr('Only others')),
                ])
              : Text(tr(o['tracked'].number == 0 || o['tracked'] == null ? 'No keywords tracked, so no AI Overview checks yet.' : 'No AI Overview checks yet.'), style: TextStyle(color: c.text2, fontSize: 13)),
        ),
      ]),
    );
  }
}

// ---- the tabs card ------------------------------------------------------------------------------------------------------

class _TabsCard extends ConsumerWidget {
  const _TabsCard({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ga4 = stateOf(d, 'ga4');
    final ga4On = !notOn.contains(ga4['state']) && !notReady(ga4);
    final cp = d['copilot'].map;
    final csites = cp['sites'].list.map((e) => e.map).toList();
    final report = ref.watch(apiGet(reportReq(ref))).value.map;
    final hasReport = report['sites'].list.isNotEmpty;
    final site = ref.watch(siteProvider);
    final brandCount = site == null ? null : ref.watch(apiGet(brandReq(site))).value.map['last'].map['engines'].list.length;
    final counts = <String, int?>{
      'brand': brandCount == 0 ? null : brandCount,
      'assistants': ga4On ? d['sources'].list.length : null,
      'types': ga4On ? d['page_types'].list.length : null,
      'pages': ga4On ? d['pages'].list.length : null,
      'cited': csites.isEmpty ? null : csites.fold<int>(0, (n, x) => n + x['pages'].list.length),
      'questions': csites.any((x) => x['queries'] != null) ? csites.fold<int>(0, (n, x) => n + x['queries'].list.length) : null,
    };
    final tabs = [
      ('brand', 'What AI says'), ('assistants', 'Assistants'), ('types', 'Page types'), ('pages', 'Landing pages'), ('cited', 'Cited pages'), ('questions', 'Questions to win'),
      if (hasReport) ('report', 'Google AI report'),
    ];
    final tab = tabs.any((t) => t.$1 == s.tab) ? s.tab : 'brand';
    final info = tab == 'brand'
        ? brandInfo
        : const ['Some AI visits show as Direct or Organic Search.', 'AI apps often send no referrer, so their visits show as Direct. Clicks from Google\'s AI Overviews count as Organic Search.'];
    final canEdit = ref.watch(accessProvider).canEdit('ai');
    final body = switch (tab) {
      'assistants' => AssistantsTab(d: d),
      'types' => TypesTab(d: d, onType: (t) => s.openTab('pages', pageType: t)),
      'pages' => PagesTab(d: d, type: s.type, onClear: () => s.update(() => s.type = null)),
      'cited' => CitedTab(d: d),
      'questions' => QuestionsTab(d: d),
      'report' => ReportTab(data: report),
      _ => site == null ? Empty(tr('Pick a site to see what AI says about it.'), icon: LucideIcons.sparkles) : AiBrandTab(siteId: site),
    };
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SizedBox(height: 12),
        ChipRow(
          items: [for (final t in tabs) ChipItem(t.$1, tr(t.$2), count: counts[t.$1])],
          selected: tab,
          onSelect: (id) => s.update(() {
            s.tab = id;
            if (id != 'pages') s.type = null;
          }),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
          child: Row(children: [
            if (tab != 'brand' && canEdit) TextButton(onPressed: () => context.push('/ai/list'), child: Text(tr('Edit the AI list'))),
            const Spacer(),
            InfoButton(info),
          ]),
        ),
        body,
      ]),
    );
  }
}

// ---- Google's AI Overviews: one line -------------------------------------------------------------------------------------

class _AioLine extends ConsumerWidget {
  const _AioLine({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final o = d['ai_overviews'].map;
    final said = (o['tracked'].number ?? 0) == 0 ? tr('No keywords tracked, so no AI Overview checks yet.') : (o['captured'].number ?? 0) == 0 ? tr('No AI Overview checks yet.') : aioSaid(o);
    final access = ref.watch(accessProvider);
    final ids = o['keyword_ids'].list;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: Icon(LucideIcons.sparkles, size: 16, color: c.text2)),
          const SizedBox(width: 8),
          Expanded(child: Text(said, style: const TextStyle(fontSize: 14, height: 1.4))),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.end, children: [
          if (s.checking)
            const Padding(padding: EdgeInsets.all(8), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))
          else if (ids.isEmpty)
            OutlinedButton(onPressed: () => context.go('/keywords'), child: Text(tr('Add keywords')))
          else if (access.canEdit('ai') && access.canSpend())
            OutlinedButton(onPressed: () => s.checkAio(d), child: Text(tr('Check now'))),
          TextButton(onPressed: () => context.go('/keywords?tab=ai-watch'), child: Text('${tr('Open the watch')} ›')),
        ]),
      ]),
    );
  }
}

// ---- the Sources sheet --------------------------------------------------------------------------------------------------

Future<void> _showSources(BuildContext context, WidgetRef ref, Map<String, Object?> d, _AiSearchScreenState s) {
  return openSheet<void>(context, title: tr('Sources'), tall: true, builder: (ctx) => _SourcesBody(d: d, s: s));
}

class _SourcesBody extends ConsumerStatefulWidget {
  const _SourcesBody({required this.d, required this.s});
  final Map<String, Object?> d;
  final _AiSearchScreenState s;
  @override
  ConsumerState<_SourcesBody> createState() => _SourcesBodyState();
}

class _SourcesBodyState extends ConsumerState<_SourcesBody> {
  bool busy = false;
  String note = '';

  Future<void> upload() async {
    final site = ref.read(siteProvider);
    if (site == null) return;
    final files = await pickFiles(extensions: ['zip', 'csv'], many: true);
    if (files.isEmpty) return;
    setState(() {
      busy = true;
      note = '';
    });
    try {
      final form = FormData();
      for (final f in files) {
        form.files.add(MapEntry('file', f.part));
      }
      form.fields.add(MapEntry('site_id', '$site'));
      final done = asMap(await Api.instance.upload('search/ai-report', form));
      final span = '${shortDayOf(done['period_start'])} – ${dayOf(done['period_end'])}';
      note = trf(done['replaced'] == true ? 'Replaced the upload for {p}.' : 'Saved: {p}.', {'p': span});
      ref.invalidate(apiGet(reportReq(ref)));
      if (mounted) toast(context, tr("Google's AI report is in."));
    } on ApiError catch (e) {
      note = tr(e.message);
      if (mounted) toast(context, note);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = widget.d;
    final access = ref.watch(accessProvider);
    final admin = access.canAdmin();
    final report = ref.watch(apiGet(reportReq(ref))).value.map;
    final rsites = report['sites'].list.map((e) => e.map).toList();
    final site = ref.watch(siteProvider);
    final one = rsites.length == 1 && site != null ? rsites.first : null;
    Widget row(Map<String, Object?> src) {
      final id = src['id'];
      final st = src['state'];
      final w = _worstSite(src);
      final facts = id == 'serp'
          ? [if ((src['tracked'].number ?? 0) > 0) plural(src['tracked'].number, '{n} keyword tracked', '{n} keywords tracked'), tr('Only on Check now: it uses search credits.')]
          : id == 'clarity_download'
              ? [tr("Totals for the file's period, until a newer upload.")]
              : id == 'clarity_live'
                  ? [if (w['last_attempt_at'] != null && w['last_attempt_at'] != w['last_ok_at']) '${tr('Last try')} ${stampOf(w['last_attempt_at'])}', tr('Read once a UTC day; Clarity keeps 3 days.')]
                  : [if (w['last_ok_at'] != null) '${tr('Last good read')} ${stampOf(w['last_ok_at'])}', if (w['last_attempt_at'] != null) '${tr('Last try')} ${stampOf(w['last_attempt_at'])}'];
      final sites = src['sites'].list.map((e) => e.map).toList();
      final readToday = id == 'clarity_live' && sites.isNotEmpty && sites.every((x) => x['read_today'] == true);
      final failing = sites.where((x) => x['state'] == 'failing' && x['error'] != null).toList();
      final conn = connectFor[id] ?? 'google';
      return Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(srcName(src), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15))),
          ]),
          const SizedBox(height: 4),
          StatusPill(chipWords(src, short: true, bare: true), tone: chipTone(st)),
          if (facts.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(facts.join(' · '), style: TextStyle(color: c.text2, fontSize: 12.5))),
          if (sites.length > 1)
            for (final x in sites)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(child: Text('${x['host']}', style: const TextStyle(fontSize: 12.5))),
                  StatusPill(chipWords({...src, 'state': x['state'], 'sites': [x]}, short: true, bare: true), tone: chipTone(x['state'])),
                ]),
              ),
          for (final f in failing) NoteLine('${f['error']}', tone: Tone.crit, padding: const EdgeInsets.only(top: 6)),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 8, runSpacing: 6, children: [
              if (id == 'ga4' && access.canEdit('ai'))
                OutlinedButton(onPressed: widget.s.reading ? null : () { Navigator.pop(context); widget.s.refreshData(sources: ['ga4', 'gsc']); }, child: Text(tr('Refresh'))),
              if (id == 'clarity_live' && !const ['not_connected', 'not_used'].contains(st) && access.canEdit('ai'))
                OutlinedButton(onPressed: readToday || widget.s.reading ? null : () { Navigator.pop(context); widget.s.refreshData(sources: ['clarity']); }, child: Text(tr(readToday ? 'Read today: next after 00:00 UTC' : 'Refresh'))),
              if (id == 'clarity_download' && admin) OutlinedButton(onPressed: () { Navigator.pop(context); context.push('/settings/connection/clarity'); }, child: Text(tr('Upload'))),
              if (id == 'serp' && access.canEdit('ai') && access.canSpend()) OutlinedButton(onPressed: () { Navigator.pop(context); widget.s.checkAio(d); }, child: Text(tr('Check now'))),
              if (admin)
                TextButton(
                  onPressed: () { Navigator.pop(context); context.push('/settings/connection/$conn'); },
                  child: Text(tr(const ['not_connected', 'not_set_up'].contains(st) && id != 'serp' && id != 'clarity_download' ? 'Connect' : st == 'failing' ? 'Fix' : 'Settings')),
                ),
            ]),
          ),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final src in d['source_states'].list) row(src.map),
      const Divider(height: 8),
      const SizedBox(height: 10),
      Text(tr('Google AI Overviews and AI Mode'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: rsites.isEmpty ? StatusPill(tr('nothing uploaded')) : StatusPill('${tr('uploaded')} ${shortDayOf((one ?? rsites.first)['uploaded_at'])}', tone: Tone.good),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          one != null
              ? trf('Your pages were shown {n} times, {p}.', {'n': Fmt.n(one['impressions'].number), 'p': '${shortDayOf(one['period_start'])} – ${dayOf(one['period_end'])}'})
              : rsites.isNotEmpty
                  ? rsites.map((x) => '${x['host']} · ${shortDayOf(x['period_start'])} – ${dayOf(x['period_end'])}').join(' — ')
                  : tr('How often Google shows your pages in its AI answers.'),
          style: TextStyle(color: c.text2, fontSize: 13),
        ),
      ),
      const SizedBox(height: 8),
      if (site == null)
        Text(tr('Pick a site to upload its report.'), style: TextStyle(color: c.muted, fontSize: 12.5))
      else if (access.canEdit('ai'))
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: busy ? null : upload,
            icon: busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.arrowUp, size: 16),
            label: Text(tr(busy ? 'Reading…' : one != null ? 'Upload a newer one' : 'Upload the export')),
          ),
        ),
      if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(note, style: TextStyle(color: c.text2, fontSize: 12.5))),
      Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('In Search Console: Performance → Generative AI → Export → Download CSV. Then upload the zip here.'), style: TextStyle(color: c.muted, fontSize: 12.5))),
    ]);
  }
}

Map<String, Object?> _worstSite(Map<String, Object?> src) {
  final sites = src['sites'].list.map((e) => e.map).toList();
  return sites.firstWhere((x) => x['state'] == src['state'], orElse: () => sites.isEmpty ? <String, Object?>{} : sites.first);
}
