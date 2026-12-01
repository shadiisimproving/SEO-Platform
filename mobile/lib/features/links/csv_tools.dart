import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';

/// The web's CSV rules, ported line for line so a file reads the same on the phone as in the browser:
/// design/mockups/cleaner.js (Filter a backlink CSV: SEMrush / Ubersuggest exports into prospects) and
/// design/mockups/bulk-links.js (bulk upload of backlinks: the template, matching columns, checking rows, prices, dates).
/// The server keeps its own copy of the same rules (seo/backlinks/cleaner.py and service.py) and is the real guard.

// ---- cleaner.js -----------------------------------------------------------------------------------------------------

const uploadMaxBytes = 10 * 1024 * 1024;
const spamThreshold = 30;

/// One spam line everywhere: a score ABOVE 30 is spam, 30 itself is not.
bool isSpamScore(num? score) => score != null && score > spamThreshold;

class CleanerError implements Exception {
  CleanerError(this.code, this.message, {this.missing = const [], this.headers = const []});
  final String code, message;
  final List<String> missing, headers;
  @override
  String toString() => message;
}

final _allowedExt = RegExp(r'\.(csv|tsv|txt)$', caseSensitive: false);

void checkUpload(String filename, int size) {
  if (!_allowedExt.hasMatch(filename)) throw CleanerError('not_csv', 'The file must be a .csv.');
  if (size > uploadMaxBytes) throw CleanerError('too_large', 'The file is too large. The limit is ${uploadMaxBytes ~/ (1024 * 1024)} MB.');
}

/// windows-1252's 0x80–0x9F (the rest is Latin-1).
const _cp1252 = [
  0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
  0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178,
];

/// UTF-16 with its mark, else UTF-8 (the BOM Excel adds is dropped), else windows-1252 (older Excel).
String decodeCsv(Uint8List bytes) {
  if (bytes.length >= 2 && ((bytes[0] == 0xff && bytes[1] == 0xfe) || (bytes[0] == 0xfe && bytes[1] == 0xff))) {
    final little = bytes[0] == 0xff;
    final units = <int>[];
    for (var i = 2; i + 1 < bytes.length; i += 2) {
      units.add(little ? bytes[i] | (bytes[i + 1] << 8) : (bytes[i] << 8) | bytes[i + 1]);
    }
    return String.fromCharCodes(units);
  }
  try {
    final text = utf8.decode(bytes);
    return text.startsWith('\uFEFF') ? text.substring(1) : text;
  } on FormatException {
    return String.fromCharCodes([for (final b in bytes) b >= 0x80 && b <= 0x9f ? _cp1252[b - 0x80] : b]);
  }
}

String _delimiterOf(String line) {
  final counts = {',': 0, ';': 0, '\t': 0};
  var quoted = false;
  for (final ch in line.split('')) {
    if (ch == '"') {
      quoted = !quoted;
    } else if (!quoted && counts.containsKey(ch)) {
      counts[ch] = counts[ch]! + 1;
    }
  }
  var best = ',';
  for (final d in [',', ';', '\t']) {
    if (counts[d]! > counts[best]!) best = d; // a tie goes to the comma
  }
  return best;
}

final _sepLine = RegExp(r'^sep=(.)$', caseSensitive: false);
final _sepCell = RegExp(r'^"?sep=.?"?[,;\t]*$', caseSensitive: false); // Google Sheets exports sep=;,,,,
final _lineEnd = RegExp(r'\r\n|\r|\n');

/// Commas, semicolons (French Excel), tabs (cells copied from a sheet), quoted text, and the sep line a spreadsheet left.
/// The cells are read by the csv package with the separator chosen by the web's own rule.
List<List<String>> parseTable(String input) {
  var text = input;
  final end = _lineEnd.firstMatch(text);
  final firstLine = end == null ? text : text.substring(0, end.start);
  final sep = _sepLine.firstMatch(firstLine.trim());
  String delimiter;
  if (sep != null || _sepCell.hasMatch(firstLine.trim())) {
    text = end == null ? '' : text.substring(end.end);
    final next = text.split(_lineEnd).firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    delimiter = sep != null && next.contains(sep.group(1)!) ? sep.group(1)! : _delimiterOf(next);
  } else {
    delimiter = _delimiterOf(firstLine);
  }
  if (text.trim().isEmpty) return [];
  final rows = Csv(fieldDelimiter: delimiter, autoDetect: false, skipEmptyLines: true).decode(text);
  return [
    for (final r in rows)
      if (r.any((c) => '$c'.trim().isNotEmpty)) [for (final c in r) '${c ?? ''}'],
  ];
}

const _columnAliases = {
  'backlink_url': ['source url', 'source page url', 'url from', 'referring page url', 'referring url', 'page url', 'url', 'source'],
  'domain': ['source domain', 'domain from', 'referring domain', 'root domain', 'domain'],
  'authority': ['domain authority', 'domain rating', 'authority score', 'da', 'dr', 'as', 'domain score'],
  'page_authority': ['page authority', 'page ascore', 'pa', 'page score', 'url rating', 'ur'],
  'spam_score': ['spam score', 'toxic score', 'spam', 'ts'],
};
const _required = ['backlink_url', 'spam_score'];
const _requiredWords = {'backlink_url': 'URL', 'spam_score': 'spam score'};
const _formatHints = {
  'semrush': ['toxic score', 'authority score', 'source url', 'source title'],
  'ubersuggest': ['domain authority', 'spam score', 'page authority'],
};
const _sourceLabels = {'semrush': 'SEMrush', 'ubersuggest': 'Ubersuggest', 'unknown': 'CSV'};

