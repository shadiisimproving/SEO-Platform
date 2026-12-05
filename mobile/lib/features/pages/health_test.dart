import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'common.dart';
import 'health_words.dart';

/// Picks one of my sites for a Site health part, with its logo.
Future<int?> pickHealthSite(BuildContext context, List<Map<String, dynamic>> sites, int? current) => pickOne<int>(
      context,
      title: tr('Website'),
      current: current,
      options: [for (final s in sites) (s.i('id')!, s.s('host') ?? '')],
      leading: (id) => DomainLogo(sites.firstWhere((s) => s.i('id') == id).s('host') ?? '', them: false, size: 20),
    );

/// The site a Site health part starts on: the one picked in the top bar when it's in the list, else the first.
int? startSite(WidgetRef ref, List<Map<String, dynamic>> sites, int? now) {
  if (now != null && sites.any((s) => s.i('id') == now)) return now;
  final host = ref.read(siteHostProvider);
  final match = sites.where((s) => s.s('host') == host).firstOrNull;
  return match?.i('id') ?? (sites.isEmpty ? null : sites.first.i('id'));
}

String readingWords(num read, num left) => trf('Pages read: {read}, {left} to go', {'read': Fmt.n(read), 'left': Fmt.n(left)});

/// Site health → Health test (design/mockups/health.js): the weekly test, its alerts, score, checks with how to fix and
/// Task, sitemap, pages on Google, internal links and history. Runs with progress and Stop.
class HealthTestView extends ConsumerStatefulWidget {
  const HealthTestView({super.key});
  @override
  ConsumerState<HealthTestView> createState() => _HealthTestViewState();
}

bool _active(Map<String, dynamic> a) => a['status'] == 'queued' || a['status'] == 'running';

