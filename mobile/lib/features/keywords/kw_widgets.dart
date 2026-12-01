import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'kw_places.dart';

/// Small pieces the Keywords screens share. Written here because the toolkit has no segmented switch, place picker,
/// pill tag or page link yet (said in the area's report so they can move to lib/widgets).

/// Two or three choices side by side (Positions · By bucket · Queries; Search Console · Our checks).
class Seg<T> extends StatelessWidget {
  const Seg({super.key, required this.items, required this.value, required this.onChanged, this.padding = const EdgeInsets.fromLTRB(12, 0, 12, 10)});
  final List<(T, String)> items;
  final T value;
  final ValueChanged<T> onChanged;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: padding,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          for (final it in items)
            Expanded(
              child: Semantics(
                button: true,
                selected: it.$1 == value,
                child: Material(
                  color: it.$1 == value ? c.card : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(9),
                    onTap: () => onChanged(it.$1),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Text(it.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: it.$1 == value ? FontWeight.w700 : FontWeight.w500, color: it.$1 == value ? c.text : c.text2)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

/// A small rounded tag ("AIO ✓ cited", "New", "File"): tone picks the token pair, never a new colour.
enum Tone { blue, plain, up, down, warn, them }

class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.tone = Tone.plain, this.icon});
  final String text;
  final Tone tone;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (bg, fg) = switch (tone) {
      Tone.blue => (c.bluePale, c.blueText),
      Tone.plain => (c.track, c.text2),
      Tone.up => (c.upPale, c.up),
      Tone.down => (c.downPale, c.down),
      Tone.warn => (c.warnPale, c.warn),
      Tone.them => (c.themPale, c.themText),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 1, 7, 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(icon, size: 12, color: fg)),
        Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
      ]),
    );
  }
}

/// The AI column, as Mickaz reads it: "AIO" when Google showed an AI Overview, "✓ cited" when the site is a source.
class AioTag extends StatelessWidget {
  const AioTag(this.state, {super.key, this.full = false});
  final String state;
  final bool full;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    switch (state) {
      case 'cited':
        return Semantics(label: tr("AI Overview shown; you're cited."), excludeSemantics: true, child: Tag('${tr('AIO')} ✓ ${tr('cited')}', tone: Tone.blue));
      case 'overview':
        return Semantics(label: tr('AI Overview shown; other sites are cited, not you.'), excludeSemantics: true, child: Tag(tr('AIO')));
      case 'none':
        return full ? Text(tr('No AI Overview on this search.'), style: TextStyle(color: c.text2, fontSize: 13)) : const SizedBox.shrink();
      default:
        return full ? Text(tr('AI Overview not checked yet.'), style: TextStyle(color: c.text2, fontSize: 13)) : const SizedBox.shrink();
    }
  }
}

/// A page address as a blue link that opens it in the browser ("Home page" for "/").
class PageLinkText extends StatelessWidget {
  const PageLinkText(this.url, {super.key, this.label, this.size = 12.5});
  final String url;
  final String? label;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      link: true,
      label: label ?? url,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => openLink(url),
        child: Text(label ?? url, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600, fontSize: size)),
      ),
    );
  }
}

/// A form field that opens a searchable list (Country, Language, Site): the web's <select>.
class PickField extends StatelessWidget {
  const PickField({super.key, required this.label, required this.value, required this.choices, required this.onChanged, this.anyLabel, this.flags = false});
  final String label;
  final String value;
  final List<(String, String)> choices;
  final ValueChanged<String> onChanged;
  final String? anyLabel;
  final bool flags;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final shown = value.isEmpty ? (anyLabel ?? '') : choices.firstWhere((x) => x.$1 == value, orElse: () => (value, value)).$2;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await _pickSearch(context, title: label, choices: [if (anyLabel != null) ('', anyLabel!), ...choices], current: value, flags: flags);
        if (picked != null) onChanged(picked);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, suffixIcon: Icon(LucideIcons.chevronDown, size: 18, color: c.muted)),
        child: Row(children: [
          if (flags && value.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 6), child: Flag(value, size: 15)),
          Expanded(child: Text(shown, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text, fontSize: 14))),
        ]),
      ),
    );
  }
}

Future<String?> _pickSearch(BuildContext context, {required String title, required List<(String, String)> choices, required String current, bool flags = false}) {
  return openSheet<String>(context, title: title, tall: true, builder: (ctx) {
    var q = '';
    return StatefulBuilder(builder: (ctx, set) {
      final c = C.of(ctx);
      final low = q.toLowerCase();
      final list = choices.where((x) => low.isEmpty || x.$2.toLowerCase().contains(low) || x.$1.toLowerCase() == low).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (choices.length > 12)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TextField(autofocus: false, onChanged: (v) => set(() => q = v), decoration: InputDecoration(hintText: tr('Search'), prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted))),
          ),
        for (final x in list.take(300))
          ListTile(
            contentPadding: EdgeInsets.zero,
            minTileHeight: 44,
            leading: flags && x.$1.isNotEmpty ? Flag(x.$1, size: 18) : null,
            title: Text(x.$2, style: TextStyle(fontWeight: x.$1 == current ? FontWeight.w700 : FontWeight.w500)),
            trailing: x.$1 == current ? Icon(LucideIcons.check, color: c.blue) : null,
            onTap: () => Navigator.pop(ctx, x.$1),
          ),
      ]);
    });
  });
}

