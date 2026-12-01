import 'dart:convert';
import 'dart:math' as math;

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';

/// The Competitors list's rules, ported from the web (design/mockups/comp-summary.js, comp-list.js, comp-reading.js):
/// what a blank means, how changes group into one row per competitor page, the words for each kind of change.

/// Typed reads of server answers. The toolkit's Json extension is on Object?, so it doesn't apply to a `dynamic`
/// receiver (that call fails at run time): maps here are `Map<String, Object?>`, read with .m and .l.
extension JsonTyped on Object? {
  Map<String, Object?> get m => this is Map ? (this as Map).cast<String, Object?>() : const {};
  List<Object?> get l => this is List ? (this as List).cast<Object?>() : const [];
}

Map<String, Object?> asMap(Object? x) => x.m;

/// A competitor's name to show: its home-page name when the server has one, else its host (COMP display || host).
String nameOf(Map<String, Object?> c) {
  final d = c['display'].str;
  return (d == null || d.isEmpty) ? (c['host'].str ?? '') : d;
}

/// "{n} page" / "{n} pages", French singular for 0 and 1 as the web's many().
String plural(num n, String one, String many) => trf((Words.lang == 'fr' ? n < 2 : n == 1) ? one : many, {'n': Fmt.n(n)});

const engineNames = {'google': 'Google', 'duckduckgo': 'DuckDuckGo', 'bing': 'Bing', 'yandex': 'Yandex'};
String engineName(String? id) => engineNames[id] ?? (id ?? '');

/// How long ago, as the web's COMP.ago ("3 h ago", "2 d ago", "il y a 3 h").
String agoShort(String? iso) {
  if (iso == null || iso.isEmpty) return '—';
  final t = DateTime.tryParse(iso);
  if (t == null) return iso;
  final minutes = math.max(0, DateTime.now().difference(t).inMinutes);
  final fr = Words.lang == 'fr';
  final word = minutes < 1
      ? (fr ? "à l'instant" : 'just now')
      : minutes < 60
          ? '$minutes min'
          : minutes < 2880
              ? '${(minutes / 60).round()} h'
              : minutes < 86400
                  ? '${(minutes / 1440).round()} ${fr ? 'j' : 'd'}'
                  : '${(minutes / 43200).round()} ${fr ? 'mois' : 'mo'}';
  if (minutes < 1) return word;
  return fr ? 'il y a $word' : '$word ago';
}

/// A day from a timestamp, in the person's language ("29 Nov 2026").
String dateOnly(String? iso) {
  if (iso == null || iso.length < 10) return '';
  final t = DateTime.tryParse(iso);
  if (t == null) return iso;
  return Fmt.day(Day.iso(t.toLocal()));
}

/// "/path?query" of an address, as COMP.changePath.
String pathOf(String? url) {
  if (url == null || url.isEmpty) return '';
  final u = Uri.tryParse(url);
  if (u == null || u.host.isEmpty) return shortUrl(url);
  final p = '${u.path}${u.hasQuery ? '?${u.query}' : ''}';
  return p.isEmpty ? '/' : p;
}

String shortUrl(String? url) {
  final s = (url ?? '').replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
  return s.isEmpty ? '/' : s;
}

/// A title saved as question marks says nothing (COMP.readable).
String readable(String? text) {
  final s = text ?? '';
  if (RegExp(r'\?{2,}').hasMatch(s) && '?'.allMatches(s).length > s.replaceAll(RegExp(r'[\s?]'), '').length) return '';
  return s;
}

/// A position, or ">depth" when not in the results checked.
String posText(num? n, [num? depth]) => n == null ? '>${Fmt.n(depth ?? 10)}' : '#${Fmt.n(n)}';

// ---- kinds of change (comp-list.js KINDS, TIMELINE_FILTERS) ----------------------------------------------------

const kindWords = {
  'title': 'Title changed', 'meta': 'Meta description changed', 'h1': 'Main heading changed', 'headings': 'Subheadings changed',
  'canonical': 'Canonical changed', 'robots': 'Indexing changed', 'schema': 'Structured data changed', 'content': 'Content changed',
  'search_title': 'Search title changed', 'new_page': 'New page', 'page_gone': 'Page removed', 'redirect': 'Moved to another address',
  'rank_new': 'Started ranking for', 'rank_lost': 'Stopped ranking for', 'rank_up': 'Moved up on', 'rank_down': 'Moved down on',
  'ai_cited': 'Cited in AI Overview for', 'ai_dropped': 'Dropped from AI Overview for',
};
String kindWord(String kind) => tr(kindWords[kind] ?? kind);

