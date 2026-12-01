import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';

/// The notes, their saving, drafts and files: the phone's copy of the web's engine (design/mockups/comp-notes.js).
///
/// "Always saved" is the point. There's no Save button. Every keystroke is kept on the phone first (drafts, in the
/// phone's own storage). A pause of 800 ms saves to the server. A draft goes away only once the server has confirmed
/// that exact text. A failed save tries again every 5 seconds. A draft found on the next start is checked against the
/// server, then saved. A teammate's save in the meantime is never overwritten: the person chooses Keep mine or Use theirs.

const _pauseMs = 800;
const _retryMs = 5000;
const maxFileBytes = 25 * 1024 * 1024;
const _draftsKey = 'note-drafts';

/// The screens a note can be about (notes.SCREENS on the server), as the side menu names them.
const screenNames = {
  'today': 'Today', 'channels': 'Channels', 'conversions': 'Conversions', 'content': 'Content', 'overview': 'Overview', 'pages': 'Pages',
  'keywords': 'Keywords', 'competitors': 'Competitors', 'ai': 'AI search', 'ads': 'Google Ads', 'tasks': 'Tasks', 'backlinks': 'Backlinks',
  'resources': 'Resources', 'health': 'Site health', 'settings': 'Settings',
};

String screenName(String? id) => tr(screenNames[id] ?? id ?? 'A screen');

/// What a note is about. The same fields the server keeps.
class NoteWhere {
  const NoteWhere(this.scope, {this.siteId, this.competitorId, this.competitor, this.pageUrl, this.screen, this.keyword, this.day, this.domain, this.taskId, this.task});
  final String scope;
  final int? siteId, competitorId, taskId;
  final String? competitor, pageUrl, screen, keyword, day, domain, task;

  NoteWhere copyWith({int? siteId, bool clearSite = false}) => NoteWhere(scope,
      siteId: clearSite ? null : (siteId ?? this.siteId), competitorId: competitorId, competitor: competitor, pageUrl: pageUrl, screen: screen,
      keyword: keyword, day: day, domain: domain, taskId: taskId, task: task);

  /// Why it can't be saved yet ("" when it can).
  String get needs {
    bool blank(String? s) => s == null || s.trim().isEmpty;
    if (scope == 'page' && blank(pageUrl)) return 'Enter the page address to save. Kept on this computer.';
    if (scope == 'competitor' && competitorId == null) return 'Choose a competitor to save. Kept on this computer.';
    if (scope == 'keyword' && blank(keyword)) return 'Enter the keyword to save. Kept on this computer.';
    if ((scope == 'date' && blank(day)) || (scope == 'domain' && blank(domain)) || (scope == 'section' && blank(pageUrl)) || (scope == 'task' && taskId == null)) {
      return 'Choose a subject to save. Kept on this computer.';
    }
    if (scope == 'screen' && blank(screen)) return 'Choose a subject to save. Kept on this computer.';
    return '';
  }

  Map<String, Object?> createBody(String body) => {
        'scope': scope,
        'body': body,
        'site_id': siteId,
        'competitor_id': competitorId,
        'page_url': (scope == 'page' || scope == 'section') ? _withScheme(pageUrl) : null,
        'screen': scope == 'screen' ? screen : null,
        if (scope == 'keyword') 'keyword': keyword,
        if (scope == 'date') 'day': day,
        if (scope == 'domain') 'domain': domain,
        if (scope == 'task') 'task_id': taskId,
      };

  Map<String, Object?> toJson() => {
        'scope': scope, 'siteId': siteId, 'competitorId': competitorId, 'competitor': competitor, 'pageUrl': pageUrl, 'screen': screen,
        'keyword': keyword, 'day': day, 'domain': domain, 'taskId': taskId, 'task': task,
      };