String _normalizeHeader(String h) => h.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Map<String, int> _detectColumns(List<String> headers, List<String> required) {
  final positions = <String, int>{};
  for (var i = 0; i < headers.length; i++) {
    positions.putIfAbsent(_normalizeHeader(headers[i]), () => i);
  }
  final mapping = <String, int>{};
  _columnAliases.forEach((logical, aliases) {
    for (final a in aliases) {
      if (positions.containsKey(a)) {
        mapping[logical] = positions[a]!;
        break;
      }
    }
  });
  final missing = required.where((n) => !mapping.containsKey(n)).toList();
  if (missing.isNotEmpty) {
    final words = missing.map((n) => _requiredWords[n]).join(' and ');
    throw CleanerError('missing_columns', 'This CSV has no $words ${missing.length > 1 ? 'columns' : 'column'}. Headers found: ${headers.join(', ')}.',
        missing: missing, headers: headers);
  }
  return mapping;
}

String _detectFormat(List<String> headers) {
  final lowered = headers.map(_normalizeHeader).toSet();
  var bestScore = 0;
  var best = 'unknown';
  _formatHints.forEach((name, hints) {
    final score = hints.where(lowered.contains).length;
    if (score > bestScore) {
      bestScore = score;
      best = name;
    }
  });
  return best;
}

num? _parseNumber(String raw) {
  var text = raw.trim().replaceAll('%', '').trim();
  if (RegExp(r'^\d+,\d+$').hasMatch(text)) text = text.replaceFirst(',', '.');
  if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(text)) return null;
  final v = num.tryParse(text);
  return v != null && v.isFinite ? v : null;
}

int? _parseAuthority(String raw) {
  final v = _parseNumber(raw);
  return v == null ? null : (v + 0.5).floor();
}

final _otherScheme = RegExp(r'^(mailto|javascript|data|tel|ftp|file):', caseSensitive: false);
final _hostChars = RegExp(r'''^[^\s/?#@:\\<>"'`,;()\[\]{}|]+$''');

String hostname(String? value) {
  final raw = (value ?? '').trim();
  if (raw.isEmpty) return '';
  String rest;
  if (raw.contains('://')) {
    final at = raw.indexOf('://');
    if (!['http', 'https'].contains(raw.substring(0, at).toLowerCase())) return '';
    rest = raw.substring(at + 3);
  } else if (raw.startsWith('//')) {
    rest = raw.substring(2);
  } else if (_otherScheme.hasMatch(raw)) {
    return '';
  } else {
    rest = raw;
  }
  var host = rest.split(RegExp(r'[/?#]')).first;
  host = host.substring(host.lastIndexOf('@') + 1);
  host = host.replaceFirst(RegExp(r':\d*$'), '');
  host = host.toLowerCase().replaceFirst(RegExp(r'\.+$'), '');
  return host.startsWith('www.') ? host.substring(4) : host;
}

bool _usableHost(String host) {
  if (host.isEmpty || !host.contains('.') || !_hostChars.hasMatch(host)) return false;
  final labels = host.split('.');
  if (labels.any((l) => l.isEmpty || l.startsWith('-') || l.endsWith('-'))) return false;
  final last = labels.last;
  return last.length >= 2 && !RegExp(r'^\d+$').hasMatch(last);
}

const _multiSuffixes = {
  'co.uk', 'org.uk', 'ac.uk', 'gov.uk', 'net.uk', 'me.uk', 'ltd.uk', 'plc.uk', 'com.au', 'net.au', 'org.au', 'edu.au', 'gov.au', 'id.au',
  'co.nz', 'net.nz', 'org.nz', 'ac.nz', 'govt.nz', 'co.jp', 'ne.jp', 'or.jp', 'ac.jp', 'go.jp', 'ad.jp', 'ed.jp', 'co.kr', 'or.kr', 'go.kr', 'ne.kr',
  'co.in', 'net.in', 'org.in', 'gov.in', 'ac.in', 'co.za', 'net.za', 'org.za', 'ac.za', 'gov.za', 'co.il', 'net.il', 'org.il', 'ac.il', 'gov.il',
  'com.br', 'net.br', 'org.br', 'gov.br', 'com.mx', 'net.mx', 'org.mx', 'gob.mx', 'com.ar', 'net.ar', 'org.ar', 'gob.ar', 'com.tr', 'net.tr', 'org.tr', 'gov.tr',
  'com.cn', 'net.cn', 'org.cn', 'gov.cn', 'edu.cn', 'com.hk', 'net.hk', 'org.hk', 'com.sg', 'net.sg', 'org.sg', 'com.my', 'net.my', 'org.my',
  'com.ph', 'net.ph', 'org.ph', 'com.pk', 'net.pk', 'org.pk', 'com.eg', 'net.eg', 'org.eg', 'com.sa', 'net.sa', 'org.sa', 'com.tw', 'net.tw', 'org.tw',
  'com.ae', 'co.ae', 'net.ae', 'org.ae', 'gov.ae', 'ac.ae', 'sch.ae', 'com.qa', 'net.qa', 'org.qa', 'gov.qa', 'com.kw', 'org.kw', 'com.om', 'co.om', 'com.bh', 'org.bh',
  'co.ma', 'net.ma', 'org.ma', 'gov.ma', 'com.tn', 'org.tn', 'com.dz', 'org.dz', 'gouv.fr', 'asso.fr', 'nom.fr', 'com.fr', 'tm.fr',
};
const _genericSecond = {'com', 'co', 'net', 'org', 'edu', 'gov', 'ac', 'gob', 'gouv', 'mil'};