class _HealthTestViewState extends ConsumerState<HealthTestView> {
  bool _ready = false;
  String? _failed;
  List<Map<String, dynamic>> _sites = [], _audits = [], _alerts = [];
  int? _siteId;
  Map<String, dynamic>? _open, _running, _indexing;
  bool _stopping = false, _starting = false, _linksAll = false, _smFiles = false;
  StreamSubscription<Map<String, dynamic>>? _follow;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _follow?.cancel();
    super.dispose();
  }

  Map<String, dynamic>? get _site => _sites.where((s) => s.i('id') == _siteId).firstOrNull;

  Future<void> _loadAll({int? openId}) async {
    try {
      _sites = asMap(await Api.instance.get('health/sites')).ms('sites');
      _siteId = startSite(ref, _sites, _siteId);
      await _loadTests(openId: openId);
      _failed = null;
    } on ApiError catch (e) {
      _failed = e.message;
    }
    if (!mounted) return;
    setState(() => _ready = true);
    _loadAlerts();
    _loadIndexing();
  }

  Future<void> _loadTests({int? openId}) async {
    _follow?.cancel();
    final id = _siteId;
    if (id == null) {
      _audits = [];
      _open = null;
      _running = null;
      return;
    }
    final audits = asMap(await Api.instance.get('health/sites/$id/audits')).ms('audits');
    if (_siteId != id) return;
    _audits = audits;
    final running = audits.where(_active).firstOrNull;
    _running = running;
    _stopping = running?.y('stop_requested') ?? false;
    final wanted = openId ?? audits.where((a) => !_active(a)).firstOrNull?.i('id');
    final opened = wanted == null ? null : asMap(await Api.instance.get('health/audits/$wanted'));
    if (_siteId != id) return;
    _open = opened;
    if (running != null) _poll(running.i('id')!);
  }

  Future<void> _loadAlerts() async {
    try {
      final a = asMap(await Api.instance.get('alerts')).ms('alerts');
      if (mounted) setState(() => _alerts = a);
    } catch (_) {}
  }

  Future<void> _loadIndexing() async {
    final id = _siteId;
    if (id == null) return;
    setState(() => _indexing = null);
    try {
      final a = asMap(await Api.instance.get('health/sites/$id/indexing'));
      if (mounted && _siteId == id) setState(() => _indexing = a);
    } catch (_) {
      if (mounted && _siteId == id) setState(() => _indexing = {'failed': true});
    }
  }

  void _poll(int id) {
    _follow?.cancel();
    _follow = poll('health/audits/$id', done: (d) => !_active(asMap(d['audit'])), most: const Duration(hours: 6)).listen((d) async {
      if (!mounted) return;
      final a = d.m('audit');
      if (_active(a)) {
        setState(() => _running = a);
        return;
      }
      _running = null;
      _stopping = false;
      await _loadAll(openId: id);
      if (!mounted) return;
      final status = a.s('status');
      toast(context, tr(status == 'complete' ? 'Health test finished' : status == 'stopped' ? 'Health test stopped' : 'Health test failed'));
    }, onError: (Object e) {
      if (mounted) toast(context, tr('Lost track of the health test. Reload the page.'));
    });
  }

  Future<void> _run() async {
    final s = _site;
    if (s == null || _starting) return;
    setState(() => _starting = true);
    try {
      final r = asMap(await Api.instance.post('health/audit', {'site_id': s.i('id')}));
      final id = r.i('audit_id')!;
      _running = {'id': id, 'status': 'queued', 'pages_read': 0, 'pages_not_read': 0};
      _stopping = false;
      _audits = asMap(await Api.instance.get('health/sites/${s.i('id')}/audits')).ms('audits');
      _poll(id);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
      _loadAll();
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    final id = _running?.i('id');
    if (id == null) return;
    setState(() => _stopping = true);
    try {
      await Api.instance.post('health/audits/$id/stop');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _stopping = false);
      toast(context, e.message);
    }
  }

  Future<void> _openTest(int id) async {
    try {
      final d = asMap(await Api.instance.get('health/audits/$id'));
      if (mounted) setState(() => _open = d);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _seen(int id) async {
    setState(() => _alerts = [for (final a in _alerts) a.i('id') == id ? {...a, 'seen': true} : a]);
    try {
      await Api.instance.post('alerts/$id/seen', {'seen': true});
    } on ApiError catch (e) {
      _loadAlerts();
      if (mounted) toast(context, e.message);
    }
  }

  void _task(String code, String meaning, List<String> facts) {
    final host = _site?.s('host');
    showNewTask(context, ref,
        siteId: _siteId,
        title: tr(meaning),
        description: fixWords[code] == null ? '' : tr(fixWords[code]!),
        about: TaskAbout(main: 'technical', items: [
          {'kind': 'technical', 'ref': 'health:$code', 'label': tr(checkWords[code] ?? meaning)},
        ], source: {
          'type': 'health', 'label': tr(meaning), 'host': host, 'facts': facts.where((f) => f.isNotEmpty).toList(), 'link': '#health/test/$code', 'key': 'health|$_siteId|$code',
        }));
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Loading();
    if (_failed != null) {
      return Failed(ApiError(_failed!), onRetry: () {
        setState(() {
          _ready = false;
          _failed = null;
        });
        _loadAll();
      });
    }
    if (_sites.isEmpty) return Empty(tr('No sites added yet'), detail: tr('Add your own site first.'), icon: LucideIcons.globe);
    final s = _site!;
    final d = _open;
    final a = d?.m('audit');
    final canEdit = ref.watch(accessProvider).canEdit('health');
    final latest = _audits.where((x) => !_active(x)).firstOrNull;
    final past = a != null && latest != null && a.i('id') != latest.i('id');
    final banners = _alerts.where((x) => x['seen'] != true && (x.s('kind') ?? '').startsWith('health_') && x.i('site_id') == s.i('id')).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: SitePickButton(
          host: s.s('host') ?? '',
          enabled: _running == null,
          onTap: () async {
            final pick = await pickHealthSite(context, _sites, _siteId);
            if (pick == null || pick == _siteId) return;
            setState(() {
              _siteId = pick;
              _ready = false;
            });
            _loadAll();
          },
        ),
      ),
      for (final b in banners) AlertBanner(b, onSeen: () => _seen(b.i('id')!)),
      if (past) NoteBox(tr('Viewing an older test.'), action: tr('Latest test'), onAction: () => _openTest(latest.i('id')!)),
      _top(context, d),
      _plan(context, s, canEdit),
      if (_running != null)
        JobProgress(
          text: _stopping
              ? tr('Stopping after this request…')
              : _running!['paused_until'] != null
                  ? tr(budgetPauseWords)
                  : _running!['status'] == 'queued'
                      ? tr('Waiting to start…')
                      : readingWords(_running!.n('pages_read') ?? 0, _running!.n('pages_not_read') ?? 0),
          sub: _running!['paused_until'] != null ? readingWords(_running!.n('pages_read') ?? 0, _running!.n('pages_not_read') ?? 0) : tr('Keeps going if you leave.'),
          share: (_running!.n('pages_read') ?? 0) / ((_running!.n('pages_read') ?? 0) + (_running!.n('pages_not_read') ?? 0)).clamp(1, double.infinity),
          paused: _running!['paused_until'] != null,
          stopping: _stopping,
          onStop: canEdit ? _stop : null,
        ),
      if (a != null) ..._notices(a),
      if (d != null) _wholeSite(context, d, canEdit),
      if (d != null && d['checks'] != null) _checks(context, d, canEdit),
      if (a != null) _sitemap(context, d!, canEdit),
      _indexingCard(context),
      if (d != null && d['internal_links'] is Map) _links(context, d.m('internal_links')),
      _history(context, s),
      const SizedBox(height: 8),
    ]);
  }

  /// Score, pages read, problems, not on Google (ocean healthTop), then the problems by type.
  Widget _top(BuildContext context, Map<String, dynamic>? d) {
    final c = C.of(context);
    final a = d?.m('audit');
    final graded = [for (final x in _audits.reversed) if (x['status'] == 'complete' && x['score'] != null) x.n('score')!];
    num? change;
    String sub;
    if (a != null && a['score'] != null) {
      final partial = a['status'] != 'complete';
      if (partial) {
        sub = tr('Partial test');
      } else if (d!['previous_score'] == null) {
        final earlier = _audits.any((x) => (x.i('id') ?? 0) < (a.i('id') ?? 0) && x['status'] == 'complete' && x['score'] != null);
        sub = earlier ? tr('Not compared') : tr('First test: nothing to compare yet.');
      } else {
        change = a.n('score')! - d.n('previous_score')!;
        sub = '${tr('since last test')}${d['previous_audit'] is Map ? ', ${dayWord(d.m('previous_audit').s('created_at'))}' : ''}';
      }
    } else {
      sub = tr(_running != null && a == null ? 'First test running.' : a?['status'] == 'failed' ? 'No score: this test failed.' : 'No score yet. Press Refresh.');
    }
    final checks = d == null ? <Map<String, dynamic>>[] : d.ms('checks');
    final found = checks.where((x) => (x.n('count') ?? 0) > 0).toList();
    final siteProblems = d == null ? 0 : d.l('site_problems').length;
    final crit = found.where((x) => x['severity'] == 'crit').length, warn = found.where((x) => x['severity'] == 'warn').length;
    final ix = _indexing;
    final notOnGoogle = ix == null || ix['failed'] == true ? null : (ix.n('not_indexed_count') ?? 0);
    final problemsSub = found.isEmpty && siteProblems == 0
        ? tr('None found')
        : [
            if (siteProblems > 0) '${Fmt.n(siteProblems)} ${tr('whole-site')}',
            if (crit > 0) '${Fmt.n(crit)} ${Words.lang == 'fr' && crit > 1 ? 'critiques' : tr('critical')}',
            if (warn > 0) '${Fmt.n(warn)} ${tr(warn == 1 ? 'warning' : 'warnings')}',
          ].join(' · ');
    const order = {'crit': 0, 'warn': 1, 'info': 2};
    final sorted = [...found]..sort((p, q) => (order[p.s('severity')] ?? 2).compareTo(order[q.s('severity')] ?? 2) != 0
        ? (order[p.s('severity')] ?? 2).compareTo(order[q.s('severity')] ?? 2)
        : (q.n('count') ?? 0).compareTo(p.n('count') ?? 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      KpiGrid([
        Kpi(
          label: tr('Health score'),
          value: a?['score'] == null ? '—' : '${Fmt.n(a!.n('score'))}/100',
          change: change == null ? null : Change(change),
          sub: Text(sub),
          extra: graded.length >= 2 ? Padding(padding: const EdgeInsets.only(top: 6), child: SizedBox(width: double.infinity, height: 24, child: MiniArea(now: graded, height: 24, invert: false))) : null, // the card's full width, as the other cards' lines
        ),
        Kpi(label: tr('Pages read'), value: a == null ? '—' : Fmt.n(a.n('pages_read') ?? 0), sub: a == null ? null : Text(dayWord(a.s('finished_at') ?? a.s('created_at')))),
        Kpi(label: tr('Problems'), value: Fmt.n(found.length + siteProblems), sub: Text(problemsSub), warn: crit > 0 || siteProblems > 0),
        Kpi(
          label: tr('Not on Google'),
          value: notOnGoogle == null ? '—' : Fmt.n(notOnGoogle),
          warn: (notOnGoogle ?? 0) > 0,
          sub: Text(notOnGoogle == null ? tr('Not checked') : notOnGoogle > 0 ? tr('See them below') : tr('Every page checked is on Google')),
        ),
      ]),
      if (d != null)
        Panel(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Problems by type'), trailing: found.isEmpty ? null : Text(tr('pages with each problem'), style: TextStyle(fontSize: 12, color: c.muted))),
            if (sorted.isEmpty) Quiet(tr('No problems found.'))
            else
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: BarRows(rows: [
                  for (final x in sorted)
                    BarRow(tr(x.s('meaning') ?? ''), x.n('count') ?? 0,
                        color: x['severity'] == 'crit' ? c.down : x['severity'] == 'warn' ? c.warn : c.muted,
                        leading: Icon(x['severity'] == 'crit' ? LucideIcons.octagonAlert : x['severity'] == 'warn' ? LucideIcons.triangleAlert : LucideIcons.info, size: 14,
                            color: x['severity'] == 'crit' ? c.down : x['severity'] == 'warn' ? c.warn : c.muted)),
                ]),
              ),
          ]),
        ),
    ]);
  }

  Widget _plan(BuildContext context, Map<String, dynamic> s, bool canEdit) {
    final busy = _running != null;
    final last = s.s('last_tested_at') != null ? '${tr('Last test')} ${Fmt.ago(s.s('last_tested_at'))}.' : tr('No test yet.');
    final next = s['monthly'] != true ? '' : s.s('next_test_at') != null ? '${tr('Next test')} ${dayWord(s.s('next_test_at'))}.' : tr('First test: next weekly run.');
    return Panel(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Quiet('${tr(s['monthly'] == true ? 'Runs every week.' : 'Runs only by hand.')} $last $next', padding: const EdgeInsets.fromLTRB(14, 12, 14, 4)),
        SwitchLine(
          label: tr('Test weekly'),
          value: s['monthly'] == true,
          onChanged: !canEdit
              ? null
              : (on) async {
                  final id = s.i('id');
                  setState(() => _sites = [for (final x in _sites) x.i('id') == id ? {...x, 'monthly': on} : x]);
                  try {
                    final r = asMap(await Api.instance.patch('health/sites/$id', {'monthly': on}));
                    if (mounted) setState(() => _sites = [for (final x in _sites) x.i('id') == id ? {...x, ...r} : x]);
                  } on ApiError catch (e) {
                    if (!mounted) return;
                    setState(() => _sites = [for (final x in _sites) x.i('id') == id ? {...x, 'monthly': !on} : x]);
                    toast(this.context, e.message);
                  }
                },
        ),
        if (canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
            child: FilledButton.icon(
              onPressed: busy || _starting ? null : _run,
              icon: const Icon(LucideIcons.refreshCw, size: 16),
              label: Text(tr('Refresh')),
            ),
          ),
        Quiet(tr(wholeSiteWords), padding: const EdgeInsets.fromLTRB(14, 8, 14, 0)),
      ]),
    );
  }

  List<Widget> _notices(Map<String, dynamic> a) => [
        if (a['status'] == 'failed') NoteBox('${tr('This test failed.')}${a.s('error') != null ? ' ${a.s('error')}' : ''}', sev: Sev.crit),
        if (a['stop_reason'] == 'user')
          NoteBox('${tr('Stopped by you after')} ${Fmt.n(a.n('pages_read'))} ${tr(a.n('pages_read') == 1 ? 'page' : 'pages')}. ${tr('Test incomplete.')}', sev: Sev.warn),
        if ((a.n('skipped_robots') ?? 0) > 0) NoteBox('${tr('skipped by robots.txt')}: ${Fmt.n(a.n('skipped_robots'))}'),
      ];

  Widget _fixLine(BuildContext context, String code) {
    final c = C.of(context);
    if (fixWords[code] == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Text(tr(fixWords[code]!), style: TextStyle(fontSize: 13, color: c.text2))),
        if (fixTips[code] != null) TapTip(message: tr(fixTips[code]!), child: Padding(padding: const EdgeInsets.all(6), child: Icon(LucideIcons.info, size: 15, color: c.muted))),
      ]),
    );
  }

  Widget _taskButton(VoidCallback onTap) => Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(onPressed: onTap, icon: const Icon(LucideIcons.squareCheck, size: 16), label: Text(tr('Task'))),
      );

  Widget _wholeSite(BuildContext context, Map<String, dynamic> d, bool canTask) {
    final list = d.ms('site_problems');
    final a = d.m('audit');
    final words = Words.lang == 'fr' ? (list.length == 1 ? 'critique' : 'critiques') : 'critical';
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Whole-site problems'), trailing: list.isEmpty ? StatusTag(Sev.good, tr('None found')) : StatusTag(Sev.crit, '${Fmt.n(list.length)} $words')),
        for (final p in list)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr(p.s('meaning') ?? ''), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              _fixLine(context, p.s('code') ?? ''),
              if (ref.watch(accessProvider).canEdit('tasks'))
                _taskButton(() => _task(p.s('code') ?? '', p.s('meaning') ?? '', [if (a.s('created_at') != null) '${tr('Test of')} ${dayWord(a.s('created_at'))}'])),
            ]),
          ),
        Quiet(tr(a['status'] == 'stopped' ? 'Start page checked. Stopped before the certificate.' : 'Start page and certificate checked.')),
      ]),
    );
  }

  Widget _changeTag(Map<String, dynamic> x, bool compared) {
    final c = C.of(context);
    if (!compared || x['previous'] == null) return Text(tr('Not compared'), style: TextStyle(fontSize: 12, color: c.muted));
    final moved = (x.n('count') ?? 0) - x.n('previous')!;
    if (moved == 0) return Text(tr('No change'), style: TextStyle(fontSize: 12, color: c.text2));
    final shown = moved > 0 ? '+${Fmt.n(moved)}' : '−${Fmt.n(-moved)}';
    return Semantics(
      container: true,
      label: '$shown ${tr(moved > 0 ? 'worse' : 'better')}',
      excludeSemantics: true,
      child: Text('$shown ${tr(moved > 0 ? 'worse' : 'better')}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: moved > 0 ? c.down : c.up)),
    );
  }

  Widget _checks(BuildContext context, Map<String, dynamic> d, bool canEdit) {
    final c = C.of(context);
    final a = d.m('audit');
    final compared = a['status'] == 'complete' && d['previous_score'] != null;
    final checks = d.ms('checks');
    final found = checks.where((x) => (x.n('count') ?? 0) > 0).toList();
    final clean = checks.where((x) => (x.n('count') ?? 0) == 0).toList();
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Checks'), trailing: Text('${Fmt.n(found.length)} ${tr('with problems')}', style: TextStyle(fontSize: 12, color: c.muted))),
        if (found.isEmpty) Quiet(tr('No problems found.')),
        for (final x in found)
          _Expander(
            title: tr(x.s('meaning') ?? ''),
            sub: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              StatusTag(sevOf(x.s('severity')), tr(severityWords[x.s('severity')] ?? 'Info')),
              Text('${Fmt.n(x.n('count'))} ${tr(x.n('count') == 1 ? 'page' : 'pages')}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              _changeTag(x, compared),
            ]),
            children: [
              for (final p in x.l('pages')) LinkText('$p', text: pathOnly('$p')),
              if ((x.n('count') ?? 0) > x.l('pages').length) Text('${tr('and')} ${Fmt.n((x.n('count') ?? 0) - x.l('pages').length)} ${tr('more')}', style: TextStyle(fontSize: 12.5, color: c.muted)),
              const SizedBox(height: 6),
              _fixLine(context, x.s('code') ?? ''),
              if (canTask)
                _taskButton(() => _task(x.s('code') ?? '', x.s('meaning') ?? '', [
                      '${Fmt.n(x.n('count'))} ${tr(x.n('count') == 1 ? 'page' : 'pages')}',
                      ...x.l('pages').take(10).map((p) => '$p'),
                      if ((x.n('count') ?? 0) > x.l('pages').length) '${tr('and')} ${Fmt.n((x.n('count') ?? 0) - x.l('pages').length)} ${tr('more')}',
                      if (a.s('created_at') != null) '${tr('Test of')} ${dayWord(a.s('created_at'))}',
                    ])),
            ],
          ),
        if (clean.isNotEmpty)
          _Expander(
            title: '${Fmt.n(clean.length)} ${tr(clean.length == 1 ? 'check passed' : 'checks passed')}',
            children: [
              for (final x in clean)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Expanded(child: Text(tr(x.s('meaning') ?? ''), style: const TextStyle(fontSize: 13.5))),
                    StatusTag(sevOf(x.s('severity')), tr(severityWords[x.s('severity')] ?? 'Info')),
                    if (compared && (x.n('previous') ?? 0) > 0) Padding(padding: const EdgeInsets.only(left: 6), child: _changeTag(x, compared)),
                  ]),
                ),
            ],
          ),
      ]),
    );
  }

  Widget _sitemap(BuildContext context, Map<String, dynamic> d, bool canEdit) {
    final c = C.of(context);
    final a = d.m('audit');
    if (a['status'] != 'complete') return const SizedBox.shrink();
    final r = d['sitemap'] is Map ? d.m('sitemap') : null;
    if (r == null) {
      return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Sitemap')),
        Quiet(tr('Not checked in this test.'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 2)),
        Quiet(tr('Press Refresh to check the sitemap.')),
      ]));
    }
    final problems = r.ms('problems');
    final real = problems.where((p) => p['severity'] != 'info').toList();
    final worst = real.any((p) => p['severity'] == 'crit') ? Sev.crit : Sev.warn;
    final files = r.ms('files');
    final answer = r['found'] != true
        ? tr(problems.any((p) => p['code'] == 'sitemap_missing') ? 'No sitemap found.' : "The sitemap couldn't be read.")
        : '${Fmt.n(r.n('listed'))} ${tr(r.n('listed') == 1 ? 'page listed' : 'pages listed')} · ${Fmt.n(files.length)} ${tr(files.length == 1 ? 'file' : 'files')}';
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    String? colWord(String code) => switch (code) {
          'listed_broken' || 'sitemap_unreachable' => 'Answer',
          'listed_redirect' || 'listed_canonical' => 'Goes to',
          'sitemap_missing_pages' => 'Clicks',
          'lastmod_future' => 'Date',
          'sitemap_too_big' => 'Pages',
          _ => null,
        };
    String colValue(String code, Map<String, dynamic> row) => switch (code) {
          'listed_broken' => row.s('code') ?? '—',
          'sitemap_unreachable' => tr(smWhy[row.s('why')] ?? row.s('why') ?? '—'),
          'listed_redirect' || 'listed_canonical' => row.s('to') == null ? '—' : pathOnly(row.s('to')!),
          'sitemap_missing_pages' => (row.n('clicks') ?? 0) > 0 ? Fmt.n(row.n('clicks')) : '—',
          'lastmod_future' => row.s('lastmod') ?? '—',
          'sitemap_too_big' => row.n('urls') == null ? '—' : Fmt.n(row.n('urls')),
          _ => '',
        };
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Sitemap'), trailing: real.isEmpty ? StatusTag(Sev.good, tr('OK')) : StatusTag(worst, '${Fmt.n(real.length)} ${tr(real.length == 1 ? 'problem' : 'problems')}')),
        Quiet(answer, padding: const EdgeInsets.fromLTRB(14, 0, 14, 8)),
        if (r.l('held_back').isNotEmpty)
          NoteBox("${tr("The site asked us to slow down, so part of the sitemap wasn't read.")} ${tr('The next test tries again.')}")
        else if (r['missing_not_judged'] == true)
          NoteBox(tr("Part of the sitemap couldn't be read, so missing pages aren't listed.")),
        if ((r.n('unchecked') ?? 0) > 0) NoteBox("${Fmt.n(r.n('unchecked'))} ${tr(r.n('unchecked') == 1 ? "listed page wasn't checked this time." : "listed pages weren't checked this time.")}"),
        for (final p in problems)
          _Expander(
            title: tr(p.s('meaning') ?? ''),
            sub: Wrap(spacing: 8, children: [
              StatusTag(sevOf(p.s('severity')), tr(severityWords[p.s('severity')] ?? 'Info')),
              if (p['code'] != 'sitemap_missing')
                Text('${Fmt.n(p.n('count'))} ${tr(smFileCodes.contains(p.s('code')) ? (p.n('count') == 1 ? 'file' : 'files') : (p.n('count') == 1 ? 'page' : 'pages'))}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            ]),
            children: [
              _fixLine(context, p.s('code') ?? ''),
              if (canTask)
                _taskButton(() => _task(p.s('code') ?? '', p.s('meaning') ?? '', [
                      if (p['code'] != 'sitemap_missing') '${Fmt.n(p.n('count'))} ${tr(smFileCodes.contains(p.s('code')) ? 'files' : 'pages')}',
                      ...p.ms('rows').take(10).map((x) => x.s('url') ?? ''),
                      if ((p.n('count') ?? 0) > 10) '${tr('and')} ${Fmt.n((p.n('count') ?? 0) - 10)} ${tr('more')}',
                      if (a.s('created_at') != null) '${tr('Test of')} ${dayWord(a.s('created_at'))}',
                    ])),
              if (p['code'] == 'lastmod_same') Text('${tr('Every listed page says')} ${p.s('date') ?? ''}.', style: TextStyle(fontSize: 13, color: c.text2)),
              for (final row in p.ms('rows'))
                Row(children: [
                  Expanded(child: LinkText(row.s('url') ?? '', text: smFileCodes.contains(p.s('code')) ? row.s('url') : pathOnly(row.s('url') ?? ''))),
                  if (colWord(p.s('code') ?? '') != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(colValue(p.s('code') ?? '', row), style: TextStyle(fontSize: 12.5, color: c.text2))),
                ]),
              if ((p.n('count') ?? 0) > p.l('rows').length)
                Text(trf('{sent} of {total}', {'sent': Fmt.n(p.l('rows').length), 'total': Fmt.n(p.n('count'))}), style: TextStyle(fontSize: 12, color: c.muted)),
            ],
          ),
        if (files.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _smFiles = !_smFiles),
                  icon: Icon(_smFiles ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16),
                  label: Text(tr(_smFiles ? 'Hide the files' : 'Show the files read')),
                ),
              ),
              if (_smFiles)
                for (final f in files)
                  Row(children: [
                    Expanded(child: LinkText(f.s('url') ?? '')),
                    Text(
                      f['kind'] == 'index' ? tr('index') : f['kind'] == 'urlset' ? '${Fmt.n(f.n('urls'))} ${tr(f.n('urls') == 1 ? 'page' : 'pages')}' : tr(smWhy[f.s('kind')] ?? f.s('kind') ?? ''),
                      style: TextStyle(fontSize: 12, color: c.muted),
                    ),
                  ]),
            ]),
          ),
      ]),
    );
  }

  Widget _indexingCard(BuildContext context) {
    final c = C.of(context);
    final ix = _indexing;
    Widget body;
    if (ix == null) {
      body = const Padding(padding: EdgeInsets.only(top: 8), child: Loading(blocks: 1));
    } else if (ix['failed'] == true) {
      body = Quiet(tr("That didn't load"));
    } else if (ix['on'] != true) {
      body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Quiet(tr('Connect Search Console to see this.')),
        if (ref.watch(accessProvider).canAdmin())
          Padding(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6), child: TextButton(onPressed: () => context.go('/more/settings'), child: Text(tr('Data sources')))),
      ]);
    } else if ((ix.n('pages') ?? 0) == 0) {
      body = Quiet(tr('No pages read yet.'));
    } else {
      final checked = ix.n('checked') ?? 0;
      final parts = [
        checked > 0 ? '${Fmt.n(ix.n('indexed'))} ${tr('of')} ${Fmt.n(checked)} ${tr(checked == 1 ? 'page checked is on Google.' : 'pages checked are on Google.')}' : tr('No page checked yet.'),
        if ((ix.n('not_indexed_count') ?? 0) > 0) '${Fmt.n(ix.n('not_indexed_count'))} ${tr(ix.n('not_indexed_count') == 1 ? "isn't (why below)." : "aren't (why below).")}',
        if ((ix.n('unchecked') ?? 0) > 0)
          '${Fmt.n(ix.n('unchecked'))} ${tr('still to check')} (${tr('about')} ${Fmt.n(ix.n('days_left'))} ${tr(ix.n('days_left') == 1 ? 'day' : 'days')}, ${Fmt.n(ix.n('per_day'))} ${tr('a day')}).',
      ];
      final rows = ix.ms('not_indexed');
      String why(Map<String, dynamic> x) => x.s('coverage') ?? tr(x['state'] == 'unknown' ? 'Unknown to Google' : 'Not indexed');
      final groups = <String, List<Map<String, dynamic>>>{};
      for (final x in rows) {
        groups.putIfAbsent(why(x), () => []).add(x);
      }
      final ranked = groups.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Quiet(parts.join(' ')),
        for (final g in ranked)
          _Expander(
            title: g.key,
            sub: Text('×${Fmt.n(g.value.length)}', style: TextStyle(fontSize: 12.5, color: c.muted, fontWeight: FontWeight.w700)),
            children: [
              for (final x in g.value)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    LinkText(x.s('url') ?? '', text: pathOnly(x.s('url') ?? '')),
                    if (x.s('google_canonical') != null)
                      Row(children: [Text('${tr('Google prefers')} ', style: TextStyle(fontSize: 12.5, color: c.text2)), Expanded(child: LinkText(x.s('google_canonical')!, text: pathOnly(x.s('google_canonical')!), size: 12.5))]),
                    Text('${tr('Asked on')} ${x.s('checked') ?? '—'}', style: TextStyle(fontSize: 12, color: c.muted)),
                  ]),
                ),
            ],
          ),
      ]);
    }
    return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PanelHead(tr('On Google'), trailing: Text(tr('Search Console, page by page'), style: TextStyle(fontSize: 12, color: c.muted))),
      body,
    ]));
  }

  Widget _links(BuildContext context, Map<String, dynamic> r) {
    final c = C.of(context);
    final parts = [
      if (r['sitemap_read'] == true && (r.n('sitemap_pages') ?? 0) > 0)
        (r.n('orphan_count') ?? 0) > 0
            ? '${Fmt.n(r.n('orphan_count'))} ${tr(r.n('orphan_count') == 1 ? 'sitemap page has no link from another page.' : 'sitemap pages have no link from another page.')}'
            : tr('Every sitemap page is linked from another page.')
      else
        tr('No sitemap found.'),
      if (r['has_search_data'] == true)
        (r.n('few_links_count') ?? 0) > 0
            ? '${Fmt.n(r.n('few_links_count'))} ${tr(r.n('few_links_count') == 1 ? 'page with Google visits has' : 'pages with Google visits have')} ${Fmt.n(r.n('few_links_line'))} ${tr('links in or fewer: link to them from related pages.')}'
            : tr('Pages with Google visits all have links in.'),
    ];
    final few = r.ms('few_links');
    final every = r.ms('pages');
    Widget row(Map<String, dynamic> p, {bool clicks = true}) => RowTile(
          title: Text(pathOnly(p.s('url') ?? ''), style: const TextStyle(fontSize: 14)),
          sub: Text('${tr('Links in')} ${Fmt.n(p.n('links_in'))}${clicks ? ' · ${tr('Clicks')} ${Fmt.n(p.n('clicks'))}' : ''}'),
          trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
          onTap: () => openPageView(context, p.s('url') ?? ''),
        );
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Internal links'), trailing: Text('${Fmt.n(r.n('pages_read'))} ${tr(r.n('pages_read') == 1 ? 'page read' : 'pages read')}', style: TextStyle(fontSize: 12, color: c.muted))),
        Quiet(parts.join(' ')),
        for (final p in few) row(p),
        if ((r.n('few_links_count') ?? 0) > few.length)
          Quiet(trf('{sent} of {total}, most clicks first', {'sent': Fmt.n(few.length), 'total': Fmt.n(r.n('few_links_count'))})),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(onPressed: () => setState(() => _linksAll = !_linksAll), child: Text(tr(_linksAll ? 'Show less' : 'Show all pages'))),
          ),
        ),
        if (_linksAll) ...[
          if (r.l('orphans').isNotEmpty) ...[
            SubHead(compact: true, padding: pagesHeadPad, tr('Linked from nowhere')),
            for (final u in r.l('orphans')) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: LinkText('$u', text: pathOnly('$u'))),
          ],
          SubHead(compact: true, padding: pagesHeadPad, tr('Links in per page')),
          GrowingList<Map<String, dynamic>>(items: every, row: (ctx, p, _) => row(p, clicks: false)),
          if ((r.n('pages_read') ?? 0) > every.length) Quiet(trf('{sent} of {total}, fewest links in first', {'sent': Fmt.n(every.length), 'total': Fmt.n(r.n('pages_read'))})),
          if (r['sitemap_cut'] == true) Quiet(tr('Sitemap only partly read: list may be incomplete.')),
        ],
      ]),
    );
  }

  Widget _history(BuildContext context, Map<String, dynamic> s) {
    final c = C.of(context);
    String result(Map<String, dynamic> a) => switch (a.s('status')) {
          'complete' => tr('Complete'),
          'stopped' => tr('Stopped by you'),
          'queued' => tr('Waiting'),
          'running' => tr('Running'),
          'failed' => tr('Failed'),
          _ => a.s('status') ?? '',
        };
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('History'), trailing: Text(s.s('host') ?? '', style: TextStyle(fontSize: 12, color: c.muted))),
        if (_audits.isEmpty) Quiet(tr('No tests yet.'))
        else
          for (final a in _audits)
            RowTile(
              selected: _open?.m('audit').i('id') == a.i('id'),
              title: Text(stampWord(a.s('created_at'))),
              sub: Text('${tr(a['trigger'] == 'monthly' ? 'Automatic' : 'By hand')} · ${Fmt.n(_active(a) && _running != null ? _running!.n('pages_read') : a.n('pages_read'))} ${tr('pages')} · ${result(a)}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (a['score'] != null) Text(Fmt.n(a.n('score')), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                if (a['status'] == 'stopped') Padding(padding: const EdgeInsets.only(left: 6), child: StatusTag(Sev.warn, tr('partial'))),
                if (!_active(a)) Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
              ]),
              onTap: _active(a) ? null : () => _openTest(a.i('id')!),
            ),
      ]),
    );
  }
}

