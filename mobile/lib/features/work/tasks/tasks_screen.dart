import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/sheets.dart';
import 'task_model.dart';
import 'task_page.dart';
import 'task_widgets.dart';

/// Work → Tasks (web: design/mockups/tasks.js, with the Cobalt summary cards of ocean-ai-work.js tasksSummary()).
/// Four cards first (open, late, due this week, done in 7 days), then By month / Board / List, filters in one sheet.
final List<GoRoute> tasksRoutes = [
  GoRoute(path: '/work/task/new', builder: (_, s) => const TaskPage(id: null)),
  GoRoute(
    path: '/work/task/:id',
    builder: (_, s) => TaskPage(id: int.tryParse(s.pathParameters['id'] ?? '')),
  ),
];

class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasks = ref.watch(tasksProvider);
    final access = ref.watch(accessProvider);
    Future<void> refresh() async {
      try {
        await ref.read(tasksProvider.notifier).refresh();
      } on ApiError catch (e) {
        if (context.mounted) toast(context, e.message);
      }
    }

    return RefreshIndicator(
      onRefresh: refresh,
      child: tasks.when(
        skipLoadingOnRefresh: true,
        skipLoadingOnReload: true,
        loading: () => ListView(padding: const EdgeInsets.only(top: 12), children: const [Loading(blocks: 4)]),
        error: (e, _) => ListView(children: [Failed(e, onRetry: () => ref.invalidate(tasksProvider))]),
        data: (all) {
          if (all.isEmpty) {
            final viewOnly = !access.canEdit('tasks');
            return ListView(
              padding: const EdgeInsets.only(top: 24),
              children: [
                Empty(
                  tr('No tasks yet'),
                  // Findings (with their Task button) live in Today, Search, Keywords, Pages, Competitors and Links: only point at
                  // them for someone who can open one of those.
                  detail: tr(viewOnly
                      ? 'Tasks your team adds show here.'
                      : access.canAny(const ['today', 'overview', 'insights', 'keywords', 'pages', 'health', 'competitors', 'backlinks'])
                          ? 'Create one here, or with the Task button next to a finding.'
                          : 'Press New task to create one.'),
                  icon: LucideIcons.squareCheckBig,
                  action: viewOnly ? null : tr('New task'),
                  onAction: () => context.push('/work/task/new'),
                ),
              ],
            );
          }
          return _Board(all: all);
        },
      ),
    );
  }
}

class _Board extends ConsumerWidget {
  const _Board({required this.all});
  final List<Task> all;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(taskFiltersProvider);
    final host = ref.watch(siteHostProvider);
    final canEdit = ref.watch(accessProvider).canEdit('tasks');
    final v = TaskView(all, f, host);
    final list = v.visible;
    final hidden = v.undatedHidden;
    void set(TaskFilters n) => ref.read(taskFiltersProvider.notifier).set(n);

    final Widget content;
    if (f.view == 'months') {
      content = _Months(view: v, showSite: host == null);
    } else if (list.isEmpty) {
      content = Empty(tr('Nothing matches these filters'), detail: tr('Change the filters above.'), icon: LucideIcons.filterX);
    } else if (f.view == 'list') {
      content = _ListView(view: v, showSite: host == null);
    } else {
      content = _Kanban(view: v, showSite: host == null);
    }

