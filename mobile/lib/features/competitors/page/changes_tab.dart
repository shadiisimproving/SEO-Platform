import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/sheets.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'c_shared.dart';
import 'compare.dart';

/// Changes: the competitor's timeline, the first thing its page shows (comp-list.js timelineBody, comp-profile-tabs.js
/// changesTab): chips by kind with counts, a period, rows grouped by day. The same page with the same kind of change in
/// the period is one row (×3), dated by its latest. Tap a row for everything known about it.
class ChangesTab extends ConsumerStatefulWidget {
  const ChangesTab(this.comp, {super.key});
  final CompRef comp;
  @override
  ConsumerState<ChangesTab> createState() => _ChangesTabState();
}

class _Group {
  _Group(this.e, this.all);
  final Map<String, dynamic> e;
  final List<Map<String, dynamic>> all;
}

String _groupKey(Map<String, dynamic> e) {
  final kind = e.s('kind') ?? '';
  return '${isMove(kind) ? 'k:${e.s('keyword')}' : 'u:${e.s('url') ?? ''}'}|$kind';
}

class _ChangesTabState extends ConsumerState<ChangesTab> {
  String _filter = 'all';
  int _days = 0;
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final req = profileReq(widget.comp);
    return RefreshIndicator(
      onRefresh: () => reloadCompetitor(ref, widget.comp),
      child: Loaded(req, data: (raw) => _list(asMap(raw))),
    );
  }

  Widget _list(Map<String, dynamic> p) {
    final c = C.of(context);
    final every = p.ms('timeline');
    final since = _days > 0 ? DateTime.now().subtract(Duration(days: _days)) : null;
    final inPeriod = since == null ? every : every.where((e) => (DateTime.tryParse(e.s('at') ?? '') ?? DateTime(2000)).isAfter(since)).toList();
    final q = _q.trim().toLowerCase();
    bool found(Map<String, dynamic> e) =>
        q.isEmpty || [e.s('keyword'), e.s('url'), e.m('page').s('title'), e.s('title'), kindWord(e.s('kind') ?? '')].any((v) => (v ?? '').toLowerCase().contains(q));
    final searched = inPeriod.where(found).toList();
    List<Map<String, dynamic>> ofKind(List<String>? kinds, List<Map<String, dynamic>> l) => kinds == null ? l : l.where((e) => kinds.contains(e.s('kind'))).toList();
    final chips = [
      for (final f in timelineFilters)
        if (f.$1 == 'all' || f.$1 == _filter || ofKind(f.$3, searched).isNotEmpty) ChipItem(f.$1, trc(f.$2), count: ofKind(f.$3, searched).length),
    ];
    final filter = timelineFilters.firstWhere((f) => f.$1 == _filter, orElse: () => timelineFilters.first);
    final shown = ofKind(filter.$3, searched);

    final tools = <Widget>[
      if (every.length >= 11 || _q.isNotEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search pages, keywords, titles'), onChanged: (v) => setState(() => _q = v))),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [for (final d in const [(7, '7 days'), (30, '30 days'), (0, 'All')]) ButtonSegment(value: d.$1, label: Text(tr(d.$2)))],
          selected: {_days},
          onSelectionChanged: (s) => setState(() => _days = s.first),
        ),
      ),
      ChipRow(items: chips, selected: _filter, onSelect: (id) => setState(() => _filter = id)),
    ];
    if (shown.isEmpty) {
      final crawl = p.m('crawl');
      final blocked = crawl.s('status') == 'blocked' && ['edits', 'new', 'gone'].contains(filter.$1);
      final early = !crawl.b('baseline_done') && !blocked;
      final words = _q.isNotEmpty
          ? tr('No change matches these filters.')
          : blocked
              ? tr("Site blocks bots: page changes can't be tracked.")
              : early
                  ? tr('Nothing yet: changes show from the second read.')
                  : filter.$1 == 'rank'
                      ? tr('No moves yet: a move needs two checks by one tool.')
                      : _days > 0 && every.isNotEmpty
                          ? tr('Nothing in this period')
                          : tr('Nothing here yet.');
      return ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [...tools, Empty(words, icon: LucideIcons.clock)]);
    }
    // Repeats in one row, then rows by the day of their latest change (the list comes newest first).
    final groups = <String, _Group>{};
    for (final e in shown) {
      groups.putIfAbsent(_groupKey(e), () => _Group(e, [])).all.add(e);
    }
    final byDay = <String, List<_Group>>{};
    for (final g in groups.values) {
      byDay.putIfAbsent((g.e.s('at') ?? '').padRight(10).substring(0, 10), () => []).add(g);
    }
    final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));
    final children = <Widget>[...tools];
    for (final d in days) {
      children.add(DayHead(dayWords(d)));
      children.add(GrowingList<_Group>(items: byDay[d]!, row: (ctx, g, _) => _row(p, g)));
    }
    if (groups.length < shown.length) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text(trf('{n} changes in {rows} rows: the same page with the same kind of change is one row (×).', {'n': Fmt.n(shown.length), 'rows': Fmt.n(groups.length)}),
            style: TextStyle(fontSize: 12.5, color: c.text2)),
      ));
    }
    return ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: children);
  }

  Widget _row(Map<String, dynamic> p, _Group g) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final e = g.e;
    final kind = e.s('kind') ?? '';
    final tone = kindTone(kind);
    final move = isMove(kind);
    final url = e.s('url');
    final title = move ? (e.s('keyword') ?? '') : readable(e.m('page').s('title'));
    final short = shortChange(e);
    return RowTile(
      onTap: () => openChange(context, ref, widget.comp, p, g.e, all: g.all),
      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          KindBadge(kindWord(kind), isNew: tone == 'up', gone: tone == 'down'),
          if (g.all.length > 1)
            Padding(
              padding: const EdgeInsets.only(left: 6),
              child: Text('×${Fmt.n(g.all.length)}', semanticsLabel: many(g.all.length, '{n} change', '{n} changes'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
            ),
        ]),
        const SizedBox(height: 4),
        Text(title.isNotEmpty ? title : urlPath(url), maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title.isNotEmpty && url != null) Text(urlPath(url), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted, fontSize: 12.5)),
        if (short.isNotEmpty || move)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(children: [
              Flexible(child: Text(short, maxLines: 2, overflow: TextOverflow.ellipsis)),
              if (move) Padding(padding: const EdgeInsets.only(left: 6), child: ToolLogos(engine: e.s('engine'), tool: e.s('tool'))),
            ]),
          ),
      ]),
      below: Wrap(spacing: 8, runSpacing: 6, children: [
        if (url != null && !move && kind != 'page_gone') RowButton(tr('Compare with my page'), icon: LucideIcons.columns3, onPressed: () => compareWithMyPage(context, ref, widget.comp, theirUrl: url)),
        if (access.canEdit('tasks')) RowButton(tr('Task'), icon: LucideIcons.plus, onPressed: () => changeTask(context, ref, widget.comp, p, e)),
      ]),
    );
  }
}

