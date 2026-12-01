import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'backlinks_screen.dart';
import 'csv_tools.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

class DoneState {
  String tab = 'all'; // all | mediators | found | reclaim
  String filter = 'all';
  String mediator = '';
  String domain = '';
  bool bySite = false;
  bool showIgnored = false;
  String q = '';
  SortState? sort;
  final Set<int> picked = {};
  void reset() {
    tab = 'all';
    filter = 'all';
    mediator = '';
    domain = '';
    bySite = false;
    q = '';
    sort = null;
    picked.clear();
  }
}

/// Done: All backlinks · Mediators · Links you didn't add · Reclaim (when there is something to reclaim).
class DoneSection extends ConsumerWidget {
  const DoneSection({super.key, required this.data, required this.s, required this.edit, required this.onChange});
  final LinksData data;
  final DoneState s;
  final bool edit;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = data.done;
    final reclaim = reclaimPages(ref, data);
    final foundN = data.found.where((f) => f.status != 'ignored').length;
    final medN = mediatorRows(data).length;
    final tabs = [
      ChipItem('all', tr('All backlinks'), count: all.length),
      ChipItem('mediators', tr('Mediators'), count: medN),
      ChipItem('found', tr("Links you didn't add"), count: foundN),
      if (reclaim.isNotEmpty || s.tab == 'reclaim') ChipItem('reclaim', tr('Reclaim'), count: reclaim.length),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ChipRow(items: tabs, selected: s.tab, onSelect: (t) {
        s
          ..tab = t
          ..picked.clear()
          ..q = '';
        onChange();
      }),
      switch (s.tab) {
        'mediators' => MediatorsList(data: data, s: s, edit: edit, onChange: onChange),
        'found' => _found(context, ref),
        'reclaim' => _reclaim(context, ref, reclaim),
        _ => _all(context, ref, all),
      },
    ]);
  }

  // ---- All backlinks ---------------------------------------------------------------------------------------------------
  Widget _all(BuildContext context, WidgetRef ref, List<Backlink> all) {
    if (all.isEmpty) {
      return sectionEmpty(tr('No backlinks yet'), tr('Log your links, or import a CSV.'),
          icon: LucideIcons.link2, action: edit ? tr('Import CSV') : null, onAction: () => openBulkImport(context, ref, data));
    }
    final byPerson = s.mediator.isEmpty ? all : all.where((b) => b.mediator == s.mediator).toList();
    final mine = s.domain.isEmpty ? byPerson : byPerson.where((b) => b.domain == s.domain).toList();
    final rows = blFilters.containsKey(s.filter) ? mine.where(blFilters[s.filter]!.$3).toList() : mine;
    final searched = rows.where((b) => matches(s.q, [b.src, b.anchor, b.check['anchor'].str, b.target, b.keyword, b.mediator, b.site])).toList();
    final sorted = sortRows<Backlink>(searched, s.sort, {
      'src': (b) => bare(b.src),
      'authority': (b) => linkScore(b)?.value,
      'visits': (b) => b.visits,
      'leads': (b) => b.leads,
    });
    final on = <(String, VoidCallback)>[
      if (s.filter != 'all') (tr(blFilters[s.filter]?.$1 ?? s.filter), () => _set(() => s.filter = 'all')),
      if (s.mediator.isNotEmpty) ('${tr('Mediator')}: ${s.mediator}', () => _set(() => s.mediator = '')),
      if (s.domain.isNotEmpty) ('${tr('Site')}: ${s.domain}', () => _set(() => s.domain = '')),
      if (s.bySite) (tr('By site'), () => _set(() => s.bySite = false)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SearchSort(
        hint: tr(s.bySite ? 'Search sites' : 'Search links'),
        q: s.q,
        onSearch: (v) => _set(() => s.q = v),
        sort: SortButton(
          options: const [SortOption('src', 'Source page', descending: false), SortOption('authority', 'Authority'), SortOption('visits', 'Visits'), SortOption('leads', 'Leads')],
          value: s.sort ?? const SortState('', true),
          onChanged: (v) => _set(() => s.sort = v),
          extra: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetLabel(tr('Links')),
            SheetChips(
              items: [
                ChipItem('all', tr('All'), count: byPerson.length),
                for (final e in blFilters.entries)
                  if (byPerson.where(e.value.$3).isNotEmpty || s.filter == e.key) ChipItem(e.key, tr(e.value.$1), count: byPerson.where(e.value.$3).length),
              ],
              selected: s.filter,
              onSelect: (v) {
                setSheet(() => s.filter = v);
                _set(() {});
              },
            ),
            SheetLabel(tr('View')),
            SheetChips(
              items: [ChipItem('page', tr('By page')), ChipItem('site', tr('By site'))],
              selected: s.bySite ? 'site' : 'page',
              onSelect: (v) {
                setSheet(() => s.bySite = v == 'site');
                _set(() {});
              },
            ),
            if (data.mediatorNames.isNotEmpty) ...[
              SheetLabel(tr('Mediator')),
              SheetChips(
                items: [ChipItem('', tr('All mediators')), for (final n in data.mediatorNames) ChipItem(n, n)],
                selected: s.mediator,
                onSelect: (v) {
                  setSheet(() => s.mediator = v);
                  _set(() {});
                },
              ),
            ],
          ]),
        ),
      ),
      OnChips(on),
      if (s.bySite) _bySite(context, sorted) else ...[
        GrowingList<Backlink>(
          items: sorted,
          empty: Panel(child: Empty(tr('No link matches'), detail: tr('Change the search or filter.'), action: tr('Show all links'), onAction: () => _set(() {
                s.filter = 'all';
                s.q = '';
                s.mediator = '';
                s.domain = '';
              }))),
          row: (context, b, _) => BacklinkRow(
            b: b,
            showSite: data.sites.length > 1,
            selected: s.picked.contains(b.id),
            onTap: s.picked.isNotEmpty ? () => _toggle(b.id) : () => context.push('/links/backlink/${b.id}'),
            onLongPress: edit ? () => _toggle(b.id) : null,
          ),
        ),
      ],
      if (edit) listEnd(tr('Long-press a row to select several.')),
    ]);
  }

  void _set(VoidCallback f) {
    f();
    s.picked.clear();
    onChange();
  }

  void _toggle(int id) {
    s.picked.contains(id) ? s.picked.remove(id) : s.picked.add(id);
    onChange();
  }

  /// One row per linking website: how many links, the best of them, its score, its visits (backlinks-seo.js websiteTable).
  Widget _bySite(BuildContext context, List<Backlink> rows) {
    final groups = <String, List<Backlink>>{};
    for (final b in rows) {
      groups.putIfAbsent(b.domain, () => []).add(b);
    }
    const rank = {'counts': 3, 'weak': 2, 'none': 1};
    final list = groups.entries.map((e) {
      final best = (e.value.where((b) => b.status == 'live' && b.verdict != null).toList()..sort((x, y) => rank[y.verdict]! - rank[x.verdict]!)).firstOrNull;
      final scores = e.value.map(linkScore).whereType<({num value, String? label, bool opr})>().toList()..sort((x, y) => (x.opr ? 1 : 0) - (y.opr ? 1 : 0) != 0 ? (x.opr ? 1 : 0) - (y.opr ? 1 : 0) : y.value.compareTo(x.value));
      final sum = trafficTotals(e.value);
      return (domain: e.key, links: e.value, best: best, score: scores.firstOrNull, visits: sum.known ? sum.visits : null, live: e.value.where((b) => b.status == 'live').length);
    }).toList()
      ..sort((x, y) {
        if (x.score != null && y.score != null && x.score!.value != y.score!.value) return y.score!.value.compareTo(x.score!.value);
        if ((x.score == null) != (y.score == null)) return x.score == null ? 1 : -1;
        if (x.links.length != y.links.length) return y.links.length - x.links.length;
        return x.domain.compareTo(y.domain);
      });
    return GrowingList(
      items: list,
      empty: Panel(child: Empty(tr('No site matches'), detail: tr('Change the search.'))),
      row: (context, g, _) => RowTile(
        leading: DomainLogo(g.domain, size: 28),
        title: Text(g.domain, overflow: TextOverflow.ellipsis),
        sub: Text('${Fmt.n(g.live)} ${tr('live')} · ${g.links.length == 1 ? tr('1 link') : '${Fmt.n(g.links.length)} ${tr('links')}'}'),
        trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          ScoreText(g.score),
          const SizedBox(height: 4),
          Text(g.visits == null ? '—' : '${Fmt.n(g.visits)} ${tr('visits')}', style: TextStyle(fontSize: 12, color: C.of(context).muted)),
        ]),
        below: g.best == null ? null : Pill(tr(verdictWords[g.best!.verdict]!), tone: g.best!.verdict == 'counts' ? Tone.good : g.best!.verdict == 'weak' ? Tone.warn : Tone.bad),
        onTap: () => _set(() {
          s.domain = g.domain;
          s.bySite = false;
        }),
      ),
    );
  }

  // ---- Links you didn't add ------------------------------------------------------------------------------------------
  Widget _found(BuildContext context, WidgetRef ref) {
    final ignored = data.found.where((f) => f.status == 'ignored').length;
    final shown = data.found.where((f) => s.showIgnored || f.status != 'ignored').toList();
    final searched = sortRows<Backlink>(shown.where((f) => matches(s.q, [f.src, f.target, f.site])).toList(), s.sort, {'src': (f) => bare(f.src)});
    final site = ref.watch(siteProvider);
    final marked = [...data.links, ...data.found].where((b) => b.disavow).length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Actions2([
          if (edit) OutlinedButton.icon(onPressed: () => openGscImport(context, ref, data), icon: const BrandLogo('search console', size: 16), label: Text(tr('Import from Search Console'))),
          if (marked > 0)
            site == null
                ? Text(tr('Pick a site to download its disavow file.'), style: Theme.of(context).textTheme.bodySmall)
                : TapTip(
                    message: tr('Google: most sites never need one. Upload it in Search Console only for spam links you can\'t get removed.'),
                    child: OutlinedButton.icon(
                      onPressed: () => downloadFile('backlinks/disavow.txt', query: {'site_id': site}, filename: 'disavow.txt'),
                      icon: const Icon(LucideIcons.download, size: 16),
                      label: Text('${tr('Disavow file')} ${Fmt.n(marked)}'),
                    ),
                  ),
          if (ignored > 0)
            FilterChip(
              selected: s.showIgnored,
              label: Text('${tr('Show ignored')} ${Fmt.n(ignored)}'),
              onSelected: (v) => _set(() => s.showIgnored = v),
            ),
        ]),
      ),
      if (shown.length > 10 || s.q.isNotEmpty) SearchSort(hint: tr('Search links'), q: s.q, onSearch: (v) => _set(() => s.q = v)),
      GrowingList<Backlink>(
        items: searched,
        empty: Panel(
          child: shown.isEmpty
              ? Empty(tr('Nothing found yet'), detail: tr('Links found by other tools show here until logged.'))
              : Empty(tr('No link matches'), detail: tr('Change the search.')),
        ),
        row: (context, f, _) {
          final c = C.of(context);
          final seen = f.foundBy ?? '—';
          final crawled = f.gsc['crawled'].str;
          return RowTile(
            leading: DomainLogo(f.domain, size: 28),
            title: Text(f.domain, style: TextStyle(color: f.status == 'ignored' ? c.muted : null)),
            sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pathOf(f.src), overflow: TextOverflow.ellipsis),
              if (f.target != null) Text('→ ${pathOf(f.target)}', overflow: TextOverflow.ellipsis),
            ]),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              if (hasBrandLogo(seen)) Tooltip(message: seen, child: BrandLogo(seen)) else Text(seen, style: TextStyle(fontSize: 12, color: c.text2)),
              const SizedBox(height: 4),
              Text(crawled != null ? '${tr('crawled')} ${dayWords(crawled)}' : '${tr('first seen')} ${dayWords(f.createdAt)}', style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
            below: Wrap(spacing: 6, children: [
              if (f.status == 'ignored') Pill(tr('Ignored')),
              if (f.disavow) Pill(tr('Spam'), tone: Tone.bad),
            ]),
            onTap: () => _foundSheet(context, ref, f),
          );
        },
      ),
    ]);
  }

  void _foundSheet(BuildContext context, WidgetRef ref, Backlink f) {
    openSheet<void>(context, title: f.domain, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SourceLink(f.src, text: f.src),
          if (f.target != null) Padding(padding: const EdgeInsets.only(top: 4), child: Row(children: [const Text('→ '), Flexible(child: SourceLink(fullOn(f.site, f.target!), text: pathOf(f.target)))])),
          const SizedBox(height: 12),
          if (edit)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.plus),
              title: Text(tr('Log it')),
              onTap: () {
                Navigator.pop(ctx);
                openBacklinkForm(context, ref, data: data, src: f.src, target: f.target, site: f.site);
              },
            ),
          if (edit)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(f.status == 'ignored' ? LucideIcons.undo2 : LucideIcons.eyeOff),
              title: Text(tr(f.status == 'ignored' ? 'Bring back' : 'Ignore')),
              onTap: () async {
                Navigator.pop(ctx);
                await _ignore(context, ref, f, f.status != 'ignored');
              },
            ),
          if (edit)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(f.disavow ? LucideIcons.check : LucideIcons.ban),
              title: Text(tr(f.disavow ? 'Not spam' : 'Mark as spam')),
              onTap: () {
                Navigator.pop(ctx);
                toggleDisavow(context, ref, f);
              },
            ),
          if (ref.read(accessProvider).canEdit('tasks')) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.squareCheck),
            title: Text(tr('Task')),
            onTap: () {
              Navigator.pop(ctx);
              final from = bare(f.src);
              showNewTask(context, ref, title: "${tr("Look into a link we didn't log")}: $from", siteId: f.siteId, about: TaskAbout(pages: [?f.target], source: {
                'type': 'backlink', 'label': from, 'host': f.site, 'facts': [?f.target, ?f.createdAt?.substring(0, 10)], 'link': '#backlinks', 'key': 'found|${f.src}',
              }));
            },
          ),
        ]));
  }

  Future<void> _ignore(BuildContext context, WidgetRef ref, Backlink f, bool ignored) async {
    try {
      await Api.instance.post('backlinks/${f.id}/ignore', {'ignored': ignored});
    } on ApiError catch (e) {
      if (context.mounted) toast(context, tr(e.message));
      return;
    }
    await reloadLinks(ref);
    if (!context.mounted) return;
    toast(context, tr(ignored ? "Ignored. It's kept under Show ignored." : 'Back in the list'), action: ignored ? tr('Undo') : null, onAction: () async {
      await Api.instance.post('backlinks/${f.id}/ignore', {'ignored': false}).catchError((_) => null);
      await reloadLinks(ref);
    });
  }

  // ---- Reclaim ----------------------------------------------------------------------------------------------------------
  Widget _reclaim(BuildContext context, WidgetRef ref, List<Map<String, Object?>> list) {
    if (list.isEmpty) {
      return sectionEmpty(tr('Nothing to reclaim'), tr("Upload Search Console's Top linked pages to find gone pages that still have links."),
          action: edit ? tr('Import from Search Console') : null, onAction: () => openGscImport(context, ref, data));
    }
    final found = list.where((p) => matches(s.q, [p['path'].str, p['page'].str, p['site'].str, ...p['domains'].list.map((d) => '$d')])).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Note(tr('Redirect each to the closest live page to get its links back.'))),
      if (list.length > 10 || s.q.isNotEmpty) SearchSort(hint: tr('Search pages or linking sites'), q: s.q, onSearch: (v) => _set(() => s.q = v)),
      GrowingList<Map<String, Object?>>(
        items: found,
        empty: Panel(child: Empty(tr('No page matches'), detail: tr('Change the search.'))),
        row: (context, p, _) {
          final domains = [for (final d in p['domains'].list) '$d'];
          final n = p['sites'].number ?? p['logged_links'].number ?? 0;
          final host = p['site'].str ?? '';
          return RowTile(
            title: SourceLink(fullOn(host, p['page'].str ?? p['path'].str ?? '/'), text: p['path'].str),
            sub: Text([if (data.sites.length > 1) '${tr('For')} $host', if (domains.isNotEmpty) '${domains.take(3).join(', ')}${domains.length > 3 ? '…' : ''}'].join(' · ')),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Pill('${p['http']}', tone: Tone.bad),
              const SizedBox(height: 4),
              Text('${Fmt.n(n)} ${tr('sites linking')}', style: TextStyle(fontSize: 12, color: C.of(context).muted)),
            ]),
            below: Actions2([
              if (ref.read(accessProvider).canEdit('tasks')) OutlinedButton.icon(
                icon: const Icon(LucideIcons.squareCheck, size: 16),
                label: Text(tr('Task')),
                onPressed: () => showNewTask(context, ref, title: '${tr('Redirect')} ${p['path']} ${tr('to a live page')}', siteId: p['site_id'].integer, about: TaskAbout(pages: [p['page'].str ?? p['path'].str ?? ''], source: {
                  'type': 'backlink', 'label': p['path'], 'host': host, 'facts': ['${p['http']}', '${Fmt.n(n)} ${tr('sites linking')}'], 'link': '#backlinks', 'key': 'reclaim|$host|${p['path']}',
                })),
              ),
              if (edit && p['gsc_id'] != null)
                OutlinedButton(
                  onPressed: () async {
                    try {
                      await Api.instance.post('backlinks/reclaim/${p['gsc_id']}/dismiss', {});
                    } on ApiError catch (e) {
                      if (context.mounted) toast(context, tr(e.message));
                      return;
                    }
                    await reloadLinks(ref);
                  },
                  child: Text(tr('Dismiss')),
                ),
            ]),
          );
        },
      ),
    ]);
  }
}

