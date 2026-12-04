import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/models.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/logos.dart';
import 'task_model.dart';
import 'task_widgets.dart';

/// What a task is about (web: design/mockups/task-about.js): pages, keywords, rankings, technical issues, notes,
/// backlinks, links to get, competitors, or General. Several kinds at once; the first one picked is the main kind.
/// Pages and keywords keep their own lists (tasks.pages, tasks.keywords); the rest go in tasks.about.items.
class AboutValue {
  const AboutValue({this.pages = const [], this.keywords = const [], this.main = '', this.items = const []});
  final List<String> pages, keywords;
  final String main;
  final List<Map<String, Object?>> items;

  factory AboutValue.of(Task t) => AboutValue(pages: t.pages, keywords: t.keywords, main: t.aboutMain, items: t.aboutItems);

  Map<String, Object?> body() => {
    'pages': pages,
    'keywords': keywords,
    'about': {'main': main, 'items': items},
  };

  List<Object> valuesOf(String kind) => kind == 'page'
      ? pages
      : kind == 'keyword'
      ? keywords
      : items.where((i) => i['kind'] == kind).toList();
  bool get hasAny => aboutKinds.any((k) => valuesOf(k.id).isNotEmpty);

  /// The main kind stays while it still holds something; otherwise the first kind that does.
  AboutValue settle([String? justAdded]) {
    var m = main;
    if (justAdded != null && (m.isEmpty || m == 'general' || valuesOf(m).isEmpty)) m = justAdded;
    if (m.isNotEmpty && m != 'general' && valuesOf(m).isEmpty) {
      m = aboutKinds.firstWhere((k) => valuesOf(k.id).isNotEmpty, orElse: () => const AboutKind('', '', '', LucideIcons.circle, '')).id;
    }
    return AboutValue(pages: pages, keywords: keywords, main: m, items: items);
  }

  AboutValue add(String kind, Object value) {
    if (kind == 'page' || kind == 'keyword') {
      final now = [...(kind == 'page' ? pages : keywords)];
      final words = kind == 'keyword' ? '$value'.split(RegExp(r'[,\n]+')) : ['$value'];
      for (final w in words.map((w) => w.trim()).where((w) => w.isNotEmpty)) {
        if (!now.any((h) => plain(h) == plain(w))) now.add(w);
      }
      return AboutValue(pages: kind == 'page' ? now : pages, keywords: kind == 'keyword' ? now : keywords, main: main, items: items).settle(kind);
    }
    final v = (value as Map<String, Object?>);
    if (items.any((i) => i['kind'] == kind && plain(i['ref'].str) == plain(v['ref'].str))) return this;
    return AboutValue(
      pages: pages,
      keywords: keywords,
      main: main,
      items: [
        ...items,
        {'kind': kind, 'ref': '${v['ref']}', 'label': v['label'] ?? '${v['ref']}'},
      ],
    ).settle(kind);
  }

  AboutValue remove(String kind, Object value) {
    if (kind == 'page') return AboutValue(pages: [...pages]..remove(value), keywords: keywords, main: main, items: items).settle();
    if (kind == 'keyword') return AboutValue(pages: pages, keywords: [...keywords]..remove(value), main: main, items: items).settle();
    return AboutValue(pages: pages, keywords: keywords, main: main, items: [...items]..remove(value)).settle();
  }

  AboutValue general(bool on) => AboutValue(pages: pages, keywords: keywords, main: on ? 'general' : '', items: items);
}

String _pathOf(String url) {
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return url;
  return Uri.decodeFull(u.path) + (u.hasQuery ? '?${u.query}' : '');
}

