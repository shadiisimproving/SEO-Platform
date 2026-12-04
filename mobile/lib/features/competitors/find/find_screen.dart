import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/models.dart';
import '../../../core/poll.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../list/add_sheet.dart';
import 'evidence_page.dart';
import 'find_words.dart';
import 'serpapi_sheet.dart';
import 'upload_sheet.dart';

/// Find competitors (design/mockups/comp-list.js findBody): your keyword list is checked with free tools, and the domains
/// that rank most on it are suggested. Nothing is added until you accept. GET competitors/suggestions?site_id.
class FindCompetitorsScreen extends ConsumerStatefulWidget {
  const FindCompetitorsScreen({super.key, this.siteId});
  final int? siteId;
  @override
  ConsumerState<FindCompetitorsScreen> createState() => _FindState();
}

bool _active(Map<String, dynamic>? run) => run != null && (run['status'] == 'queued' || run['status'] == 'running');

class _FindState extends ConsumerState<FindCompetitorsScreen> {
  int? _picked; // a site chosen here when the app is on All sites
  StreamSubscription<Map<String, dynamic>>? _follow;
  String? _followKey;
  Map<String, dynamic>? _run; // the latest run answer while one is followed
  final Set<String> _busy = {};

  @override
  void dispose() {
    _follow?.cancel();
    super.dispose();
  }

  Req _req(int site) => Req('competitors/suggestions', {'site_id': site});

  /// One loop per run, as the web's pollRun: a run in progress every 1.5 s, slower as it goes; a list waiting for a tool
  /// every 4 s, then every half minute, so it notices when a key arrives.
  void _watch(int site, Map<String, dynamic>? run) {
    final live = _active(run), waiting = run?['status'] == 'waiting';
    if (!live && !waiting) {
      if (_followKey != null) {
        _follow?.cancel();
        _followKey = null;
      }
      return;
    }
    final key = '$site:${run!['id']}:$live';
    if (_followKey == key) return;
    _follow?.cancel();
    _followKey = key;
    _follow =
        poll(
          'keywords/runs/${run['id']}',
          done: (now) => live ? !_active(now) : now['status'] != 'waiting',
          first: Duration(milliseconds: live ? 1500 : 4000),
          slowest: Duration(seconds: live ? 10 : 30),
          most: Duration(minutes: live ? 60 : 30),
        ).listen(
          (now) {
            if (!mounted || _followKey != key) return;
            if (live ? _active(now) : now['status'] == 'waiting') {
              if (live) setState(() => _run = now);
              return;
            }
            _finished(site, now);
          },
          onError: (_) {
            if (_followKey == key) _followKey = null;
          },
        );
  }

  Future<void> _finished(int site, Map<String, dynamic> now) async {
    _followKey = null;
    _run = null;
    await reload(ref, _req(site));
    if (!mounted) return;
    setState(() {});
    if (now['status'] == 'complete') {
      final d = J(ref.read(apiGet(_req(site))).value).map;
      final n = J(d['suggestions']).list.length;
      toast(context, '${many(J(now['checked']).integer ?? 0, '{n} keyword checked.', '{n} keywords checked.')} ${many(n, '{n} suggestion to review.', '{n} suggestions to review.')}');
    }
  }

  Future<void> _upload(int site, String host) async {
    final run = await openUploadSheet(context, siteId: site, host: host);
    if (run == null || !mounted) return;
    final total = J(run['total']).integer ?? 0;
    if (run['status'] == 'complete' && (J(run['new_keywords']).integer ?? 0) == 0) {
      toast(context, many(total, 'Already checked: nothing searched.', '{n} keywords already checked: nothing searched.'));
    } else {
      toast(context, many(total, '{n} keyword saved.', '{n} keywords saved.'));
    }
    _followKey = null;
    await reload(ref, _req(site));
    if (mounted) setState(() {});
  }