    return ListView(
      padding: const EdgeInsets.only(top: 12, bottom: 32),
      children: [
        _Summary(list),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(visualDensity: VisualDensity.standard, minimumSize: const Size(0, 44)),
            segments: [
              ButtonSegment(value: 'months', label: Text(tr('By month')), icon: const Icon(LucideIcons.calendarDays, size: 16)),
              ButtonSegment(value: 'board', label: Text(tr('Board')), icon: const Icon(LucideIcons.squareKanban, size: 16)),
              ButtonSegment(value: 'list', label: Text(tr('List')), icon: const Icon(LucideIcons.list, size: 16)),
            ],
            selected: {f.view},
            onSelectionChanged: (s) => set(f.copy(view: s.first, status: s.first == 'board' ? '' : f.status)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              _FilterButton(all: all),
              const Spacer(),
              if (canEdit)
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                  onPressed: () => context.push('/work/task/new'),
                  icon: const Icon(LucideIcons.plus, size: 18),
                  label: Text(tr('New task')),
                ),
            ],
          ),
        ),
        if (f.period == 'month') _MonthNav(f: f, onChanged: set),
        if (f.period == 'dates' && (f.from.isEmpty || f.to.isEmpty))
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Text(tr('Pick both dates in Sort & filter.'), style: Theme.of(context).textTheme.bodySmall),
          ),
        if (hidden > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 6),
            child: Row(
              children: [
                Expanded(child: Text('${Fmt.n(hidden)} ${tr(hidden == 1 ? 'undated task hidden.' : 'undated tasks hidden.')}', style: Theme.of(context).textTheme.bodySmall)),
                TextButton(
                  onPressed: () => set(f.copy(period: 'all')),
                  child: Text(tr('Show all')),
                ),
              ],
            ),
          ),
        content,
      ],
    );
  }
}

/// The four small cards on what's shown (ocean-ai-work.js tasksSummary).
class _Summary extends StatelessWidget {
  const _Summary(this.list);
  final List<Task> list;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final today = todayIso(), weekEnd = weekRange().$2, recent = recentStart();
    final open = list.where((t) => t.isOpen).toList();
    final late = open.where((t) => t.due.isNotEmpty && t.due.compareTo(today) < 0).toList();
    final week = open.where((t) => t.due.isNotEmpty && t.due.compareTo(today) >= 0 && t.due.compareTo(weekEnd) <= 0).toList();
    final done = list.where((t) => t.status == 'done' && t.completedOn.isNotEmpty && t.completedOn.compareTo(recent) >= 0).length;
    final doing = open.where((t) => t.status == 'doing').length, blocked = open.where((t) => t.status == 'blocked').length;
    final share = list.isEmpty ? 0 : (list.where((t) => t.status == 'done').length / list.length * 100).round();
    final next = week.isEmpty ? null : (week.map((t) => t.due).toList()..sort()).first;

