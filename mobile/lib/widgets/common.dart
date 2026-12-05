import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';

/// A white card with a thin border (Cobalt: 14px corners on the phone, no shadow).
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = EdgeInsets.zero, this.margin = const EdgeInsets.fromLTRB(12, 0, 12, 12), this.onTap});
  final Widget child;
  final EdgeInsets padding, margin;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      child: child,
    );
    return Padding(
      padding: margin,
      child: onTap == null ? box : Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: box)),
    );
  }
}

/// A card's head: its title, and one action on the right ("All 7", "Open").
class PanelHead extends StatelessWidget {
  const PanelHead(this.title, {super.key, this.action, this.onAction, this.trailing});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 2),
      child: Row(children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        ?trailing,
        if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
      ]),
    );
  }
}

/// The page's own title, large, with a quiet line under it ("Data through 29 Nov").
class PageTitle extends StatelessWidget {
  const PageTitle(this.title, {super.key, this.sub, this.subIcon});
  final String title;
  final String? sub;
  final IconData? subIcon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineLarge)),
        if (sub != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(children: [
              if (subIcon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(subIcon, size: 14, color: c.up)),
              Expanded(child: Text(sub!, style: TextStyle(fontSize: 12.5, color: c.muted))),
            ]),
          ),
      ]),
    );
  }
}

/// A change badge: arrow + number, green when it's good, red when it's bad (for positions, smaller is better: invert).
class Change extends StatelessWidget {
  const Change(this.value, {super.key, this.unit = '', this.invert = false, this.decimals = 0});
  final num? value;
  final String unit;
  final bool invert;
  final int decimals;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = value;
    if (v == null) return const SizedBox.shrink();
    final same = v == 0;
    final good = invert ? v < 0 : v > 0;
    final fg = same ? c.text2 : (good ? c.up : c.down);
    final bg = same ? c.track : (good ? c.upPale : c.downPale);
    final words = same ? tr('No change') : '${tr(v > 0 ? 'Up' : 'Down')} ${Fmt.n(v.abs(), decimals: decimals)}$unit';
    return Semantics(
      label: words,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 7, 1),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(same ? LucideIcons.minus : (v > 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown), size: 12, color: fg),
          const SizedBox(width: 2),
          Text('${Fmt.n(v.abs(), decimals: decimals)}$unit', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}

/// "You" (blue) or "them" (purple) marker before a name, used across the app.
class Who extends StatelessWidget {
  const Who(this.label, {super.key, this.you = false, this.lines = 1});
  final String label;
  final bool you;
  /// How many lines the label may take before it's cut (2 where a sentence sits under a number, so French fits).
  final int lines;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final col = you ? c.blue : c.them;
    return Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: lines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
      Padding(padding: EdgeInsets.only(top: lines > 1 ? 4 : 0), child: Container(width: 8, height: 8, decoration: BoxDecoration(color: col, shape: BoxShape.circle))),
      const SizedBox(width: 5),
      Flexible(child: Text(label, maxLines: lines, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: you ? c.blueText : c.themText))),
    ]);
  }
}

