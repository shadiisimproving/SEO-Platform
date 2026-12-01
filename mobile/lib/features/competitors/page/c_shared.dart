import 'dart:convert';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';

/// Words and facts of a competitor's page, ported from design/mockups/comp-list.js (KINDS, shortChange, changeDetail,
/// pageDetails, moveDetails) so the phone says exactly what the web says.

/// tr() for the web's words that carry a context after "|" ("Removed|pages"): French as the web has it, English without the tail.
String trc(String key) {
  final s = tr(key);
  final bar = s.indexOf('|');
  return bar < 0 ? s : s.substring(0, bar);
}

/// One or many, the French way when French (0 and 1 are singular), with {n} filled.
String many(num n, String one, String other, [Map<String, Object?> values = const {}]) {
  final single = Words.lang == 'fr' ? n < 2 : n == 1;
  return trf(single ? one : other, {'n': Fmt.n(n), ...values});
}

bool known(Object? v) => v != null && v != '' && !(v is List && v.isEmpty);

/// "#3", or ">10" past the checked depth (COMP.pos).
String posText(num? n, [num? depth]) => n == null ? '>${Fmt.n(depth ?? 10)}' : '#${Fmt.pos(n)}';

String shortUrl(String? url) {
  final s = (url ?? '').replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
  return s.isEmpty ? '/' : s;
}

/// The address's path ("/guide/brew"), as the timeline shows it.
String urlPath(String? url) {
  final u = Uri.tryParse(url ?? '');
  if (u == null || u.host.isEmpty) return shortUrl(url);
  final p = '${u.path}${u.hasQuery ? '?${u.query}' : ''}';
  return p.isEmpty ? '/' : p;
}

/// A title saved as question marks (a script the database couldn't keep) says nothing (COMP.readable).
String readable(String? text) {
  final s = text ?? '';
  final marks = '?'.allMatches(s).length;
  return RegExp(r'\?{2,}').hasMatch(s) && marks > s.replaceAll(RegExp(r'[\s?]'), '').length ? '' : s;
}

const engineNames = {'google': 'Google', 'bing': 'Bing', 'duckduckgo': 'DuckDuckGo', 'yandex': 'Yandex'};
String engineName(String? id) => engineNames[id] ?? (id ?? '');

String deviceWord(String? d) => d == 'mobile' ? tr('Mobile') : (d == 'desktop' ? tr('Desktop') : (d ?? ''));

/// "Kind of change" words and their filters (comp-list.js KINDS, TIMELINE_FILTERS).
const kindWords = {
  'title': 'Title changed', 'meta': 'Meta description changed', 'h1': 'Main heading changed', 'headings': 'Subheadings changed',
  'canonical': 'Canonical changed', 'robots': 'Indexing changed', 'schema': 'Structured data changed', 'content': 'Content changed',
  'search_title': 'Search title changed', 'new_page': 'New page', 'page_gone': 'Page removed', 'redirect': 'Moved to another address',
  'rank_new': 'Started ranking for', 'rank_lost': 'Stopped ranking for', 'rank_up': 'Moved up on', 'rank_down': 'Moved down on',
  'ai_cited': 'Cited in AI Overview for', 'ai_dropped': 'Dropped from AI Overview for',
};
String kindWord(String kind) => tr(kindWords[kind] ?? kind);

const editKinds = ['title', 'meta', 'h1', 'headings', 'canonical', 'robots', 'schema', 'content', 'search_title', 'redirect'];
const timelineFilters = <(String, String, List<String>?)>[
  ('all', 'All', null),
  ('edits', 'Page edits', editKinds),
  ('new', 'New pages', ['new_page']),
  ('gone', 'Removed|pages', ['page_gone']),
  ('rank', 'Ranking moves', ['rank_new', 'rank_lost', 'rank_up', 'rank_down']),
  ('ai', 'AI Overview', ['ai_cited', 'ai_dropped']),
];

bool isMove(String kind) => kind.startsWith('rank_') || kind.startsWith('ai_');

