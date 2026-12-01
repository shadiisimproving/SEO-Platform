import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import 'csv_tools.dart';

/// One backlink as the web's mockup.js toBacklink() reads a server row (GET /api/backlinks?site_id=…).
class Backlink {
  Backlink(this.raw, this.site);
  final Map<String, Object?> raw;
  final String site; // the host of my site it points to

  int get id => raw['id'] as int;
  int get siteId => raw['site_id'] as int;
  String get src => raw['source_url'].str ?? '';
  String get domain => raw['domain'].str ?? rootDomain(src);
  String? get target => _s('target_url');
  String? get anchor => _s('anchor');
  String get status => raw['status'].str ?? 'live';
  num? get auth => raw['authority'].number;
  String? get authLabel => _s('authority_label');
  num? get opr => raw['opr'].number;
  num? get spam => raw['spam_score'].number;
  num? get pageAuthority => raw['page_authority'].number;
  int? get rating => raw['rating'].integer;
  num? get visits => raw['visits'].number;
  num? get leads => raw['leads'].number;
  String get label => raw['traffic_label'].str ?? 'no-ga4';
  num? get shared => raw['shared'].number;
  String? get group => _s('traffic_group');
  Map<String, Object?> get check => raw['check'].map;
  bool get hasCheck => raw['check'] is Map;
  num get cost => raw['cost'].number ?? 0;
  String? get priceText => _s('price_text');
  num? get billed => raw['billed'].number;
  String? get billedText => _s('billed_text');
  String? get mediator => _s('mediator');
  String? get owner => _s('owner');
  String? get placed => _s('placed');
  String? get utmSource => _s('utm_source');
  String? get utmMedium => _s('utm_medium');
  String? get utmCampaign => _s('utm_campaign');
  bool get hasUtm => utmSource != null || utmMedium != null || utmCampaign != null;
  String? get articleUrl => _s('article_url');
  String? get sentAt => _s('sent_at');
  String? get linkType => _s('link_type');
  String? get due => _s('due');
  String? get renewal => _s('renewal');
  String? get contact => _s('contact');
  String? get platform => _s('platform');
  String? get notes => _s('notes');
  String? get createdAt => _s('created_at');
  String? get foundBy => _s('found_by');
  Map<String, Object?> get gsc => raw['gsc'].map;
  bool get disavow => raw['disavow'] == true;
  Map<String, Object?>? get targetIndex => raw['target_index'] is Map ? raw['target_index'].map : null;
  Map<String, Object?>? get sourceIndex => raw['source_index'] is Map ? raw['source_index'].map : null;
  String? get anchorType => _s('anchor_type') ?? _s('anchor_kind');
  String? get anchorKind => _s('anchor_kind');
  String? get anchorRead => _s('anchor_read');
  bool get anchorByHand => raw['anchor_by_hand'] is bool ? raw['anchor_by_hand'] as bool : (anchorKind != null && anchorRead == null);
  num? get siteTraffic => raw['site_traffic'].number;
  String? get keyword => _s('keyword');
  String? get verdict => check['verdict'].str;
  List<String> get reasons => [for (final r in check['reasons'].list) '$r'];
  bool get found => status == 'found' || status == 'ignored';
  String get currency => priceText != null ? currencyOf(priceText) : 'USD';

  String? _s(String k) {
    final v = raw[k];
    if (v == null) return null;
    final s = '$v';
    return s.isEmpty ? null : s;
  }
}

/// A link in consideration (comp-gaps.js toProspect, GET /api/prospects).
class Prospect {
  Prospect(this.raw, this.site);
  final Map<String, Object?> raw;
  final String site;
  int get id => raw['id'] as int;
  int get siteId => raw['site_id'] as int;
  String get url => raw['url'].str ?? '';
  String get domain => raw['domain'].str ?? '';
  num? get authority => raw['authority'].number;
  String? get authorityLabel => raw['authority_label'].str;
  num? get spam => raw['spam_score'].number;
  num? get pageAuthority => raw['page_authority'].number;
  int? get rating => raw['rating'].integer;
  String get file => raw['source_file'].str ?? '';
  String get owner => raw['owner'].str ?? '';
  String get stage => raw['stage'].str ?? 'new';
  String get sourceKind => raw['source_kind'].str ?? 'link_gap';
}

