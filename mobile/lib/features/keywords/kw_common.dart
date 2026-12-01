import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';

/// What every Keywords screen shares, read the same way as the web's design/mockups/keywords-real.js: the engines, a
/// keyword row and its engine views (seo/serp/rankings.py), and the one rule for Up and Down (seo/serp/moves.py).

const kwEngines = [('google', 'Google'), ('duckduckgo', 'DuckDuckGo'), ('bing', 'Bing'), ('yandex', 'Yandex')];
const ownTool = {'google': 'Search Console', 'bing': 'Bing Webmaster', 'yandex': 'Yandex Webmaster'};
const autoBy = 'Automatic'; // seo/serp/auto_ddg.py: the daily DuckDuckGo check
const oldDays = 14; // store.MAIN_MAX_AGE_DAYS

String engineName(String id) => kwEngines.firstWhere((e) => e.$1 == id, orElse: () => (id, id)).$2;

/// The ranking list and the tools, asked once and shared by every Keywords screen (the web asks GET rankings for every site
/// and keeps the picked site's rows).
final rankingsReq = Req('rankings');
final toolsReq = Req('tools');

/// One engine's view of a keyword (rankings.engine_view).
class KwView {
  KwView(this.raw);
  final Map<String, Object?> raw;
  Map<String, Object?>? get main => raw['main'] is Map ? (raw['main'] as Map).cast<String, Object?>() : null;
  String? get move => raw['move'] as String?;
  num? get was => raw['was'].number;
  num? get change => raw['change'].number;
  String? get changeNote => raw['change_note'] as String?;
  num? get own => raw['own'].number;
  num? get impressions => raw['impressions'].number;
  List<Map<String, Object?>> get trend => [for (final x in raw['trend'].list) x.map];
  List<Map<String, Object?>> get history => [for (final x in raw['history'].list) x.map];
  List<Map<String, Object?>> get away => [for (final x in raw['away'].list) x.map];
  List<Map<String, Object?>> get others => [for (final x in raw['others'].list) x.map];
  List<Map<String, Object?>> get suspects => [for (final x in raw['suspects'].list) x.map];
  Map<String, Object?>? get disagree => raw['disagree'] is Map ? (raw['disagree'] as Map).cast<String, Object?>() : null;
  bool get urlChanged => raw['url_changed'] == true;

  /// The position a chip counts: only a check that read every result.
  num? get good => main?['status'] == 'ok' ? main!['p'].number : null;

  /// "Not ranked": a check that read every result and didn't find the site. Never a keyword not checked yet.
  bool get notRanked => main?['status'] == 'ok' && main!['p'] == null;
  bool get goesUp => move == 'up' || move == 'new';
  bool get goesDown => move == 'down' || move == 'lost';

  /// +1 entered the top 10, −1 left it (rankings.top10_step).
  int get top10Step {
    if (move == null) return 0;
    final now = main?['p'].number, w = was;
    final inNow = now != null && now <= 10, inThen = w != null && w <= 10;
    return (inNow && !inThen ? 1 : 0) - (inThen && !inNow ? 1 : 0);
  }

  bool known() => main != null || away.isNotEmpty || own != null;
}

/// One tracked keyword on one site (rankings.rows).
class KwRow {
  KwRow(this.raw);
  final Map<String, Object?> raw;
  String get id => '${raw['id']}';
  int get keywordId => raw['keyword_id'].integer ?? 0;
  int get siteId => raw['site_id'].integer ?? 0;
  String get site => raw['site'].str ?? '';
  String get keyword => raw['keyword'].str ?? '';
  String get country => raw['country'].str ?? '';
  String get language => raw['language'].str ?? '';
  String? get page => raw['page'] as String?;
  String? get gscPage => raw['gsc_page'] as String?;
  num? get impressionsGoogle => raw['impressions'].number ?? raw['volume'].number;
  String get aiState => raw['ai'].map['state'].str ?? 'not-captured';
  bool get twoPages => raw['two_pages'] == true;
  bool get otherSpellings => raw['other_spellings'] == true;
  Map<String, Object?>? get volume => raw['search_volume'] is Map ? (raw['search_volume'] as Map).cast<String, Object?>() : null;
  Map<String, Object?>? get gscMove => raw['gsc_move'] is Map ? (raw['gsc_move'] as Map).cast<String, Object?>() : null;
  List<num> get gscDaily => [for (final x in raw['gsc_daily'].list) ?x.map['p'].number];
  Map<String, Object?>? get checking => raw['checking'] is Map ? (raw['checking'] as Map).cast<String, Object?>() : null;

  /// Search Console's position in the keyword's own country, when Google has it there.
  Map<String, Object?>? get ownCountry {
    final o = raw['own_country'];
    return o is Map && o['position'] != null ? o.cast<String, Object?>() : null;
  }

