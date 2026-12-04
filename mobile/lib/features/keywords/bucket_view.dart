import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/period.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/top_bar.dart' show Pill, showPeriodSheet;
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import 'kw_common.dart';
import 'kw_widgets.dart';

/// Keywords → By bucket: where the keywords stand, as the web's By bucket board (keywords-real.js bucketView) with the new
/// design's ladder and biggest moves (ocean-keywords-pages.js) and the Keywords by ranking card (rank-trends.js).
/// Positions come from Search Console (7-day averages) or our checks, never one for "before" and the other for "now".
class BucketView extends ConsumerStatefulWidget {
  const BucketView({super.key, required this.rows, required this.engine, required this.allSites});
  final List<KwRow> rows;
  final String engine;
  final bool allSites;
  @override
  ConsumerState<BucketView> createState() => _BucketViewState();
}

const _bands = [('top3', 'Top 3'), ('top10', '4 to 10'), ('top20', '11 to 20'), ('top50', '21 to 50'), ('out', 'Outside top 50')];

String _bandOf(num? p) {
  if (p == null) return 'out';
  if (p <= 3) return 'top3';
  if (p <= 10) return 'top10';
  if (p <= 20) return 'top20';
  if (p <= 50) return 'top50';
  return 'out';
}

class _Item {
  _Item(this.row, this.p, {this.avg, this.checked = true, this.nodata = false, this.depth, this.move, this.wasBand, this.thenBand});
  final KwRow row;
  final num? p, avg;
  final bool checked, nodata;
  final num? depth;
  final ({String kind, num n})? move; // diff (n places, + is up), new, lost
  final String? wasBand, thenBand;
  String get band => _bandOf(p);
}

typedef MoveItem = ({KwRow row, num was, num now, num by});

class _BucketViewState extends ConsumerState<BucketView> {
  final Set<String> _open = {};
  String _rt = 'top';
  bool _rtMore = false;

