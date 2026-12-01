import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';

/// Tasks, as the web's design/mockups/tasks.js keeps them: one list for the whole team (GET /api/tasks), filtered on the
/// phone so a filter never loses what's being typed. Statuses, priorities and types are the web's own.

const statuses = [('todo', 'To start'), ('doing', 'In progress'), ('blocked', 'Blocked'), ('done', 'Done')];
const priorities = [('low', 'Low'), ('medium', 'Normal'), ('high', 'High')];
const taskKinds = ['SEO', 'Content', 'Links', 'Technical', 'UX', 'Ads', 'Social', 'Lead magnet'];
const statusIcons = {'todo': LucideIcons.circle, 'doing': LucideIcons.circleDot, 'blocked': LucideIcons.octagonPause, 'done': LucideIcons.circleCheck};
const unassigned = '__unassigned';

/// "Done" already means something else in French on the Backlinks screen (the web's columnWord).
String columnWord(String word) => word == 'Done' && Words.lang == 'fr' ? 'Terminé' : tr(word);
String statusWord(String key) => columnWord(statuses.firstWhere((s) => s.$1 == key, orElse: () => (key, key)).$2);
String priorityWord(String key) => tr(priorities.firstWhere((p) => p.$1 == key, orElse: () => (key, key)).$2);

String _pad(int n) => n.toString().padLeft(2, '0');
String todayIso() => Day.iso(DateTime.now());
String monthOf(DateTime d) => '${d.year}-${_pad(d.month)}';
(String, String) weekRange() {
  final now = DateTime.now();
  final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));
  return (Day.iso(monday), Day.iso(DateTime(monday.year, monday.month, monday.day + 6)));
}

(String, String) monthRange(String month) {
  final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
  return ('$month-01', Day.iso(DateTime(y, m + 1, 0)));
}

String moveMonth(String month, int step) {
  final y = int.parse(month.substring(0, 4)), m = int.parse(month.substring(5, 7));
  return monthOf(DateTime(y, m + step, 1));
}

