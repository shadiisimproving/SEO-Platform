import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../notes/notes_screen.dart';
import 'task_about.dart';
import 'task_model.dart';
import 'task_widgets.dart';

/// A task's own page (web: the task panel in tasks.js): every field, edited in place. Each change is saved on its own
/// with the version the person was looking at, so two people can edit different things; if someone else changed the
/// same thing meanwhile, nothing is overwritten until this person has seen it and chosen (Keep mine / Use theirs).
/// [id] null: a new task, created with the button at the bottom.
class TaskPage extends ConsumerStatefulWidget {
  const TaskPage({super.key, required this.id});
  final int? id;
  @override
  ConsumerState<TaskPage> createState() => _TaskPageState();
}

const _fieldWords = {
  'title': 'Title',
  'status': 'Status',
  'priority': 'Priority',
  'due': 'Due date',
  'owner_label': 'Assigned to',
  'kind': 'Type',
  'goal': 'Goal',
  'description': 'Description',
  'pages': 'Pages',
  'keywords': 'Keywords',
  'about': 'About',
  'site_id': 'Site',
};

bool _same(Object? a, Object? b) {
  bool empty(Object? v) => v == null || v == '' || (v is List && v.isEmpty) || (v is Map && (v['main'] ?? '') == '' && (v['items'] as Object?).list.isEmpty);
  if (a is List || b is List || a is Map || b is Map) return (empty(a) && empty(b)) || jsonEncode(a) == jsonEncode(b);
  return '${a ?? ''}'.trim() == '${b ?? ''}'.trim();
}

class _TaskPageState extends ConsumerState<TaskPage> {
  final _title = TextEditingController();
  final _desc = TextEditingController();
  final _comment = TextEditingController();
  final _titleFocus = FocusNode();
  final _descFocus = FocusNode();
  Timer? _typing;
  Future<void> _chain = Future.value();
  bool _filled = false;
  bool _saving = false;
  String? _savedAt;
  String? _error;
  ({Map<String, Object?> mine, Task fresh, List<String> fields})? _clash;
  bool _commenting = false;
  String? _commentError;

  /// The task as this page last saw it from the server (its version is what a save says it changed from).
  Task? _base;

  // A new task's values, before it exists.
  late Map<String, Object?> _draft;
  AboutValue _about = const AboutValue();

  bool get _isNew => widget.id == null;

  @override
  void initState() {
    super.initState();
    final boot = ref.read(bootProvider);
    final access = ref.read(accessProvider);
    final site = ref.read(siteProvider) ?? (access.limited && !access.everySite() && (boot?.sites.isNotEmpty ?? false) ? boot!.sites.first.id : null);
    _draft = {'status': 'todo', 'priority': 'medium', 'site_id': site, 'owner_label': boot?.user.name ?? '', 'due': '', 'kind': '', 'goal': ''};
    _titleFocus.addListener(() {
      if (!_titleFocus.hasFocus) _flushText();
    });
    _descFocus.addListener(() {
      if (!_descFocus.hasFocus) _flushText();
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    if (!_isNew && _base != null) _flushText(); // leaving with typed words: they're still saved
    _title.dispose();
    _desc.dispose();
    _comment.dispose();
    _titleFocus.dispose();
    _descFocus.dispose();
    super.dispose();
  }

  void _fill(Task t) {
    _base = t;
    _title.text = t.title;
    _desc.text = t.description;
    _about = AboutValue.of(t);
    _filled = true;
  }

  /// A newer copy came in (a save, a refresh): text boxes being typed in keep their words.
  void _catchUp(Task t) {
    if (_base == null || t.version == _base!.version || _saving || _clash != null) return;
    _base = t;
    if (!_titleFocus.hasFocus && _title.text != t.title) _title.text = t.title;
    if (!_descFocus.hasFocus && _desc.text != t.description) _desc.text = t.description;
    _about = AboutValue.of(t);
  }

  void _onTyped() {
    if (_isNew) return;
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 1200), _flushText);
  }

