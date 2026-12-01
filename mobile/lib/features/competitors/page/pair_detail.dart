import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/sheets.dart';
import '../../common/note_sheet.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'compare.dart';
import 'e_pair_facts.dart';
import 'e_pair_form.dart';
import 'e_pairs_common.dart';

/// One page-vs-page comparison (comp-pairs.js detailBody), stacked for the phone: who's ahead on top, both pages, then
/// Keywords / Page structure / Content / Technical. Facts only: the app says no verdict on which page is better.
class PairDetailPage extends ConsumerStatefulWidget {
  const PairDetailPage({super.key, required this.pairId, required this.competitorId, this.siteId});
  final int pairId, competitorId;
  final int? siteId;
  @override
  ConsumerState<PairDetailPage> createState() => _PairDetailPageState();
}

class _PairDetailPageState extends ConsumerState<PairDetailPage> {
  J? _d;
  Object? _error;
  String _section = 'keywords';
  bool _showSame = false;
  String _kwQ = '';
  ({String? mine, String? theirs})? _rereading;
  bool _readWaiting = false, _expired = false;
  Timer? _timer;
  DateTime? _started;

  int get _site => widget.siteId ?? ref.read(siteProvider) ?? (_d?['site_id'].integer ?? 0);
  CompRef get _comp => CompRef(widget.competitorId, _d?['site_id'].integer ?? _site);

  /// Back: to where it came from, or to this competitor's Page vs page tab when opened straight from a link.
  Widget _back(BuildContext context) => BackButton(
      onPressed: () => context.canPop() ? context.pop() : context.go('/competitors/${widget.competitorId}?tab=pairs&site=${_comp.siteId}'));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final Object? d = await Api.instance.get('page-pairs/${widget.pairId}');
      if (!mounted) return;
      setState(() {
        _d = d.o;
        _error = null;
      });
      _keepWatching();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool get _needsWatching {
    final d = _d;
    if (d == null) return false;
    return isWaiting(d['mine'].o['state'].str) || isWaiting(d['theirs'].o['state'].str) || _rereading != null;
  }

  /// While a side is unread or a reread runs: look again every 2 s, for a minute, then say it's waiting for the worker.
  void _keepWatching() {
    if (!_needsWatching || _expired || _timer != null) return;
    _started ??= DateTime.now();
    _timer = Timer(const Duration(seconds: 2), _tick);
  }

  Future<void> _tick() async {
    _timer = null;
    if (!mounted || !_needsWatching) return;
    final timedOut = DateTime.now().difference(_started!) >= const Duration(seconds: 60);
    try {
      final next = jo(await Api.instance.get('page-pairs/${widget.pairId}'));
      if (!mounted) return;
      var done = false;
      if (_rereading != null && next['mine'].o['last_checked_at'].str != _rereading!.mine && next['theirs'].o['last_checked_at'].str != _rereading!.theirs) {
        done = true;
      }
      setState(() {
        _d = next;
        if (done) _rereading = null;
      });
      if (done) toast(context, tr('Both pages reread.'));
    } catch (_) {/* a passing failure just means the next look is the one that counts */}
    if (!mounted) return;
    if (timedOut && _needsWatching) {
      setState(() {
        _expired = true;
        if (_rereading != null) {
          _rereading = null;
          _readWaiting = true;
        }
      });
      return;
    }
    _keepWatching();
  }

  Future<void> _readAgain() async {
    final d = _d!;
    try {
      await Api.instance.post('page-pairs/${d['id']}/read');
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      return;
    }
    setState(() {
      _rereading = (mine: d['mine'].o['last_checked_at'].str, theirs: d['theirs'].o['last_checked_at'].str);
      _readWaiting = false;
      _expired = false;
      _started = DateTime.now();
    });
    _keepWatching();
  }

  Future<void> _change() async {
    final d = _d!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final r = await openPairForm(context, comp: _comp, competitorHost: d['competitor'].str ?? '', pair: d);
    if (r == null || !mounted) return;
    ref.invalidate(apiGet(pairsReq(_comp)));
    switch (r.action) {
      case 'saved':
        setState(() => _d = r.detail);
        toastVia(messenger, tr("Saved. Rankings won't replace it."));
        _expired = false;
        _started = null;
        _keepWatching();
      case 'automatic':
        setState(() => _d = r.detail);
        toastVia(messenger, tr('Back to automatic: rankings pick it again.'));
      case 'removed':
        toastVia(messenger, tr('Back to automatic. No shared keyword now, so the pair is gone.'));
        _leave();
      case 'hidden':
        hiddenToast(messenger, ProviderScope.containerOf(context, listen: false), _comp, r.id!, r.wasAutomatic);
        _leave();
    }
  }