  Future<void> _checkAgain(int site, Map<String, dynamic> d) async {
    final ok = await confirmAction(
      context,
      title: tr('Check your keywords again?'),
      detail:
          '${many(J(d['keywords_total']).integer ?? 0, 'Uses {n} free check.', 'Uses {n} free checks.')}\n\n${tr('Never spends paid credits. If free checks run out, it pauses and resumes when they refill.')}',
      confirm: tr('Refresh'),
    );
    if (!ok || !mounted) return;
    try {
      await Api.instance.post('keywords/refresh', {'site_id': site});
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
    _followKey = null;
    await reload(ref, _req(site));
    if (mounted) setState(() {});
  }

  Future<void> _decide(String action, int site, Map<String, dynamic> item) async {
    final domain = J(item['domain']).str ?? '';
    final name = J(item['display']).str ?? domain;
    setState(() => _busy.add(domain));
    try {
      final answer = await Api.instance.post('competitors/suggestions/$action', {'site_id': site, 'domain': domain});
      await reload(ref, _req(site));
      if (action != 'dismiss') await reloadCompetitorsScreen(ref, ref.read(siteProvider));
      if (!mounted) return;
      if (action == 'accept') {
        _addedToast(site, J(answer).map, name);
      } else if (action == 'dismiss') {
        _toastWith(trf('{host} dismissed until you restore it.', {'host': domain}), [
          (
            tr('Undo'),
            () async {
              try {
                await Api.instance.post('competitors/suggestions/restore', {'site_id': site, 'domain': domain});
                await reload(ref, _req(site));
              } on ApiError catch (e) {
                if (mounted) toast(context, tr(e.message));
              }
            },
          ),
        ]);
      } else {
        final d = J(ref.read(apiGet(_req(site))).value).map;
        final shown = [...J(d['suggestions']).list, ...J(d['platforms']).list].any((x) => J(x).map['domain'] == domain);
        toast(context, trf(shown ? '{host} restored.' : '{host} restored; it returns if seen often enough.', {'host': domain}));
      }
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => _busy.remove(domain));
    }
  }

  /// "{host} added." with Open and Undo side by side, as the web's addedToast.
  void _addedToast(int site, Map<String, dynamic> made, String fallback) {
    final id = J(made['id']).integer;
    final name = J(made['display']).str ?? J(made['host']).str ?? fallback;
    _toastWith(trf('{host} added.', {'host': name}), [
      if (id != null) (tr('Open'), () async => context.push('/competitors/$id?site=$site')),
      if (id != null)
        (
          tr('Undo'),
          () async {
            try {
              await Api.instance.delete('competitors/$id', query: {'site_id': site});
              await reload(ref, _req(site));
              await reloadCompetitorsScreen(ref, ref.read(siteProvider));
              if (mounted) toast(context, trf('{host} removed.', {'host': name}));
            } on ApiError catch (e) {
              if (mounted) toast(context, tr(e.message));
            }
          },
        ),
    ]);
  }

