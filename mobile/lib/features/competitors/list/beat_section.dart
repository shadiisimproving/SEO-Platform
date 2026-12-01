import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../../common/note_sheet.dart';
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'list_data.dart';

/// They beat you on (comp-summary.js keywordsHtml): keywords where a competitor is above you, most competitors ahead first.
/// Each row: the keyword, your place and its last move, who's ahead as logos with their place. Tap: its details.
class BeatSection extends StatefulWidget {
  const BeatSection({super.key, required this.value, required this.noneOn, required this.rivalHost, required this.onRetry});
  final AsyncValue<dynamic> value;
  final bool noneOn;
  final String? rivalHost; // one competitor picked on its card
  final VoidCallback onRetry;
  @override
  State<BeatSection> createState() => _BeatSectionState();
}

const _kwSorts = [SortOption('ahead', 'Ahead of you'), SortOption('position', 'Your position', descending: false), SortOption('keyword', 'Keyword', descending: false)];

class _BeatSectionState extends State<BeatSection> {
  String _q = '';
  String _rival = ''; // a host chosen in the sheet ('' = all, unless one is picked on a card)
  SortState _sort = const SortState('ahead', true);

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = widget.value;
    final d = v.value == null ? null : asMap(v.value);
    if (d == null) {
      if (v.hasError) return Failed(v.error!, onRetry: widget.onRetry);
      return const Loading(blocks: 3);
    }
    final coverage = d['coverage'].m;
    final total = d['total'].integer ?? 0;
    if (total == 0 && (coverage['checked'].integer ?? 0) > 0 && widget.noneOn) {
      return Empty(tr('None tracked for keywords'), detail: tr('Set a competitor to On above to see where they beat you.'), icon: LucideIcons.eyeOff);
    }
    if (total == 0) {
      final noChecks = (coverage['checked'].integer ?? 0) == 0;
      return Empty(
        tr(noChecks ? 'No ranking check yet' : 'Nothing here'),
        detail: tr(noChecks ? "Positions appear after your keywords' first check. Viewing never spends one." : 'No competitor beats you on any keyword checked.'),
        icon: LucideIcons.trendingUp,
      );
    }
    final all = d['keywords'].l.map((x) => x.m).toList();
    final q = _q.toLowerCase();
    final searched = all.where((k) => q.isEmpty || (k['keyword'].str ?? '').toLowerCase().contains(q)).toList();
    final rivals = <String, Map<String, Object?>>{};
    for (final k in all) {
      for (final a in k['rivals_ahead'].l) {
        rivals[a.m['host'].str ?? ''] = a.m;
      }
    }
    final names = rivals.values.toList()..sort((a, b) => nameOf(a).compareTo(nameOf(b)));
    final pick = widget.rivalHost ?? _rival;
    final picked = pick.isEmpty ? searched : searched.where((k) => k['rivals_ahead'].l.any((a) => a.m['host'] == pick)).toList();
    num? value(Map<String, Object?> k) => switch (_sort.id) { 'position' => k['my_best'].m['position'].number, 'ahead' => k['rivals_ahead'].l.length, _ => null };
    final shown = [...picked]
      ..sort((a, b) {
        if (_sort.id == 'keyword') return (a['keyword'].str ?? '').compareTo(b['keyword'].str ?? '') * (_sort.descending ? -1 : 1);
        final x = value(a), y = value(b);
        if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0); // unknown always last
        return x.compareTo(y) * (_sort.descending ? -1 : 1);
      });
    // When every row shown shares where and when it was checked, it's said once under the list.
    String where(Map<String, Object?> k) => '${k['country']} · ${k['engine']} · ${k['tool']}|${agoShort(k['checked_at'].str)}';
    final once = shown.length > 1 && shown.map(where).toSet().length == 1;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
        child: Row(children: [
          Expanded(child: SearchField(hint: tr('Search keywords'), onChanged: (s) => setState(() => _q = s.trim()))),
          const SizedBox(width: 8),
          SortButton(
            options: _kwSorts,
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
            extra: names.length > 1 && widget.rivalHost == null
                ? (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text(tr('Competitor'), style: Theme.of(ctx).textTheme.titleSmall)),
                      RadioGroup<String>(
                        groupValue: _rival,
                        onChanged: (h) {
                          setState(() => _rival = h ?? '');
                          Navigator.pop(ctx);
                        },
                        child: Column(children: [
                          RadioListTile<String>(value: '', title: Text('${tr('All competitors')} (${Fmt.n(searched.length)})')),
                          for (final a in names)
                            RadioListTile<String>(
                              value: a['host'].str ?? '',
                              secondary: DomainLogo(a['host'].str ?? '', size: 20, them: true),
                              title: Text('${nameOf(a)} (${Fmt.n(searched.where((k) => k['rivals_ahead'].l.any((x) => x.m['host'] == a['host'])).length)})'),
                            ),
                        ]),
                      ),
                    ])
                : null,
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text(tr('Most competitors ahead first.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
      ),
      if (shown.isEmpty)
        q.isNotEmpty ? Empty(tr('No keyword matches.'), icon: LucideIcons.searchX) : Empty(tr('Nothing matches these filters'), detail: tr('Pick another competitor.'))
      else
        GrowingList<Map<String, Object?>>(items: shown, row: (ctx, k, _) => _KeywordRow(k, once: once)),
      if (once)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(trf('All checked with {tool}, {when}.', {'tool': _whereWords(shown.first), 'when': agoShort(shown.first['checked_at'].str)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
        ),
      if (total > all.length)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(trf('{sent} of {total}, most competitors ahead first', {'sent': Fmt.n(all.length), 'total': Fmt.n(total)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
        ),
    ]);
  }
}

String _whereWords(Map<String, Object?> k) => [k['country'].str?.toUpperCase(), engineName(k['engine'].str), k['tool'].str].where((s) => s != null && s.isNotEmpty).join(' · ');

/// Your last move on a keyword, in words (moveCell): up and down are status, with an arrow.
(String words, int dir)? myMove(Map<String, Object?> k) {
  final move = k['my_move'].m;
  if (move.isEmpty) return (tr('First check'), 0);
  if (!move['changed'].yes) return ('${tr('No change')} · ${tr('Since')} ${agoShort(move['at'].str)}', 0);
  final was = move['was'].integer, now = k['my_best'].m['position'].integer;
  if (was == null) return (tr('Now in the results'), 1);
  if (now == null) return (tr('Out of the results'), -1);
  return (trf(was > now ? 'Up {n}' : 'Down {n}', {'n': Fmt.n((was - now).abs())}), was > now ? 1 : -1);
}

class _KeywordRow extends StatelessWidget {
  const _KeywordRow(this.k, {required this.once});
  final Map<String, Object?> k;
  final bool once;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final best = k['my_best'].m;
    final now = best['position'].integer;
    final move = myMove(k);
    final ahead = k['rivals_ahead'].l.map((x) => x.m).toList();
    return RowTile(
      title: Row(children: [
        Flexible(child: Text(k['keyword'].str ?? '')),
        if (k['country'].str != null) Padding(padding: const EdgeInsets.only(left: 5), child: Flag(k['country'].str)),
      ]),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (!once) Text('${_whereWords(k)} · ${agoShort(k['checked_at'].str)}'),
        if (move != null)
          Text(move.$1, style: TextStyle(color: move.$2 > 0 ? c.up : (move.$2 < 0 ? c.down : c.text2), fontWeight: move.$2 == 0 ? FontWeight.w400 : FontWeight.w600)),
      ]),
      trailing: Semantics(
        label: '${tr('Your position')}: ${posText(now, k['depth'].number)}',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(tr('You'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.blueText)),
          BigNumber(now == null ? '>${Fmt.n(k['depth'].number ?? 10)}' : Fmt.n(now), muted: now == null),
        ]),
      ),
      below: Wrap(spacing: 8, runSpacing: 6, children: [
        for (final a in ahead)
          Semantics(
            label: '${nameOf(a)} #${Fmt.n(a['position'].number)}',
            excludeSemantics: true,
            child: Container(
              padding: const EdgeInsets.fromLTRB(3, 3, 8, 3),
              decoration: BoxDecoration(color: c.themPale, borderRadius: BorderRadius.circular(99)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                DomainLogo(a['host'].str ?? '', size: 18, them: true),
                const SizedBox(width: 5),
                Text('#${Fmt.n(a['position'].number)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.themText, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
            ),
          ),
      ]),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => KeywordBeatDetail(k))),
    );
  }
}

