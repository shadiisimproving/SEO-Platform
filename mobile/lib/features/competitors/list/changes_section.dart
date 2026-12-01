import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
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
import '../../common/task_sheet.dart';
import '../comp_common.dart';
import 'list_data.dart';

/// Changes on the Competitors screen (comp-summary.js benchMovesHtml): one row per competitor page, grouped by my page
/// beside theirs, then their other pages, then small edits. Kind chips, a search, the period and the order in Sort & filter.
class ChangesSection extends StatefulWidget {
  const ChangesSection({
    super.key,
    required this.value,
    required this.days,
    required this.rivalId,
    required this.rivalHost,
    required this.rivalName,
    required this.allOff,
    required this.onDays,
    required this.onRetry,
    required this.onShowAll,
  });
  final AsyncValue<dynamic> value;
  final int days;
  final String rivalId;
  final String? rivalHost, rivalName;
  final bool allOff;
  final ValueChanged<int> onDays;
  final VoidCallback onRetry, onShowAll;
  @override
  State<ChangesSection> createState() => _ChangesSectionState();
}

const _sorts = [
  SortOption('behind', "Where you're behind"),
  SortOption('seen', 'Newest first'),
  SortOption('keywords', 'Most keywords moved'),
  SortOption('up', 'Up'),
  SortOption('down', 'Down'),
  SortOption('ahead', 'Ahead'),
];

class _ChangesSectionState extends State<ChangesSection> {
  String _kind = 'all';
  String _q = '';
  SortState _sort = const SortState('behind', true);
  bool _onlyBehind = false;

  int Function(Story, Story) _order() {
    final dir = _sort.descending ? 1 : -1;
    if (_sort.id == 'seen') return (a, b) => byDate(a, b) * dir;
    if (_sort.id == 'behind' && dir == 1) return byWeight;
    int get(Story s) => switch (_sort.id) { 'keywords' => s.nets.length, 'up' => s.ups, 'down' => s.downs, 'ahead' => s.ahead, _ => s.behind };
    return (a, b) {
      final c = (get(b) - get(a)) * dir;
      return c != 0 ? c : byDate(a, b);
    };
  }

  String _text(Map<String, Object?> e) => [
        e['keyword'], e['url'], e['title'], e['page'].m['title'], e['page'].m['description'], ...e['page'].m['h1'].l,
        e['rival'].m['host'], e['rival'].m['display'], e['before'], e['after'],
      ].where((x) => x != null).join(' ').toLowerCase();

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = widget.value;
    final d = v.value == null ? null : asMap(v.value);
    if (d == null) {
      if (v.hasError) return Failed(v.error!, onRetry: widget.onRetry);
      return const Loading(blocks: 3);
    }
    final all = d['moves'].l.map((x) => x.m).toList();
    List<Map<String, Object?>> ofKind(String id, List<Map<String, Object?>> list) {
      final kinds = benchKinds.firstWhere((k) => k.$1 == id).$3;
      return kinds == null ? list : list.where((e) => kinds.contains(e['kind'])).toList();
    }

    final q = _q.toLowerCase();
    final searched = all.where((e) => (widget.rivalId.isEmpty || '${e['rival'].m['id']}' == widget.rivalId) && (q.isEmpty || _text(e).contains(q))).toList();
    final kinds = benchKinds.where((k) => k.$1 == 'all' || k.$1 == _kind || ofKind(k.$1, searched).isNotEmpty).toList();
    final shown = ofKind(_kind, searched);
    final days = d['days'].integer ?? widget.days;
    final children = <Widget>[];