  @override
  Widget build(BuildContext context) {
    final src = ref.watch(rankSourceProvider);
    final period = ref.watch(periodProvider);
    final last = ref.watch(lastDayProvider);
    final w = period.window(last);
    final c = C.of(context);
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Seg<String>(items: [('gsc', tr('Search Console')), ('checks', tr('Our checks'))], value: src, onChanged: (v) => ref.read(rankSourceProvider.notifier).set(v)),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        child: Row(children: [
          Pill(
            onTap: () => showPeriodSheet(context, ref),
            semantic: trf('Period: {period}. Change period', {'period': period.label}),
            child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(LucideIcons.calendar, size: 16), const SizedBox(width: 6), Text(period.short, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))]),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(w.compareLabel, maxLines: 2, style: TextStyle(fontSize: 12, color: c.muted))),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Text(
          tr(src == 'gsc'
              ? "Search Console: Google's own average position for real searches, over 7 days, in the keyword's country when Google has it. Our checks: one reading from one place, only since 11 Nov 2026."
              : 'Our checks: one reading from one place and one tool. They started on 11 Nov 2026, so a longer period has no "before" yet.'),
          style: TextStyle(fontSize: 12, color: c.muted),
        ),
      ),
    ]);
    final site = ref.watch(siteProvider);
    final through = ref.watch(apiGet(rankingsReq)).value?.map['data_through'].str;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      _ladderAndMoves(context, src, site, through),
      if (widget.engine == 'google') _rankTrends(context, src, site),
      _board(context, src, site, w),
    ]);
  }

  // ---- the ladder and the biggest moves (Search Console: now vs four weeks before; ours: last check vs the one before) ----
  Widget _ladderAndMoves(BuildContext context, String src, int? site, String? through) {
    final gsc = src == 'gsc' && widget.engine == 'google';
    if (!gsc) {
      final list = [
        for (final r in widget.rows)
          () {
            final v = r.view(widget.engine), m = v.main;
            final now = m?['status'] == 'ok' ? (m!['p'].number ?? double.infinity) : null;
            final was = v.was ?? (v.move == 'new' || v.move == 'out' ? double.infinity : null);
            return (row: r, now: now, was: v.move != null ? was : null);
          }(),
      ];
      return _ladderCards(context, list, tr('Last check'), tr('Check before'), ours: true);
    }
    if (!Day.valid(through)) return Panel(padding: const EdgeInsets.all(14), child: Text(tr('No Search Console data yet.')));
    final req = Req('rankings/positions', {'site_id': ?site, 'then': Day.add(through!, -28), 'to': through});
    return Loaded(req, blocks: 1, data: (d) {
      final rows = d.map['rows'].map;
      final list = [
        for (final r in widget.rows)
          (row: r, now: rows['${r.siteId}:${r.keywordId}'].map['now'].number, was: rows['${r.siteId}:${r.keywordId}'].map['then'].number),
      ];
      // Biggest moves on Search Console are the server's moves (moves.py: 1 place or more, 10 impressions in each week,
      // new / lost), the same rule as Up and Down on Positions.
      final moves = <MoveItem>[
        for (final r in widget.rows)
          if (rows['${r.siteId}:${r.keywordId}'].map['move'].map case final mv when mv.isNotEmpty && mv['kind'] != 'same')
            (
              row: r,
              was: mv['kind'] == 'new' ? double.infinity : mv['was'].number ?? double.infinity,
              now: mv['kind'] == 'lost' ? double.infinity : mv['now'].number ?? double.infinity,
              by: mv['kind'] == 'new' ? 1000 : mv['kind'] == 'lost' ? -1000 : mv['places'].number ?? 0,
            ),
      ];
      final compared = rows.values.where((x) => x.map['move'] != null).length;
      final span = d.map['through'].map.values.firstOrNull.map;
      return _ladderCards(context, list, trf('Week to {day}', {'day': Fmt.dayShort(span['now'].str ?? through)}), trf('Week to {day}', {'day': Fmt.dayShort(span['then'].str ?? Day.add(through, -28))}), ours: false, gscMoves: moves, gscCompared: compared);
    });
  }

  Widget _ladderCards(BuildContext context, List<({KwRow row, num? now, num? was})> list, String nowWord, String wasWord, {required bool ours, List<MoveItem>? gscMoves, int gscCompared = 0}) {
    final c = C.of(context);
    final rungs = ours
        ? [('Top 3', 0.0, 3.0), ('4 – 10', 3.0, 10.0), ('11 – 20', 10.0, 20.0), ('Lower or not found', 20.0, double.infinity)]
        : [('Top 3', 0.0, 3.5), ('4 – 10', 3.5, 10.5), ('11 – 20', 10.5, 20.5), ('Lower', 20.5, double.infinity)];
    int count(bool now, double lo, double hi) => list.where((x) {
          final v = now ? x.now : x.was;
          return v != null && v > lo && v <= hi;
        }).length;
    final counts = [for (final r in rungs) (r.$1, count(true, r.$2, r.$3), count(false, r.$2, r.$3))];
    final top = math.max(1, counts.fold<int>(0, (m, x) => math.max(m, math.max(x.$2, x.$3))));
    final compared = list.where((x) => x.was != null).length;
    final ladder = Panel(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHead(tr('Keyword positions'), trailing: Padding(padding: const EdgeInsets.only(right: 8), child: Text(ours ? tr('Our checks') : tr('Search Console'), style: TextStyle(fontSize: 12, color: c.muted)))),
        if (!counts.any((x) => x.$2 > 0 || x.$3 > 0))
          Padding(padding: const EdgeInsets.all(14), child: Text(tr(ours ? 'No positions yet. Press Refresh to check them.' : 'No Search Console impressions in these 7 days'), style: TextStyle(color: c.text2)))
        else ...[
          for (final x in counts)
            Semantics(
              label: '${tr(x.$1)}: ${Fmt.n(x.$2)}, ${tr('was')} ${compared > 0 ? Fmt.n(x.$3) : '—'}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                child: Row(children: [
                  SizedBox(width: 96, child: Text(tr(x.$1), style: TextStyle(fontSize: 12.5, color: c.text2))),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _bar(context, x.$2 / top, c.blue),
                      if (compared > 0) Padding(padding: const EdgeInsets.only(top: 3), child: _bar(context, x.$3 / top, c.prev)),
                    ]),
                  ),
                  SizedBox(
                    width: 64,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(Fmt.n(x.$2), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                      Text(compared > 0 ? '${tr('was')} ${Fmt.n(x.$3)}' : '—', style: TextStyle(fontSize: 12, color: c.muted)),
                    ]),
                  ),
                ]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Wrap(spacing: 14, children: [_key(context, c.blue, nowWord), _key(context, c.prev, wasWord)]),
          ),
        ],
      ]),
    );
    // Biggest moves: up to 4 up and 3 down, 1 place or more (moves.py, both rankings).
    String place(num p) => p == double.infinity ? (ours ? '>${Fmt.n(10)}' : '—') : (ours ? Fmt.n(p) : dec1(p));
    final moved = gscMoves != null
        ? [for (final m in gscMoves) (x: (row: m.row, now: m.now, was: m.was), by: m.by)]
        : [
            for (final x in list)
              if (x.now != null && x.was != null && !(x.now == double.infinity && x.was == double.infinity)) (x: x, by: (x.was == double.infinity ? 101 : x.was!) - (x.now == double.infinity ? 101 : x.now!)),
          ].where((m) => m.by.abs() >= 1).toList();
    // Nothing compared is not "nothing moved": Search Console's data or our checks don't reach the time before.
    final noCompare = gscMoves != null ? gscCompared == 0 : compared == 0;
    final ups = (moved.where((m) => m.by > 0).toList()..sort((a, b) => b.by.compareTo(a.by))).take(4).toList();
    final downs = (moved.where((m) => m.by < 0).toList()..sort((a, b) => a.by.compareTo(b.by))).take(3).toList();
    Widget moveRow(({({KwRow row, num? now, num? was}) x, num by}) m) {
      final gone = m.x.now == double.infinity || m.x.was == double.infinity;
      return InkWell(
        onTap: () => context.push('/keywords/keyword/${m.x.row.keywordId}?site_id=${m.x.row.siteId}&engine=${widget.engine}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.x.row.keyword, style: const TextStyle(fontWeight: FontWeight.w600)),
                if (widget.allSites) Text(m.x.row.site, style: TextStyle(fontSize: 12, color: c.muted)),
              ]),
            ),
            Text('${place(m.x.was!)} → ', style: TextStyle(fontSize: 12.5, color: c.text2)),
            Text(place(m.x.now!), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            gone ? Tag(tr(m.by > 0 ? 'New' : 'Lost'), tone: m.by > 0 ? Tone.up : Tone.down, icon: m.by > 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown) : Change(m.by, decimals: ours ? 0 : 1),
          ]),
        ),
      );
    }

    final moves = Panel(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Biggest moves')),
        if (noCompare)
          Padding(padding: const EdgeInsets.all(14), child: Text(tr(ours ? 'Needs 2 checks, same tool' : "No comparison: Search Console doesn't keep that far back."), style: TextStyle(color: c.text2)))
        else if (ups.isEmpty && downs.isEmpty)
          Padding(padding: const EdgeInsets.all(14), child: Text(tr('No keyword moved since the period before.'), style: TextStyle(color: c.text2)))
        else ...[
          if (ups.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 6), child: Text(tr('Nothing went up.'), style: TextStyle(color: c.text2))),
          ...ups.map(moveRow),
          if (downs.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 0), child: Text(tr('Going down'), style: Theme.of(context).textTheme.titleSmall)),
          ...downs.map(moveRow),
        ],
      ]),
    );
    return Column(children: [ladder, moves]);
  }

  Widget _bar(BuildContext context, double f, Color col) => ClipRRect(
        borderRadius: BorderRadius.circular(99),
        child: Stack(children: [Container(height: 7, color: C.of(context).track), FractionallySizedBox(widthFactor: f.clamp(0, 1), child: Container(height: 7, color: col))]),
      );

  Widget _key(BuildContext context, Color col, String words) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(words, style: TextStyle(fontSize: 12, color: C.of(context).text2)),
      ]);

  // ---- Keywords by ranking (rank-trends.js) -------------------------------------------------------------------------
  Widget _rankTrends(BuildContext context, String src, int? site) {
    final c = C.of(context);
    return Loaded(Req('rank-trends', {'site_id': ?site}), blocks: 1, data: (d) {
      final found = d.map[src].map;
      final rows = found[_rt].list;
      final shown = _rtMore ? rows : rows.take(5).toList();
      Widget empty() {
        String title, words = '';
        if (src == 'checks') {
          switch (found['state']) {
            case 'no_keywords':
              (title, words) = ('No keywords followed yet', 'Add the keywords to follow, and their ranking shows here.');
            case 'not_checked':
              (title, words) = ('No rank check yet', 'Refresh in Keywords runs the first one.');
            case 'not_ranked':
              (title, words) = ('Not found in the results checked', "Your site wasn't in the results for any keyword followed.");
            default:
              (title, words) = _rt == 'up'
                  ? ('No keyword went up', 'By a place or more, or newly found, since the check before by the same tool.')
                  : _rt == 'down'
                      ? ('No keyword went down', 'By a place or more, or lost, since the check before by the same tool.')
                      : ('Nothing to show', '');
          }
        } else {
          switch (found['state']) {
            case 'not_connected':
              title = "Search Console isn't connected";
            case 'no_rows':
              (title, words) = ('Too few searches in the last 7 days', 'A query counts from 10 impressions in the week.');
            default:
              (title, words) = _rt == 'up'
                  ? ('No query went up', 'By a place or more, or newly shown: the last 7 days against the first 7 of the last 28.')
                  : _rt == 'down'
                      ? ('No query went down', 'By a place or more, or lost: the last 7 days against the first 7 of the last 28.')
                      : ('Nothing to show', '');
          }
        }
        return Empty(tr(title), detail: words.isEmpty ? null : tr(words), icon: LucideIcons.listOrdered);
      }

      Widget move(Map<String, Object?> r) {
        if (r['move'] == 'lost' || r['move'] == 'new') {
          final lost = r['move'] == 'lost';
          return Tag(tr(lost ? 'Lost|move' : 'New|move').split('|').first, tone: lost ? Tone.down : Tone.up, icon: lost ? LucideIcons.arrowDown : LucideIcons.arrowUp);
        }
        final places = r['places'].number ?? 0;
        if (places == 0) return Text('–', style: TextStyle(color: c.muted));
        return Change(places, decimals: places % 1 == 0 ? 0 : 1);
      }

      String note() {
        if (found['state'] != 'ok') return '';
        if (src == 'gsc') {
          return '${tr('Search Console average position, all countries')} · ${trf('{a} – {b} against {c} – {d}', {
                'a': Fmt.dayShort(found['from'].str!.substring(0, 10)),
                'b': Fmt.dayShort(found['through'].str!.substring(0, 10)),
                'c': Fmt.dayShort((found['before_from'].str ?? found['from'].str!).substring(0, 10)),
                'd': Fmt.dayShort((found['before_through'].str ?? found['through'].str!).substring(0, 10)),
              })}';
        }
        return [
          'Google · ${found['tools'].list.join(', ')}',
          if (found['last_check'] != null) '${tr('latest check')} ${Fmt.dayShort(found['last_check'].str!.substring(0, 10))}',
          tr('moves: against the check before, same tool'),
        ].join(' · ');
      }

      return Panel(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Keywords by ranking')),
          ChipRow(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
            items: [ChipItem('top', tr('Top')), ChipItem('up', tr('Trending up')), ChipItem('down', tr('Trending down'))],
            selected: _rt,
            onSelect: (v) => setState(() {
              _rt = v;
              _rtMore = false;
            }),
          ),
          if (found['state'] != 'ok' || rows.isEmpty)
            empty()
          else ...[
            for (final x in shown)
              InkWell(
                onTap: () => context.push('/keywords/keyword/${x.map['keyword_id']}?site_id=${x.map['site_id']}&engine=google'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.map['keyword'].str ?? '', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (widget.allSites) Text(x.map['host'].str ?? '', style: TextStyle(fontSize: 12, color: c.muted)),
                        if (x.map['similar'].list.isNotEmpty)
                          Text(
                            [
                              for (final s in x.map['similar'].list) '${s.map['keyword']} ${s.map['now'] == null ? tr('Lost|move').split('|').first : '#${dec1(s.map['now'].number)}'}',
                              if ((x.map['similar_count'].integer ?? 0) > x.map['similar'].list.length) '+${Fmt.n((x.map['similar_count'].integer ?? 0) - x.map['similar'].list.length)}',
                            ].join(' · '),
                            style: TextStyle(fontSize: 12, color: c.text2),
                          ),
                      ]),
                    ),
                    move(x.map),
                    const SizedBox(width: 10),
                    Text(x.map['now'] == null ? '—' : '#${dec1(x.map['now'].number)}', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
              ),
            if (rows.length > 5) TextButton(onPressed: () => setState(() => _rtMore = !_rtMore), child: Text(_rtMore ? tr('Show fewer') : trf('Show {n} more', {'n': Fmt.n(rows.length - 5)}))),
            if (note().isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 4), child: Text(note(), style: TextStyle(fontSize: 12, color: c.muted))),
          ],
        ]),
      );
    });
  }

  // ---- the board: one column per band ---------------------------------------------------------------------------------
  Widget _board(BuildContext context, String src, int? site, Window w) {
    final base = w.compareTo;
    if (src == 'gsc') {
      final then = base ?? w.to;
      return Loaded(Req('rankings/positions', {'site_id': ?site, 'then': then, 'to': w.to}), blocks: 2, data: (d) {
        final r = d.map['rows'].map;
        num? round(num? v) => v == null ? null : math.max(1, v.round());
        final items = <_Item>[];
        for (final row in widget.rows) {
          final x = r[row.id].map;
          final isP = round(x['now'].number), was = round(x['then'].number);
          final mv = x['move'].map;
          ({String kind, num n})? move;
          if (base != null && mv.isNotEmpty) {
            final kind = mv['kind'];
            move = kind == 'up' || kind == 'down'
                ? (kind: 'diff', n: (mv['places'].number ?? 0).round() == 0 ? (mv['places'].number ?? 0).sign : (mv['places'].number ?? 0).round())
                : kind == 'same'
                    ? (kind: 'diff', n: 0)
                    : (kind: '$kind', n: 0);
          }
          items.add(_Item(row, isP, avg: x['now'].number, nodata: isP == null, move: move, wasBand: base != null && was != null && isP != null ? _bandOf(was) : null, thenBand: base != null && was != null ? _bandOf(was) : null));
        }
        final sites = d.map['through'].map.values.toList();
        final windows = sites.length == 1 ? sites.first.map : null;
        return _boardCards(context, items, base, windows: windows, windowDays: d.map['window_days'].integer ?? 7, gsc: true);
      });
    }
    final period = ref.read(periodProvider);
    final live = period.preset != 'custom' && period.preset != 'lm';
    String dayOf(String at) => at.substring(0, 10);
    Map<String, Object?>? atDay(List<Map<String, Object?>> h, String day) {
      Map<String, Object?>? hit;
      for (final x in h) {
        if (dayOf(x['at'].str ?? '').compareTo(day) <= 0) {
          hit = x;
        } else {
          break;
        }
      }
      return hit;
    }

    final items = <_Item>[];
    for (final row in widget.rows) {
      final v = row.view(widget.engine), hist = v.history;
      ({num? p})? now;
      if (live) {
        now = v.main != null && v.main!['status'] == 'ok' ? (p: v.main!['p'].number) : null;
      } else {
        final h = atDay(hist, w.to);
        now = h == null ? null : (p: h['p'].number);
      }
      final then = base != null && now != null ? atDay(hist, base) : null;
      ({String kind, num n})? move;
      if (then != null && now != null) {
        final was = then['p'].number, isP = now.p;
        move = was != null && isP != null ? (kind: 'diff', n: was - isP) : (was == null && isP != null ? (kind: 'new', n: 0) : (was != null && isP == null ? (kind: 'lost', n: 0) : (kind: 'diff', n: 0)));
      }
      items.add(_Item(row, now?.p, checked: now != null, depth: v.main?['depth'].number, move: move, wasBand: then != null ? _bandOf(then['p'].number) : null, thenBand: then != null && then['p'] != null ? _bandOf(then['p'].number) : null));
    }
    return _boardCards(context, items, base);
  }

  Widget _boardCards(BuildContext context, List<_Item> items, String? base, {Map<String, Object?>? windows, int windowDays = 7, bool gsc = false}) {
    final c = C.of(context);
    String span(String end) => '${Fmt.dayShort(Day.add(end, -(windowDays - 1)))} – ${Fmt.dayShort(end)}';
    final when = windows != null && windows['now'] != null
        ? (base != null && windows['then'] != null ? trf('7-day averages: {then} vs {now}', {'then': span(windows['then'].str!), 'now': span(windows['now'].str!)}) : trf('7-day average: {now}', {'now': span(windows['now'].str!)}))
        : '';
    final ups = items.where((x) => x.move?.kind == 'new' || (x.move?.kind == 'diff' && x.move!.n > 0)).length;
    final downs = items.where((x) => x.move?.kind == 'lost' || (x.move?.kind == 'diff' && x.move!.n < 0)).length;
    int cmp(_Item a, _Item b) {
      final A = [a.p ?? 999, a.move?.kind == 'lost' ? 0 : 1, -(a.row.impressionsGoogle ?? 0)], B = [b.p ?? 999, b.move?.kind == 'lost' ? 0 : 1, -(b.row.impressionsGoogle ?? 0)];
      for (var i = 0; i < 3; i++) {
        if (A[i] != B[i]) return A[i].compareTo(B[i]);
      }
      return a.row.keyword.compareTo(b.row.keyword);
    }

    String? bandDelta(String id) {
      if (base == null || id == 'out' || !items.any((x) => x.thenBand != null)) return null;
      final d = items.where((x) => x.band == id && x.p != null).length - items.where((x) => x.thenBand == id).length;
      return d == 0 ? null : '${d > 0 ? '+' : '−'}${d.abs()}';
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (when.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(when, style: TextStyle(fontSize: 12.5, color: c.muted))),
      if (base == null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('No comparison chosen: changes are hidden.'), style: TextStyle(fontSize: 12.5, color: c.muted))),
      if (base != null && !items.any((x) => x.move != null))
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr(gsc ? "No comparison: Search Console doesn't keep that far back." : 'Needs 2 checks, same tool'), style: TextStyle(fontSize: 12.5, color: c.muted)))
      else if (base != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Wrap(spacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Tag(Fmt.n(ups), tone: Tone.up, icon: LucideIcons.arrowUp),
            Text(tr('moved up'), style: TextStyle(fontSize: 13, color: c.text2)),
            Tag(Fmt.n(downs), tone: Tone.down, icon: LucideIcons.arrowDown),
            Text(tr('moved down'), style: TextStyle(fontSize: 13, color: c.text2)),
          ]),
        ),
      for (final b in _bands)
        () {
          final list = items.where((x) => x.band == b.$1).toList()..sort(cmp);
          final open = _open.contains(b.$1);
          final shown = open ? list : list.take(12).toList();
          final delta = bandDelta(b.$1);
          return Panel(
            padding: const EdgeInsets.only(bottom: 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PanelHead(tr(b.$2), trailing: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(Fmt.n(list.length), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  if (delta != null) Padding(padding: const EdgeInsets.only(left: 6), child: Tag(delta, tone: delta.startsWith('+') ? Tone.up : Tone.down)),
                ]),
              )),
              if (list.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 10), child: Text(tr('No keyword here'), style: TextStyle(color: c.muted, fontSize: 13))),
              for (final x in shown) _bucketRow(context, x),
              if (list.length > 12) TextButton(onPressed: () => setState(() => open ? _open.remove(b.$1) : _open.add(b.$1)), child: Text(open ? tr('Show fewer') : trf('Show all {n}', {'n': Fmt.n(list.length)}))),
            ]),
          );
        }(),
    ]);
  }

  Widget _bucketRow(BuildContext context, _Item x) {
    final c = C.of(context);
    final impr = x.row.impressionsGoogle;
    final pos = x.p != null
        ? Text(Fmt.n(x.p), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()]))
        : Text(x.nodata ? '—' : (x.checked && x.depth != null ? '>${Fmt.n(x.depth)}' : '—'), style: TextStyle(color: c.muted, fontWeight: FontWeight.w600));
    Widget? mv;
    final m = x.move;
    if (m != null) {
      if (m.kind == 'new') {
        mv = Tag(tr('entered'), tone: Tone.up);
      } else if (m.kind == 'lost') {
        mv = Tag(tr('lost'), tone: Tone.down);
      } else {
        mv = Change(m.n);
      }
    }
    return InkWell(
      onTap: () => context.push('/keywords/keyword/${x.row.keywordId}?site_id=${x.row.siteId}&engine=${widget.engine}'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(children: [
          SizedBox(width: 40, child: pos),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.row.keyword, style: const TextStyle(fontWeight: FontWeight.w600)),
              KwFacts([
                if (widget.allSites) Text(x.row.site, style: TextStyle(fontSize: 12, color: c.muted)),
                ?mv,
                if (x.wasBand != null && x.wasBand != x.band) Text(trf('from {band}', {'band': tr(_bands.firstWhere((b) => b.$1 == x.wasBand).$2)}), style: TextStyle(fontSize: 12, color: c.text2)),
                if (!x.checked) Text(tr('Not checked'), style: TextStyle(fontSize: 12, color: c.muted)),
                if (impr != null) Text('${Fmt.n(impr)} ${tr('impr.')}', style: TextStyle(fontSize: 12, color: c.text2)),
                if (x.row.aiState == 'cited') Tag(tr('AI'), tone: Tone.blue),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Facts in a wrap, local twin of lists.dart's Facts (kept here so this file reads alone).
class KwFacts extends StatelessWidget {
  const KwFacts(this.parts, {super.key});
  final List<Widget> parts;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: 3), child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: parts));
}