const _engines = {'google': 'Google', 'bing': 'Bing', 'yandex': 'Yandex', 'duckduckgo': 'DuckDuckGo'};
const checkWords = {
  'broken_pages': 'Error pages',
  'broken_links': 'Broken links',
  'server_errors': 'Server errors',
  'noindex': 'Hidden from search engines',
  'canonical_elsewhere': 'Canonical points elsewhere',
  'no_title': 'No title',
  'duplicate_title': 'Duplicate titles',
  'no_h1': 'No main heading (H1)',
  'many_h1': 'Several main headings',
  'no_meta': 'No meta description',
  'duplicate_meta': 'Duplicate meta descriptions',
  'images_no_alt': 'Images missing alt text',
  'almost_no_text': 'Almost no text',
  'redirect_chains': 'More than 2 redirects',
  'slow_pages': 'Slower than 5 seconds',
  'robots_blocked': 'Blocked by robots.txt',
  'sitemap_missing': 'No sitemap found',
  'sitemap_unreachable': "Sitemap can't be reached",
  'sitemap_invalid': "Sitemap isn't valid XML",
  'sitemap_too_big': 'Sitemap over 50,000 pages or 50 MB',
  'sitemap_not_in_robots': 'Sitemap not named in robots.txt',
  'listed_broken': 'Listed pages that give an error',
  'listed_redirect': 'Listed pages that redirect',
  'listed_noindex': 'Listed pages hidden from search engines',
  'listed_blocked': 'Listed pages blocked by robots.txt',
  'listed_canonical': 'Listed pages whose canonical points elsewhere',
  'sitemap_missing_pages': 'Important pages missing from the sitemap',
  'lastmod_future': 'Dates in the future',
  'lastmod_same': 'Every page has the same date',
};

String _technicalLabel(Map<String, Object?> x) {
  final part = x['part'].str, code = x['code'].str ?? '', url = x['url'].str ?? '';
  if (part == 'health') return tr(checkWords[code] ?? code);
  if (part == 'link') return '${tr('Broken link')}: $url';
  if (part == 'index') return '${tr('Not indexed')}: ${_pathOf(url)}';
  return '${tr('Slow page')} (${tr(code == 'desktop' ? 'computer' : 'phone')}): ${_pathOf(url)}';
}

/// One row to pick from: [value] is a string (page, keyword) or {ref, label}.
class _Option {
  const _Option(this.key, this.value, this.label, {this.sub = '', this.fact = '', this.bad = false, this.host});
  final String key, label, sub, fact;
  final Object value;
  final bool bad;
  final String? host;
}

