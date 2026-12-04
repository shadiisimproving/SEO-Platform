import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import 'common.dart';

/// The period query every day-based Pages screen sends (UI.range.days() + site_id), as the web's pages-view.js.
Map<String, Object?> daysQuery(WidgetRef ref) {
  final p = ref.watch(periodProvider);
  final site = ref.watch(siteProvider);
  return {...p.days(ref.watch(lastDayProvider)), 'site_id': ?site};
}

/// Pages → Pages: every page of my sites, with what's linked to it (design/mockups/pages-view.js + ocean pages()).
class PagesListScreen extends ConsumerStatefulWidget {
  const PagesListScreen({super.key});
  @override
  ConsumerState<PagesListScreen> createState() => _PagesListScreenState();
}

const _filters = [
  ('', 'Pages'), ('clicks', 'Get clicks'), ('losing', 'Losing clicks'), ('noclicks', 'No clicks'), ('noindex', 'Not indexed'), ('tasks', 'Open tasks'), ('links', 'Have backlinks'),
];

bool _pass(String f, Map<String, dynamic> r) => switch (f) {
      'clicks' => (r.n('clicks') ?? 0) > 0,
      'losing' => r.n('change') != null && r.n('change')! < 0,
      'noclicks' => (r.n('clicks') ?? 0) == 0,
      'noindex' => r['indexed'] == false,
      'tasks' => (r.n('tasks_open') ?? 0) > 0,
      'links' => (r.n('backlinks') ?? 0) > 0,
      _ => true,
    };

class _PagesListScreenState extends ConsumerState<PagesListScreen> {
  String _filter = '';
  String _q = '';
  SortState _sort = const SortState('clicks', true);