/// up / down / edit, as the web tints the kind.
String kindTone(String kind) {
  if (['new_page', 'rank_new', 'rank_up', 'ai_cited'].contains(kind)) return 'up';
  if (['page_gone', 'rank_lost', 'rank_down', 'ai_dropped'].contains(kind)) return 'down';
  return 'edit';
}

/// The short label on the badge (TL_KIND): Added, Removed, Moved, Moved up/down, Cited/Dropped by AI, Changed.
String kindShort(String kind) {
  if (kind == 'new_page') return trc('Added|change');
  if (kind == 'page_gone') return trc('Removed|change');
  if (kind == 'redirect') return trc('Moved|change');
  if (kind.startsWith('rank_')) return trc(['rank_new', 'rank_up'].contains(kind) ? 'Moved up|change' : 'Moved down|change');
  if (kind.startsWith('ai_')) return trc(kind == 'ai_cited' ? 'Cited by AI|change' : 'Dropped by AI|change');
  return trc('Changed|change');
}

/// h1, headings and schema come as JSON lists.
List<String>? asList(Object? value) {
  if (value is List) return listItems(value);
  if (value is! String || !RegExp(r'^\s*\[').hasMatch(value)) return null;
  try {
    final parsed = jsonDecode(value);
    return parsed is List ? listItems(parsed) : null;
  } catch (_) {
    return null;
  }
}

List<String> listItems(List items) => [
      for (final item in items)
        if ((item is List && item.isNotEmpty ? '${item.last}' : (item is String ? item : '$item')).isNotEmpty) item is List && item.isNotEmpty ? '${item.last}' : (item is String ? item : '$item'),
    ];

int? wordsOf(Object? v) {
  final m = RegExp(r'^(\d+) words$').firstMatch('${v ?? ''}');
  return m == null ? null : int.parse(m.group(1)!);
}

String signed(num n) => '${n > 0 ? '+' : n < 0 ? '−' : '±'}${Fmt.n(n.abs())}';

/// One short "what changed" in plain words (comp-list.js shortChange).
String shortChange(Map<String, dynamic> e) {
  final kind = e.s('kind') ?? '';
  if (kind == 'content') {
    final a = wordsOf(e['before']), b = wordsOf(e['after']);
    if (a != null && b != null) {
      final cw = e.i('changed_words');
      return trc('{n} words|delta').replaceAll('{n}', signed(b - a)) +
          (cw != null && cw > 0 && (b - a).abs() != cw ? ' · ${trf('~{n} changed', {'n': Fmt.n(cw)})}' : '');
    }
    return tr('Content changed');
  }
  if (kind == 'headings' || kind == 'h1' || kind == 'schema') {
    final was = asList(e['before']) ?? const [], now = asList(e['after']) ?? const [];
    final added = now.where((x) => !was.contains(x)).length, gone = was.where((x) => !now.contains(x)).length;
    final one = kind == 'schema' ? '{n} structured data type' : '{n} heading';
    final other = kind == 'schema' ? '{n} structured data types' : '{n} headings';
    final bits = [if (added > 0) '+${many(added, one, other)}', if (gone > 0) '−${many(gone, one, other)}'];
    return bits.isEmpty ? tr('Same items, new order.') : bits.join(', ');
  }
  if (kind.startsWith('rank_')) {
    final depth = e.i('depth') ?? 10;
    final from = kind == 'rank_new' ? '>${Fmt.n(depth)}' : '#${Fmt.n(e.n('from'))}';
    final to = kind == 'rank_lost' ? '>${Fmt.n(depth)}' : '#${Fmt.n(e.n('to'))}';
    return '$from → $to';
  }
  if (kind.startsWith('ai_')) return tr(kind == 'ai_cited' ? 'Now cited in the AI Overview' : 'No longer cited in the AI Overview');
  if (kind == 'new_page' || kind == 'page_gone') {
    final w = e.m('page').i('words');
    return w != null && w > 0 ? many(w, '{n} word', '{n} words') : '';
  }
  if (kind == 'redirect' && known(e['after'])) return '→ ${urlPath(e.s('after'))}';
  return kindWord(kind);
}