/// Every site's gone pages that still have links (GET backlinks/reclaim?site_id per site).
List<Map<String, Object?>> reclaimPages(WidgetRef ref, LinksData data) {
  final out = <Map<String, Object?>>[];
  for (final s in data.sites) {
    final v = ref.watch(apiGet(Req('backlinks/reclaim', {'site_id': s.id}))).value;
    for (final p in v.map['pages'].list) {
      out.add({...p.map, 'site': s.host, 'site_id': s.id});
    }
  }
  return out;
}

/// One link in a list: its site's logo and path, anchor, status and verdict tags, score and visits.
class BacklinkRow extends StatelessWidget {
  const BacklinkRow({super.key, required this.b, this.showSite = false, this.selected = false, this.onTap, this.onLongPress});
  final Backlink b;
  final bool showSite, selected;
  final VoidCallback? onTap, onLongPress;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final anchor = b.anchor ?? b.check['anchor'].str;
    return Semantics(
            button: true,
      selected: selected,
      child: RowTile(
        selected: selected,
        leading: selected ? Icon(LucideIcons.circleCheck, size: 28, color: c.blue) : DomainLogo(b.domain, size: 28),
        title: Text(b.domain, overflow: TextOverflow.ellipsis),
        sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(pathOf(b.src), overflow: TextOverflow.ellipsis, maxLines: 1),
          if (anchor != null) Text('“$anchor”', overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: c.muted)),
          if (showSite) Text('${tr('For')} ${b.site}', style: TextStyle(color: c.muted)),
        ]),
        trailing: linkScore(b) == null && (b.label == 'no-ga4' || b.visits == null)
            ? null
            : Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (linkScore(b) != null) ScoreText(linkScore(b)),
                if (b.label != 'no-ga4' && b.visits != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${Fmt.n(b.visits)} ${tr('visits')}', style: TextStyle(fontSize: 12, color: c.muted))),
              ]),
        below: Wrap(spacing: 6, runSpacing: 4, children: [linkStatusPill(b.status), ...verdictTags(b)]),
        onTap: onTap,
        onLongPress: onLongPress,
      ),
    );
  }
}

