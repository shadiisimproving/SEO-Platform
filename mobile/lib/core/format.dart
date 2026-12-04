import 'package:intl/intl.dart';

import '../i18n/words.dart';

/// Days as 'YYYY-MM-DD' strings, like the server sends them.
class Day {
  static final _re = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static bool valid(String? s) => s != null && _re.hasMatch(s) && iso(parse(s)) == s;
  static DateTime parse(String s) => DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), int.parse(s.substring(8, 10)));
  static String iso(DateTime d) => '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  static String add(String s, int n) {
    final d = parse(s);
    return iso(DateTime(d.year, d.month, d.day + n));
  }

  static int count(String a, String b) => parse(b).difference(parse(a)).inDays + 1;
  static String monthsBack(String s, int n) {
    final d = parse(s);
    return add(iso(DateTime(d.year, d.month - n, d.day)), 1);
  }

  static String yesterday() => iso(DateTime.now().subtract(const Duration(days: 1)));
}

/// Numbers and dates in the person's language (French: "38,5 %", "29 nov.").
class Fmt {
  static String get _locale => Words.lang == 'fr' ? 'fr_FR' : 'en_GB';

  static String n(num? n, {int decimals = 0}) {
    if (n == null) return '—';
    final f = NumberFormat.decimalPatternDigits(locale: _locale, decimalDigits: decimals);
    return _spaces(f.format(n));
  }

  /// 1.2k, 34k, 1.2M for tight spots.
  static String compact(num? n) => n == null ? '—' : _spaces(NumberFormat.compact(locale: _locale).format(n));

  static String pct(num? n, {int decimals = 0}) {
    if (n == null) return '—';
    return _spaces(NumberFormat.decimalPercentPattern(locale: _locale, decimalDigits: decimals).format(n / 100));
  }

  /// French groups thousands with a narrow no-break space (U+202F), which Geist doesn't have, so "6 888" printed "6888".
  /// A plain no-break space keeps the gap and never wraps.
  static String _spaces(String s) => s.replaceAll('\u202F', '\u00A0');

  static String pos(num? p) => p == null ? '—' : (p == p.roundToDouble() ? p.toInt().toString() : n(p, decimals: 1));

  static String day(String s) => DateFormat('d MMM y', _locale).format(Day.parse(s));
  static String dayShort(String s) => DateFormat('d MMM', _locale).format(Day.parse(s));
  static String range(String a, String b) {
    if (a == b) return day(a);
    if (a.substring(0, 4) == b.substring(0, 4)) return '${dayShort(a)} – ${day(b)}';
    return '${day(a)} – ${day(b)}';
  }

  /// A range short enough for a chip: "1–28 Nov", "3 Oct – 28 Nov", "3 Dec 25 – 28 Jan 26". The full form stays in [range].
  static String rangeShort(String a, String b) {
    if (a == b) return dayShort(a);
    final x = Day.parse(a), y = Day.parse(b);
    if (x.year == y.year && x.month == y.month) return '${x.day}–${dayShort(b)}';
    if (x.year == y.year) return '${dayShort(a)} – ${dayShort(b)}';
    final f = DateFormat("d MMM ''yy", _locale);
    return '${f.format(x)} – ${f.format(y)}';
  }

  /// "2 h ago", "3 days ago" from a server timestamp ('2026-11-30 07:12:00' or ISO).
  static String ago(String? stamp) {
    if (stamp == null || stamp.isEmpty) return '';
    final t = DateTime.tryParse(stamp.replaceFirst(' ', 'T'));
    if (t == null) return stamp;
    final d = DateTime.now().difference(t.isUtc ? t.toLocal() : t);
    if (d.inMinutes < 1) return tr('just now');
    if (d.inMinutes < 60) return tr('{n} min ago').replaceAll('{n}', '${d.inMinutes}');
    if (d.inHours < 24) return tr('{n} h ago').replaceAll('{n}', '${d.inHours}');
    if (d.inDays < 30) return (d.inDays == 1 ? tr('1 day ago') : tr('{n} days ago')).replaceAll('{n}', '${d.inDays}');
    return day(Day.iso(t));
  }
}
