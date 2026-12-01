import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'backlinks_screen.dart';
import 'csv_filter_page.dart';
import 'csv_tools.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

class ConsiderationState {
  String stage = '', rating = '', owner = '', file = '', q = '';
  int? da, spam, pa;
  SortState? sort;
  final Set<int> picked = {};
  bool get filtered => stage.isNotEmpty || rating.isNotEmpty || owner.isNotEmpty || file.isNotEmpty || da != null || spam != null || pa != null;
  void clear() {
    stage = rating = owner = file = '';
    da = spam = pa = null;
  }

  void reset() {
    clear();
    q = '';
    sort = null;
    picked.clear();
  }
}

/// Where each domain already is, for one site (mockup.js knownDomains): only read, nothing is recorded.
Map<String, String> knownDomains(LinksData d, String host, {bool skipProspects = false}) {
  final known = <String, String>{};
  void note(String url, String where) {
    final dom = rootDomain(url);
    if (dom.isNotEmpty) known.putIfAbsent(dom, () => where);
  }

  for (final b in d.links.where((b) => b.site == host)) {
    note(b.src, b.status == 'planned' ? 'todo' : 'done');
  }
  if (!skipProspects) {
    for (final p in d.prospects.where((p) => p.site == host)) {
      note(p.url, 'consideration');
    }
  }
  for (final f in d.found) {
    note(f.src, 'found');
  }
  return known;
}

String stageWord(String s) => tr(prospectStages.firstWhere((x) => x.$1 == s, orElse: () => prospectStages.first).$2);

/// In consideration: links we might pursue. Not built yet, so no status, visits, leads or cost.
class ConsiderationSection extends ConsumerWidget {
  const ConsiderationSection({super.key, required this.data, required this.s, required this.edit, required this.onChange});
  final LinksData data;
  final ConsiderationState s;
  final bool edit;
  final VoidCallback onChange;

  bool _match(Prospect p) {
    bool atLeast(num? v, int? min) => min == null || (v != null && v >= min);
    bool atMost(num? v, int? max) => max == null || (v != null && v <= max);
    return (s.stage.isEmpty || p.stage == s.stage) &&
        (s.rating.isEmpty || (s.rating == 'none' ? p.rating == null : p.rating == int.parse(s.rating))) &&
        atLeast(p.authority, s.da) && atLeast(p.pageAuthority, s.pa) && atMost(p.spam, s.spam) &&
        (s.owner.isEmpty || (s.owner == 'none' ? p.owner.isEmpty : p.owner == s.owner)) &&
        (s.file.isEmpty || p.file == s.file);
  }

