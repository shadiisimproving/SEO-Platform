import 'package:intl/intl.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../i18n/words.dart';

/// Today's words, the same rules as the web's today-live.js and today-view.js.

/// Server answers are untyped: these read them safely (extensions don't reach `dynamic`).
Map<String, dynamic> asMap(Object? x) => x.map;
List<dynamic> asList(Object? x) => x.list;
num? asNum(Object? x) => x.number;
int? asInt(Object? x) => x.integer;
String? asStr(Object? x) => x.str;

/// A sentence the server sends as an English key and its values ([key, {values}]): put into the reader's language, then
/// filled in. Without one, the stored English title goes through [oldWords] (alerts saved before the keys existed).
String say(Map<String, dynamic> row, String part) {
  final pair = asList(asMap(row['words'])[part]);
  if (pair.isEmpty) {
    if (part == 'title') return oldWords(asStr(row['title']) ?? '');
    final d = row['detail'];
    return d is String && d.isNotEmpty ? oldWords(d) : '';
  }
  final key = asStr(pair[0]) ?? '';
  final values = pair.length > 1 ? asMap(pair[1]) : const <String, dynamic>{};
  var out = tr(key);
  values.forEach((k, v) => out = out.split('{$k}').join(shownValue(row, k, v)));
  return out;
}

const _deviceWords = {'MOBILE': 'Mobile', 'DESKTOP': 'Desktop', 'TABLET': 'Tablet'};

String shownValue(Map<String, dynamic> row, String k, Object? v) {
  var shown = v is num ? Fmt.n(v) : '${v ?? ''}';
  if (k == 'segment' && asMap(row['words'])['segment_dim'] == 'device') shown = tr(_deviceWords['$v'.toUpperCase()] ?? shown);
  if (const ['a', 'b', 'was', 'now'].contains(k) && v is num && v != v.roundToDouble()) shown = Fmt.n(v, decimals: 1); // avg pos 4,2 in French
  if ((k == 'from' || k == 'to') && Day.valid(shown)) shown = Fmt.dayShort(shown); // ISO days of a leads drop (today.py _leads_drops)
  if (k == 'day' && Day.valid(shown)) shown = DateFormat('d MMMM', Words.lang == 'fr' ? 'fr_FR' : 'en_GB').format(Day.parse(shown));
  return shown;
}

/// Titles stored in English before the server sent keys (today-live.js words()).
String oldWords(String title) {
  if (Words.lang != 'fr') return title;
  RegExpMatch? m;
  RegExpMatch? hit(String re) => m = RegExp(re).firstMatch(title);
  if (hit(r'^Clarity data lost in (\d+) h$') != null) return 'Données Clarity perdues dans ${m![1]} h';
  if (hit(r'^(.+): the security certificate expires on (.+)$') != null) return '${m![1]} : le certificat de sécurité expire le ${_isoDay(m![2]!)}';
  if (hit(r'^(.+): the security certificate has expired$') != null) return '${m![1]} : le certificat de sécurité a expiré';
  if (hit(r'^(.+): the domain name expires on (.+)$') != null) return '${m![1]} : le nom de domaine expire le ${_isoDay(m![2]!)}';
  if (hit(r'^(.+): the domain name has expired$') != null) return '${m![1]} : le nom de domaine a expiré';
  if (hit(r'^(.+): health fell from (\d+) to (\d+)$') != null) return '${m![1]} : la santé est passée de ${m![2]} à ${m![3]}';
  if (hit(r'^(.+) stopped working on (\d+) sites$') != null) return '${m![1]} ne fonctionne plus sur ${m![2]} sites';
  if (hit(r'^(.+) stopped working$') != null) return '${m![1]} ne fonctionne plus';
  if (hit(r'^(.+): −(\d+)% Google clicks$') != null || hit(r'^(.+) lost (\d+)% of its Google clicks$') != null) return '${m![1]} : −${m![2]} % de clics Google';
  if (hit(r'^(?:Week on week|Last 7 days against the 7 before): (.+)$') != null) return 'Semaine sur semaine : ${m![1]}';
  if (hit(r'^(?:~(\d+) clicks/month|About (\d+) clicks a month) at stake(?:\. See Search → Insights\.)?$') != null) return '~${m![1] ?? m![2]} clics/mois en jeu';
  if (hit(r'^A background job stopped: (.+)$') != null) return "Une tâche de fond s'est arrêtée : ${m![1]}";
  return tr(title);
}

