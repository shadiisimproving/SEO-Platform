import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import 'add_keywords_sheet.dart';
import 'kw_common.dart';
import 'positions_screen.dart' show fold;

/// Keywords → Queries: the engine's own tool's searches (Search Console, Bing Webmaster, Yandex Webmaster), with Track
/// for those not followed yet (keywords-real.js queriesView). DuckDuckGo has no such tool.
class QueriesView extends ConsumerStatefulWidget {
  const QueriesView({super.key, required this.engine, required this.rows, required this.allSites});
  final String engine;
  final List<KwRow> rows;
  final bool allSites;
  @override
  ConsumerState<QueriesView> createState() => _QueriesViewState();
}

class _QueriesViewState extends ConsumerState<QueriesView> {
  String _q = '';
  SortState? _sort; // null: the server's order (most clicks first)
  final Set<String> _sure = {};

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (widget.engine == 'duckduckgo') {
      return Panel(padding: const EdgeInsets.all(14), child: Text(tr('DuckDuckGo has no tool for site owners, so the app checks its positions by itself every day, oldest first, on free searches only. Refresh and Refresh data check them now.'), style: TextStyle(color: c.text2)));
    }
    final host = ref.watch(siteHostProvider);
    final canAdd = ref.watch(accessProvider).canEdit('keywords');
    return Loaded(Req('rankings/queries', {'engine': widget.engine}), blocks: 4, data: (d) {
      final all = [for (final r in d.map['rows'].list) if (host == null || r.map['site'] == host) r.map];
      if (all.isEmpty) {
        final words = widget.engine == 'google'
            ? ('No Search Console data yet', 'Connect it in Settings; queries appear within 3 days.')
            : (widget.engine == 'bing' ? 'No Bing Webmaster data yet' : 'No Yandex Webmaster data yet', 'Connect it in Settings; queries appear here.');
        return Empty(tr(words.$1), detail: tr(words.$2), icon: LucideIcons.search);
      }
      final exact = {for (final r in widget.rows) '${r.site}|${r.keyword.toLowerCase()}'};
      final twins = {for (final r in widget.rows) '${r.site}|${fold(r.keyword).replaceAll(RegExp(r'\s+'), ' ').trim()}': r.keyword};
      final q = fold(_q.trim());
      var found = all.where((r) => q.isEmpty || fold('${r['query']} ${widget.allSites ? r['site'] : ''}').contains(q)).toList();
      final s = _sort;
      if (s != null) {
        num? get(Map<String, Object?> r) => switch (s.id) {
              'clicks' => r['clicks'].number,
              'impressions' => r['impressions'].number,
              'ctr' => (r['impressions'].number ?? 0) > 0 ? (r['clicks'].number ?? 0) / r['impressions'].number! : null,
              _ => r['position'].number,
            };
        found = [...found]..sort((a, b) {
            final x = get(a), y = get(b);
            if (x == null) return y == null ? 0 : 1;
            if (y == null) return -1;
            return (x.compareTo(y)) * (s.descending ? -1 : 1);
          });
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            Expanded(child: SearchField(hint: tr('Search queries'), onChanged: (v) => setState(() => _q = v))),
            const SizedBox(width: 8),
            SortButton(
              options: const [SortOption('clicks', 'Clicks'), SortOption('impressions', 'Impressions'), SortOption('ctr', 'Click rate'), SortOption('position', 'Position', descending: false)],
              value: _sort ?? const SortState('clicks', true),
              onChanged: (v) => setState(() => _sort = v),
            ),
          ]),
        ),
        if (found.isEmpty)
          Empty(tr('No query matches.'), detail: _q.trim())
        else
          GrowingList<Map<String, Object?>>(
            items: found,
            row: (context, r, i) {
              final query = r['query'].str ?? '', site = r['site'].str ?? '';
              final tracked = exact.contains('$site|${query.toLowerCase()}');
              final twin = twins['$site|${fold(query).replaceAll(RegExp(r'\s+'), ' ').trim()}'];
              final own = widget.rows.where((k) => k.site == site && k.keyword.toLowerCase() == query.toLowerCase()).firstOrNull;
              final impr = r['impressions'].number ?? 0;
              return RowTile(
                onTap: own == null ? null : () => context.push('/keywords/keyword/${own.keywordId}?site_id=${own.siteId}&engine=${widget.engine}'),
                title: Text(query),
                sub: Facts([
                  if (widget.allSites) Text(site, style: TextStyle(color: c.muted, fontSize: 12)),
                  Text('${Fmt.n(r['clicks'].number)} ${tr('Clicks').toLowerCase()}'),
                  Text('${Fmt.n(impr)} ${tr('impr.')}'),
                  Text('${tr('Click rate')} ${impr > 0 ? Fmt.pct(((r['clicks'].number ?? 0) / impr * 1000).round() / 10, decimals: 1) : '—'}'),
                  if (twin != null && !tracked && _sure.contains('$site|$query')) Text(trf('You already track “{kw}”.', {'kw': twin}), style: TextStyle(color: c.warn, fontSize: 12)),
                ]),
                trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  BigNumber(r['position'].number == null ? '—' : dec1(r['position'].number), muted: r['position'].number == null),
                  if (!tracked && canAdd)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(44, 44)),
                        onPressed: () {
                          // Another spelling is tracked: say so first, never block, never duplicate silently.
                          if (twin != null && !_sure.contains('$site|$query')) {
                            setState(() => _sure.add('$site|$query'));
                            return;
                          }
                          openAddKeywords(context, ref, prefill: query, host: site);
                        },
                        child: Text(tr(twin != null && _sure.contains('$site|$query') ? 'Track this spelling too' : 'Track')),
                      ),
                    ),
                ]),
              );
            },
          ),
      ]);
    });
  }
}