  static NoteWhere fromJson(Map<String, Object?> j) => NoteWhere('${j['scope'] ?? 'all'}',
      siteId: j['siteId'] as int?, competitorId: j['competitorId'] as int?, competitor: j['competitor'] as String?, pageUrl: j['pageUrl'] as String?,
      screen: j['screen'] as String?, keyword: j['keyword'] as String?, day: j['day'] as String?, domain: j['domain'] as String?,
      taskId: j['taskId'] as int?, task: j['task'] as String?);

  static NoteWhere fromServer(Map<String, Object?> n) => NoteWhere('${n['scope'] ?? 'all'}',
      siteId: n['site_id'] as int?, competitorId: n['competitor_id'] as int?, competitor: n['competitor'] as String?, pageUrl: n['page_url'] as String?,
      screen: n['screen'] as String?, keyword: n['keyword'] as String?, day: n['day'] as String?, domain: n['domain'] as String?,
      taskId: n['task_id'] as int?, task: n['task'] as String?);
}

String? _withScheme(String? url) {
  final t = (url ?? '').trim();
  if (t.isEmpty) return null;
  return t.contains('://') ? t : 'https://$t';
}

enum NoteStatus { idle, saving, saved, failed, refused, waiting, emptied, clash }

class NoteFile {
  NoteFile(this.id, this.name, this.size, this.isImage);
  final int id;
  final String name;
  final int size;
  final bool isImage;
  bool removed = false;
  static NoteFile from(Map<String, Object?> f) => NoteFile(f['id'] as int, '${f['name'] ?? 'file'}', (f['size'] as num?)?.toInt() ?? 0, f['is_image'] == true);
}

/// One note, saved or still being written. Mutable: the store changes it and tells the screens.
class NoteEntry {
  NoteEntry(this.uid, this.where, {this.id, this.text = '', this.saved = ''});
  final String uid;
  NoteWhere where;
  int? id;
  String text, saved;
  String? updatedAt, createdAt, createdBy, updatedBy;

  /// The version this person started editing from: a teammate's save since then answers 409.
  String? base;
  String? sent;
  int sortAt = DateTime.now().millisecondsSinceEpoch;
  NoteStatus status = NoteStatus.idle;
  String message = '';
  Map<String, Object?>? clash;
  DateTime? savedAt;
  Timer? timer;
  bool busy = false, again = false, removed = false, leftover = false, needsRestore = false, forceMine = false;

  /// Still in the "Write a note" sheet: not in the list until it's left.
  bool composer = false;
  List<NoteFile> files = [];
  final List<String> uploading = [];
  Future<void>? inflight;

  bool get dirty => text != saved;
  bool get holdsFiles => uploading.isNotEmpty || files.any((f) => !f.removed);
  bool get blank => text.trim().isEmpty;
}

/// The kinds the Notes screen filters by: fewer, wider ones than the scopes.
const noteKinds = [
  ('page', 'Pages'), ('keyword', 'Keywords'), ('competitor', 'Competitors'), ('domain', 'Linking websites'),
  ('task', 'Tasks'), ('date', 'Days'), ('screen', 'Screens'), ('site', 'Websites'),
];

String kindOf(NoteEntry e) => e.where.scope == 'section' ? 'page' : (e.where.scope == 'all' ? 'competitor' : e.where.scope);

/// Shows a message at the bottom from the store (Undo, failures): the screens hand it their messenger.
typedef Say = void Function(String message, {String? action, VoidCallback? onAction});

class NotesStore extends Notifier<int> {
  final Map<String, NoteEntry> _entries = {};
  int _uid = 0;
  Timer? _retry;
  bool _draftsRead = false;

  /// The latest messenger of a notes screen on view.
  Say? say;

  bool loading = false;
  Object? loadError;
  DateTime? loadedAt;
  final Map<int, DateTime> _taskLoaded = {};

  @override
  int build() {
    ref.onDispose(() => _retry?.cancel());
    // Someone else signed in on this phone: their notes are another list.
    ref.listen(bootProvider.select((b) => b?.user.raw['id']), (before, now) {
      if (before == now) return;
      _entries.clear();
      _taskLoaded.clear();
      loadedAt = null;
      loadError = null;
    });
    return 0;
  }