bool _isSuffix(String name) {
  if (_multiSuffixes.contains(name)) return true;
  final l = name.split('.');
  return l.length == 2 && l[1].length == 2 && RegExp(r'^[a-z0-9-]+$').hasMatch(l[1]) && _genericSecond.contains(l[0]);
}

const _platformSuffixes = [
  'blogspot.com', 'blogspot.fr', 'blogspot.co.uk', 'blogspot.be', 'blogspot.ca', 'blogspot.ch', 'blogspot.de', 'blogspot.es', 'blogspot.it',
  'blogspot.com.au', 'wordpress.com', 'wpcomstaging.com', 'tumblr.com', 'medium.com', 'substack.com', 'ghost.io', 'livejournal.com', 'typepad.com',
  'wixsite.com', 'weebly.com', 'weeblysite.com', 'squarespace.com', 'webflow.io', 'jimdofree.com', 'jimdosite.com', 'jimdo.com', 'strikingly.com',
  'mystrikingly.com', 'carrd.co', 'godaddysites.com', 'site123.me', 'simplesite.com', 'webnode.fr', 'webnode.com', 'github.io', 'gitlab.io',
  'netlify.app', 'vercel.app', 'pages.dev', 'workers.dev', 'herokuapp.com', 'onrender.com', 'fly.dev', 'firebaseapp.com', 'web.app', 'appspot.com',
  'azurewebsites.net', 'cloudfront.net', 'glitch.me', 'neocities.org', 'myshopify.com', 'square.site', 'over-blog.com', 'overblog.com',
  'canalblog.com', 'hautetfort.com', 'e-monsite.com', 'unblog.fr', 'eklablog.com', 'skyrock.com', 'wifeo.com', 'centerblog.net', 'blog4ever.com',
  'free.fr', 'pagesperso-orange.fr', 'forumactif.com', 'forumactif.org', 'forumgratuit.org', 'xooit.fr',
];
const _siteSuffixes = {'gov.uk', 'gouv.fr', 'govt.nz'};

/// The registrable domain of an address ("blog.example.co.uk/x" → "example.co.uk"); '' when it isn't a usable website.
String rootDomain(String? value) {
  final host = hostname(value);
  if (!_usableHost(host)) return '';
  final labels = host.split('.');
  for (final p in _platformSuffixes) {
    if (host.endsWith('.$p')) return labels.sublist(labels.length - (p.split('.').length + 1)).join('.');
  }
  if (_siteSuffixes.contains(host)) return host;
  if (_isSuffix(host)) return '';
  if (labels.length >= 3 && _isSuffix(labels.sublist(labels.length - 2).join('.'))) return labels.sublist(labels.length - 3).join('.');
  return labels.sublist(labels.length - 2).join('.');
}

String _fullUrl(String value) {
  final raw = value.trim();
  if (raw.contains('://')) return raw;
  if (raw.startsWith('//')) return 'https:$raw';
  return 'https://$raw';
}

class CleanRow {
  CleanRow({required this.url, required this.domain, this.authority, this.spamScore, this.pageAuthority, this.duplicateOf});
  final String url, domain;
  final int? authority, pageAuthority;
  final num? spamScore;
  final String? duplicateOf; // todo | done | consideration | found | file
  bool get flagged => isSpamScore(spamScore);
}

class CleanResult {
  CleanResult({required this.sourceLabel, required this.authorityLabel, required this.headers, required this.total, required this.removedSpam,
      required this.removedNoUrl, required this.duplicates, required this.unknownSpam, required this.rows});
  final String sourceLabel;
  final String? authorityLabel;
  final List<String> headers;
  final int total, removedSpam, removedNoUrl, duplicates, unknownSpam;
  final List<CleanRow> rows;
  int get kept => rows.length;
}

/// Filters one file. [known] maps root domains already in use to where they are. Spam is flagged and kept (keepSpam).
CleanResult cleanCsv(Uint8List bytes, Map<String, String> known, {bool needSpam = true, bool keepSpam = false, int? urlColumn}) {
  final rows = parseTable(decodeCsv(bytes));
  if (rows.isEmpty) throw CleanerError('empty', 'Empty file.');
  final headers = [for (final h in rows.first) h.trim()];
  final mapping = _detectColumns(headers, needSpam ? _required : const []);
  if (urlColumn != null) mapping['backlink_url'] = urlColumn;
  if (!needSpam && !mapping.containsKey('backlink_url')) {
    if (!mapping.containsKey('domain')) {
      throw CleanerError('missing_columns', 'This CSV has no URL or domain column. Headers found: ${headers.join(', ')}.', missing: ['backlink_url'], headers: headers);
    }
    mapping['backlink_url'] = mapping['domain']!;
  }
  final format = _detectFormat(headers);
  final sourceLabel = _sourceLabels[format]!;
  final authorityAt = mapping['authority'], pageAt = mapping['page_authority'], spamAt = mapping['spam_score'];
  final authorityLabel = authorityAt == null ? null : '${headers[authorityAt]} ($sourceLabel)';
  String cell(List<String> r, int? i) => i != null && i < r.length ? r[i] : '';
  final data = rows.sublist(1);
  if (data.isEmpty) throw CleanerError('no_rows', 'Only headers, no data rows.');
  final seen = <String>{};
  final kept = <CleanRow>[];
  var spamN = 0, noUrl = 0, dups = 0, unknown = 0;
  for (final r in data) {
    final spam = _parseNumber(cell(r, spamAt));
    if (isSpamScore(spam)) {
      spamN++;
      if (!keepSpam) continue;
    }
    final url = cell(r, mapping['backlink_url']).trim();
    final domain = rootDomain(url);
    if (domain.isEmpty) {
      noUrl++;
      continue;
    }
    final dup = known[domain] ?? (seen.contains(domain) ? 'file' : null);
    if (dup != null) dups++;
    seen.add(domain);
    if (spam == null) unknown++;
    kept.add(CleanRow(
      url: _fullUrl(url), domain: domain, authority: authorityAt == null ? null : _parseAuthority(cell(r, authorityAt)), spamScore: spam,
      pageAuthority: pageAt == null ? null : _parseAuthority(cell(r, pageAt)), duplicateOf: dup,
    ));
  }
  return CleanResult(sourceLabel: sourceLabel, authorityLabel: authorityLabel, headers: headers, total: data.length, removedSpam: spamN, removedNoUrl: noUrl,
      duplicates: dups, unknownSpam: unknown, rows: kept);
}

