import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../core/format.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';

/// The app's charts, drawn the way the web's cb-chart.js draws them: one smooth cobalt line with a soft fade under it, the
/// period before as a grey dashed line, no stripes. Positions (smaller is better) are drawn upside down: [invert].

/// The main chart: this period vs the one before, by day.
class LineArea extends StatelessWidget {
  const LineArea({super.key, required this.now, this.was, this.labels, this.height = 180, this.invert = false, this.color, this.valueLabel, this.semantic});
  final List<num?> now;
  final List<num?>? was;
  final List<String>? labels; // days, for the touch tip
  final double height;
  final bool invert;
  final Color? color;
  final String Function(num v)? valueLabel;
  final String? semantic;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final col = color ?? c.blue;
    if (now.whereType<num>().isEmpty) return SizedBox(height: height, child: Center(child: Text(tr('No data for this period'), style: TextStyle(color: c.muted))));
    List<FlSpot> spots(List<num?> v) => [for (var i = 0; i < v.length; i++) if (v[i] != null) FlSpot(i.toDouble(), (invert ? -v[i]! : v[i]!).toDouble())];
    final all = [...now.whereType<num>(), ...?was?.whereType<num>()].map((e) => (invert ? -e : e).toDouble()).toList();
    var lo = all.reduce(math.min), hi = all.reduce(math.max);
    if (!invert && lo > 0) lo = 0;
    if (hi == lo) hi = lo + 1;
    final pad = (hi - lo) * .08;
    final step = niceStep((hi - lo + pad) / 3, whole: !invert || (hi - lo) >= 3);
    String fmt(double v) => valueLabel?.call(invert ? -v : v) ?? Fmt.n(invert ? -v : v, decimals: (hi - lo) < 10 && (invert) ? 1 : 0);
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
            gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: step, getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1)),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(), rightTitles: const AxisTitles(), bottomTitles: const AxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true, reservedSize: 40, interval: step,
                  getTitlesWidget: (v, meta) => v == meta.max || v == meta.min && invert ? const SizedBox.shrink() : Text(Fmt.compact(invert ? -v : v), style: TextStyle(fontSize: 11, color: c.muted)),
                ),
              ),
            ),
            lineTouchData: LineTouchData(
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => c.ink,
                getTooltipItems: (items) => [
                  for (final it in items)
                    LineTooltipItem(
                      '${it.barIndex == 0 && labels != null && it.x.toInt() < labels!.length ? '${Fmt.dayShort(labels![it.x.toInt()])}\n' : ''}${it.barIndex == 0 ? '' : '${tr('Before')}: '}${fmt(it.y)}',
                      TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 12),
                    ),
                ],
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots(now), isCurved: true, preventCurveOverShooting: true, color: col, barWidth: 2.4, dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: !invert, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [col.withValues(alpha: .22), col.withValues(alpha: 0)])),
              ),
              if (was != null)
                LineChartBarData(spots: spots(was!), isCurved: true, preventCurveOverShooting: true, color: c.prev, barWidth: 1.6, dashArray: const [4, 4], dotData: const FlDotData(show: false)),
            ],
          ),
          duration: const Duration(milliseconds: 250),
        ),
      ),
    );
  }
}