List<_Option> _rowsOf(String kind, Map<String, Object?> data, String host, bool many) {
  String where(String text) => many ? [text, host].where((s) => s.isNotEmpty).join(' · ') : text;
  String n(num v, String word) => '${Fmt.n(v)} ${tr(word)}';
  switch (kind) {
    case 'page':
      return [
        for (final p in data['pages'].list.map((e) => e.map))
          _Option(
            p['url'].str ?? '',
            p['url'].str ?? '',
            _pathOf(p['url'].str ?? ''),
            sub: where(p['title'].str ?? ''),
            fact: (p['clicks'].integer ?? 0) > 0 ? n(p['clicks'].integer!, p['clicks'].integer == 1 ? 'click' : 'clicks') : '',
          ),
      ];
    case 'keyword':
      return [
        for (final k in data['keywords'].list.map((e) => e.map))
          _Option(
            k['keyword'].str ?? '',
            k['keyword'].str ?? '',
            k['keyword'].str ?? '',
            sub: where(''),
            fact: k['impressions'].integer != null && k['impressions'].integer! > 0 ? n(k['impressions'].integer!, 'impr.') : '',
          ),
      ];
    case 'ranking':
      return [
        for (final r in data['rankings'].list.map((e) => e.map))
          _Option(
            r['ref'].str ?? '',
            {'ref': r['ref'].str, 'label': '${r['keyword']} · ${_engines[r['engine']] ?? r['engine']} #${r['position']}'},
            r['keyword'].str ?? '',
            sub: where(_engines[r['engine']] ?? r['engine'].str ?? ''),
            fact: '#${r['position']}',
          ),
      ];
    case 'backlink':
      return [
        for (final b in data['backlinks'].list.map((e) => e.map))
          _Option(
            '${b['id']}',
            {'ref': '${b['id']}', 'label': (b['target'].str ?? '').isNotEmpty ? '${b['domain']} → ${_pathOf(b['target'].str!)}' : b['domain'].str},
            b['domain'].str ?? '',
            sub: where((b['target'].str ?? '').isNotEmpty ? '→ ${_pathOf(b['target'].str!)}' : ''),
            fact: b['status'] == 'lost' ? tr('Lost') : (b['status'] == 'live' ? tr(const {'counts': 'Counts', 'weak': 'Weak', 'none': "Doesn't count"}[b['verdict']] ?? '') : ''),
            bad: b['status'] == 'lost',
          ),
      ];
    case 'domain':
      return [
        for (final d in data['domains'].list.map((e) => e.map))
          _Option(
            d['domain'].str ?? '',
            {'ref': d['domain'].str, 'label': d['domain'].str},
            d['domain'].str ?? '',
            sub: where(d['where'] == 'gap' ? '${tr('Links to')} ${Fmt.n(d['rivals'].integer ?? 1)} ${tr(d['rivals'].integer == 1 ? 'competitor' : 'competitors')}' : tr('In consideration')),
            fact: d['spam'].yes ? tr('Spam') : '',
            bad: d['spam'].yes,
          ),
      ];
    case 'technical':
      return [
        for (final x in data['technical'].list.map((e) => e.map))
          _Option(
            x['ref'].str ?? '',
            {'ref': x['ref'].str, 'label': _technicalLabel(x)},
            _technicalLabel(x),
            sub: where(tr(const {'health': 'Health test', 'link': 'Links check', 'index': 'Google index', 'speed': 'Page speed'}[x['part']] ?? '')),
            fact: x['part'] == 'speed'
                ? '${Fmt.n(x['count'].integer)}/100'
                : (x['count'].integer != null && x['part'] != 'index' ? n(x['count'].integer!, x['count'].integer == 1 ? 'page' : 'pages') : ''),
          ),
      ];
    case 'competitor':
      return [
        for (final c in data['competitors'].list.map((e) => e.map)) _Option('${c['id']}', {'ref': '${c['id']}', 'label': c['host'].str}, c['host'].str ?? '', sub: where(''), host: c['host'].str),
      ];
    case 'note':
      return [
        for (final x in data['notes'].list.map((e) => e.map))
          _Option(
            '${x['id']}',
            {'ref': '${x['id']}', 'label': (x['text'].str ?? '').isEmpty ? tr('Note') : x['text'].str},
            (x['text'].str ?? '').isEmpty ? tr('(empty note)') : x['text'].str!,
            sub: where(
              tr(
                x['scope'] == 'page'
                    ? 'About a page'
                    : x['scope'] == 'keyword'
                    ? 'About a keyword'
                    : 'Note',
              ),
            ),
          ),
      ];
  }
  return const [];
}

const _empty = {
  'page': 'No pages known yet. Type an address, or connect Search Console.',
  'keyword': 'No tracked keywords yet. Type one.',
  'ranking': 'No rankings yet. Track keywords and press Refresh data.',
  'backlink': 'No backlinks on this site yet.',
  'domain': 'No link gaps or websites in consideration yet. Type a website.',
  'technical': 'No open issues: run the health test or the links check.',
  'competitor': 'No competitors for this site yet.',
  'note': 'No notes for this site yet.',
};

