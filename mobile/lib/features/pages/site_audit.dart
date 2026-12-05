import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'common.dart';
import 'health_test.dart' show Expander;

/// Site health → Site audit (design/mockups/site-audit.js): a whole-site crawl of a site in the app or any address pasted
/// in. Start form, progress phases with Stop, facts, problems by group with Show pages, every page (server-paged, sorted,
/// filtered, searched) opening its detail page, earlier audits, delete, CSV export.

const _another = 'url';
const _answerWords = {
  'redirect': 'Redirect', 'left_scope': 'Redirects away', 'too_many_redirects': 'Too many redirects', 'robots': 'Blocked by robots.txt', 'blocked': 'Refused',
  'not_html': 'Not a page', 'too_large': 'Too large', 'network_error': 'No answer', 'rate_limited': 'Asked to slow down',
};
const _phaseWords = {'crawl': 'Reading pages', 'sitemap': 'Reading the sitemap', 'images': 'Checking image sizes', 'done': 'Judging'};
const _sevWords = {'crit': 'Critical', 'warn': 'Warning', 'info': 'Info'};
const _answerFilters = [('', 'All addresses'), ('indexable', 'Indexable pages'), ('ok', 'Pages that answered'), ('redirect', 'Redirects'), ('error', 'Errors'), ('other', 'Not read')];

bool _isActive(Map<String, dynamic>? a) => a != null && (a['status'] == 'queued' || a['status'] == 'running');

final _catalogueReq = Req('site-audits');

/// A check's words and severity from the catalogue (/api/site-audits checks).
String auditLabel(Map<String, dynamic> checks, String code) => tr(checks.m(code).s('label') ?? code);
String auditSev(Map<String, dynamic> checks, String code) => checks.m(code).s('severity') ?? 'info';
String worstOf(Map<String, dynamic> checks, List<String> codes) =>
    codes.any((c) => auditSev(checks, c) == 'crit') ? 'crit' : codes.any((c) => auditSev(checks, c) == 'warn') ? 'warn' : codes.isNotEmpty ? 'info' : 'good';

String fmtBytes(num? n) => n == null ? '—' : n >= 1e6 ? '${Fmt.n(n / 1e6, decimals: 1)} MB' : '${Fmt.n((n / 1000).round().clamp(1, 1 << 31))} KB';

class SiteAuditView extends ConsumerStatefulWidget {
  const SiteAuditView({super.key});
  @override
  ConsumerState<SiteAuditView> createState() => _SiteAuditViewState();
}