  KwView view(String e) => KwView(raw['engines'].map[e].map);

  /// Each engine's own numbers only: Google's impressions are Search Console's, Bing's and Yandex's their webmaster tools'.
  num? impressionsOf(String e) => e == 'google' ? impressionsGoogle : (ownTool.containsKey(e) ? view(e).impressions : null);

  /// The other pages of mine that show for it (Search Console's, then any our last Google check found).
  List<Map<String, Object?>> get otherPages {
    String trim(String s) => s.endsWith('/') ? s.substring(0, s.length - 1) : s;
    return [
      for (final p in raw['pages'].list)
        if (!(p.map['url'].str ?? '').contains('?') && (page == null || trim(p.map['url'].str ?? '') != trim(page!))) p.map,
    ];
  }
}

/// Rows of the picked site (null = every site).
List<KwRow> rowsOf(Object? data, String? host) => [
      for (final r in data.map['rows'].list)
        if (host == null || r.map['site'] == host) KwRow(r.map),
    ];

/// An engine nothing is known about is never named on screen; Google always shows.
List<(String, String)> shownEngines(List<KwRow> rows) => [
      for (final e in kwEngines)
        if (e.$1 == 'google' || rows.any((r) => r.view(e.$1).known())) e,
    ];

/// The engines the Refresh sheet offers: those shown, and those a connected tool can search.
List<(String, String)> offeredEngines(List<KwRow> rows, List<Map<String, Object?>> tools) => [
      for (final e in kwEngines)
        if (e.$1 == 'google' || rows.any((r) => r.view(e.$1).known()) || tools.any((t) => t['connected'] == true && t['engines'].list.contains(e.$1))) e,
    ];

/// The app's one choice of ranking (rank-trends.js RankSource): Search Console ('gsc', the default) or our checks.
class RankSourceChoice extends Notifier<String> {
  static const _key = 'kw-rank-source';
  @override
  String build() => ref.read(prefsProvider).getString(_key) == 'checks' ? 'checks' : 'gsc';
  void set(String v) {
    state = v;
    ref.read(prefsProvider).setString(_key, v);
  }
}

final rankSourceProvider = NotifierProvider<RankSourceChoice, String>(RankSourceChoice.new);

/// Up / Down for chips and filters: Search Console's gsc_move on Google when it's the chosen ranking, else our checks'.
int movedOf(KwRow row, String e, String src) {
  if (e == 'google' && src == 'gsc') {
    final k = row.gscMove?['kind'];
    return k == 'up' || k == 'new' ? 1 : (k == 'down' || k == 'lost' ? -1 : 0);
  }
  final v = row.view(e);
  return v.goesUp ? 1 : (v.goesDown ? -1 : 0);
}

/// A check's age the web's way: "just now" for 2 minutes, then minutes, hours, days.
String ageWords(num? days) {
  if (days == null) return tr('never');
  final minutes = days * 1440;
  if (minutes < 2) return tr('just now');
  if (minutes < 60) return '${minutes.round()} min';
  if (days < 1) return '${(days * 24).round().clamp(1, 24)} h';
  return '${days.round()} ${Words.lang == 'fr' ? 'j' : 'd'}';
}

/// A position as the web's badge says it: "3", ">10" past the depth checked, "?" when the check couldn't read every result.
String posText(Map<String, Object?>? m) {
  if (m == null) return '—';
  final p = m['p'].number;
  if (p != null) return Fmt.pos(p);
  if (m['status'] == 'suspect') return '?';
  return '>${m['depth'] ?? 10}';
}

/// The path of an address ("Home page" for "/"), as the cards show a page.
String shortPath(String? url) {
  if (url == null || url.isEmpty) return '';
  final u = Uri.tryParse(url);
  if (u == null) return url;
  var p = Uri.decodeFull(u.path + (u.hasQuery ? '?${u.query}' : ''));
  if (p.isEmpty) p = '/';
  return p;
}

String pageLabel(String? url) {
  final p = shortPath(url);
  return p == '/' ? tr('Home page') : p;
}

String dec1(num? v) => v == null ? '—' : Fmt.n((v * 10).round() / 10, decimals: (v * 10).round() % 10 == 0 ? 0 : 1);

/// A server sentence is English: each one is translated when known, and stays readable when not.
String sentences(String text) => text.split(RegExp(r'(?<=\.)\s+')).map(tr).join(' ');

/// A fresh token for a refresh run, so a double tap starts it once.
String runToken() {
  final now = DateTime.now().microsecondsSinceEpoch;
  return '${now.toRadixString(16)}${(now * 7919 % 1000003).toRadixString(16)}abcdef0123';
}

/// A thin "you"/"them" coloured hint is never colour alone: callers pair it with words.
extension KwColors on BuildContext {
  bool get dark => Theme.of(this).brightness == Brightness.dark;
}
