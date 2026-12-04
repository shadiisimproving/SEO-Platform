import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/top_bar.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../common/task_sheet.dart';
import 'today_cards.dart';
import 'today_links.dart';
import 'today_words.dart';

/// The lists on Today: Do these first, pages going down and up, competitors moved, my work, and the sites.

const _tab = [FontFeature.tabularFigures()];

ButtonStyle _small(BuildContext context) => OutlinedButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 12), visualDensity: VisualDensity.compact);

// ---- do these first -----------------------------------------------------------------------------

class TodoCard extends ConsumerStatefulWidget {
  const TodoCard({super.key, required this.data, required this.redraw});
  final Map<String, dynamic> data;
  final Future<void> Function() redraw;
  @override
  ConsumerState<TodoCard> createState() => _TodoCardState();
}

class _TodoCardState extends ConsumerState<TodoCard> {
  bool all = false;
  final Set<String> busy = {};

  Future<void> _send(Map<String, dynamic> a, bool seen) {
    final ids = asList(a['alert_ids']);
    if (ids.isNotEmpty) return Future.wait(ids.map((id) => Api.instance.post('alerts/$id/seen', {'seen': seen})));
    return Api.instance.post('today/seen', {'key': a['seen_key'], 'seen': seen});
  }

  Future<void> _markSeen(Map<String, dynamic> a) async {
    final id = '${a['id']}';
    setState(() => busy.add(id));
    try {
      await _send(a, true);
      await widget.redraw();
      if (!mounted) return;
      toast(
        context,
        tr('Marked as seen'),
        action: tr('Undo'),
        onAction: () async {
          try {
            await _send(a, false);
            await widget.redraw();
            if (mounted) toast(context, tr('Restored'));
          } on ApiError catch (e) {
            if (mounted) toast(context, e.message);
          }
        },
      );
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => busy.remove(id));
    }
  }

  Future<bool> _task(Map<String, dynamic> a) {
    final title = say(a, 'title'), detail = say(a, 'detail');
    final page = asStr(a['page']), query = asStr(a['query']);
    final finding = a['kind'] == 'search_finding';
    final key = _findKey(a);
    return showNewTask(
      context,
      ref,
      title: title,
      siteId: _siteOf(ref, asStr(a['host'])),
      about: TaskAbout(
        pages: [?page],
        keywords: [?query],
        main: page != null
            ? 'page'
            : query != null
            ? 'keyword'
            : 'general',
        source: {
          'type': finding ? 'search' : 'alert',
          'label': title,
          'host': a['host'],
          'facts': [if (detail.isNotEmpty) detail],
          'link': a['link'],
          'key': key,
        },
      ),
    );
  }

  /// The finding's task key, the same as the web's (today-view.js find.source.key): one finding, one open task.
  static String _findKey(Map<String, dynamic> a) => a['kind'] == 'search_finding'
      ? '${a['seen_key']}'
      : (a['seen_key'] != null ? 'drop|${a['seen_key']}' : 'alert|${a['kind']}|${a['host'] ?? ''}|${a['title']}');

  void _main(Map<String, dynamic> a) {
    final route = a['kind'] == 'page_drop' && asMap(a['open'])['page'] != null ? pageRoute('${asMap(a['open'])['page']}') : phoneRoute(asStr(a['link']));
    if (route != null) openFor(context, ref, route, host: asStr(a['host']));
  }

  @override
  Widget build(BuildContext context) {
    final todo = asList(widget.data['todo']).map(asMap).toList();
    final shown = all ? todo : todo.take(5).toList();
    final access = ref.watch(accessProvider);
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHead(tr('Do these first'), action: todo.length > 5 ? (all ? tr('Show less') : '${tr('All')} ${Fmt.n(todo.length)}') : null, onAction: () => setState(() => all = !all)),
          if (todo.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Row(
                children: [
                  Icon(LucideIcons.circleCheck, size: 16, color: C.of(context).up),
                  const SizedBox(width: 8),
                  Text(tr('Nothing needs you today.'), style: TextStyle(color: C.of(context).text2)),
                ],
              ),
            ),
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) Divider(height: 1, color: C.of(context).line),
            _TodoRow(
              a: shown[i],
              first: i == 0,
              busy: busy.contains('${shown[i]['id']}'),
              onMain: phoneRoute(asStr(shown[i]['link']), page: shown[i]['kind'] == 'page_drop' ? asStr(asMap(shown[i]['open'])['page']) : null) == null ? null : () => _main(shown[i]),
              taskKey: access.can('tasks') ? _findKey(shown[i]) : null,
              onTask: access.canEdit('tasks') ? () => _task(shown[i]) : null,
              onSeen: access.canEdit('today') && (shown[i]['alert_ids'] != null || shown[i]['seen_key'] != null) ? () => _markSeen(shown[i]) : null,
            ),
          ],
        ],
      ),
    );
  }
}