  void _flushText() {
    _typing?.cancel();
    final b = _base;
    if (_isNew || b == null) return;
    final body = <String, Object?>{};
    if (_title.text.trim() != b.title.trim()) {
      if (_title.text.trim().isEmpty) {
        if (mounted) setState(() => _error = tr('A task needs a title.'));
        return;
      }
      body['title'] = _title.text;
    }
    if (_desc.text.trim() != b.description.trim()) body['description'] = _desc.text;
    if (body.isNotEmpty) _save(body);
  }

  /// Saves only what changed, one save after the other, each with the version the last one gave back.
  Future<void> _save(Map<String, Object?> mine) {
    if (_isNew) {
      setState(() => _draft.addAll(mine));
      return Future.value();
    }
    return _chain = _chain.then((_) async {
      final b = _base;
      if (b == null || !mounted) return;
      final cl = _clash;
      if (cl != null) {
        // Waiting on Keep mine / Use theirs: this change joins what Keep mine would send.
        setState(() => _clash = (mine: {...cl.mine, ...mine}, fresh: cl.fresh, fields: cl.fields));
        return;
      }
      setState(() {
        _saving = true;
        _error = null;
      });
      final store = ref.read(tasksProvider.notifier);
      try {
        final saved = store.keep(await Api.instance.patch('tasks/${b.id}', {...mine, 'expected_version': b.version}));
        _base = saved;
        _savedAt = Fmt.ago(DateTime.now().toIso8601String());
      } on ApiError catch (e) {
        if (e.status == 409 && e.message.contains('while you had it open')) {
          await _clashed(b, mine);
        } else {
          _error = tr(e.message);
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    });
  }

  Future<void> _clashed(Task base, Map<String, Object?> mine) async {
    final store = ref.read(tasksProvider.notifier);
    try {
      await store.refresh();
    } catch (_) {}
    final fresh = store.byId(base.id);
    if (fresh == null) {
      _error = tr("That task doesn't exist.");
      return;
    }
    final fields = [
      for (final name in mine.keys)
        if (!_same(fresh.raw[name], base.raw[name]) && !_same(fresh.raw[name], mine[name])) name,
    ];
    if (fields.isEmpty) {
      try {
        _base = store.keep(await Api.instance.patch('tasks/${base.id}', {...mine, 'expected_version': fresh.version}));
        if (mounted) toast(context, tr("Task saved, with someone else's changes too."));
      } on ApiError catch (e) {
        _error = tr(e.message);
      }
      return;
    }
    _clash = (mine: mine, fresh: fresh, fields: fields);
  }

  Future<void> _keepMine() async {
    final cl = _clash;
    if (cl == null) return;
    setState(() => _saving = true);
    try {
      _base = ref.read(tasksProvider.notifier).keep(await Api.instance.patch('tasks/${cl.fresh.id}', {...cl.mine, 'expected_version': cl.fresh.version}));
      _clash = null;
      if (mounted) toast(context, tr('Task saved'));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _useTheirs() {
    final cl = _clash;
    if (cl == null) return;
    setState(() {
      _clash = null;
      _fill(cl.fresh);
    });
  }

  Object? _value(String name) => _isNew ? _draft[name] : _base?.raw[name];

  Future<void> _create() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = tr('A task needs a title.'));
      _titleFocus.requestFocus();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final all = ref.read(tasksProvider).value ?? const <Task>[];
    try {
      final saved = await ref.read(tasksProvider.notifier).create({
        ..._draft,
        'title': _title.text.trim(),
        'description': _desc.text,
        'kind': sameKind('${_draft['kind'] ?? ''}', all),
        'goal': sameGoal('${_draft['goal'] ?? ''}', all),
        ..._about.body(),
      });
      if (!mounted) return;
      final router = GoRouter.of(context);
      final messenger = ScaffoldMessenger.of(context);
      router.pushReplacement('/work/task/${saved.id}');
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr('Task created'))));
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete(Task t) async {
    final store = ref.read(tasksProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      _base = null; // nothing more to save
      await store.delete(t.id);
    } on ApiError catch (e) {
      _base = t;
      if (mounted) toast(context, tr(e.message));
      return;
    }
    if (mounted) Navigator.of(context).maybePop();
    toastUndo(messenger, tr('Task deleted'), () async {
      try {
        await store.restore(t.id);
      } on ApiError catch (e) {
        messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
      }
    });
  }

  Future<void> _sendComment(Task t) async {
    if (_comment.text.trim().isEmpty) {
      setState(() => _commentError = tr('A comment needs some text.'));
      return;
    }
    setState(() {
      _commenting = true;
      _commentError = null;
    });
    try {
      final saved = ref.read(tasksProvider.notifier).keep(await Api.instance.post('tasks/${t.id}/comments', {'text': _comment.text}));
      // A comment isn't a clash with the fields.
      if (_base != null) _base = Task({..._base!.raw, 'comments': saved.raw['comments'], 'version': saved.version});
      _comment.clear();
    } on ApiError catch (e) {
      _commentError = tr(e.message);
    } finally {
      if (mounted) setState(() => _commenting = false);
    }
  }

  // ---- the way back to the finding -----------------------------------------------------------------------------

  void _openFinding(String link) {
    final parts = link.replaceFirst('#', '').split('/').map(Uri.decodeComponent).toList();
    final route = parts.first;
    final rest = parts.skip(1).toList();
    String? to;
    switch (route) {
      case 'competitors':
        to = rest.length > 1 && rest[0] == 'list' ? '/competitors/${rest[1]}' : '/competitors';
      case 'keywords':
        to = '/keywords';
      case 'backlinks':
        to = '/more/links?tab=backlinks';
      case 'health':
        to = '/more/pages?tab=health';
      case 'settings':
        to = '/more/settings';
      case 'overview' || 'insights':
        to = '/more/search?tab=$route';
      case 'pages' || 'content' || 'map':
        to = '/more/pages?tab=$route';
      case 'ai':
        to = '/more/ai';
      case 'channels' || 'conversions':
        to = '/more/traffic?tab=${route == 'conversions' ? 'leads' : route}';
      case 'today':
        to = '/today';
      case 'tasks' || 'notes' || 'resources' || 'social':
        to = '/work?tab=$route';
    }
    if (to == null) return;
    if (to.startsWith('/competitors/')) {
      context.push(to);
    } else {
      context.go(to);
    }
  }

  // ---- drawing -------------------------------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final canEdit = ref.watch(accessProvider).canEdit('tasks');
    if (_isNew) {
      if (!canEdit) {
        return Scaffold(
          appBar: AppBar(leading: const _Back()),
          body: Failed(ApiError(tr("You don't have access to this."), noAccess: true)),
        );
      }
      return _scaffold(context, null, canEdit);
    }
    final state = ref.watch(tasksProvider);
    return state.when(
      skipLoadingOnRefresh: true,
      skipLoadingOnReload: true,
      loading: () => Scaffold(
        appBar: AppBar(leading: const _Back()),
        body: const Padding(padding: EdgeInsets.only(top: 12), child: Loading(blocks: 4)),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(leading: const _Back()),
        body: Failed(e, onRetry: () => ref.invalidate(tasksProvider)),
      ),
      data: (all) {
        Task? t;
        for (final x in all) {
          if (x.id == widget.id) t = x;
        }
        if (t == null) {
          return Scaffold(
            appBar: AppBar(leading: const _Back()),
            body: Empty(tr("That task doesn't exist."), detail: tr('It may have been deleted.'), icon: LucideIcons.squareX, action: tr('Back to tasks'), onAction: () => context.go('/work?tab=tasks')),
          );
        }
        if (!_filled) {
          _fill(t);
        } else {
          _catchUp(t);
        }
        return _scaffold(context, t, canEdit);
      },
    );
  }