  /// A toast with up to two buttons (the toolkit's toast holds one).
  void _toastWith(String message, List<(String, Future<void> Function())> actions) {
    final c = C.of(context);
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(persist: false, 
          duration: const Duration(seconds: 6),
          content: Row(
            children: [
              Expanded(child: Text(message)),
              for (final a in actions)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: c.sky, minimumSize: const Size(44, 40)),
                  onPressed: () {
                    messenger.hideCurrentSnackBar();
                    a.$2();
                  },
                  child: Text(a.$1),
                ),
            ],
          ),
        ),
      );
  }

  Future<void> _openSettings(int site) async {
    if (ref.read(accessProvider).canAdmin()) {
      final changed = await openSerpApiSheet(context);
      if (changed) {
        _followKey = null;
        await reload(ref, _req(site));
        if (mounted) setState(() {});
      }
    } else {
      context.go('/more/settings');
    }
  }

  @override
  Widget build(BuildContext context) {
    final boot = ref.watch(bootProvider);
    final sites = boot?.sites ?? const <Site>[];
    final site = widget.siteId ?? _picked ?? ref.watch(siteProvider);
    if (site == null) return _pickSite(sites);
    final host = sites.where((s) => s.id == site).map((s) => s.host).firstOrNull ?? '';
    final req = _req(site);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Find competitors')), leading: _backButton(context)),
      body: RefreshIndicator(
        onRefresh: () => reload(ref, req),
        child: Loaded(
          req,
          data: (raw) {
            final d = J(raw).map;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _watch(site, J(d['run']).map.isEmpty ? null : J(d['run']).map);
            });
            return _body(site, host, d);
          },
        ),
      ),
    );
  }

  Widget _pickSite(List<Site> sites) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('Find competitors')), leading: _backButton(context)),
      body: ListView(
        children: [
          PageTitle(tr('Pick a website'), sub: tr('Find competitors')),
          Panel(
            child: Column(
              children: [
                for (final s in sites)
                  ListTile(
                    leading: DomainLogo(s.host, them: false, size: 22),
                    title: Text(s.host),
                    trailing: const Icon(LucideIcons.chevronRight, size: 18),
                    onTap: () => setState(() => _picked = s.id),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(int site, String host, Map<String, dynamic> d) {
    final c = C.of(context);
    final canEdit = ref.watch(accessProvider).canEdit('competitors');
    final listed = J(d['run']).map;
    // While a run is followed, its latest numbers; otherwise what the list answer says.
    final run = (_run != null && _active(listed) && _run!['id'] == listed['id']) ? _run! : (listed.isEmpty ? null : listed);
    final total = J(d['keywords_total']).integer ?? 0;
    final rule = QuietRow(tr('Suggestions from search results, no AI. Nothing is added until you accept.'));
    final children = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Text('${tr('For')} $host', style: TextStyle(color: c.text2, fontSize: 13)),
      ),
      rule,
    ];
    if (total == 0 && !_active(run) && run?['status'] != 'waiting') {
      children.add(
        Panel(
          child: Empty(
            tr('No keywords yet'),
            detail: tr('See who ranks most on your keywords, using free tools only.'),
            icon: LucideIcons.target,
            action: canEdit ? tr('Upload keywords') : null,
            onAction: () => _upload(site, host),
          ),
        ),
      );
    } else {
      if (_active(run)) children.add(_RunBanner(run!));
      if (run?['status'] == 'waiting') children.add(_waiting(site, run!, d));
      children.add(_band(site, host, d, run, canEdit));
      final suggestions = J(d['suggestions']).list.map((x) => J(x).map).toList();
      if (suggestions.isNotEmpty) {
        children.add(
          Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PanelHead(tr('Suggestions'), trailing: _Count(suggestions.length)),
                for (var i = 0; i < suggestions.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.line),
                  _SuggestionRow(
                    item: suggestions[i],
                    data: d,
                    site: site,
                    host: host,
                    busy: _busy.contains(suggestions[i]['domain']),
                    canEdit: canEdit,
                    onDecide: (a) => _decide(a, site, suggestions[i]),
                  ),
                ],
              ],
            ),
          ),
        );
      } else {
        final checked = (J(d['keywords_checked']).integer ?? 0) > 0;
        children.add(
          Panel(
            child: Empty(
              tr(checked ? 'No suggestions' : 'No suggestions yet'),
              detail: tr(checked ? 'No domain appears often enough on your keywords yet.' : 'They appear once your keywords are checked.'),
              icon: LucideIcons.searchX,
            ),
          ),
        );
      }
      final platforms = J(d['platforms']).list.map((x) => J(x).map).toList();
      if (platforms.isNotEmpty) {
        children.add(
          _Group(
            title: tr('Big sites and public bodies'),
            intro: tr('They rank for almost everything, so rarely real competitors.'),
            tip: tr("These rank for almost everything, so they're rarely real competitors. You can still accept one if you want to watch it."),
            rows: [for (final p in platforms) _SuggestionRow(item: p, data: d, site: site, host: host, busy: _busy.contains(p['domain']), canEdit: canEdit, onDecide: (a) => _decide(a, site, p))],
          ),
        );
      }
      final dismissed = J(d['dismissed']).list.map((x) => J(x).map).toList();
      if (dismissed.isNotEmpty) {
        children.add(
          _Group(
            title: tr('Dismissed'),
            intro: tr('They stay dismissed until you restore them.'),
            rows: [
              for (final p in dismissed)
                _SuggestionRow(item: p, data: d, site: site, host: host, dismissed: true, busy: _busy.contains(p['domain']), canEdit: canEdit, onDecide: (a) => _decide(a, site, p)),
            ],
          ),
        );
      }
    }
    if (ref.watch(accessProvider).canAdmin()) children.add(_SerpApiCard(onOpen: () => _openSettings(site)));
    return ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: children);
  }

  /// The list is saved but waits for a search tool (comp-list.js waitingNote).
  Widget _waiting(int site, Map<String, dynamic> run, Map<String, dynamic> d) {
    final c = C.of(context);
    final total = J(d['keywords_total']).integer ?? 0, checked = J(d['keywords_checked']).integer ?? 0;
    final left = (total - checked).clamp(0, total);
    final saved = many(total, '{n} keyword saved.', '{n} keywords saved.');
    final state = checked == 0 ? tr('None checked yet.') : (left > 0 ? many(left, '{n} left to check.', '{n} left to check.') : '');
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Semantics(
        container: true,
        label: tr('Waiting for a search tool'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
                  child: Icon(LucideIcons.clock, size: 17, color: c.warn),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text([saved, state, tr('Nothing is lost.')].where((s) => s.isNotEmpty).join(' '), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      const SizedBox(height: 4),
                      Text(tr(J(run['stop_reason']).str ?? 'No search tool connected: add a key in Settings.'), style: TextStyle(color: c.text2, fontSize: 13)),
                      const SizedBox(height: 4),
                      Text(tr('Free tools only. Resumes by itself when a tool is ready or checks refill.'), style: TextStyle(color: c.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(onPressed: () => _openSettings(site), icon: const Icon(LucideIcons.settings, size: 16), label: Text(tr('Open Settings'))),
          ],
        ),
      ),
    );
  }

  /// When the list was checked, with what, how much of it; Upload keywords and Refresh (comp-list.js checkedBand).
  Widget _band(int site, String host, Map<String, dynamic> d, Map<String, dynamic>? run, bool canEdit) {
    final c = C.of(context);
    final last = J(d['last_check']).str;
    final bits = <String>[
      last != null ? trf('Checked {when}', {'when': Fmt.ago(last)}) : tr('Not checked'),
      if (J(d['tools']).list.isNotEmpty) J(d['tools']).list.join(', '),
      many(J(d['keywords_total']).integer ?? 0, '{done} of {n} keyword', '{done} of {n} keywords', {'done': Fmt.n(J(d['keywords_checked']).integer ?? 0)}),
    ];
    final failed = run?['status'] == 'complete' && (J(run?['failed']).integer ?? 0) > 0 ? many(J(run!['failed']).integer!, '{n} check failed last run.', '{n} checks failed last run.') : '';
    final min = J(d['min_appearances']).integer ?? 0;
    final ruleWords = min > 1 ? trf('A domain needs {n}+ keywords to be suggested.', {'n': Fmt.n(min)}) : '';
    final canCheck = (J(d['keywords_checked']).integer ?? 0) > 0 && run?['status'] != 'waiting';
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Semantics(
        container: true,
        label: tr('Your keyword list'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.clock, size: 16, color: c.text2),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(bits.join(' · '), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500)),
                ),
              ],
            ),
            if (failed.isNotEmpty || ruleWords.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4, left: 24),
                child: Text([failed, ruleWords].where((s) => s.isNotEmpty).join(' '), style: TextStyle(color: c.muted, fontSize: 12.5)),
              ),
            if (canEdit) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                      onPressed: () => _upload(site, host),
                      icon: const Icon(LucideIcons.upload, size: 16),
                      label: Text(tr('Upload keywords')),
                    ),
                  ),
                  if (canCheck) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 10)),
                        onPressed: _active(run) ? null : () => _checkAgain(site, d),
                        icon: const Icon(LucideIcons.refreshCw, size: 16),
                        label: Text(tr('Refresh')),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The run in progress: "Checking your keywords: 3 of 10", the tool, and a bar (comp-list.js runBanner).