/// The bar while Done rows are ticked: a task about them, or delete them.
Widget doneBar(BuildContext context, WidgetRef ref, LinksData d, DoneState s, VoidCallback changed) {
  final list = [for (final id in s.picked) ?d.byId(id)];
  return SelectionBar(
    count: list.length,
    onClear: () {
      s.picked.clear();
      changed();
    },
    actions: [
      if (ref.read(accessProvider).canEdit('tasks')) TextButton(
        onPressed: () async {
          final made = await showNewTask(context, ref,
              title: '${tr('Backlink')}: ${list.take(3).map((b) => b.domain).join(', ')}${list.length > 3 ? ' +${list.length - 3}' : ''}',
              siteId: list.first.siteId,
              about: TaskAbout(main: 'backlink', items: [for (final b in list.take(40)) {'kind': 'backlink', 'ref': '${b.id}', 'label': b.domain}]));
          if (made) {
            s.picked.clear();
            changed();
          }
        },
        child: Text(tr('Task')),
      ),
      if (ref.read(accessProvider).canEdit('backlinks'))
        TextButton(
          onPressed: () async {
            final ok = await confirmAction(context, title: trf('Delete {n} backlinks?', {'n': list.length}), detail: tr("Can't be undone. Its traffic and history go too."), confirm: tr('Delete'), danger: true);
            if (!ok) return;
            final stuck = await deleteMany(ref, [for (final b in list) b.id]);
            s.picked.clear();
            changed();
            if (context.mounted) toast(context, tr(stuck > 0 ? 'Some links could not be removed' : 'Backlinks removed'));
          },
          child: Text(tr('Delete')),
        ),
    ],
  );
}

