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
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'search_common.dart';
import 'traffic.dart' show siteOf, SwitchChart, DetailList, dayLine;

/// One row of Overview on its own page (the web's row panel for a query or a page): its four numbers, clicks and position
/// over time, its pages (or queries) and countries, then Track and Task. Countries and devices have no detail route on the
/// server, so their page shows the row's own numbers.
class SearchDetailPage extends ConsumerWidget {
  const SearchDetailPage({super.key, required this.dim, required this.value, this.facts = const {}});
  final String dim, value;
  final Map<String, String> facts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (dim == 'country' || dim == 'device') return _rowOnly(context, ref);
    final isQuery = dim == 'query';
    final req = Req('search/detail', {...ref.watch(periodProvider).search(), ...siteOf(ref), dim: value});
    final title = isQuery ? value : pathOf(value);
    final kind = tr(isQuery ? 'Query' : 'Page');
    return ref.watch(apiGet(req)).when(
          skipLoadingOnReload: true,
          loading: () => DetailPage(title: title, sub: Text(kind), children: const [Loading(blocks: 4)]),
          error: (e, _) => DetailPage(title: title, sub: Text(kind), children: [Failed(e, onRetry: () => ref.invalidate(apiGet(req)))]),
          data: (raw) {
            final d = raw.map;
            final t = d['totals'].map;
            final series = d['series'].list;
            final split = d['split'].list.map((e) => e.map).toList();
            final shares = isQuery && split.any((p) => p['share'] != null);
            final countries = d['countries'].list.map((e) => e.map).toList();
            final access = ref.watch(accessProvider);
            final tracked = isQuery && d['tracked'] == true;
            final host = ref.watch(siteHostProvider);
            final c = C.of(context);
            return DetailPage(
              title: title,
              sub: Text([kind, ref.watch(periodProvider).label].join(' · ')),
              actions: [if (!isQuery) IconButton(tooltip: tr('Open page'), icon: const Icon(LucideIcons.externalLink, size: 19), onPressed: () => openAddress(value))],
              bottom: Wrap(spacing: 8, runSpacing: 8, children: [
                if (isQuery && tracked)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(LucideIcons.check, size: 16, color: c.up), const SizedBox(width: 6), Text(tr('Tracked in Keywords'))]),
                  )
                else if (isQuery && access.canEdit('keywords'))
                  FilledButton.icon(
                    onPressed: () async {
                      if (await showTrack(context, ref, [value], host: host)) ref.invalidate(apiGet(req));
                    },
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: Text(tr('Track')),
                  ),
                if (access.canEdit('tasks'))
                  (isQuery ? OutlinedButton.icon : FilledButton.icon)(
                    onPressed: () => showNewTaskSimple(context, ref,
                        title: '$kind: $title',
                        keywords: isQuery ? [value] : const [],
                        pages: isQuery ? const [] : [value],
                        source: {'type': isQuery ? 'keyword' : 'page', 'label': tr('Search Console'), 'facts': [value], 'link': '#overview'}),
                    icon: const Icon(LucideIcons.squareCheck, size: 16),
                    label: Text(tr('Create task')),
                  ),
              ]),
              children: [
                NumGrid(cards: [
                  NumCard(label: tr('Clicks'), value: Fmt.n(t['clicks'].number)),
                  NumCard(label: tr('Impressions'), value: Fmt.n(t['impressions'].number)),
                  NumCard(label: tr('Click rate'), value: ratePct(t['click_rate'].number)),
                  NumCard(label: tr('Position'), value: dec1(t['position'].number)),
                ]),
                SwitchChart(lines: [
                  dayLine(tr('Clicks'), series, 'clicks', everyDay: false),
                  dayLine(tr('Position'), series, 'position', everyDay: false, invert: true),
                ]),
                if (split.isNotEmpty)
                  DetailList(
                    title: tr(isQuery ? 'Pages' : 'Queries'),
                    rows: [
                      for (final p in split)
                        RowTile(
                          title: Text(isQuery ? pathOf(p['name'].str) : '${p['name']}', overflow: TextOverflow.ellipsis),
                          sub: Text([
                            if (shares && p['share'] != null) '${tr('Share')} ${Fmt.n(p['share'].number)}%',
                            '${tr('Impressions')} ${Fmt.n(p['impressions'].number)}',
                            '${tr('Pos.')} ${dec1(p['position'].number)}',
                          ].join(' · ')),
                          trailing: BigNumber(Fmt.n(p['clicks'].number), muted: true),
                          onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': isQuery ? 'page' : 'query', 'value': '${p['name']}'}).toString()),
                        ),
                    ],
                  ),
                if (isQuery && split.isNotEmpty)
                  Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr("Search Console counts each page apart, so these don't add up to the query."), style: TextStyle(fontSize: 12, color: c.muted))),
                if (countries.isNotEmpty)
                  DetailList(title: tr('Countries'), limit: 8, rows: [
                    for (final r in countries)
                      RowTile(
                        leading: Flag(twoLetters(r['code'].str), size: 18),
                        title: Text(countryName(r['code'].str)),
                        sub: Text('${tr('Impressions')} ${Fmt.n(r['impressions'].number)} · ${tr('Pos.')} ${dec1(r['position'].number)}'),
                        trailing: BigNumber(Fmt.n(r['clicks'].number), muted: true),
                      ),
                  ])
                else if (d['countries_error'] != null)
                  NoteLine(tr("Countries: Google didn't answer.")),
              ],
            );
          },
        );
  }

  Widget _rowOnly(BuildContext context, WidgetRef ref) {
    num? n(String k) => num.tryParse(facts[k] ?? '');
    final title = facts['title'] ?? (dim == 'country' ? countryName(value) : deviceName(value));
    final c = C.of(context);
    return DetailPage(
      title: title,
      sub: Text([tr(dim == 'country' ? 'Country' : 'Device'), ref.watch(periodProvider).label].join(' · ')),
      children: [
        if (dim == 'country') Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Flag(twoLetters(value), size: 28)),
        NumGrid(cards: [
          NumCard(label: tr('Clicks'), value: Fmt.n(n('clicks')), change: ChangePill(now: n('clicks'), before: n('clicks_before')), sub: n('clicks_before') == null ? null : '${Fmt.n(n('clicks_before'))} → ${Fmt.n(n('clicks'))}'),
          NumCard(label: tr('Impressions'), value: Fmt.n(n('impressions')), change: ChangePill(now: n('impressions'), before: n('impressions_before'))),
          NumCard(label: tr('Click rate'), value: ratePct(n('click_rate'))),
          NumCard(label: tr('Position'), value: dec1(n('position')), change: ChangePill(now: n('position'), before: n('position_before'), unit: 'places')),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(tr('Open Queries or Pages on Overview to see what this is made of.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
      ],
    );
  }
}
