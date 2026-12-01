import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../comp_common.dart';

/// Shared pieces of the Questions, Activity and Their site tabs (design/mockups/comp-profile-tabs.js).

String get _locale => Words.lang == 'fr' ? 'fr_FR' : 'en_GB';

/// "Nov", "Nov 2026", "November 2026" from 'YYYY-MM' or a day.
String shortMonth(String ym) => _month(ym, 'MMM');
String longMonth(String ym) => _month(ym, 'MMMM y');
String monthYear(String iso) => _month(iso, 'MMM y');
String _month(String s, String pattern) {
  try {
    final d = DateTime(int.parse(s.substring(0, 4)), int.parse(s.substring(5, 7)), 1);
    return DateFormat(pattern, _locale).format(d);
  } catch (_) {
    return s;
  }
}

/// "{n} page" / "{n} pages" with the number in the person's language.
String many(num n, String one, String other, [Map<String, Object?> more = const {}]) => trf(n == 1 ? one : other, {'n': Fmt.n(n), ...more});

bool known(Object? v) => v != null;

/// My site's pages read: only then a "You" column (comp-profile-tabs.js mineRead).
bool mineRead(Map<String, dynamic> ins) => (ins.o('facts').map.o('my_pages').number ?? 0) > 0;

/// Why "You" is missing (comp-profile-tabs.js notReadNote).
String notReadWords(Map<String, dynamic> ins) {
  final r = ins.o('facts').map.o('my_reading');
  if (r == null) return tr('Only their pages: yours are read tonight for the first time.');
  final m = r.map;
  final status = m.o('status').str;
  if ((status == 'queued' || status == 'running') && !m.o('read_once').yes) return tr('Only their pages: yours are being read for the first time.');
  if (status == 'blocked' || status == 'failed') return tr("Only their pages: your site couldn't be read. Trying again tonight.");
  return tr('Only their pages: none of yours found to compare.');
}

/// My site's host, from the profile (the profile carries {site: {id, host}}).
String myHostOf(Map<String, dynamic> profile) => profile.o('site').map.o('host').str ?? '';

/// A card head: title, a quiet line on the right or under, and an (i) tip.
class DHead extends StatelessWidget {
  const DHead(this.title, {super.key, this.sub, this.tip, this.trailing});
  final String title;
  final String? sub, tip;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(sub!, style: TextStyle(fontSize: 12.5, color: c.muted))),
          ]),
        ),
        if (tip != null) InfoTip(tip!),
        ?trailing,
      ]),
    );
  }
}

/// The (i) mark: its sentence on tap.
class InfoTip extends StatelessWidget {
  const InfoTip(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => TapTip(
        message: message,
        child: Semantics(
          button: true,
          label: message,
          excludeSemantics: true,
          child: SizedBox(width: 40, height: 40, child: Icon(LucideIcons.info, size: 17, color: C.of(context).muted)),
        ),
      );
}

/// A quiet sentence inside a card.
class DLine extends StatelessWidget {
  const DLine(this.text, {super.key, this.tip, this.padding = const EdgeInsets.fromLTRB(14, 2, 14, 12)});
  final String text;
  final String? tip;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: padding,
      child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4))),
        if (tip != null) InfoTip(tip!),
      ]),
    );
  }
}

/// A "You / Them" side: logo + word in its colour (blue you, purple them).
class SideMark extends StatelessWidget {
  const SideMark({super.key, required this.you, required this.host, this.label});
  final bool you;
  final String host;
  final String? label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      if (host.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 6), child: DomainLogo(host, size: 16, them: !you)) else Container(width: 8, height: 8, margin: const EdgeInsets.only(right: 6), decoration: BoxDecoration(color: you ? c.blue : c.them, shape: BoxShape.circle)),
      Flexible(child: Text(label ?? tr(you ? 'You' : 'Them'), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: you ? c.blueText : c.themText))),
    ]);
  }
}