    // The tools: search + Sort & filter (period, order, only where they're ahead).
    if (all.isNotEmpty || _q.isNotEmpty) {
      children.add(Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(child: SearchField(hint: tr('Search pages, keywords, titles'), onChanged: (s) => setState(() => _q = s.trim()))),
          const SizedBox(width: 8),
          SortButton(
            options: _sorts,
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
            extra: (ctx, setSheet) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(tr('Period'), style: Theme.of(ctx).textTheme.titleSmall)),
              ChipRow(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                items: [for (final p in benchDays) ChipItem('${p.$1}', tr(p.$2))],
                selected: '${widget.days}',
                onSelect: (id) {
                  widget.onDays(int.parse(id));
                  Navigator.pop(ctx);
                },
              ),
              SwitchListTile(
                title: Text(tr("Only where they're ahead")),
                value: _onlyBehind,
                onChanged: (on) {
                  setState(() => _onlyBehind = on);
                  setSheet(() {});
                },
              ),
            ]),
          ),
        ]),
      ));
    }
    // The period, said once.
    children.add(Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Text(days == 365 ? tr('Past year') : trf('Past {n} days', {'n': Fmt.n(days)}), style: TextStyle(fontSize: 12.5, color: c.muted)),
    ));
    if (kinds.length > 1) {
      children.add(ChipRow(
        items: [for (final k in kinds) ChipItem(k.$1, tag(k.$2), count: ofKind(k.$1, searched).length)],
        selected: _kind,
        onSelect: (id) => setState(() => _kind = id),
      ));
    }
    // Sites whose changes can't be seen (movesNote), not while one competitor is picked.
    final blocked = d['blocked'].l.map((x) => '$x').toList(), notStarted = d['not_started'].l.map((x) => '$x').toList();
    if (widget.rivalId.isEmpty && (blocked.isNotEmpty || notStarted.isNotEmpty)) {
      String names(List<String> h) => h.take(3).join(', ') + (h.length > 3 ? ' ${trf('and {n} more', {'n': Fmt.n(h.length - 3)})}' : '');
      children.add(QuietNote(
        [
          if (blocked.isNotEmpty) trf("Page changes can't be tracked for {hosts}: they don't allow automated visitors, so no change here doesn't mean nothing changed.", {'hosts': names(blocked)}),
          if (notStarted.isNotEmpty) '${trf('Not watched yet: {hosts}.', {'hosts': names(notStarted)})} ${tr('The first read only sets a starting point.')}',
        ].join('\n'),
        icon: blocked.isNotEmpty ? LucideIcons.triangleAlert : LucideIcons.info,
      ));
    }

    if (all.isEmpty) {
      children.add(Empty(
        widget.allOff ? tr('All paused') : tr(days == 365 ? 'Nothing in the past year' : 'Nothing in this period'),
        detail: tr('Changes and moves show here as found.'),
        icon: LucideIcons.activity,
      ));
      return Column(children: children);
    }

    final stories = storiesOf(shown).where((s) => !_onlyBehind || s.behind > 0).toList();
    if (stories.isEmpty) {
      if (widget.rivalId.isNotEmpty && searched.isEmpty && _q.isEmpty) {
        children.add(Empty(trf('No change from {rival} in this period', {'rival': widget.rivalName ?? ''}), detail: tr('Try a longer period, or show all competitors.'), action: tr('Show all'), onAction: widget.onShowAll));
      } else {
        children.add(Empty(tr('No change matches these filters.'), icon: LucideIcons.searchX));
      }
      return Column(children: children);
    }

    // The groups (storySections): my pages by their clicks, then their other pages, then small edits.
    final order = _order();
    final mine = <String, (Map<String, Object?>, List<Story>)>{};
    for (final s in stories.where((s) => s.mine != null && !s.minor)) {
      final k = pageKey(s.mine!['url'].str);
      mine.putIfAbsent(k, () => (s.mine!, <Story>[])).$2.add(s);
    }
    final pages = mine.values.toList()
      ..sort((a, b) {
        final x = (b.$1['clicks'].number ?? -1).compareTo(a.$1['clicks'].number ?? -1);
        return x != 0 ? x : b.$2.length - a.$2.length;
      });
    final small = stories.where((s) => s.mine != null && s.minor).toList()..sort(order);
    final other = stories.where((s) => s.mine == null).toList()..sort(_sort.id == 'behind' && _sort.descending ? byNews : order);
    final common = moveCommonLine(shown);

    String myName(String? url) => pathOf(url) == '/' ? tr('Home page') : pathOf(url);
    for (final g in pages) {
      final rows = g.$2..sort(order);
      final behind = rows.fold(0, (n, r) => n + r.behind), ahead = rows.fold(0, (n, r) => n + r.ahead);
      final clicks = g.$1['clicks'].number;
      children.add(_GroupHead(
        trf('Beside your {page}', {'page': myName(g.$1['url'].str)}),
        trailing: [
          if (clicks != null) '${Fmt.n(clicks)} ${tr(clicks == 1 ? 'click' : 'clicks')}',
          if (behind > 0) trf('Behind on {n}', {'n': Fmt.n(behind)}),
          if (ahead > 0) trf('Ahead on {n}', {'n': Fmt.n(ahead)}),
        ].join(' · '),
      ));
      children.add(GrowingList<Story>(items: rows, step: 20, row: (ctx, s, _) => _StoryRow(s)));
    }
    if (other.isNotEmpty) {
      if (pages.isNotEmpty) children.add(_GroupHead(tr('On their other pages')));
      children.add(GrowingList<Story>(items: other, step: 20, row: (ctx, s, _) => _StoryRow(s)));
    }
    if (small.isNotEmpty) {
      children.add(_GroupHead(tr('Small edits')));
      children.add(GrowingList<Story>(items: small, step: 20, row: (ctx, s, _) => _StoryRow(s)));
    }
    final total = d['total'].integer ?? all.length;
    if (total > all.length && widget.rivalId.isEmpty) {
      children.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(trf('{sent} of {total}, newest first', {'sent': Fmt.n(all.length), 'total': Fmt.n(total)}), style: TextStyle(fontSize: 12.5, color: c.text2))));
    }
    if (common != null) children.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(common, style: TextStyle(fontSize: 12.5, color: c.text2))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

