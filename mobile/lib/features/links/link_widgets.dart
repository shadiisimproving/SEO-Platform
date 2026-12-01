import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/logos.dart';
import 'links_data.dart';

/// Pieces this area draws in many places. Candidates for the shared toolkit (said in the report).

enum Tone { good, warn, bad, idle, info, you, them }

/// A small status word in a pill: green/amber/red only with a word, as the house rules say.
class Pill extends StatelessWidget {
  const Pill(this.label, {super.key, this.tone = Tone.idle, this.icon, this.tip});
  final String label;
  final Tone tone;
  final IconData? icon;
  final String? tip;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg) = switch (tone) {
      Tone.good => (c.up, c.upPale),
      Tone.warn => (c.warn, c.warnPale),
      Tone.bad => (c.down, c.downPale),
      Tone.info || Tone.you => (c.blueText, c.bluePale),
      Tone.them => (c.themText, c.themPale),
      Tone.idle => (c.text2, c.track),
    };
    final pill = Container(
      padding: EdgeInsets.fromLTRB(icon == null ? 8 : 6, 2, 8, 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(icon, size: 12, color: fg)),
        Flexible(child: Text(label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg))),
      ]),
    );
    if (tip == null || tip!.isEmpty) return pill;
    return Tooltip(message: tip!, triggerMode: TooltipTriggerMode.tap, showDuration: const Duration(seconds: 5), child: pill);
  }
}

/// A link's status: Live / Lost / Planned / Nofollow (mockup.js linkStatus).
Pill linkStatusPill(String s) => switch (s) {
      'live' => Pill(tr('Live '), tone: Tone.good, icon: LucideIcons.circleCheck),
      'lost' => Pill(tr('Lost '), tone: Tone.bad, icon: LucideIcons.link2Off),
      'planned' => Pill(tr('Planned'), icon: LucideIcons.clock),
      _ => Pill(tr('Nofollow'), tone: Tone.warn),
    };

/// The tags beside a link's status (backlinks-seo.js badge).
List<Widget> verdictTags(Backlink b) {
  final out = <Widget>[];
  final v = b.verdict;
  if (v != null && b.status == 'live') {
    out.add(Pill(tr(verdictWords[v]!), tone: v == 'counts' ? Tone.good : v == 'weak' ? Tone.warn : Tone.bad, tip: v == 'counts' ? tr(countsWhy) : reasonsText(b.reasons)));
  }
  if (movedTarget(b)) out.add(Pill(tr('Points elsewhere'), tone: Tone.warn, tip: tr(movedWhy)));
  if (b.status == 'live' && b.sourceIndex?['state'] == 'not_indexed') out.add(Pill(tr('Linking page not indexed'), tone: Tone.bad, tip: tr(reasonTips['source_not_indexed']!)));
  final ix = b.status == 'live' ? b.targetIndex : null;
  if (indexBad(ix)) out.add(Pill(tr("Your page isn't indexed"), tone: Tone.warn));
  final g = b.gsc;
  if (g['seen'] == 'page') {
    out.add(Pill(tr('Listed'), tone: Tone.good, tip: '${tr('Google sees it: Search Console lists this page among your links.')}${g['crawled'] != null ? ' · ${tr('crawled')} ${dayWords(g['crawled'].toString())}' : ''}'));
  } else if (g['seen'] == 'site') {
    out.add(Pill(tr('Site listed'), tip: tr('Google sees the site: Search Console lists the site, not this page.')));
  } else if (g['not_listed'] == true) {
    out.add(Pill(tr('Not listed'), tip: '${tr('Not listed by Google yet.')} ${tr('Placed 60+ days before your last Search Console upload, yet missing from it. Its list is a sample: only a hint.')}'));
  }
  if (b.disavow) out.add(Pill(tr('Spam'), tone: Tone.bad, tip: tr('In the disavow file.')));
  if (b.status == 'live' && (b.check['misses'].number ?? 0) > 0) out.add(Pill(tr('Missed once'), tone: Tone.warn, tip: tr('Rechecked tomorrow before it counts as lost.')));
  return out;
}

/// The six (or more) number cards in two columns, as the approved mockup's .nums.
class NumGrid extends StatelessWidget {
  const NumGrid(this.cards, {super.key});
  final List<NumCard> cards;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 8),
            Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
          ]),
        ),
      ));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Column(children: rows));
  }
}

class NumCard extends StatelessWidget {
  const NumCard({super.key, required this.label, required this.value, this.note, this.icon, this.tone, this.onTap});
  final String label, value;
  final Widget? note;
  final IconData? icon;
  final Tone? tone;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: onTap != null,
      label: '$label: $value',
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                if (icon != null) Padding(padding: const EdgeInsets.only(right: 5), child: Icon(icon, size: 14, color: tone == Tone.bad ? c.down : c.muted)),
                Expanded(child: ExcludeSemantics(child: Text(label, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)))),
              ]),
              const SizedBox(height: 2),
              ExcludeSemantics(
                child: Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.6, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
              ),
              if (note != null) Padding(padding: const EdgeInsets.only(top: 3), child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12, color: c.muted), child: note!)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// A link's domain with its logo, tappable to open the page in the browser (owner's rule: every address opens its page).
class SourceLink extends StatelessWidget {
  const SourceLink(this.url, {super.key, this.text, this.mono = true, this.size = 13});
  final String url;
  final String? text;
  final bool mono;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      link: true,
      child: InkWell(
        onTap: () => openLink(url),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(text ?? bare(url), style: TextStyle(fontSize: size, color: c.blueText, decoration: TextDecoration.underline, decorationColor: c.soft)),
        ),
      ),
    );
  }
}