  void _changed() => state = state + 1;

  Iterable<NoteEntry> get entries => _entries.values;

  NoteEntry? byId(int id) {
    for (final e in _entries.values) {
      if (e.id == id) return e;
    }
    return null;
  }

  NoteEntry _newEntry(NoteWhere where, {int? id, String text = '', String saved = ''}) {
    final e = NoteEntry('n${++_uid}', where, id: id, text: text, saved: saved);
    _entries[e.uid] = e;
    return e;
  }

  /// The notes in the list: not deleted, not in the writing sheet, not an empty unsaved one.
  List<NoteEntry> listed({bool Function(NoteEntry e)? where}) {
    final out = _entries.values.where((e) => !e.removed && !e.composer && !(e.blank && e.id == null && !e.holdsFiles) && (where == null || where(e))).toList();
    out.sort((a, b) {
      final c = b.sortAt.compareTo(a.sortAt);
      return c != 0 ? c : (b.id ?? 0).compareTo(a.id ?? 0);
    });
    return out;
  }

  // ---- loading ---------------------------------------------------------------------------------

  /// Every note of every site, newest first (GET notes). Asked again each time the screen opens after 20 s.
  Future<void> loadEvery({bool force = false}) async {
    _readDrafts();
    if (loading) return;
    if (!force && loadedAt != null && DateTime.now().difference(loadedAt!) < const Duration(seconds: 20)) return;
    loading = true;
    _changed();
    try {
      final Object? answer = await Api.instance.get('notes');
      _ingest((answer as Map)['notes'] as List? ?? const [], (_) => true);
      loadError = null;
      loadedAt = DateTime.now();
    } catch (e) {
      loadError = e;
    }
    loading = false;
    _changed();
    _reconcileLeftovers();
  }

  /// A task's notes (GET notes?task_id=).
  Future<void> loadTask(int taskId, {bool force = false}) async {
    _readDrafts();
    final at = _taskLoaded[taskId];
    if (!force && at != null && DateTime.now().difference(at) < const Duration(seconds: 20)) return;
    _taskLoaded[taskId] = DateTime.now();
    try {
      final Object? answer = await Api.instance.get('notes', query: {'task_id': taskId});
      _ingest((answer as Map)['notes'] as List? ?? const [], (e) => e.where.taskId == taskId);
    } catch (_) {
      _taskLoaded.remove(taskId);
      rethrow;
    } finally {
      _changed();
    }
  }

  /// What the server said. A note with unsaved words keeps them: the server's copy only replaces clean text.
  void _ingest(List<Object?> notes, bool Function(NoteEntry e) inScope) {
    final seen = <NoteEntry>{};
    for (final raw in notes) {
      final n = (raw as Map).cast<String, Object?>();
      final id = n['id'] as int;
      final body = '${n['body'] ?? ''}';
      var e = byId(id);
      if (e == null) {
        // A draft whose first save reached the server, though the answer never came back.
        for (final x in _entries.values) {
          if (x.id == null && x.leftover && x.where.scope == n['scope'] && (body == x.text || (x.sent != null && body == x.sent))) {
            e = x;
            e.id = id;
            e.leftover = false;
            e.saved = body;
            e.status = e.dirty ? NoteStatus.saving : NoteStatus.idle;
            break;
          }
        }
      }
      var take = true;
      if (e == null) {
        e = _newEntry(NoteWhere.fromServer(n), id: id, text: body, saved: body);
      } else if (e.leftover && e.id != null) {
        // A draft of a known note, from last time: the newer words win; older ones give way to the server's.
        e.leftover = false;
        final newer = e.base == n['updated_at'] || e.sortAt > _stamp(n['updated_at'] as String?);
        e.saved = body;
        if (!newer) e.text = body;
        e.status = e.dirty ? NoteStatus.saving : NoteStatus.saved;
        if (!e.dirty) e.savedAt = DateTime.now();
      } else {
        final older = e.updatedAt != null && _stamp(n['updated_at'] as String?) < _stamp(e.updatedAt);
        take = !older && !e.dirty && !e.leftover && e.status != NoteStatus.clash;
        if (take) {
          e.text = body;
          e.saved = body;
        }
      }
      e.where = NoteWhere.fromServer(n);
      e.createdAt = n['created_at'] as String?;
      e.createdBy = n['created_by'] as String?;
      if (take) {
        e.updatedAt = n['updated_at'] as String?;
        e.updatedBy = n['updated_by'] as String?;
      }
      e.files = [for (final f in (n['files'] as List? ?? const [])) NoteFile.from((f as Map).cast<String, Object?>())];
      if (!e.composer) e.sortAt = _stamp(n['updated_at'] as String?);
      seen.add(e);
    }
    // Gone from the server, and nothing unsaved in it: it goes from here too.
    _entries.removeWhere((_, e) => e.id != null && !seen.contains(e) && inScope(e) && !e.dirty && !e.removed && !e.busy && !e.composer);
    _writeDrafts();
  }