    Widget card(String label, int value, Widget sub, {Widget? tag}) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 10, 11),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(label),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.text2),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Text(
                  Fmt.n(value),
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.8, height: 1.1, color: c.text, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
                if (tag != null) ...[const SizedBox(width: 8), Flexible(child: tag)],
              ],
            ),
            const SizedBox(height: 4),
            DefaultTextStyle.merge(
              style: TextStyle(fontSize: 12, color: c.muted, height: 1.3),
              child: sub,
            ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                card('Open tasks', open.length,
 Text('${tr('In progress')} ${Fmt.n(doing)} · ${tr('Blocked')} ${Fmt.n(blocked)}')),
                const SizedBox(width: 10),
                card(
                  'Late',
                  late.length,
                  late.isNotEmpty
                      ? Row(
                          children: [
                            Icon(LucideIcons.triangleAlert, size: 12, color: c.warn),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(tr('Past their date, not done'), style: TextStyle(color: c.warn)),
                            ),
                          ],
                        )
                      : Text(tr('Nothing past its date')),
                  tag: late.isEmpty ? TagPill(tr('On time'), icon: LucideIcons.check, tone: 'good') : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                card('Due this week', week.length, Text(next != null ? trf('Next: {d}', {'d': Fmt.dayShort(next)}) : tr('Nothing due this week'))),
                const SizedBox(width: 10),
                card('Done in 7 days', done, Text(trf('{p} of all tasks done', {'p': Fmt.pct(share)}))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MonthNav extends StatelessWidget {
  const _MonthNav({required this.f, required this.onChanged});
  final TaskFilters f;
  final ValueChanged<TaskFilters> onChanged;
  @override
  Widget build(BuildContext context) {
    final month = f.month.isEmpty ? monthOf(DateTime.now()) : f.month;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: Row(
        children: [
          IconButton(
            tooltip: tr('Previous month'),
            onPressed: () => onChanged(f.copy(month: moveMonth(month, -1))),
            icon: const Icon(LucideIcons.chevronLeft),
          ),
          Expanded(
            child: Text(monthWord(month), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
          ),
          IconButton(
            tooltip: tr('Next month'),
            onPressed: () => onChanged(f.copy(month: moveMonth(month, 1))),
            icon: const Icon(LucideIcons.chevronRight),
          ),
        ],
      ),
    );
  }
}

void _open(BuildContext context, Task t) => context.push('/work/task/${t.id}');

// ---- By month, like the agency board -------------------------------------------------------------------------------

class _Months extends ConsumerWidget {
  const _Months({required this.view, required this.showSite});
  final TaskView view;
  final bool showSite;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final f = view.f;
    final canEdit = ref.watch(accessProvider).canEdit('tasks');
    final rows = view.visible.where(view.shownByMonth).toList();
    final groups = <String, List<Task>>{};
    for (final t in rows) {
      final k = (t.due.isNotEmpty ? t.due : t.createdAt).length >= 7 ? (t.due.isNotEmpty ? t.due : t.createdAt).substring(0, 7) : monthOf(DateTime.now());
      groups.putIfAbsent(k, () => []).add(t);
    }
    final keys = groups.keys.toList()..sort();
    final none = f.show == 'open'
        ? ('Nothing left to do here.', 'Every task in these filters is done.')
        : f.show == 'done'
        ? ('No task is done yet.', 'Done tasks show here, under their month.')
        : ('Nothing matches these filters', 'Change the filters above.');
    final counts = {'open': view.visible.where((t) => t.isOpen).length, 'done': view.visible.where((t) => !t.isOpen).length, 'all': view.visible.length};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChipRow(
          items: [
            ChipItem('open', columnWord('To do'), count: counts['open']),
            ChipItem('done', columnWord('Done'), count: counts['done']),
            ChipItem('all', tr('All tasks'), count: counts['all']),
          ],
          selected: f.show,
          onSelect: (id) => ref.read(taskFiltersProvider.notifier).set(f.copy(show: id)),
        ),
        if (canEdit) _QuickAdd(all: view.all),
        if (keys.isEmpty) Empty(tr(none.$1), detail: tr(none.$2), icon: LucideIcons.circleCheck),
        for (final k in keys) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Row(
              children: [
                Semantics(header: true, child: Text(monthWord(k), style: Theme.of(context).textTheme.titleMedium)),
                const SizedBox(width: 8),
                TagPill(Fmt.n(groups[k]!.length)),
                if (k == monthOf(DateTime.now())) ...[
                  const SizedBox(width: 8),
                  Text(
                    tr('This month'),
                    style: TextStyle(fontSize: 12, color: c.blueText, fontWeight: FontWeight.w600),
                  ),
                ],
              ],
            ),
          ),
          _Rows(tasks: groups[k]!..sort(byDue), view: 'months', showSite: showSite),
        ],
      ],
    );
  }
}

/// Rows inside one card, thin lines between.
class _Rows extends StatelessWidget {
  const _Rows({required this.tasks, required this.view, required this.showSite, this.carried});
  final List<Task> tasks;
  final String view;
  final bool showSite;
  final String Function(Task t)? carried;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: c.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            for (var i = 0; i < tasks.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              TaskTile(tasks[i], key: ValueKey(tasks[i].id), view: view, showSite: showSite, carried: carried?.call(tasks[i]) ?? '', onOpen: () => _open(context, tasks[i])),
            ],
          ],
        ),
      ),
    );
  }
}

/// "New task: what needs doing?" with a goal, a type and a month (the web's quick add above the month list).
class _QuickAdd extends ConsumerStatefulWidget {
  const _QuickAdd({required this.all});
  final List<Task> all;
  @override
  ConsumerState<_QuickAdd> createState() => _QuickAddState();
}