const editKinds = ['title', 'meta', 'h1', 'headings', 'canonical', 'robots', 'schema', 'content', 'search_title', 'redirect'];

/// The Changes kinds on the cards screen (BENCH_KINDS over TIMELINE_FILTERS): id, label, the kinds it holds (null = all).
const benchKinds = <(String, String, List<String>?)>[
  ('all', 'All', null),
  ('new', 'Added', ['new_page']),
  ('edits', 'Edited|pages', editKinds),
  ('gone', 'Removed|pages', ['page_gone']),
  ('rank', 'Rankings', ['rank_new', 'rank_lost', 'rank_up', 'rank_down']),
  ('ai', 'AI Overview', ['ai_cited', 'ai_dropped']),
];

/// A label with a "|context" part: the part before the bar.
String tag(String s) => tr(s).split('|').first;

const benchDays = <(int, String)>[(7, '7 days'), (30, '30 days'), (90, '3 months'), (365, '1 year')];

bool isMoveKind(String k) => k.startsWith('rank_') || k.startsWith('ai_');

List<String>? asList(Object? value) {
  if (value is List) return [for (final x in value) _item(x)].where((s) => s.isNotEmpty).toList();
  if (value is! String || !RegExp(r'^\s*\[').hasMatch(value)) return null;
  try {
    final parsed = jsonDecode(value);
    return parsed is List ? [for (final x in parsed) _item(x)].where((s) => s.isNotEmpty).toList() : null;
  } catch (_) {
    return null;
  }
}

String _item(Object? x) {
  final v = x is List && x.isNotEmpty ? x.last : x;
  return v is String ? v : jsonEncode(v);
}

int? wordsOf(Object? v) {
  final m = RegExp(r'^(\d+) words$').firstMatch('${v ?? ''}');
  return m == null ? null : int.parse(m.group(1)!);
}

String _signed(int n) => '${n > 0 ? '+' : n < 0 ? '−' : '±'}${Fmt.n(n.abs())}';

/// One short "what changed" (comp-list.js shortChange).
String shortChange(Map<String, Object?> e) {
  final kind = e['kind'].str ?? '';
  if (kind == 'content') {
    final a = wordsOf(e['before']), b = wordsOf(e['after']);
    if (a != null && b != null) {
      final cw = e['changed_words'].integer;
      return tag(trf('{n} words|delta', {'n': _signed(b - a)})) + (cw != null && cw > 0 && (b - a).abs() != cw ? ' · ${trf('~{n} changed', {'n': Fmt.n(cw)})}' : '');
    }
    return tr('Content changed');
  }
  if (kind == 'headings' || kind == 'h1' || kind == 'schema') {
    final was = asList(e['before']) ?? const [], now = asList(e['after']) ?? const [];
    final added = now.where((x) => !was.contains(x)).length, gone = was.where((x) => !now.contains(x)).length;
    final noun = kind == 'schema' ? ('{n} structured data type', '{n} structured data types') : ('{n} heading', '{n} headings');
    final bits = [if (added > 0) '+${plural(added, noun.$1, noun.$2)}', if (gone > 0) '−${plural(gone, noun.$1, noun.$2)}'];
    return bits.isEmpty ? tr('Same items, new order.') : bits.join(', ');
  }
  final depth = e['depth'].integer ?? 10;
  if (kind.startsWith('rank_')) {
    return '${kind == 'rank_new' ? '>${Fmt.n(depth)}' : '#${Fmt.n(e['from'].number)}'} → ${kind == 'rank_lost' ? '>${Fmt.n(depth)}' : '#${Fmt.n(e['to'].number)}'}';
  }
  if (kind.startsWith('ai_')) return tr(kind == 'ai_cited' ? 'Now cited in the AI Overview' : 'No longer cited in the AI Overview');
  if (kind == 'new_page' || kind == 'page_gone') {
    final w = e['page'].m['words'].integer;
    return w != null && w > 0 ? plural(w, '{n} word', '{n} words') : '';
  }
  if (kind == 'redirect' && e['after'].str != null) return '→ ${pathOf(e['after'].str)}';
  return kindWord(kind);
}

