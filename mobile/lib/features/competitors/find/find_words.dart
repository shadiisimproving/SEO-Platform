import 'dart:convert';
import 'dart:typed_data';

import '../../../core/format.dart';
import '../../../i18n/words.dart';

/// Plain helpers for the Find competitors page: plurals as the web counts them, keyword lists read the same way as the
/// web (design/mockups/comp-list.js readRows/readKeywords/decodeFile), and the country and language lists of its upload panel.

/// One or many, as the web's many(): in French 0 and 1 take the singular.
String many(num n, String one, String other, [Map<String, Object?> values = const {}]) {
  final single = Words.lang == 'fr' ? n < 2 : n == 1;
  return trf(single ? one : other, {'n': Fmt.n(n), ...values});
}

/// A keyword list's text, as the phone reads it before sending (the server reads the file again itself).
class DecodedFile {
  DecodedFile(this.text, {required this.unicode, required this.reencode});
  final String text;

  /// False when it isn't UTF-8 or UTF-16: read as Western European, like the server does.
  final bool unicode;

  /// True when what's shown should be sent as UTF-8 text rather than the file's own bytes (UTF-16 without a mark).
  final bool reencode;
}

String _utf16(Uint8List b, int start, {required bool little}) {
  final units = <int>[];
  for (var i = start; i + 1 < b.length; i += 2) {
    units.add(little ? b[i] | (b[i + 1] << 8) : (b[i] << 8) | b[i + 1]);
  }
  return String.fromCharCodes(units);
}

DecodedFile decodeKeywordFile(Uint8List bytes) {
  if (bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xfe) return DecodedFile(_utf16(bytes, 2, little: true), unicode: true, reencode: false);
  if (bytes.length >= 2 && bytes[0] == 0xfe && bytes[1] == 0xff) return DecodedFile(_utf16(bytes, 2, little: false), unicode: true, reencode: false);
  final head = bytes.sublist(0, bytes.length < 400 ? bytes.length : 400);
  int zeros(int from) {
    var n = 0;
    for (var i = from; i < head.length; i += 2) {
      if (head[i] == 0) n++;
    }
    return n;
  }

  if (head.length > 3 && zeros(1) > head.length / 4) return DecodedFile(_utf16(bytes, 0, little: true), unicode: true, reencode: true);
  if (head.length > 3 && zeros(0) > head.length / 4) return DecodedFile(_utf16(bytes, 0, little: false), unicode: true, reencode: true);
  try {
    return DecodedFile(utf8.decode(bytes), unicode: true, reencode: false);
  } on FormatException {
    // Not Unicode: shown as Western European (the server reads it as cp1252, the web's default choice), sent as it is.
    return DecodedFile(latin1.decode(bytes), unicode: false, reencode: false);
  }
}

/// One keyword per line, or a table with a keyword column (comma, semicolon or tab; "sep=" first line; quotes).
List<List<String>> _readRows(String source) {
  var text = source.replaceFirst('﻿', '');
  final end = RegExp(r'\r\n|\r|\n').firstMatch(text);
  final first = end == null ? text : text.substring(0, end.start);
  final sep = RegExp(r'^sep=(.)$', caseSensitive: false).firstMatch(first.trim());
  var delimiter = ',';
  if (sep != null) {
    delimiter = sep.group(1)!;
    text = end == null ? '' : text.substring(end.end);
  } else {
    final counts = {',': 0, ';': 0, '\t': 0};
    var quoted = false;
    for (final ch in first.split('')) {
      if (ch == '"') {
        quoted = !quoted;
      } else if (!quoted && counts.containsKey(ch)) {
        counts[ch] = counts[ch]! + 1;
      }
    }
    for (final d in [',', ';', '\t']) {
      if (counts[d]! > counts[delimiter]!) delimiter = d;
    }
  }
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      quoted = true;
    } else if (ch == delimiter) {
      row.add(cell.toString());
      cell.clear();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(cell.toString());
      cell.clear();
      rows.add(row);
      row = <String>[];
    } else {
      cell.write(ch);
    }
  }
  row.add(cell.toString());
  rows.add(row);
  return rows.where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
}

const _headerNames = {'keyword', 'keywords', 'query', 'queries', 'search term', 'term', 'mot-clé', 'mot clé', 'mots-clés', 'mot-cle', 'requête', 'requete'};

class KeywordList {
  KeywordList(this.keywords, this.repeated);
  final List<String> keywords;
  final int repeated;
}

KeywordList readKeywords(String source) {
  final rows = _readRows(source);
  if (rows.isEmpty) return KeywordList(const [], 0);
  final at = rows.first.map((c) => c.trim().toLowerCase()).toList().indexWhere(_headerNames.contains);
  final cells = at >= 0 ? rows.skip(1).where((r) => at < r.length).map((r) => r[at]) : rows.map((r) => r.first);
  final seen = <String>{};
  final out = <String>[];
  var repeated = 0;
  for (final c in cells) {
    final k = c.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (k.isEmpty || k.length > 300) continue;
    if (!seen.add(k.toLowerCase())) {
      repeated++;
      continue;
    }
    out.add(k);
  }
  return KeywordList(out, repeated);
}