class _QuickAddState extends ConsumerState<_QuickAdd> {
  final _title = TextEditingController();
  String _goal = '', _kind = '', _month = monthOf(DateTime.now());
  int? _site;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_busy) return;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = tr('A task needs a title.'));
      return;
    }
    final access = ref.read(accessProvider);
    final boot = ref.read(bootProvider);
    final picked = ref.read(siteProvider);
    final needsSite = picked == null && access.limited && !access.everySite();
    final siteId = picked ?? (needsSite ? (_site ?? boot?.sites.first.id) : null);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final saved = await ref.read(tasksProvider.notifier).create({
        'title': _title.text.trim(),
        'goal': sameGoal(_goal, widget.all),
        'kind': _kind.isEmpty ? '' : sameKind(_kind, widget.all),
        'due': monthRange(_month).$2,
        'owner_label': boot?.user.name ?? '',
        'site_id': siteId,
      });
      _title.clear();
      final f = ref.read(taskFiltersProvider);
      if (f.show == 'done') ref.read(taskFiltersProvider.notifier).set(f.copy(show: 'open'));
      if (mounted) toast(context, tr('Task added'), action: tr('Open'), onAction: () => GoRouter.of(context).push('/work/task/${saved.id}'));
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final boot = ref.watch(bootProvider);
    final needsSite = ref.watch(siteProvider) == null && access.limited && !access.everySite() && (boot?.sites.isNotEmpty ?? false);
    final goals = TaskView.goalsOf(widget.all);
    return Panel(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _title,
                  maxLength: 300,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                  decoration: InputDecoration(hintText: tr('New task: what needs doing?'), counterText: '', labelText: null),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                onPressed: _busy ? null : _add,
                icon: const Icon(LucideIcons.plus, size: 18),
                label: Text(tr('Add')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _MiniPick(
                icon: LucideIcons.target,
                label: _goal.isEmpty ? tr('Goal (optional)') : _goal,
                onTap: () async {
                  final g = await pickGoal(context, goals, _goal);
                  if (g != null) setState(() => _goal = g);
                },
              ),
              _MiniPick(
                icon: LucideIcons.tag,
                label: _kind.isEmpty ? tr('No type') : tr(_kind),
                onTap: () async {
                  final k = await pickOne<String>(context, title: tr('Type'), current: _kind, options: [('', tr('No type')), for (final k in taskKinds) (k, tr(k))]);
                  if (k != null) setState(() => _kind = k);
                },
              ),
              _MiniPick(
                icon: LucideIcons.calendar,
                label: monthWord(_month),
                onTap: () async {
                  final now = DateTime.now();
                  final options = [for (var i = -3; i <= 12; i++) monthOf(DateTime(now.year, now.month + i, 1))];
                  final m = await pickOne<String>(context, title: tr('Month'), current: _month, options: [for (final m in options) (m, monthWord(m))]);
                  if (m != null) setState(() => _month = m);
                },
              ),
              if (needsSite)
                _MiniPick(
                  icon: LucideIcons.globe,
                  label: boot!.sites.firstWhere((s) => s.id == (_site ?? boot.sites.first.id), orElse: () => boot.sites.first).host,
                  onTap: () async {
                    final s = await pickOne<int>(context, title: tr('Site'), current: _site ?? boot.sites.first.id, options: [for (final s in boot.sites) (s.id, s.host)]);
                    if (s != null) setState(() => _site = s);
                  },
                ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: TextStyle(color: c.down, fontSize: 13)),
            ),
        ],
      ),
    );
  }
}

class _MiniPick extends StatelessWidget {
  const _MiniPick({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 10)),
    onPressed: onTap,
    icon: Icon(icon, size: 15),
    label: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 170),
      child: Text(label, overflow: TextOverflow.ellipsis),
    ),
  );
}

// ---- The list (the web's table) ------------------------------------------------------------------------------------