class _GroupHead extends StatelessWidget {
  const _GroupHead(this.title, {this.trailing = ''});
  final String title, trailing;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.text))),
        if (trailing.isNotEmpty) Text(trailing, style: TextStyle(fontSize: 12.5, color: c.text2)),
      ]),
    );
  }
}

/// A word of what happened, in its colour (up green, down red, new green, gone red, AI and edits purple).
class WhatBadge extends StatelessWidget {
  const WhatBadge(this.words, this.tone, {super.key});
  final String words, tone;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (tone == 'new' || tone == 'gone') return KindBadge(words, isNew: tone == 'new', gone: tone == 'gone');
    final (fg, bg, icon) = switch (tone) {
      'up' => (c.up, c.upPale, LucideIcons.arrowUp),
      'down' => (c.down, c.downPale, LucideIcons.arrowDown),
      'ai' => (c.themText, c.themPale, LucideIcons.sparkles),
      _ => (c.themText, c.themPale, null),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(icon, size: 12, color: fg)),
        Flexible(child: Text(words, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg))),
      ]),
    );
  }
}

class _StoryRow extends StatelessWidget {
  const _StoryRow(this.s);
  final Story s;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final rival = s.rival;
    final url = s.url;
    final path = url == null ? '' : pathOf(url);
    final keywords = s.all.map((e) => e['keyword']).where((k) => k != null).toSet().length;
    final title = url != null ? (s.title.isNotEmpty ? s.title : path) : plural(keywords, '{n} keyword', '{n} keywords');
    final vsAll = s.behind + s.ahead;
    final one = s.nets.length == 1;
    return RowTile(
      leading: DomainLogo(rival['host'].str ?? '', size: 22, them: true),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Text([nameOf(rival), if (s.title.isNotEmpty && path.isNotEmpty && path != '/') path].join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Text(agoShort(s.at), style: TextStyle(fontSize: 12, color: c.muted)),
      below: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final w in whatLine(s)) WhatBadge(w.$1, w.$2),
        if (vsAll > 0 && s.behind > 0) Text(trf(one ? "They're ahead" : 'Behind on {n}', {'n': Fmt.n(s.behind)}), style: TextStyle(fontSize: 12.5, color: c.down, fontWeight: FontWeight.w600)),
        if (vsAll > 0 && s.ahead > 0) Text(trf(one ? "You're ahead" : 'Ahead on {n}', {'n': Fmt.n(s.ahead)}), style: TextStyle(fontSize: 12.5, color: c.up, fontWeight: FontWeight.w600)),
      ]),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => StoryDetail(s))),
    );
  }
}

