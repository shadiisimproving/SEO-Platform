import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../i18n/words.dart';
import '../theme/theme.dart';

/// Sheets that slide up from the bottom: they replace the web's side panels and dialogs on the phone.

/// Shows [builder]'s content in a sheet that can grow to most of the screen; returns what the sheet pops.
Future<T?> openSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext context) builder, bool tall = false}) {
  return showModalBottomSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * (tall ? .92 : .8)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(title, style: Theme.of(ctx).textTheme.titleMedium)),
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: builder(ctx))),
        ]),
      ),
    ),
  );
}

/// Asks before anything that spends paid credits (a rank refresh, a keyword check, AI answers, Moz, Firecrawl), showing
/// what it will cost, as the web does. Returns true when the person confirms.
Future<bool> confirmSpend(BuildContext context, {required String title, required List<String> lines, String? cost, String confirm = 'Go ahead'}) async {
  final c = C.of(context);
  final ok = await openSheet<bool>(context, title: title, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final l in lines) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(l, style: TextStyle(color: c.text2))),
        if (cost != null)
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
            child: Row(children: [
              Icon(LucideIcons.coins, size: 18, color: c.warn),
              const SizedBox(width: 8),
              Expanded(child: Text(cost, style: TextStyle(color: c.warn, fontWeight: FontWeight.w600))),
            ]),
          ),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr(confirm))),
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
      ]));
  return ok == true;
}

/// Asks yes/no for something that can't be undone easily (remove, stop following).
Future<bool> confirmAction(BuildContext context, {required String title, String? detail, required String confirm, bool danger = false}) async {
  final c = C.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: detail == null ? null : Text(detail),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Cancel'))),
        FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: c.down, foregroundColor: Colors.white) : null, onPressed: () => Navigator.pop(ctx, true), child: Text(confirm)),
      ],
    ),
  );
  return ok == true;
}

/// One line (or several) of text, typed in a sheet ("Add keywords", "Rename").
Future<String?> askText(BuildContext context, {required String title, String? label, String? hint, String initial = '', int lines = 1, String confirm = 'Save', TextInputType? keyboard}) {
  final field = TextEditingController(text: initial);
  return openSheet<String>(context, title: title, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: field,
          autofocus: true,
          minLines: lines,
          maxLines: lines == 1 ? 1 : lines + 4,
          keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : TextInputType.text),
          decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: () => Navigator.pop(ctx, field.text.trim()), child: Text(tr(confirm))),
      ]));
}

/// Picks one of several choices in a sheet.
Future<T?> pickOne<T>(BuildContext context, {required String title, required List<(T value, String label)> options, T? current, Widget Function(T value)? leading}) {
  final c = C.of(context);
  return openSheet<T>(context, title: title, builder: (ctx) => Column(children: [
        for (final o in options)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: leading?.call(o.$1),
            title: Text(o.$2, style: TextStyle(fontWeight: o.$1 == current ? FontWeight.w700 : FontWeight.w500)),
            trailing: o.$1 == current ? Icon(LucideIcons.check, color: c.blue) : null,
            onTap: () => Navigator.pop(ctx, o.$1),
          ),
      ]));
}

/// A full page for one thing's details (a keyword, a backlink, a competitor's change): replaces the web's 760 px side panel.
class DetailPage extends StatelessWidget {
  const DetailPage({super.key, required this.title, required this.children, this.sub, this.actions = const [], this.bottom});
  final String title;
  final Widget? sub;
  final List<Widget> children;
  final List<Widget> actions;

  /// Buttons fixed at the bottom (Task, Edit, Delete).
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    // Opened straight from a link (a notification, another screen's go()), there is nothing to go back to: the arrow then
    // goes to Today instead of leaving the person stuck.
    final canPop = Navigator.of(context).canPop();
    return Scaffold(
      appBar: AppBar(
        actions: actions,
        leading: canPop ? null : IconButton(tooltip: tr('Back'), icon: const Icon(LucideIcons.arrowLeft), onPressed: () => GoRouter.of(context).go('/today')),
      ),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.headlineSmall)),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: DefaultTextStyle.merge(style: TextStyle(color: c.text2, fontSize: 13), child: sub!)),
          ]),
        ),
        ...children,
      ]),
      bottomNavigationBar: bottom == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
              child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 10), child: bottom!)),
            ),
    );
  }
}

/// A label and its value, one per line, inside a detail page ("Mediator · Ahmed", "Price · 120 €").
class FactRow extends StatelessWidget {
  const FactRow(this.label, this.value, {super.key});
  final String label;
  final Widget value;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 130, child: Text(label, style: TextStyle(color: c.text2, fontSize: 13))),
        Expanded(child: DefaultTextStyle.merge(style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: c.text), child: value)),
      ]),
    );
  }
}