String _locale() => Words.lang == 'fr' ? 'fr_FR' : 'en_GB';
String monthWord(String month) {
  final s = DateFormat('MMMM y', _locale()).format(DateTime(int.parse(month.substring(0, 4)), int.parse(month.substring(5, 7))));
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

/// "29 Nov, 14:05" for comments and Created.
String whenWord(String? iso) {
  if (iso == null || iso.isEmpty) return '';
  final t = DateTime.tryParse(iso);
  if (t == null) return iso;
  return DateFormat('d MMM, HH:mm', _locale()).format(t.toLocal());
}

String recentStart() {
  final n = DateTime.now();
  return Day.iso(DateTime(n.year, n.month, n.day - 6));
}

String plain(String? s) => (s ?? '').trim().toLowerCase();

/// One task, read safely from the server's answer.
class Task {
  Task(this.raw);
  final Map<String, Object?> raw;
  int get id => raw['id'].integer ?? 0;
  String get title => raw['title'].str ?? '';
  String get description => raw['description'].str ?? '';
  String get status => raw['status'].str ?? 'todo';
  String get priority => raw['priority'].str ?? 'medium';
  int? get siteId => raw['site_id'].integer;
  String get siteHost => raw['site_host'].str ?? '';
  String get due => raw['due'].str ?? '';
  String get kind => raw['kind'].str ?? '';
  String get goal => raw['goal'].str ?? '';
  String get owner => raw['owner_label'].str ?? '';
  String get createdBy => raw['created_by'].str ?? '';
  String get createdAt => raw['created_at'].str ?? '';
  String get completedOn => raw['completed_on'].str ?? '';
  String get version => raw['version'].str ?? '';
  List<String> get pages => [for (final p in raw['pages'].list) '$p'];
  List<String> get keywords => [for (final k in raw['keywords'].list) '$k'];
  Map<String, Object?> get about => raw['about'].map;
  String get aboutMain => about['main'].str ?? '';
  List<Map<String, Object?>> get aboutItems => [for (final i in about['items'].list) i.map];
  List<Map<String, Object?>> get comments => [for (final c in raw['comments'].list) c.map];
  Map<String, Object?>? get source => raw['source'] is Map ? raw['source'].map : null;
  Map<String, Object?>? get finding => raw['finding'] is Map ? raw['finding'].map : null;

  bool get isOpen => status != 'done';
  bool get isLate => isOpen && due.isNotEmpty && due.compareTo(todayIso()) < 0;
}

/// Soonest first, with no date last.
int byDue(Task a, Task b) {
  final c = (a.due.isEmpty ? '9999' : a.due).compareTo(b.due.isEmpty ? '9999' : b.due);
  return c != 0 ? c : b.id - a.id;
}

int byStatus(Task a, Task b) {
  final c = statuses.indexWhere((s) => s.$1 == a.status) - statuses.indexWhere((s) => s.$1 == b.status);
  return c != 0 ? c : byDue(a, b);
}

int byFinished(Task a, Task b) {
  final c = b.completedOn.compareTo(a.completedOn);
  return c != 0 ? c : byDue(a, b);
}

/// The whole list, kept on the phone so a status change shows at once and is put back if the server says no.
class TasksStore extends AsyncNotifier<List<Task>> {
  @override
  Future<List<Task>> build() async => _fetch();

  Future<List<Task>> _fetch() async {
    final Object? answer = await Api.instance.get('tasks');
    return [for (final t in answer.map['tasks'].list) Task(t.map)];
  }

  Future<void> refresh() async {
    try {
      final fresh = await _fetch();
      state = AsyncData(fresh);
    } catch (e, s) {
      if (state.value == null) state = AsyncError(e, s);
      rethrow;
    }
  }

  List<Task> get _now => state.value ?? const [];
  Task? byId(int id) {
    for (final t in _now) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// A saved task replaces its old copy (or joins the top). A save doesn't re-read the checks: what was known stays,
  /// unless the status just changed what it means (the web's keep()).
  Task keep(Object? answer) {
    final raw = Map<String, Object?>.of(answer.map);
    final list = [..._now];
    final at = list.indexWhere((t) => t.id == raw['id'].integer);
    if (at >= 0 && !raw.containsKey('finding')) raw['finding'] = list[at].status == raw['status'].str ? list[at].raw['finding'] : null;
    final task = Task(raw);
    if (at >= 0) {
      list[at] = task;
    } else {
      list.insert(0, task);
    }
    state = AsyncData(list);
    return task;
  }

  void forget(int id) => state = AsyncData([
    for (final t in _now)
      if (t.id != id) t,
  ]);

  /// Moves a card: shown at once, put back if the server says no. Throws the server's sentence.
  Future<void> setStatus(int id, String to) async {
    final task = byId(id);
    if (task == null || task.status == to) return;
    final was = task.raw;
    keep({...task.raw, 'status': to, if (to == 'done') 'completed_on': todayIso() else 'completed_on': ''});
    try {
      keep(await Api.instance.patch('tasks/$id', {'status': to}));
    } catch (_) {
      keep(was);
      rethrow;
    }
  }

  Future<Task> create(Map<String, Object?> body) async => keep(await Api.instance.post('tasks', body));

  Future<void> delete(int id) async {
    await Api.instance.delete('tasks/$id');
    forget(id);
  }

  Future<Task> restore(int id) async => keep(await Api.instance.post('tasks/$id/restore'));
}

final tasksProvider = AsyncNotifierProvider<TasksStore, List<Task>>(TasksStore.new);

/// The board's filters and view, kept while the app is open (the web keeps them in the address).
class TaskFilters {
  const TaskFilters({
    this.view = 'months',
    this.show = 'open',
    this.allDone = false,
    this.query = '',
    this.status = '',
    this.kind = '',
    this.goal = '',
    this.owner = '',
    this.period = 'all',
    this.month = '',
    this.from = '',
    this.to = '',
    this.sort = '',
    this.descending = false,
  });
  final String view, show, query, status, kind, goal, owner, period, month, from, to, sort;
  final bool allDone, descending;

  TaskFilters copy({
    String? view,
    String? show,
    bool? allDone,
    String? query,
    String? status,
    String? kind,
    String? goal,
    String? owner,
    String? period,
    String? month,
    String? from,
    String? to,
    String? sort,
    bool? descending,
  }) => TaskFilters(
    view: view ?? this.view,
    show: show ?? this.show,
    allDone: allDone ?? this.allDone,
    query: query ?? this.query,
    status: status ?? this.status,
    kind: kind ?? this.kind,
    goal: goal ?? this.goal,
    owner: owner ?? this.owner,
    period: period ?? this.period,
    month: month ?? this.month,
    from: from ?? this.from,
    to: to ?? this.to,
    sort: sort ?? this.sort,
    descending: descending ?? this.descending,
  );

  /// How many filters are on, for the button's badge (the web's Filter count).
  int get active => [query, kind, goal, owner, view == 'list' ? status : '', period == 'all' ? '' : period].where((s) => s.isNotEmpty).length;

  (String, String)? range() {
    if (period == 'week') return weekRange();
    if (period == 'month') return monthRange(month.isEmpty ? monthOf(DateTime.now()) : month);
    if (period == 'dates' && from.isNotEmpty && to.isNotEmpty) return from.compareTo(to) <= 0 ? (from, to) : (to, from);
    return null;
  }
}

class TaskFiltersChoice extends Notifier<TaskFilters> {
  static const _key = 'taskView';
  @override
  TaskFilters build() {
    final v = ref.read(prefsProvider).getString(_key);
    return TaskFilters(view: const ['months', 'board', 'list'].contains(v) ? v! : 'months', month: monthOf(DateTime.now()));
  }

  void set(TaskFilters f) {
    if (f.view != state.view) ref.read(prefsProvider).setString(_key, f.view);
    state = f;
  }
}

final taskFiltersProvider = NotifierProvider<TaskFiltersChoice, TaskFilters>(TaskFiltersChoice.new);

/// The web's filtering rules, for one site (null = All sites).
class TaskView {
  TaskView(this.all, this.f, this.host);
  final List<Task> all;
  final TaskFilters f;
  final String? host;

  /// A task for all sites belongs to every site's board.
  bool onThisSite(Task t) => host == null || t.siteHost.isEmpty || t.siteHost == host;

  /// Work from an earlier period comes up until it's done. Once done, it also stays in the period it was finished in.
  String carriedFrom(Task t) {
    final r = f.range();
    if (r == null || t.due.isEmpty || t.due.compareTo(r.$1) >= 0) return '';
    final doneHere = !t.isOpen && t.completedOn.isNotEmpty && t.completedOn.compareTo(r.$1) >= 0 && t.completedOn.compareTo(r.$2) <= 0;
    return t.isOpen || doneHere ? t.due.substring(0, 7) : '';
  }

  bool matches(Task t) {
    if (!onThisSite(t)) return false;
    if (f.kind.isNotEmpty && t.kind != f.kind) return false;
    if (f.goal.isNotEmpty && plain(t.goal) != plain(f.goal)) return false;
    if (f.owner == unassigned ? t.owner.isNotEmpty : (f.owner.isNotEmpty && t.owner != f.owner)) return false;
    if (f.query.isNotEmpty) {
      final hay = [t.title, t.description, t.owner, t.kind, t.goal, t.source?['label'].str ?? '', ...t.pages, ...t.keywords, ...t.aboutItems.map((i) => i['label'].str ?? '')].join(' ').toLowerCase();
      if (!hay.contains(f.query.toLowerCase())) return false;
    }
    return true;
  }

  bool inPeriod(Task t) {
    final r = f.range();
    return r == null || (t.due.isNotEmpty && t.due.compareTo(r.$1) >= 0 && t.due.compareTo(r.$2) <= 0) || carriedFrom(t).isNotEmpty;
  }

  late final List<Task> visible = all.where((t) => matches(t) && inPeriod(t)).toList();

  bool shownByMonth(Task t) => f.show == 'all' || (f.show == 'done' ? !t.isOpen : t.isOpen);

  /// Board and list keep finished work out of the way (owner, 2026-11-23): the board's Done column shows the last 7 days,
  /// the list hides done tasks, until "See all" / "Show done". Picking Done in the status filter shows them too.
  bool doneHidden(Task t) {
    if (t.isOpen || f.allDone || f.view == 'months') return false;
    if (f.view == 'list') return f.status != 'done';
    return !(t.completedOn.isNotEmpty && t.completedOn.compareTo(recentStart()) >= 0);
  }

  int get undatedHidden => f.range() == null ? 0 : all.where((t) => matches(t) && t.due.isEmpty).length;

  /// Goals already used, most used first.
  static List<String> goalsOf(List<Task> all) {
    final seen = <String, (String, int)>{};
    for (final t in all) {
      final g = t.goal.trim();
      if (g.isEmpty) continue;
      final k = plain(g);
      final was = seen[k];
      seen[k] = (was?.$1 ?? g, (was?.$2 ?? 0) + 1);
    }
    final list = seen.values.toList()..sort((a, b) => b.$2 != a.$2 ? b.$2 - a.$2 : a.$1.compareTo(b.$1));
    return [for (final g in list) g.$1];
  }
}

/// "technical", "Technical" and the French "Technique" are one type; anything new stays as typed.
String sameKind(String typed, List<Task> all) {
  for (final k in taskKinds) {
    if (plain(k) == plain(typed) || plain(tr(k)) == plain(typed)) return k;
  }
  for (final t in all) {
    if (t.kind.isNotEmpty && plain(t.kind) == plain(typed)) return t.kind;
  }
  return typed.trim();
}

String sameGoal(String typed, List<Task> all) {
  for (final g in TaskView.goalsOf(all)) {
    if (plain(g) == plain(typed)) return g;
  }
  return typed.trim();
}

/// What a task is about, as kinds (task-about.js KINDS).
class AboutKind {
  const AboutKind(this.id, this.label, this.many, this.icon, this.hint, {this.typed = false});
  final String id, label, many, hint;
  final IconData icon;
  final bool typed;
}

const aboutKinds = [
  AboutKind('page', 'Page', 'Pages', LucideIcons.fileText, 'Pick or type a page', typed: true),
  AboutKind('keyword', 'Keyword', 'Keywords', LucideIcons.keyRound, 'Pick or type a keyword', typed: true),
  AboutKind('ranking', 'Ranking', 'Rankings', LucideIcons.trendingUp, "Pick a tracked keyword's position"),
  AboutKind('technical', 'Technical', 'Technical issues', LucideIcons.heartPulse, 'Pick an issue the checks found'),
  AboutKind('note', 'Note', 'Notes', LucideIcons.stickyNote, 'Pick a note'),
  AboutKind('backlink', 'Backlink', 'Backlinks', LucideIcons.link2, 'Pick one of your backlinks'),
  AboutKind('domain', 'Link to get', 'Links to get', LucideIcons.globe, 'Pick or type a website to get a link from', typed: true),
  AboutKind('competitor', 'Competitor', 'Competitors', LucideIcons.crosshair, 'Pick a competitor'),
];
const generalKind = AboutKind('general', 'General', 'General', LucideIcons.circleDot, '');
AboutKind? aboutKindOf(String id) {
  for (final k in aboutKinds) {
    if (k.id == id) return k;
  }
  return id == 'general' ? generalKind : null;
}

/// A page as its path, so a card reads /freezones/ rather than the whole address.
String pagePath(String ref) {
  final text = ref.replaceFirst(RegExp(r'^[a-z][a-z0-9+.-]*://', caseSensitive: false), '').replaceFirst(RegExp(r'^www\.'), '');
  final slash = text.indexOf('/');
  if (text.contains('.') && slash > 0) return text.substring(slash).isEmpty ? '/' : text.substring(slash);
  if (text.contains('.') && slash < 0) return '/';
  return text;
}

/// One link of a task, for its card and page: {kind, ref, label}.
class TaskLink {
  const TaskLink(this.kind, this.ref, this.label);
  final String kind, ref, label;
  String get name => kind == 'page' ? pagePath(ref) : (label.isEmpty ? ref : label);
}

/// What the task is linked to, the main kind first (task-about.js linkLine).
List<TaskLink> linksOf(Task t) {
  final all = [
    for (final p in t.pages) TaskLink('page', p, p),
    for (final k in t.keywords) TaskLink('keyword', k, k),
    for (final i in t.aboutItems)
      if (aboutKindOf(i['kind'].str ?? '') != null) TaskLink(i['kind'].str!, i['ref'].str ?? '', i['label'].str ?? ''),
  ];
  final groups = [for (final k in aboutKinds) all.where((l) => l.kind == k.id).toList()]..removeWhere((g) => g.isEmpty);
  groups.sort((a, b) => (a.first.kind == t.aboutMain ? 0 : 1) - (b.first.kind == t.aboutMain ? 0 : 1));
  return [for (final g in groups) ...g];
}
