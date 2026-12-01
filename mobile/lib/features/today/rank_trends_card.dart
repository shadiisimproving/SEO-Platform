import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';
import 'today_words.dart';

/// Keywords by ranking (the web's rank-trends.js): Top, Trending up and Trending down, on our own rank checks or Search
/// Console's average position, behind one View button. GET rank-trends?site_id.

/// The app's one choice of ranking, kept on the phone (the web keeps it in the browser: seocc2-kwb-source). Search
/// Console by default. Written here because the toolkit has none yet; Keywords can share it.
final rankSourceProvider = NotifierProvider<RankSource, String>(RankSource.new);

class RankSource extends Notifier<String> {
  static const _key = 'rankSource';
  @override
  String build() {
    final v = ref.read(prefsProvider).getString(_key);
    return v == 'checks' || v == 'gsc' ? v! : 'gsc';
  }

  void set(String v) {
    state = v;
    ref.read(prefsProvider).setString(_key, v);
  }
}

Req rankTrendsReq(WidgetRef ref, {bool watch = true}) {
  final site = watch ? ref.watch(siteProvider) : ref.read(siteProvider);
  return Req('rank-trends', {'site_id': ?site});
}

const _tabs = [('top', 'Top'), ('up', 'Trending up'), ('down', 'Trending down')];
const _sources = [('checks', 'Our checks'), ('gsc', 'Search Console')];
const _first = 5;

class RankTrendsCard extends ConsumerStatefulWidget {
  const RankTrendsCard({super.key});
  @override
  ConsumerState<RankTrendsCard> createState() => _RankTrendsCardState();
}

class _RankTrendsCardState extends ConsumerState<RankTrendsCard> {
  String tab = 'top';
  bool more = false;

  String _place(num v) => Fmt.n(v, decimals: v == v.roundToDouble() ? 0 : 1);

