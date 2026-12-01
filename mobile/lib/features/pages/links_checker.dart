import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'common.dart';
import 'health_test.dart';
import 'health_words.dart';

/// Site health → Links checker (design/mockups/mockup.js healthPage, links part): a scan of my own site's links, with
/// progress and Stop, the four groups (broken, couldn't verify, redirect chains, slow), Task per link, CSV export, history.

const _groups = [('broken', 'Broken'), ('unverified', "Couldn't verify"), ('redirect', 'Redirect chains'), ('slow', 'Slow')];
const _rule = 'Checks links on your own sites only, not rankings or backlinks.';
const _limits = 'Reads plain <a> links only.';

bool _activeScan(Map<String, dynamic> s) => s['status'] == 'queued' || s['status'] == 'running';
String _reason(String? r) => tr(r == 'Server error' ? 'Server error: the page failed to answer' : (r ?? ''));

class LinksCheckerView extends ConsumerStatefulWidget {
  const LinksCheckerView({super.key});
  @override
  ConsumerState<LinksCheckerView> createState() => _LinksCheckerViewState();
}

class _LinksCheckerViewState extends ConsumerState<LinksCheckerView> {
  bool _ready = false;
  String? _failed;
  List<Map<String, dynamic>> _sites = [], _scans = [];
  int? _siteId;
  Map<String, dynamic>? _open, _running;
  bool _stopping = false, _starting = false;
  String _group = 'broken';
  String _q = '';
  StreamSubscription<Map<String, dynamic>>? _follow;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _follow?.cancel();
    super.dispose();
  }

  Map<String, dynamic>? get _site => _sites.where((s) => s.i('id') == _siteId).firstOrNull;

  Future<void> _load({bool openLatest = true}) async {
    try {
      _sites = asMap(await Api.instance.get('links/sites')).ms('sites');
      _siteId = startSite(ref, _sites, _siteId);
      await _history(openLatest: openLatest);
      _failed = null;
    } on ApiError catch (e) {
      _failed = e.message;
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _history({bool openLatest = true}) async {
    _follow?.cancel();
    final id = _siteId;
    if (id == null) {
      _scans = [];
      return;
    }
    _scans = asMap(await Api.instance.get('links/sites/$id/scans')).ms('scans');
    final running = _scans.where(_activeScan).firstOrNull;
    if (running != null) {
      _running = running;
      _stopping = running.y('stop_requested');
      _poll(running.i('id')!);
      return;
    }
    _running = null;
    _stopping = false;
    if (openLatest) _open = _scans.isEmpty ? null : asMap(await Api.instance.get('links/scans/${_scans.first.i('id')}'));
  }

  void _poll(int id) {
    _follow?.cancel();
    _follow = poll('links/scans/$id', done: (d) => !_activeScan(asMap(d['scan'])), first: const Duration(milliseconds: 900), slowest: const Duration(seconds: 10)).listen((d) async {
      if (!mounted) return;
      final s = d.m('scan');
      if (_activeScan(s)) {
        setState(() => _running = s);
        return;
      }
      _running = null;
      _stopping = false;
      _open = d;
      await _history(openLatest: false);
      if (!mounted) return;
      setState(() {});
      toast(context, tr(s['status'] == 'complete' ? 'Links check finished' : s['status'] == 'stopped' ? 'Links check stopped' : 'Links check failed'));
    }, onError: (Object e) {
      if (mounted) toast(context, e is ApiError ? e.message : '$e');
    });
  }

  Future<void> _run() async {
    final s = _site;
    if (s == null || _starting) return;
    setState(() => _starting = true);
    try {
      final r = asMap(await Api.instance.post('links/scan', {'site_id': s.i('id'), 'check_external': s['check_external'] == true}));
      final id = r.i('scan_id')!;
      _running = {'id': id, 'status': 'queued', 'pages_read': 0, 'pages_not_read': 0, 'links_checked': 0};
      _scans = asMap(await Api.instance.get('links/sites/${s.i('id')}/scans')).ms('scans');
      _poll(id);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _stop() async {
    final id = _running?.i('id');
    if (id == null) return;
    setState(() => _stopping = true);
    try {
      await Api.instance.post('links/scans/$id/stop');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _stopping = false);
      toast(context, e.message);
    }
  }

  Future<void> _save(Map<String, Object?> patch) async {
    final id = _siteId;
    final before = _site;
    setState(() => _sites = [for (final x in _sites) x.i('id') == id ? {...x, ...patch} : x]);
    try {
      final r = asMap(await Api.instance.patch('links/sites/$id', patch));
      if (mounted) setState(() => _sites = [for (final x in _sites) x.i('id') == id ? {...x, ...r} : x]);
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _sites = [for (final x in _sites) x.i('id') == id ? before! : x]);
      toast(context, e.message);
    }
  }

  Future<void> _openScan(int id) async {
    try {
      final d = asMap(await Api.instance.get('links/scans/$id'));
      if (mounted) setState(() => _open = d);
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _delete(Map<String, dynamic> s) async {
    final ok = await confirmAction(context, title: tr('Delete this check?'), detail: stampWord(s.s('created_at')), confirm: tr('Delete'), danger: true);
    if (!ok) return;
    try {
      await Api.instance.delete('links/scans/${s.i('id')}');
      if (_open?.m('scan').i('id') == s.i('id')) _open = null;
      await _history(openLatest: _open == null);
      if (mounted) setState(() {});
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _addSite() async {
    final address = await askText(context, title: tr('Add a site'), label: tr('Website address'), hint: 'https://example.com', keyboard: TextInputType.url, confirm: 'Add');
    if (address == null || address.isEmpty || !mounted) return;
    try {
      final s = asMap(await Api.instance.post('sites', {'address': address, 'kind': 'own'}));
      await ref.read(sessionProvider.notifier).refreshBoot();
      _siteId = s.i('id');
      await _load();
      if (mounted) toast(context, trf('{host} added', {'host': s.s('host') ?? address}));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (!_ready) return const Loading();
    final canEdit = ref.watch(accessProvider).canEdit('health');
    final admin = ref.watch(accessProvider).canAdmin();
    if (_sites.isEmpty && _failed != null) {
      return Empty(tr("The server didn't answer"), detail: '$_failed. ${tr('Wait a moment, then try again.')}', action: tr('Try again'), onAction: () {
        setState(() => _ready = false);
        _load();
      }, icon: LucideIcons.wifiOff);
    }
    if (_sites.isEmpty) {
      return Empty(tr('No sites yet'), detail: tr('Add your site, then check its links.'), action: admin ? tr('Add a site') : null, onAction: _addSite, icon: LucideIcons.globe);
    }
    final s = _site!;
    final busy = _running != null;
    final weekly = s['weekly'] == true
        ? (s.s('next_check_at') != null ? '${tr('Next check')}: ${dayWord(s.s('next_check_at'))}' : tr('First check: next weekly run'))
        : tr('Only when you press Run');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoteBox(tr(_rule)),
      Panel(
        padding: const EdgeInsets.only(top: 12, bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: SitePickButton(
              host: s.s('host') ?? '',
              enabled: !busy,
              onTap: () async {
                final pick = await pickHealthSite(context, _sites, _siteId);
                if (pick == null || pick == _siteId) return;
                setState(() {
                  _siteId = pick;
                  _open = null;
                  _ready = false;
                });
                _load();
              },
            ),
          ),
          if (canEdit)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: FilledButton.icon(onPressed: busy || _starting ? null : _run, icon: const Icon(LucideIcons.refreshCw, size: 16), label: Text(tr('Run check'))),
            ),
          Quiet(tr(wholeSiteWords), padding: const EdgeInsets.fromLTRB(14, 8, 14, 0)),
          SwitchLine(label: tr('Check outgoing links'), sub: tr('one request each, pages never read'), value: s['check_external'] == true, onChanged: !canEdit || busy ? null : (v) => _save({'check_external': v})),
          SwitchLine(label: tr('Check weekly'), sub: weekly, value: s['weekly'] == true, onChanged: !canEdit ? null : (v) => _save({'weekly': v})),
          Row(children: [
            Expanded(child: Quiet(tr(_limits), padding: const EdgeInsets.fromLTRB(14, 4, 4, 0))),
            TapTip(message: tr("Images and links added by JavaScript aren't checked."), child: Padding(padding: const EdgeInsets.all(10), child: Icon(LucideIcons.info, size: 16, color: c.muted))),
          ]),
          if (admin) Padding(padding: const EdgeInsets.only(left: 4), child: Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _addSite, child: Text(tr('Add a site'))))),
        ]),
      ),
      if (busy) _progress(canEdit),
      if (_open != null) ..._result(context, _open!),
      _historyCard(context, s, canEdit),
    ]);
  }

  Widget _progress(bool canEdit) {
    final s = _running!;
    final read = s.n('pages_read') ?? 0, left = s.n('pages_not_read') ?? 0;
    final outside = (s.n('external_left') ?? 0) > 0;
    final outsideDone = (s.n('links_checked') ?? 0) - read;
    final paused = s['paused_until'] != null;
    final text = _stopping
        ? tr('Stopping after this request…')
        : paused
            ? tr(budgetPauseWords)
            : s['status'] == 'queued'
                ? tr('Waiting to start…')
                : outside
                    ? '${tr('Checking outgoing links')}: ${Fmt.n(s.n('external_left'))} ${tr('left')}'
                    : readingWords(read, left);
    return JobProgress(
      text: text,
      sub: paused ? readingWords(read, left) : '${Fmt.n(s.n('links_checked') ?? 0)} ${tr('links checked')}. ${tr('Keeps going if you leave.')}',
      share: outside ? outsideDone / (outsideDone + (s.n('external_left') ?? 0)).clamp(1, double.infinity) : read / (read + left).clamp(1, double.infinity),
      paused: paused,
      stopping: _stopping,
      onStop: canEdit ? _stop : null,
    );
  }

  List<Widget> _result(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    final scan = d.m('scan'), counts = d.m('counts');
    final issues = d.ms('issues');
    final notes = <(Sev, String)>[
      if (scan['status'] == 'failed') (Sev.crit, scan.s('error') != null ? tr(scan.s('error')!) : tr('Scan failed.')),
      if (scan['stop_reason'] == 'user') (Sev.warn, '${tr('Stopped by you after')} ${Fmt.n(scan.n('pages_read'))} ${tr(scan.n('pages_read') == 1 ? 'page' : 'pages')}. ${tr('Scan incomplete.')}'),
      if ((scan.n('skipped_robots') ?? 0) > 0) (Sev.info, '${tr('skipped by robots.txt')}: ${Fmt.n(scan.n('skipped_robots'))}'),
      if ((scan.n('too_large') ?? 0) > 0) (Sev.info, '${tr('too large to read')}: ${Fmt.n(scan.n('too_large'))}'),
      if ((scan.n('external_not_checked') ?? 0) > 0) (Sev.info, '${tr('outgoing links not checked')}: ${Fmt.n(scan.n('external_not_checked'))}'),
    ];
    final q = _q.toLowerCase();
    final found = issues.where((i) => q.isEmpty || [i.s('target_url'), i.s('final_url'), _reason(i.s('reason')), ...i.l('pages').map((p) => '$p')].whereType<String>().any((x) => x.toLowerCase().contains(q))).toList();
    var list = found.where((i) => i['category'] == _group).toList();
    final byReason = _group == 'broken' || _group == 'unverified';
    final reasonCount = <String, int>{};
    String key(Map<String, dynamic> i) => '${_reason(i.s('reason'))} · ${i.s('status_code') ?? ''}';
    if (byReason) {
      for (final i in list) {
        reasonCount[key(i)] = (reasonCount[key(i)] ?? 0) + 1;
      }
      final rank = reasonCount.keys.toList()..sort((a, b) => reasonCount[b]!.compareTo(reasonCount[a]!));
      list = [...list]..sort((a, b) => rank.indexOf(key(a)).compareTo(rank.indexOf(key(b))));
    }
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    final groupName = tr(_groups.firstWhere((g) => g.$1 == _group).$2);
    final rows = <Widget>[];
    String? last;
    for (final i in list) {
      if (byReason && key(i) != last) {
        final n = reasonCount[key(i)] ?? 0;
        rows.add(Container(
          color: c.sunk,
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
          child: Text('${_reason(i.s('reason'))}${i['status_code'] != null ? ' · ${i['status_code']}' : ''}${n > 1 ? '  ×${Fmt.n(n)}' : ''}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text2)),
        ));
      }
      last = key(i);
      rows.add(_issueRow(context, i, groupName, byReason, canTask));
      rows.add(Divider(height: 1, color: c.line));
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(scan.s('host') ?? _site?.s('host') ?? '', style: Theme.of(context).textTheme.titleLarge),
          Text(
            '${stampWord(scan.s('created_at'))} · ${tr(scan['trigger'] == 'weekly' ? 'Weekly check' : 'Run by hand')} · ${Fmt.n(scan.n('pages_read'))} ${tr(scan.n('pages_read') == 1 ? 'page read' : 'pages read')} · ${Fmt.n(scan.n('links_checked'))} ${tr('links checked')}',
            style: TextStyle(fontSize: 12.5, color: c.text2),
          ),
        ]),
      ),
      for (final n in notes) NoteBox(n.$2, sev: n.$1),
      KpiGrid([
        for (final g in _groups)
          Kpi(
            label: tr(g.$2), value: Fmt.n(counts.n(g.$1) ?? 0), selected: _group == g.$1, warn: g.$1 == 'broken' && (counts.n(g.$1) ?? 0) > 0,
            onTap: () => setState(() => _group = g.$1),
          ),
      ]),
      if (issues.length > 10 || _q.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search links'), onChanged: (v) => setState(() => _q = v.trim()))),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead('$groupName · ${Fmt.n(list.length)}',
              trailing: TextButton.icon(
                onPressed: () => downloadFile('links/scans/${scan.i('id')}/export.csv', filename: 'links-scan-${scan.i('id')}.csv'),
                icon: const Icon(LucideIcons.download, size: 16),
                label: Text(tr('Export CSV')),
              )),
          if (list.isEmpty) Quiet(tr(_q.isNotEmpty ? 'No link matches.' : 'None found.')) else ...rows,
        ]),
      ),
    ];
  }

  Widget _issueRow(BuildContext context, Map<String, dynamic> i, String groupName, bool byReason, bool canTask) {
    final c = C.of(context);
    final pages = [for (final p in i.l('pages')) '$p'];
    final target = i.s('target_url') ?? '';
    final finalUrl = i.s('final_url');
    final showFinal = finalUrl != null && !(i.s('reason') ?? '').contains(finalUrl);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LinkText(target),
              if (showFinal) Text('→ ${bareUrl(finalUrl)}', style: TextStyle(fontSize: 12.5, color: c.text2)),
              if (!byReason)
                Text('${i['status_code'] != null ? '${i['status_code']} · ' : ''}${_reason(i.s('reason'))}', style: TextStyle(fontSize: 12.5, color: c.text2)),
            ]),
          ),
          if (canTask)
            IconButton(
              tooltip: tr('Task'),
              icon: const Icon(LucideIcons.squareCheck, size: 18),
              onPressed: () => _task(i, groupName),
            ),
        ]),
        const SizedBox(height: 4),
        Text(tr('Linking page'), style: TextStyle(fontSize: 12, color: c.muted)),
        if (pages.isEmpty) Text(tr('The start page'), style: TextStyle(fontSize: 13, color: c.text2))
        else ...[
          LinkText(pages.first, size: 12.5),
          if (pages.length > 1)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                minTileHeight: 40,
                title: Text('${tr('and')} ${Fmt.n(pages.length - 1)} ${tr(pages.length == 2 ? 'more page' : 'more pages')}', style: TextStyle(fontSize: 12.5, color: c.text2)),
                children: [for (final p in pages.skip(1)) LinkText(p, size: 12.5)],
              ),
            ),
        ],
      ]),
    );
  }

  void _task(Map<String, dynamic> i, String group) {
    final host = _site?.s('host');
    final target = bareUrl(i.s('target_url') ?? '');
    final pages = [for (final p in i.l('pages')) bareUrl('$p')];
    final onPages = pages.isNotEmpty ? '${tr('Found on')}: ${pages.take(10).join(', ')}${pages.length > 10 ? ' +${pages.length - 10}' : ''}' : tr('The start page');
    final full = i.s('target_url') ?? '';
    showNewTask(context, ref,
        siteId: _siteId,
        title: '$group: $target',
        about: TaskAbout(main: 'technical', items: [
          {'kind': 'technical', 'ref': 'link:$full'.substring(0, 'link:$full'.length.clamp(0, 500)), 'label': '${tr('Broken link')}: $full'.substring(0, '${tr('Broken link')}: $full'.length.clamp(0, 300))},
        ], source: {
          'type': 'link', 'label': '$group · $target', 'host': host,
          'facts': [if (i['status_code'] != null) '${tr('Status')} ${i['status_code']}', _reason(i.s('reason')), onPages].where((f) => f.isNotEmpty).toList(),
        }));
  }

  Widget _historyCard(BuildContext context, Map<String, dynamic> s, bool canEdit) {
    final c = C.of(context);
    String result(Map<String, dynamic> x) => tr(switch (x.s('status')) { 'queued' => 'Waiting', 'running' => 'Running', 'complete' => 'Complete', 'stopped' => 'Stopped', _ => 'Failed' });
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('History'), trailing: Text(s.s('host') ?? '', style: TextStyle(fontSize: 12, color: c.muted))),
        if (_scans.isEmpty) Quiet(tr('No checks yet.'))
        else
          for (final x in _scans)
            RowTile(
              selected: _open?.m('scan').i('id') == x.i('id'),
              title: Text(stampWord(x.s('created_at'))),
              sub: Text('${tr(x['trigger'] == 'weekly' ? 'Weekly check' : 'Run by hand')} · ${Fmt.n(_activeScan(x) && _running != null ? _running!.n('pages_read') : x.n('pages_read'))} ${tr('pages')} · ${result(x)}'),
              below: Facts([
                for (final g in _groups)
                  Text('${tr(g.$2)} ${Fmt.n(x.m('counts').n(g.$1) ?? 0)}', style: TextStyle(fontSize: 12.5, color: g.$1 == 'broken' && (x.m('counts').n(g.$1) ?? 0) > 0 ? c.down : c.text2)),
              ]),
              trailing: _activeScan(x) || !canEdit
                  ? null
                  : IconButton(tooltip: '${tr('Delete')}: ${stampWord(x.s('created_at'))}', icon: const Icon(LucideIcons.trash2, size: 18), onPressed: () => _delete(x)),
              onTap: _activeScan(x) ? null : () => _openScan(x.i('id')!),
            ),
      ]),
    );
  }
}
