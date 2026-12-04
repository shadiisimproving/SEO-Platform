import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'task_model.dart';

/// Small pieces shared by the board, the month list, the list and the task page.

/// A small word in a rounded box, always with an icon or a word (status colours never stand alone).
class TagPill extends StatelessWidget {
  const TagPill(this.label, {super.key, this.icon, this.tone = 'quiet', this.semantic});
  final String label;
  final IconData? icon;
  final String tone; // quiet | warn | bad | good | blue | them
  final String? semantic;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg) = switch (tone) {
      'warn' => (c.warn, c.warnPale),
      'bad' => (c.down, c.downPale),
      'good' => (c.up, c.upPale),
      'blue' => (c.blueText, c.bluePale),
      'them' => (c.themText, c.themPale),
      _ => (c.text2, c.track),
    };
    return Semantics(
      label: semantic,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Icon(icon, size: 12, color: fg),
              ),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The due date: always shown; late open work gets the warning (finished work isn't a warning).
class DueBit extends StatelessWidget {
  const DueBit(this.task, {super.key, this.carried = ''});
  final Task task;
  final String carried;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (task.due.isEmpty) return const SizedBox.shrink();
    final from = carried.isNotEmpty && task.isOpen ? Text('${tr('Carried over from')} ${monthWord(carried)}', style: TextStyle(fontSize: 12, color: c.muted)) : null;
    final main = task.isLate
        ? TagPill('${tr('Late')} · ${Fmt.dayShort(task.due)}', icon: LucideIcons.triangleAlert, tone: 'warn')
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.calendar, size: 12, color: c.muted),
              const SizedBox(width: 4),
              Text(
                Fmt.dayShort(task.due),
                style: TextStyle(fontSize: 12.5, color: c.text2, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ],
          );
    if (from == null) return main;
    return Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [main, from]);
  }
}

/// Who it's assigned to: a round initial and the name.
class OwnerBit extends StatelessWidget {
  const OwnerBit(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (name.isEmpty) return const SizedBox.shrink();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: c.bluePale, shape: BoxShape.circle),
            child: Text(
              name.characters.first.toUpperCase(),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.blueText),
            ),
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12.5, color: c.text2),
          ),
        ),
      ],
    );
  }
}

/// What a later check says about the finding: a suggestion only, a person decides.
Widget? findingTag(Task t) {
  final f = t.finding;
  if (f == null) return null;
  if (f['state'] == 'gone') return TagPill(tr('Looks fixed'), icon: LucideIcons.circleCheck, tone: 'good');
  if (f['state'] == 'back') return TagPill(tr('Found again'), icon: LucideIcons.triangleAlert, tone: 'warn');
  return null;
}

/// What the task is linked to, as pills with their kind in words ("Page /freezones/"), main kind first, up to [max], then "+N".
class LinkPills extends StatelessWidget {
  const LinkPills(this.task, {super.key, this.max = 3});
  final Task task;
  final int max;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final links = linksOf(task);
    if (links.isEmpty) return const SizedBox.shrink();
    final shown = links.take(max).toList();
    final more = links.length - shown.length;
    Widget pill(TaskLink l) {
      final k = aboutKindOf(l.kind)!;
      final them = l.kind == 'competitor';
      final blue = l.kind == 'page';
      return Container(
        constraints: const BoxConstraints(maxWidth: 260),
        padding: const EdgeInsets.fromLTRB(7, 2, 8, 2),
        decoration: BoxDecoration(color: them ? c.themPale : (blue ? c.bluePale : c.track), borderRadius: BorderRadius.circular(6)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(k.label),
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: them ? c.themText : (blue ? c.blueText : c.text2)),
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                l.name,
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
                style: TextStyle(fontSize: 12, color: c.text, fontFamily: l.kind == 'page' ? 'monospace' : null, fontFamilyFallback: const [font]),
              ),
            ),
          ],
        ),
      );
    }

    return Wrap(
      spacing: 5,
      runSpacing: 5,
      children: [
        for (final l in shown) pill(l),
        if (more > 0) TagPill('+${Fmt.n(more)}', semantic: trf('{n} more', {'n': more})),
      ],
    );
  }
}

/// The main kind, small, when the task is linked to nothing (its General tag).
Widget? mainKindTag(Task t) {
  final k = aboutKindOf(t.aboutMain);
  if (k == null || linksOf(t).isNotEmpty) return null;
  return TagPill(tr(k.label), icon: k.icon);
}

/// The status as a small button on each card and row: tap to pick another (the web's status list on each card).
class StatusChip extends ConsumerWidget {
  const StatusChip(this.task, {super.key, this.onMoved});
  final Task task;
  final void Function(String was, String to)? onMoved;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final canEdit = ref.watch(accessProvider).canEdit('tasks');
    final (fg, bg) = switch (task.status) {
      'doing' => (c.blueText, c.bluePale),
      'blocked' => (c.warn, c.warnPale),
      'done' => (c.up, c.upPale),
      _ => (c.text2, c.track),
    };
    final label = statusWord(task.status);
    Future<void> open() async {
      final to = await pickOne<String>(
        context,
        title: '${tr('Status')}: ${task.title}',
        current: task.status,
        options: [for (final s in statuses) (s.$1, columnWord(s.$2))],
        leading: (v) => Icon(statusIcons[v], size: 20),
      );
      if (to == null || !context.mounted) return;
      await moveTask(context, ref, task, to, onMoved: onMoved);
    }

