import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/poll.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'c_refresh.dart';
import 'c_shared.dart';
import 'compare.dart';

/// Keywords: Shared / Only them / Only you / Past (comp-list.js keywordsBody + keywordTable), rows with my position in
/// blue and theirs in purple, ">10" past the checked depth. Long-press to pick rows, then Refresh them through the
/// Keywords screen's own Refresh flow. [pick] lets the number cards above open a group; [unknown] is why this site's
/// keyword numbers aren't known yet ("no-keywords" or "unchecked").
class KeywordsTab extends ConsumerStatefulWidget {
  const KeywordsTab(this.comp, {super.key, this.pick, this.unknown = ''});
  final CompRef comp;
  final ValueNotifier<String?>? pick;
  final String unknown;
  @override
  ConsumerState<KeywordsTab> createState() => _KeywordsTabState();
}

const _groups = [('shared', 'Shared', null), ('theirs_only', 'Only them', false), ('mine_only', 'Only you', true), ('past', 'Past', null)];

String _kwKey(Map<String, dynamic> k) => '${(k.s('keyword') ?? '').toLowerCase()}|${(k.s('country') ?? '').toUpperCase()}';

class _KeywordsTabState extends ConsumerState<KeywordsTab> {
  String _group = 'shared';
  String _q = '';
  SortState _sort = const SortState('keyword', false);
  final _picked = <String>{};
  Map<String, dynamic>? _run;
  StreamSubscription<Map<String, dynamic>>? _follow;

  @override
  void initState() {
    super.initState();
    widget.pick?.addListener(_picked_);
    if (widget.pick?.value != null) _group = widget.pick!.value!;
  }

  void _picked_() {
    final v = widget.pick?.value;
    if (v != null && mounted) {
      setState(() {
        _group = v;
        _q = '';
        _picked.clear();
      });
    }
  }