// ---- detail widgets ---------------------------------------------------------------------------------------------

/// "Before / After" lines, or "Taken out / Added" for lists, or words from → to (comp-list.js changeDetail).
class ChangeDetail extends StatelessWidget {
  const ChangeDetail(this.e, {super.key});
  final Map<String, dynamic> e;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final kind = e.s('kind') ?? '';
    Widget line(String label, String? text, {bool was = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 76, child: Text(label, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600))),
            Expanded(
              child: Text(
                text == null || text.isEmpty ? tr('Empty') : text,
                style: TextStyle(fontSize: 13.5, color: text == null || text.isEmpty ? c.muted : (was ? c.text2 : c.text), decoration: was && text != null && text.isNotEmpty ? TextDecoration.lineThrough : null, decorationColor: c.muted),
              ),
            ),
          ]),
        );
    if (kind == 'content') {
      final a = wordsOf(e['before']), b = wordsOf(e['after']);
      if (a != null && b != null) {
        final cw = e.i('changed_words');
        final touched = cw != null && cw > 0 ? ' · ${cw < 15 ? trf(cw == 1 ? 'small edit, {n} word' : 'small edit, {n} words', {'n': Fmt.n(cw)}) : trf('~{n} words changed', {'n': Fmt.n(cw)})}' : '';
        return Text(trf('{from} → {to} words', {'from': Fmt.n(a), 'to': Fmt.n(b)}) + touched, style: TextStyle(fontSize: 13.5, color: c.text, fontFeatures: const [FontFeature.tabularFigures()]));
      }
    }
    final was = asList(e['before']), now = asList(e['after']);
    if (was != null || now != null) {
      final before = was ?? const <String>[], after = now ?? const <String>[];
      final added = after.where((x) => !before.contains(x)).toList(), gone = before.where((x) => !after.contains(x)).toList();
      if (added.isEmpty && gone.isEmpty) return Text(tr('Same items, new order.'), style: TextStyle(color: c.text2, fontSize: 13));
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (gone.isNotEmpty) line(tr('Taken out'), gone.join(' · '), was: true),
        if (added.isNotEmpty) line(tr('Added'), added.join(' · ')),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      line(tr('Before'), e.s('before'), was: true),
      line(tr('After'), e.s('after')),
    ]);
  }
}

String aDate(Object? v) {
  final s = v.str;
  if (s == null || s.isEmpty) return '';
  final day = s.length >= 10 ? s.substring(0, 10) : s;
  return Day.valid(day) ? Fmt.day(day) : s;
}

/// A tappable address, opening the page in the browser.
class LinkText extends StatelessWidget {
  const LinkText(this.url, {super.key, this.text});
  final String url;
  final String? text;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => openLink(url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(text ?? shortUrl(url), style: TextStyle(color: c.blueText, fontSize: 13, fontWeight: FontWeight.w500)),
        ),
      ),
    );
  }
}