/// The About section of the task page: kind buttons, what's picked (as chips with ×), and a picker sheet per kind.
class AboutEditor extends ConsumerWidget {
  const AboutEditor({super.key, required this.value, required this.siteId, required this.onChanged, this.enabled = true, this.host});
  final AboutValue value;
  final int? siteId;
  final String? host;
  final bool enabled;
  final ValueChanged<AboutValue> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final v = value;
    final named = aboutKindOf(v.main) ?? aboutKinds.where((k) => v.valuesOf(k.id).isNotEmpty).firstOrNull;
    final help = v.main == 'general' && !v.hasAny
        ? tr('General: not linked to anything in the app.')
        : v.hasAny
        ? '${named != null ? '${tr('Main')}: ${tr(named.label)}. ' : ''}${tr('Add more from any kind.')}'
        : tr('Pick what this task is about. You can add several.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(enabled ? help : (v.hasAny || v.main == 'general' ? help.split('. ').first : tr('Not linked to anything yet.')), style: Theme.of(context).textTheme.bodySmall),
        if (enabled) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in [...aboutKinds, generalKind])
                ChoiceChipX(
                  tr(k.label),
                  icon: k.icon,
                  count: k.id == 'general' || v.valuesOf(k.id).isEmpty ? null : v.valuesOf(k.id).length,
                  selected: k.id == 'general' ? v.main == 'general' && !v.hasAny : v.valuesOf(k.id).isNotEmpty,
                  onTap: () {
                    if (k.id == 'general') {
                      if (v.hasAny) {
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr('Remove the links first to make this task general.'))));
                        return;
                      }
                      onChanged(v.general(v.main != 'general'));
                      return;
                    }
                    _pick(context, ref, k);
                  },
                ),
            ],
          ),
        ],
        for (final k in aboutKinds)
          if (v.valuesOf(k.id).isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(k.icon, size: 14, color: c.text2),
                const SizedBox(width: 6),
                Text(
                  tr(k.many),
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.text2),
                ),
                if (v.main == k.id) ...[const SizedBox(width: 6), TagPill(tr('Main'), tone: 'blue')],
              ],
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final x in v.valuesOf(k.id)) _chip(context, k, x)]),
          ],
      ],
    );
  }

  Widget _chip(BuildContext context, AboutKind k, Object x) {
    final c = C.of(context);
    final text = x is String ? (k.id == 'page' ? pagePath(x) : x) : ((x as Map<String, Object?>)['label'].str ?? x['ref'].str ?? '');
    VoidCallback? go;
    if (k.id == 'page') {
      final url = (x as String).startsWith('http') ? x : (host != null ? 'https://$host${x.startsWith('/') ? '' : '/'}$x' : x);
      go = () => context.push('/pages/page?url=${Uri.encodeComponent(url)}');
    } else if (k.id == 'keyword' || k.id == 'ranking') {
      go = () => context.push('/keywords');
    } else if (k.id == 'competitor') {
      go = () => context.push('/competitors/${(x as Map<String, Object?>)['ref']}');
    }
    return Container(
      constraints: const BoxConstraints(maxWidth: 320),
      decoration: BoxDecoration(color: k.id == 'competitor' ? c.themPale : (k.id == 'page' ? c.bluePale : c.track), borderRadius: BorderRadius.circular(10)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: go,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (k.id == 'competitor') ...[DomainLogo(text, size: 16), const SizedBox(width: 6)],
                    Flexible(
                      child: Text(
                        text,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: k.id == 'competitor' ? c.themText : (k.id == 'page' ? c.blueText : c.text),
                          decoration: go != null ? TextDecoration.underline : null,
                          decorationColor: c.line2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (enabled)
            IconButton(
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              tooltip: '${tr('Remove')}: $text',
              onPressed: () => onChanged(value.remove(k.id, x)),
              icon: Icon(LucideIcons.x, size: 15, color: c.text2),
            ),
        ],
      ),
    );
  }

  Future<void> _pick(BuildContext context, WidgetRef ref, AboutKind k) async {
    final boot = ref.read(bootProvider);
    final sites = siteId != null ? (boot?.sites.where((s) => s.id == siteId).toList() ?? const <Site>[]) : (boot?.sites ?? const <Site>[]);
    var current = value;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => _PickSheet(
        kind: k,
        sites: sites,
        taken: () => current.valuesOf(k.id).map((x) => plain(x is String ? x : (x as Map<String, Object?>)['ref'].str)).toSet(),
        onPick: (val) {
          current = current.add(k.id, val);
          onChanged(current);
        },
      ),
    );
  }
}