  @override
  Widget build(BuildContext context) {
    final req = Req('site-pages', daysQuery(ref));
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 24), children: [
        Loaded(req, data: (d) => _body(context, asMap(d))),
      ]),
    );
  }

  Widget _body(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    final pages = d.ms('pages');
    if (pages.isEmpty) {
      return Empty(tr('No pages yet'), detail: tr('Pages show here once Search Console or Google Analytics sends data, or once the page reader has read your site.'), icon: LucideIcons.layers,
          action: ref.watch(accessProvider).canAdmin() ? tr('Open Settings') : null, onAction: () => context.go('/more/settings'));
    }
    final s = d.m('summary');
    final compare = d['compared'] == true;
    final counts = <String, num>{
      '': s.n('pages') ?? pages.length,
      'clicks': s.n('with_clicks') ?? 0,
      'losing': s.n('losing') ?? pages.where((r) => _pass('losing', r)).length,
      'noclicks': (s.n('pages') ?? 0) - (s.n('with_clicks') ?? 0),
      'noindex': s.n('not_indexed') ?? 0,
      'tasks': s.n('open_tasks') ?? 0,
      'links': pages.where((r) => _pass('links', r)).length,
    };
    final many = ref.watch(siteProvider) == null;
    var rows = pages.where((r) => _pass(_filter, r)).where((r) {
      if (_q.isEmpty) return true;
      return '${r['path']} ${r['title']} ${r['host']}'.toLowerCase().contains(_q.toLowerCase());
    }).toList();
    if (_filter == 'losing' && _sort.id == 'clicks') {
      rows.sort((a, b) => (a.n('change') ?? 0).compareTo(b.n('change') ?? 0));
    } else {
      rows = _sorted(rows);
    }

    // Number cards (ocean pages()): Pages, Google clicks, Losing clicks / No clicks, Not indexed.
    final clicks = pages.fold<num>(0, (a, r) => a + (r.n('clicks') ?? 0));
    final before = compare ? pages.fold<num>(0, (a, r) => a + (r.n('clicks_before') ?? 0)) : null;
    final change = compare && before != null && before > 0 ? ((clicks - before) / before * 100).round() : null;
    // Search Console's per-page rows can start after the period does (gsc_window.rows_from.page): this total then counts
    // fewer days than Search's whole-site clicks for the same period, so the card says from when.
    final gw = d.m('gsc_window');
    final pageFrom = gw.m('rows_from').s('page');
    final late = Day.valid(pageFrom) && Day.valid(gw.s('from')) && pageFrom!.compareTo(gw.s('from')!) > 0 ? pageFrom : null;
    final clicksSub = compare && before != null
        ? '${tr('was')} ${Fmt.n(before)}'
        : late != null
            ? trf('Since {day}', {'day': Fmt.dayShort(late)})
            : tr('No earlier period');
    void go(String f) => setState(() => _filter = f);
    final kpis = KpiGrid([
      Kpi(label: tr('Pages'), value: Fmt.n(counts['']), sub: Text('${Fmt.n(counts['clicks'])} ${tr('get clicks')}'), onTap: () => go(''), selected: _filter == ''),
      Kpi(label: tr('Google clicks'), value: Fmt.n(clicks), change: change == null ? null : Change(change, unit: pctUnit), sub: Text(clicksSub)),
      if (compare)
        Kpi(label: tr('Losing clicks'), value: Fmt.n(counts['losing']), sub: Text('${tr('of')} ${Fmt.n(counts['clicks'])} ${tr('with clicks')}'), warn: (counts['losing'] ?? 0) > 0, onTap: () => go('losing'), selected: _filter == 'losing')
      else
        Kpi(label: tr('No clicks'), value: Fmt.n(counts['noclicks']), sub: Text('${tr('of')} ${Fmt.n(counts[''])}'), onTap: () => go('noclicks'), selected: _filter == 'noclicks'),
      Kpi(
        label: tr('Not indexed'), value: Fmt.n(counts['noindex']), warn: (counts['noindex'] ?? 0) > 0, onTap: () => go('noindex'), selected: _filter == 'noindex',
        sub: Text('${Fmt.n(counts['tasks'])} ${tr(counts['tasks'] == 1 ? 'open task' : 'open tasks')} · ${Fmt.n(counts['links'])} ${tr('with backlinks')}'),
      ),
    ]);

    final moving = pages.where((r) => r.n('change') != null && r.n('change') != 0).toList();
    final ups = moving.where((r) => r.n('change')! > 0).toList()..sort((a, b) => b.n('change')!.compareTo(a.n('change')!));
    final downs = moving.where((r) => r.n('change')! < 0).toList()..sort((a, b) => a.n('change')!.compareTo(b.n('change')!));
    final top = pages.where((r) => (r.n('clicks') ?? 0) > 0).toList()..sort((a, b) => b.n('clicks')!.compareTo(a.n('clicks')!));

    Widget moveCard(String title, List<Map<String, dynamic>> list, String none) => Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(title, action: title == tr('Losing clicks') && (counts['losing'] ?? 0) > 5 ? '${tr('All')} ${Fmt.n(counts['losing'])}' : null, onAction: () => go('losing')),
            if (list.isEmpty) Quiet(compare ? tr(none) : tr('No comparison period'))
            else
              for (final r in list.take(5))
                RowTile(
                  leading: PageThumb(r.s('url') ?? '', image: r.s('image'), size: 36),
                  title: Text(r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                  sub: Text('${Fmt.n(r.n('clicks_before'))} → ${Fmt.n(r.n('clicks') ?? 0)}', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                  trailing: Change(r.n('change')),
                  onTap: () => openPageView(context, r.s('url')!),
                ),
          ]),
        );

    final title = tr(_filters.firstWhere((f) => f.$1 == _filter).$2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      kpis,
      if (late != null) Quiet(trf('Page data starts on {day}: too soon to compare pages.', {'day': Fmt.day(late)})),
      if (top.isNotEmpty)
        Panel(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Where the clicks go'), trailing: Text(tr('Google clicks'), style: TextStyle(fontSize: 12, color: c.muted))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: BarRows(rows: [
                for (final r in top.take(6))
                  BarRow(r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? '', r.n('clicks')!,
                      trailing: compare && r.n('clicks_before') != null ? Text('${tr('was')} ${Fmt.n(r.n('clicks_before'))}', style: TextStyle(fontSize: 12, color: c.muted)) : null),
              ]),
            ),
          ]),
        ),
      if (compare) ...[
        moveCard(tr('Gaining clicks'), ups, 'No page gained clicks.'),
        moveCard(tr('Losing clicks'), downs, 'No page lost clicks.'),
      ],
      ChipRow(
        items: [for (final f in _filters) if (f.$1 != 'losing' || compare) ChipItem(f.$1, tr(f.$2), count: counts[f.$1] ?? 0)],
        selected: _filter,
        onSelect: go,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(child: SearchField(hint: tr('Search pages'), onChanged: (v) => setState(() => _q = v.trim()))),
          const SizedBox(width: 8),
          SortButton(
            options: [
              const SortOption('clicks', 'Google clicks'),
              if (compare) const SortOption('change', 'Change'),
              const SortOption('position', 'Position', descending: false),
              const SortOption('title', 'Page', descending: false),
            ],
            value: _sort,
            onChanged: (v) => setState(() => _sort = v),
          ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text('$title · ${Fmt.n(rows.length)}', style: Theme.of(context).textTheme.titleMedium),
      ),
      GrowingList<Map<String, dynamic>>(
        items: rows,
        empty: Empty(tr('No page matches.'), icon: LucideIcons.searchX),
        row: (ctx, r, _) => _row(ctx, r, many, compare),
      ),
    ]);
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> rows) {
    int cmp(Map<String, dynamic> a, Map<String, dynamic> b) {
      switch (_sort.id) {
        case 'title':
          return (a.s('title') ?? a.s('path') ?? '').toLowerCase().compareTo((b.s('title') ?? b.s('path') ?? '').toLowerCase());
        default:
          final x = asNum(a[_sort.id]), y = asNum(b[_sort.id]);
          if (x == null && y == null) return 0;
          if (x == null) return 1; // blanks last either way
          if (y == null) return -1;
          return x.compareTo(y);
      }
    }

    final out = [...rows]..sort((a, b) {
        final r = cmp(a, b);
        final blankA = _sort.id != 'title' && asNum(a[_sort.id]) == null, blankB = _sort.id != 'title' && asNum(b[_sort.id]) == null;
        if (blankA != blankB) return blankA ? 1 : -1;
        return _sort.descending ? -r : r;
      });
    return out;
  }

  Widget _row(BuildContext context, Map<String, dynamic> r, bool many, bool compare) {
    final c = C.of(context);
    final url = r.s('url') ?? '';
    final title = r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? '';
    Widget bit(num? n, IconData ic, String one, String several) => n == null || n == 0
        ? const SizedBox.shrink()
        : Semantics(
            container: true,
            label: '${Fmt.n(n)} ${tr(n == 1 ? one : several)}',
            excludeSemantics: true,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(ic, size: 14, color: c.muted),
              const SizedBox(width: 3),
              Text(Fmt.n(n), style: TextStyle(fontSize: 12.5, color: c.text2, fontFeatures: const [FontFeature.tabularFigures()])),
            ]),
          );
    final pos = r.n('position');
    final change = r.n('change');
    return RowTile(
      leading: PageThumb(url, image: r.s('image'), size: 48),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${many ? r.s('host') ?? '' : ''}${r.s('path') ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.muted)),
        if (r.n('jump_impressions') != null && r.n('jump_impressions')! > 0)
          Text(trf('Jump links: {n} impressions', {'n': Fmt.n(r.n('jump_impressions'))}), style: TextStyle(fontSize: 12, color: c.muted)),
      ]),
      trailing: BigNumber(
        r.n('clicks') == null ? '—' : Fmt.n(r.n('clicks')),
        muted: r.n('clicks') == null,
        change: compare && change != null ? Change(change) : null,
      ),
      below: Facts([
        Text('${tr('Position')} ${pos == null ? '—' : Fmt.pos(pos)}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        if (r['indexed'] == false) StatusTag(Sev.warn, tr('Not indexed')),
        bit(r.n('tasks_open'), LucideIcons.squareCheck, 'open task', 'open tasks'),
        bit(r.n('notes'), LucideIcons.stickyNote, 'note', 'notes'),
        bit(r.n('backlinks'), LucideIcons.link2, 'backlink', 'backlinks'),
      ]),
      onTap: () => openPageView(context, url),
    );
  }
}