// ---- Mediators --------------------------------------------------------------------------------------------------------

String _key(String? name) => (name ?? '').toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).join(' ');

/// Saved mediators plus anyone named on a link but not yet saved (link-extras.js merged).
List<Map<String, Object?>> mediatorRows(LinksData d) {
  final known = <String, Map<String, Object?>>{for (final m in d.mediators) _key(m['name'].str): m};
  for (final b in d.links) {
    if (b.mediator != null && !known.containsKey(_key(b.mediator))) {
      known[_key(b.mediator)] = {'id': null, 'name': b.mediator, 'contact': b.contact, 'platform': b.platform};
    }
  }
  return known.values.toList()..sort((a, b) => '${a['name']}'.toLowerCase().compareTo('${b['name']}'.toLowerCase()));
}

/// What was spent, per currency: euros and dirhams are never added up.
String spentWords(List<Backlink> list) {
  final sums = <String, num>{};
  for (final b in list) {
    if (b.cost != 0 && b.status != 'planned') sums[b.currency] = (sums[b.currency] ?? 0) + b.cost;
  }
  return sums.isEmpty ? '—' : sums.entries.map((e) => inCurrency(e.key, Fmt.n(e.value))).join(' + ');
}

/// Cost per visit only when it means something: one currency, and visits actually measured.
String mediatorCost(List<Backlink> list) {
  final visits = trafficTotals(list).visits;
  final spent = list.where((b) => b.cost != 0).toList();
  final cur = spent.map((b) => b.currency).toSet();
  if (visits == 0 || spent.isEmpty || cur.length != 1) return '—';
  return inCurrency(cur.first, Fmt.n(spent.fold<num>(0, (s, b) => s + b.cost) / visits, decimals: 2));
}