/// A row of choices that scrolls sideways (engine buttons, filter chips with counts). [wrap]: a few choices inside a
/// card go onto a second line instead, so none hides past the card's edge.
class ChipRow extends StatelessWidget {
  const ChipRow({super.key, required this.items, required this.selected, required this.onSelect, this.padding = const EdgeInsets.fromLTRB(12, 0, 12, 10), this.wrap = false});
  final List<ChipItem> items;
  final String selected;
  final ValueChanged<String> onSelect;
  final EdgeInsets padding;
  final bool wrap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final chips = [
        for (final it in items)
          Padding(
            padding: EdgeInsets.only(right: wrap ? 0 : 6),
            child: Semantics(
              selected: it.id == selected,
              button: true,
              child: Material(
                color: it.id == selected ? c.ink : c.card,
                shape: StadiumBorder(side: BorderSide(color: it.id == selected ? c.ink : c.line)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => onSelect(it.id),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    padding: EdgeInsets.fromLTRB(it.leading == null ? 13 : 9, 0, 13, 0),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (it.leading != null) Padding(padding: const EdgeInsets.only(right: 7), child: IconTheme.merge(data: IconThemeData(color: it.id == selected ? c.onInk : c.text), child: it.leading!)),
                      Text(it.label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: it.id == selected ? c.onInk : c.text)),
                      if (it.count != null)
                        Padding(
                          padding: const EdgeInsets.only(left: 4),
                          child: Text(Fmt.n(it.count), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: it.id == selected ? c.onInk.withValues(alpha: .7) : c.muted)),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
    ];
    if (wrap) return Padding(padding: padding, child: Wrap(spacing: 6, runSpacing: 6, children: chips));
    return SingleChildScrollView(scrollDirection: Axis.horizontal, padding: padding, child: Row(children: chips));
  }
}

class ChipItem {
  const ChipItem(this.id, this.label, {this.count, this.leading});
  final String id, label;
  final num? count;
  final Widget? leading;
}

/// Loading: quiet grey blocks in the shape of what's coming, never a lone spinner on an empty page.
class Loading extends StatelessWidget {
  const Loading({super.key, this.blocks = 4});
  final int blocks;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      label: tr('Loading…'),
      child: Column(children: [
        for (var i = 0; i < blocks; i++)
          Container(margin: const EdgeInsets.fromLTRB(12, 0, 12, 12), height: i == 0 ? 120 : 84, decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(14))),
      ]),
    );
  }
}

/// Nothing to show: says why, and offers the one next step when there is one.
class Empty extends StatelessWidget {
  const Empty(this.title, {super.key, this.detail, this.action, this.onAction, this.icon = LucideIcons.inbox});
  final String title;
  final String? detail, action;
  final VoidCallback? onAction;
  final IconData icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
      child: Column(children: [
        Icon(icon, size: 28, color: c.muted),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleSmall),
        if (detail != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(detail!, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall)),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 14), child: OutlinedButton(onPressed: onAction, child: Text(action!))),
      ]),
    );
  }
}

/// Something failed: the server's own sentence, and Try again. Offline says so in plain words.
class Failed extends StatelessWidget {
  const Failed(this.error, {super.key, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) {
    final e = error;
    final noAccess = e is ApiError && e.noAccess;
    return Empty(
      noAccess ? tr("You don't have access to this.") : (e is ApiError ? e.message : tr("That didn't load.")),
      detail: noAccess ? tr('Ask an admin if you need it.') : null,
      icon: e is ApiError && e.offline ? LucideIcons.wifiOff : (noAccess ? LucideIcons.lock : LucideIcons.triangleAlert),
      action: noAccess || onRetry == null ? null : tr('Try again'),
      onAction: onRetry,
    );
  }
}

/// Shows a short message at the bottom ("Saved", "Task created", an error).
void toast(BuildContext context, String message, {String? action, VoidCallback? onAction}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(message), action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {})));
}

/// A tip that opens on tap (the web shows these on hover).
class TapTip extends StatelessWidget {
  const TapTip({super.key, required this.message, required this.child});
  final String message;
  final Widget child;
  @override
  Widget build(BuildContext context) => Tooltip(message: message, triggerMode: TooltipTriggerMode.tap, showDuration: const Duration(seconds: 4), child: child);
}

/// A section heading inside a screen, with an optional count pill and something on the right (a button, a menu).
/// `compact` is the smaller bold heading the Pages area uses. Screen readers hear it as a heading.
class SubHead extends StatelessWidget {
  const SubHead(this.text, {super.key, this.trailing, this.count, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 8), this.compact = false});
  final String text;
  final Widget? trailing;
  final num? count;
  final EdgeInsets padding;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final style = compact ? TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: c.text) : Theme.of(context).textTheme.titleMedium;
    final title = Semantics(header: true, child: Text(text, style: style));
    return Padding(
      padding: padding,
      child: Row(children: [
        Expanded(
          child: count == null
              ? title
              : Row(children: [
                  Flexible(child: title),
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
                    child: Text(Fmt.n(count), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
                  ),
                ]),
        ),
        ?trailing,
      ]),
    );
  }
}

/// Number cards two by two; the two cards of a row get the same height.
class NumGrid extends StatelessWidget {
  const NumGrid(this.cards, {super.key});
  final List<Widget> cards;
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