int? _siteOf(WidgetRef ref, String? host) {
  for (final s in [...?ref.read(bootProvider)?.sites]) {
    if (s.host == host) return s.id;
  }
  return null;
}

class _TodoRow extends ConsumerWidget {
  const _TodoRow({required this.a, required this.first, required this.busy, this.onMain, this.taskKey, this.onTask, this.onSeen});
  final Map<String, dynamic> a;
  final bool first, busy;
  final String? taskKey;
  final Future<bool> Function()? onTask;
  final VoidCallback? onMain, onSeen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final sev = '${a['severity']}';
    final (icon, fg, bg) = switch (sev) {
      'crit' => (LucideIcons.octagonAlert, c.down, c.downPale),
      'warn' => (LucideIcons.triangleAlert, c.warn, c.warnPale),
      _ => (LucideIcons.info, c.blueText, c.bluePale),
    };
    final title = say(a, 'title'), detail = say(a, 'detail');
    final word = severityWords[sev] ?? 'Good to know';
    final reason = reasonWords[a['reason']];
    final host = asStr(a['host']);
    final allSites = ref.watch(siteProvider) == null;
    final why = [if (reason != null && reason != word) tr(reason), if (detail.isNotEmpty) detail, if (host != null && allSites && !title.contains(host)) host].join(' · ');
    final cause = asMap(a['words'])['cause'] != null ? say(a, 'cause') : '';
    final week = asMap(a['words'])['week'] != null ? say(a, 'week') : '';
    final rival = asMap(a['rival']);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: tr(word),
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, size: 17, color: fg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: tr(word),
                        style: TextStyle(fontWeight: FontWeight.w700, color: fg),
                      ),
                      if (why.isNotEmpty) TextSpan(text: ' · $why'),
                    ],
                  ),
                  style: TextStyle(fontSize: 12.5, color: c.text2),
                ),
                if (cause.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(cause, style: TextStyle(fontSize: 12.5, color: c.text2)),
                  ),
                if (week.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(week, style: TextStyle(fontSize: 12.5, color: c.text2)),
                  ),
                if (rival.isNotEmpty) RivalLine(rival: rival, words: asList(asMap(a['words'])['rival'])),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (onMain != null)
                      first
                          ? FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(0, 44), padding: const EdgeInsets.symmetric(horizontal: 14)),
                              onPressed: onMain,
                              child: Text(tr(mainWords[a['kind']] ?? 'Open')),
                            )
                          : OutlinedButton(style: _small(context), onPressed: onMain, child: Text(tr(mainWords[a['kind']] ?? 'Open'))),
                    if (taskKey != null) FindTaskButton(findKey: taskKey!, style: _small(context), onCreate: onTask),
                    if (onSeen != null)
                      Semantics(
                        button: true,
                        label: '${tr('Mark seen')}$colon$title',
                        hint: tr('Hide it until something changes. Undo in the message.'),
                        excludeSemantics: true,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: c.text2),
                          onPressed: busy ? null : onSeen,
                          icon: const Icon(LucideIcons.eye, size: 15),
                          label: Text(tr('Mark seen')),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The rival change behind a drop: "Rival changed /subscription/ 2 days before", the path opening that competitor.