/// A keyword they beat you on (openKeywordPanel): your place and its move, who's ahead with their pages, Task, Note.
class KeywordBeatDetail extends ConsumerWidget {
  const KeywordBeatDetail(this.k, {super.key});
  final Map<String, Object?> k;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final now = k['my_best'].m['position'].integer;
    final depth = k['depth'].integer ?? 10;
    final ahead = k['rivals_ahead'].l.map((x) => x.m).toList();
    final best = ahead.fold<int?>(null, (m, a) => m == null || (a['position'].integer ?? 99) < m ? a['position'].integer : m);
    final move = myMove(k);
    final host = k['my_best'].m['host'].str ?? (k['my_sites'].l.isEmpty ? null : '${k['my_sites'].l.first}');
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    final siteId = sites.where((s) => s.host == host).firstOrNull?.id;
    final keyword = k['keyword'].str ?? '';
    final who = ahead.map((a) => a['host'].str ?? '').toList();
    return DetailPage(
      title: keyword,
      sub: Text([k['country'].str, engineName(k['engine'].str), k['tool'].str, agoShort(k['checked_at'].str)].where((s) => s != null && s.isNotEmpty).join(' · ')),
      bottom: Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            icon: const Icon(LucideIcons.notebookPen, size: 16),
            label: Text(tr('Add a note')),
            onPressed: () => showAddNote(context, ref, NoteAbout('keyword', keyword: keyword, label: '“$keyword”', siteId: siteId)),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: Text(tr('Task')),
            onPressed: () => showNewTask(
              context,
              ref,
              title: '${tr('Competitors ahead on')} $keyword',
              siteId: siteId,
              about: TaskAbout(
                main: 'keyword',
                keywords: [keyword],
                source: {
                  'type': 'competitor',
                  'label': keyword,
                  'host': host,
                  'facts': [engineName(k['engine'].str), k['tool'].str, ...who.take(3)].where((s) => s != null && s.isNotEmpty).toList(),
                  'link': '#competitors/summary',
                  'key': 'summary|keyword|${k['keyword_id']}',
                },
              ),
            ),
          ),
        ),
      ]),
      children: [
        NumGrid([
          NumCard(
            label: tr('Your position'),
            value: now == null ? '>${Fmt.n(depth)}' : Fmt.n(now),
            under: Text(now == null ? trf('Not in the top {n}', {'n': Fmt.n(depth)}) : (move?.$1 ?? ''), style: TextStyle(color: move == null || move.$2 == 0 ? null : (move.$2 > 0 ? c.up : c.down))),
          ),
          NumCard(label: tr('Competitors ahead'), value: Fmt.n(ahead.length)),
          NumCard(label: tr('Best of them'), value: best == null ? '—' : Fmt.n(best)),
        ]),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 8), child: Semantics(header: true, child: Text(tr('Ahead of you'), style: Theme.of(context).textTheme.titleMedium))),
        Panel(
          child: Column(children: [
            for (var i = 0; i < ahead.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              RowTile(
                leading: DomainLogo(ahead[i]['host'].str ?? '', size: 22, them: true),
                title: Text(nameOf(ahead[i])),
                sub: ahead[i]['url'].str == null ? null : Text(pathOf(ahead[i]['url'].str), style: TextStyle(color: c.blueText)),
                trailing: BigNumber('#${Fmt.n(ahead[i]['position'].number)}'),
                onTap: ahead[i]['url'].str == null ? null : () => openLink(ahead[i]['url'].str!),
              ),
            ],
          ]),
        ),
        if (siteId != null && ahead.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
              icon: const Icon(LucideIcons.columns3, size: 16),
              label: Text(tr('Compare pages')),
              onPressed: () => context.push('/competitors/${ahead.first['id']}?site=$siteId&tab=pairs'),
            ),
          ),
      ],
    );
  }
}