class _RunBanner extends StatelessWidget {
  const _RunBanner(this.run);
  final Map<String, dynamic> run;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final total = J(run['new_keywords']).integer ?? J(run['total']).integer ?? 0;
    final done = (J(run['checked']).integer ?? 0) + (J(run['failed']).integer ?? 0);
    final text = run['status'] == 'queued' && done == 0 ? tr('Waiting to start…') : trf('Checking your keywords: {done} of {total}', {'done': Fmt.n(done), 'total': Fmt.n(total)});
    final failed = J(run['failed']).integer ?? 0;
    final sub = [
      if (J(run['tool']).str != null) trf('Using {tool}.', {'tool': J(run['tool']).str}),
      if (failed > 0) many(failed, '{n} check failed.', '{n} checks failed.'),
      tr('Keeps going if you leave.'),
    ].join(' ');
    final share = total > 0 ? (done / total).clamp(0.0, 1.0) : 0.0;
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Semantics(
        liveRegion: true,
        label: text,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2, color: c.blue)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, fontFeatures: [FontFeature.tabularFigures()]),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 28),
              child: Text(sub, style: TextStyle(color: c.text2, fontSize: 12.5)),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(value: share, minHeight: 6),
            ),
          ],
        ),
      ),
    );
  }
}

/// One suggested domain: logo, name, tags, "Ranks for k of n keywords" with a bar, four facts, Accept / Dismiss
/// (or Restore when dismissed), and Evidence (the keywords it ranks on) on its own page.
class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({required this.item, required this.data, required this.site, required this.host, required this.busy, required this.canEdit, required this.onDecide, this.dismissed = false});
  final Map<String, dynamic> item, data;
  final int site;
  final String host;
  final bool busy, canEdit, dismissed;
  final void Function(String action) onDecide;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final domain = J(item['domain']).str ?? '';
    final name = J(item['display']).str ?? domain;
    final kind = J(item['kind']).str;
    final evidence = J(item['evidence']).list;
    final hasKeywords = (J(item['keywords']).integer ?? 0) > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: DomainLogo(domain, size: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text),
                    ),
                    if (!dismissed && J(item['new']).yes) _Tag(tr('New|tag')),
                    if (!dismissed && kind != null) _Tag(tr(kind == 'public' ? 'Public body' : 'Big site')),
                    if (dismissed) Text(trf('Dismissed {when}', {'when': Fmt.ago(J(item['dismissed_at']).str)}), style: TextStyle(color: c.muted, fontSize: 12.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (dismissed && !hasKeywords) Text(tr('Not in your latest results'), style: TextStyle(color: c.muted, fontSize: 12.5)) else _Share(item: item, data: data),
          if (!dismissed) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _Fact(tr('Average position'), '#${Fmt.n(J(item['average_position']).number, decimals: 1)}'),
                _Fact(tr('Best position'), '#${Fmt.n(J(item['best_position']).number)}'),
                _Fact(tr('Top 3 on'), Fmt.n(J(item['top3']).number)),
                _Fact(tr('Shared keywords'), Fmt.n(J(item['both_rank']).number)),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (canEdit && !dismissed) ...[
                Semantics(
                  label: '${tr('Accept')}: $name',
                  excludeSemantics: true,
                  button: true,
                  child: FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 16)),
                    onPressed: busy ? null : () => onDecide('accept'),
                    child: Text(tr('Accept')),
                  ),
                ),
                Semantics(
                  label: '${tr('Dismiss')}: $name',
                  excludeSemantics: true,
                  button: true,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: busy ? null : () => onDecide('dismiss'),
                    child: Text(tr('Dismiss')),
                  ),
                ),
              ],
              if (canEdit && dismissed)
                Semantics(
                  label: '${tr('Restore')}: $name',
                  excludeSemantics: true,
                  button: true,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                    onPressed: busy ? null : () => onDecide('restore'),
                    child: Text(tr('Restore')),
                  ),
                ),
              if (evidence.isNotEmpty)
                TextButton.icon(
                  style: TextButton.styleFrom(minimumSize: const Size(0, 40)),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => EvidencePage(item: item, host: host),
                    ),
                  ),
                  icon: const Icon(LucideIcons.chevronRight, size: 16),
                  label: Text(tr('Evidence')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// "Ranks for 6 of 10 keywords" and its bar.
class _Share extends StatelessWidget {
  const _Share({required this.item, required this.data});
  final Map<String, dynamic> item, data;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final total = J(data['keywords_checked']).integer ?? J(data['keywords_total']).integer ?? 0;
    final k = J(item['keywords']).integer ?? 0;
    final share = (J(item['share']).number ?? (total > 0 ? k / total : 0)).toDouble().clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(many(total, 'Ranks for {k} of {n} keyword', 'Ranks for {k} of {n} keywords', {'k': Fmt.n(k)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
        const SizedBox(height: 5),
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(
              children: [
                Container(height: 6, color: c.track),
                FractionallySizedBox(
                  widthFactor: share < .02 ? .02 : share,
                  child: Container(height: 6, color: c.them),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '$label ',
            style: TextStyle(color: c.text2),
          ),
          TextSpan(
            text: value,
            style: TextStyle(color: c.text, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
          ),
        ],
      ),
      style: const TextStyle(fontSize: 12.5),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(6)),
      child: Text(
        text,
        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.text2),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.n);
  final int n;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
      child: Text(
        Fmt.n(n),
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text2, fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// A folded card (Big sites and public bodies, Dismissed), closed at first as on the web.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.intro, required this.rows, this.tip});
  final String title, intro;
  final String? tip;
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Panel(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
          childrenPadding: EdgeInsets.zero,
          shape: const Border(),
          collapsedShape: const Border(),
          title: Row(
            children: [
              Flexible(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
              const SizedBox(width: 8),
              _Count(rows.length),
            ],
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(intro, style: TextStyle(color: c.text2, fontSize: 12.5)),
                  ),
                  if (tip != null)
                    TapTip(
                      message: tip!,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(LucideIcons.info, size: 16, color: c.muted),
                      ),
                    ),
                ],
              ),
            ),
            for (var i = 0; i < rows.length; i++) ...[Divider(height: 1, color: c.line), rows[i]],
          ],
        ),
      ),
    );
  }
}