/// The small chart inside a number card (no axes, no touch).
class MiniArea extends StatelessWidget {
  const MiniArea({super.key, required this.now, this.was, this.height = 30, this.invert = false, this.color});
  final List<num?> now;
  final List<num?>? was;
  final double height;
  final bool invert;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final col = color ?? c.blue;
    return ExcludeSemantics(child: SizedBox(height: height, width: double.infinity, child: CustomPaint(painter: _MiniPainter(now, was, col, c.prev, invert))));
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.now, this.was, this.color, this.prev, this.invert);
  final List<num?> now;
  final List<num?>? was;
  final Color color, prev;
  final bool invert;

  @override
  void paint(Canvas canvas, Size size) {
    final vals = [...now.whereType<num>(), ...?was?.whereType<num>()];
    if (vals.length < 2) return;
    var lo = vals.reduce(math.min).toDouble(), hi = vals.reduce(math.max).toDouble();
    if (!invert && lo > 0) lo = 0;
    if (hi == lo) hi = lo + 1;
    Path line(List<num?> v) {
      final p = Path();
      final pts = <Offset>[];
      for (var i = 0; i < v.length; i++) {
        if (v[i] == null) continue;
        final x = v.length == 1 ? 0.0 : i / (v.length - 1) * size.width;
        var t = (v[i]!.toDouble() - lo) / (hi - lo);
        if (invert) t = 1 - t;
        pts.add(Offset(x, size.height - 2 - t * (size.height - 4)));
      }
      if (pts.isEmpty) return p;
      p.moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = Offset((pts[i].dx + pts[i + 1].dx) / 2, (pts[i].dy + pts[i + 1].dy) / 2);
        p.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      }
      p.lineTo(pts.last.dx, pts.last.dy);
      return p;
    }

    if (was != null && was!.whereType<num>().length > 1) {
      final dashed = line(was!);
      final paint = Paint()..color = prev..style = PaintingStyle.stroke..strokeWidth = 1.2;
      for (final m in dashed.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 7) {
          canvas.drawPath(m.extractPath(d, math.min(d + 3.5, m.length)), paint);
        }
      }
    }
    final p = line(now);
    if (!invert) {
      final fill = Path.from(p)..lineTo(size.width, size.height)..lineTo(0, size.height)..close();
      canvas.drawPath(fill, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .22), color.withValues(alpha: 0)]).createShader(Offset.zero & size));
    }
    canvas.drawPath(p, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.8..strokeCap = StrokeCap.round);
  }

  @override
  bool shouldRepaint(_MiniPainter old) => old.now != now || old.was != was || old.color != color;
}

/// A tiny trend line (keyword cards): positions, so a line going up is a keyword going up.
class Spark extends StatelessWidget {
  const Spark(this.values, {super.key, this.width = 52, this.height = 22, this.invert = true});
  final List<num?> values;
  final double width, height;
  final bool invert;
  @override
  Widget build(BuildContext context) => SizedBox(width: width, height: height, child: MiniArea(now: values, height: height, invert: invert));
}

/// Bars, one per row with its label and number (Visits by channel, Leads by channel…). [values] share one scale.
class BarRows extends StatelessWidget {
  const BarRows({super.key, required this.rows, this.color, this.format});
  final List<BarRow> rows;
  final Color? color;
  final String Function(num v)? format;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final top = rows.fold<num>(0, (m, r) => math.max(m, r.value));
    return Column(children: [
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Semantics(
            label: '${r.label}: ${format?.call(r.value) ?? Fmt.n(r.value)}',
            excludeSemantics: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (r.leading != null) Padding(padding: const EdgeInsets.only(right: 6), child: r.leading!),
                Expanded(child: Text(r.label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                Text(format?.call(r.value) ?? Fmt.n(r.value), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                if (r.trailing != null) Padding(padding: const EdgeInsets.only(left: 6), child: r.trailing!),
              ]),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: Stack(children: [
                  Container(height: 6, color: c.track),
                  FractionallySizedBox(widthFactor: top == 0 ? 0 : (r.value / top).clamp(0, 1).toDouble(), child: Container(height: 6, color: r.color ?? color ?? c.blue)),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }
}

class BarRow {
  const BarRow(this.label, this.value, {this.color, this.leading, this.trailing});
  final String label;
  final num value;
  final Color? color;
  final Widget? leading, trailing;
}

/// Now vs before, side by side per group (Keyword positions: Top 3, 4–10, 11–20, Lower).
class PairedBars extends StatelessWidget {
  const PairedBars({super.key, required this.groups, this.height = 140});
  final List<(String label, num now, num was)> groups;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final top = groups.fold<num>(1, (m, g) => math.max(m, math.max(g.$2, g.$3))).toDouble();
    return SizedBox(
      height: height,
      child: BarChart(
        BarChartData(
          maxY: top * 1.15,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              getTooltipColor: (_) => c.ink,
              getTooltipItem: (g, gi, rod, ri) => BarTooltipItem('${ri == 0 ? tr('Now') : tr('Before')}: ${Fmt.n(rod.toY)}', TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 12)),
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(), rightTitles: const AxisTitles(), leftTitles: const AxisTitles(),
            bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 24, getTitlesWidget: (v, _) => Padding(padding: const EdgeInsets.only(top: 6), child: Text(groups[v.toInt()].$1, style: TextStyle(fontSize: 11.5, color: c.text2))))),
          ),
          barGroups: [
            for (var i = 0; i < groups.length; i++)
              BarChartGroupData(x: i, barsSpace: 3, barRods: [
                BarChartRodData(toY: groups[i].$2.toDouble(), color: c.blue, width: 14, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                BarChartRodData(toY: groups[i].$3.toDouble(), color: c.prev, width: 14, borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
              ]),
          ],
        ),
      ),
    );
  }
}

/// Share of a whole (Assistants, link quality): a ring with its legend under it.
class Donut extends StatelessWidget {
  const Donut({super.key, required this.parts, this.size = 140, this.center});
  final List<(String label, num value, Color color)> parts;
  final double size;
  final String? center;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final total = parts.fold<num>(0, (s, p) => s + p.$2);
    return Column(children: [
      SizedBox(
        width: size, height: size,
        child: Stack(alignment: Alignment.center, children: [
          PieChart(PieChartData(
            centerSpaceRadius: size * .32,
            sectionsSpace: 2,
            sections: [for (final p in parts) PieChartSectionData(value: p.$2.toDouble(), color: p.$3, radius: size * .16, showTitle: false)],
          )),
          if (center != null) Text(center!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        ]),
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 14, runSpacing: 6, alignment: WrapAlignment.center, children: [
        for (final p in parts)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: p.$3, shape: BoxShape.circle)),
            const SizedBox(width: 5),
            Text('${p.$1} ${total == 0 ? '' : Fmt.pct(p.$2 * 100 / total)}', style: TextStyle(fontSize: 12, color: c.text2)),
          ]),
      ]),
    ]);
  }
}