class RivalLine extends ConsumerWidget {
  const RivalLine({super.key, required this.rival, required this.words});
  final Map<String, dynamic> rival;
  final List<dynamic> words;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (words.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    final values = words.length > 1 ? asMap(words[1]) : const <String, dynamic>{};
    final said = tr(asStr(words[0]) ?? '').split('{n}').join(Fmt.n(asNum(values['n']) ?? 0));
    final parts = said.split('{path}');
    final host = '${rival['host']}';
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: InkWell(
        onTap: () => openCompetitor(context, ref, host: host, siteId: asInt(rival['site_id']), competitorId: asInt(rival['competitor_id'])),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              DomainLogo(host, size: 16),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: parts.first),
                      TextSpan(
                        text: '${rival['path']}',
                        style: TextStyle(color: c.themText, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: c.themText),
                      ),
                      if (parts.length > 1) TextSpan(text: parts[1]),
                    ],
                  ),
                  style: TextStyle(fontSize: 12.5, color: c.text2),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- pages going down / up ---------------------------------------------------------------------

class PagesCard extends ConsumerStatefulWidget {
  const PagesCard({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  ConsumerState<PagesCard> createState() => _PagesCardState();
}

class _PagesCardState extends ConsumerState<PagesCard> {
  String which = 'down';
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = widget.data;
    final r = asMap(d['results']);
    final hasData = ['leads', 'visits', 'clicks'].any((k) => asMap(r[k])['value'] != null);
    // Keywords moved to the Keywords by ranking card, so this card keeps the pages.
    List<Map<String, dynamic>> pages(String a, String b) => (d[a] != null ? asList(d[a]) : asList(d[b]).where((m) => asMap(m)['type'] != 'keyword')).map(asMap).toList();
    final down = pages('pages_down', 'going_down'), up = pages('pages_up', 'going_up');
    if (!hasData && down.isEmpty && up.isEmpty) return const SizedBox.shrink();
    final w = asMap(d['moves_window']);
    final weeks = w.isEmpty ? tr('7 days') : '${dayShort(asStr(w['from']))} – ${dayShort(asStr(w['to']))} ${tr('vs')} ${dayShort(asStr(w['before_from']))} – ${dayShort(asStr(w['before_to']))}';
    final list = which == 'down' ? down : up;
    final allSites = ref.watch(siteProvider) == null;
    final empty = which == 'down'
        ? ((asInt(d['todo_drops']) ?? 0) > 0 ? 'Nothing fell this week. Longer drops are in Do these first.' : 'Nothing fell much this week.')
        : 'Nothing rose much this week.';
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHead(tr(which == 'down' ? 'Pages going down' : 'Pages going up'), action: tr('Pages'), onAction: () => context.push('/more/pages?tab=pages')),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Text(weeks, style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          ChipRow(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
            items: [
              ChipItem('down', tr('Going down'), count: down.length),
              ChipItem('up', tr('Going up'), count: up.length),
            ],
            selected: which,
            onSelect: (v) => setState(() => which = v),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Text(tr(empty), style: TextStyle(color: c.muted)),
            ),
          for (var i = 0; i < list.length; i++) ...[Divider(height: 1, color: c.line), _PageRow(m: list[i], down: which == 'down', allSites: allSites)],
        ],
      ),
    );
  }
}

