import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';

/// Pieces AI search and Settings share. Some are missing from the toolkit (a number card, a status pill, a copy row, a list of
/// steps, a ring of marks): they live here until they move to lib/widgets.

// ---- numbers the web's way ------------------------------------------------------------------------------------------------

String get _locale => Words.lang == 'fr' ? 'fr_FR' : 'en_GB';

/// A share given as a fraction (0.073 → "7.3%"), at most one decimal, as the web's LV.pct.
String pctOf(num? v) => v == null ? '—' : _pct1(v);
String _pct1(num v) {
  final f = NumberFormat.percentPattern(_locale)..maximumFractionDigits = 1;
  return f.format(v);
}

/// A share already in percent (38.5 → "38.5%"), one decimal, as the web's share().
String shareOf(num? v) => v == null ? '—' : _pct1(v / 100);

/// "1 visit" / "3 visits" with the number in the person's language.
String plural(num? n, String one, String many) => trf(n == 1 ? one : many, {'n': Fmt.n(n ?? 0)});

/// Money as the web says it: tiny amounts keep four decimals so they don't read as zero.
String money(num? value, String currency) {
  final n = (value ?? 0).toDouble();
  final d = n != 0 && n < 1 ? 4 : 2;
  return NumberFormat.currency(locale: _locale, name: currency, symbol: NumberFormat.simpleCurrency(locale: _locale, name: currency).currencySymbol, decimalDigits: d).format(n);
}

num? numOf(Object? v) => v.number;

/// A day ('2026-11-28' or a timestamp) as "28 Nov 2026".
String dayOf(Object? raw) {
  final iso = raw?.toString();
  if (iso == null || iso.length < 10) return '—';
  final d = iso.substring(0, 10);
  return Day.valid(d) ? Fmt.day(d) : '—';
}

String shortDayOf(Object? raw) {
  final iso = raw?.toString();
  if (iso == null || iso.length < 10) return '—';
  final d = iso.substring(0, 10);
  return Day.valid(d) ? Fmt.dayShort(d) : '—';
}

/// "28 Nov 2026 07:12 UTC", as the web's stamp().
String stampOf(Object? raw) => _stamp(raw?.toString());
String _stamp(String? iso) => iso == null || iso.length < 16 ? '—' : '${dayOf(iso)} ${iso.substring(11, 16)} UTC';

/// The site id for a host from boot (rows on All sites carry their host).
int? siteIdOfHost(WidgetRef ref, Object? host) {
  if (host == null) return null;
  for (final s in ref.read(bootProvider)?.sites ?? const []) {
    if (s.host == host) return s.id;
  }
  return null;
}

/// site_id for calls, from a WidgetRef (the toolkit's siteQuery takes a Ref).
Map<String, Object?> siteQ(WidgetRef ref) {
  final id = ref.watch(siteProvider);
  return {'site_id': ?id};
}

/// Runs one change against the server: the server's own sentence in a toast when it fails. Returns true when it worked.
Future<bool> act(BuildContext context, Future<void> Function() call, {String? done}) async {
  try {
    await call();
    if (done != null && context.mounted) toast(context, tr(done));
    return true;
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return false;
  }
}

/// Asks again for every cached answer (after a change, every screen shows the new numbers).
void forgetAll(WidgetRef ref) => ref.invalidate(apiGet);

// ---- small widgets -----------------------------------------------------------------------------------------------------

enum Tone { good, warn, crit, info, sec }

/// A status word with its colour and icon (green/amber/red only for status, always with a word).
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.tone = Tone.sec, this.icon, this.bare = false});
  final String text;
  final Tone tone;
  final IconData? icon;

  /// No icon: the word alone (a verdict chip).
  final bool bare;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg) = switch (tone) {
      Tone.good => (c.up, c.upPale),
      Tone.warn => (c.warn, c.warnPale),
      Tone.crit => (c.down, c.downPale),
      Tone.info => (c.blueText, c.bluePale),
      Tone.sec => (c.text2, c.track),
    };
    final ic = bare ? null : icon ?? switch (tone) { Tone.good => LucideIcons.circleCheck, Tone.warn => LucideIcons.triangleAlert, Tone.crit => LucideIcons.octagonAlert, _ => null };
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (ic != null) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(ic, size: 12, color: fg)),
        Flexible(child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg, height: 1.3))),
      ]),
    );
  }
}

/// A change in percent or points as a pill: "+20%", "−5 pts", green up, red down; "new" when there was none before.
class DeltaPill extends StatelessWidget {
  const DeltaPill(this.change, {super.key, this.points = false, this.isNew = false, this.unit});
  final num? change;
  final bool points, isNew;
  final String? unit;
  @override
  Widget build(BuildContext context) {
    if (isNew) return StatusPill(Words.lang == 'fr' ? 'nouveau' : 'new', tone: Tone.info);
    if (change == null) return const SizedBox.shrink();
    final r = change!.round();
    return Change(r, unit: unit ?? (points ? ' ${tr('pts')}' : (Words.lang == 'fr' ? '\u00a0%' : '%')));
  }
}