  static int _stamp(String? iso) => iso == null ? 0 : (DateTime.tryParse(iso)?.millisecondsSinceEpoch ?? 0);

  // ---- drafts on this phone --------------------------------------------------------------------

  void _writeDrafts() {
    final list = [
      for (final e in _entries.values)
        if (!e.removed && e.dirty && !e.blank) {...e.where.toJson(), 'id': e.id, 'text': e.text, 'base': e.base, 'sent': e.sent, 'at': e.sortAt},
    ];
    final prefs = ref.read(prefsProvider);
    list.isEmpty ? prefs.remove(_draftsKey) : prefs.setString(_draftsKey, jsonEncode(list));
  }

  /// A draft left from last time comes back as a note in the list, and is checked against the server before it's saved.
  void _readDrafts() {
    if (_draftsRead) return;
    _draftsRead = true;
    List<Object?> list;
    try {
      list = jsonDecode(ref.read(prefsProvider).getString(_draftsKey) ?? '[]') as List;
    } catch (_) {
      list = const [];
    }
    for (final raw in list) {
      final d = (raw as Map).cast<String, Object?>();
      final text = '${d['text'] ?? ''}';
      if (text.trim().isEmpty) continue;
      final e = _newEntry(NoteWhere.fromJson(d), id: d['id'] as int?, text: text);
      e.base = d['base'] as String?;
      e.sent = d['sent'] as String?;
      e.sortAt = (d['at'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch;
      e.status = NoteStatus.saving;
      e.leftover = true;
    }
  }

  /// After a list has loaded: did the saves that may have been cut off land? Decide with the server's copy, so a note
  /// isn't written twice, then save what's still new.
  void _reconcileLeftovers() {
    for (final e in _entries.values.toList()) {
      if (e.busy || e.removed) continue;
      if (e.leftover) {
        e.leftover = false;
        if (e.id != null) {
          // Not in the full list: deleted elsewhere since. The words still get a home, as a new note.
          e.id = null;
          e.saved = '';
          e.base = null;
        }
      }
      if (e.id == null && e.where.needs.isNotEmpty && !e.blank) {
        e.status = NoteStatus.waiting;
        e.message = e.where.needs;
        continue;
      }
      if (e.dirty && e.status != NoteStatus.clash && e.timer == null && !e.composer) save(e);
    }
    _changed();
  }

  // ---- saving ----------------------------------------------------------------------------------

  /// The person typed in a note's field.
  void typed(NoteEntry e, String value) {
    e.text = value;
    if (e.base == null && e.updatedAt != null) e.base = e.updatedAt;
    _writeDrafts();
    e.timer?.cancel();
    e.status = !e.dirty
        ? (e.savedAt != null ? NoteStatus.saved : NoteStatus.idle)
        : (e.blank && !e.holdsFiles ? (e.id != null ? NoteStatus.emptied : NoteStatus.idle) : NoteStatus.saving);
    if (e.dirty) e.timer = Timer(const Duration(milliseconds: _pauseMs), () => save(e));
    _changed();
  }

  /// Leaving the field saves at once, without waiting for the pause.
  void flush(NoteEntry e) {
    if (e.timer != null) save(e);
  }

  void save(NoteEntry e) {
    if (e.status == NoteStatus.clash) return; // waits for Keep mine or Use theirs
    e.timer?.cancel();
    e.timer = null;
    if (e.removed) return;
    if (e.needsRestore) {
      e.inflight = _restore(e);
      return;
    }
    if (!e.dirty) {
      if (e.status == NoteStatus.saving || e.status == NoteStatus.failed) {
        e.status = e.savedAt != null ? NoteStatus.saved : NoteStatus.idle;
        _changed();
      }
      return;
    }
    if (e.blank && !e.holdsFiles) {
      e.status = e.id != null ? NoteStatus.emptied : NoteStatus.idle;
      _changed();
      return;
    }
    if (e.id == null && e.where.needs.isNotEmpty) {
      e.status = NoteStatus.waiting;
      e.message = e.where.needs;
      _changed();
      return;
    }
    if (e.busy) {
      e.again = true;
      return;
    }
    e.inflight = _write(e);
  }

  static bool _tryAgainLater(ApiError err) =>
      err.status == 0 || err.status == 401 || err.status == 403 || err.status == 408 || err.status == 429 || err.status >= 500;

  Future<void> _write(NoteEntry e) async {
    e.busy = true;
    e.again = false;
    final sending = e.text, isNew = e.id == null;
    final expected = e.forceMine ? null : (e.base ?? e.updatedAt);
    e.status = NoteStatus.saving;
    _changed();
    if (isNew) {
      e.sent = sending;
      _writeDrafts();
    }
    try {
      final answer = isNew
          ? await Api.instance.post('notes', e.where.createBody(sending))
          : await Api.instance.patch('notes/${e.id}', {'body': sending, 'expected_updated_at': ?expected});
      final note = (answer as Map).cast<String, Object?>();
      e.id = note['id'] as int;
      e.saved = sending;
      e.sent = null;
      e.updatedAt = note['updated_at'] as String?;
      e.createdAt = note['created_at'] as String?;
      e.createdBy = note['created_by'] as String?;
      e.updatedBy = note['updated_by'] as String?;
      e.where = NoteWhere.fromServer(note);
      e.savedAt = DateTime.now();
      e.base = null;
      e.leftover = false;
      e.forceMine = false;
      e.clash = null;
      if (!e.dirty) e.status = NoteStatus.saved;
      _writeDrafts();
    } on ApiError catch (err) {
      if (err.status == 404 && !isNew) {
        // Deleted by someone else while this person typed: say so, and keep the words as a new note.
        e.id = null;
        e.saved = '';
        e.again = true;
        e.base = null;
        e.updatedAt = null;
        say?.call(tr('Someone deleted this note. Your text is saved as a new note.'));
      } else if (err.status == 409) {
        // A teammate saved this note since this person started: they choose. The 409 carries their copy.
        e.clash = await _theirCopy(e);
        e.status = NoteStatus.clash;
      } else if (!_tryAgainLater(err)) {
        e.status = NoteStatus.refused;
        e.message = err.message;
      } else {
        e.status = NoteStatus.failed;
        if (isNew) e.leftover = true; // it may have arrived: checked before it goes again
        _startRetry();
      }
    }
    e.busy = false;
    _changed();
    if (e.removed || e.status == NoteStatus.refused || e.status == NoteStatus.failed || e.status == NoteStatus.clash) return;
    if (e.dirty && (e.again || e.timer == null)) save(e);
  }

  /// The note as it is on the server now (the 409's own copy isn't handed through ApiError, so it's asked for).
  Future<Map<String, Object?>> _theirCopy(NoteEntry e) async {
    try {
      final Object? all = await Api.instance.get('notes');
      for (final n in (all as Map)['notes'] as List? ?? const []) {
        if ((n as Map)['id'] == e.id) return n.cast<String, Object?>();
      }
    } catch (_) {/* shown without their text */}
    return {'body': '', 'updated_at': null};
  }

  void keepMine(NoteEntry e) {
    e.forceMine = true;
    e.status = NoteStatus.saving;
    e.clash = null;
    _changed();
    save(e);
  }

  /// Their text replaces this person's. Returns it, so the field can show it.
  void useTheirs(NoteEntry e) {
    final c = e.clash ?? const {};
    e.text = '${c['body'] ?? ''}';
    e.saved = e.text;
    e.updatedAt = c['updated_at'] as String? ?? e.updatedAt;
    e.updatedBy = c['updated_by'] as String? ?? e.updatedBy;
    e.base = null;
    e.clash = null;
    e.status = NoteStatus.saved;
    e.savedAt = DateTime.now();
    _writeDrafts();
    _changed();
  }

  void _startRetry() {
    _retry ??= Timer.periodic(const Duration(milliseconds: _retryMs), (_) {
      final waiting = _entries.values.where((e) => e.status == NoteStatus.failed && !e.removed && !e.busy).toList();
      if (waiting.isEmpty) {
        _retry?.cancel();
        _retry = null;
        return;
      }
      for (final e in waiting) {
        if (e.leftover && e.id == null) {
          _checkThenSave(e);
        } else {
          save(e);
        }
      }
    });
  }

  /// A first save that may have landed: look in the server's list before sending it again.
  Future<void> _checkThenSave(NoteEntry e) async {
    e.busy = true;
    try {
      final Object? answer = await Api.instance.get('notes');
      e.busy = false;
      _ingest((answer as Map)['notes'] as List? ?? const [], (_) => true);
      if (e.leftover) {
        e.leftover = false;
        save(e);
      } else if (e.dirty) {
        save(e);
      } else {
        e.status = NoteStatus.saved;
        e.savedAt = DateTime.now();
      }
    } catch (_) {
      e.busy = false;
    }
    _changed();
  }

  Future<void> _restore(NoteEntry e) async {
    e.busy = true;
    try {
      await Api.instance.post('notes/${e.id}/restore');
      e.needsRestore = false;
    } catch (_) {
      e.status = NoteStatus.failed;
      _startRetry();
    }
    e.busy = false;
    _changed();
    if (!e.needsRestore && !e.removed) {
      if (e.dirty) {
        save(e);
      } else if (e.status == NoteStatus.failed) {
        e.status = NoteStatus.saved;
        e.savedAt = DateTime.now();
        _changed();
      }
    }
  }

  // ---- writing a new note ------------------------------------------------------------------------

  /// The "Write a note" sheet's note: kept out of the list until the sheet closes.
  NoteEntry startComposer(NoteWhere where) {
    // Not in any list yet, so no screen needs telling (and this runs while the sheet is being built).
    return _newEntry(where)..composer = true;
  }

  /// The sheet's subject changed before anything was saved.
  void retarget(NoteEntry e, NoteWhere where) {
    if (e.id != null) return;
    e.where = where;
    if (e.status == NoteStatus.waiting) e.status = NoteStatus.idle;
    _writeDrafts();
    if (e.dirty) save(e);
    _changed();
  }

  /// The person has left the sheet. An empty note isn't kept. A written one moves into the list.
  void settle(NoteEntry e) {
    if (e.removed) return;
    flush(e);
    if (e.blank && !e.holdsFiles) {
      if (e.id != null) {
        remove(e, emptied: true);
      } else {
        _entries.remove(e.uid);
        _writeDrafts();
      }
      _changed();
      return;
    }
    e.composer = false;
    e.sortAt = DateTime.now().millisecondsSinceEpoch;
    _changed();
  }

  // ---- deleting, with Undo -------------------------------------------------------------------------

  void remove(NoteEntry e, {bool emptied = false}) {
    e.timer?.cancel();
    e.timer = null;
    if (emptied) {
      e.text = e.saved;
      e.status = NoteStatus.saved;
    }
    e.composer = false;
    e.removed = true;
    _writeDrafts();
    _changed();
    Future<void> done = Future.value();
    if (e.id != null || e.busy) {
      done = (e.inflight ?? Future.value()).catchError((_) {}).then((_) async {
        if (e.id == null) return;
        try {
          await Api.instance.delete('notes/${e.id}');
        } on ApiError catch (err) {
          if (err.status == 404) return;
          e.removed = false;
          _writeDrafts();
          _changed();
          say?.call(tr("Couldn't delete this note. Try again."));
        }
      });
    }
    say?.call(tr(emptied ? 'Empty note removed' : 'Note deleted'), action: tr('Undo'), onAction: () {
      e.removed = false;
      e.sortAt = e.sortAt > _stamp(e.updatedAt) ? e.sortAt : _stamp(e.updatedAt);
      _writeDrafts();
      _changed();
      done.then((_) {
        if (e.id != null) {
          e.needsRestore = true;
          save(e);
        } else if (e.dirty) {
          save(e);
        }
      });
      say?.call(tr('Restored'));
    });
  }

  // ---- images and files ----------------------------------------------------------------------------

  /// A file needs a note to belong to, so a note that has only just been started is saved first.
  Future<void> addFiles(NoteEntry e, List<PickedFile> picked) async {
    if (picked.isEmpty || e.removed) return;
    if (e.id == null && e.where.needs.isNotEmpty) {
      e.status = NoteStatus.waiting;
      e.message = e.where.needs;
      _changed();
      return;
    }
    final fits = <PickedFile>[];
    for (final f in picked) {
      if (f.bytes.length <= maxFileBytes) {
        fits.add(f);
      } else {
        say?.call(trf('{name} is over 25 MB.', {'name': f.name}));
      }
    }
    if (fits.isEmpty) return;
    e.uploading.addAll(fits.map((f) => f.name));
    e.timer?.cancel();
    e.timer = null;
    _changed();
    if (e.inflight != null) await e.inflight!.catchError((_) {});
    if (e.id == null) {
      e.inflight = _write(e);
      await e.inflight;
    }
    for (final f in fits) {
      try {
        if (e.id == null) throw ApiError(tr('Note not saved.'));
        final Object? answer = await Api.instance.upload('notes/${e.id}/files', FormData.fromMap({'file': f.part}));
        final note = (answer as Map).cast<String, Object?>();
        e.files = [for (final x in (note['files'] as List? ?? const [])) NoteFile.from((x as Map).cast<String, Object?>())];
        if (note['updated_at'] != null) e.updatedAt = note['updated_at'] as String;
        if (!e.dirty) e.status = NoteStatus.saved;
        e.savedAt = DateTime.now();
      } on ApiError catch (err) {
        say?.call(trf("Couldn't add {name}: {why}", {'name': f.name, 'why': tr(err.message)}));
      }
      e.uploading.remove(f.name);
      _changed();
    }
    if (e.dirty) save(e);
  }

  /// A note that's nothing but this one file goes as a whole, with the same Undo as any other note.
  Future<void> removeFile(NoteEntry e, NoteFile file) async {
    if (e.blank && e.files.where((f) => !f.removed).length == 1 && e.uploading.isEmpty) {
      remove(e);
      return;
    }
    file.removed = true;
    _changed();
    try {
      await Api.instance.delete('note-files/${file.id}');
    } on ApiError catch (err) {
      file.removed = false;
      _changed();
      if (err.status != 404) say?.call(tr("Couldn't delete this file. Try again."));
      return;
    }
    say?.call(tr('File deleted'), action: tr('Undo'), onAction: () async {
      try {
        final Object? answer = await Api.instance.post('note-files/${file.id}/restore');
        final note = (answer as Map).cast<String, Object?>();
        e.files = [for (final x in (note['files'] as List? ?? const [])) NoteFile.from((x as Map).cast<String, Object?>())];
        _changed();
      } catch (_) {
        say?.call(tr("Couldn't restore the file."));
      }
    });
  }
}

final notesStoreProvider = NotifierProvider<NotesStore, int>(NotesStore.new);