/// The web's COUNTRY_CODES (mockup.js): any country a keyword list can be checked in.
const countryCodes = [
  'AD',
  'AE',
  'AF',
  'AG',
  'AI',
  'AL',
  'AM',
  'AO',
  'AQ',
  'AR',
  'AS',
  'AT',
  'AU',
  'AW',
  'AX',
  'AZ',
  'BA',
  'BB',
  'BD',
  'BE',
  'BF',
  'BG',
  'BH',
  'BI',
  'BJ',
  'BL',
  'BM',
  'BN',
  'BO',
  'BQ',
  'BR',
  'BS',
  'BT',
  'BW',
  'BY',
  'BZ',
  'CA',
  'CC',
  'CD',
  'CF',
  'CG',
  'CH',
  'CI',
  'CK',
  'CL',
  'CM',
  'CN',
  'CO',
  'CR',
  'CU',
  'CV',
  'CW',
  'CX',
  'CY',
  'CZ',
  'DE',
  'DJ',
  'DK',
  'DM',
  'DO',
  'DZ',
  'EC',
  'EE',
  'EG',
  'EH',
  'ER',
  'ES',
  'ET',
  'FI',
  'FJ',
  'FK',
  'FM',
  'FO',
  'FR',
  'GA',
  'GB',
  'GD',
  'GE',
  'GF',
  'GG',
  'GH',
  'GI',
  'GL',
  'GM',
  'GN',
  'GP',
  'GQ',
  'GR',
  'GS',
  'GT',
  'GU',
  'GW',
  'GY',
  'HK',
  'HN',
  'HR',
  'HT',
  'HU',
  'ID',
  'IE',
  'IL',
  'IM',
  'IN',
  'IO',
  'IQ',
  'IR',
  'IS',
  'IT',
  'JE',
  'JM',
  'JO',
  'JP',
  'KE',
  'KG',
  'KH',
  'KI',
  'KM',
  'KN',
  'KP',
  'KR',
  'KW',
  'KY',
  'KZ',
  'LA',
  'LB',
  'LC',
  'LI',
  'LK',
  'LR',
  'LS',
  'LT',
  'LU',
  'LV',
  'LY',
  'MA',
  'MC',
  'MD',
  'ME',
  'MF',
  'MG',
  'MH',
  'MK',
  'ML',
  'MM',
  'MN',
  'MO',
  'MP',
  'MQ',
  'MR',
  'MS',
  'MT',
  'MU',
  'MV',
  'MW',
  'MX',
  'MY',
  'MZ',
  'NA',
  'NC',
  'NE',
  'NF',
  'NG',
  'NI',
  'NL',
  'NO',
  'NP',
  'NR',
  'NU',
  'NZ',
  'OM',
  'PA',
  'PE',
  'PF',
  'PG',
  'PH',
  'PK',
  'PL',
  'PM',
  'PN',
  'PR',
  'PS',
  'PT',
  'PW',
  'PY',
  'QA',
  'RE',
  'RO',
  'RS',
  'RU',
  'RW',
  'SA',
  'SB',
  'SC',
  'SD',
  'SE',
  'SG',
  'SH',
  'SI',
  'SJ',
  'SK',
  'SL',
  'SM',
  'SN',
  'SO',
  'SR',
  'SS',
  'ST',
  'SV',
  'SX',
  'SY',
  'SZ',
  'TC',
  'TD',
  'TF',
  'TG',
  'TH',
  'TJ',
  'TK',
  'TL',
  'TM',
  'TN',
  'TO',
  'TR',
  'TT',
  'TV',
  'TW',
  'TZ',
  'UA',
  'UG',
  'UM',
  'US',
  'UY',
  'UZ',
  'VA',
  'VC',
  'VE',
  'VG',
  'VI',
  'VN',
  'VU',
  'WF',
  'WS',
  'XK',
  'YE',
  'YT',
  'ZA',
  'ZM',
  'ZW',
];

/// The web's LANGUAGE_CODES with their English names (the web asks the browser for names; the phone has no such list,
/// so the names go through tr(), which gives the French the web already has for most of them).
const languageNames = {
  'af': 'Afrikaans',
  'ar': 'Arabic',
  'az': 'Azerbaijani',
  'bg': 'Bulgarian',
  'bn': 'Bangla',
  'ca': 'Catalan',
  'cs': 'Czech',
  'da': 'Danish',
  'de': 'German',
  'el': 'Greek',
  'en': 'English',
  'es': 'Spanish',
  'et': 'Estonian',
  'fa': 'Persian',
  'fi': 'Finnish',
  'fil': 'Filipino',
  'fr': 'French',
  'he': 'Hebrew',
  'hi': 'Hindi',
  'hr': 'Croatian',
  'hu': 'Hungarian',
  'hy': 'Armenian',
  'id': 'Indonesian',
  'it': 'Italian',
  'ja': 'Japanese',
  'ka': 'Georgian',
  'kk': 'Kazakh',
  'ko': 'Korean',
  'lt': 'Lithuanian',
  'lv': 'Latvian',
  'ms': 'Malay',
  'nb': 'Norwegian Bokmål',
  'nl': 'Dutch',
  'pa': 'Punjabi',
  'pl': 'Polish',
  'pt': 'Portuguese',
  'ro': 'Romanian',
  'ru': 'Russian',
  'si': 'Sinhala',
  'sk': 'Slovak',
  'sl': 'Slovenian',
  'sq': 'Albanian',
  'sr': 'Serbian',
  'sv': 'Swedish',
  'sw': 'Swahili',
  'ta': 'Tamil',
  'te': 'Telugu',
  'th': 'Thai',
  'tr': 'Turkish',
  'uk': 'Ukrainian',
  'ur': 'Urdu',
  'uz': 'Uzbek',
  'vi': 'Vietnamese',
  'zh': 'Chinese',
};

/// Reads a server answer's part through the Json helpers (they only apply to a static Object?, never to dynamic).
Object? J(Object? x) => x;