/// A task about one change: named for the competitor and the change, linked to the competitor (comp-list.js timelineFind).
Future<void> changeTask(BuildContext context, WidgetRef ref, CompRef comp, Map<String, dynamic> p, Map<String, dynamic> e) async {
  final rival = p.s('host') ?? '';
  final word = kindWord(e.s('kind') ?? '');
  final keyword = e.s('keyword'), url = e.s('url');
  final about = keyword ?? (url == null ? null : shortUrl(url));
  await showNewTask(
    context,
    ref,
    title: '$rival: $word${about != null ? ' · $about' : ''}',
    siteId: comp.siteId,
    about: TaskAbout(
      main: 'competitor',
      items: [
        {'kind': 'competitor', 'ref': '${comp.id}', 'label': rival},
      ],
      source: {
        'type': 'competitor',
        'label': '$rival: $word',
        'host': p.m('site').s('host'),
        'facts': [?keyword, ?url, if (e.s('at') != null) aDate(e.s('at'))],
        'link': '#competitors/list/${comp.id}',
        'key': 'timeline|${comp.id}|${e.s('kind')}|${keyword ?? url ?? ''}|${e.s('at') ?? ''}',
      },
    ),
  );
}

/// Everything known about one change: before and after, the AI summary, the page's facts or the move's (a full page).
Future<void> openChange(BuildContext context, WidgetRef ref, CompRef comp, Map<String, dynamic> p, Map<String, dynamic> e, {List<Map<String, dynamic>>? all}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _ChangePage(comp: comp, p: p, e: e, all: all ?? [e])));
}