String _isoDay(String s) => Day.valid(s) ? Fmt.day(s) : s;

/// "a: b" in English, "a : b" in French.
String get colon => Words.lang == 'fr' ? ' : ' : ': ';

/// "1 Nov" in the reader's language.
String dayShort(String? iso) => iso != null && Day.valid(iso) ? Fmt.dayShort(iso) : (iso ?? '');

/// "Leads" → "Key events" (and "Leads and key events") as the web's ga4-words.js word() and short().
String leadWord(Map<String, dynamic> leads, {bool short = false}) {
  final kind = leads['kind'] ?? leads['lead_kind'];
  if (kind == 'mixed') return short ? 'Leads + key events' : 'Leads and key events';
  if (kind == 'key_events') return 'Key events';
  return 'Leads';
}

/// Why a row is in Do these first (seo/metrics/today.py _reason).
const reasonWords = {
  'offline': 'Site is offline', 'may_go_offline': 'Site could go offline', 'losing_leads': 'Losing leads', 'losing_clicks': 'Losing clicks',
  'losing_link': 'Lost a backlink', 'data_lost': 'Data being lost', 'data_stopped': 'Data stopped', 'site_problem': 'Site problem',
  'chance': 'Chance to win', 'info': 'Good to know', 'check': 'Worth a look',
};

const severityWords = {'crit': 'Urgent', 'warn': 'Warning', 'info': 'Good to know'};

/// The one button a to-do row opens (today-live.js MAIN_WORD).
const mainWords = {
  'leads_drop': 'See leads', 'source_failing': 'Fix', 'backlink_lost': 'Review', 'backlink_changed': 'Review', 'page_drop': 'See page',
  'search_finding': 'See why', 'ai_overview': 'See it',
};

/// What a competitor did to a page (today-ocean.js KIND).
const rivalVerbs = {
  'new_page': 'added a page', 'page_gone': 'removed', 'title': 'changed the title of', 'search_title': 'changed the title of', 'meta': 'changed the description of',
  'h1': 'changed headings on', 'headings': 'changed headings on', 'content': 'changed content on', 'canonical': 'changed', 'schema': 'changed structured data on',
  'links': 'changed links on', 'redirect': 'changed', 'status': 'changed', 'robots': 'changed',
};

/// GA4's channels, merged into the few the owner reads (today-ocean.js CHANNEL).
const channelNames = {
  'Organic Search': 'Organic search', 'Direct': 'Direct', 'Organic Video': 'Video', 'Organic Social': 'Social', 'Referral': 'Other sites', 'AI assistants': 'AI assistants',
  'Paid Search': 'Paid', 'Paid Social': 'Paid', 'Paid Other': 'Paid', 'Email': 'Email',
};

List<(String, num)> mergedChannels(List<dynamic> channels, String field) {
  final out = <String, num>{};
  for (final c in channels) {
    final k = channelNames[asStr(asMap(c)['channel'])] ?? 'Other';
    out[k] = (out[k] ?? 0) + (asNum(asMap(c)[field]) ?? 0);
  }
  final list = out.entries.where((e) => e.value > 0).map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
  return list;
}

/// The path of an address ("https://a.example/x/" → "/x/").
String pathOf(String? url) {
  if (url == null || url.isEmpty) return '';
  final u = Uri.tryParse(url);
  if (u == null || !u.hasScheme) return url;
  return u.path.isEmpty ? '/' : u.path;
}

/// "2 h ago" from a server time.
String agoOf(String? iso) => Fmt.ago(iso);

/// A day in words for the head: "Tuesday 1 December".
String longToday() => DateFormat('EEEE d MMMM', Words.lang == 'fr' ? 'fr_FR' : 'en_GB').format(DateTime.now());

/// A plain-number percent change, as the web's changePct.
int? changePct(num now, num? before) => before == null || before == 0 ? null : ((now - before) / before * 100).round();