class _ListView extends ConsumerWidget {
  const _ListView({required this.view, required this.showSite});
  final TaskView view;
  final bool showSite;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = view.f;
    final list = view.visible;
    final rows = list.where((t) => (f.status.isEmpty || t.status == f.status) && !view.doneHidden(t)).toList();
    int cmp(Task a, Task b) {
      switch (f.sort) {
        case 'title':
          final c = a.title.toLowerCase().compareTo(b.title.toLowerCase());
          return (f.descending ? -c : c) != 0 ? (f.descending ? -c : c) : byStatus(a, b);
        case 'priority':
          final c = priorities.indexWhere((p) => p.$1 == a.priority) - priorities.indexWhere((p) => p.$1 == b.priority);
          return (f.descending ? -c : c) != 0 ? (f.descending ? -c : c) : byStatus(a, b);
        case 'due':
          if (a.due.isEmpty) return b.due.isEmpty ? byStatus(a, b) : 1; // no date goes last, whichever way
          if (b.due.isEmpty) return -1;
          final c = a.due.compareTo(b.due);
          return (f.descending ? -c : c) != 0 ? (f.descending ? -c : c) : byStatus(a, b);
        default:
          return byStatus(a, b);
      }
    }

    rows.sort(cmp);
    final doneN = f.status.isNotEmpty ? 0 : list.where((t) => !t.isOpen).length;
    void set(TaskFilters n) => ref.read(taskFiltersProvider.notifier).set(n);
    final note = doneN == 0
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(f.allDone ? tr('Done tasks are shown.') : '${Fmt.n(doneN)} ${tr(doneN == 1 ? 'done task hidden.' : 'done tasks hidden.')}', style: Theme.of(context).textTheme.bodySmall),
                ),
                TextButton(
                  onPressed: () => set(f.copy(allDone: !f.allDone)),
                  child: Text(tr(f.allDone ? 'Hide done' : 'Show done')),
                ),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?note,
        if (rows.isEmpty)
          doneN > 0 && !f.allDone
              ? Empty(tr('Nothing left to do here.'), detail: tr('Every task in these filters is done.'), icon: LucideIcons.circleCheck)
              : Empty(tr('Nothing matches these filters'), detail: tr('Change the filters above.'), icon: LucideIcons.filterX)
        else
          _Rows(tasks: rows, view: 'list', showSite: showSite, carried: view.carriedFrom),
      ],
    );
  }
}

// ---- The board: four columns side by side, swiped one at a time ----------------------------------------------------

class _Kanban extends ConsumerStatefulWidget {
  const _Kanban({required this.view, required this.showSite});
  final TaskView view;
  final bool showSite;
  @override
  ConsumerState<_Kanban> createState() => _KanbanState();
}