/// One competitor page and all it did in the period (storyDetail): each edit with before and after, its keyword moves
/// with me beside them, AI citations, every fact about the page, Task and Open their page.
class StoryDetail extends ConsumerWidget {
  const StoryDetail(this.s, {super.key});
  final Story s;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final rival = s.rival;
    final own = rival['sites'].l.isEmpty ? null : rival['sites'].l.first.m;
    final edits = s.all.where((e) => !isMoveKind(e['kind'].str ?? '')).toList();
    final ai = s.all.where((e) => (e['kind'].str ?? '').startsWith('ai_')).toList();
    final page = edits.map((e) => e['page']).whereType<Map>().firstOrNull?.cast<String, dynamic>();
    final url = s.url;
    final path = url == null ? '' : pathOf(url);
    final summariesOn = ref.watch(bootProvider)?.summariesOn ?? false;
    final unchanged = s.nets.length - s.ups - s.downs;
    final nets = [...s.nets]..sort((a, b) {
        final x = (b.dir != 0 ? 1 : 0) - (a.dir != 0 ? 1 : 0);
        return x != 0 ? x : b.size - a.size;
      });
    String place(int n, Map<String, Object?> e) => n == out ? '>${Fmt.n(e['depth'].number ?? 10)}' : '#${Fmt.n(n)}';
    final lead = s.lead;
    final word = kindWords[lead['kind']] ?? (lead['kind'].str ?? '');
    final about = lead['keyword'].str ?? (lead['url'].str == null ? '' : shortUrl(lead['url'].str));
    final rivalHost = rival['host'].str ?? '';
    return DetailPage(
      title: url != null ? (s.title.isNotEmpty ? s.title : path) : nameOf(rival),
      sub: Row(children: [
        DomainLogo(rivalHost, size: 18, them: true),
        const SizedBox(width: 6),
        Expanded(child: Text([nameOf(rival), if (url != null) path, trf('Last seen {when}', {'when': agoShort(s.at)})].join(' · '))),
      ]),
      bottom: Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: Text(tr('Task')),
            onPressed: () => showNewTask(
              context,
              ref,
              title: '$rivalHost: ${tr(word)}${about.isNotEmpty ? ' · $about' : ''}',
              siteId: own?['id'].integer,
              about: TaskAbout(
                main: 'competitor',
                items: [{'kind': 'competitor', 'ref': '${rival['id']}', 'label': rivalHost}],
                source: {
                  'type': 'competitor',
                  'label': '$rivalHost: ${tr(word)}',
                  'host': own?['host'],
                  'facts': [lead['keyword'], lead['url'], dateOnly(lead['at'].str)].where((x) => x != null && '$x'.isNotEmpty).toList(),
                  'link': '#competitors/list/${rival['id']}',
                  'key': 'timeline|${rival['id']}|${lead['kind']}|$about|${lead['at'] ?? ''}',
                },
              ),
            ),
          ),
        ),
        if (url != null) ...[
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
              icon: const Icon(LucideIcons.externalLink, size: 16),
              label: Text(tr('Open their page')),
              onPressed: () => openLink(url),
            ),
          ),
        ],
      ]),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Wrap(spacing: 6, runSpacing: 6, children: [for (final w in whatLine(s)) WhatBadge(w.$1, w.$2)]),
        ),
        if (s.mine != null)
          Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Who(tr('Your page'), you: true),
              const SizedBox(height: 4),
              Text(pathOf(s.mine!['url'].str), style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
              if (s.mine!['clicks'].number != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(children: [
                    Text('${Fmt.n(s.mine!['clicks'].number)} ${tr(s.mine!['clicks'].number == 1 ? 'click' : 'clicks')}', style: TextStyle(color: c.text2, fontSize: 13)),
                    if (s.mine!['clicks_before'].number != null) ...[
                      const SizedBox(width: 8),
                      Change(s.mine!['clicks'].number! - s.mine!['clicks_before'].number!),
                    ],
                  ]),
                ),
            ]),
          ),
        for (final e in edits)
          Panel(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(kindWord(e['kind'].str ?? ''), style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
                Text(dateOnly(e['at'].str), style: TextStyle(fontSize: 12.5, color: c.muted)),
              ]),
              const SizedBox(height: 6),
              if (e['kind'] != 'new_page' && e['kind'] != 'page_gone')
                for (final l in changeLines(e))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: l.$1.isEmpty
                        ? Text(l.$2, style: TextStyle(color: c.text2, fontSize: 13))
                        : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            SizedBox(width: 74, child: Text(l.$1, style: TextStyle(color: c.muted, fontSize: 12.5))),
                            Expanded(child: Text(l.$2, style: TextStyle(color: l.$1 == tr('Before') || l.$1 == tr('Taken out') ? c.text2 : c.text, fontSize: 13, decoration: l.$1 == tr('Taken out') ? TextDecoration.lineThrough : null))),
                          ]),
                  )
              else if (shortChange(e).isNotEmpty)
                Text(shortChange(e), style: TextStyle(color: c.text2, fontSize: 13)),
              SummarySlot(e, on: summariesOn),
            ]),
          ),
        if (s.nets.isNotEmpty) ...[
          PanelHeadLite(tr('Keywords'), sub: [
            if (s.ups > 0) trf('{n} up', {'n': Fmt.n(s.ups)}),
            if (s.downs > 0) trf('{n} down', {'n': Fmt.n(s.downs)}),
            if (unchanged > 0) trf('{n} unchanged', {'n': Fmt.n(unchanged)}),
          ].join(' · ')),
          Panel(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Row(children: [
                  Expanded(child: Text(tr('Keyword'), style: TextStyle(fontSize: 12, color: c.muted, fontWeight: FontWeight.w600))),
                  SizedBox(width: 92, child: Text(tr('Them'), textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: c.themText, fontWeight: FontWeight.w700))),
                  SizedBox(width: 52, child: Text(tr('You'), textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: c.blueText, fontWeight: FontWeight.w700))),
                ]),
              ),
              for (final n in nets) ...[
                Divider(height: 1, color: c.line),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(children: [
                    Expanded(child: Text(n.e['keyword'].str ?? '', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: n.dir == 0 ? c.text2 : c.text))),
                    SizedBox(
                      width: 92,
                      child: Semantics(
                        label: n.dir == 0 ? place(n.to, n.e) : '${place(n.from, n.e)} → ${place(n.to, n.e)}',
                        excludeSemantics: true,
                        child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          if (n.dir != 0) ...[
                            Text(place(n.from, n.e), style: TextStyle(fontSize: 12.5, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                            Icon(n.dir > 0 ? LucideIcons.arrowUpRight : LucideIcons.arrowDownRight, size: 13, color: n.dir > 0 ? c.up : c.down),
                          ],
                          Text(place(n.to, n.e), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: n.dir == 0 ? c.text2 : (n.dir > 0 ? c.up : c.down), fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Text(n.e['mine'] is Map ? place(n.mine, n.e) : '—', textAlign: TextAlign.right, style: TextStyle(fontSize: 13.5, fontWeight: n.side > 0 ? FontWeight.w700 : FontWeight.w500, color: n.side > 0 ? c.blueText : c.text2, fontFeatures: const [FontFeature.tabularFigures()])),
                    ),
                  ]),
                ),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                child: Text(trf('From the start of the period to now. {n} moves seen in all.', {'n': Fmt.n(s.all.where((e) => (e['kind'].str ?? '').startsWith('rank_')).length)}), style: TextStyle(fontSize: 12, color: c.muted)),
              ),
            ]),
          ),
        ],
        if (ai.isNotEmpty) ...[
          PanelHeadLite(tr('AI Overview')),
          Panel(
            child: Column(children: [
              for (var i = 0; i < ai.length; i++) ...[
                if (i > 0) Divider(height: 1, color: c.line),
                ListTile(
                  leading: Icon(LucideIcons.sparkles, size: 18, color: ai[i]['kind'] == 'ai_cited' ? c.up : c.down),
                  title: Text(ai[i]['keyword'].str ?? ''),
                  subtitle: Text('${tr(ai[i]['kind'] == 'ai_cited' ? 'Cited by AI' : 'Dropped by AI')} · ${dateOnly(ai[i]['at'].str)}'),
                ),
              ],
            ]),
          ),
        ],
        if (page != null)
          Panel(
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                title: Text(tr('Everything about their page'), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: c.text)),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                children: [for (final f in pageFacts(page)) FactRow(f.$1, Text(f.$2))],
              ),
            ),
          ),
      ],
    );
  }
}