/// The web's small You/Them table, turned on its side for a phone: one line per figure, You then Them (You first, as everywhere).
/// [mine] null leaves the You column out.
class SideTable extends StatelessWidget {
  const SideTable({super.key, required this.label, required this.rows, required this.myHost, required this.theirHost, this.showMine = true});
  final String label;
  final List<(String label, String? mine, String theirs)> rows;
  final String myHost, theirHost;
  final bool showMine;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget cell(String? v, {bool you = false}) => SizedBox(
          width: 86,
          child: Text(v ?? '—', textAlign: TextAlign.right, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: v == null || v == '—' ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
        );
    return Semantics(
      label: label,
      container: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Column(children: [
          Row(children: [
            const Expanded(child: SizedBox()),
            if (showMine) SizedBox(width: 86, child: Align(alignment: Alignment.centerRight, child: SideMark(you: true, host: myHost))),
            SizedBox(width: 86, child: Align(alignment: Alignment.centerRight, child: SideMark(you: false, host: theirHost))),
          ]),
          for (final r in rows) ...[
            Divider(height: 14, color: c.line),
            Row(children: [
              Expanded(child: Text(r.$1, style: TextStyle(fontSize: 13, color: c.text2))),
              if (showMine) cell(r.$2, you: true),
              cell(r.$3),
            ]),
          ],
        ]),
      ),
    );
  }
}

/// Two columns' key under a You vs Them chart.
class ChartKey extends StatelessWidget {
  const ChartKey({super.key, required this.myHost, required this.theirHost, this.showMine = true});
  final String myHost, theirHost;
  final bool showMine;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Wrap(spacing: 16, runSpacing: 6, children: [
          SideMark(you: false, host: theirHost),
          if (showMine) SideMark(you: true, host: myHost),
        ]),
      );
}

/// One figure compared, You against Them (the web's .pt-duel): value, "Ahead" on the side that leads, a bar when both are numbers.
class DuelBars extends StatelessWidget {
  const DuelBars({super.key, required this.label, this.sub, required this.sides, this.bar = false});
  final String label;
  final String? sub;
  final List<DuelSide> sides;
  final bool bar;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final nums = sides.map((s) => s.raw).whereType<num>().toList();
    final most = bar && nums.length == sides.length && sides.length > 1 ? nums.fold<num>(0, (a, b) => a > b ? a : b) : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        if (sub != null && sub!.isNotEmpty) Text(sub!, style: TextStyle(fontSize: 12, color: c.muted)),
        const SizedBox(height: 8),
        for (final s in sides)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Row(children: [
                  Flexible(child: SideMark(you: s.you, host: s.host)),
                  if (s.ahead)
                    Container(
                      margin: const EdgeInsets.only(left: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: s.you ? c.bluePale : c.themPale, borderRadius: BorderRadius.circular(6)),
                      child: Text(tr('Ahead'), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: s.you ? c.blueText : c.themText)),
                    ),
                ])),
                Text(s.value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: s.value == '—' ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
              ]),
              for (final n in s.notes) Padding(padding: const EdgeInsets.only(top: 2), child: Text(n, style: TextStyle(fontSize: 12, color: c.text2))),
              if (most > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: Stack(children: [
                      Container(height: 6, color: c.track),
                      FractionallySizedBox(widthFactor: ((s.raw ?? 0) / most).clamp(.02, 1).toDouble(), child: Container(height: 6, color: s.you ? c.blue : c.them)),
                    ]),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}

class DuelSide {
  const DuelSide({required this.you, required this.host, required this.value, this.raw, this.ahead = false, this.notes = const []});
  final bool you;
  final String host, value;
  final num? raw;
  final bool ahead;
  final List<String> notes;
}

/// Loads the profile then the insights of one competitor, and draws [build] with both.
class ProfileAndInsights extends ConsumerWidget {
  const ProfileAndInsights(this.comp, {super.key, required this.builder});
  final CompRef comp;
  final Widget Function(Map<String, dynamic> profile, Map<String, dynamic> insights) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Loaded(
        profileReq(comp),
        data: (p) => Loaded(insightsReq(comp), data: (i) => builder(p.map, i.map)),
      );
}

/// Reads one key as Object?, so the Json helpers (.str, .map, .list…) apply: on a `dynamic` value Dart would call
/// Map.map or fail at run time instead of using the extension.
extension MapAt on Map {
  Object? o(String key) => this[key];
}