/// Whose scale a score is on, as one key: "Authority Score (SEMrush)" and "SEMrush" are both "semrush".
String scaleOf(String? label) {
  final raw = (label ?? '').trim();
  final m = RegExp(r'\(([^)]+)\)').firstMatch(raw);
  final tool = m != null && m.group(1)!.trim().toLowerCase() != 'csv' ? m.group(1)!.trim() : raw;
  return tool.toLowerCase().split(RegExp(r'\s+')).where((s) => s.isNotEmpty).join(' ');
}

/// Each scale's place in a sort: the one most rows use first, ties A to Z.
Map<String, int> scaleRanks(Iterable<String> labels) {
  final counts = <String, int>{};
  for (final l in labels) {
    final k = scaleOf(l);
    counts[k] = (counts[k] ?? 0) + 1;
  }
  final keys = counts.keys.toList()..sort((a, b) => counts[b]! != counts[a]! ? counts[b]! - counts[a]! : a.compareTo(b));
  return {for (var i = 0; i < keys.length; i++) keys[i]: i};
}

// ---- bulk-links.js --------------------------------------------------------------------------------------------------

/// [field, the template's column, other names, what to look for when no name matches]. In the template's order.
final bulkFields = <(String, String, List<String>, RegExp)>[
  ('site', 'Our site', ['notre site', 'site', 'my site', 'mon site', 'website', 'site web', 'client site', 'site client'], RegExp(r'\b(our|my|notre|mon)\b.*\bsite\b')),
  ('src', 'Source page', ['source', 'source url', 'source link', 'page source', 'url source', 'url', 'page', 'page url', 'link', 'lien', 'backlink', 'backlink url', 'referring page', 'referring url', 'referring page url', 'from', 'url from'],
      RegExp(r'source|backlink|referr|\bfrom\b|^url\b|\burl$|^link$|^lien$')),
  ('target', 'Target page', ['target', 'target url', 'page cible', 'cible', 'url cible', 'landing page', 'destination', 'destination url', 'to', 'url to', 'our page', 'page de destination'], RegExp(r'target|cible|destination|landing')),
  ('anchor', 'Anchor text', ['anchor', 'ancre', 'texte d ancre', 'texte de l ancre', 'texte ancre'], RegExp(r'anchor|ancre')),
  ('anchor_kind', 'Anchor type', ['type d ancre', 'type de l ancre', 'type ancre', 'anchor kind', 'type of anchor', 'anchor category'], RegExp(r'(anchor|ancre).*(type|kind)|(type|kind).*(anchor|ancre)')),
  ('keyword', 'Keyword', ['mot cle', 'mots cles', 'mot cle cible', 'target keyword', 'focus keyword', 'keywords', 'requete', 'requete cible'], RegExp(r'keyword|mots? cles?')),
  ('link_type', 'Link type', ['type', 'type de lien', 'kind'], RegExp(r'\btype\b')),
  ('status', 'Status', ['statut', 'etat', 'state'], RegExp(r'status|statut|\betat\b')),
  ('placed', 'Date placed', ['date', 'placed', 'placed on', 'date de pose', 'date de placement', 'date de mise en ligne', 'publication date', 'date de publication', 'live date'], RegExp(r'\bdate\b|\bplaced?\b|publi')),
  ('due', 'Due date', ['due', 'echeance', 'date d echeance', 'date limite', 'deadline'], RegExp(r'\bdue\b|echeance|deadline|limite')),
  ('renewal', 'Renewal date', ['renewal', 'renew', 'renouvellement', 'date de renouvellement', 'expiry', 'expires', 'expiration', 'date d expiration'], RegExp(r'renew|renouv|expir')),
  ('cost', 'Price', ['prix', 'cost', 'cout', 'tarif', 'amount', 'montant', 'budget', 'fee'], RegExp(r'price|prix|cost|\bcout\b|tarif|montant|amount')),
  ('billed', 'Billed', ['facture', 'prix facture', 'montant facture', 'billed', 'billed price', 'invoiced', 'prix de vente', 'sold price'], RegExp(r'factur|billed|invoic|prix de vente|sold')),
  ('mediator', 'Mediator', ['mediateur', 'intermediaire', 'agency', 'agence', 'vendor', 'fournisseur', 'seller', 'broker'], RegExp(r'mediat|intermedi|agenc|vendor|fournisseur|seller|broker')),
  ('contact', 'Contact', ['email', 'e mail', 'mail', 'phone', 'telephone', 'whatsapp'], RegExp(r'contact|e ?mail|telephone|phone|whatsapp')),
  ('platform', 'Platform', ['plateforme', 'marketplace', 'market place'], RegExp(r'platform|plateforme|marketplace')),
  ('utm_source', 'UTM source', ['source utm', 'utmsource'], RegExp(r'utm\s?source|source utm')),
  ('utm_medium', 'UTM medium', ['medium', 'support utm', 'medium utm', 'utmmedium'], RegExp(r'utm\s?medium|support utm|medium utm')),
  ('utm_campaign', 'UTM campaign', ['campaign', 'campagne', 'campagne utm', 'campaign utm', 'utmcampaign'], RegExp(r'utm\s?campaign|campagne utm|campaign utm')),
  ('owner', 'Owner', ['responsable', 'proprietaire', 'assigned to', 'assigne a'], RegExp(r'owner|responsable|propriet')),
  ('notes', 'Notes', ['note', 'comment', 'comments', 'commentaire', 'commentaires', 'remarque', 'remarques'], RegExp(r'note|comment|remarque')),
];
const _mostSpecific = ['utm_source', 'utm_medium', 'utm_campaign', 'renewal', 'due', 'anchor_kind', 'keyword', 'link_type', 'status', 'placed', 'anchor', 'billed', 'cost', 'contact', 'platform', 'mediator', 'owner', 'notes', 'site', 'target', 'src'];