/// Columns over time (new pages per month, AI visits per week), with the value on tap.
class Columns extends StatelessWidget {
  const Columns({super.key, required this.values, required this.labels, this.height = 150, this.color, this.second, this.secondColor});
  final List<num> values;
  final List<String> labels;
  final List<num>? second; // e.g. "you" next to "them"
  final double height;
  final Color? color, secondColor;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final top = [...values, ...?second].fold<num>(1, math.max).toDouble();
    final every = math.max(1, (top / 3).ceil()).toDouble(); // whole-number steps: never 0.667 or 1.33 on a count
    final step = (labels.length / 6).ceil().clamp(1, 1000);
    return SizedBox(
      height: height,
      child: BarChart(BarChartData(
        maxY: math.max(top * 1.12, every * 3),
        gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: every, getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1)),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => c.ink,
            getTooltipItem: (g, gi, rod, ri) => BarTooltipItem('${labels[g.x]}\n${Fmt.n(rod.toY)}', TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 12)),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(), rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 34, interval: every, getTitlesWidget: (v, m) => v == m.max ? const SizedBox.shrink() : Text(Fmt.compact(v), style: TextStyle(fontSize: 11, color: c.muted)))),
          bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 22, getTitlesWidget: (v, _) => v.toInt() % step == 0 ? Padding(padding: const EdgeInsets.only(top: 5), child: Text(labels[v.toInt()], style: TextStyle(fontSize: 10.5, color: c.text2))) : const SizedBox.shrink())),
        ),
        barGroups: [
          for (var i = 0; i < values.length; i++)
            BarChartGroupData(x: i, barsSpace: 2, barRods: [
              BarChartRodData(toY: values[i].toDouble(), color: color ?? c.blue, width: math.max(3, 180 / values.length).clamp(3, 16).toDouble(), borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
              if (second != null) BarChartRodData(toY: second![i].toDouble(), color: secondColor ?? c.them, width: math.max(3, 180 / values.length).clamp(3, 16).toDouble(), borderRadius: const BorderRadius.vertical(top: Radius.circular(3))),
            ]),
        ],
      )),
    );
  }
}

/// A round axis step: 1, 2, 5, 10, 20, 50… (whole numbers for counts), so a scale never reads 0.36 or 32.8.
double niceStep(double raw, {bool whole = true}) {
  if (raw <= 0 || raw.isNaN) return 1;
  final mag = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / mag;
  final step = (f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10) * mag;
  return whole ? math.max(1, step.roundToDouble()) : step;
}