/// A row that opens to show more (the web's details/summary): a title, a line of tags, then its content.
class _Expander extends StatelessWidget {
  const _Expander({required this.title, this.sub, required this.children});
  final String title;
  final Widget? sub;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14),
        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        minTileHeight: 52,
        shape: Border(top: BorderSide(color: c.line)),
        collapsedShape: Border(top: BorderSide(color: c.line)),
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: sub == null ? null : Padding(padding: const EdgeInsets.only(top: 4), child: sub),
        children: children,
      ),
    );
  }
}

/// The same expanding row, for the other Site health parts.
class Expander extends _Expander {
  const Expander({required super.title, super.sub, required super.children});
}

/// An open alert of Site health (health.js bannerHtml): severity, title, what got worse, and Mark as seen.
class AlertBanner extends StatelessWidget {
  const AlertBanner(this.a, {super.key, required this.onSeen});
  final Map<String, dynamic> a;
  final VoidCallback onSeen;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sev = a['severity'] == 'crit' ? Sev.crit : Sev.warn;
    final dt = a.m('detail');
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          StatusTag(sev, tr(severityWords[sev == Sev.crit ? 'crit' : 'warn']!)),
          const Spacer(),
          TextButton.icon(onPressed: onSeen, icon: const Icon(LucideIcons.check, size: 16), label: Text(tr('Mark as seen'))),
        ]),
        const SizedBox(height: 4),
        Text(alertTitle(a, Words.lang, tr), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        if (dt.l('worse').isNotEmpty) ...[
          SubHead(compact: true, tr('What got worse'), padding: const EdgeInsets.only(top: 10, bottom: 4)),
          for (final w in dt.ms('worse'))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text(tr(checkWords[w.s('code')] ?? w.s('code') ?? ''), style: TextStyle(color: c.text2))),
                Text('${Fmt.n(w.n('before'))} → ${Fmt.n(w.n('after'))}', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
              ]),
            ),
        ],
        if (dt.l('site').isNotEmpty) ...[
          SubHead(compact: true, tr("What's wrong"), padding: const EdgeInsets.only(top: 10, bottom: 4)),
          for (final code in dt.l('site')) Text(tr(siteWords['$code'] ?? '$code'), style: TextStyle(color: c.text2)),
        ],
        if (a['kind'] == 'health_failed') Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr("The test couldn't finish. Press Refresh."), style: TextStyle(color: c.text2))),
      ]),
    );
  }

}