String bulkLabel(String key) => bulkFields.firstWhere((f) => f.$1 == key).$2;

final templateColumns = [for (final f in bulkFields) f.$2];
const _exampleRows = [
  ['your-site.example', 'https://example-blog.example/article', '/your-page/', 'your anchor text', 'Partial keyword', 'your keyword', 'Guest post', 'Live', '2026-01-15', '', '2027-01-15', r'$150', r'$200', 'Example Agency', 'sales@example-agency.example', 'Example Marketplace', 'example-blog', 'backlink', 'bl-101', 'Alex', 'Example row: delete it before you upload'],
  ['your-site.example', 'https://example-directory.example/listing/123', '/', 'Your Company', 'Brand', '', 'Directory', 'Planned', '', '2026-12-01', '', 'AED 500', '', '', '+971 50 000 0000', '', '', '', '', 'Sam', 'Example row: delete it before you upload'],
];
String _templateCell(String c) => RegExp(r'[",\r\n]').hasMatch(c) ? '"${c.replaceAll('"', '""')}"' : c;
final templateText = '${[templateColumns, ..._exampleRows].map((r) => r.map(_templateCell).join(',')).join('\r\n')}\r\n';

/// Commas, semicolons, tabs, quoted text and the sep line; cells trimmed.
List<List<String>> readTable(String text) => [for (final r in parseTable(text.replaceFirst('\uFEFF', ''))) [for (final c in r) c.trim()]];

String _stripMarks(String s) {
  const from = 'àáâãäåāăąçćčďèéêëēėęěìíîïīįłñńňòóôõöøōőřśšşťùúûüūůűųýÿžźżÀÁÂÃÄÅÇÈÉÊËÌÍÎÏÑÒÓÔÕÖØÙÚÛÜÝ';
  const to = 'aaaaaaaaacccdeeeeeeeeiiiiiilnnnoooooooorsssstuuuuuuuuyyzzzAAAAAACEEEEIIIINOOOOOOUUUUY';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

String _plain(Object? text) => _stripMarks('${text ?? ''}').toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// The exact name first, then another known name, then what it looks like.
List<String> matchColumns(List<String> headers) {
  final names = headers.map(_plain).toList();
  final map = List.filled(headers.length, '');
  final taken = <String>{};
  void give(int at, String key) {
    map[at] = key;
    taken.add(key);
  }

  for (final f in bulkFields) {
    final at = names.indexOf(_plain(f.$2));
    if (at >= 0) give(at, f.$1);
  }
  for (final f in bulkFields) {
    if (taken.contains(f.$1)) continue;
    var at = -1;
    for (var i = 0; i < names.length; i++) {
      if (map[i].isEmpty && f.$3.contains(names[i])) {
        at = i;
        break;
      }
    }
    if (at >= 0) give(at, f.$1);
  }
  for (var i = 0; i < names.length; i++) {
    if (map[i].isNotEmpty || names[i].isEmpty) continue;
    for (final key in _mostSpecific) {
      final f = bulkFields.firstWhere((x) => x.$1 == key);
      if (f.$4.hasMatch(names[i])) {
        if (!taken.contains(key)) give(i, key);
        break;
      }
    }
  }
  return map;
}

bool looksLikeHeader(List<String> row) =>
    !RegExp(r'^[^\s/]+\.[a-z]{2,}(\/|$)', caseSensitive: false).hasMatch(row.isEmpty ? '' : row.first) &&
    !row.any((c) => RegExp(r'^(https?://|www\.)', caseSensitive: false).hasMatch(c)) &&
    matchColumns(row).any((m) => m.isNotEmpty);

const _statusWords = {
  '': 'live', 'live': 'live', 'active': 'live', 'actif': 'live', 'en ligne': 'live', 'lost': 'lost', 'perdu': 'lost', 'perdue': 'lost',
  'planned': 'planned', 'pending': 'planned', 'prevu': 'planned', 'prevue': 'planned', 'en attente': 'planned',
};
String? statusOf(String? word) => _statusWords[_stripMarks(word ?? '').toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ')];

const _anchorWords = {
  '': null, 'auto': null, 'automatic': null, 'automatique': null,
  'brand': 'brand', 'branding': 'brand', 'brand name': 'brand', 'marque': 'brand', 'nom de marque': 'brand',
  'url': 'url', 'bare url': 'url', 'naked url': 'url', 'url nue': 'url', 'adresse': 'url',
  'exact': 'exact', 'exact keyword': 'exact', 'exact match': 'exact', 'optimisee': 'exact', 'optimise': 'exact', 'mot cle exact': 'exact',
  'partial': 'partial', 'partial keyword': 'partial', 'partial match': 'partial', 'semi optimisee': 'partial', 'semi optimise': 'partial', 'partielle': 'partial',
  'generic': 'generic', 'generique': 'generic', 'other': 'other', 'autre': 'other',
  'brand kw': 'brand_kw', 'brand keyword': 'brand_kw', 'exact match domain': 'brand_kw', 'marque mot cle': 'brand_kw',
};

/// (known, kind): kind null = work it out; known false when the word isn't one of them.
(bool, String?) anchorKindOf(String? word) {
  final k = _plain(word);
  return _anchorWords.containsKey(k) ? (true, _anchorWords[k]) : (false, null);
}

/// A site's address, whichever way it's written.
String siteKey(Object? value) {
  final host = '${value ?? ''}'.trim().toLowerCase().replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'/+$'), '').replaceFirst(RegExp(r'^www\.'), '');
  if (host.isEmpty || host.contains('/')) return host;
  return Uri.tryParse('https://$host')?.host ?? host;
}