/// Before and after of one page edit, as lines (comp-list.js changeDetail): (label, text) pairs, or a single sentence.
List<(String label, String text)> changeLines(Map<String, Object?> e) {
  final kind = e['kind'].str ?? '';
  if (kind == 'content') {
    final a = wordsOf(e['before']), b = wordsOf(e['after']);
    if (a != null && b != null) {
      final cw = e['changed_words'].integer;
      final touched = cw != null && cw > 0
          ? ' · ${cw < 15 ? trf(cw == 1 ? 'small edit, {n} word' : 'small edit, {n} words', {'n': Fmt.n(cw)}) : trf('~{n} words changed', {'n': Fmt.n(cw)})}'
          : '';
      return [('', trf('{from} → {to} words', {'from': Fmt.n(a), 'to': Fmt.n(b)}) + touched)];
    }
  }
  final was = asList(e['before']), now = asList(e['after']);
  if (was != null || now != null) {
    final before = was ?? const [], after = now ?? const [];
    final added = after.where((x) => !before.contains(x)).toList(), gone = before.where((x) => !after.contains(x)).toList();
    if (added.isEmpty && gone.isEmpty) return [('', tr('Same items, new order.'))];
    return [if (gone.isNotEmpty) (tr('Taken out'), gone.join(' · ')), if (added.isNotEmpty) (tr('Added'), added.join(' · '))];
  }
  String v(Object? x) => (x == null || '$x'.isEmpty) ? tr('Empty') : '$x';
  return [(tr('Before'), v(e['before'])), (tr('After'), v(e['after']))];
}

// ---- stories: one row per competitor page (comp-summary.js storiesOf) ----------------------------------------------

const _lead = ['new_page', 'page_gone', 'redirect', 'content', 'title', 'h1', 'headings', 'search_title', 'rank_new', 'rank_lost', 'rank_up', 'rank_down', 'ai_cited', 'ai_dropped', 'canonical', 'robots', 'meta', 'schema'];
int leadRank(Map<String, Object?> e) {
  final i = _lead.indexOf(e['kind'].str ?? '');
  return (i < 0 ? _lead.length : i) + (e['minor'].yes ? _lead.length : 0);
}

String pageKey(String? url) => (url ?? '')
    .replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^www\.', caseSensitive: false), '')
    .replaceFirst(RegExp(r'[?#].*$'), '')
    .replaceFirst(RegExp(r'/+$'), '')
    .toLowerCase();

const out = 1000; // "not in the results checked"

/// One keyword's move over the period: where it started and where it is now, and me beside them.
class NetMove {
  NetMove(this.e, this.from, this.to, this.mine, this.side, this.dir, this.size, this.flips);
  final Map<String, Object?> e;
  final int from, to, mine, side, dir, size, flips;
}

List<NetMove> netMoves(List<Map<String, Object?>> all) {
  final by = <String, List<Map<String, Object?>>>{};
  for (final e in all.where((e) => (e['kind'].str ?? '').startsWith('rank_'))) {
    final k = '${e['keyword_id'] ?? e['keyword']}|${e['country'] ?? ''}|${e['engine'] ?? ''}';
    by.putIfAbsent(k, () => []).add(e);
  }
  return [
    for (final list in by.values)
      () {
        final last = list.first, first = list.last; // newest first
        final from = first['kind'] == 'rank_new' ? out : (first['from'].integer ?? out);
        final to = last['kind'] == 'rank_lost' ? out : (last['to'].integer ?? out);
        final mine = last['mine'].m['position'].integer ?? out;
        final side = mine == out && to == out ? 0 : (mine < to ? 1 : -1);
        return NetMove(last, from, to, mine, side, from == to ? 0 : (to < from ? 1 : -1), (from - to).abs(), list.length);
      }(),
  ];
}

class Story {
  Story({required this.key, required this.all, required this.lead, required this.mine, required this.nets, required this.title});
  final String key;
  final List<Map<String, Object?>> all;
  final Map<String, Object?> lead;
  final Map<String, Object?>? mine; // my page beside theirs {url, clicks, clicks_before, pair_id, site_id}
  final List<NetMove> nets;
  final String title;
  Map<String, Object?> get rival => lead['rival'].m;
  String get at => all.first['at'].str ?? '';
  int get ups => nets.where((n) => n.dir > 0).length;
  int get downs => nets.where((n) => n.dir < 0).length;
  int get ahead => nets.where((n) => n.side > 0).length;
  int get behind => nets.where((n) => n.side < 0).length;
  bool get minor => all.every((e) => e['minor'].yes);
  int get words => all.fold(0, (m, e) => math.max(m, (e['kind'] == 'new_page' ? e['page'].m['words'].integer : e['changed_words'].integer) ?? 0));
  String? get url => lead['url'].str ?? all.map((e) => e['url'].str).firstWhere((u) => u != null && u.isNotEmpty, orElse: () => null);
  bool get edited => all.any((e) => !isMoveKind(e['kind'].str ?? ''));
}

