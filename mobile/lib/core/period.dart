import 'dart:convert';

import '../i18n/words.dart';
import 'format.dart';

/// One date range for the whole app, the same rules as the web's UI.range (design/mockups/mockup.js):
/// presets end on the last day with data; Search Console screens send the preset itself ([search]) and the server ends it
/// on Google's last final day; day-based screens send dates ([days]).
class Period {
  const Period({this.preset = '28d', this.from, this.to, this.compare = 'prev', this.cfrom});
  final String preset; // 24h 7d 28d 3m 6m 12m 16m tm lm custom
  final String? from, to; // when preset == custom
  final String compare; // prev yoy custom none
  final String? cfrom; // when compare == custom

  static const presets = [
    ['24h', 'Last 24 hours'], ['7d', 'Last 7 days'], ['28d', 'Last 28 days'], ['3m', 'Last 3 months'], ['6m', 'Last 6 months'],
    ['12m', 'Last 12 months'], ['16m', 'Last 16 months'], ['tm', 'This month'], ['lm', 'Last month'],
  ];
  static const compares = [['prev', 'vs previous period'], ['yoy', 'vs last year'], ['custom', 'Custom dates…'], ['none', 'No comparison']];
  static const quick = ['7d', '28d', '3m', '12m'];

  Period copyWith({String? preset, String? from, String? to, String? compare, String? cfrom}) =>
      Period(preset: preset ?? this.preset, from: from ?? this.from, to: to ?? this.to, compare: compare ?? this.compare, cfrom: cfrom ?? this.cfrom);

  String toJson() => jsonEncode({'preset': preset, 'from': from, 'to': to, 'compare': compare, 'cfrom': cfrom});

  static Period fromJson(String? s) {
    if (s == null) return const Period();
    try {
      final m = jsonDecode(s) as Map<String, dynamic>;
      var p = Period(preset: m['preset'] ?? '28d', from: m['from'], to: m['to'], compare: m['compare'] ?? 'prev', cfrom: m['cfrom']);
      if (!presets.any((x) => x[0] == p.preset) && !(p.preset == 'custom' && Day.valid(p.from) && Day.valid(p.to))) p = p.copyWith(preset: '28d');
      if (!compares.any((x) => x[0] == p.compare) || (p.compare == 'custom' && !Day.valid(p.cfrom))) p = Period(preset: p.preset, from: p.from, to: p.to);
      return p;
    } catch (_) {
      return const Period();
    }
  }

  /// "range=28d&compare=prev" for Search Console screens.
  Map<String, String> search() => {
        'range': preset,
        'compare': compare,
        if (preset == 'custom') 'from': from!,
        if (preset == 'custom') 'to': to!,
        if (compare == 'custom') 'cfrom': cfrom!,
      };

  /// The window ending on [last] (the screen's or the site's last day with data).
  Window window(String last) {
    var f = last, t = last;
    switch (preset) {
      case '24h':
        break;
      case '7d':
        f = Day.add(last, -6);
      case '28d':
        f = Day.add(last, -27);
      case '3m':
        f = Day.monthsBack(last, 3);
      case '6m':
        f = Day.monthsBack(last, 6);
      case '12m':
        f = Day.monthsBack(last, 12);
      case '16m':
        f = Day.monthsBack(last, 16);
      case 'tm':
        f = '${last.substring(0, 7)}-01';
      case 'lm':
        final first = Day.parse('${last.substring(0, 7)}-01');
        f = Day.iso(DateTime(first.year, first.month - 1, 1));
        t = Day.iso(DateTime(first.year, first.month, 0));
      case 'custom':
        f = from!;
        t = to!;
      default:
        f = Day.add(last, -27);
    }
    final n = Day.count(f, t);
    String? cf, ct;
    if (compare == 'prev') {
      ct = Day.add(f, -1);
      cf = Day.add(ct, -(n - 1));
    } else if (compare == 'yoy') {
      cf = Day.add(f, -364);
      ct = Day.add(t, -364);
    } else if (compare == 'custom') {
      cf = cfrom;
      ct = Day.add(cfrom!, n - 1);
    }
    return Window(f, t, cf, ct);
  }

  /// "from=…&to=…&compare_from=…&compare_to=…" plus the shared range, for day-based screens (Google Analytics).
  Map<String, String> days(String last) {
    final w = window(last);
    return {
      'from': w.from,
      'to': w.to,
      if (w.compareFrom != null) 'compare_from': w.compareFrom!,
      if (w.compareTo != null) 'compare_to': w.compareTo!,
      'range': preset == '24h' ? '7d' : preset,
      'compare': compare,
      if (compare == 'custom') 'cfrom': cfrom!,
    };
  }

  /// "28 days", "3 months"… for the top bar chip.
  String get short {
    switch (preset) {
      case '24h':
        return tr('24 hours');
      case '7d':
        return tr('7 days');
      case '28d':
        return tr('28 days');
      case '3m':
        return tr('3 months');
      case '6m':
        return tr('6 months');
      case '12m':
        return tr('12 months');
      case '16m':
        return tr('16 months');
      case 'tm':
        return tr('This month');
      case 'lm':
        return tr('Last month');
      default:
        return Fmt.rangeShort(from!, to!); // the top bar's chip: short, so the site beside it stays readable
    }
  }

  String get label => preset == 'custom' ? Fmt.range(from!, to!) : tr(presets.firstWhere((p) => p[0] == preset)[1]);

  @override
  bool operator ==(Object other) => other is Period && other.toJson() == toJson();
  @override
  int get hashCode => toJson().hashCode;
}

class Window {
  Window(this.from, this.to, this.compareFrom, this.compareTo);
  final String from, to;
  final String? compareFrom, compareTo;
  int get days => Day.count(from, to);
  String get compareLabel => compareFrom == null ? tr('No comparison') : '${tr('vs')} ${Fmt.range(compareFrom!, compareTo!)}';
}