class _PageRow extends ConsumerWidget {
  const _PageRow({required this.m, required this.down, required this.allSites});
  final Map<String, dynamic> m;
  final bool down, allSites;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final was = asNum(m['was']) ?? 0, now = asNum(m['clicks']) ?? 0;
    final change = asNum(m['change']);
    final isNew = m['new'] == true || change == null;
    final url = asStr(m['url']) ?? asStr(m['page']) ?? '';
    return InkWell(
      onTap: url.isEmpty ? null : () => openFor(context, ref, pageRoute(url), host: asStr(m['host'])),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${m['path']}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.blueText),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        ['${tr('Google clicks')} ${Fmt.n(was)} → ${Fmt.n(now)}', if (allSites) '${m['host']}'].join(' · '),
                        style: TextStyle(fontSize: 12.5, color: c.text2, fontFeatures: _tab),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                isNew
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(color: c.upPale, borderRadius: BorderRadius.circular(99)),
                        child: Text(
                          tr('New'),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.up),
                        ),
                      )
                    : pill(now > was ? change.abs() : -change.abs()),
              ],
            ),
            if (down && asMap(m['rival']).isNotEmpty) RivalLine(rival: asMap(m['rival']), words: asList(asMap(m['words'])['rival'])),
          ],
        ),
      ),
    );
  }
}

// ---- competitors moved -----------------------------------------------------------------------------

const _kindLabels = {
  'new_page': 'New page',
  'page_gone': 'Page removed',
  'title': 'Title changed',
  'search_title': 'Search title changed',
  'meta': 'Meta description changed',
  'h1': 'Main heading changed',
  'headings': 'Headings changed',
  'content': 'Content changed',
  'canonical': 'Canonical changed',
  'schema': 'Structured data changed',
  'links': 'Links changed',
  'redirect': 'Moved to another address',
  'status': 'Status changed',
  'robots': 'Indexing changed',
};

class RivalsCard extends ConsumerWidget {
  const RivalsCard({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final rivals = asList(data['rival_changes']).map(asMap).toList();
    final other = asInt(data['other_edits']) ?? 0;
    final total = rivals.length + other;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHead(tr('Competitors moved'), action: tr('Competitors'), onAction: () => context.push('/competitors')),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Text('${tr('last 7 days')}${total > 0 ? ' · ${Fmt.n(total)} ${tr('edits')}' : ''}', style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          if (rivals.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Text(tr('No rival changes in the last 7 days.'), style: TextStyle(color: c.muted)),
            ),
          for (final r in rivals.take(5)) ...[Divider(height: 1, color: c.line), _RivalRow(r: r)],
          if (other > 0) ...[
            Divider(height: 1, color: c.line),
            ListTile(
              title: Text(
                Words.lang == 'fr' ? '${Fmt.n(other)} ${other == 1 ? 'autre modification' : 'autres modifications'}' : '${Fmt.n(other)} other ${other == 1 ? 'edit' : 'edits'}',
                style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600, fontSize: 13.5),
              ),
              trailing: Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
              onTap: () => context.push('/competitors'),
            ),
          ],
        ],
      ),
    );
  }
}

class _RivalRow extends ConsumerStatefulWidget {
  const _RivalRow({required this.r});
  final Map<String, dynamic> r;
  @override
  ConsumerState<_RivalRow> createState() => _RivalRowState();
}

class _RivalRowState extends ConsumerState<_RivalRow> {
  Map<String, dynamic>? summary;
  bool asking = false;
  String? problem;

  static bool _usable(String? words) {
    final w = (words ?? '').trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
    return w.join(' ').length >= 8 && w.length >= 2;
  }

