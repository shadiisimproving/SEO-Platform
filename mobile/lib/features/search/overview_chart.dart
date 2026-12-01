import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';

/// Overview's chart: the toolkit's LineArea look (one smooth cobalt line, soft fill, the period before dashed), plus what
/// only Overview draws: Google update bands, note and finished-task markers, and the days not final yet dotted.
/// (LineArea has no bands or markers; this can move to the toolkit.)
class OvChart extends StatelessWidget {
  const OvChart({
    super.key,
    required this.days,
    required this.now,
    this.was,
    this.invert = false,
    this.freshAt = -1,
    this.bands = const [],
    this.marks = const [],
    this.fmt,
    this.height = 200,
    this.semantic,
  });
  final List<String> days;
  final List<num?> now;
  final List<num?>? was;
  final bool invert;
  final int freshAt; // first day not final yet, -1 for none
  final List<(int from, int to, String name)> bands;
  final List<(int at, String text)> marks;
  final String Function(num v)? fmt;
  final double height;
  final String? semantic;

  static String label(String key) {
    if (key.length > 10) {
      final t = DateTime.tryParse(key);
      if (t != null) return '${Fmt.dayShort(key.substring(0, 10))} ${t.hour.toString().padLeft(2, '0')}:00';
    }
    return Day.valid(key) ? Fmt.day(key) : key;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (now.whereType<num>().isEmpty) return SizedBox(height: height, child: Center(child: Text(tr('No data for this period'), style: TextStyle(color: c.muted))));
    double y(num v) => (invert ? -v : v).toDouble();
    List<FlSpot> spots(List<num?> v, int from, int to) => [for (var i = from; i <= to && i < v.length; i++) if (v[i] != null) FlSpot(i.toDouble(), y(v[i]!))];
    final all = [...now.whereType<num>(), ...?was?.whereType<num>()].map(y).toList();
    var lo = all.reduce(math.min), hi = all.reduce(math.max);
    if (!invert && lo > 0) lo = 0;
    if (hi == lo) hi = lo + 1;
    final pad = (hi - lo) * .08;
    String f(double v) => fmt?.call(invert ? -v : v) ?? Fmt.n(invert ? -v : v);
    final last = now.length - 1;
    final solidEnd = freshAt > 0 ? freshAt - 1 : (freshAt == 0 ? -1 : last);
    final bars = <LineChartBarData>[
      LineChartBarData(
        spots: spots(now, 0, math.max(solidEnd, 0)), isCurved: true, preventCurveOverShooting: true, color: c.blue, barWidth: 2.4, dotData: FlDotData(show: now.length == 1),
        belowBarData: BarAreaData(show: !invert, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.blue.withValues(alpha: .22), c.blue.withValues(alpha: 0)])),
      ),
      if (was != null && was!.whereType<num>().isNotEmpty)
        LineChartBarData(spots: spots(was!, 0, was!.length - 1), isCurved: true, preventCurveOverShooting: true, color: c.prev, barWidth: 1.6, dashArray: const [4, 4], dotData: const FlDotData(show: false)),
      if (freshAt >= 0)
        LineChartBarData(spots: spots(now, math.max(0, freshAt - 1), last), isCurved: true, preventCurveOverShooting: true, color: c.blue, barWidth: 2, dashArray: const [2, 3], dotData: const FlDotData(show: false)),
    ];
    final wasIndex = bars.length > 1 && was != null && was!.whereType<num>().isNotEmpty ? 1 : -1;
    return Semantics(
      label: semantic,
      child: SizedBox(
        height: height,
        child: LineChart(
          LineChartData(
            minY: invert ? lo - pad : lo,
            maxY: hi + pad,
            minX: 0,
            maxX: (math.max(now.length, was?.length ?? 0) - 1).toDouble().clamp(1, double.infinity),
            gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: (hi - lo + pad) / 3, getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1)),
            borderData: FlBorderData(show: false),
            rangeAnnotations: RangeAnnotations(verticalRangeAnnotations: [
              for (final b in bands) VerticalRangeAnnotation(x1: b.$1.toDouble(), x2: math.max(b.$2.toDouble(), b.$1 + .4), color: c.warn.withValues(alpha: .12)),
            ]),
            extraLinesData: ExtraLinesData(verticalLines: [
              for (final m in marks) VerticalLine(x: m.$1.toDouble(), color: c.text2.withValues(alpha: .55), strokeWidth: 1.2, dashArray: const [3, 3]),
            ]),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(), rightTitles: const AxisTitles(), bottomTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true, reservedSize: 40, interval: (hi - lo + pad) / 3,
                  getTitlesWidget: (v, meta) => v == meta.max || v == meta.min && invert ? const SizedBox.shrink() : Text(fmt == null ? Fmt.compact(invert ? -v : v) : f(v), style: TextStyle(fontSize: 11, color: c.muted)),
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => c.ink,
                fitInsideHorizontally: true,
                getTooltipItems: (items) => [
                  for (final it in items)
                    if (it.barIndex == 0 || it.barIndex == wasIndex)
                      LineTooltipItem(
                        () {
                          final i = it.x.toInt();
                          if (it.barIndex != 0) return '${tr('Before')}: ${f(it.y)}';
                          final head = i < days.length ? label(days[i]) : '';
                          final notFinal = freshAt >= 0 && i >= freshAt ? ' · ${tr('not final')}' : '';
                          final notes = [for (final m in marks) if (m.$1 == i) m.$2, for (final b in bands) if (b.$1 <= i && i <= b.$2) b.$3];
                          return '$head$notFinal\n${f(it.y)}${notes.isEmpty ? '' : '\n${notes.join('\n')}'}';
                        }(),
                        TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 12),
                      )
                    else
                      null,
                ],
              ),
            ),
            lineBarsData: bars,
          ),
          duration: const Duration(milliseconds: 250),
        ),
      ),
    );
  }
}