class _KanbanState extends ConsumerState<_Kanban> {
  final _scroll = ScrollController();
  int _col = 0;
  int? _dragging;
  OverlayEntry? _drop;
  double _extent = 300;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final i = (_scroll.offset / _extent).round().clamp(0, 3);
      if (i != _col) setState(() => _col = i);
    });
  }

  @override
  void dispose() {
    _drop?.remove();
    _scroll.dispose();
    super.dispose();
  }

  void _go(int i) => _scroll.animateTo(i * _extent, duration: const Duration(milliseconds: 280), curve: Curves.easeOutCubic);

  Future<void> _move(int id, String to) async {
    final t = ref.read(tasksProvider.notifier).byId(id);
    if (t == null || t.status == to) return;
    await moveTask(context, ref, t, to, onMoved: _follow(id));
  }

  /// After a card moves (dragged, or its status chip), follow it: the board scrolls to the column it went to (no more
  /// staring at the column it left), and a message says where it went, with Undo.
  void Function(String was, String now) _follow(int id) => (was, now) {
      final i = statuses.indexWhere((s) => s.$1 == now);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && i >= 0) _go(i);
      });
      if (now != 'done' && mounted) {
        toast(context, trf('Moved to {column}', {'column': columnWord(statuses[i].$2)}), action: tr('Undo'), onAction: () => ref.read(tasksProvider.notifier).setStatus(id, was).catchError((_) {}));
      }
    };

  /// While a card is held, the four statuses wait at the bottom of the screen, so a card can go to a column that's off screen.
  void _showDrop() {
    final c = C.of(context);
    _drop = OverlayEntry(
      builder: (ctx) => Positioned(
        left: 8,
        right: 8,
        bottom: 12 + MediaQuery.paddingOf(ctx).bottom,
        child: Material(
          color: c.ink,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Row(
              children: [
                for (final s in statuses)
                  Expanded(
                    child: DragTarget<int>(
                      onWillAcceptWithDetails: (_) => true,
                      onAcceptWithDetails: (d) => _move(d.data, s.$1),
                      builder: (ctx, cand, _) => AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        height: 62,
                        margin: const EdgeInsets.all(3),
                        decoration: BoxDecoration(color: cand.isNotEmpty ? c.blue : c.onInk.withValues(alpha: .08), borderRadius: BorderRadius.circular(12)),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(statusIcons[s.$1], size: 18, color: cand.isNotEmpty ? Colors.white : c.onInk),
                            const SizedBox(height: 3),
                            Text(
                              columnWord(s.$2),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cand.isNotEmpty ? Colors.white : c.onInk),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    Overlay.of(context).insert(_drop!);
  }

  void _hideDrop() {
    _drop?.remove();
    _drop = null;
    if (mounted) setState(() => _dragging = null);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = widget.view;
    final canEdit = ref.watch(accessProvider).canEdit('tasks');
    final width = MediaQuery.sizeOf(context).width;
    final colWidth = (width - 52).clamp(260.0, 420.0);
    _extent = colWidth + 10;
    final recent = recentStart();
    final cols = [for (final s in statuses) (s, v.visible.where((t) => t.status == s.$1 && !v.doneHidden(t)).toList()..sort(s.$1 == 'done' ? byFinished : byDue))];
    final allDone = v.visible.where((t) => t.status == 'done').length;
    final oldDone = v.visible.where((t) => t.status == 'done' && !(t.completedOn.isNotEmpty && t.completedOn.compareTo(recent) >= 0)).length;
    void set(TaskFilters n) => ref.read(taskFiltersProvider.notifier).set(n);

    Widget card(Task t) {
      final tile = Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: c.card,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _dragging == t.id ? c.blue : c.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: TaskTile(t, view: 'board', showSite: widget.showSite, carried: v.carriedFrom(t), onOpen: () => _open(context, t), onMoved: _follow(t.id)),
        ),
      );
      if (!canEdit) return tile;
      return LongPressDraggable<int>(
        data: t.id,
        hapticFeedbackOnStart: true,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () {
          setState(() => _dragging = t.id);
          _showDrop();
        },
        onDragEnd: (_) => _hideDrop(),
        onDraggableCanceled: (_, _) => _hideDrop(),
        feedback: Transform.translate(
          offset: const Offset(-40, -36),
          child: Material(
            color: Colors.transparent,
            child: Opacity(
              opacity: .92,
              child: Container(
                width: colWidth - 20,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: c.card,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: c.blue, width: 2),
                ),
                child: Text(
                  t.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text),
                ),
              ),
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: .35, child: tile),
        child: tile,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Which column is on screen, with counts; tap to jump.
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChipX(columnWord(cols[i].$1.$2), icon: statusIcons[cols[i].$1.$1], count: cols[i].$2.length, selected: _col == i, onTap: () => _go(i)),
                ),
            ],
          ),
        ),
        if (canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(tr('Hold a card to move it to another column.'), style: Theme.of(context).textTheme.bodySmall),
          ),
        SingleChildScrollView(
          controller: _scroll,
          scrollDirection: Axis.horizontal,
          physics: _SnapPhysics(extent: _extent),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 4; i++)
                Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 10 : 0),
                  child: DragTarget<int>(
                    onAcceptWithDetails: (d) => _move(d.data, cols[i].$1.$1),
                    builder: (ctx, cand, _) {
                      final key = cols[i].$1.$1;
                      final here = cols[i].$2;
                      final none = key == 'done' && allDone > 0 ? tr('Nothing done in the last 7 days.') : tr('No task');
                      return Semantics(
                        label: columnWord(cols[i].$1.$2),
                        container: true,
                        child: Container(
                          width: colWidth,
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
                          decoration: BoxDecoration(
                            color: cand.isNotEmpty ? c.bluePale : c.sunk,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: cand.isNotEmpty ? c.blue : c.line),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                                child: Row(
                                  children: [
                                    Icon(statusIcons[key], size: 16, color: c.text2),
                                    const SizedBox(width: 6),
                                    Semantics(header: true, child: Text(columnWord(cols[i].$1.$2), style: Theme.of(context).textTheme.titleMedium)),
                                    const Spacer(),
                                    Text(
                                      Fmt.n(here.length),
                                      style: TextStyle(color: c.muted, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()]),
                                    ),
                                  ],
                                ),
                              ),
                              if (here.isEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                                  child: Text(none, style: TextStyle(color: c.muted, fontSize: 13)),
                                ),
                              for (final t in here) card(t),
                              if (key == 'done' && oldDone > 0)
                                TextButton(
                                  onPressed: () => set(f(v).copy(allDone: !v.f.allDone)),
                                  child: Text(v.f.allDone ? tr('Show only the last 7 days') : trf('See all {n} done', {'n': Fmt.n(allDone)})),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  TaskFilters f(TaskView v) => v.f;
}

/// Swipes stop on a column, like pages.
class _SnapPhysics extends ScrollPhysics {
  const _SnapPhysics({required this.extent, super.parent});
  final double extent;
  @override
  _SnapPhysics applyTo(ScrollPhysics? ancestor) => _SnapPhysics(extent: extent, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) || (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    var page = position.pixels / extent;
    if (velocity < -toleranceFor(position).velocity) {
      page -= .5;
    } else if (velocity > toleranceFor(position).velocity) {
      page += .5;
    }
    final target = (page.roundToDouble() * extent).clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < toleranceFor(position).distance) return null;
    return ScrollSpringSimulation(spring, position.pixels, target, velocity, tolerance: toleranceFor(position));
  }

  @override
  bool get allowImplicitScrolling => false;
}

// ---- Sort & filter -------------------------------------------------------------------------------------------------

class _FilterButton extends ConsumerWidget {
  const _FilterButton({required this.all});
  final List<Task> all;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(taskFiltersProvider);
    final c = C.of(context);
    final n = f.active;
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 12)),
      icon: const Icon(LucideIcons.slidersHorizontal, size: 16),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(tr(f.view == 'list' ? 'Sort & filter' : 'Filter')),
          if (n > 0)
            Container(
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(99)),
              child: Text(
                Fmt.n(n),
                style: TextStyle(color: c.onInk, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => _FilterSheet(all: all),
      ),
    );
  }
}