/// One question row of the answer-first page: label, answer on the right, the proof folded under it.
class QRow extends StatefulWidget {
  const QRow({super.key, required this.label, required this.value, this.body, this.open = false, this.tip});
  final String label;
  final Widget value;
  final Widget? body;
  final bool open;
  final String? tip;
  @override
  State<QRow> createState() => _QRowState();
}

class _QRowState extends State<QRow> {
  late bool _open = widget.open;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final head = InkWell(
      onTap: widget.body == null ? null : () => setState(() => _open = !_open),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
          child: Row(children: [
            Icon(widget.body == null ? LucideIcons.dot : (_open ? LucideIcons.chevronDown : LucideIcons.chevronRight), size: 16, color: c.muted),
            const SizedBox(width: 6),
            Expanded(child: Text(widget.label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.text))),
            if (widget.tip != null) Tooltip(message: widget.tip!, triggerMode: TooltipTriggerMode.tap, showDuration: const Duration(seconds: 6), child: Padding(padding: const EdgeInsets.all(6), child: Icon(LucideIcons.info, size: 15, color: c.muted))),
            const SizedBox(width: 6),
            Flexible(child: Align(alignment: Alignment.centerRight, child: widget.value)),
          ]),
        ),
      ),
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(button: widget.body != null, expanded: widget.body == null ? null : _open, child: head),
      if (_open && widget.body != null) Padding(padding: const EdgeInsets.fromLTRB(32, 0, 14, 12), child: widget.body!),
    ]);
  }
}

/// The verdict box on top of a page: icon, headline, one sentence.
class AnswerBox extends StatelessWidget {
  const AnswerBox({super.key, required this.tone, required this.title, this.text, this.tip});
  final Tone tone;
  final String title;
  final String? text, tip;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg, icon) = switch (tone) {
      Tone.good => (c.up, c.upPale, LucideIcons.circleCheck),
      Tone.warn => (c.warn, c.warnPale, LucideIcons.triangleAlert),
      Tone.bad => (c.down, c.downPale, LucideIcons.octagonAlert),
      _ => (c.text2, c.track, LucideIcons.info),
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 22, color: fg),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: fg)),
            if (text != null && text!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(text!, style: TextStyle(fontSize: 13.5, color: c.text))),
          ]),
        ),
        if (tip != null) TapTipIcon(tip!),
      ]),
    );
  }
}

class TapTipIcon extends StatelessWidget {
  const TapTipIcon(this.message, {super.key});
  final String message;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: message,
        triggerMode: TooltipTriggerMode.tap,
        showDuration: const Duration(seconds: 6),
        child: Padding(padding: const EdgeInsets.all(8), child: Icon(LucideIcons.info, size: 16, color: C.of(context).muted)),
      );
}

/// A quiet sentence with an icon ("Asked at the next check…"), or a warning one.
class Note extends StatelessWidget {
  const Note(this.text, {super.key, this.icon = LucideIcons.info, this.warn = false, this.good = false, this.bad = false});
  final String text;
  final IconData icon;
  final bool warn, good, bad;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final fg = bad ? c.down : warn ? c.warn : good ? c.up : c.text2;
    final bg = bad ? c.downPale : warn ? c.warnPale : good ? c.upPale : c.sunk;
    return Container(
      margin: const EdgeInsets.only(top: 6, bottom: 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 16, color: fg),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: bad || warn || good ? fg : c.text2))),
      ]),
    );
  }
}

/// A folded group of a form ("Target · optional").
class Fold extends StatelessWidget {
  const Fold({super.key, required this.title, this.hint, required this.children, this.open = false});
  final String title;
  final String? hint;
  final List<Widget> children;
  final bool open;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: open,
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 6, bottom: 8),
        title: Row(children: [
          Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: c.text, fontSize: 14.5)),
          if (hint != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text(hint!, style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]),
        children: [for (final w in children) Padding(padding: const EdgeInsets.only(bottom: 10), child: w)],
      ),
    );
  }
}

/// A small label + value pair used in rows ("Authority 62 · Page 30").
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Text.rich(TextSpan(children: [
      TextSpan(text: '$label ', style: TextStyle(color: c.muted, fontSize: 12.5)),
      TextSpan(text: value, style: TextStyle(color: c.text, fontSize: 12.5, fontWeight: FontWeight.w600, fontFeatures: const [FontFeature.tabularFigures()])),
    ]));
  }
}

/// A score with its tool's logo when it has one ("62 [SEMrush]").
class ScoreText extends StatelessWidget {
  const ScoreText(this.score, {super.key});
  final ({num value, String? label, bool opr})? score;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = score;
    if (v == null) return Text('—', style: TextStyle(color: c.muted));
    final tool = v.opr ? 'OPR' : toolOf(v.label).isEmpty ? 'DA' : toolOf(v.label);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text(Fmt.n(v.value, decimals: v.value % 1 == 0 ? 0 : 1), style: TextStyle(fontWeight: FontWeight.w700, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(width: 4),
      if (hasBrandLogo(tool)) Tooltip(message: v.label ?? tool, triggerMode: TooltipTriggerMode.tap, child: BrandLogo(tool, size: 14)) else Text(tool, style: TextStyle(fontSize: 11.5, color: c.muted)),
    ]);
  }
}

/// A row of small action buttons that wrap.
class Actions2 extends StatelessWidget {
  const Actions2(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

/// Error text under a form.
class FormError extends StatelessWidget {
  const FormError(this.text, {super.key});
  final String? text;
  @override
  Widget build(BuildContext context) {
    if (text == null || text!.isEmpty) return const SizedBox.shrink();
    return Semantics(liveRegion: true, child: Note(text!, icon: LucideIcons.octagonAlert, bad: true));
  }
}