  Widget _scaffold(BuildContext context, Task? t, bool canEdit) {
    final c = C.of(context);
    final boot = ref.watch(bootProvider);
    final access = ref.watch(accessProvider);
    final all = ref.watch(tasksProvider).value ?? const <Task>[];
    final siteId = _value('site_id').integer;
    final siteHost = siteId == null ? null : boot?.sites.where((s) => s.id == siteId).firstOrNull?.host;
    final status = '${_value('status') ?? 'todo'}';
    final priority = '${_value('priority') ?? 'medium'}';
    final owner = _value('owner_label').str ?? '';
    final due = _value('due').str ?? '';
    final kind = _value('kind').str ?? '';
    final goal = _value('goal').str ?? '';
    final source = t?.source;
    final made = t == null || t.createdAt.isEmpty ? null : '${tr('Created')} ${whenWord(t.createdAt)}${t.createdBy.isNotEmpty ? ' ${tr('by')} ${t.createdBy}' : ''}';

    // Assigned to only offers people who will see the task (BOOT assignees, per site; "all" for a task for every site).
    final here = (boot?.assignees[siteId == null ? 'all' : '$siteId']).map;
    final me = boot?.user.name;
    String ownerWhy(String name) {
      final level = here.isEmpty ? 'edit' : here[name].str;
      if (level == null) return tr(siteId == null ? "doesn't have every site" : "can't see this site");
      return level == 'view' ? tr('view only') : '';
    }

    Future<void> pickOwner() async {
      final names = here.isEmpty ? (boot?.team ?? const <String>[]) : here.keys.toList();
      final v = await pickOne<String>(
        context,
        title: tr('Assigned to'),
        current: owner,
        options: [('', tr('Nobody')), for (final n in names) (n, '$n${n == me ? ' (${tr('you')})' : ''}${ownerWhy(n).isNotEmpty ? ' (${ownerWhy(n)})' : ''}')],
      );
      if (v != null && v != owner) _save({'owner_label': v});
    }

    Future<void> pickSite() async {
      final options = <(int, String)>[if (!(access.limited && !access.everySite())) (-1, tr('All sites')), for (final s in [...?boot?.sites]) (s.id, s.host)];
      final v = await pickOne<int>(
        context,
        title: tr('Site'),
        current: siteId ?? -1,
        options: options,
        leading: (id) => id < 0 ? const Icon(LucideIcons.globe, size: 18) : DomainLogo(options.firstWhere((o) => o.$1 == id).$2, size: 18, them: false),
      );
      if (v == null || v == (siteId ?? -1)) return;
      _save({'site_id': v < 0 ? null : v});
    }

    Future<void> pickDue() async {
      final now = DateTime.now();
      final d = await showDatePicker(
        context: context,
        firstDate: DateTime(now.year - 3),
        lastDate: DateTime(now.year + 3),
        initialDate: Day.valid(due) ? Day.parse(due) : now.add(const Duration(days: 7)),
      );
      if (d != null) _save({'due': Day.iso(d)});
    }

    Future<void> pickKind() async {
      final options = <(String, String)>[('', tr('No type')), for (final k in taskKinds) (k, tr(k)), if (kind.isNotEmpty && !taskKinds.contains(kind)) (kind, kind), ('\u0000', tr('Another type…'))];
      final v = await pickOne<String>(context, title: tr('Type'), current: kind, options: options);
      if (v == null || !context.mounted) return;
      if (v == '\u0000') {
        final typed = await askText(context, title: tr('Type'), initial: kind);
        if (typed != null && typed.trim().isNotEmpty) _save({'kind': sameKind(typed, all)});
        return;
      }
      if (v != kind) _save({'kind': v});
    }

    final ownerWarn = owner.isNotEmpty && ownerWhy(owner).isNotEmpty && ownerWhy(owner) != tr('view only') ? '$owner: ${ownerWhy(owner)}. ${tr('Pick someone else.')}' : null;

    Widget field(String label, Widget value, {VoidCallback? onTap, Widget? trailing}) => Semantics(
      button: onTap != null,
      child: InkWell(
        onTap: canEdit ? onTap : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                SizedBox(
                  width: 112,
                  child: Text(label, style: TextStyle(color: c.text2, fontSize: 13)),
                ),
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: c.text),
                    child: value,
                  ),
                ),
                ?trailing,
                if (canEdit && onTap != null && trailing == null) Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
              ],
            ),
          ),
        ),
      ),
    );
    Widget muted(String s) => Text(
      s,
      style: TextStyle(color: c.muted, fontWeight: FontWeight.w400),
    );

    final f = t?.finding;
    return Scaffold(
      appBar: AppBar(
        leading: const _Back(),
        centerTitle: false,
        title: Text(tr(_isNew ? 'New task' : 'Task')),
        actions: [
          if (!_isNew && (_saving || _savedAt != null))
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Center(
                child: Text(_saving ? tr('Saving…') : tr('Saved'), style: TextStyle(fontSize: 12.5, color: c.muted)),
              ),
            ),
          if (t != null && canEdit)
            IconButton(
              tooltip: tr('Delete'),
              onPressed: () => _delete(t),
              icon: Icon(LucideIcons.trash2, color: c.down),
            ),
        ],
      ),
      bottomNavigationBar: !_isNew
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: c.card,
                border: Border(top: BorderSide(color: c.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: FilledButton(onPressed: _saving ? null : _create, child: Text(tr('Create task'))),
                ),
              ),
            ),
      body: ListView(
        padding: const EdgeInsets.only(top: 8, bottom: 32),
        children: [
          if (made != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(made, style: TextStyle(fontSize: 12.5, color: c.muted)),
            ),
          if (_clash != null) _clashBox(context, _clash!),
          if (f != null && f['state'] == 'gone')
            _note(
              context,
              LucideIcons.circleCheck,
              c.up,
              c.upPale,
              '${tr(f['by'] == 'health' ? 'Health test of' : 'Links check of')} ${Fmt.day(Day.iso(DateTime.parse('${f['at']}').toLocal()))} ${tr('no longer finds this: looks fixed.')}',
              status != 'done' && canEdit ? (tr('Mark as done'), () => _save({'status': 'done'})) : null,
            ),
          if (f != null && f['state'] == 'back')
            _note(
              context,
              LucideIcons.triangleAlert,
              c.warn,
              c.warnPale,
              '${tr(f['by'] == 'health' ? 'Health test of' : 'Links check of')} ${Fmt.day(Day.iso(DateTime.parse('${f['at']}').toLocal()))} ${tr('found this again after it was finished.')}',
              canEdit ? (tr('Reopen'), () => _save({'status': 'todo'})) : null,
            ),
          if (source != null) _sourceBox(context, source),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: TextField(
              controller: _title,
              focusNode: _titleFocus,
              readOnly: !canEdit,
              autofocus: _isNew,
              maxLength: 300,
              minLines: 1,
              maxLines: 4,
              onChanged: (_) => _onTyped(),
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.3),
              decoration: InputDecoration(labelText: '${tr('Title')} *', counterText: ''),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Row(
                children: [
                  Icon(LucideIcons.octagonAlert, size: 16, color: c.down),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!, style: TextStyle(color: c.down)),
                  ),
                ],
              ),
            ),
          Panel(
            child: Column(
              children: [
                field(
                  tr('Status'),
                  Align(alignment: Alignment.centerLeft, child: _StatusValue(status)),
                  onTap: () async {
                    final v = await pickOne<String>(
                      context,
                      title: tr('Status'),
                      current: status,
                      options: [for (final s in statuses) (s.$1, columnWord(s.$2))],
                      leading: (v) => Icon(statusIcons[v], size: 20),
                    );
                    if (v != null && v != status) _save({'status': v});
                  },
                ),
                Divider(height: 1, color: c.line),
                field(tr('Priority'), Text(priorityWord(priority), style: TextStyle(color: priority == 'high' ? c.down : c.text)), onTap: () async {
                  final v = await pickOne<String>(context, title: tr('Priority'), current: priority, options: [for (final p in priorities) (p.$1, tr(p.$2))]);
                  if (v != null && v != priority) _save({'priority': v});
                }),
                Divider(height: 1, color: c.line),
                field(
                  tr('Site'),
                  siteId == null
                      ? (t != null && t.siteHost.isNotEmpty ? Text('${tr('Site removed:')} ${t.siteHost}') : Text(tr('All sites')))
                      : Row(
                          children: [
                            DomainLogo(siteHost ?? '', size: 18, them: false),
                            const SizedBox(width: 8),
                            Flexible(child: Text(siteHost ?? '', overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                  onTap: pickSite,
                ),
                Divider(height: 1, color: c.line),
                field(tr('Assigned to'), owner.isEmpty ? muted(tr('Nobody')) : OwnerBit(owner), onTap: pickOwner),
                if (ownerWarn != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                    child: Row(
                      children: [
                        Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(ownerWarn, style: TextStyle(color: c.warn, fontSize: 12.5)),
                        ),
                      ],
                    ),
                  ),
                Divider(height: 1, color: c.line),
                field(
                  tr('Due date'),
                  due.isEmpty
                      ? muted(tr('No date'))
                      : Text(
                          Fmt.day(due),
                          style: TextStyle(color: t != null && t.isLate ? c.warn : c.text, fontFeatures: const [FontFeature.tabularFigures()]),
                        ),
                  onTap: pickDue,
                  trailing: due.isNotEmpty && canEdit
                      ? IconButton(
                          tooltip: tr('Clear the date'),
                          onPressed: () => _save({'due': ''}),
                          icon: Icon(LucideIcons.x, size: 18, color: c.muted),
                        )
                      : null,
                ),
                Divider(height: 1, color: c.line),
                field(tr('Type'), kind.isEmpty ? muted(tr('No type')) : Text(tr(kind)), onTap: pickKind),
                Divider(height: 1, color: c.line),
                field(
                  tr('Goal'),
                  goal.isEmpty
                      ? muted(canEdit ? tr('e.g. Strengthen site credibility') : '—')
                      : Row(
                          children: [
                            Icon(LucideIcons.target, size: 15, color: c.text2),
                            const SizedBox(width: 6),
                            Flexible(child: Text(goal)),
                          ],
                        ),
                  onTap: () async {
                    final g = await pickGoal(context, TaskView.goalsOf(all), goal);
                    if (g != null && g != goal) _save({'goal': sameGoal(g, all)});
                  },
                ),
              ],
            ),
          ),
          if (canEdit || _desc.text.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: TextField(
                controller: _desc,
                focusNode: _descFocus,
                readOnly: !canEdit,
                minLines: 3,
                maxLines: 14,
                maxLength: 20000,
                onChanged: (_) => _onTyped(),
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(labelText: tr('Description'), alignLabelWithHint: true, counterText: ''),
              ),
            ),
          Panel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('About'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                AboutEditor(
                  value: _about,
                  siteId: siteId,
                  host: siteHost,
                  enabled: canEdit,
                  onChanged: (v) {
                    setState(() => _about = v);
                    if (!_isNew) _save(v.body());
                  },
                ),
              ],
            ),
          ),
          if (t != null) _comments(context, t, canEdit),
          if (t != null) ...[NotesAbout(taskId: t.id, siteId: t.siteId, taskTitle: t.title)],
        ],
      ),
    );
  }

  Widget _note(BuildContext context, IconData icon, Color fg, Color bg, String words, (String, VoidCallback)? action) => Container(
    margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
    child: Row(
      children: [
        Icon(icon, size: 18, color: fg),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            words,
            style: TextStyle(color: fg, fontSize: 13.5, fontWeight: FontWeight.w500),
          ),
        ),
        if (action != null) TextButton(onPressed: action.$2, child: Text(action.$1)),
      ],
    ),
  );

  Widget _sourceBox(BuildContext context, Map<String, Object?> source) {
    final c = C.of(context);
    final facts = [
      for (final x in source['facts'].list)
        if ((x.str ?? '').isNotEmpty) x.str!,
    ];
    final link = source['link'].str ?? '';
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.target, size: 14, color: c.muted),
              const SizedBox(width: 6),
              Text(
                tr('Created from'),
                style: TextStyle(fontSize: 12.5, color: c.muted, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(source['label'].str ?? '', style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          if (facts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final x in facts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('•  ', style: TextStyle(color: c.muted)),
                          Expanded(
                            child: Text(x, style: TextStyle(fontSize: 13, color: c.text2)),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          if (link.startsWith('#'))
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(onPressed: () => _openFinding(link), icon: const Icon(LucideIcons.arrowUpRight, size: 16), label: Text(tr('Open finding'))),
            ),
        ],
      ),
    );
  }

  Widget _clashBox(BuildContext context, ({Map<String, Object?> mine, Task fresh, List<String> fields}) cl) {
    final c = C.of(context);
    String shown(String name) {
      final v = cl.fresh.raw[name];
      if (name == 'status') return statusWord('$v');
      if (name == 'priority') return priorityWord('$v');
      if (name == 'site_id') return cl.fresh.siteHost.isEmpty ? tr('All sites') : cl.fresh.siteHost;
      if (name == 'due') return '$v'.isEmpty ? '—' : Fmt.day('$v');
      if (name == 'pages' || name == 'keywords' || name == 'about') return linksOf(cl.fresh).map((l) => l.name).join(', ');
      final s = v.str ?? '';
      return s.isEmpty ? '—' : s;
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: c.downPale,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.down.withValues(alpha: .4)),
      ),
      child: Semantics(
        liveRegion: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(LucideIcons.octagonAlert, size: 18, color: c.down),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Someone else changed this task. Nothing is saved yet.'),
                    style: TextStyle(color: c.down, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final name in cl.fields)
              Padding(
                padding: const EdgeInsets.only(left: 26, bottom: 3),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${tr(_fieldWords[name] ?? name)}: ',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: '${tr('now')} ${shown(name)}'),
                    ],
                  ),
                  style: TextStyle(fontSize: 13, color: c.text),
                ),
              ),
            Row(
              children: [
                const SizedBox(width: 18),
                TextButton(onPressed: _saving ? null : _keepMine, child: Text(tr('Keep mine'))),
                TextButton(onPressed: _useTheirs, child: Text(tr('Use theirs'))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _comments(BuildContext context, Task t, bool canEdit) {
    final c = C.of(context);
    final me = ref.watch(bootProvider)?.user.name ?? '';
    final list = t.comments;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(tr('Comments'), style: Theme.of(context).textTheme.titleMedium),
              if (list.isNotEmpty) ...[const SizedBox(width: 8), TagPill(Fmt.n(list.length))],
            ],
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('No comments yet.'), style: Theme.of(context).textTheme.bodySmall),
            ),
          for (final m in list)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: c.bluePale, shape: BoxShape.circle),
                    child: Text(
                      (m['name'].str ?? '?').isEmpty ? '?' : m['name'].str!.characters.first.toUpperCase(),
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.blueText, fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text.rich(
                          TextSpan(
                            children: [
                              if ((m['name'].str ?? '').isNotEmpty)
                                TextSpan(
                                  text: '${m['name']} · ',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                                ),
                              TextSpan(text: whenWord(m['at'].str)),
                            ],
                          ),
                          style: TextStyle(fontSize: 12, color: c.muted),
                        ),
                        const SizedBox(height: 2),
                        SelectableText(m['text'].str ?? '', style: const TextStyle(fontSize: 14, height: 1.4)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (canEdit) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _comment,
              minLines: 2,
              maxLines: 6,
              maxLength: 2000,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(labelText: me.isEmpty ? tr('Comment') : '${tr('Comment as')} $me', alignLabelWithHint: true, counterText: ''),
            ),
            if (_commentError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_commentError!, style: TextStyle(color: c.down, fontSize: 13)),
              ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _commenting ? null : () => _sendComment(t),
                icon: const Icon(LucideIcons.send, size: 16),
                label: Text(tr('Add comment')),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatusValue extends StatelessWidget {
  const _StatusValue(this.status);
  final String status;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (fg, bg) = switch (status) {
      'doing' => (c.blueText, c.bluePale),
      'blocked' => (c.warn, c.warnPale),
      'done' => (c.up, c.upPale),
      _ => (c.text2, c.track),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 10, 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(statusIcons[status], size: 15, color: fg),
          const SizedBox(width: 6),
          Text(
            statusWord(status),
            style: TextStyle(fontWeight: FontWeight.w700, color: fg, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Back to where the person came from, or to the task list when the page was opened on its own (a link, after Create).
class _Back extends StatelessWidget {
  const _Back();
  @override
  Widget build(BuildContext context) => BackButton(onPressed: () => context.canPop() ? context.pop() : context.go('/work?tab=tasks'));
}