/// Country and Language pickers, the web's lists.
class CountryField extends StatelessWidget {
  const CountryField({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => PickField(label: tr('Country'), value: value.toUpperCase(), choices: countryChoices(), onChanged: onChanged, anyLabel: tr('Any country'), flags: true);
}

class LanguageField extends StatelessWidget {
  const LanguageField({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final list = languageChoices();
    if (value.isNotEmpty && !list.any((x) => x.$1 == value)) list.add((value, value)); // a code saved before the list stays picked
    return PickField(label: tr('Language'), value: value, choices: list, onChanged: onChanged, anyLabel: tr('Any language'));
  }
}

/// The site a Competitors-side tab works on. Those screens need one site; with All sites picked, the first one is used
/// (the web's preferred site) and this chip changes it, for this tab only.
class LocalSite extends Notifier<int?> {
  @override
  int? build() => null;
  void set(int? id) => state = id;
}

final kwLocalSiteProvider = NotifierProvider<LocalSite, int?>(LocalSite.new);

int? workingSite(WidgetRef ref) {
  final picked = ref.watch(siteProvider);
  if (picked != null) return picked;
  final sites = ref.watch(bootProvider)?.sites ?? const [];
  final local = ref.watch(kwLocalSiteProvider);
  if (local != null && sites.any((s) => s.id == local)) return local;
  return sites.isEmpty ? null : sites.first.id;
}

class SiteChip extends ConsumerWidget {
  const SiteChip({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(siteProvider) != null) return const SizedBox.shrink();
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    if (sites.isEmpty) return const SizedBox.shrink();
    final id = workingSite(ref);
    final host = sites.firstWhere((s) => s.id == id, orElse: () => sites.first).host;
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
          icon: DomainLogo(host, them: false, size: 18),
          label: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(host, style: TextStyle(color: c.text)),
            const SizedBox(width: 4),
            Icon(LucideIcons.chevronDown, size: 16, color: c.muted),
          ]),
          onPressed: sites.length < 2
              ? null
              : () async {
                  final v = await pickOne<int>(context, title: tr('Site'), options: [for (final s in sites) (s.id, s.host)], current: id);
                  if (v != null) ref.read(kwLocalSiteProvider.notifier).set(v);
                },
        ),
      ),
    );
  }
}

/// A line of quiet text with an icon (notes under a sheet's choices).
class NoteLine extends StatelessWidget {
  const NoteLine(this.text, {super.key, this.warn = false, this.icon});
  final String text;
  final bool warn;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: warn ? c.warnPale : c.sunk, borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon ?? (warn ? LucideIcons.triangleAlert : LucideIcons.info), size: 16, color: warn ? c.warn : c.text2),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: warn ? c.warn : c.text2))),
      ]),
    );
  }
}

/// A small section heading inside a sheet or a detail page.
class SubHead extends StatelessWidget {
  const SubHead(this.text, {super.key, this.trailing});
  final String text;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium))),
          ?trailing,
        ]),
      );
}

/// A position over time, drawn as the web draws it (keywords-real.js chart / dateChart): 1 at the top, whole-number
/// lines in even steps from 1, straight segments, a gap where a check didn't find the site (never a made-up number),
/// and one dot per check when [dots]. The toolkit's LineArea smooths and labels decimals, which suits traffic, not ranks.
class PosChart extends StatelessWidget {
  const PosChart({super.key, required this.points, this.dots = false, this.height = 190, this.semantic});
  final List<(String day, num? p)> points;
  final bool dots;
  final double height;
  final String? semantic;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final known = [for (final x in points) ?x.$2];
    if (known.length < 2) return const SizedBox.shrink();
    final worst = known.reduce((a, b) => a > b ? a : b);
    const steps = [1, 2, 5, 10, 20, 25, 50];
    final step = steps.firstWhere((n) => (worst - 1) / n <= 4, orElse: () => 50);
    final hi = 1 + step * (((worst - 1) / step).ceil().clamp(1, 1000));
    final t0 = Day.parse(points.first.$1);
    double x(String d) => Day.parse(d).difference(t0).inDays.toDouble();
    // Each run of found checks is its own line; a gap between them.
    final runs = <List<FlSpot>>[];
    var cur = <FlSpot>[];
    for (final pt in points) {
      if (pt.$2 == null) {
        if (cur.isNotEmpty) runs.add(cur);
        cur = [];
      } else {
        cur.add(FlSpot(x(pt.$1), -pt.$2!.toDouble()));
      }
    }
    if (cur.isNotEmpty) runs.add(cur);
    final span = x(points.last.$1);
    return Semantics(
      label: semantic,
      child: SizedBox(
        height: height,
        child: LineChart(LineChartData(
          minY: -hi.toDouble() - .3,
          maxY: -.7,
          minX: 0,
          maxX: span < 1 ? 1 : span,
          gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: step.toDouble(), checkToShowHorizontalLine: (v) => ((-v - 1) % step).abs() < .01, getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            bottomTitles: const AxisTitles(),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: 1,
                getTitlesWidget: (v, meta) {
                  final n = (-v).round();
                  if ((-v - n).abs() > .01 || (n - 1) % step != 0 || n > hi) return const SizedBox.shrink();
                  return Text('$n', style: TextStyle(fontSize: 11, color: c.muted));
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => c.ink,
              getTooltipItems: (items) => [
                for (final it in items) LineTooltipItem('${Fmt.dayShort(Day.add(points.first.$1, it.x.round()))}: ${Fmt.n((-it.y * 10).round() / 10, decimals: (-it.y) % 1 == 0 ? 0 : 1)}', TextStyle(color: c.onInk, fontWeight: FontWeight.w600, fontSize: 12)),
              ],
            ),
          ),
          lineBarsData: [
            for (final r in runs)
              LineChartBarData(spots: r, isCurved: false, color: c.blue, barWidth: 2.2, dotData: FlDotData(show: dots || r.length == 1)),
          ],
        )),
      ),
    );
  }
}