List<Story> storiesOf(List<Map<String, Object?>> events) {
  final groups = <String, List<Map<String, Object?>>>{};
  for (final e in events) {
    final url = e['url'].str;
    final key = '${e['rival'].m['id']}|${url != null && url.isNotEmpty ? 'u:${pageKey(url)}' : 'k:${e['kind']}'}';
    groups.putIfAbsent(key, () => []).add(e);
  }
  return [
    for (final g in groups.entries)
      () {
        final all = g.value;
        final lead = all.reduce((best, e) => leadRank(e) < leadRank(best) ? e : best);
        Map<String, Object?>? mine;
        for (final e in all) {
          if (e['my_page'].m['pair_id'] != null) {
            mine = e['my_page'].m;
            break;
          }
        }
        if (mine == null) {
          final withMine = all.where((e) => e['my_page'] is Map).toList()
            ..sort((a, b) => (b['my_page'].m['clicks'].number ?? -1).compareTo(a['my_page'].m['clicks'].number ?? -1));
          if (withMine.isNotEmpty) mine = withMine.first['my_page'].m;
        }
        final pageEdit = all.where((e) => !isMoveKind(e['kind'].str ?? '')).firstOrNull;
        var title = readable(pageEdit?['page'].m['title'].str);
        if (title.isEmpty) title = readable(all.map((e) => e['title'].str).firstWhere((x) => x != null && x.isNotEmpty, orElse: () => null));
        return Story(key: g.key, all: all, lead: lead, mine: mine, nets: netMoves(all), title: title);
      }(),
  ];
}

/// The weight order: what my page brings, edited before moved, most text, most behind, most moves, newest.
int byWeight(Story a, Story b) {
  int c;
  if ((c = (b.mine?['clicks'].number ?? -1).compareTo(a.mine?['clicks'].number ?? -1)) != 0) return c;
  if ((c = (b.edited ? 1 : 0) - (a.edited ? 1 : 0)) != 0) return c;
  if ((c = b.words - a.words) != 0) return c;
  if ((c = b.behind - a.behind) != 0) return c;
  if ((c = (b.ups + b.downs) - (a.ups + a.downs)) != 0) return c;
  return b.at.compareTo(a.at);
}

int byDate(Story a, Story b) => b.at.compareTo(a.at);

/// New and removed pages first, the longest first, then the newest (the "other pages" group's own order).
int byNews(Story a, Story b) {
  int c;
  if ((c = (leadRank(a.lead) < 2 ? 0 : 1) - (leadRank(b.lead) < 2 ? 0 : 1)) != 0) return c;
  if ((c = b.words - a.words) != 0) return c;
  return b.at.compareTo(a.at);
}

const _editWords = {'title': 'title', 'h1': 'main heading', 'headings': 'subheadings', 'meta': 'description', 'schema': 'structured data', 'canonical': 'canonical', 'robots': 'indexing', 'search_title': 'search title'};

/// What happened, in a word or two (comp-summary.js whatLine): (words, tone: 'up' | 'down' | 'new' | 'gone' | 'ai' | '').
List<(String, String)> whatLine(Story s) {
  final kinds = s.all.map((e) => e['kind'].str).toSet();
  final bits = <(String, String)>[];
  final life = s.all.where((e) => ['new_page', 'page_gone', 'redirect'].contains(e['kind'])).firstOrNull;
  if (life?['kind'] == 'redirect') {
    final after = life!['after'].str;
    bits.add(('${tr('Moved to another address')}${after != null ? ' → ${pathOf(after)}' : ''}', ''));
  } else if (life?['kind'] == 'new_page') {
    bits.add((tr('New page'), 'new'));
  } else if (life?['kind'] == 'page_gone') {
    bits.add((tr('Page removed'), 'gone'));
  } else if (kinds.contains('content')) {
    bits.add((tr(s.all.any((e) => e['kind'] == 'content' && !e['minor'].yes) ? 'Text rewritten' : 'Small text edit'), ''));
  } else {
    final k = kinds.firstWhere((x) => _editWords.containsKey(x), orElse: () => null);
    if (k != null) bits.add((trf('New {list}', {'list': tr(_editWords[k]!)}), ''));
  }
  final net = s.ups - s.downs;
  if (s.nets.isNotEmpty) bits.add((tr(net > 0 ? 'Rising' : net < 0 ? 'Falling' : 'Steady'), net > 0 ? 'up' : net < 0 ? 'down' : ''));
  if (s.all.any((e) => e['kind'] == 'ai_cited')) {
    bits.add((tr('Cited by AI'), 'ai'));
  } else if (s.all.any((e) => e['kind'] == 'ai_dropped')) {
    bits.add((tr('Dropped by AI'), 'ai'));
  }
  return bits.take(2).toList();
}