class _PickSheet extends ConsumerStatefulWidget {
  const _PickSheet({required this.kind, required this.sites, required this.taken, required this.onPick});
  final AboutKind kind;
  final List<Site> sites;
  final Set<String> Function() taken;
  final ValueChanged<Object> onPick;
  @override
  ConsumerState<_PickSheet> createState() => _PickSheetState();
}

class _PickSheetState extends ConsumerState<_PickSheet> {
  final _q = TextEditingController();
  late final Future<List<_Option>> _rows = _load();
  final _added = <String>{};

  Future<List<_Option>> _load() async {
    final answers = await Future.wait(
      widget.sites.map((s) async {
        try {
          return (s, await ref.read(apiGet(Req('tasks/options', {'site_id': s.id})).future));
        } catch (_) {
          return (s, null);
        }
      }),
    );
    final seen = <String>{};
    return [
      for (final a in answers)
        if (a.$2 != null)
          for (final r in _rowsOf(widget.kind.id, a.$2.map, a.$1.host, widget.sites.length > 1))
            if (seen.add(plain(r.key))) r,
    ];
  }

  void _typed() {
    final text = _q.text.trim();
    if (text.isEmpty) return;
    final k = widget.kind.id;
    widget.onPick(k == 'domain' ? {'ref': text.toLowerCase().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/.*$'), ''), 'label': text} : text);
    setState(() {
      _added.add(plain(text));
      _q.clear();
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final k = widget.kind;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
              child: Row(
                children: [
                  Icon(k.icon, size: 18, color: c.text2),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr(k.many), style: Theme.of(context).textTheme.titleMedium)),
                  TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close'))),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _q,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                onSubmitted: k.typed ? (_) => _typed() : null,
                textInputAction: k.typed ? TextInputAction.done : TextInputAction.search,
                decoration: InputDecoration(
                  hintText: tr(k.hint),
                  prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
                  prefixIconConstraints: const BoxConstraints(minWidth: 40),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<_Option>>(
                future: _rows,
                builder: (context, snap) {
                  if (!snap.hasData) {
                    return Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(tr('Loading…'), style: TextStyle(color: c.muted)),
                    );
                  }
                  final q = plain(_q.text);
                  final taken = widget.taken();
                  final rows = snap.data!.where((r) => !taken.contains(plain(r.key)) && (q.isEmpty || plain('${r.label} ${r.sub}').contains(q))).toList();
                  final exact = snap.data!.any((r) => plain(r.label) == q || plain(r.key) == q);
                  return ListView(
                    padding: const EdgeInsets.only(bottom: 20),
                    children: [
                      if (k.typed && q.isNotEmpty && !exact && !taken.contains(q))
                        ListTile(
                          leading: Icon(LucideIcons.plus, color: c.blue),
                          title: Text(
                            trf('Add “{tag}”', {'tag': _q.text.trim()}),
                            style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(tr('Not in the list. Press Enter to add it as written.')),
                          onTap: _typed,
                        ),
                      if (rows.isEmpty && q.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(tr(snap.data!.isEmpty ? _empty[k.id]! : 'Nothing to pick yet.'), style: TextStyle(color: c.muted)),
                        ),
                      if (rows.isEmpty && q.isNotEmpty && !k.typed)
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(tr('Nothing matches.'), style: TextStyle(color: c.muted)),
                        ),
                      for (final r in rows.take(200))
                        ListTile(
                          leading: r.host != null ? DomainLogo(r.host!, size: 22) : null,
                          title: Text(r.label, maxLines: 2, overflow: TextOverflow.ellipsis),
                          subtitle: r.sub.isEmpty ? null : Text(r.sub, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: r.fact.isEmpty
                              ? null
                              : Text(
                                  r.fact,
                                  style: TextStyle(fontSize: 12.5, color: r.bad ? c.down : c.text2, fontWeight: FontWeight.w600),
                                ),
                          onTap: () {
                            widget.onPick(r.value);
                            setState(() => _added.add(plain(r.key)));
                          },
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