const _tracking = {'gclid', 'gbraid', 'wbraid', 'dclid', 'fbclid', 'msclkid', 'yclid', 'igshid', 'mc_cid', 'mc_eid', '_ga', '_gl', 'ref_src'};

/// One page, however it's spelled: http or https, www or not, a trailing slash, tracking parameters.
String sourceKey(Object? address) {
  final raw = '${address ?? ''}'.trim();
  final url = Uri.tryParse(raw);
  if (url == null || !url.hasScheme || url.host.isEmpty) return raw.replaceFirst(RegExp(r'/+$'), '');
  final kept = [
    for (final e in url.queryParametersAll.entries)
      for (final v in e.value)
        if (!e.key.toLowerCase().startsWith('utm_') && !_tracking.contains(e.key.toLowerCase())) (e.key, v),
  ]..sort((a, b) => ('${a.$1}${a.$2}').compareTo('${b.$1}${b.$2}'));
  var path = url.path;
  try {
    path = Uri.decodeFull(path);
  } catch (_) {}
  final q = kept.isEmpty ? '' : '?${kept.map((p) => '${Uri.encodeQueryComponent(p.$1)}=${Uri.encodeQueryComponent(p.$2)}').join('&')}';
  return '${url.host.replaceFirst(RegExp(r'^www\.'), '')}$path$q'.replaceFirst(RegExp(r'/+$'), '');
}

final _exampleKeys = {for (final r in _exampleRows) sourceKey(r[1])};

// ---- prices -------------------------------------------------------------------------------------------------------
const _mark = r'(?:us\$|usd|\$|dollars?|aed|dirhams?|dhs?|د\.إ\.?|euros?|eur|€|gbp|£)';
final _markFirst = RegExp('^$_mark\\s*'), _markLast = RegExp('\\s*$_mark\$');
final _thousands = {',': RegExp(r'^\d{1,3}(?:,\d{3})*$'), '.': RegExp(r'^\d{1,3}(?:\.\d{3})*$')};

String? _plainNumber(String value) {
  final commas = ','.allMatches(value).length, dots = '.'.allMatches(value).length;
  if (commas > 0 && dots > 0) {
    final mark = value.lastIndexOf(',') > value.lastIndexOf('.') ? ',' : '.';
    final other = mark == ',' ? '.' : ',';
    final at = value.lastIndexOf(mark);
    final whole = value.substring(0, at), part = value.substring(at + 1);
    return part.isNotEmpty && _thousands[other]!.hasMatch(whole) ? '${whole.split(other).join()}.$part' : null;
  }
  if (commas == 0 && dots == 0) return value;
  final mark = commas > 0 ? ',' : '.';
  if (commas + dots > 1) return _thousands[mark]!.hasMatch(value) ? value.split(mark).join() : null;
  final parts = value.split(mark);
  final whole = parts[0], part = parts[1];
  if (part.length == 3 && whole.length <= 3 && !whole.startsWith('0')) return whole + part;
  return part.isNotEmpty ? '$whole.$part' : null;
}

/// The number in a price however it's typed: 1 500, 1,500, 1.500,50, $150, 150 €, AED 500. Null if there isn't one.
double? parsePrice(Object? raw) {
  var v = '${raw ?? ''}'.trim().toLowerCase().replaceFirst(_markFirst, '').replaceFirst(_markLast, '').trim();
  if (RegExp(r"^\d{1,3}(?:[\s']\d{3})+(?:[.,]\d+)?$").hasMatch(v)) v = v.replaceAll(RegExp(r"[\s']"), '');
  if (!RegExp(r'^\d[\d.,]*$').hasMatch(v)) return null;
  final n = _plainNumber(v);
  if (n == null) return null;
  final amount = ((double.tryParse(n) ?? double.nan) * 100).round() / 100;
  return amount.isFinite && amount <= 9999999999.99 ? amount : null;
}

/// Which currency a price is in, when it says ('' when it doesn't).
String currencyOf(Object? text) {
  final v = '${text ?? ''}'.toLowerCase();
  if (parsePrice(v) == null) return '';
  if (RegExp(r'aed|dirham|dh|د\.إ').hasMatch(v)) return 'AED';
  if (RegExp(r'usd|\$|dollar').hasMatch(v)) return 'USD';
  if (RegExp(r'eur|€').hasMatch(v)) return 'EUR';
  if (RegExp(r'gbp|£').hasMatch(v)) return 'GBP';
  return '';
}