  void _set(VoidCallback f) {
    f();
    s.picked.clear();
    onChange();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final all = data.prospects;
    final tool = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (edit)
          FilledButton.icon(
            onPressed: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => CsvFilterPage(data: data))),
            icon: const Icon(LucideIcons.filter, size: 16),
            label: Text(tr('Filter a backlink CSV')),
          ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Prospects only: filters a CSV and adds the links you keep to In consideration. No rankings or link tracking.'), style: TextStyle(fontSize: 12.5, color: c.text2)),
        ),
      ]),
    );
    if (all.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        tool,
        sectionEmpty(tr('Nothing in consideration yet'), tr('Filter a backlink CSV, then pick links to pursue.'), icon: LucideIcons.filter),
      ]);
    }
    // Where each domain already is, worked out once per site.
    final elsewhere = <String, Map<String, String>>{};
    final counts = <String, int>{};
    for (final p in all) {
      counts['${p.site}|${p.domain}'] = (counts['${p.site}|${p.domain}'] ?? 0) + 1;
      elsewhere.putIfAbsent(p.site, () => knownDomains(data, p.site, skipProspects: true));
    }
    String? whereOf(Prospect p) => elsewhere[p.site]?[p.domain] ?? ((counts['${p.site}|${p.domain}'] ?? 0) > 1 ? 'consideration' : null);
    final list = sortRows<Prospect>(
      all.where(_match).where((p) => matches(s.q, [p.url, p.domain, p.file, p.owner])).toList(),
      s.sort,
      {'domain': (p) => bare(p.url), 'da': (p) => p.authority, 'pa': (p) => p.pageAuthority, 'spam': (p) => p.spam},
    );
    final owners = {for (final p in all) if (p.owner.isNotEmpty) p.owner}.toList()..sort();
    final files = {for (final p in all) if (p.file.isNotEmpty) p.file}.toList()..sort();
    final on = <(String, VoidCallback)>[
      if (s.stage.isNotEmpty) (stageWord(s.stage), () => _set(() => s.stage = '')),
      if (s.rating.isNotEmpty) ('${tr('Rating')}: ${s.rating == 'none' ? tr('Not rated') : s.rating}', () => _set(() => s.rating = '')),
      if (s.da != null) ('${tr('Authority at least')} ${s.da}', () => _set(() => s.da = null)),
      if (s.spam != null) ('${tr('Spam at most')} ${s.spam}', () => _set(() => s.spam = null)),
      if (s.pa != null) ('${tr('Page authority at least')} ${s.pa}', () => _set(() => s.pa = null)),
      if (s.owner.isNotEmpty) ('${tr('Owner')}: ${s.owner == 'none' ? tr('No owner') : s.owner}', () => _set(() => s.owner = '')),
      if (s.file.isNotEmpty) ('${tr('File')}: ${s.file}', () => _set(() => s.file = '')),
    ];
    Widget numberField(BuildContext ctx, StateSetter setSheet, String label, int? value, void Function(int?) put) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: TextFormField(
            initialValue: value?.toString() ?? '',
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr(label)),
            onChanged: (v) {
              put(int.tryParse(v.trim()));
              _set(() {});
            },
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      tool,
      SearchSort(
        hint: tr('Search websites'),
        q: s.q,
        onSearch: (v) => _set(() => s.q = v),
        sort: SortButton(
          options: const [SortOption('domain', 'Website', descending: false), SortOption('da', 'Authority'), SortOption('pa', 'Page authority'), SortOption('spam', 'Spam score', descending: false)],
          value: s.sort ?? const SortState('', true),
          onChanged: (v) => _set(() => s.sort = v),
          extra: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SheetLabel(tr('Status')),
            SheetChips(
              items: [ChipItem('', tr('Any')), for (final st in prospectStages) ChipItem(st.$1, tr(st.$2), count: all.where((p) => p.stage == st.$1).length)],
              selected: s.stage,
              onSelect: (v) {
                setSheet(() => s.stage = v);
                _set(() {});
              },
            ),
            SheetLabel(tr('Rating')),
            SheetChips(
              items: [ChipItem('', tr('Any')), for (final n in [5, 4, 3, 2, 1]) ChipItem('$n', '$n'), ChipItem('none', tr('Not rated'))],
              selected: s.rating,
              onSelect: (v) {
                setSheet(() => s.rating = v);
                _set(() {});
              },
            ),
            numberField(ctx, setSheet, 'Authority at least', s.da, (v) => s.da = v),
            numberField(ctx, setSheet, 'Spam at most', s.spam, (v) => s.spam = v),
            numberField(ctx, setSheet, 'Page authority at least', s.pa, (v) => s.pa = v),
            if (owners.isNotEmpty) ...[
              SheetLabel(tr('Owner')),
              SheetChips(
                items: [ChipItem('', tr('Any')), for (final o in owners) ChipItem(o, o), ChipItem('none', tr('No owner'))],
                selected: s.owner,
                onSelect: (v) {
                  setSheet(() => s.owner = v);
                  _set(() {});
                },
              ),
            ],
            if (files.isNotEmpty) ...[
              SheetLabel(tr('File')),
              SheetChips(
                items: [ChipItem('', tr('Any')), for (final f in files) ChipItem(f, f)],
                selected: s.file,
                onSelect: (v) {
                  setSheet(() => s.file = v);
                  _set(() {});
                },
              ),
            ],
          ]),
        ),
      ),
      OnChips(on),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Row(children: [
          Text('${Fmt.n(list.length)} ${tr('of')} ${Fmt.n(all.length)}', style: TextStyle(fontSize: 12.5, color: c.text2)),
          const Spacer(),
          if (s.filtered || s.q.isNotEmpty)
            TextButton(onPressed: () => _set(() {
                  s.clear();
                  s.q = '';
                }), child: Text(tr('Clear filters'))),
        ]),
      ),
      GrowingList<Prospect>(
        items: list,
        empty: Panel(child: Empty(tr('No links match these filters'), detail: tr('Change or clear them to see more.'))),
        row: (context, p, _) {
          final where = whereOf(p);
          final picked = s.picked.contains(p.id);
          return Semantics(
            button: true,
            selected: picked,
            child: RowTile(
              selected: picked,
              leading: picked ? Icon(LucideIcons.circleCheck, size: 28, color: c.blue) : DomainLogo(p.domain, size: 28),
              title: Text(p.domain, overflow: TextOverflow.ellipsis),
              sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SourceLink(p.url, text: bare(p.url), size: 12.5),
                if ([p.file, if (data.sites.length > 1) '${tr('for')} ${p.site}'].any((x) => x.isNotEmpty))
                  Text([if (p.file.isNotEmpty) p.file, if (data.sites.length > 1) '${tr('for')} ${p.site}'].join(' · '), style: TextStyle(color: c.muted), overflow: TextOverflow.ellipsis),
              ]),
              trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                ScoreText(p.authority == null ? null : (value: p.authority!, label: p.authorityLabel, opr: false)),
                const SizedBox(height: 4),
                Text(p.rating == null ? '—' : '★ ${p.rating}', style: TextStyle(fontSize: 12.5, color: c.text2)),
              ]),
              below: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Pill(stageWord(p.stage), tone: p.stage == 'agreed' ? Tone.good : p.stage == 'refused' ? Tone.bad : p.stage == 'contacted' ? Tone.info : Tone.idle),
                if (p.owner.isNotEmpty) Pill(p.owner, icon: LucideIcons.user),
                Fact(tr('Page authority'), p.pageAuthority == null ? '—' : Fmt.n(p.pageAuthority)),
                Fact(tr('Spam score'), p.spam == null ? tr('unknown') : Fmt.n(p.spam, decimals: p.spam! % 1 == 0 ? 0 : 1)),
                if (where != null) Pill(tr(dupWords[where]!), icon: LucideIcons.copy, tone: Tone.warn),
              ]),
              onTap: s.picked.isNotEmpty ? () => _toggle(p.id) : () => _sheet(context, ref, p),
              onLongPress: edit ? () => _toggle(p.id) : null,
            ),
          );
        },
      ),
      listEnd(tr("Prospects aren't counted in the cards above.")),
    ]);
  }

  void _toggle(int id) {
    s.picked.contains(id) ? s.picked.remove(id) : s.picked.add(id);
    onChange();
  }

  /// A prospect's own sheet: status, rating, owner as pickers; Link placed; Remove.
  void _sheet(BuildContext context, WidgetRef ref, Prospect p) {
    Future<void> change(Map<String, Object?> body) async {
      try {
        await Api.instance.patch('prospects/${p.id}', body);
      } on ApiError catch (e) {
        if (context.mounted) toast(context, tr(e.message));
      }
      await reloadLinks(ref);
    }

    openSheet<void>(context, title: p.domain, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SourceLink(p.url, text: p.url),
          const SizedBox(height: 8),
          Facts([
            Fact(tr('Authority'), p.authority == null ? '—' : Fmt.n(p.authority)),
            Fact(tr('Page authority'), p.pageAuthority == null ? '—' : Fmt.n(p.pageAuthority)),
            Fact(tr('Spam score'), p.spam == null ? tr('unknown') : Fmt.n(p.spam, decimals: 1)),
          ]),
          const SizedBox(height: 8),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.flag),
            title: Text(tr('Status')),
            trailing: Text(stageWord(p.stage)),
            onTap: () async {
              final v = await pickOne<String>(ctx, title: tr('Status'), current: p.stage, options: [for (final st in prospectStages) (st.$1, tr(st.$2))]);
              if (v != null && ctx.mounted) Navigator.pop(ctx);
              if (v != null) await change({'stage': v});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.star),
            title: Text(tr('Rating')),
            trailing: Text(p.rating?.toString() ?? '—'),
            onTap: () async {
              final v = await pickOne<int>(ctx, title: tr('Rating'), current: p.rating ?? 0, options: [(0, '—'), for (final n in [5, 4, 3, 2, 1]) (n, '$n')]);
              if (v != null && ctx.mounted) Navigator.pop(ctx);
              if (v != null) await change({'rating': v == 0 ? null : v});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            enabled: edit,
            leading: const Icon(LucideIcons.user),
            title: Text(tr('Owner')),
            trailing: Text(p.owner.isEmpty ? '—' : p.owner),
            onTap: () async {
              final v = await askText(ctx, title: tr('Owner'), initial: p.owner);
              if (v != null && ctx.mounted) Navigator.pop(ctx);
              if (v != null) await change({'owner': v});
            },
          ),
          const SizedBox(height: 8),
          if (edit)
            FilledButton.icon(
              icon: const Icon(LucideIcons.check, size: 16),
              label: Text(tr('Link placed')),
              onPressed: () {
                Navigator.pop(ctx);
                openBacklinkForm(context, ref, data: data, prospect: p, src: p.url, site: p.site);
              },
            ),
          if (edit) const SizedBox(height: 8),
          if (edit)
            OutlinedButton.icon(
              icon: const Icon(LucideIcons.arrowRight, size: 16),
              label: Text(tr('Move to To do')),
              onPressed: () {
                Navigator.pop(ctx);
                moveToTodo(context, ref, data, [p]);
              },
            ),
          if (edit)
            TextButton.icon(
              icon: const Icon(LucideIcons.trash2, size: 16),
              label: Text(tr('Remove')),
              onPressed: () {
                Navigator.pop(ctx);
                removeProspects(context, ref, [p]);
              },
            ),
        ]));
  }
}

Widget considerationBar(BuildContext context, WidgetRef ref, LinksData d, ConsiderationState s, VoidCallback changed, VoidCallback openTodo) {
  final list = d.prospects.where((p) => s.picked.contains(p.id)).toList();
  return SelectionBar(
    count: list.length,
    onClear: () {
      s.picked.clear();
      changed();
    },
    actions: [
      TextButton(
        onPressed: () async {
          final moved = await moveToTodo(context, ref, d, list);
          if (moved) {
            s.picked.clear();
            openTodo();
          }
        },
        child: Text(tr('Move to To do')),
      ),
      TextButton(
        onPressed: () async {
          await removeProspects(context, ref, list);
          s.picked.clear();
          changed();
        },
        child: Text(tr('Remove')),
      ),
    ],
  );
}