class LinksData {
  LinksData({required this.sites, required this.links, required this.found, required this.prospects, required this.mediators, required this.facts});
  final List<Site> sites;
  final List<Backlink> links; // logged (Done, To do)
  final List<Backlink> found; // Links you didn't add
  final List<Prospect> prospects;
  final List<Map<String, Object?>> mediators;
  final Map<String, Map<String, Object?>> facts; // host → {ahrefs, index_check, lang, site_search}

  List<Backlink> get done => links.where((b) => b.status != 'planned').toList();
  List<Backlink> get planned => links.where((b) => b.status == 'planned').toList();
  bool get ahrefsOn => facts.values.any((f) => f['ahrefs'] == true);
  List<String> get mediatorNames {
    final s = <String>{for (final m in mediators) '${m['name']}', for (final b in links) ?b.mediator};
    return s.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Backlink? byId(int id) {
    for (final b in [...links, ...found]) {
      if (b.id == id) return b;
    }
    return null;
  }
}

/// My own sites to read: the one picked, or every one of them (All sites), from /api/boot.
List<Site> linkSites(WidgetRef ref) {
  final boot = ref.watch(bootProvider);
  final id = ref.watch(siteProvider);
  final all = boot?.sites ?? const <Site>[];
  return id == null ? all : all.where((s) => s.id == id).toList();
}

Req backlinksReq(int siteId) => Req('backlinks', {'site_id': siteId});
final prospectsReq = Req('prospects');
final mediatorsReq = Req('mediators');

/// Everything the Backlinks tab draws, each site's links read once and kept 5 minutes (as the web's loadRealBacklinks).
final linksDataProvider = FutureProvider.autoDispose.family<LinksData, String>((ref, key) async {
  final sites = <Site>[
    for (final part in key.split(',').where((p) => p.isNotEmpty)) Site(int.parse(part.split('|')[0]), part.split('|')[1]),
  ];
  final answers = await Future.wait([for (final s in sites) ref.watch(apiGet(backlinksReq(s.id)).future)]);
  final prospects = await ref.watch(apiGet(prospectsReq).future).catchError((_) => const {'prospects': []});
  final mediators = await ref.watch(apiGet(mediatorsReq).future).catchError((_) => const {'mediators': []});
  final rows = <Backlink>[];
  final facts = <String, Map<String, Object?>>{};
  for (var i = 0; i < sites.length; i++) {
    final a = answers[i].map;
    facts[sites[i].host] = a['site'].map;
    for (final r in a['backlinks'].list) {
      rows.add(Backlink(r.map, sites[i].host));
    }
  }
  rows.sort((a, b) => b.id.compareTo(a.id));
  final ids = {for (final s in sites) s.id: s.host};
  return LinksData(
    sites: sites,
    links: rows.where((b) => !b.found).toList(),
    found: rows.where((b) => b.found).toList(),
    prospects: [for (final p in prospects.map['prospects'].list) if (ids.containsKey(p.map['site_id'])) Prospect(p.map, ids[p.map['site_id']]!)],
    mediators: [for (final m in mediators.map['mediators'].list) m.map],
    facts: facts,
  );
});

String linksKey(List<Site> sites) => sites.map((s) => '${s.id}|${s.host}').join(',');

/// Reads every list of this area again (after a save, a move, an import), and the gap list, which a saved link can change.
Future<void> reloadLinks(WidgetRef ref) async {
  final sites = ref.read(bootProvider)?.sites ?? const <Site>[];
  for (final s in sites) {
    ref.invalidate(apiGet(backlinksReq(s.id)));
    ref.invalidate(apiGet(Req('backlinks/bought', {'site_id': s.id})));
    ref.invalidate(apiGet(Req('backlinks/reclaim', {'site_id': s.id})));
    ref.invalidate(apiGet(Req('backlinks/budget', {'site_id': s.id})));
    ref.invalidate(apiGet(Req('link-gaps', {'site_id': s.id})));
  }
  ref.invalidate(apiGet(prospectsReq));
  ref.invalidate(apiGet(mediatorsReq));
  ref.invalidate(apiGet(Req('tasks')));
}

// ---- the web's words and rules (backlinks-seo.js) ---------------------------------------------------------------------

const verdictWords = {'counts': 'Useful', 'weak': 'Barely useful', 'none': 'Not useful'};
const appCheck = "The app's own check of the linking page: is the link followed, and can the page be indexed? Not data from Google.";
const movedWhy = 'The last check found this link pointing at another page of your site, not the target page you logged.';
const countsWhy = "The app's check: the link is followed, on a page that can be indexed.";
const reasonShort = {
  'noindex': 'Page set to noindex.', 'robots_blocked': 'Blocked by robots.txt.', 'page_nofollow': 'Page-wide nofollow.', 'nofollow': 'Marked nofollow.',
  'sponsored': 'Marked sponsored.', 'ugc': 'Marked ugc.', 'canonical_elsewhere': 'Main version is another page.', 'many_outbound': 'Links to 100+ sites.',
  'source_not_indexed': 'Linking page not on Google.',
};
const reasonTips = {
  'noindex': 'The page is set to noindex, so Google drops the page and the link with it.',
  'robots_blocked': "The site's robots.txt stops Google from reading the page.",
  'page_nofollow': 'The page tells Google not to follow any of its links.',
  'nofollow': 'Marked nofollow: Google takes it as a hint and usually passes no ranking value.',
  'sponsored': 'Marked sponsored: right for a paid link, but it passes little or no ranking value.',
  'ugc': 'Marked ugc (user content): it passes little or no ranking value.',
  'canonical_elsewhere': 'The page names another page as its main version, so Google may count that one instead.',
  'many_outbound': 'The page links to more than 100 other sites, which looks like a link list.',
  'source_not_indexed': "Google doesn't have the linking page: two site: searches in a row didn't find it. A page Google doesn't have passes nothing.",
};
const unknownWhy = "Google doesn't know this page yet, so the link can't help it rank.";
const anchors = {
  'brand': ('Brand', 'Your brand or domain. The safest anchor.'),
  'brand_kw': ('Brand + keyword', 'Your domain name holds a tracked keyword, so this anchor is also an exact-match keyword. Count it with Exact keyword.'),
  'url': ('Bare URL', 'The address, like www.example.com. Safe and natural.'),
  'exact': ('Exact keyword', 'Exactly one tracked keyword. Helps most; too many look bought.'),
  'partial': ('Partial keyword', 'A tracked keyword among other words.'),
  'generic': ('Generic', 'Words like click here or read more. Natural, but tell Google little.'),
  'other': ('Other', 'None of the above.'),
};
const linkTypes = ['Guest post', 'Directory', 'Press', 'Sponsored', 'Forum', 'Other'];
const prospectStages = [('new', 'Not contacted'), ('contacted', 'Contacted'), ('agreed', 'Agreed'), ('refused', 'Refused')];
const trafficLabels = {
  'utm': ('UTM', 'exact number for this link'),
  'exact': ('exact', 'exact number for this link'),
  'domain': ('domain', 'matched by domain and landing page'),
  'shared': ('shared', 'several links share these visits'),
};
const dupWords = {'todo': 'Already in To do', 'done': 'Already in Done', 'consideration': 'Already in consideration', 'found': "In Links you didn't add", 'file': 'Twice in this file'};

String reasonsText(List<String> list) => list.map((r) => tr(reasonTips[r] ?? reasonShort[r] ?? r)).join(' ');

bool movedTarget(Backlink b) => b.status == 'live' && b.check['to_target'] == false && b.target != null;
bool isUseful(Backlink b) => b.status == 'live' && b.verdict == 'counts';
bool isUseless(Backlink b) => b.status == 'live' && (b.verdict == 'weak' || b.verdict == 'none');
bool notIndexedSource(Backlink b) => b.status == 'live' && ['not_indexed', 'not_indexable'].contains(b.sourceIndex?['state']);
bool sendsVisits(Backlink b) => (b.visits ?? 0) > 0;
bool indexBad(Map<String, Object?>? ix) => ix?['state'] == 'not_indexed' || ix?['state'] == 'unknown';
bool looksSpammy(Backlink b) => (b.check['outbound_links'].number ?? 0) > 100 || isSpamScore(b.spam);

final blFilters = <String, (String, String, bool Function(Backlink))>{
  'lost': ('Lost', 'Gone from the page, or the page is gone', (b) => b.status == 'lost'),
  'moved': ('Points elsewhere', movedWhy, movedTarget),
  'useful': ('Useful', countsWhy, isUseful),
  'visits': ('Sends visits', 'At least one visit', sendsVisits),
  'noindex': ('Linking page not indexed', 'Linking page not in Google, or not indexable', notIndexedSource),
  'useless': ('Not useful', 'Barely or not useful: nofollow, sponsored, or on a page that passes nothing', isUseless),
};

/// Visits and leads of a list of links, each shared number counted once (F10).
({num visits, num leads, bool known}) trafficTotals(Iterable<Backlink> rows) {
  final seen = <String>{};
  num visits = 0, leads = 0;
  var known = false;
  for (final b in rows) {
    if (b.visits == null) continue;
    known = true;
    final g = b.group ?? (b.shared != null ? '${b.domain}|${b.target ?? ''}' : 'id:${b.id}');
    if (!seen.add(g)) continue;
    visits += b.visits ?? 0;
    leads += b.leads ?? 0;
  }
  return (visits: visits, leads: leads, known: known);
}

/// A link's score and whose scale it's on: its file's DA with the tool, else Open PageRank.
({num value, String? label, bool opr})? linkScore(Backlink b) =>
    b.auth != null && b.auth != 0 ? (value: b.auth!, label: b.authLabel, opr: false) : b.opr != null ? (value: b.opr!, label: null, opr: true) : null;

/// "62 SEMrush" / "4.1 OPR" in words.
String scoreWords(({num value, String? label, bool opr})? v) {
  if (v == null) return '—';
  if (v.opr) return '${Fmt.n(v.value, decimals: v.value % 1 == 0 ? 0 : 1)} OPR';
  final label = v.label ?? '';
  final tool = RegExp(r'\(([^)]+)\)').firstMatch(label)?.group(1) ?? (label.isEmpty ? 'DA' : label);
  return '${Fmt.n(v.value)} $tool';
}

/// The tool name of a score label, for its logo ("Authority score (SEMrush)" → "SEMrush").
String toolOf(String? label) => RegExp(r'\(([^)]+)\)').firstMatch(label ?? '')?.group(1) ?? (label ?? '');

/// New in the period on screen, by the day it was placed, or else the day it was logged (mockup.js isNewLink).
bool isNewLink(Backlink b, String from, String to) {
  final placed = b.placed ?? '';
  final day = RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(placed) ? placed.substring(0, 10) : (b.createdAt ?? '').length >= 10 ? b.createdAt!.substring(0, 10) : '';
  return b.status != 'lost' && day.isNotEmpty && day.compareTo(from) >= 0 && day.compareTo(to) <= 0;
}

String bare(String? url) => (url ?? '').replaceFirst(RegExp(r'^https?://(www\.)?'), '');
String pathOf(String? url) {
  final u = Uri.tryParse(url ?? '');
  if (u == null || !u.hasScheme) return url ?? '';
  final p = '${u.path}${u.hasQuery ? '?${u.query}' : ''}';
  try {
    return Uri.decodeFull(p.isEmpty ? '/' : p);
  } catch (_) {
    return p.isEmpty ? '/' : p;
  }
}

/// A page of my site as a full address, for openLink (targets are often saved as paths).
String fullOn(String host, String pathOrUrl) => pathOrUrl.startsWith('http') ? pathOrUrl : 'https://$host${pathOrUrl.startsWith('/') ? '' : '/'}$pathOrUrl';

/// A server day ('2026-10-28' or a stamp) in the person's words.
String dayWords(String? v) {
  if (v == null || v.length < 10) return v ?? '';
  final d = v.substring(0, 10);
  return Day.valid(d) ? Fmt.day(d) : v;
}

String stampWords(String? v) {
  if (v == null) return '';
  final t = DateTime.tryParse(v);
  if (t == null) return v;
  return '${Fmt.day(Day.iso(t.toLocal()))}, ${'${t.toLocal().hour}'.padLeft(2, '0')}:${'${t.toLocal().minute}'.padLeft(2, '0')}';
}