/// What was spent, per currency: "$150", "870 €", "£20", "AED 500".
String inCurrency(String currency, String n) => switch (currency) { 'USD' => '\$$n', 'EUR' => '$n €', 'GBP' => '£$n', '' => n, _ => '$currency $n' };

// ---- checking rows ------------------------------------------------------------------------------------------------
const maxBulkRows = 5000;
const _limits = {'target': 2048, 'anchor': 1000, 'link_type': 100, 'placed': 60, 'due': 60, 'renewal': 60, 'cost': 60, 'billed': 60, 'mediator': 180, 'contact': 250, 'platform': 180, 'utm_source': 180, 'utm_medium': 180, 'utm_campaign': 180, 'owner': 100, 'notes': 5000, 'keyword': 250};
const _months = {'jan': 1, 'january': 1, 'janvier': 1, 'janv': 1, 'feb': 2, 'february': 2, 'fev': 2, 'fevrier': 2, 'mar': 3, 'march': 3, 'mars': 3, 'apr': 4, 'april': 4, 'avr': 4, 'avril': 4, 'may': 5, 'mai': 5, 'jun': 6, 'june': 6, 'juin': 6, 'jul': 7, 'july': 7, 'juil': 7, 'juillet': 7, 'aug': 8, 'august': 8, 'aou': 8, 'aout': 8, 'sep': 9, 'sept': 9, 'september': 9, 'septembre': 9, 'oct': 10, 'october': 10, 'octobre': 10, 'nov': 11, 'november': 11, 'novembre': 11, 'dec': 12, 'december': 12, 'decembre': 12};

bool _realDay(int y, int m, int d) {
  final day = DateTime(y, m, d);
  return day.year == y && day.month == m && day.day == d;
}

String _iso(int y, int m, int d) => '$y-${'$m'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}';

/// (iso, ambiguous, odd, noYear) of a date cell.
({String? iso, bool ambiguous, bool odd, bool noYear}) readDate(String? value, {bool dayFirst = true}) {
  const none = (iso: null, ambiguous: false, odd: false, noYear: false);
  const odd = (iso: null, ambiguous: false, odd: true, noYear: false);
  final text = (value ?? '').trim();
  if (text.isEmpty) return none;
  final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$').firstMatch(text);
  if (iso != null) {
    final y = int.parse(iso[1]!), m = int.parse(iso[2]!), d = int.parse(iso[3]!);
    return _realDay(y, m, d) ? (iso: _iso(y, m, d), ambiguous: false, odd: false, noYear: false) : odd;
  }
  final n = RegExp(r'^(\d{1,2})[/.-](\d{1,2})[/.-](\d{2}|\d{4})$').firstMatch(text);
  if (n != null) {
    final a = int.parse(n[1]!), b = int.parse(n[2]!), y = n[3]!.length == 2 ? 2000 + int.parse(n[3]!) : int.parse(n[3]!);
    final ambiguous = a <= 12 && b <= 12 && a != b;
    final (d, m) = a > 12 ? (a, b) : b > 12 ? (b, a) : dayFirst ? (a, b) : (b, a);
    return _realDay(y, m, d) ? (iso: _iso(y, m, d), ambiguous: ambiguous, odd: false, noYear: false) : odd;
  }
  final plain = _stripMarks(text.toLowerCase()).replaceAll('.', '').replaceFirst(RegExp(r'^le\s+'), '');
  final dayName = RegExp(r'^(\d{1,2})(?:er|st|nd|rd|th)?\s+([a-z]+)(?:\s+(\d{4}))?$').firstMatch(plain);
  final nameDay = RegExp(r'^([a-z]+)\s+(\d{1,2})(?:st|nd|rd|th)?,?(?:\s+(\d{4}))?$').firstMatch(plain);
  final (d, name, year) = dayName != null ? (int.parse(dayName[1]!), dayName[2]!, dayName[3]) : nameDay != null ? (int.parse(nameDay[2]!), nameDay[1]!, nameDay[3]) : (0, '', null);
  final m = _months[name];
  if (m == null) return odd;
  if (year == null) return (iso: null, ambiguous: false, odd: false, noYear: true);
  return _realDay(int.parse(year), m, d) ? (iso: _iso(int.parse(year), m, d), ambiguous: false, odd: false, noYear: false) : odd;
}

class BulkRow {
  BulkRow({required this.cells, required this.record, required this.state, required this.why, this.detail = '', this.hint = '', this.site, this.status, this.oddDate = '', this.ambiguousDate = false});
  final List<String> cells;
  final Map<String, String> record;
  final String state; // ok | dup | bad
  final String why, detail, hint;
  final String? site, status;
  final String oddDate;
  final bool ambiguousDate;
}