/// One number card (the mockup's .num): label and change on top, the big figure, a line under it, and a small chart.
class KpiTile extends StatelessWidget {
  const KpiTile({super.key, required this.label, required this.value, this.change, this.sub, this.foot, this.onTap, this.word = false});
  final String label, value;
  final Widget? change, sub, foot;
  final VoidCallback? onTap;

  /// The value is a word ("Not set up"), drawn smaller.
  final bool word;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.line)),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 11, 12, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.text2))),
              ?change,
            ]),
            const SizedBox(height: 6),
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: word ? 16 : 26, fontWeight: FontWeight.w700, letterSpacing: word ? -.2 : -.8, height: 1.1, color: value == '—' ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 5), child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12, color: c.text2, height: 1.35), child: sub!)),
            if (foot != null) Padding(padding: const EdgeInsets.only(top: 8), child: foot!),
          ]),
        ),
      ),
    );
  }
}

/// Two cards per row, the phone's grid of number cards.
class TileGrid extends StatelessWidget {
  const TileGrid(this.tiles, {super.key});
  final List<Widget> tiles;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: tiles[i]),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
          ]),
        ),
      ));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 2), child: Column(children: rows));
  }
}

/// A thin bar of a share (0–100), cobalt on the track.
class ShareBar extends StatelessWidget {
  const ShareBar(this.percent, {super.key, this.color, this.height = 6});
  final num percent;
  final Color? color;
  final double height;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Stack(children: [
        Container(height: height, color: c.track),
        FractionallySizedBox(widthFactor: (percent / 100).clamp(0, 1).toDouble(), child: Container(height: height, color: color ?? c.blue)),
      ]),
    );
  }
}

/// You (blue) against them (purple) as one bar, with each side's share under it.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.you, required this.them, required this.youWord, required this.themWord});
  final num you, them;
  final String youWord, themWord;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final total = you + them;
    final w = total == 0 ? 0 : (you / total * 100).round();
    Widget key(Color col, String word, int pct) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: col, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(word, style: TextStyle(fontSize: 12.5, color: c.text2)),
          const SizedBox(width: 5),
          Text(Fmt.pct(pct), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        ]);
    return Semantics(
      label: '$youWord ${Fmt.pct(w)}, $themWord ${Fmt.pct(100 - w)}',
      excludeSemantics: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 10,
            child: Row(children: [
              Expanded(flex: total == 0 ? 1 : (you * 1000).round().clamp(1, 1 << 30), child: Container(color: total == 0 ? c.track : c.blue)),
              if (total != 0) const SizedBox(width: 2),
              if (total != 0) Expanded(flex: (them * 1000).round().clamp(1, 1 << 30), child: Container(color: c.them)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 14, runSpacing: 4, children: [key(c.blue, youWord, w), key(c.them, themWord, 100 - w)]),
      ]),
    );
  }
}

/// A quiet sentence with an icon (the web's .note), amber or red when it asks for something.
class NoteLine extends StatelessWidget {
  const NoteLine(this.text, {super.key, this.tone = Tone.sec, this.icon, this.padding = const EdgeInsets.fromLTRB(14, 4, 14, 8)});
  final String text;
  final Tone tone;
  final IconData? icon;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final col = switch (tone) { Tone.warn => c.warn, Tone.crit => c.down, Tone.good => c.up, Tone.info => c.blueText, Tone.sec => c.text2 };
    final ic = icon ?? switch (tone) { Tone.warn => LucideIcons.triangleAlert, Tone.crit => LucideIcons.octagonAlert, Tone.good => LucideIcons.circleCheck, _ => LucideIcons.info };
    return Padding(
      padding: padding,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(ic, size: 15, color: col)),
        const SizedBox(width: 7),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: tone == Tone.sec ? c.text2 : col, height: 1.4))),
      ]),
    );
  }
}

/// A code or address with Copy beside it (the robot's email, a redirect address, a temporary password).
class CopyRow extends StatelessWidget {
  const CopyRow(this.code, {super.key, this.big = false});
  final String code;
  final bool big;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 4),
      padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
      decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
      child: Row(children: [
        Expanded(child: SelectableText(code, style: TextStyle(fontFamily: 'monospace', fontSize: big ? 16 : 12.5, fontWeight: big ? FontWeight.w700 : FontWeight.w500, color: c.text))),
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: code));
            if (context.mounted) toast(context, tr('Copied'));
          },
          child: Text(tr('Copy')),
        ),
      ]),
    );
  }
}

/// One how-to step: a sentence, or a title + sentence + code to copy + a link to open.
class GuideStep {
  const GuideStep(this.text, {this.title, this.code, this.url, this.link, this.logo});
  final String text;
  final String? title, code, url, link, logo;
}