class _SiteAuditViewState extends ConsumerState<SiteAuditView> {
  bool _ready = false;
  String? _failed;
  List<Map<String, dynamic>> _audits = [], _targets = [], _areas = [];
  Map<String, dynamic> _checks = {};
  List<num> _choices = [100, 500, 2000, 10000];
  num _otherPages = 500;
  String? _pick;
  final _url = TextEditingController();
  String _pages = 'default';
  bool _starting = false, _stopping = false;
  String? _startError;
  int? _openId;
  Timer? _timer;
  // All pages
  List<Map<String, dynamic>> _rows = [];
  int _total = 0, _page = 1;
  bool _rowsLoading = false;
  String? _rowsFailed, _rowsFor;
  String _issue = '', _area = '', _answer = '', _q = '';
  SortState _sort = const SortState('issues', true);
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _typing?.cancel();
    _url.dispose();
    super.dispose();
  }

  Map<String, dynamic>? get _open => _audits.where((a) => a.i('id') == _openId).firstOrNull;

  Future<void> _load() async {
    try {
      final a = asMap(await Api.instance.get('site-audits'));
      ref.invalidate(apiGet(_catalogueReq));
      _audits = a.ms('audits');
      _targets = a.ms('targets');
      _areas = a.ms('areas');
      _checks = a.m('checks');
      _choices = [for (final c in a.l('page_choices')) if (asNum(c) != null) asNum(c)!];
      _otherPages = a.n('other_sites_pages') ?? _otherPages;
      if (_pick == null) {
        final host = ref.read(siteHostProvider);
        final here = _targets.where((x) => x.s('host') == host).firstOrNull ?? _targets.where((x) => x['kind'] == 'own').firstOrNull ?? _targets.firstOrNull;
        _pick = here == null ? _another : '${here.i('id')}';
      }
      if (_open == null) _openId = _audits.firstOrNull?.i('id');
      _failed = null;
    } on ApiError catch (e) {
      _failed = e.message;
    }
    if (!mounted) return;
    setState(() => _ready = true);
    _follow();
    if (_open != null && !_isActive(_open)) _loadRows();
  }

  void _follow() {
    _timer?.cancel();
    final a = _open;
    if (!_isActive(a)) return;
    _timer = Timer(const Duration(seconds: 2), () async {
      if (!mounted) return;
      try {
        final audit = asMap(await Api.instance.get('site-audits/${a!.i('id')}')).m('audit');
        if (!mounted) return;
        setState(() => _audits = [for (final x in _audits) x.i('id') == audit.i('id') ? audit : x]);
        if (!_isActive(audit)) {
          _stopping = false;
          _rowsFor = null;
          _loadRows();
          return;
        }
      } catch (_) {/* the next tick asks again */}
      _follow();
    });
  }

  Map<String, Object?> _filters() => {'q': _q, 'issue': _issue, 'area': _area, 'answer': _answer};

  Future<void> _loadRows({bool more = false}) async {
    final a = _open;
    if (a == null || _isActive(a) || a['status'] == 'failed') return;
    final page = more ? _page + 1 : 1;
    final query = {'page': page, 'size': 50, 'sort': _sort.id, 'dir': _sort.descending ? 'desc' : 'asc', ..._filters()};
    final want = '${a.i('id')}?$query';
    if (_rowsFor == want) return;
    _rowsFor = want;
    setState(() => _rowsLoading = true);
    try {
      final r = asMap(await Api.instance.get('site-audits/${a.i('id')}/pages', query: query));
      if (_rowsFor != want || !mounted) return;
      setState(() {
        _rows = more ? [..._rows, ...r.ms('rows')] : r.ms('rows');
        _total = r.i('total') ?? 0;
        _page = page;
        _rowsFailed = null;
      });
    } on ApiError catch (e) {
      if (_rowsFor == want && mounted) {
        setState(() {
          _rowsFailed = e.message;
          _rowsFor = null;
        });
      }
    }
    if (mounted) setState(() => _rowsLoading = false);
  }

  void _refilter() {
    _rowsFor = null;
    _loadRows();
  }

  Future<void> _start() async {
    setState(() => _startError = null);
    final body = <String, Object?>{};
    if (_pick == _another) {
      if (_url.text.trim().isEmpty) {
        setState(() => _startError = tr('Enter the address.'));
        return;
      }
      body['url'] = _url.text.trim();
    } else {
      body['site_id'] = int.parse(_pick!);
    }
    if (_pages != 'default') body['max_pages'] = _pages == 'all' ? null : int.parse(_pages);
    setState(() => _starting = true);
    try {
      final r = asMap(await Api.instance.post('site-audits', body));
      _openId = r.i('audit_id');
      _rows = [];
      _total = 0;
      _rowsFor = null;
      _issue = _area = _answer = _q = '';
      if (mounted) toast(context, tr('Audit started'));
      _starting = false;
      await _load();
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _startError = tr(e.message);
        });
      }
    }
  }

  Future<void> _stop() async {
    final a = _open;
    if (a == null) return;
    setState(() => _stopping = true);
    try {
      await Api.instance.post('site-audits/${a.i('id')}/stop');
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _stopping = false);
      toast(context, e.message);
    }
  }

  Future<void> _delete() async {
    final a = _open;
    if (a == null) return;
    final ok = await confirmAction(context, title: tr('Delete this audit'), detail: '${a.s('host')} · ${dayWord(a.s('finished_at') ?? a.s('created_at'))}', confirm: tr('Delete'), danger: true);
    if (!ok) return;
    try {
      await Api.instance.delete('site-audits/${a.i('id')}');
      _openId = null;
      _rows = [];
      _rowsFor = null;
      await _load();
      if (mounted) toast(context, tr('Audit deleted'));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) return const Loading(blocks: 3);
    if (_failed != null) {
      return Failed(ApiError(_failed!), onRetry: () {
        setState(() {
          _ready = false;
          _failed = null;
        });
        _load();
      });
    }
    final a = _open;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ref.watch(accessProvider).canEdit('health')) _startCard(context),
      if (a == null) Empty(tr('No audit yet'), detail: tr('Pick a website above and press Run audit.'), icon: LucideIcons.scanSearch)
      else if (_isActive(a)) ...[
        JobProgress(
          text: a['paused_until'] != null
              ? '${a.s('host')}: ${tr("today's reading budget is used up. It carries on tomorrow.")}'
              : '${a.s('host')}: ${tr(_phaseWords[a.s('phase')] ?? 'Reading pages')}… ${Fmt.n(a.n('pages_read'))} ${tr(a.n('pages_read') == 1 ? 'page read' : 'pages read')}'
                  '${a['phase'] == 'crawl' && (a.n('pages_not_read') ?? 0) > 0 ? ', ${Fmt.n(a.n('pages_not_read'))} ${tr('waiting')}' : ''}',
          sub: tr('Keeps going if you leave.'),
          share: a['phase'] == 'crawl' ? (a.n('pages_read') ?? 0) / ((a.n('pages_read') ?? 0) + (a.n('pages_not_read') ?? 0)).clamp(1, double.infinity) : a['phase'] == 'images' ? .95 : .9,
          paused: a['paused_until'] != null,
          stopping: _stopping || a.y('stop_requested'),
          onStop: ref.watch(accessProvider).canEdit('health') ? _stop : null,
        ),
        if (_audits.length > 1) _historyPicker(context),
      ] else ...[
        _facts(context, a),
        if (a['status'] != 'failed') ...[_problems(context, a), _table(context, a)],
      ],
    ]);
  }

  Widget _startCard(BuildContext context) {
    final c = C.of(context);
    final own = _targets.where((x) => x['kind'] == 'own').toList(), rivals = _targets.where((x) => x['kind'] != 'own').toList();
    final picked = _targets.where((x) => '${x.i('id')}' == _pick).firstOrNull;
    final defaultWords = picked?['kind'] == 'own' ? tr('Whole site') : '${tr('Up to')} ${Fmt.n(_otherPages)}';
    final running = picked == null ? null : _audits.where((a) => _isActive(a) && a.s('host') == picked.s('host')).firstOrNull;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SubHead(compact: true, tr('Audit a website'), padding: const EdgeInsets.fromLTRB(0, 10, 0, 8)),
        DropdownButtonFormField<String>(
          initialValue: _pick,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('Website')),
          items: [
            for (final x in own) DropdownMenuItem(value: '${x.i('id')}', child: Row(children: [DomainLogo(x.s('host') ?? '', them: false, size: 18), const SizedBox(width: 8), Flexible(child: Text(x.s('host') ?? '', overflow: TextOverflow.ellipsis))])),
            for (final x in rivals) DropdownMenuItem(value: '${x.i('id')}', child: Row(children: [DomainLogo(x.s('host') ?? '', size: 18), const SizedBox(width: 8), Flexible(child: Text('${x.s('host')} · ${tr('Competitors')}', overflow: TextOverflow.ellipsis))])),
            DropdownMenuItem(value: _another, child: Text(tr('Another address…'))),
          ],
          onChanged: (v) => setState(() {
            _pick = v;
            _pages = 'default';
            _startError = null;
          }),
        ),
        if (_pick == _another) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: InputDecoration(labelText: tr('Address'), hintText: 'https://example.com/', errorText: _startError),
            onChanged: (_) {
              if (_startError != null) setState(() => _startError = null);
            },
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _pages,
          decoration: InputDecoration(labelText: tr('Pages')),
          items: [
            DropdownMenuItem(value: 'default', child: Text(defaultWords)),
            for (final n in _choices) DropdownMenuItem(value: '${n.toInt()}', child: Text('${tr('Up to')} ${Fmt.n(n)}')),
            if (picked?['kind'] != 'own') DropdownMenuItem(value: 'all', child: Text(tr('Whole site'))),
          ],
          onChanged: (v) => setState(() => _pages = v ?? 'default'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _starting || running != null ? null : _start,
          icon: const Icon(LucideIcons.scanSearch, size: 16),
          label: Text(tr(_starting ? 'Starting…' : running != null ? 'Running…' : 'Run audit')),
        ),
        if (_startError != null && _pick != _another) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_startError!, style: TextStyle(color: c.down))),
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr("Reads every page the links reach, then the sitemap. Follows robots.txt. JavaScript isn't run."), style: TextStyle(fontSize: 12.5, color: c.muted))),
      ]),
    );
  }

  Widget _historyPicker(BuildContext context) {
    String word(Map<String, dynamic> a) => a['status'] == 'stopped'
        ? tr('stopped')
        : a['status'] == 'failed'
            ? tr('failed')
            : _isActive(a)
                ? tr('running')
                : '${Fmt.n(a.n('pages_read'))} ${tr('pages')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
        icon: const Icon(LucideIcons.history, size: 16),
        label: Text(tr('Earlier audits')),
        onPressed: () async {
          final pick = await pickOne<int>(context, title: tr('Earlier audits'), current: _openId, options: [
            for (final a in _audits) (a.i('id')!, '${a.s('host')} · ${dayWord(a.s('finished_at') ?? a.s('created_at'))} · ${word(a)}'),
          ]);
          if (pick == null || pick == _openId) return;
          setState(() {
            _openId = pick;
            _rows = [];
            _total = 0;
            _rowsFor = null;
            _issue = _area = _answer = _q = '';
          });
          _follow();
          _loadRows();
        },
      ),
    );
  }

  Widget _facts(BuildContext context, Map<String, dynamic> a) {
    final c = C.of(context);
    final s = a.m('summary');
    final problems = s.n('pages_with_problems') ?? 0;
    final state = a['status'] == 'stopped'
        ? StatusTag(Sev.warn, tr('Stopped: what was read'))
        : a['status'] == 'failed'
            ? StatusTag(Sev.crit, tr('Failed'))
            : a.y('stopped_at_limit')
                ? StatusTag(Sev.info, tr('Page limit reached'))
                : null;
    final limit = a['max_pages'] != null ? '${tr('Up to')} ${Fmt.n(a.n('max_pages'))} ${tr('pages')}' : tr('Whole site');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
        child: Row(children: [
          DomainLogo(a.s('host') ?? '', them: false),
          const SizedBox(width: 8),
          Expanded(child: LinkText(a.s('start_url') ?? '', text: a.s('host'), mono: false, size: 17)),
          if (ref.watch(accessProvider).canEdit('health'))
            IconButton(tooltip: tr('Delete this audit'), icon: const Icon(LucideIcons.trash2, size: 18), onPressed: _delete),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ?state,
          Text('${stampWord(a.s('finished_at') ?? a.s('created_at'))} · $limit${(a.n('skipped_robots') ?? 0) > 0 ? ' · ${Fmt.n(a.n('skipped_robots'))} ${tr('blocked by robots.txt')}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        ]),
      ),
      if (_audits.length > 1) _historyPicker(context),
      if (a['status'] == 'failed')
        NoteBox(tr(a.s('error') ?? 'No page could be read.'), sev: Sev.crit)
      else
        KpiGrid([
          Kpi(label: tr('With problems'), value: Fmt.n(problems), warn: problems > 0, sub: Text(tr('pages with a critical or warning problem'))),
          Kpi(label: tr('Addresses'), value: Fmt.n(s.n('pages') ?? a.n('pages_read')), sub: Text('${Fmt.n(s.n('html_pages') ?? 0)} ${tr('pages')} · ${Fmt.n(s.n('indexable') ?? 0)} ${tr('indexable')}')),
          Kpi(label: tr('Deepest page'), value: Fmt.n(s.n('deepest') ?? 0), sub: Text(tr('clicks from the start'))),
          Kpi(label: tr('In the sitemap'), value: Fmt.n(s.n('in_sitemap') ?? 0), sub: (s.n('images_checked') ?? 0) > 0 ? Text('${Fmt.n(s.n('images_checked'))} ${tr('images checked')}') : null),
        ]),
    ]);
  }

  Widget _problems(BuildContext context, Map<String, dynamic> a) {
    final c = C.of(context);
    final counts = a.m('summary').m('counts');
    const rank = {'crit': 0, 'warn': 1, 'info': 2, 'good': 3};
    List<String> codesOf(Map<String, dynamic> area) => [for (final x in area.l('checks')) '$x'];
    final areas = [..._areas]..sort((x, y) => rank[worstOf(_checks, codesOf(x).where((k) => (counts.n(k) ?? 0) > 0).toList())]!
        .compareTo(rank[worstOf(_checks, codesOf(y).where((k) => (counts.n(k) ?? 0) > 0).toList())]!));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Problems'), trailing: Text(tr('Open a group, then Show pages'), style: TextStyle(fontSize: 12, color: c.muted))),
        for (final area in areas)
          () {
            final found = codesOf(area).where((k) => (counts.n(k) ?? 0) > 0).toList();
            final clean = codesOf(area).where((k) => (counts.n(k) ?? 0) == 0).toList();
            final worst = worstOf(_checks, found);
            final types = area['key'] == 'schema' ? a.m('summary').m('schema_types').entries.toList() : <MapEntry<String, dynamic>>[];
            return Expander(
              title: tr(area.s('label') ?? ''),
              sub: Wrap(spacing: 8, children: [
                worst == 'good' ? StatusTag(Sev.good, tr('None found')) : StatusTag(sevOf(worst), tr(_sevWords[worst]!)),
                if (found.isNotEmpty) Text('${Fmt.n(found.length)} ${tr(found.length == 1 ? 'problem' : 'problems')}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ]),
              children: [
                if (types.isNotEmpty) Text('${tr('Found')}: ${types.map((e) => '${e.key} ${Fmt.n(asNum(e.value))}').join(' · ')}', style: TextStyle(fontSize: 12.5, color: c.text2)),
                for (final k in found)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(auditLabel(_checks, k), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 3),
                          Wrap(spacing: 6, children: [
                            StatusTag(sevOf(auditSev(_checks, k)), tr(_sevWords[auditSev(_checks, k)]!)),
                            Text('${Fmt.n(counts.n(k))} ${tr(counts.n(k) == 1 ? 'page' : 'pages')}', style: TextStyle(fontSize: 12.5, color: c.text2)),
                          ]),
                        ]),
                      ),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _issue = _issue == k ? '' : k;
                            _area = '';
                          });
                          _refilter();
                        },
                        child: Text(tr(_issue == k ? 'Clear' : 'Show pages')),
                      ),
                    ]),
                  ),
                if (clean.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('${tr('No problem')}: ${clean.map((k) => auditLabel(_checks, k)).join(' · ')}', style: TextStyle(fontSize: 12.5, color: c.muted)),
                  ),
              ],
            );
          }(),
      ]),
    );
  }

  Widget _table(BuildContext context, Map<String, dynamic> a) {
    final c = C.of(context);
    final chip = _issue.isNotEmpty ? auditLabel(_checks, _issue) : _area.isNotEmpty ? tr(_areas.where((x) => x['key'] == _area).firstOrNull?.s('label') ?? _area) : null;
    final params = {for (final e in _filters().entries) if (e.value != '') e.key: e.value};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        child: Row(children: [
          Expanded(child: Text('${tr('All pages')} · ${Fmt.n(_total)}', style: Theme.of(context).textTheme.titleMedium)),
          TextButton.icon(
            onPressed: () => downloadFile('site-audits/${a.i('id')}/export', query: params, filename: 'site-audit-${a.s('host')}.csv'),
            icon: const Icon(LucideIcons.download, size: 16),
            label: Text(tr('Export CSV')),
          ),
        ]),
      ),
      ChipRow(
        items: [for (final f in _answerFilters) ChipItem(f.$1, tr(f.$2))],
        selected: _answer,
        onSelect: (v) {
          setState(() => _answer = v);
          _refilter();
        },
      ),
      if (chip != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              label: Text(chip),
              selected: true,
              onDeleted: () {
                setState(() => _issue = _area = '');
                _refilter();
              },
              deleteButtonTooltipMessage: tr('Clear the problem filter'),
            ),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(
            child: SearchField(
              hint: tr('Search addresses, titles, H1'),
              onChanged: (v) {
                _typing?.cancel();
                _typing = Timer(const Duration(milliseconds: 350), () {
                  _q = v.trim();
                  _refilter();
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          SortButton(
            options: const [
              SortOption('issues', 'Problems'), SortOption('url', 'Address', descending: false), SortOption('status', 'Status', descending: false),
              SortOption('title', 'Title', descending: false), SortOption('words', 'Words'), SortOption('depth', 'Clicks', descending: false),
              SortOption('links_in', 'Links in'), SortOption('seconds', 'Seconds'), SortOption('bytes', 'Size'), SortOption('title_len', 'Title length'), SortOption('meta_len', 'Meta length'),
            ],
            value: _sort,
            onChanged: (v) {
              setState(() => _sort = v);
              _refilter();
            },
          ),
        ]),
      ),
      if (_rowsFailed != null)
        Failed(ApiError(_rowsFailed!), onRetry: _refilter)
      else if (_rowsLoading && _rows.isEmpty)
        const Loading(blocks: 2)
      else if (_total == 0)
        Empty(tr('No page matches'), detail: tr('Change the filter or the search.'), icon: LucideIcons.searchX)
      else
        Container(
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (var i = 0; i < _rows.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              _row(context, a, _rows[i]),
            ],
            if (_rows.length < _total)
              Padding(
                padding: const EdgeInsets.all(10),
                child: _rowsLoading
                    ? const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)))
                    : TextButton(onPressed: () => _loadRows(more: true), child: Text(trf('{n} more', {'n': Fmt.n(_total - _rows.length)}))),
              ),
          ]),
        ),
    ]);
  }

  Widget _row(BuildContext context, Map<String, dynamic> a, Map<String, dynamic> r) {
    final c = C.of(context);
    final issues = [for (final x in r.l('issues')) '$x'];
    final worst = worstOf(_checks, issues);
    return RowTile(
      title: Text(r.s('url')?.replaceFirst(RegExp(r'^https?://(www\.)?'), '') ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14)),
      sub: r.s('title')?.isNotEmpty == true
          ? Text(r.s('title')!, maxLines: 1, overflow: TextOverflow.ellipsis)
          : r['answer'] == 'ok'
              ? Text(tr('No title'), style: TextStyle(color: c.down))
              : null,
      trailing: issues.isEmpty ? Text('0', style: TextStyle(color: c.muted, fontWeight: FontWeight.w700)) : StatusTag(sevOf(worst), Fmt.n(issues.length)),
      below: Facts([
        statusCell(context, r),
        Text('${tr('Words')} ${r.n('words') == null ? '—' : Fmt.n(r.n('words'))}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        Text('${tr('Clicks')} ${r.n('depth') == null ? '—' : Fmt.n(r.n('depth'))}', style: TextStyle(fontSize: 12.5, color: c.text2)),
      ]),
      onTap: () => context.push('/pages/audit-page?audit=${a.i('id')}&page=${r.i('id')}'),
    );
  }
}