typedef _Med = ({Map<String, Object?> m, List<Backlink> list, int live, int lost, num? visits});

class MediatorsList extends ConsumerWidget {
  const MediatorsList({super.key, required this.data, required this.s, required this.edit, required this.onChange});
  final LinksData data;
  final DoneState s;
  final bool edit;
  final VoidCallback onChange;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = mediatorRows(data);
    final all = data.done;
    final add = edit ? OutlinedButton.icon(onPressed: () => openMediatorForm(context, ref, null), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add mediator'))) : null;
    if (rows.isEmpty) {
      return sectionEmpty(tr('No mediators yet'), tr('Add the people and agencies who place your links.'), action: edit ? tr('Add mediator') : null, onAction: () => openMediatorForm(context, ref, null));
    }
    _Med factsOf(Map<String, Object?> m) {
      final list = all.where((b) => _key(b.mediator) == _key(m['name'].str)).toList();
      final sum = trafficTotals(list);
      return (m: m, list: list, live: list.where((b) => b.status != 'lost').length, lost: list.where((b) => b.status == 'lost').length, visits: sum.known ? sum.visits : null);
    }

    final facts = [for (final m in rows) factsOf(m)];
    final found = sortRows<_Med>(facts.where((f) => matches(s.q, [f.m['name'].str, f.m['contact'].str, f.m['platform'].str])).toList(), s.sort, {
      'name': (f) => f.m['name'].str,
      'links': (f) => f.list.length,
      'live': (f) => f.live,
      'lost': (f) => f.lost,
      'visits': (f) => f.visits,
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: Actions2([?add, BudgetBar(data: data, edit: edit)])),
      SearchSort(
        hint: tr('Search mediators'),
        q: s.q,
        onSearch: (v) {
          s.q = v;
          onChange();
        },
        sort: SortButton(
          options: const [SortOption('name', 'Mediator', descending: false), SortOption('links', 'Links'), SortOption('live', 'Live'), SortOption('lost', 'Lost'), SortOption('visits', 'Visits')],
          value: s.sort ?? const SortState('', true),
          onChanged: (v) {
            s.sort = v;
            onChange();
          },
        ),
      ),
      GrowingList(
        items: found,
        empty: Panel(child: Empty(tr('No mediator matches'), detail: tr('Change the search.'))),
        row: (context, f, _) {
          final c = C.of(context);
          final m = f.m;
          return RowTile(
            title: Text(m['name'].str ?? ''),
            sub: Text([?m['contact'].str, ?m['platform'].str, ?m['price_text'].str].join(' · ')),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(spentWords(f.list), style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
              Text('${tr('Cost per visit')} ${mediatorCost(f.list)}', style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
            below: Facts([
              Fact(tr('Links'), Fmt.n(f.list.length)),
              Fact(tr('Live'), Fmt.n(f.live)),
              Fact(tr('Lost'), Fmt.n(f.lost)),
              Fact(tr('Visits'), f.visits == null ? '—' : Fmt.n(f.visits)),
            ]),
            onTap: () => openSheet<void>(context, title: m['name'].str ?? '', builder: (ctx) => Column(children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(LucideIcons.list),
                    title: Text('${tr('See the links from')} ${m['name']}'),
                    onTap: () {
                      Navigator.pop(ctx);
                      s
                        ..mediator = m['name'].str ?? ''
                        ..tab = 'all'
                        ..filter = 'all'
                        ..q = '';
                      onChange();
                    },
                  ),
                  if (edit)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(LucideIcons.pencil),
                      title: Text(tr('Edit')),
                      onTap: () {
                        Navigator.pop(ctx);
                        openMediatorForm(context, ref, m);
                      },
                    ),
                ])),
          );
        },
      ),
      listEnd(tr('Spent adds up per currency.')),
    ]);
  }
}