    // The tap is given to the semantics node too: excludeSemantics would otherwise drop the InkWell's own action, and a
    // screen reader's tap would land on the card behind it.
    return Semantics(
      button: canEdit,
      label: '${tr('Status')}: $label',
      onTap: canEdit ? open : null,
      excludeSemantics: true,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(99),
        child: InkWell(
          borderRadius: BorderRadius.circular(99),
          onTap: canEdit ? open : null,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44, minWidth: 44),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(9, 0, 8, 0),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(statusIcons[task.status], size: 14, color: fg),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: fg),
                  ),
                  if (canEdit) ...[const SizedBox(width: 2), Icon(LucideIcons.chevronDown, size: 14, color: fg)],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Saves a status change, says so when the task leaves the view ("Task done", Undo), or says why it didn't save.
Future<void> moveTask(BuildContext context, WidgetRef ref, Task task, String to, {void Function(String was, String to)? onMoved}) async {
  final was = task.status;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ref.read(tasksProvider.notifier).setStatus(task.id, to);
    onMoved?.call(was, to);
    if (to == 'done') {
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        SnackBar(persist: false, duration: const Duration(seconds: 6), 
          content: Text(tr('Task done')),
          action: SnackBarAction(label: tr('Undo'), onPressed: () => ref.read(tasksProvider.notifier).setStatus(task.id, was).catchError((_) {})),
        ),
      );
    }
  } on ApiError catch (e) {
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
  }
}

/// The site a task is for, when the screen shows all sites.
class SiteBit extends StatelessWidget {
  const SiteBit(this.host, {super.key});
  final String host;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DomainLogo(host, size: 14, them: false),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            host,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: c.text2),
          ),
        ),
      ],
    );
  }
}

/// One task as a card (board) or a row (month list, list): title, what it's about, tags, due, owner, status.
class TaskTile extends ConsumerWidget {
  const TaskTile(this.task, {super.key, required this.view, this.carried = '', this.showSite = false, this.onOpen, this.onMoved});
  final Task task;
  final String view;
  final String carried;
  final bool showSite;
  final VoidCallback? onOpen;
  final void Function(String was, String to)? onMoved;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final f = findingTag(task);
    final general = mainKindTag(task);
    final n = task.comments.length;
    final tags = <Widget>[
      if (task.priority == 'high') TagPill(tr('High'), icon: LucideIcons.chevronsUp, tone: 'bad'),
      ?general,
      if (task.kind.isNotEmpty) TagPill(tr(task.kind)),
      if (view == 'months' && task.goal.isNotEmpty) TagPill(task.goal, icon: LucideIcons.target),
      if (showSite && task.siteHost.isNotEmpty) SiteBit(task.siteHost),
      if (showSite && task.siteHost.isEmpty && view == 'list') Text(tr('All sites'), style: TextStyle(fontSize: 12, color: c.muted)),
    ];
    return Semantics(
      container: true,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        height: 1.3,
                        color: task.isOpen || view != 'months' ? c.text : c.muted,
                        decoration: !task.isOpen && view == 'months' ? TextDecoration.lineThrough : null,
                        decorationColor: c.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (linksOf(task).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 7), child: LinkPills(task)),
              if (tags.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: tags),
                ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ?f,
                        if (task.due.isNotEmpty) DueBit(task, carried: carried),
                        if (task.owner.isNotEmpty) OwnerBit(task.owner),
                        if (n > 0)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(LucideIcons.messageSquare, size: 12, color: c.muted),
                              const SizedBox(width: 3),
                              Text('${Fmt.n(n)} ${tr(n == 1 ? 'comment' : 'comments')}', style: TextStyle(fontSize: 12, color: c.muted)),
                            ],
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  StatusChip(task, onMoved: onMoved),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small choice chip for sheets (filters, pickers): wraps instead of scrolling sideways.
class ChoiceChipX extends StatelessWidget {
  const ChoiceChipX(this.label, {super.key, required this.selected, required this.onTap, this.count, this.icon});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final num? count;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? c.ink : c.card,
        shape: StadiumBorder(side: BorderSide(color: selected ? c.ink : c.line2)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 38),
            padding: const EdgeInsets.symmetric(horizontal: 13),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Icon(icon, size: 15, color: selected ? c.onInk : c.text2),
                  ),
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: selected ? c.onInk : c.text),
                  ),
                ),
                if (count != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: Text(
                      Fmt.n(count),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? c.onInk.withValues(alpha: .7) : c.muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A heading inside a sheet.
class SheetLabel extends StatelessWidget {
  const SheetLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 8),
    child: Text(
      text,
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.of(context).text2),
    ),
  );
}

/// A sheet: shows [message] with Undo after a delete.
void toastUndo(ScaffoldMessengerState? m, String message, Future<void> Function() undo) {
  m?.hideCurrentSnackBar();
  m?.showSnackBar(
    SnackBar(persist: false, duration: const Duration(seconds: 6), 
      content: Text(message),
      action: SnackBarAction(label: tr('Undo'), onPressed: () => undo()),
    ),
  );
}

/// Used by toast-less places.
void say(BuildContext context, String message) => toast(context, message);

/// Pick a goal already used, or type a new one (the web's goal box with its list).
Future<String?> pickGoal(BuildContext context, List<String> goals, String current) {
  final field = TextEditingController(text: current);
  return openSheet<String>(
    context,
    title: tr('Goal'),
    builder: (ctx) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: field,
          autofocus: goals.isEmpty,
          maxLength: 200,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
          decoration: InputDecoration(hintText: tr('e.g. Strengthen site credibility'), counterText: ''),
        ),
        const SizedBox(height: 8),
        if (goals.isNotEmpty) ...[
          SheetLabel(tr('All goals')),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final g in goals) ChoiceChipX(g, selected: plain(g) == plain(current), icon: LucideIcons.target, onTap: () => Navigator.pop(ctx, g))],
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            if (current.isNotEmpty) TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(tr('Remove'))),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.pop(ctx, field.text.trim()), child: Text(tr('Save'))),
          ],
        ),
      ],
    ),
  );
}