class _ChangePage extends ConsumerWidget {
  const _ChangePage({required this.comp, required this.p, required this.e, required this.all});
  final CompRef comp;
  final Map<String, dynamic> p, e;
  final List<Map<String, dynamic>> all;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final kind = e.s('kind') ?? '';
    final move = isMove(kind);
    final url = e.s('url');
    final title = move ? (e.s('keyword') ?? '') : readable(e.m('page').s('title'));
    final page = e.m('page');
    return DetailPage(
      title: title.isNotEmpty ? title : urlPath(url),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          KindBadge(kindWord(kind), isNew: kindTone(kind) == 'up', gone: kindTone(kind) == 'down'),
          const SizedBox(width: 8),
          Text(aDate(e.s('at'))),
        ]),
        if (url != null) LinkText(url),
      ]),
      bottom: Row(children: [
        if (url != null && !move && kind != 'page_gone')
          Expanded(child: OutlinedButton.icon(onPressed: () => compareWithMyPage(context, ref, comp, theirUrl: url), icon: const Icon(LucideIcons.columns3, size: 16), label: Text(tr('Compare')))),
        if (url != null && !move && kind != 'page_gone' && access.canEdit('tasks')) const SizedBox(width: 8),
        if (access.canEdit('tasks')) Expanded(child: FilledButton.icon(onPressed: () => changeTask(context, ref, comp, p, e), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Task')))),
      ]),
      children: [
        // Each change of the row with its own before and after (a group lists them all, newest first).
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < all.length; i++) ...[
              if (i > 0) Divider(height: 24, color: c.line),
              if (all.length > 1) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(aDate(all[i].s('at')), style: TextStyle(fontWeight: FontWeight.w700, color: c.text2, fontSize: 12.5))),
              Text(kindWord(all[i].s('kind') ?? ''), style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              if (isMove(kind))
                Row(children: [Text(shortChange(all[i]), style: const TextStyle(fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])), const SizedBox(width: 8), ToolLogos(engine: all[i].s('engine'), tool: all[i].s('tool'))])
              else if (kind == 'new_page' || kind == 'page_gone')
                Text(shortChange(all[i]), style: TextStyle(color: c.text2))
              else
                ChangeDetail(all[i]),
              if (!isMove(kind)) _Summary(all[i]),
            ],
          ]),
        ),
        if (move) ...[SubHead(padding: compHeadPad, tr('Details')), Panel(child: Column(children: moveFactRows(context, e)))],
        if (!move && page.isNotEmpty) ...[SubHead(padding: compHeadPad, tr('Details')), Panel(child: Column(children: pageFactRows(context, page)))],
      ],
    );
  }
}

/// The optional AI summary of a change (change-summary.js): a kept answer shows at once; else, when summaries are on,
/// one button asks (POST `changes/<id>/summary` with the language).
class _Summary extends ConsumerStatefulWidget {
  const _Summary(this.e);
  final Map<String, dynamic> e;
  @override
  ConsumerState<_Summary> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<_Summary> {
  String? _text, _error;
  bool _busy = false;

  bool _usable(String? w) {
    final words = (w ?? '').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    return words.join(' ').length >= 8 && words.length >= 2;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final id = widget.e.i('id');
    if (id == null) return const SizedBox.shrink();
    final lang = Words.lang == 'fr' ? 'fr' : 'en';
    final held = widget.e.m('summaries').m(lang).s('text');
    final text = _text ?? (_usable(held) ? held : null);
    if (text != null) {
      return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: const TextStyle(height: 1.4)),
          const SizedBox(height: 6),
          Row(children: [Icon(LucideIcons.sparkles, size: 13, color: c.muted), const SizedBox(width: 4), Text(tr('Written by AI, may be wrong.'), style: TextStyle(fontSize: 12, color: c.muted))]),
        ]),
      );
    }
    if (!(ref.watch(bootProvider)?.summariesOn ?? false)) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        TextButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  setState(() {
                    _busy = true;
                    _error = null;
                  });
                  try {
                    final a = asMap(await Api.instance.post('changes/$id/summary', {'language': lang}));
                    if (mounted) setState(() => _text = a.s('text'));
                  } on ApiError catch (err) {
                    if (mounted) setState(() => _error = tr(err.message));
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          icon: const Icon(LucideIcons.sparkles, size: 15),
          label: Text(tr(_busy ? 'Summarising…' : 'Summarise with AI')),
        ),
        if (_error != null) Text(_error!, style: TextStyle(color: c.down, fontSize: 13)),
      ]),
    );
  }
}