  Future<void> _view(Map<String, dynamic> data) async {
    final source = ref.read(rankSourceProvider);
    final found = asMap(data[source]);
    final counts = asMap(found['counts']);
    final rows = asList(found[tab]);
    final picked = await openSheet<String>(context, title: tr('Keywords by ranking'), builder: (ctx) {
      final c = C.of(ctx);
      Widget option(String id, String label, bool on, {num? n}) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr(label), style: TextStyle(fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (n != null) Text(Fmt.n(n), style: TextStyle(color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
              const SizedBox(width: 10),
              SizedBox(width: 20, child: on ? Icon(LucideIcons.check, color: c.blue, size: 20) : null),
            ]),
            selected: on,
            onTap: () => Navigator.pop(ctx, id),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (found['state'] == 'ok') ...[
          Text(tr('Show'), style: Theme.of(ctx).textTheme.labelMedium),
          for (final t in _tabs) option('tab:${t.$1}', t.$2, tab == t.$1, n: asNum(counts[t.$1])),
          const Divider(height: 20),
        ],
        Text(tr('Ranking'), style: Theme.of(ctx).textTheme.labelMedium),
        for (final s in _sources) option('source:${s.$1}', s.$2, source == s.$1),
        if (found['state'] == 'ok') ...[
          const Divider(height: 20),
          if (rows.length > _first)
            ListTile(contentPadding: EdgeInsets.zero, title: Text(more ? tr('Show fewer') : tr('Show {n} more').replaceAll('{n}', _place(rows.length - _first))), onTap: () => Navigator.pop(ctx, 'more')),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr(source == 'checks' ? 'All keywords' : 'All queries')),
            trailing: Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
            onTap: () => Navigator.pop(ctx, 'all'),
          ),
        ],
      ]);
    });
    if (picked == null || !mounted) return;
    if (picked.startsWith('tab:')) {
      setState(() {
        tab = picked.substring(4);
        more = false;
      });
    } else if (picked.startsWith('source:')) {
      ref.read(rankSourceProvider.notifier).set(picked.substring(7));
      setState(() => more = false);
    } else if (picked == 'more') {
      setState(() => more = !more);
    } else if (picked == 'all') {
      context.push(source == 'checks' ? '/keywords' : '/more/search?tab=overview');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final req = rankTrendsReq(ref);
    final v = ref.watch(apiGet(req));
    final source = ref.watch(rankSourceProvider);
    ref.watch(langProvider);
    final err = v.error;
    if (v.hasError && err is ApiError && (err.noAccess || err.status == 403)) return const SizedBox.shrink();
    final data = v.value == null ? null : asMap(v.value);
    final found = data == null ? const <String, dynamic>{} : asMap(data[source]);
    final face = '${tr(_tabs.firstWhere((t) => t.$1 == tab).$2)} · ${tr(_sources.firstWhere((s) => s.$1 == source).$2)}';
    final counts = asMap(found['counts']);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 10, 2),
          child: Row(children: [
            Expanded(child: Text(tr('Keywords by ranking'), style: Theme.of(context).textTheme.titleMedium)),
            if (found['state'] == 'ok') ...[
              Semantics(label: trf('{n} up', {'n': _place(asNum(counts['up']) ?? 0)}), excludeSemantics: true, child: Row(children: [
                Icon(LucideIcons.arrowUp, size: 13, color: c.up),
                Text(_place(asNum(counts['up']) ?? 0), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.up)),
              ])),
              const SizedBox(width: 6),
              Semantics(label: trf('{n} down', {'n': _place(asNum(counts['down']) ?? 0)}), excludeSemantics: true, child: Row(children: [
                Icon(LucideIcons.arrowDown, size: 13, color: c.down),
                Text(_place(asNum(counts['down']) ?? 0), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.down)),
              ])),
              const SizedBox(width: 6),
            ],
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: data == null ? null : () => _view(data),
              icon: const Icon(LucideIcons.slidersHorizontal, size: 15),
              label: Text(face, semanticsLabel: '${tr('View')}$colon$face'),
            ),
          ),
        ),
        if (data == null && v.hasError)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 14),
            child: Column(children: [
              Text(tr("Couldn't load the rankings"), style: Theme.of(context).textTheme.titleSmall),
              TextButton(onPressed: () => ref.invalidate(apiGet(req)), child: Text(tr('Try again'))),
            ]),
          )
        else if (data == null)
          const Padding(padding: EdgeInsets.only(top: 4), child: Loading(blocks: 1))
        else
          ..._body(context, found, source),
      ]),
    );
  }

  List<Widget> _body(BuildContext context, Map<String, dynamic> found, String source) {
    final c = C.of(context);
    final rows = asList(found[tab]).map(asMap).toList();
    final shown = more ? rows : rows.take(_first).toList();
    final allSites = ref.watch(siteProvider) == null;
    final out = <Widget>[];
    if (found['state'] == 'ok' && rows.isNotEmpty) {
      for (var i = 0; i < shown.length; i++) {
        if (i > 0) out.add(Divider(height: 1, color: c.line));
        out.add(_row(context, shown[i], allSites));
      }
    } else {
      out.add(_empty(context, source, found));
    }
    final note = _note(source, found);
    if (note.isNotEmpty) out.add(Padding(padding: const EdgeInsets.fromLTRB(14, 8, 14, 12), child: Text(note, style: TextStyle(fontSize: 12, color: c.muted))));
    return out;
  }

  Widget _row(BuildContext context, Map<String, dynamic> row, bool allSites) {
    final c = C.of(context);
    final now = asNum(row['now']), was = asNum(row['was']), places = asNum(row['places']) ?? 0;
    final move = row['move'];
    Widget badge;
    String said;
    if (move == 'lost' || move == 'new') {
      final lost = move == 'lost';
      said = lost ? tr('Lost: was #{was}, not found now').replaceAll('{was}', _place(was ?? 0)) : tr('New: not found before');
      badge = Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 7, 1),
        decoration: BoxDecoration(color: lost ? c.downPale : c.upPale, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(lost ? LucideIcons.arrowDown : LucideIcons.arrowUp, size: 12, color: lost ? c.down : c.up),
          Text(tr(lost ? 'Lost|move' : 'New|move').split('|').first, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: lost ? c.down : c.up)),
        ]),
      );
    } else if (places == 0) {
      said = tr(was == null ? 'Nothing earlier to compare with' : 'Same place as before');
      badge = Text('–', style: TextStyle(color: c.muted));
    } else {
      final up = places > 0, one = places.abs() == 1;
      said = tr(up ? (one ? 'Up 1 place, from #{was}' : 'Up {n} places, from #{was}') : (one ? 'Down 1 place, from #{was}' : 'Down {n} places, from #{was}'))
          .replaceAll('{n}', _place(places.abs()))
          .replaceAll('{was}', _place(was ?? 0));
      badge = Change(places, decimals: places == places.roundToDouble() ? 0 : 1);
    }
    final similar = asList(row['similar']).map(asMap).toList();
    final rest = (asInt(row['similar_count']) ?? 0) - similar.length;
    final label = '${row['keyword']}${now == null ? '' : ', ${tr('Position')} ${_place(now)}'}. $said';
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push('/keywords'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: '${row['keyword']}', style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600)),
                  if (allSites && row['host'] != null) TextSpan(text: '  ${row['host']}', style: TextStyle(fontSize: 12, color: c.muted)),
                ]), style: const TextStyle(fontSize: 14)),
                if (similar.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text([
                      for (final s in similar) '${s['keyword']} ${asNum(s['now']) == null ? tr('Lost|move').split('|').first : '#${_place(asNum(s['now'])!)}'}',
                      if (rest > 0) '+${_place(rest)}',
                    ].join(' · '), style: TextStyle(fontSize: 12, color: c.text2)),
                  ),
              ]),
            ),
            const SizedBox(width: 8),
            badge,
            const SizedBox(width: 10),
            SizedBox(
              width: 44,
              child: Text(now == null ? '—' : '#${_place(now)}', textAlign: TextAlign.right,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: now == null ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _empty(BuildContext context, String source, Map<String, dynamic> found) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    String title = 'Nothing to show', words = '';
    String? button, route;
    final state = found['state'];
    if (source == 'checks') {
      if (state == 'no_keywords') {
        (title, words, button, route) = ('No keywords followed yet', 'Add the keywords to follow, and their ranking shows here.', 'Open Keywords', '/keywords');
      } else if (state == 'not_checked') {
        (title, words, button, route) = ('No rank check yet', 'Refresh in Keywords runs the first one.', 'Open Keywords', '/keywords');
      } else if (state == 'not_ranked') {
        (title, words) = ('Not found in the results checked', "Your site wasn't in the results for any keyword followed.");
      } else if (tab == 'up') {
        (title, words) = ('No keyword went up', 'By a place or more, or newly found, since the check before by the same tool.');
      } else if (tab == 'down') {
        (title, words) = ('No keyword went down', 'By a place or more, or lost, since the check before by the same tool.');
      }
    } else {
      if (state == 'not_connected') {
        title = "Search Console isn't connected";
        if (access.canAdmin()) (button, route) = ('Open Settings', '/more/settings');
      } else if (state == 'no_rows') {
        (title, words) = ('Too few searches in the last 7 days', 'A query counts from 10 impressions in the week.');
      } else if (tab == 'up') {
        (title, words) = ('No query went up', 'By a place or more, or newly shown: the last 7 days against the first 7 of the last 28.');
      } else if (tab == 'down') {
        (title, words) = ('No query went down', 'By a place or more, or lost: the last 7 days against the first 7 of the last 28.');
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Column(children: [
        Text(tr(title), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
        if (words.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr(words), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: c.text2))),
        if (button != null) Padding(padding: const EdgeInsets.only(top: 10), child: OutlinedButton(onPressed: () => context.push(route!), child: Text(tr(button)))),
      ]),
    );
  }

  String _note(String source, Map<String, dynamic> found) {
    if (found['state'] != 'ok') return '';
    if (source == 'gsc') {
      return '${tr('Search Console average position, all countries')} · ${tr('{a} – {b} against {c} – {d}').replaceAll('{a}', dayShort(asStr(found['from']))).replaceAll('{b}', dayShort(asStr(found['through']))).replaceAll('{c}', dayShort(asStr(found['before_from'] ?? found['from']))).replaceAll('{d}', dayShort(asStr(found['before_through'] ?? found['through'])))}';
    }
    final bits = ['Google · ${asList(found['tools']).join(', ')}'];
    final last = asStr(found['last_check']);
    if (last != null && last.length >= 10) bits.add('${tr('latest check')} ${dayShort(last.substring(0, 10))}');
    bits.add(tr('moves: against the check before, same tool'));
    return bits.join(' · ');
  }
}