/// Add or edit a mediator: only the name is needed (link-extras.js openPanel / save).
Future<void> openMediatorForm(BuildContext context, WidgetRef ref, Map<String, Object?>? m) async {
  final name = TextEditingController(text: m?['name'].str ?? '');
  final contact = TextEditingController(text: m?['contact'].str ?? '');
  final platform = TextEditingController(text: m?['platform'].str ?? '');
  final price = TextEditingController(text: m?['price_text'].str ?? '');
  final notes = TextEditingController(text: m?['notes'].str ?? '');
  final saved = await openSheet<bool>(context, title: tr(m == null ? 'Add mediator' : 'Edit mediator'), tall: true, builder: (ctx) {
    String? error;
    var busy = false;
    return StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (m == null) Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(tr('Only the name is required'), style: Theme.of(ctx).textTheme.bodySmall)),
          TextField(controller: name, autofocus: true, maxLength: 180, decoration: InputDecoration(labelText: '${tr('Name')} *', counterText: '')),
          const SizedBox(height: 10),
          TextField(controller: contact, maxLength: 250, decoration: InputDecoration(labelText: tr('Contact'), counterText: '')),
          const SizedBox(height: 10),
          TextField(controller: platform, maxLength: 180, decoration: InputDecoration(labelText: tr('Platform'), counterText: '')),
          const SizedBox(height: 10),
          TextField(controller: price, maxLength: 60, decoration: InputDecoration(labelText: tr('Usual price'), hintText: '150 €, AED 500', counterText: '')),
          const SizedBox(height: 10),
          TextField(controller: notes, minLines: 3, maxLines: 6, maxLength: 5000, decoration: InputDecoration(labelText: tr('Notes'), counterText: '')),
          FormError(error),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (name.text.trim().isEmpty) {
                      set(() => error = tr('A mediator needs a name.'));
                      return;
                    }
                    set(() => busy = true);
                    final body = {'name': name.text.trim(), 'contact': contact.text.trim(), 'platform': platform.text.trim(), 'price_text': price.text.trim(), 'notes': notes.text.trim()};
                    try {
                      if (m?['id'] != null) {
                        await Api.instance.patch('mediators/${m!['id']}', body);
                      } else {
                        await Api.instance.post('mediators', body);
                      }
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } on ApiError catch (e) {
                      set(() {
                        busy = false;
                        error = tr(e.message);
                      });
                    }
                  },
            child: Text(tr('Save')),
          ),
        ]));
  });
  if (saved == true) {
    await reloadLinks(ref);
    if (context.mounted) toast(context, tr('Mediator saved'));
  }
}

