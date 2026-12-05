import 'dart:convert';

import 'format.dart';
import 'load.dart';

/// Small text and JSON helpers that several areas need. They used to be copied into each area (step J clean-up).

/// Short names for the `Json` getters, as plain functions (`asMap(x)` is `x.map`).
Map<String, Object?> asMap(Object? x) => x.map;
List<Object?> asList(Object? x) => x.list;
num? asNum(Object? x) => x.number;
String? asStr(Object? x) => x.str;

/// One decimal, dropped when it is ,0: 3.24 → "3.2", 3.96 → "4", null → "—".
String dec1(num? v) {
  if (v == null) return '—';
  final r = (v * 10).round() / 10;
  return Fmt.n(r, decimals: r == r.roundToDouble() ? 0 : 1);
}

/// An address without https://, www. and the last slash: "site.com/page". An empty one is "/".
String shortUrl(String? url) {
  final s = (url ?? '').replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), '');
  return s.isEmpty ? '/' : s;
}

/// "1200 words" → 1200 (a competitor change's before/after for content).
int? wordsOf(Object? v) {
  final m = RegExp(r'^(\d+) words$').firstMatch('${v ?? ''}');
  return m == null ? null : int.parse(m.group(1)!);
}

/// '' for text that came back as question marks (a page read in the wrong encoding), else the text.
String readable(String? text) {
  final s = text ?? '';
  final marks = '?'.allMatches(s).length;
  return RegExp(r'\?{2,}').hasMatch(s) && marks > s.replaceAll(RegExp(r'[\s?]'), '').length ? '' : s;
}

/// Search engine names for the competitor screens (Keywords has its own list with the tools).
const engineNames = {'google': 'Google', 'bing': 'Bing', 'duckduckgo': 'DuckDuckGo', 'yandex': 'Yandex'};
String engineName(String? id) => engineNames[id] ?? (id ?? '');

/// A list sent as a list or as JSON text (h1, headings, schema): its items as text, blanks dropped. Not a list: null.
List<String>? textItems(Object? value) {
  if (value is List) return _items(value);
  if (value is! String || !RegExp(r'^\s*\[').hasMatch(value)) return null;
  try {
    final parsed = jsonDecode(value);
    return parsed is List ? _items(parsed) : null;
  } catch (_) {
    return null;
  }
}

List<String> _items(List items) => [
      for (final item in items)
        if (_item(item).isNotEmpty) _item(item),
    ];

String _item(Object? x) {
  final v = x is List && x.isNotEmpty ? x.last : x;
  return v is String ? v : '$v';
}