/// A quiet line with an info icon above the cards.
class QuietRow extends StatelessWidget {
  const QuietRow(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.info, size: 15, color: c.text2),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(color: c.text2, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}

/// Admins: the one search tool Find competitors uses, and its key.
class _SerpApiCard extends StatefulWidget {
  const _SerpApiCard({required this.onOpen});
  final Future<void> Function() onOpen;
  @override
  State<_SerpApiCard> createState() => _SerpApiCardState();
}

class _SerpApiCardState extends State<_SerpApiCard> {
  late Future<Map<String, dynamic>> _state = serpApiState();
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: _state,
      builder: (context, snap) {
        final s = snap.data;
        final on = s?['connected'] == true;
        final last4 = s?['last4']?.toString() ?? '';
        return Panel(
          onTap: () async {
            await widget.onOpen();
            if (mounted) setState(() => _state = serpApiState());
          },
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(
            children: [
              const BrandLogo('serpapi', size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('SerpApi', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                    Text(s == null ? '…' : (on ? '${tr('Connected')}${last4.isNotEmpty ? ' · •••• $last4' : ''}' : tr('Not connected')), style: TextStyle(color: on ? c.up : c.text2, fontSize: 12.5)),
                  ],
                ),
              ),
              Text(
                tr('API key'),
                style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600, fontSize: 13),
              ),
              Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
            ],
          ),
        );
      },
    );
  }
}

/// Back to the list, also when this page was opened straight from a link (nothing to go back to).
Widget _backButton(BuildContext context) => BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/competitors'));