  void _leave() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/competitors/${widget.competitorId}?tab=pairs&site=${_comp.siteId}');
    }
  }

  Future<void> _notes() async {
    final d = _d!;
    final which = await pickOne<String>(context, title: tr('Add a note'), options: [('theirs', tr('Their page')), ('mine', tr('My page'))]);
    if (which == null || !mounted) return;
    final url = which == 'theirs' ? d['their_url'].str : d['my_url'].str;
    await showAddNote(context, ref, NoteAbout('page', label: shortUrl(url), siteId: _comp.siteId, pageUrl: url, competitorId: which == 'theirs' ? widget.competitorId : null));
  }

  Future<void> _task() async {
    final d = _d!;
    final v = verdictOf(d);
    final rival = d['competitor'].str ?? shortUrl(d['their_url'].str).split('/').first;
    final page = pathOf(d['my_url'].str);
    final host = ref.read(bootProvider)?.sites.where((s) => s.id == _comp.siteId).map((s) => s.host).firstOrNull ?? '';
    // A task is a job, not a pair of addresses.
    final title = v.kind == 'behind' ? '${tr('Catch up with')} $rival ${tr('on')} $page' : '${tr('Compare')} $page ${tr('with')} $rival';
    await showNewTask(context, ref,
        title: title,
        siteId: _comp.siteId,
        about: TaskAbout(
          pages: [d['my_url'].str ?? ''],
          main: 'page',
          items: [
            {'kind': 'competitor', 'ref': '${widget.competitorId}', 'label': rival},
          ],
          source: {
            'type': 'competitor',
            'label': '${shortUrl(d['my_url'].str)} / ${shortUrl(d['their_url'].str)}',
            'host': host,
            'facts': [if (v.text.isNotEmpty) v.text],
            'link': '#competitors/pairs/${d['id']}',
            'key': 'pair|${d['id']}',
          },
        ));
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final d = _d;
    if (d == null) {
      return Scaffold(
        appBar: AppBar(title: Text(tr('Page vs page')), leading: _back(context)),
        body: _error == null ? const Loading(blocks: 3) : Failed(_error!, onRetry: () => setState(() {
              _error = null;
              _load();
            })),
      );
    }
    final canEdit = access.canEdit('competitors');
    final busy = _rereading != null;
    final mine = d['mine'].o, theirs = d['theirs'].o;
    final v = verdictOf(d);
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Page vs page')),
        leading: _back(context),
        actions: [
          if (access.canEdit('notes')) IconButton(tooltip: tr('Add a note'), onPressed: _notes, icon: const Icon(LucideIcons.notebookPen)),
          if (access.canEdit('tasks')) IconButton(tooltip: tr('New task'), onPressed: _task, icon: const Icon(LucideIcons.squarePlus)),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Semantics(
                header: true,
                child: Text(trf('My page against {competitor}', {'competitor': d['competitor'].str ?? ''}), style: Theme.of(context).textTheme.headlineSmall),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                VerdictBadge(v),
                if (d['source'] == 'manual') TapTip(message: tr("Rankings won't replace it."), child: SmallTag(tr('Your choice'), you: true)),
              ]),
              if (_answerNote(d) != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_answerNote(d)!, style: TextStyle(color: c.text2, fontSize: 13))),
            ]),
          ),
          if (d['same_language'] == false) QuietNote(tr('Different languages: comparing words means little.'), icon: LucideIcons.languages),
          if (_readWaiting) QuietNote(tr('Waiting to start…'), icon: LucideIcons.clock),
          _SideCard(side: mine, you: true, rereading: busy, expired: _expired),
          _SideCard(side: theirs, you: false, rereading: busy, expired: _expired),
          if (canEdit)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: busy ? null : _readAgain,
                    icon: busy ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.muted)) : const Icon(LucideIcons.refreshCw, size: 16),
                    label: Text(tr(busy ? 'Reading…' : 'Refresh')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: _change, icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Change pair')))),
              ]),
            ),
          ChipRow(
            items: [
              ChipItem('keywords', tr('Keywords'), count: d['keywords'].l.length),
              ChipItem('structure', tr('Page structure')),
              ChipItem('content', tr('Content')),
              ChipItem('technical', tr('Technical')),
            ],
            selected: _section,
            onSelect: (s) => setState(() => _section = s),
          ),
          ..._sectionBody(d),
        ]),
      ),
    );
  }

  String? _answerNote(J d) {
    final m = d['mine'].o, o = d['theirs'].o;
    if (isRead(m) && isRead(o)) return null;
    if (isWaiting(m['state'].str) || isWaiting(o['state'].str)) return tr('Facts appear once both pages are read.');
    return tr(!isRead(o) && isRead(m)
        ? "Their page can't be read: rankings only."
        : (!isRead(m) && isRead(o) ? "Your page can't be read: rankings only." : 'Neither page could be read: rankings only.'));
  }

  List<Widget> _sectionBody(J d) {
    switch (_section) {
      case 'structure':
        return structureBlock(context, d);
      case 'content':
        return [
          ...factsBlock(context, d, const ['Numbers', 'Text'], showSame: _showSame, onToggleSame: () => setState(() => _showSame = !_showSame)),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('Facts only: no verdict on which is better.'), style: TextStyle(fontSize: 12.5, color: C.of(context).muted))),
        ];
      case 'technical':
        return [
          ...factsBlock(context, d, const ['Setup', 'Dates'], showSame: _showSame, onToggleSame: () => setState(() => _showSame = !_showSame)),
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Speed'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(tr('Needs PageSpeed Insights'), style: TextStyle(fontSize: 12.5, color: C.of(context).text2)),
              ])),
              if (ref.watch(accessProvider).canAdmin()) TextButton(onPressed: () => context.go('/more/settings'), child: Text(tr('Connect'))),
            ]),
          ),
        ];
      default:
        return _keywords(d);
    }
  }

  List<Widget> _keywords(J d) {
    final c = C.of(context);
    final all = [for (final k in d['keywords'].l) k.o];
    if (all.isEmpty) return [Empty(tr('Neither page ranks for your keywords.'), icon: LucideIcons.keyRound)];
    final q = _kwQ.toLowerCase();
    final list = all.where((r) => q.isEmpty || (r['keyword'].str ?? '').toLowerCase().contains(q)).toList()..sort((a, b) => keywordOrder(b).compareTo(keywordOrder(a)));
    final missing = all.where((r) => r['my_position'] == null || r['their_position'] == null).firstOrNull;
    final once = list.length > 1 && list.map((r) => '${r['tool']}|${Fmt.ago(r['checked_at'].str)}').toSet().length == 1;
    final notes = [
      if (once) trf('All checked with {tool}, {when}.', {'tool': list.first['tool'].str ?? '', 'when': Fmt.ago(list.first['checked_at'].str)}),
      tr('A tick: the keyword appears there.'),
      if (missing != null) trf('>{n}: not in the top {n}.', {'n': Fmt.n(missing['depth'].number ?? 10)}),
    ].join(' ');
    return [
      if (all.length >= 11 || _kwQ.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: SearchField(hint: tr('Search keywords'), onChanged: (v) => setState(() => _kwQ = v.trim()))),
      if (list.isEmpty)
        Empty(tr('No keyword matches.'))
      else
        GrowingList<J>(items: list, row: (context, r, _) => KeywordPairRow(r, once: once)),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(notes, style: TextStyle(fontSize: 12.5, color: c.muted))),
    ];
  }
}