  @override
  void dispose() {
    widget.pick?.removeListener(_picked_);
    _follow?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => reloadCompetitor(ref, widget.comp),
      child: Loaded(profileReq(widget.comp), data: (raw) => _body(asMap(raw))),
    );
  }

  Widget _body(Map<String, dynamic> p) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final tracking = p.s('tracking') ?? 'on';
    if (tracking != 'on') {
      return ListView(padding: const EdgeInsets.only(top: 12), children: [QuietNote(trackingNote(tracking)!, icon: tracking == 'off' ? LucideIcons.pause : LucideIcons.eyeOff)]);
    }
    final ins = ref.watch(apiGet(insightsReq(widget.comp))).value;
    final insKw = asMap(ins).m('keywords');
    final keywords = p.ms('keywords'), past = p.ms('past_keywords');
    final unknownWords = const {'no-keywords': 'No keyword list yet.', 'unchecked': 'Keywords not checked.'}[widget.unknown];
    if (unknownWords != null && keywords.isEmpty && past.isEmpty) {
      return ListView(padding: const EdgeInsets.only(top: 12), children: [Empty(tr(unknownWords), icon: LucideIcons.keyRound)]);
    }
    final q = _q.trim().toLowerCase();
    bool found(Map<String, dynamic> k) => q.isEmpty || (k.s('keyword') ?? '').toLowerCase().contains(q);
    final listed = keywords.where(found).toList();
    final groups = {
      'shared': listed.where((k) => k.s('status') == 'shared').toList(),
      'theirs_only': listed.where((k) => k.s('status') == 'theirs_only').toList(),
      'mine_only': listed.where((k) => k.s('status') == 'mine_only').toList(),
      'past': past.where(found).toList(),
    };
    final rows = _sorted(groups[_group] ?? const []);
    final isPast = _group == 'past';
    final options = isPast
        ? const [SortOption('keyword', 'Keyword', descending: false), SortOption('last_position', 'Last position', descending: false), SortOption('last_seen', 'Last seen')]
        : const [SortOption('keyword', 'Keyword', descending: false), SortOption('my_position', 'You', descending: false), SortOption('their_position', 'Them', descending: false), SortOption('checked_at', 'Checked')];
    final children = <Widget>[
      if (_run != null) _runPanel(),
      ChipRow(
        items: [
          for (final g in _groups)
            ChipItem(g.$1, tr(g.$2),
                count: unknownWords != null ? null : groups[g.$1]!.length,
                leading: g.$3 == null ? null : Container(width: 8, height: 8, decoration: BoxDecoration(color: g.$3! ? c.blue : c.them, shape: BoxShape.circle))),
        ],
        selected: _group,
        onSelect: (id) => setState(() {
          _group = id;
          _picked.clear();
          if (!options.any((o) => o.id == _sort.id)) _sort = const SortState('keyword', false);
        }),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          if (keywords.length + past.length >= 11 || _q.isNotEmpty) ...[
            Expanded(child: SearchField(hint: tr('Search keywords'), onChanged: (v) => setState(() => _q = v))),
            const SizedBox(width: 8),
          ] else
            const Spacer(),
          SortButton(options: isPast ? options : options, value: options.any((o) => o.id == _sort.id) ? _sort : const SortState('keyword', false), onChanged: (s) => setState(() => _sort = s)),
        ]),
      ),
    ];
    if (rows.isEmpty) {
      const empty = {'shared': 'No shared keywords yet.', 'theirs_only': 'No keyword only they rank on.', 'mine_only': 'No keyword only you rank on.', 'past': "None yet: keywords they've lost show here."};
      children.add(q.isNotEmpty
          ? Empty(tr('No keyword matches.'), icon: LucideIcons.search, action: tr('Clear search'), onAction: () => setState(() => _q = ''))
          : Empty(tr(empty[_group]!), icon: LucideIcons.keyRound, detail: isPast ? tr('A keyword lands here when they used to rank for it and the latest check no longer shows them.') : null));
    } else {
      // When every row was checked by the same tool at the same age, that's said once under the list.
      final once = !isPast && rows.length > 1 && rows.map((k) => '${k.s('tool')}|${k.s('engine')}').toSet().length == 1 && rows.map((k) => Fmt.ago(k.s('checked_at'))).toSet().length == 1;
      children.add(GrowingList<Map<String, dynamic>>(items: rows, row: (ctx, k, _) => isPast ? _pastRow(p, k) : _row(p, k, insKw, once)));
      if (once) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('${tr('Checked')}: ', style: TextStyle(fontSize: 12.5, color: c.text2)),
            ToolLogos(engine: rows.first.s('engine'), tool: rows.first.s('tool')),
            Text(' ${Fmt.ago(rows.first.s('checked_at'))}', style: TextStyle(fontSize: 12.5, color: c.text2)),
          ]),
        ));
      }
      if (!isPast && access.canSpend() && _picked.isEmpty) {
        children.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('Touch and hold a keyword to pick several, then Refresh them.'), style: TextStyle(fontSize: 12.5, color: c.muted))));
      }
    }
    final list = ListView(padding: EdgeInsets.only(top: 12, bottom: _picked.isEmpty ? 24 : 96), children: children);
    if (_picked.isEmpty) return list;
    return Stack(children: [
      list,
      Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        child: SelectionBar(
          count: _picked.length,
          onClear: () => setState(_picked.clear),
          actions: [
            if (access.canSpend()) TextButton.icon(onPressed: () => _refresh(p, _picked.toList()), icon: const Icon(LucideIcons.refreshCw, size: 16), label: Text(tr('Refresh'))),
          ],
        ),
      ),
    ]);
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> rows) {
    final key = _sort.id, dir = _sort.descending ? -1 : 1;
    final out = [...rows];
    out.sort((a, b) {
      final x = a[key], y = b[key];
      if (x == null) return y == null ? 0 : 1; // not in the results always goes last
      if (y == null) return -1;
      final order = x is num && y is num ? x.compareTo(y) : '$x'.toLowerCase().compareTo('$y'.toLowerCase());
      return order * dir;
    });
    return out;
  }

  void _toggle(String key) => setState(() => _picked.contains(key) ? _picked.remove(key) : _picked.add(key));

  Widget _row(Map<String, dynamic> p, Map<String, dynamic> k, Map<String, dynamic> insKw, bool once) {
    final c = C.of(context);
    final key = _kwKey(k);
    final depth = k.n('depth');
    final marks = keywordMarks(context, k.s('keyword') ?? '', insKw);
    return RowTile(
      selected: _picked.contains(key),
      // Picking several only leads to Refresh, which spends checks: no picking for people who can't spend.
      onLongPress: ref.read(accessProvider).canSpend() ? () => _toggle(key) : null,
      onTap: () => _picked.isNotEmpty ? _toggle(key) : _open(p, k, insKw),
      leading: _picked.isNotEmpty ? Icon(_picked.contains(key) ? LucideIcons.squareCheck : LucideIcons.square, size: 20, color: _picked.contains(key) ? c.blue : c.muted) : null,
      title: Row(children: [
        Flexible(child: Text(k.s('keyword') ?? '')),
        if (known(k.s('country'))) Padding(padding: const EdgeInsets.only(left: 5), child: Flag(k.s('country'))),
      ]),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (marks.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 3), child: Wrap(spacing: 4, runSpacing: 4, children: marks)),
        if (!once)
          Row(children: [ToolLogos(engine: k.s('engine'), tool: k.s('tool')), Text(' ${Fmt.ago(k.s('checked_at'))}')]),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        _side(tr('You'), PosText(k.n('my_position'), depth: depth, you: true), you: true),
        const SizedBox(width: 12),
        _side(tr('Them'), PosText(k.n('their_position'), depth: depth)),
      ]),
    );
  }

  Widget _side(String label, Widget pos, {bool you = false}) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: you ? c.blueText : c.themText)),
      pos,
    ]);
  }

  Widget _pastRow(Map<String, dynamic> p, Map<String, dynamic> k) {
    return RowTile(
      onTap: () => _openPast(p, k),
      title: Row(children: [Flexible(child: Text(k.s('keyword') ?? '')), if (known(k.s('country'))) Padding(padding: const EdgeInsets.only(left: 5), child: Flag(k.s('country')))]),
      sub: Row(children: [Text('${tr('Last seen')}: ${Fmt.ago(k.s('last_seen'))} '), ToolLogos(engine: k.s('engine'), tool: k.s('tool'))]),
      trailing: _side(tr('Last position'), PosText(k.n('last_position'), depth: k.n('depth'))),
    );
  }

  void _openPast(Map<String, dynamic> p, Map<String, dynamic> k) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) => DetailPage(
          title: k.s('keyword') ?? '',
          sub: Text(tr('Past')),
          children: [
            Panel(child: Column(children: [
              FactRow(tr('Last position'), PosText(k.n('last_position'), depth: k.n('depth'), size: 15)),
              if (known(k.s('last_url'))) FactRow(tr('Their page'), LinkText(k.s('last_url')!)),
              FactRow(tr('Last seen'), Text(aDate(k.s('last_seen')))),
              if (known(k.s('tool')) || known(k.s('engine'))) FactRow(tr('Tool'), Align(alignment: Alignment.centerLeft, child: ToolLogos(engine: k.s('engine'), tool: k.s('tool')))),
            ])),
            QuietNote(tr('A keyword lands here when they used to rank for it and the latest check no longer shows them.')),
          ],
        )));
  }

  void _open(Map<String, dynamic> p, Map<String, dynamic> k, Map<String, dynamic> insKw) {
    final access = ref.read(accessProvider);
    final depth = k.n('depth');
    final theirUrl = k.s('their_url');
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (ctx) {
      final marks = keywordMarks(ctx, k.s('keyword') ?? '', insKw, long: true);
      return DetailPage(
        title: k.s('keyword') ?? '',
        sub: Row(children: [
          if (known(k.s('country'))) Padding(padding: const EdgeInsets.only(right: 6), child: Flag(k.s('country'))),
          Text(tr(_groups.firstWhere((g) => g.$1 == k.s('status'), orElse: () => _groups.first).$2)),
        ]),
        bottom: Row(children: [
          if (access.canSpend() && k.i('keyword_id') != null)
            Expanded(child: OutlinedButton.icon(style: _tight, onPressed: () { Navigator.pop(ctx); _refresh(p, [_kwKey(k)]); }, icon: const Icon(LucideIcons.refreshCw, size: 16), label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Refresh'))))),
          if (theirUrl != null) ...[
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(style: _tight, onPressed: () => compareWithMyPage(ctx, ref, widget.comp, theirUrl: theirUrl, myUrl: k.s('my_url')), icon: const Icon(LucideIcons.columns3, size: 16), label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Compare'))))),
          ],
          if (access.canEdit('tasks')) ...[
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: () => _task(p, k), icon: const Icon(LucideIcons.plus, size: 16), label: FittedBox(fit: BoxFit.scaleDown, child: Text(tr('Task'))))),
          ],
        ]),
        children: [
          Panel(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(child: _bigSide(ctx, tr('You'), k.n('my_position'), depth, k.s('my_url'), you: true)),
              const SizedBox(width: 12),
              Expanded(child: _bigSide(ctx, tr('Them'), k.n('their_position'), depth, theirUrl)),
            ]),
          ),
          if (marks.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Wrap(spacing: 6, runSpacing: 6, children: marks)),
          Panel(child: Column(children: [
            FactRow(tr('Checked'), Row(children: [ToolLogos(engine: k.s('engine'), tool: k.s('tool')), Text(' ${aDate(k.s('checked_at'))}')])),
            if (known(k.s('country'))) FactRow(tr('Country'), Row(children: [Flag(k.s('country')), const SizedBox(width: 6), Text(k.s('country')!.toUpperCase())])),
            if (known(k.s('location')) && k.s('location')!.toUpperCase() != (k.s('country') ?? '').toUpperCase()) FactRow(tr('Location'), Text(k.s('location')!)),
            if (depth != null) FactRow(tr('Results checked'), Text(Fmt.n(depth))),
          ])),
        ],
      );
    }));
  }

  Widget _bigSide(BuildContext ctx, String label, num? pos, num? depth, String? url, {bool you = false}) {
    final c = C.of(ctx);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Who(label, you: you),
      const SizedBox(height: 4),
      PosText(pos, depth: depth, you: you, size: 26),
      if (url != null) LinkText(url, text: urlPath(url)) else Text(tr('Not in the results checked'), style: TextStyle(fontSize: 12.5, color: c.muted)),
    ]);
  }

  Future<void> _task(Map<String, dynamic> p, Map<String, dynamic> k) async {
    final rival = p.s('host') ?? '';
    final kw = k.s('keyword') ?? '';
    await showNewTask(context, ref,
        title: '$rival: $kw',
        siteId: widget.comp.siteId,
        about: TaskAbout(main: 'keyword', keywords: [kw], items: [
          {'kind': 'competitor', 'ref': '${widget.comp.id}', 'label': rival},
        ], source: {
          'type': 'competitor',
          'label': '$rival: $kw',
          'host': p.m('site').s('host'),
          'facts': [kw, ?k.s('their_url')],
          'link': '#competitors/list/${widget.comp.id}',
          'key': 'keyword|${widget.comp.id}|$kw',
        }));
  }

  /// Refresh the picked keywords: same engine as the first, by their keyword ids, through the Refresh sheet; then the run
  /// is followed here, and the profile is asked again when it ends.
  Future<void> _refresh(Map<String, dynamic> p, List<String> keys) async {
    final rows = p.ms('keywords').where((k) => keys.contains(_kwKey(k))).toList();
    if (rows.isEmpty) return;
    final engine = rows.first.s('engine') ?? 'google';
    final ids = rows.where((k) => (k.s('engine') ?? 'google') == engine).map((k) => k.i('keyword_id')).whereType<int>().toSet().toList();
    if (ids.isEmpty) {
      toast(context, tr("These keywords aren't in your keyword list, so they can't be rechecked here."));
      return;
    }
    final run = await refreshKeywords(context, ids: ids, engine: engine, siteId: widget.comp.siteId);
    if (run == null || !mounted) return;
    setState(() {
      _picked.clear();
      _run = run;
    });
    final excluded = run.ms('excluded');
    if (excluded.isNotEmpty) toast(context, '${tr('Already refreshing:')} ${excluded.take(3).map((x) => x.s('keyword') ?? '').join(', ')}');
    final id = run.i('id');
    if (id == null) return;
    _follow?.cancel();
    _follow = poll('refresh/runs/$id', first: const Duration(seconds: 1), done: (r) => r.s('status') != 'queued' && r.s('status') != 'running').listen(
      (r) {
        if (mounted) setState(() => _run = r);
      },
      onError: (Object e) {
        if (mounted) toast(context, e is ApiError ? tr(e.message) : tr("That didn't work. Try again."));
      },
      onDone: () async {
        await reloadCompetitor(ref, widget.comp);
        if (mounted && _run != null) toast(context, runWords(_run!));
      },
    );
  }

  Widget _runPanel() {
    final c = C.of(context);
    final r = _run!;
    final going = r.s('status') == 'queued' || r.s('status') == 'running';
    final total = r.i('total') ?? 0, done = (r.i('done') ?? 0) + (r.i('failed') ?? 0);
    final stop = r.s('stop_reason');
    return Panel(
      padding: const EdgeInsets.all(12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (going)
            SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.blue))
          else
            Icon(r.s('status') == 'done' && (r.i('failed') ?? 0) == 0 ? LucideIcons.circleCheck : LucideIcons.triangleAlert, size: 16, color: r.s('status') == 'done' && (r.i('failed') ?? 0) == 0 ? c.up : c.warn),
          const SizedBox(width: 8),
          Expanded(child: Text(runWords(r), style: const TextStyle(fontWeight: FontWeight.w600))),
          if (!going) IconButton(tooltip: tr('Close'), onPressed: () => setState(() => _run = null), icon: const Icon(LucideIcons.x, size: 18)),
        ]),
        if (going && total > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(minHeight: 6, value: (done / total).clamp(0, 1).toDouble())),
          ),
        if (!going && known(stop)) Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr(stop!), style: TextStyle(fontSize: 12.5, color: c.text2))),
      ]),
    );
  }
}