Widget statusCell(BuildContext context, Map<String, dynamic> r) {
  final answer = r.s('answer');
  if (answer == 'ok') return StatusTag(Sev.good, '${r.s('status_code') ?? 200}');
  final bad = answer == 'gone' || answer == 'http_error' || answer == 'server_error';
  if (bad && r['status_code'] != null) return StatusTag(Sev.crit, '${r['status_code']}');
  return StatusTag(bad ? Sev.crit : Sev.info, tr(_answerWords[answer] ?? (bad ? 'Error' : answer ?? '')));
}

/// One address of a site audit, with every fact read (`/pages/audit-page?audit=<id>&page=<id>`).
class AuditPageScreen extends ConsumerWidget {
  const AuditPageScreen({super.key, required this.auditId, required this.pageId});
  final int auditId, pageId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final req = Req('site-audits/$auditId/pages/$pageId');
    final checks = asMap(ref.watch(apiGet(_catalogueReq)).value).m('checks');
    return Loaded(req, data: (raw) {
      final d = asMap(raw);
      final url = d.s('url') ?? '';
      final issues = [for (final x in d.l('issues')) '$x'];
      Widget dash() => Text('—', style: TextStyle(color: c.muted));
      Widget link(String u) => LinkText(u, text: u);
      final schema = d.ms('schema');
      return DetailPage(
        title: url.replaceFirst(RegExp(r'^https?://(www\.)?'), ''),
        sub: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [statusCell(context, d), if (d.s('title') != null) Text(d.s('title')!)]),
        bottom: FilledButton.icon(onPressed: () => openLink(url), icon: const Icon(LucideIcons.externalLink, size: 16), label: Text(tr('Open page'))),
        children: [
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Problems')),
            if (issues.isEmpty) Quiet(tr('No problem found on this address.'))
            else
              for (final k in issues)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      StatusTag(sevOf(auditSev(checks, k)), tr(_sevWords[auditSev(checks, k)]!)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(auditLabel(checks, k), style: const TextStyle(fontSize: 13.5))),
                    ]),
                    if (d.m('same_as').l(k).isNotEmpty) ...[
                      Text('${tr('Same as')}:', style: TextStyle(fontSize: 12, color: c.muted)),
                      for (final u in d.m('same_as').l(k)) link('$u'),
                    ],
                  ]),
                ),
          ])),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Facts')),
            FactRow(tr('Indexable'), Text(tr(d['indexable'] == true ? 'Yes' : 'No'))),
            FactRow(tr('Title'), d.s('title') == null ? dash() : Text(d.s('title')!)),
            FactRow(tr('Title length'), d.s('title') == null ? dash() : Text(Fmt.n(d.s('title')!.runes.length))),
            FactRow(tr('Meta description'), d.s('meta') == null ? dash() : Text(d.s('meta')!)),
            FactRow(tr('Meta length'), d.s('meta') == null ? dash() : Text(Fmt.n(d.s('meta')!.runes.length))),
            FactRow('H1', d.s('h1') == null ? dash() : Text('${d.s('h1')}${(d.n('h1_count') ?? 1) > 1 ? '  +${Fmt.n(d.n('h1_count')! - 1)}' : ''}')),
            FactRow(tr('Canonical'), d.s('canonical') == null ? Text(tr('None'), style: TextStyle(color: c.muted)) : link(d.s('canonical')!)),
            FactRow(tr('Language'), Text(d.s('lang') ?? '—')),
            FactRow(tr('Words'), Text(d.n('words') == null ? '—' : Fmt.n(d.n('words')))),
            FactRow(tr('Clicks'), Text(d.n('depth') == null ? '—' : Fmt.n(d.n('depth')))),
            FactRow(tr('Links in'), Text(Fmt.n(d.n('links_in')))),
            FactRow(tr('Links out'), Text(Fmt.n(d.n('links_out')))),
            FactRow(tr('Images'), Text('${Fmt.n(d.l('images').length)}${(d.n('images_no_alt') ?? 0) > 0 ? ' · ${Fmt.n(d.n('images_no_alt'))} ${tr('without alt')}' : ''}')),
            FactRow(tr('Structured data'), d.s('schema_types') == null ? dash() : Text(d.s('schema_types')!)),
            FactRow(tr('Seconds'), Text(d.n('seconds') == null ? '—' : Fmt.n(d.n('seconds'), decimals: 2))),
            FactRow(tr('Size'), Text(fmtBytes(d.n('bytes')))),
            if (d.s('redirect_to') != null) FactRow(tr('Redirects to'), link(d.s('redirect_to')!)),
            if ((d.n('http_links') ?? 0) > 0 || (d.n('http_files') ?? 0) > 0)
              FactRow(tr('http:// on https'), Text('${Fmt.n(d.n('http_links'))} ${tr('links')} · ${Fmt.n(d.n('http_files'))} ${tr('files')}')),
            const SizedBox(height: 6),
          ])),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Structured data')),
            if (schema.isEmpty && (d.n('schema_invalid') ?? 0) == 0 && d.l('microdata').isEmpty) Quiet(tr('None on this page.'))
            else ...[
              for (final s in schema)
                FactRow(s.s('type') ?? '', s.l('missing').isNotEmpty
                    ? Text('${tr('missing')}: ${s.l('missing').join(', ')}', style: TextStyle(color: c.down))
                    : Text(tr(s['checked'] == true ? 'all required fields' : 'no rule for this type'), style: TextStyle(color: c.muted))),
              if ((d.n('schema_invalid') ?? 0) > 0)
                Quiet('${Fmt.n(d.n('schema_invalid'))} ${tr(d.n('schema_invalid') == 1 ? "JSON-LD block can't be read" : "JSON-LD blocks can't be read")}'),
              if (d.l('microdata').isNotEmpty) FactRow(tr('Microdata'), Text(d.l('microdata').join(', '))),
            ],
            if (d.l('hreflang').isNotEmpty) ...[
              const SubHead(compact: true, padding: pagesHeadPad, 'hreflang'),
              for (final h in d.ms('hreflang'))
                FactRow(h.s('code') ?? '', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (h.s('url') != null) link(h.s('url')!),
                  if (h.s('problem') != null) Text(tr(h.s('problem')!), style: TextStyle(color: c.down)),
                ])),
            ],
          ])),
          if (d.l('linked_from').isNotEmpty)
            Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PanelHead(tr('Linked from')),
              for (final u in d.l('linked_from').take(30)) Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: link('$u')),
              if (d.l('linked_from').length > 30) Quiet('${tr('and')} ${Fmt.n(d.l('linked_from').length - 30)} ${tr('more')}'),
              const SizedBox(height: 8),
            ])),
        ],
      );
    });
  }
}