/// Numbered steps, each with its copy box and its link (the web's stepList and UI.stepLink).
class StepsList extends StatelessWidget {
  const StepsList(this.steps, {super.key});
  final List<GuideStep> steps;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < steps.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 24, height: 24, alignment: Alignment.center,
              decoration: BoxDecoration(color: c.track, shape: BoxShape.circle),
              child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (steps[i].title != null) Text(tr(steps[i].title!), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                Text(tr(steps[i].text), style: TextStyle(fontSize: 13, color: c.text2, height: 1.4)),
                if (steps[i].code != null) CopyRow(steps[i].code!),
                if (steps[i].url != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 0)),
                      onPressed: () => openLink(steps[i].url!),
                      icon: steps[i].logo != null && hasBrandLogo(steps[i].logo!) ? BrandLogo(steps[i].logo!, size: 14) : const Icon(LucideIcons.externalLink, size: 15),
                      label: Text(tr(steps[i].link ?? 'Open')),
                    ),
                  ),
              ]),
            ),
          ]),
        ),
    ]);
  }
}

/// A card's heading inside a page (smaller than the page title).
class SubHead extends StatelessWidget {
  const SubHead(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 8)});
  final String text;
  final Widget? trailing;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Expanded(child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium))),
          ?trailing,
        ]),
      );
}

/// The info (i) button: its sentences in a sheet (the web's UI.info, which is a hover there).
class InfoButton extends StatelessWidget {
  const InfoButton(this.lines, {super.key, this.title});
  final List<String> lines;
  final String? title;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return IconButton(
      tooltip: tr('More about this'),
      icon: Icon(LucideIcons.info, size: 18, color: c.muted),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (title != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(title!, style: Theme.of(ctx).textTheme.titleMedium)),
              for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(tr(l), style: TextStyle(color: C.of(ctx).text2, height: 1.45))),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A logo and a domain, blue for you, purple for them.
class HostMark extends StatelessWidget {
  const HostMark(this.host, {super.key, this.them = true, this.size = 16, this.bold = false});
  final String host;
  final bool them, bold;
  final double size;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        DomainLogo(host, size: size, them: them),
        const SizedBox(width: 6),
        Flexible(child: Text(host, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: TextStyle(fontWeight: bold ? FontWeight.w600 : FontWeight.w500))),
      ]);
}

/// A ring cut in arcs (Said / Hinted / Missing), the total in the middle.
class MarkRing extends StatelessWidget {
  const MarkRing({super.key, required this.parts, required this.label, this.size = 60});
  final List<(num value, Color color)> parts;
  final String label;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final total = parts.fold<num>(0, (s, p) => s + p.$1);
    return Semantics(
      label: label,
      image: true,
      child: SizedBox(
        width: size, height: size,
        child: Stack(alignment: Alignment.center, children: [
          CustomPaint(size: Size(size, size), painter: _RingPainter(parts, c.track)),
          Text(Fmt.n(total), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.parts, this.track);
  final List<(num value, Color color)> parts;
  final Color track;
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 7.0;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final p = Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = track;
    canvas.drawArc(rect, 0, 6.2832, false, p);
    final total = parts.fold<num>(0, (s, x) => s + x.$1);
    if (total == 0) return;
    var at = -1.5708;
    final shown = parts.where((x) => x.$1 > 0).toList();
    for (final x in shown) {
      final sweep = x.$1 / total * 6.2832;
      final gap = shown.length > 1 ? .06 : 0;
      canvas.drawArc(rect, at, (sweep - gap).clamp(.02, 6.2832).toDouble(), false, Paint()..style = PaintingStyle.stroke..strokeWidth = stroke..color = x.$2..strokeCap = StrokeCap.butt);
      at += sweep;
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.parts != parts;
}

/// A busy line while something runs on the server ("Asking… 8 of 40 answers in").
class BusyLine extends StatelessWidget {
  const BusyLine(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: c.bluePale, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.blue)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600, fontSize: 13))),
        ]),
      ),
    );
  }
}

/// A full page with its own app bar and pull-to-refresh: Settings' tabs and AI search's sub-pages.
class SubPage extends StatelessWidget {
  const SubPage({super.key, required this.title, required this.children, this.onRefresh, this.bottom, this.actions = const []});
  final String title;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final Widget? bottom;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final list = ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 28), children: children);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
      bottomNavigationBar: bottom == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
              child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: bottom!)),
            ),
    );
  }
}

/// A field with a label above it, as the web's .field.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child, this.help});
  final String label;
  final String? help;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ExcludeSemantics(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text2))),
        const SizedBox(height: 6),
        Semantics(label: label, child: child),
        if (help != null) Padding(padding: const EdgeInsets.only(top: 5), child: Text(help!, style: TextStyle(fontSize: 12.5, color: c.muted, height: 1.35))),
      ]),
    );
  }
}

/// Reads a GET answer once (for pages that need it inside callbacks): the cached one when it's there.
Future<Object?> readOnce(WidgetRef ref, Req req) => ref.read(apiGet(req).future);

/// A server answer (typed dynamic by Api) as a map the Json getters work on.
Map<String, Object?> asMap(Object? v) => v.map;

/// Back to where the person came from; a page opened straight from its address goes back to Settings.
void leave(BuildContext context, [String fallback = '/more/settings']) {
  if (Navigator.of(context).canPop()) {
    Navigator.of(context).pop();
  } else {
    GoRouter.of(context).go(fallback);
  }
}