/// Small marks beside a keyword, from the same checks (comp-profile-tabs.js keywordMarks). "Not captured" stays silent.
List<Widget> keywordMarks(BuildContext context, String keyword, Map<String, dynamic> insKw, {bool long = false}) {
  final c = C.of(context);
  final f = insKw.m('features').m(keyword);
  Widget mark(String text, String tip, {bool you = false, IconData icon = LucideIcons.sparkles}) => TapTip(
        message: tip,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: you ? c.bluePale : c.themPale, borderRadius: BorderRadius.circular(6)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 11, color: you ? c.blueText : c.themText),
            const SizedBox(width: 3),
            Text(long ? tip : text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: you ? c.blueText : c.themText)),
          ]),
        ),
      );
  const rich = {'rating': 'Star rating', 'faq': 'FAQ', 'sitelinks': 'Sitelinks', 'video': 'Video'};
  final out = <Widget>[];
  if (f.s('snippet') == 'them') out.add(mark(tr('Snippet'), tr('They hold the featured snippet')));
  if (f.s('snippet') == 'me') out.add(mark(tr('Your snippet'), tr('You hold the featured snippet'), you: true));
  final r = f.l('rich');
  if (r.isNotEmpty) out.add(mark(tr('Rich result'), r.map((x) => tr(rich['$x'] ?? '$x')).join(', '), icon: LucideIcons.circleDot));
  if (f.b('ai')) out.add(mark('AI', tr('AI Overview shown')));
  final pages = insKw.m('cannibal').i(keyword);
  if (pages != null && pages > 1) out.add(mark(many(pages, '{n} page', '{n} pages'), tr('Different pages of theirs ranked across checks.'), icon: LucideIcons.files));
  return out;
}

final _tight = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8));