  Future<void> _summarise() async {
    setState(() {
      asking = true;
      problem = null;
    });
    try {
      final a = await Api.instance.post('changes/${widget.r['id']}/summary', {'language': Words.lang == 'fr' ? 'fr' : 'en'});
      setState(() => summary = asMap(a));
    } on ApiError catch (e) {
      setState(() => problem = tr(e.message));
    } finally {
      if (mounted) setState(() => asking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final r = widget.r;
    final host = '${r['host']}';
    final path = pathOf(asStr(r['url'])), myPath = pathOf(asStr(r['my_url']));
    final kept = asMap(asMap(r['summaries'])[Words.lang == 'fr' ? 'fr' : 'en']);
    final held = summary ?? (_usable(asStr(kept['text'])) ? kept : null);
    final on = ref.watch(bootProvider)?.summariesOn ?? false;
    final allSites = ref.watch(siteProvider) == null;
    final access = ref.watch(accessProvider);
    return Semantics(
      container: true,
      button: true,
      label: '$host$colon${tr(_kindLabels[r['kind']] ?? '${r['kind']}')} $path',
      onTap: () => openCompetitor(context, ref, host: host, siteId: asInt(r['site_id'])),
      child: InkWell(
        onTap: () => openCompetitor(context, ref, host: host, siteId: asInt(r['site_id'])),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(padding: const EdgeInsets.only(top: 1), child: DomainLogo(host, size: 26)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Who(host),
                    const SizedBox(height: 3),
                    Text('${tr(_kindLabels[r['kind']] ?? '${r['kind']}')}$colon$path', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, height: 1.3)),
                    const SizedBox(height: 2),
                    Text(
                      ['${tr('your page')} $myPath', if (allSites && r['my_host'] != null) '${r['my_host']}', if (r['when'] != null) agoOf(asStr(r['when']))].join(' · '),
                      style: TextStyle(fontSize: 12.5, color: c.text2),
                    ),
                    if (held != null)
                      Container(
                        margin: const EdgeInsets.only(top: 8),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.sunk,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.line),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${held['text']}', style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(LucideIcons.sparkles, size: 12, color: c.muted),
                                const SizedBox(width: 4),
                                Text(tr('Written by AI, may be wrong.'), style: TextStyle(fontSize: 12, color: c.muted)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    if (problem != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(problem!, style: TextStyle(fontSize: 12.5, color: c.down)),
                      ),
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (held == null && on)
                            OutlinedButton.icon(
                              style: _small(context),
                              onPressed: asking ? null : _summarise,
                              icon: const Icon(LucideIcons.sparkles, size: 15),
                              label: Text(tr(asking ? 'Summarising…' : 'Summarise with AI')),
                            ),
                          if (access.can('tasks'))
                            FindTaskButton(
                              findKey: 'change|${r['id']}',
                              style: _small(context),
                              onCreate: !access.canEdit('tasks') ? null : () => showNewTask(
                                context,
                                ref,
                                title: '$host: ${tr(_kindLabels[r['kind']] ?? '${r['kind']}')} $path',
                                siteId: asInt(r['site_id']),
                                about: TaskAbout(
                                  pages: [myPath],
                                  // The server links a task to a competitor by its id (seo/tasks/service.py), as the web's COMP.aboutRival does.
                                  main: asInt(r['competitor_id']) == null ? 'page' : 'competitor',
                                  items: [
                                    if (asInt(r['competitor_id']) != null) {'kind': 'competitor', 'ref': '${asInt(r['competitor_id'])}', 'label': host},
                                  ],
                                  source: {
                                    'type': 'competitor',
                                    'label': '$host: ${tr(_kindLabels[r['kind']] ?? '${r['kind']}')}',
                                    'host': r['my_host'],
                                    'facts': [path, '${tr('Your page')} $myPath'],
                                    'link': '#competitors/pairs/${r['pair_id']}',
                                    'key': 'change|${r['id']}',
                                  },
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- my work ---------------------------------------------------------------------------------------------

class WorkCard extends ConsumerWidget {
  const WorkCard({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final bl = asMap(data['backlinks']);
    final follow = asInt(bl['follow_up']) ?? 0, renewals = asInt(bl['renewals_30d']) ?? 0;
    final showTasks = access.can('tasks');
    final showLinks = access.can('backlinks') && (follow > 0 || renewals > 0);
    if (!showTasks && !showLinks) return const SizedBox.shrink();
    Widget count(String word, int n) => ListTile(
      title: Text(tr(word), style: const TextStyle(fontSize: 14)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            Fmt.n(n),
            style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: _tab),
          ),
          const SizedBox(width: 4),
          Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
        ],
      ),
      onTap: () => context.push('/more/links?tab=backlinks'),
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHead(tr('My work')),
          if (showTasks) const _NextTasks(),
          if (showLinks) ...[Divider(height: 1, color: c.line), if (follow > 0) count('Backlinks to follow up', follow), if (renewals > 0) count('Renewals in 30 days', renewals)],
        ],
      ),
    );
  }
}

class _NextTasks extends ConsumerWidget {
  const _NextTasks();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final me = ref.watch(bootProvider)?.user.name.trim().toLowerCase();
    final host = ref.watch(siteHostProvider);
    final allSites = ref.watch(siteProvider) == null;
    final today = Day.iso(DateTime.now());
    return SideLoaded(
      Req('tasks'),
      height: 100,
      data: (d) {
        // The next open tasks for whoever is signed in, late ones first (tasks.js nextTasks).
        final mine =
            asList(d['tasks']).map(asMap).where((t) {
              final site = asStr(t['site_host']) ?? '';
              return t['status'] != 'done' && (host == null || site.isEmpty || site == host) && (me == null || (asStr(t['owner_label']) ?? '').trim().toLowerCase() == me);
            }).toList()..sort((a, b) {
              final x = (asStr(a['due']) ?? '').isEmpty ? '9999' : '${a['due']}', y = (asStr(b['due']) ?? '').isEmpty ? '9999' : '${b['due']}';
              final byDue = x.compareTo(y);
              return byDue != 0 ? byDue : (asInt(b['id']) ?? 0).compareTo(asInt(a['id']) ?? 0);
            });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (mine.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                child: Text(tr('No open tasks for you.'), style: TextStyle(color: c.muted)),
              ),
            for (final t in mine.take(3))
              InkWell(
                onTap: () => context.push('/work?tab=tasks'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${t['title']}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                            ),
                            if (allSites && (asStr(t['site_host']) ?? '').isNotEmpty && !'${t['title']}'.contains('${t['site_host']}'))
                              Text('${t['site_host']}', style: TextStyle(fontSize: 12, color: c.muted)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _due(c, asStr(t['due']), today),
                    ],
                  ),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 4),
                child: TextButton(onPressed: () => context.push('/work?tab=tasks'), child: Text(tr('View all tasks'))),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _due(C c, String? due, String today) {
    if (due == null || due.isEmpty) return Text(tr('No date'), style: TextStyle(fontSize: 12.5, color: c.muted));
    if (due.compareTo(today) < 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: c.downPale, borderRadius: BorderRadius.circular(99)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(LucideIcons.clock, size: 12, color: c.down),
            const SizedBox(width: 3),
            Text(
              '${tr('Late')} · ${dayShort(due)}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.down),
            ),
          ],
        ),
      );
    }
    return Text(dayShort(due), style: TextStyle(fontSize: 12.5, color: c.text2));
  }
}

// ---- sites (All sites) -----------------------------------------------------------------------------

/// Leads against the 28 days before as a percentage, the Leads card's rule (today-ocean.js changePct): none when there
/// were no leads before (a percentage of 0 means nothing).
num? _leadPct(Map<String, dynamic> s) {
  final now = asNum(s['leads']), was = asNum(s['leads_was']);
  if (now == null || was == null || was == 0) return null;
  return ((now - was) / was * 100).round();
}

class SitesCard extends ConsumerWidget {
  const SitesCard({super.key, required this.sites});
  final List<Map<String, dynamic>> sites;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final leadWordHere = sites.any((s) => s['lead_kind'] == 'leads') ? 'Leads' : 'Key events';
    // The date most rows share is said once in the head; only a row whose data stops on another day keeps its own.
    final tally = <String, int>{};
    for (final s in sites) {
      final t = asStr(s['through']);
      if (t != null) tally[t] = (tally[t] ?? 0) + 1;
    }
    final through = (tally.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : b.key.compareTo(a.key))).map((e) => e.key).firstOrNull;
    Widget fact(String label, Object? value, Object? change, {bool percent = true, String? word}) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12, color: c.muted)),
        const SizedBox(height: 2),
        word != null
            ? Text(word, style: TextStyle(fontSize: 13, color: c.muted))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value == null ? '—' : Fmt.n(asNum(value)),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: value == null ? c.muted : c.text, fontFeatures: _tab),
                  ),
                  if (value != null && change != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: pill(asNum(change), percent: percent),
                    ),
                ],
              ),
      ],
    );
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelHead(tr('Sites')),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
            child: Text('${tr('Last 28 days vs the 28 before')}${through != null ? ' · ${tr('Data through')} ${dayShort(through)}' : ''}', style: TextStyle(fontSize: 12, color: c.muted)),
          ),
          for (final s in sites) ...[
            Divider(height: 1, color: c.line),
            InkWell(
              onTap: () {
                final id = asInt(s['id']);
                if (id != null && (ref.read(bootProvider)?.sites ?? const []).any((x) => x.id == id)) ref.read(siteProvider.notifier).set(id);
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        SiteMark('${s['host']}', size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${s['host']}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Icon(LucideIcons.chevronRight, size: 16, color: c.muted),
                      ],
                    ),
                    if ((asInt(s['alerts']) ?? 0) > 0 || (s['through'] != null && s['through'] != through))
                      Padding(
                        padding: const EdgeInsets.only(top: 3, left: 28),
                        child: Text(
                          [
                            if ((asInt(s['alerts']) ?? 0) > 0) '${Fmt.n(asInt(s['alerts']))} ${tr(asInt(s['alerts']) == 1 ? 'warning' : 'warnings')}',
                            if (s['through'] != null && s['through'] != through) '${tr('Data through')} ${dayShort(asStr(s['through']))}',
                          ].join(' · '),
                          style: TextStyle(fontSize: 12, color: c.text2),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 28),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // A percentage of the period before, as the Leads card at the top says it (−50%, not −14).
                          Expanded(child: fact(tr(leadWordHere), s['leads'], _leadPct(s), word: s['leads_state'] == 'not_set_up' ? tr('Not set up') : null)),
                          Expanded(child: fact(tr('Visits'), s['visits'], s['visits_change'])),
                          Expanded(child: fact(tr('Google clicks'), s['clicks'], s['clicks_change'])),
                        ],
                      ),
                    ),
                    if (s['visits_note'] == 'little_before')
                      Padding(
                        padding: const EdgeInsets.only(top: 4, left: 28),
                        child: Text(tr('Too little data before to compare visits.'), style: TextStyle(fontSize: 12, color: c.muted)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The Task button on a finding, as the web's UI.taskButton (tasks.js): one finding, one open task. While an open task
/// carries this finding's key it reads "Open task" and opens it, so a second tap can't make a duplicate; otherwise
/// "+ Task" makes one (members who can only view see nothing until a task exists).
class FindTaskButton extends ConsumerWidget {
  const FindTaskButton({super.key, required this.findKey, required this.style, this.onCreate});
  final String findKey;
  final ButtonStyle style;
  final Future<bool> Function()? onCreate;
  static final _tasks = Req('tasks');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = asList(asMap(ref.watch(apiGet(_tasks)).value)['tasks']).map(asMap);
    final open = list.where((t) => t['status'] != 'done' && asMap(t['source'])['key'] == findKey).firstOrNull;
    if (open != null) {
      return OutlinedButton.icon(
        style: style,
        onPressed: () => context.push('/work/task/${open['id']}'),
        icon: const Icon(LucideIcons.circleCheck, size: 15),
        label: Row(mainAxisSize: MainAxisSize.min, children: [Text(tr('Open task')), const Icon(LucideIcons.chevronRight, size: 15)]),
      );
    }
    if (onCreate == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      style: style,
      onPressed: () async {
        if (await onCreate!()) await reload(ref, _tasks);
      },
      icon: const Icon(LucideIcons.plus, size: 15),
      label: Text(tr('Task')),
    );
  }
}