/// Every known fact of one of their pages (comp-list.js pageDetails); unknown facts are left out, never 0.
List<Widget> pageFactRows(BuildContext context, Map<String, dynamic> p) {
  final c = C.of(context);
  Widget? row(String label, Object? value) {
    if (value == null || value == '') return null;
    return FactRow(tr(label), value is Widget ? value : Text('$value'));
  }

  String? count(Object? v) => v is num ? Fmt.n(v) : null;
  Widget? tags(Object? list) {
    final l = list is List ? list : const [];
    if (l.isEmpty) return null;
    return Wrap(spacing: 6, runSpacing: 4, children: [
      for (final x in l)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(6)),
          child: Text('$x', style: TextStyle(fontSize: 12, color: c.text2)),
        ),
    ]);
  }

  final headings = p.l('headings');
  final total = p.i('headings_total') ?? headings.length;
  final outline = headings.isEmpty
      ? null
      : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final h in headings)
            if (h is List && h.length >= 2)
              Padding(
                padding: EdgeInsets.only(left: '${h[0]}'.toLowerCase() == 'h3' ? 12 : ('${h[0]}'.toLowerCase() == 'h4' ? 24 : 0), bottom: 3),
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${'${h[0]}'.toUpperCase()}  ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.muted)),
                  TextSpan(text: '${h[1]}'),
                ])),
              ),
          if (total > headings.length) Text(trf('First {n} of {total}.', {'n': Fmt.n(headings.length), 'total': Fmt.n(total)}), style: TextStyle(fontSize: 12, color: c.text2)),
        ]);
  final title = p.s('title');
  final desc = p.s('description');
  final images = p.i('images');
  final noAlt = p.i('images_no_alt') ?? 0;
  final reader = p['read_with'] == 'firecrawl' ? tr('Firecrawl') : (p.b('js_only') ? tr('Browser (needs JavaScript)') : '');
  final qs = p.l('questions');
  final lastChanged = p.s('last_changed');
  return [
    row('Title', known(title) ? '$title · ${many(title!.length, '{n} character', '{n} characters')}' : null),
    row('Meta description', known(desc) ? '$desc · ${many(desc!.length, '{n} character', '{n} characters')}' : null),
    row('Main heading (H1)', p.l('h1').isEmpty ? null : p.l('h1').join('\n')),
    row('Headings', outline),
    row('Questions in headings', qs.isEmpty ? null : qs.map((q) => '• $q').join('\n')),
    row('Words', count(p['words'])),
    row('Characters', count(p['characters'])),
    row('Images', images == null ? null : '${Fmt.n(images)}${noAlt > 0 ? ' ${trf('({n} without alt text)', {'n': Fmt.n(noAlt)})}' : ''}'),
    row('Videos', count(p['videos'])),
    row('Tables', count(p['tables'])),
    row('Lists', count(p['lists'])),
    row('Forms', count(p['forms'])),
    row('Internal links', count(p['internal_links'])),
    row('External links', count(p['external_links'])),
    row('Structured data', tags(p['schema'])),
    row('Language', p.s('lang')),
    row('Languages (hreflang)', tags(p['hreflang'])),
    row('Preferred address (canonical)', known(p['canonical']) ? LinkText(p.s('canonical')!) : null),
    row('Instructions to search engines', p.s('robots')),
    row('Answer code', count(p['status'])),
    row('Published (page says)', aDate(p['published'])),
    row('Updated (page says)', aDate(p['modified'])),
    row('Sitemap date', aDate(p['sitemap_date'])),
    row('First archived', aDate(p['first_archived'])),
    row('First found', aDate(p['first_seen'])),
    row('Last edit seen', known(lastChanged) ? aDate(lastChanged) : (known(p['last_read']) ? tr('None since the first read') : null)),
    row('Last read', aDate(p['last_read'])),
    row('Changes seen', count(p['edits'])),
    row('Read with', reader),
  ].whereType<Widget>().toList();
}

