import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import 'note_row.dart';
import 'notes_store.dart';
import 'write_note.dart';

export 'write_note.dart' show openWriteNote;

/// Notes has no pages of its own: a note is changed in place in its list.
final List<RouteBase> notesRoutes = [];

/// Work → Notes (the web's design/mockups/notes-view.js): every note of every website in one list, newest first.
/// A search, and chips for what the notes are about, each with its count; only kinds that hold a note get a chip.
/// The words change in place and save by themselves; the line above each says what it's about, as a link where it can be.
class NotesScreen extends ConsumerStatefulWidget {
  const NotesScreen({super.key});
  @override
  ConsumerState<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends ConsumerState<NotesScreen> {
  String _kind = '';
  String _search = '';
  final _searchField = TextEditingController();
  List<NoteEntry> _shownList = const [];
  String _shownKey = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(notesStoreProvider.notifier).loadEvery());
  }

  @override
  void dispose() {
    _searchField.dispose();
    super.dispose();
  }

  /// The same list object while the same notes show in the same order, so the list doesn't start over while someone types.
  List<NoteEntry> _stable(List<NoteEntry> list) {
    final key = '$_kind|$_search|${list.map((e) => e.uid).join(',')}';
    if (key != _shownKey) {
      _shownKey = key;
      _shownList = list;
    }
    return _shownList;
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notesStoreProvider);
    lendMessenger(context, ref);
    final c = C.of(context);
    final store = ref.read(notesStoreProvider.notifier);
    final canEdit = ref.watch(accessProvider).canEdit('notes');
    final all = store.listed();
    final counts = <String, int>{};
    for (final e in all) {
      counts[kindOf(e)] = (counts[kindOf(e)] ?? 0) + 1;
    }
    final kinds = [for (final k in noteKinds) if ((counts[k.$1] ?? 0) > 0 || _kind == k.$1) k];
    if (_kind.isNotEmpty && !kinds.any((k) => k.$1 == _kind)) _kind = '';
    final needle = _search.trim().toLowerCase();
    final shown = _stable(all.where((e) {
      if (_kind.isNotEmpty && kindOf(e) != _kind) return false;
      if (needle.isEmpty) return true;
      return '${e.text} ${whereText(e)} ${e.files.map((f) => f.name).join(' ')}'.toLowerCase().contains(needle);
    }).toList());
    final filtered = _kind.isNotEmpty || needle.isNotEmpty;

    Widget body;
    if (store.loading && all.isEmpty) {
      body = const Loading(blocks: 3);
    } else if (all.isEmpty && store.loadError != null) {
      body = Failed(store.loadError!, onRetry: () => store.loadEvery(force: true));
    } else if (all.isEmpty) {
      body = Empty(tr('No notes yet'),
          detail: tr('Notes on a page, a keyword, a competitor or a day all show here.'),
          icon: LucideIcons.stickyNote,
          action: canEdit ? tr('Write a note') : null,
          onAction: () => openWriteNote(context, ref));
    } else if (shown.isEmpty) {
      body = Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), child: Text(tr('No notes match this search.'), style: TextStyle(color: c.muted, fontSize: 13)));
    } else {
      body = GrowingList<NoteEntry>(
        items: shown,
        step: 20,
        row: (context, e, _) => NoteRow(e, key: ValueKey(e.uid)),
      );
    }

    return RefreshIndicator(
      onRefresh: () => store.loadEvery(force: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(top: 12, bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('All notes'), style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    all.isEmpty ? tr('Every note, on every site') : (filtered ? '${Fmt.n(shown.length)} ${tr('of')} ${Fmt.n(all.length)}' : Fmt.n(all.length)),
                    style: TextStyle(fontSize: 12.5, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()]),
                  ),
                ]),
              ),
              if (canEdit)
                FilledButton.icon(
                  onPressed: () => openWriteNote(context, ref),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(tr('Write a note')),
                ),
            ]),
          ),
          if (all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: SearchField(hint: tr('Search notes'), controller: _searchField, onChanged: (v) => setState(() => _search = v)),
            ),
          if (kinds.length > 1 || _kind.isNotEmpty)
            Semantics(
              container: true,
              label: tr('What the notes are about'),
              child: ChipRow(
                items: [
                  ChipItem('', tr('All'), count: all.length),
                  for (final k in kinds) ChipItem(k.$1, tr(k.$2), count: counts[k.$1] ?? 0),
                ],
                selected: _kind,
                onSelect: (k) => setState(() => _kind = k),
              ),
            ),
          if (store.loadError != null && all.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
                child: Row(children: [
                  Icon(LucideIcons.triangleAlert, size: 16, color: c.warn),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tr("Notes didn't load. What you write is still kept."), style: TextStyle(color: c.warn, fontSize: 13))),
                ]),
              ),
            ),
          body,
        ],
      ),
    );
  }
}

/// A task's notes, for the task page: the notes written about this task, changed in place, and Write a note.
class NotesAbout extends ConsumerStatefulWidget {
  const NotesAbout({super.key, required this.taskId, this.siteId, this.taskTitle});
  final int taskId;
  final int? siteId;
  final String? taskTitle;
  @override
  ConsumerState<NotesAbout> createState() => _NotesAboutState();
}

class _NotesAboutState extends ConsumerState<NotesAbout> {
  Object? _error;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    try {
      await ref.read(notesStoreProvider.notifier).loadTask(widget.taskId, force: true);
      _error = null;
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _loaded = true);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notesStoreProvider);
    lendMessenger(context, ref);
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    if (!access.can('notes')) return const SizedBox.shrink();
    final canEdit = access.canEdit('notes');
    final notes = ref.read(notesStoreProvider.notifier).listed(where: (e) => e.where.scope == 'task' && e.where.taskId == widget.taskId);
    final write = canEdit
        ? TextButton.icon(
            onPressed: () => openWriteNote(context, ref,
                fixed: NoteWhere('task', taskId: widget.taskId, siteId: widget.siteId, task: widget.taskTitle), fixedLabel: widget.taskTitle ?? tr('A task')),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: Text(tr('Write a note')),
          )
        : null;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 0),
          child: Row(children: [
            Expanded(child: Text('${tr('Notes')}${notes.isEmpty ? '' : ' · ${Fmt.n(notes.length)}'}', style: Theme.of(context).textTheme.titleMedium)),
            ?write,
          ]),
        ),
        if (!_loaded)
          const Padding(padding: EdgeInsets.all(14), child: LinearProgressIndicator())
        else if (_error != null && notes.isEmpty)
          Failed(_error!, onRetry: _load)
        else if (notes.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Text(tr('No notes yet'), style: TextStyle(color: c.muted, fontSize: 13)))
        else
          for (var i = 0; i < notes.length; i++) ...[
            Divider(height: 1, color: c.line),
            NoteRow(notes[i], key: ValueKey(notes[i].uid), showWhere: false),
          ],
      ]),
    );
  }
}