class _FilterSheet extends ConsumerStatefulWidget {
  const _FilterSheet({required this.all});
  final List<Task> all;
  @override
  ConsumerState<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends ConsumerState<_FilterSheet> {
  late final _q = TextEditingController(text: ref.read(taskFiltersProvider).query);

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = ref.watch(taskFiltersProvider);
    final host = ref.watch(siteHostProvider);
    void set(TaskFilters n) => ref.read(taskFiltersProvider.notifier).set(n);
    final here = widget.all.where((t) => host == null || t.siteHost.isEmpty || t.siteHost == host).toList();
    final kinds = {
      for (final t in here)
        if (t.kind.isNotEmpty) t.kind,
    }.toList()..sort();
    final goals = {
      for (final t in here)
        if (t.goal.trim().isNotEmpty) t.goal.trim(),
    }.toList()..sort();
    final people = {
      for (final t in here)
        if (t.owner.isNotEmpty) t.owner,
    }.toList()..sort();
    final c = C.of(context);
    Widget chips(List<(String, String)> options, String chosen, ValueChanged<String> pick, {Map<String, IconData>? icons}) => Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [for (final o in options) ChoiceChipX(o.$2, selected: o.$1 == chosen, icon: icons?[o.$1], onTap: () => pick(o.$1))],
    );
    Future<String?> day(String current) async {
      final d = await showDatePicker(context: context, firstDate: DateTime(2020), lastDate: DateTime(DateTime.now().year + 3), initialDate: Day.valid(current) ? Day.parse(current) : DateTime.now());
      return d == null ? null : Day.iso(d);
    }

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .88),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Row(
              children: [
                Expanded(child: Text(tr(f.view == 'list' ? 'Sort & filter' : 'Filter'), style: Theme.of(context).textTheme.titleMedium)),
                if (f.active > 0 || f.sort.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      _q.clear();
                      set(TaskFilters(view: f.view, show: f.show, allDone: f.allDone, month: f.month));
                    },
                    child: Text(tr('Clear filters')),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onChanged: (v) => set(f.copy(query: v)),
              decoration: InputDecoration(
                hintText: tr('Search tasks'),
                prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
                prefixIconConstraints: const BoxConstraints(minWidth: 40),
              ),
            ),
            if (f.view == 'list') ...[
              SheetLabel(tr('Sort by')),
              chips([('', tr('Status')), ('title', tr('Title')), ('priority', tr('Priority')), ('due', tr('Due date'))], f.sort, (id) {
                if (id == f.sort && id.isNotEmpty) {
                  set(f.copy(descending: !f.descending));
                } else {
                  set(f.copy(sort: id, descending: id == 'priority'));
                }
              }),
              if (f.sort.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Icon(f.descending ? LucideIcons.arrowDown : LucideIcons.arrowUp, size: 16, color: c.blue),
                      const SizedBox(width: 6),
                      Text(tr(f.descending ? 'High to low' : 'Low to high'), style: TextStyle(color: c.text2, fontSize: 12.5)),
                      const Spacer(),
                      TextButton(
                        onPressed: () => set(f.copy(descending: !f.descending)),
                        child: Text(tr('Reverse')),
                      ),
                    ],
                  ),
                ),
            ],
            SheetLabel(tr('Period')),
            chips(
              [('all', tr('All dates')), ('week', tr('This week')), ('month', tr('Month')), ('dates', tr('Dates'))],
              f.period,
              (id) => set(f.copy(period: id, month: f.month.isEmpty ? monthOf(DateTime.now()) : f.month)),
            ),
            if (f.period == 'month') _MonthNav(f: f, onChanged: set),
            if (f.period == 'dates')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                        icon: const Icon(LucideIcons.calendar, size: 16),
                        label: Text(f.from.isEmpty ? tr('From') : '${tr('From')} ${Fmt.dayShort(f.from)}'),
                        onPressed: () async {
                          final d = await day(f.from);
                          if (d != null) set(ref.read(taskFiltersProvider).copy(from: d));
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                        icon: const Icon(LucideIcons.calendar, size: 16),
                        label: Text(f.to.isEmpty ? tr('To') : '${tr('To')} ${Fmt.dayShort(f.to)}'),
                        onPressed: () async {
                          final d = await day(f.to);
                          if (d != null) set(ref.read(taskFiltersProvider).copy(to: d));
                        },
                      ),
                    ),
                  ],
                ),
              ),
            if (f.view == 'list') ...[
              SheetLabel(tr('Status')),
              chips([('', tr('All statuses')), for (final s in statuses) (s.$1, columnWord(s.$2))], f.status, (id) => set(f.copy(status: id)), icons: statusIcons),
            ],
            SheetLabel(tr('Type')),
            chips([('', tr('All types')), for (final k in kinds) (k, tr(k))], f.kind, (id) => set(f.copy(kind: id))),
            if (goals.isNotEmpty || f.goal.isNotEmpty) ...[
              SheetLabel(tr('Goal')),
              chips([('', tr('All goals')), for (final g in goals) (g, g)], f.goal, (id) => set(f.copy(goal: id))),
            ],
            SheetLabel(tr('Assigned to')),
            chips([('', tr('Everyone')), (unassigned, tr('Unassigned')), for (final p in people) (p, p)], f.owner, (id) => set(f.copy(owner: id))),
            const SizedBox(height: 18),
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close'))),
          ],
        ),
      ),
    );
  }
}