/// The monthly budget of the site on show: this month's spend, of the amount, and per site that counts (backlinks-seo.js budgetBar).
class BudgetBar extends ConsumerWidget {
  const BudgetBar({super.key, required this.data, required this.edit});
  final LinksData data;
  final bool edit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final site = ref.watch(siteProvider);
    final c = C.of(context);
    if (site == null) return Text(tr('Pick a site to set its monthly budget.'), style: TextStyle(fontSize: 12.5, color: c.text2));
    final host = data.sites.firstWhere((s) => s.id == site, orElse: () => data.sites.first).host;
    final got = ref.watch(apiGet(Req('backlinks/budget', {'site_id': site}))).value?.map['budget'];
    final b = got is Map ? Json(got).map : null;
    final button = edit
        ? OutlinedButton.icon(
            onPressed: () => openMonthlyBudget(context, ref, site, b),
            icon: const Icon(LucideIcons.pencil, size: 16),
            label: Text(tr(b != null && (b['amount'].number ?? 0) > 0 ? 'Budget' : 'Monthly budget')),
          )
        : const SizedBox.shrink();
    if (b == null || (b['amount'].number ?? 0) == 0) return button;
    final cur = b['currency'].str ?? 'USD';
    final month = Day.iso(DateTime.now()).substring(0, 7);
    final mine = data.done.where((x) => x.site == host && x.cost != 0 && x.currency == cur).toList();
    String monthOf(Backlink x) => RegExp(r'^\d{4}-\d{2}').hasMatch(x.placed ?? '') ? x.placed!.substring(0, 7) : (x.createdAt ?? '').padRight(7).substring(0, 7);
    final spent = mine.where((x) => monthOf(x) == month).fold<num>(0, (s, x) => s + x.cost);
    final counting = data.done.where((x) => x.site == host && x.verdict == 'counts').map((x) => x.domain).toSet().length;
    final total = mine.fold<num>(0, (s, x) => s + x.cost);
    final over = spent > (b['amount'].number ?? 0);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        '${tr('This month')}: ${inCurrency(cur, Fmt.n(spent.round()))} ${tr('of')} ${inCurrency(cur, Fmt.n(b['amount'].number))}${counting > 0 && total > 0 ? ' · ${tr('per site that counts')}: ${inCurrency(cur, Fmt.n((total / counting).round()))}' : ''}',
        style: TextStyle(fontSize: 13, color: over ? c.down : c.text2, fontWeight: over ? FontWeight.w700 : FontWeight.w500),
      ),
      button,
    ]);
  }
}