/// Every known fact of a ranking move or an AI Overview row (comp-list.js moveDetails).
List<Widget> moveFactRows(BuildContext context, Map<String, dynamic> e) {
  final kind = e.s('kind') ?? '';
  final depth = e.i('depth');
  final mine = e.m('mine');
  Widget? row(String label, Object? value) {
    if (value == null || value == '') return null;
    return FactRow(tr(label), value is Widget ? value : Text('$value'));
  }

  String? place(Object? n) => n is num ? '#${Fmt.n(n)}' : null;
  final engine = e.s('engine'), tool = e.s('tool');
  return [
    row('Keyword', e.s('keyword')),
    row('Their page', known(e['url']) ? LinkText(e.s('url')!) : null),
    row('Title in results', e.s('title')),
    row('Was', kind == 'rank_new' ? tr('Not in the results checked') : place(e['from'])),
    row('Now', kind == 'rank_lost' ? tr('Not in the results checked') : place(e['to'])),
    row(
      'Your position',
      mine.isEmpty
          ? null
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(posText(mine.n('position'), depth ?? 100)),
              if (known(mine['url'])) LinkText(mine.s('url')!),
            ]),
    ),
    row('Search engine', known(engine) ? Row(mainAxisSize: MainAxisSize.min, children: [BrandLogo(engineName(engine), size: 14), const SizedBox(width: 6), Text(engineName(engine))]) : null),
    row('Tool', known(tool) ? Row(mainAxisSize: MainAxisSize.min, children: [if (hasBrandLogo(tool!)) Padding(padding: const EdgeInsets.only(right: 6), child: BrandLogo(tool, size: 14)), Text(tool)]) : null),
    row('Country', known(e['country']) ? Row(mainAxisSize: MainAxisSize.min, children: [Flag(e.s('country')), const SizedBox(width: 6), Text(e.s('country')!.toUpperCase())]) : null),
    row('Language', e.s('language')),
    row('Device', known(e['device']) ? deviceWord(e.s('device')) : null),
    row('Location', e.s('location')),
    row('Results checked', depth == null ? null : Fmt.n(depth)),
    row('Checked', aDate(e['at'])),
  ].whereType<Widget>().toList();
}

/// Engine and tool as small logos (COMP.toolLogos).
class ToolLogos extends StatelessWidget {
  const ToolLogos({super.key, this.engine, this.tool, this.size = 14});
  final String? engine, tool;
  final double size;
  @override
  Widget build(BuildContext context) {
    final names = [if (known(engine)) engineName(engine), if (known(tool)) tool!];
    if (names.isEmpty) return const SizedBox.shrink();
    return Semantics(
      label: names.join(', '),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (final n in names)
          Padding(padding: const EdgeInsets.only(right: 3), child: hasBrandLogo(n) ? BrandLogo(n, size: size) : Text(n, style: TextStyle(fontSize: 11.5, color: C.of(context).text2))),
      ]),
    );
  }
}

/// A position in "you" blue or "them" purple ("#3", or ">10" in grey when not found).
class PosText extends StatelessWidget {
  const PosText(this.n, {super.key, this.depth, this.you = false, this.size = 17});
  final num? n;
  final num? depth;
  final bool you;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Text(
      posText(n, depth),
      semanticsLabel: n == null ? tr('Not in the results checked') : null,
      style: TextStyle(fontSize: n == null ? size - 3 : size, fontWeight: FontWeight.w700, color: n == null ? c.muted : (you ? c.blueText : c.themText), fontFeatures: const [FontFeature.tabularFigures()]),
    );
  }
}

/// A section heading inside a detail page.
class SubHead extends StatelessWidget {
  const SubHead(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
      );
}

/// An icon + text line (the reading notes), toned by kind.
class ToneLine extends StatelessWidget {
  const ToneLine(this.kind, this.text, {super.key, this.spin = false});
  final String kind; // warn info crit good
  final String text;
  final bool spin;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (icon, col) = switch (kind) {
      'warn' => (LucideIcons.triangleAlert, c.warn),
      'crit' => (LucideIcons.octagonAlert, c.down),
      'good' => (LucideIcons.circleCheck, c.up),
      _ => (LucideIcons.info, c.text2),
    };
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: spin ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.blue)) : Icon(icon, size: 15, color: col),
      ),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4))),
    ]);
  }
}

/// Safe reads of a server answer's fields (a Map's values are `dynamic`, which the toolkit's Json getters can't reach).
extension CJ on Map<String, dynamic> {
  String? s(String k) => (this[k] as Object?).str;
  int? i(String k) => (this[k] as Object?).integer;
  num? n(String k) => (this[k] as Object?).number;
  bool b(String k) => this[k] == true;
  Map<String, dynamic> m(String k) => (this[k] as Object?).map;
  List<dynamic> l(String k) => (this[k] as Object?).list;
  List<Map<String, dynamic>> ms(String k) => [for (final x in l(k)) (x as Object?).map];
}

/// Any value as a map (list items).
Map<String, dynamic> asMap(Object? v) => v.map;