/// One side of the pair: My page (blue) or Their page (purple), its title, address (opens it), read state and notes.
class _SideCard extends StatelessWidget {
  const _SideCard({required this.side, required this.you, required this.rereading, required this.expired});
  final J side;
  final bool you, rereading, expired;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final state = side['state'].str;
    final notes = <String>[];
    if (isRead(side)) {
      if (side['js_only'].yes) notes.add(tr("Needs JavaScript to show its text, so word counts aren't reliable."));
      final last = side['last_status'].str;
      if (last != null && last != 'ok' && last != 'not_modified') notes.add('${tr(readWords(last).$2)} ${tr('Facts from the last good read.')}');
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Who(tr(you ? 'My page' : 'Their page'), you: you),
          const SizedBox(width: 10),
          if (rereading)
            const StateBadge('not_read')
          else if (state != 'read')
            StateBadge(state, expired: expired)
          else if (side['last_checked_at'].str != null)
            Text('${tr('Read')} ${Fmt.ago(side['last_checked_at'].str)}', style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
        if ((side['title'].str ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(side['title'].str!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
        InkWell(
          onTap: () => openLink(side['url'].str ?? ''),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(shortUrl(side['url'].str), style: TextStyle(color: c.blueText, fontSize: 13, decoration: TextDecoration.underline, decorationColor: c.blueText.withValues(alpha: .4))),
          ),
        ),
        if (isWaiting(state))
          Text(tr(expired ? "Not read yet. It's waiting for the next worker run." : 'Reading this page…'), style: TextStyle(fontSize: 12.5, color: c.text2)),
        if (!isRead(side) && !isWaiting(state))
          Text('${tr(readWords(state).$2)}${state == 'http_error' && side['http_status'] != null ? ' (${side['http_status']})' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
              const SizedBox(width: 6),
              Expanded(child: Text(n, style: TextStyle(fontSize: 12.5, color: c.text2))),
            ]),
          ),
      ]),
    );
  }
}