const currencies = ['USD', 'EUR', 'AED', 'GBP'];

Future<void> openMonthlyBudget(BuildContext context, WidgetRef ref, int siteId, Map<String, Object?>? got) async {
  final amount = TextEditingController(text: got?['amount'] == null || got!['amount'].number == 0 ? '' : '${got['amount']}');
  var cur = got?['currency'].str ?? 'USD';
  final ok = await openSheet<bool>(context, title: tr('Monthly budget'), builder: (ctx) {
    String? error;
    return StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('For buying links, in one currency'), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: TextField(controller: amount, autofocus: true, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Amount')))),
            const SizedBox(width: 10),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: cur,
                decoration: InputDecoration(labelText: tr('Currency')),
                items: [for (final c in currencies) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) => cur = v ?? cur,
              ),
            ),
          ]),
          const SizedBox(height: 6),
          Text(tr('Leave empty to remove. Only prices in this currency count.'), style: Theme.of(ctx).textTheme.bodySmall),
          FormError(error),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () async {
              try {
                await Api.instance.put('backlinks/budget', {'site_id': siteId, 'amount': amount.text.trim(), 'currency': cur, if (got?['total'] != null) 'total': got!['total']});
                if (ctx.mounted) Navigator.pop(ctx, true);
              } on ApiError catch (e) {
                set(() => error = tr(e.message));
              }
            },
            child: Text(tr('Save')),
          ),
        ]));
  });
  if (ok == true) {
    ref.invalidate(apiGet(Req('backlinks/budget', {'site_id': siteId})));
    ref.invalidate(apiGet(Req('backlinks/bought', {'site_id': siteId})));
  }
}