/// A small heading between cards on a detail page.
class PanelHeadLite extends StatelessWidget {
  const PanelHeadLite(this.title, {super.key, this.sub = ''});
  final String title, sub;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      child: Row(children: [
        Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        const SizedBox(width: 10),
        Expanded(child: Text(sub, style: TextStyle(fontSize: 12.5, color: c.text2))),
      ]),
    );
  }
}

/// The AI summary of one change (change-summary.js): a kept answer shows; with OpenRouter connected, a button asks once.
class SummarySlot extends StatefulWidget {
  const SummarySlot(this.e, {super.key, required this.on});
  final Map<String, Object?> e;
  final bool on;
  @override
  State<SummarySlot> createState() => _SummarySlotState();
}

class _SummarySlotState extends State<SummarySlot> {
  Map<String, Object?>? _held;
  bool _busy = false;
  String? _error;

  static bool _usable(String? s) {
    final w = (s ?? '').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    return w.join(' ').length >= 8 && w.length >= 2;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final id = widget.e['id'].integer;
    if (id == null) return const SizedBox.shrink();
    final lang = Words.lang == 'fr' ? 'fr' : 'en';
    final held = _held ?? widget.e['summaries'].m[lang].m;
    if (_usable(held['text'].str)) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(held['text'].str!, style: TextStyle(fontSize: 13, color: c.text, height: 1.4)),
          const SizedBox(height: 6),
          Row(children: [
            Icon(LucideIcons.sparkles, size: 13, color: c.muted),
            const SizedBox(width: 4),
            Text(tr('Written by AI, may be wrong.'), style: TextStyle(fontSize: 12, color: c.muted)),
          ]),
        ]),
      );
    }
    if (!widget.on) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      TextButton.icon(
        style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 44)),
        onPressed: _busy
            ? null
            : () async {
                setState(() {
                  _busy = true;
                  _error = null;
                });
                try {
                  final a = await Api.instance.post('changes/$id/summary', {'language': lang});
                  setState(() => _held = asMap(a));
                } on ApiError catch (e) {
                  setState(() => _error = tr(e.message));
                } finally {
                  if (mounted) setState(() => _busy = false);
                }
              },
        icon: const Icon(LucideIcons.sparkles, size: 15),
        label: Text(tr(_busy ? 'Summarising…' : 'Summarise with AI')),
      ),
      if (_error != null) Text(_error!, style: TextStyle(color: c.down, fontSize: 12.5)),
    ]);
  }
}