/// The country, device… every move in view shares (moveCommon), said once over the list.
String? moveCommonLine(List<Map<String, Object?>> rows) {
  final moves = rows.where((e) => isMoveKind(e['kind'].str ?? '')).toList();
  if (moves.length < 2) return null;
  bool same(String Function(Map<String, Object?>) of) {
    final v = moves.map(of).toSet();
    return v.length == 1 && !v.contains('');
  }

  final e = moves.first;
  String dev(Object? d) => tr(d == 'mobile' ? 'Mobile' : d == 'desktop' ? 'Desktop' : '${d ?? ''}');
  final bits = [
    if (same((x) => (x['country'].str ?? '').toUpperCase())) (e['country'].str ?? '').toUpperCase(),
    if (same((x) => x['device'].str ?? '')) dev(e['device']),
    if (same((x) => x['depth'].str ?? '')) trf('top {n} checked', {'n': Fmt.n(e['depth'].number)}),
    if (same((x) => '${x['engine'] ?? ''}|${x['tool'] ?? ''}')) [engineName(e['engine'].str), e['tool'].str ?? ''].where((s) => s.isNotEmpty).join(' · '),
  ];
  return bits.isEmpty ? null : '${tr('All moves:')} ${bits.join(' · ')}';
}

/// Every fact known about a competitor page (comp-list.js pageDetails), as (label, value) rows; unknown left out.
List<(String, String)> pageFacts(Map<String, Object?> p) {
  bool known(Object? v) => v != null && v != '' && !(v is List && v.isEmpty);
  String n(Object? v) => known(v) ? Fmt.n(v.number) : '';
  String date(Object? v) => known(v) ? dateOnly('$v'.length == 10 ? '${v}T00:00:00' : '$v') : '';
  final rows = <(String, String)>[
    ('Title', known(p['title']) ? '${p['title']} · ${plural('${p['title']}'.length, '{n} character', '{n} characters')}' : ''),
    ('Meta description', known(p['description']) ? '${p['description']} · ${plural('${p['description']}'.length, '{n} character', '{n} characters')}' : ''),
    ('Main heading (H1)', known(p['h1']) ? p['h1'].l.join('\n') : ''),
    ('Headings', known(p['headings']) ? [for (final h in p['headings'].l) '${'${h.l.first}'.toUpperCase()}  ${h.l.last}'].join('\n') : ''),
    ('Questions in headings', known(p['questions']) ? p['questions'].l.join('\n') : ''),
    ('Words', n(p['words'])),
    ('Characters', n(p['characters'])),
    ('Images', known(p['images']) ? '${n(p['images'])}${(p['images_no_alt'].integer ?? 0) > 0 ? ' ${trf('({n} without alt text)', {'n': Fmt.n(p['images_no_alt'].number)})}' : ''}' : ''),
    ('Videos', n(p['videos'])),
    ('Tables', n(p['tables'])),
    ('Lists', n(p['lists'])),
    ('Forms', n(p['forms'])),
    ('Internal links', n(p['internal_links'])),
    ('External links', n(p['external_links'])),
    ('Structured data', known(p['schema']) ? p['schema'].l.join(', ') : ''),
    ('Language', p['lang'].str ?? ''),
    ('Languages (hreflang)', known(p['hreflang']) ? p['hreflang'].l.join(', ') : ''),
    ('Preferred address (canonical)', p['canonical'].str ?? ''),
    ('Instructions to search engines', p['robots'].str ?? ''),
    ('Answer code', n(p['status'])),
    ('Published (page says)', date(p['published'])),
    ('Updated (page says)', date(p['modified'])),
    ('Sitemap date', date(p['sitemap_date'])),
    ('First archived', date(p['first_archived'])),
    ('First found', date(p['first_seen'])),
    ('Last edit seen', known(p['last_changed']) ? date(p['last_changed']) : (known(p['last_read']) ? tr('None since the first read') : '')),
    ('Last read', date(p['last_read'])),
    ('Changes seen', n(p['edits'])),
    ('Read with', p['read_with'] == 'firecrawl' ? tr('Firecrawl') : (p['js_only'].yes ? tr('Browser (needs JavaScript)') : '')),
  ];
  return [for (final r in rows) if (r.$2.isNotEmpty) (tr(r.$1), r.$2)];
}