/// Each row says ok, dup or bad, and why (English sentences the screen translates).
List<BulkRow> checkRows({required List<List<String>> rows, required List<String> map, required List<String> sites, required String defaultSite, required List<(String, String)> known, bool dayFirst = true}) {
  final own = {for (final h in sites) siteKey(h): h};
  final logged = {for (final k in known) '${siteKey(k.$1)}|${sourceKey(k.$2)}'};
  final seen = <String>{};
  final out = <BulkRow>[];
  for (final cells in rows) {
    final record = <String, String>{};
    for (var i = 0; i < map.length; i++) {
      if (map[i].isNotEmpty) record[map[i]] = (i < cells.length ? cells[i] : '').trim();
    }
    var src = record['src'] ?? '';
    var fixed = false;
    if (src.isNotEmpty && !RegExp(r'^https?://', caseSensitive: false).hasMatch(src) && RegExp(r'^[^\s/]+\.[a-z]{2,}(/\S*)?$', caseSensitive: false).hasMatch(src)) {
      src = 'https://$src';
      fixed = true;
    }
    record['src'] = src;
    final siteWord = record['site'] ?? '';
    final site = siteWord.isNotEmpty ? own[siteKey(siteWord)] : (defaultSite.isEmpty ? null : defaultSite);
    final status = statusOf(record['status']);
    BulkRow answer(String state, String why, [String detail = '', String hint = '']) =>
        BulkRow(cells: cells, record: record, state: state, why: why, detail: detail, hint: hint, site: site, status: status);
    if (_exampleKeys.contains(sourceKey(src))) {
      out.add(answer('bad', 'Example row: delete it'));
      continue;
    }
    if (!RegExp(r'^https?://[^\s.]+\.[^\s]+$', caseSensitive: false).hasMatch(src) || rootDomain(src).isEmpty) {
      out.add(answer('bad', 'Not a full address'));
      continue;
    }
    if (siteWord.isNotEmpty && site == null) {
      out.add(answer('bad', 'Not one of your sites', siteWord));
      continue;
    }
    if (site == null) {
      out.add(answer('bad', 'Add your own website first'));
      continue;
    }
    if (status == null) {
      out.add(answer('bad', 'Unknown status', record['status'] ?? '', 'Use Live, Lost or Planned.'));
      continue;
    }
    final (knownKind, kind) = anchorKindOf(record['anchor_kind']);
    if (!knownKind) {
      out.add(answer('bad', 'Unknown anchor type', record['anchor_kind'] ?? '', 'Use Brand, Brand + keyword, Bare URL, Exact keyword, Partial keyword, Generic or Other.'));
      continue;
    }
    record['anchor_kind'] = kind ?? '';
    if (src.length > 2048) {
      out.add(answer('bad', 'Too long', 'Source page'));
      continue;
    }
    final tooLong = _limits.keys.where((f) => (record[f] ?? '').length > _limits[f]!).firstOrNull;
    if (tooLong != null) {
      out.add(answer('bad', 'Too long', bulkLabel(tooLong)));
      continue;
    }
    final key = '${siteKey(site)}|${sourceKey(src)}';
    if (logged.contains(key)) {
      out.add(answer('dup', 'Already logged'));
      continue;
    }
    if (seen.contains(key)) {
      out.add(answer('dup', 'Twice in this file'));
      continue;
    }
    seen.add(key);
    var oddDate = '';
    var ambiguous = false;
    for (final f in ['placed', 'due', 'renewal']) {
      final read = readDate(record[f], dayFirst: dayFirst);
      if (read.iso != null) record[f] = read.iso!;
      if (read.odd && oddDate.isEmpty) oddDate = record[f] ?? '';
      if (read.ambiguous) ambiguous = true;
    }
    out.add(BulkRow(cells: cells, record: record, state: 'ok', why: fixed ? 'https:// added' : 'Ready', site: site, status: status, oddDate: oddDate, ambiguousDate: ambiguous));
  }
  return out;
}

/// The address to give a mediator: any UTM already in it is replaced. Returns (url, error).
(String?, String?) taggedLink({required String site, required String target, required String source, required String medium, required String campaign}) {
  final host = site.trim();
  if (host.isEmpty) return (null, 'Choose your site first');
  final typed = target.trim().isEmpty ? '/' : target.trim();
  Uri? url;
  try {
    if (RegExp(r'^https?://', caseSensitive: false).hasMatch(typed)) {
      url = Uri.parse(typed);
    } else if (typed.startsWith('//')) {
      url = Uri.parse('https:$typed');
    } else if (RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(typed)) {
      return (null, "That target page isn't a web address");
    } else if (siteKey(typed.split('/').first) == siteKey(host)) {
      url = Uri.parse('https://$typed');
    } else {
      url = Uri.parse('https://$host').resolve(typed.startsWith('/') ? typed : '/$typed');
    }
  } catch (_) {
    return (null, "That target page isn't a web address");
  }
  if (url.host.isEmpty) return (null, "That target page isn't a web address");
  if (siteKey(url.host) != siteKey(host)) return (null, 'A tagged link must point at your own site.');
  final params = <String, List<String>>{
    for (final e in url.queryParametersAll.entries)
      if (!e.key.toLowerCase().startsWith('utm_')) e.key: e.value,
    'utm_source': [source], 'utm_medium': [medium], 'utm_campaign': [campaign],
  };
  final q = params.entries.expand((e) => e.value.map((v) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(v)}')).join('&');
  final path = url.path.isEmpty ? '/' : url.path;
  return ('${url.scheme}://${url.host}${url.hasPort ? ':${url.port}' : ''}$path?$q${url.hasFragment ? '#${url.fragment}' : ''}', null);
}

/// A cell that can't turn into a formula in Excel (links-todo.js csvCell), for the files the app writes.
String csvCell(Object? value) {
  final text = value == null ? '' : '$value';
  return '"${(RegExp(r'^[=+\-@]').hasMatch(text) ? "'$text" : text).replaceAll('"', '""')}"';
}

/// A whole file as the web writes one: a UTF-8 mark (so Excel reads accents), commas, CRLF.
String csvFile(List<List<Object?>> rows) => '\uFEFF${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}';
