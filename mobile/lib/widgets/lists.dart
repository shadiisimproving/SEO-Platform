import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/format.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';

/// Wide web tables become lists of rows on the phone: each row shows its 3–4 key facts, tap opens its full details.
/// These are the shared pieces: the search box, the Sort sheet, a list that grows as you scroll, and the selection bar.

/// "Find a keyword" box.
class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
  });
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return TextField(
      controller: controller,
      onChanged: onChanged,
      textInputAction: TextInputAction.search,
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
      ),
    );
  }
}

/// One sort choice: its label and the direction a first tap gives.
class SortOption {
  const SortOption(this.id, this.label, {this.descending = true});
  final String id, label;
  final bool descending;
}

class SortState {
  const SortState(this.id, this.descending);
  final String id;
  final bool descending;
}

/// The Sort button beside a search box; opens a sheet of choices. Tapping the chosen one again flips the direction.
class SortButton extends StatelessWidget {
  const SortButton({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
    this.extra,
  });
  final List<SortOption> options;
  final SortState value;
  final ValueChanged<SortState> onChanged;

  /// More filters inside the same sheet (switches, choices), drawn under the sort choices.
  final Widget Function(BuildContext context, StateSetter setSheet)? extra;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
      label: Text(tr(extra == null ? 'Sort' : 'Sort & filter')),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useRootNavigator: true,
        isScrollControlled: true,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setSheet) {
            final c = C.of(ctx);
            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * .85,
                ),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                      child: Text(
                        tr('Sort by'),
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    for (final o in options)
                      ListTile(
                        title: Text(
                          tr(o.label),
                          style: TextStyle(
                            fontWeight: value.id == o.id
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                        trailing: value.id == o.id
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    tr(
                                      value.descending
                                          ? 'High to low'
                                          : 'Low to high',
                                    ),
                                    style: TextStyle(
                                      color: c.text2,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(
                                    value.descending
                                        ? LucideIcons.arrowDown
                                        : LucideIcons.arrowUp,
                                    size: 18,
                                    color: c.blue,
                                  ),
                                ],
                              )
                            : null,
                        onTap: () {
                          final next = value.id == o.id
                              ? SortState(o.id, !value.descending)
                              : SortState(o.id, o.descending);
                          onChanged(next);
                          Navigator.pop(ctx);
                        },
                      ),
                    if (extra != null) ...[
                      const Divider(height: 24),
                      extra!(ctx, setSheet),
                    ],
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// A list that draws [step] rows at a time and adds more as the person scrolls to its end (no "Show more" button).
/// Rows sit inside one card, separated by thin lines.
class GrowingList<T> extends StatefulWidget {
  const GrowingList({
    super.key,
    required this.items,
    required this.row,
    this.step = 30,
    this.empty,
  });
  final List<T> items;
  final Widget Function(BuildContext context, T item, int index) row;
  final int step;
  final Widget? empty;
  @override
  State<GrowingList<T>> createState() => _GrowingListState<T>();
}

class _GrowingListState<T> extends State<GrowingList<T>> {
  late int _shown = widget.step;
  @override
  void didUpdateWidget(covariant GrowingList<T> old) {
    super.didUpdateWidget(old);
    if (!identical(old.items, widget.items)) _shown = widget.step;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (widget.items.isEmpty) return widget.empty ?? const SizedBox.shrink();
    final n = widget.items.length < _shown ? widget.items.length : _shown;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < n; i++) ...[
            if (i > 0) Divider(height: 1, color: c.line),
            widget.row(context, widget.items[i], i),
          ],
          if (n < widget.items.length)
            _MoreWhenSeen(
              key: ValueKey(n),
              label: trf('{n} more', {'n': Fmt.n(widget.items.length - n)}),
              onSeen: () => WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _shown += widget.step);
              }),
            ),
        ],
      ),
    );
  }
}

/// Built only when scrolled near (lists are laid out lazily), so being built means "the person reached the end".
class _MoreWhenSeen extends StatefulWidget {
  const _MoreWhenSeen({super.key, required this.label, required this.onSeen});
  final String label;
  final VoidCallback onSeen;
  @override
  State<_MoreWhenSeen> createState() => _MoreWhenSeenState();
}

class _MoreWhenSeenState extends State<_MoreWhenSeen> {
  @override
  void initState() {
    super.initState();
    widget.onSeen();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Text(
      widget.label,
      style: TextStyle(color: C.of(context).muted, fontSize: 12.5),
    ),
  );
}

/// The bar that replaces the bottom bar while rows are ticked: "3 selected" and what can be done with them.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.actions,
    required this.onClear,
  });
  final int count;
  final List<Widget> actions;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Material(
      color: c.ink,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: onClear,
                icon: Icon(LucideIcons.x, color: c.onInk),
                tooltip: tr('Clear the selection'),
              ),
              Text(
                trf('{n} selected', {'n': count}),
                style: TextStyle(color: c.onInk, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              Theme(
                data: Theme.of(context).copyWith(
                  textButtonTheme: TextButtonThemeData(
                    style: TextButton.styleFrom(
                      foregroundColor: c.sky,
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontFamily: font,
                      ),
                    ),
                  ),
                ),
                child: Wrap(spacing: 4, children: actions),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One row inside a list card: title, a quiet line under it, and something on the right (a position, a number).
class RowTile extends StatelessWidget {
  const RowTile({
    super.key,
    required this.title,
    this.sub,
    this.trailing,
    this.leading,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.below,
  });
  final Widget title;
  final Widget? sub, trailing, leading, below;
  final VoidCallback? onTap, onLongPress;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: Material(
        color: selected ? c.bluePale : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (leading != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 12, top: 1),
                        child: leading!,
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          DefaultTextStyle.merge(
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: c.text,
                              height: 1.3,
                            ),
                            child: title,
                          ),
                          if (sub != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: DefaultTextStyle.merge(
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: c.text2,
                                ),
                                child: sub!,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (trailing != null)
                      Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: trailing!,
                      ),
                  ],
                ),
                if (below != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: below!,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A big number with its label (a position, a count) for the right side of a row.
class BigNumber extends StatelessWidget {
  const BigNumber(this.value, {super.key, this.change, this.muted = false});
  final String value;
  final Widget? change;
  final bool muted;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: muted ? 17 : 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
            height: 1,
            color: muted ? c.muted : c.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (change != null)
          Padding(padding: const EdgeInsets.only(top: 5), child: change!),
      ],
    );
  }
}

/// Small facts in a row ("Search Console 2.4 · 4,820 impr."), wrapping when they don't fit.
class Facts extends StatelessWidget {
  const Facts(this.parts, {super.key});
  final List<Widget> parts;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 4,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: parts,
  );
}
