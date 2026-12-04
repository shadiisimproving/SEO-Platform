import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/sheets.dart';
import 'note_row.dart';
import 'notes_store.dart';

/// "Write a note" (the web's Notes panel, design/mockups/notes-anywhere.js + comp-notes.js): what the note is about,
/// the site first, or any page, folder, keyword, day, linking website, task or competitor, picked from a list or typed.
/// The note saves by itself as it's written, and joins the list when the sheet closes.
///
/// [fixed] skips the choice: a task's notes are about that task.
Future<void> openWriteNote(BuildContext context, WidgetRef ref, {NoteWhere? fixed, String? fixedLabel}) async {
  final holder = _Holder();
  final store = ref.read(notesStoreProvider.notifier);
  await openSheet<void>(context, title: tr('Write a note'), tall: true, builder: (ctx) => _WriteNote(holder: holder, fixed: fixed, fixedLabel: fixedLabel));
  for (final e in holder.made) {
    store.settle(e);
  }
}

class _Holder {
  final List<NoteEntry> made = [];
}

class _Choice {
  _Choice(this.id, this.label, this.icon, this.where, {this.pick});
  final String id, label;
  final IconData icon;
  NoteWhere where;
  final String? pick; // page | section | keyword | date | domain | task | competitor
  String typed = '';
  String unknown = '';
  bool ready = false;
}

class _Pick {
  const _Pick(this.label, this.hint, this.empty, {this.mono = false, this.tip});
  final String label, hint, empty;
  final bool mono;
  final String? tip;
}

const _picks = {
  'page': _Pick('Page address', 'Search or type an address', 'Choose a page, then write.', mono: true),
  'section': _Pick('Address starts with', '/blog/ or example.com/services/', 'Choose a folder, then write.', mono: true,
      tip: 'Or type how the addresses start. The note shows on every page in that folder.'),
  'keyword': _Pick('Keyword', 'Search or type a keyword', 'Choose a keyword, then write.'),
  'date': _Pick('Day', '', 'Choose a day, then write what happened.', tip: 'The note shows on the Overview chart.'),
  'domain': _Pick('Linking website', 'Search or type a website', 'Choose a site, then write: price, contact, answer.', mono: true),
  'task': _Pick('Task', 'Search tasks', 'Choose a task, then write.'),
  'competitor': _Pick('Competitor', 'Search competitors', 'Choose a competitor, then write.', mono: true),
};

class _WriteNote extends ConsumerStatefulWidget {
  const _WriteNote({required this.holder, this.fixed, this.fixedLabel});
  final _Holder holder;
  final NoteWhere? fixed;
  final String? fixedLabel;
  @override
  ConsumerState<_WriteNote> createState() => _WriteNoteState();
}

class _WriteNoteState extends ConsumerState<_WriteNote> {
  late final List<_Choice> _choices = _makeChoices();
  int _at = 0;
  NoteEntry? _entry;
  final _text = TextEditingController();
  final _pickField = TextEditingController();
  Map<String, Object?>? _options; // notes/options + competitors, for the site
  bool _optionsAsked = false;

  List<_Choice> _makeChoices() {
    if (widget.fixed != null) return [_Choice('fixed', widget.fixedLabel ?? '', LucideIcons.squareCheck, widget.fixed!)..ready = true];
    final access = ref.read(accessProvider);
    final boot = ref.read(bootProvider);
    final site = ref.read(siteProvider);
    final host = ref.read(siteHostProvider);
    final partial = access.limited && !access.everySite();
    final list = <_Choice>[];
    if (partial && host == null) {
      for (final s in [...?boot?.sites]) {
        list.add(_Choice('site-${s.id}', s.host, LucideIcons.globe, NoteWhere('site', siteId: s.id))..ready = true);
      }
    } else {
      list.add(_Choice('site', host ?? tr('All my sites'), LucideIcons.globe, NoteWhere('site', siteId: site))..ready = true);
      if (host != null && !partial) list.add(_Choice('everywhere', tr('All my sites'), LucideIcons.layers, const NoteWhere('site'))..ready = true);
    }
    list.addAll([
      _Choice('pick-page', tr('A page'), LucideIcons.fileText, NoteWhere('page', siteId: site), pick: 'page'),
      _Choice('pick-section', tr('A folder'), LucideIcons.folderOpen, NoteWhere('section', siteId: site), pick: 'section'),
      _Choice('pick-keyword', tr('A keyword'), LucideIcons.keyRound, NoteWhere('keyword', siteId: site), pick: 'keyword'),
      _Choice('pick-date', tr('A date'), LucideIcons.calendarDays, NoteWhere('date', siteId: site), pick: 'date'),
      _Choice('pick-domain', tr('A linking website'), LucideIcons.link2, NoteWhere('domain', siteId: site), pick: 'domain'),
      _Choice('pick-task', tr('A task'), LucideIcons.squareCheck, NoteWhere('task', siteId: site), pick: 'task'),
      _Choice('pick-competitor', tr('A competitor'), LucideIcons.crosshair, NoteWhere('competitor', siteId: site), pick: 'competitor'),
    ]);
    return list;
  }

  _Choice get _choice => _choices[_at];

  late final NotesStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(notesStoreProvider.notifier);
    if (_choice.ready) _startEntry();
  }

  @override
  void dispose() {
    final e = _entry;
    if (e != null) _store.flush(e);
    _text.dispose();
    _pickField.dispose();
    super.dispose();
  }

  /// A fresh note for the chosen subject. One already written stays (it joins the list when the sheet closes).
  void _startEntry() {
    final store = ref.read(notesStoreProvider.notifier);
    final e = _entry;
    if (e != null && e.id == null && e.blank && !e.holdsFiles) {
      store.retarget(e, _choice.where);
      return;
    }
    if (e != null) store.flush(e);
    _entry = store.startComposer(_choice.where);
    widget.holder.made.add(_entry!);
    _text.text = '';
  }

  void _choose(int i) {
    if (i == _at) return;
    setState(() {
      _at = i;
      _pickField.text = _choice.typed;
      if (_choice.ready) _startEntry();
    });
  }

  Future<Map<String, Object?>> _loadOptions() async {
    if (_options != null) return _options!;
    final site = ref.read(siteProvider);
    final found = <String, Object?>{'pages': [], 'sections': [], 'keywords': [], 'domains': [], 'tasks': [], 'competitors': []};
    try {
      final Object? o = await ref.read(apiGet(Req('notes/options', {'site_id': ?site})).future);
      found.addAll(o.map);
    } catch (_) {/* typing still works */}
    final ids = site != null ? [site] : [for (final s in [...?ref.read(bootProvider)?.sites]) s.id];
    final rivals = <int, Map<String, Object?>>{};
    for (final id in ids) {
      try {
        final Object? a = await ref.read(apiGet(Req('competitors', {'site_id': id})).future);
        for (final Object? c in a.map['competitors'].list) {
          final m = c.map;
          rivals.putIfAbsent(m['id'] as int, () => {'id': m['id'], 'host': '${m['host']}', 'display': '${m['display'] ?? m['host']}'});
        }
      } catch (_) {}
    }
    found['competitors'] = rivals.values.toList()..sort((a, b) => '${a['host']}'.compareTo('${b['host']}'));
    _options = found;
    if (mounted) setState(() {});
    return found;
  }

  /// A health task is named by its check alone, so two sites can share a title: those are told apart by their site.
  String _taskValue(Map<String, Object?> x, List<Object?> all) {
    final same = all.any((y) => y != x && '${y.map['title']}'.trim().toLowerCase() == '${x['title']}'.trim().toLowerCase() && (y.map['site_host'] ?? '') != (x['site_host'] ?? ''));
    return same ? '${x['title']} · ${x['site_host'] ?? tr('All sites')}' : '${x['title']}';
  }

  /// Suggestions for what's typed: [value, quiet label].
  List<(String, String)> _suggestions() {
    final o = _options;
    if (o == null) return const [];
    final p = _choice.pick;
    final List<(String, String)> all = switch (p) {
      'page' => [for (final x in o['pages'].list) ('${x.map['url']}', x.map['title'].str ?? '')],
      'section' => [for (final x in o['sections'].list) ('${x.map['url']}', '${Fmt.n(x.map['pages'].number)} ${tr(x.map['pages'] == 1 ? 'page' : 'pages')}')],
      'keyword' => [for (final x in o['keywords'] as List) ('$x', '')],
      'domain' => [for (final x in o['domains'] as List) ('$x', '')],
      'task' => [for (final x in o['tasks'] as List) (_taskValue((x as Map).cast<String, Object?>(), o['tasks'] as List), x['status'] == 'done' ? doneWord() : '')],
      'competitor' => [for (final x in o['competitors'].list) ('${x.map['host']}', x.map['display'] != x.map['host'] ? '${x.map['display']}' : '')],
      _ => const [],
    };
    final typed = _pickField.text.trim().toLowerCase();
    return all.where((s) => typed.isEmpty || s.$1.toLowerCase().contains(typed) || s.$2.toLowerCase().contains(typed)).take(8).toList();
  }

  static String _cleanDomain(String text) {
    var d = text.trim().toLowerCase().replaceFirst(RegExp(r'^[a-z][a-z0-9+.-]*://'), '');
    d = d.split(RegExp(r'[/?#]')).first.split(':').first.replaceFirst(RegExp(r'^www\.'), '');
    return d.endsWith('.') ? d.substring(0, d.length - 1) : d;
  }

  /// What was typed or picked, made into what the note is about.
  Future<void> _resolve(String raw) async {
    final choice = _choice;
    final value = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    final host = ref.read(siteHostProvider);
    String full(String t) {
      final s = t.startsWith('/') && host != null ? 'https://$host$t' : t;
      return s.contains('://') ? s : 'https://$s';
    }

    final w = choice.where;
    NoteWhere? where;
    var shown = value, why = '';
    if (value.isEmpty) {
      choice.ready = false;
      choice.unknown = '';
      setState(() {});
      return;
    }
    switch (choice.pick) {
      case 'page':
        shown = full(value);
        where = NoteWhere('page', siteId: w.siteId, pageUrl: shown);
      case 'section':
        var url = full(value).split(RegExp(r'[?#]')).first;
        if (!url.endsWith('/')) url += '/';
        shown = url;
        if (!RegExp(r'^https?://[^/]+/.+/$').hasMatch(url)) {
          why = "That's the whole site: add a folder like /blog/, or write on the website.";
        } else {
          where = NoteWhere('section', siteId: w.siteId, pageUrl: url);
        }
      case 'keyword':
        where = NoteWhere('keyword', siteId: w.siteId, keyword: value);
      case 'date':
        if (Day.valid(value)) {
          where = NoteWhere('date', siteId: w.siteId, day: value);
        } else {
          why = 'Pick a day.';
        }
      case 'domain':
        final d = _cleanDomain(value);
        if (RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(d)) {
          shown = d;
          where = NoteWhere('domain', siteId: w.siteId, domain: d);
        } else {
          why = 'Enter the linking website, such as example.com.';
        }
      case 'task':
        final o = await _loadOptions();
        final all = o['tasks'] as List;
        final typed = value.toLowerCase();
        Map<String, Object?>? task;
        for (final x in all) {
          final m = (x as Map).cast<String, Object?>();
          if (_taskValue(m, all).trim().toLowerCase() == typed) task = m;
        }
        if (task == null) {
          for (final x in all) {
            if ('${(x as Map)['title']}'.trim().toLowerCase() == typed) task = x.cast<String, Object?>();
          }
        }
        if (task == null) {
          why = 'No such task. Pick one from the list.';
        } else {
          shown = _taskValue(task, all);
          where = NoteWhere('task', siteId: w.siteId, taskId: task['id'] as int, task: '${task['title']}');
        }
      case 'competitor':
        final o = await _loadOptions();
        final wanted = _cleanDomain(value);
        Map? rival;
        for (final c in o['competitors'].list) {
          if ('${c.map['host']}'.toLowerCase().replaceFirst(RegExp(r'^www\.'), '') == wanted) rival = c.map;
        }
        if (rival == null) {
          why = 'No such competitor. Pick one, or add it under Competitors.';
        } else {
          shown = '${rival['host']}';
          where = NoteWhere('competitor', siteId: w.siteId, competitorId: rival['id'] as int, competitor: '${rival['host']}');
        }
    }
    if (!mounted || _choice != choice) return;
    setState(() {
      choice.typed = shown;
      if (_pickField.text != shown && where != null) _pickField.text = shown;
      choice.unknown = where == null ? why : '';
      if (where != null) {
        final changed = !choice.ready || choice.where.pageUrl != where.pageUrl || choice.where.keyword != where.keyword || choice.where.day != where.day ||
            choice.where.domain != where.domain || choice.where.taskId != where.taskId || choice.where.competitorId != where.competitorId;
        choice.where = where;
        choice.ready = true;
        if (changed) _startEntry();
      } else {
        choice.ready = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notesStoreProvider);
    final c = C.of(context);
    final choice = _choice;
    final pick = choice.pick == null ? null : _picks[choice.pick];
    if (pick != null && !_optionsAsked && choice.pick != 'date') {
      _optionsAsked = true;
      _loadOptions();
    }
    final here = [for (var i = 0; i < _choices.length; i++) if (_choices[i].pick == null && _choices[i].id != 'fixed') i];
    final picks = [for (var i = 0; i < _choices.length; i++) if (_choices[i].pick != null) i];
    Widget chip(int i) {
      final ch = _choices[i];
      final on = i == _at;
      return Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? c.ink : c.card,
          shape: StadiumBorder(side: BorderSide(color: on ? c.ink : c.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => _choose(i),
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(ch.icon, size: 15, color: on ? c.onInk : c.text2),
                const SizedBox(width: 6),
                Flexible(child: Text(ch.label, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? c.onInk : c.text))),
              ]),
            ),
          ),
        ),
      );
    }

    final e = _entry;
    final ready = choice.ready && e != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Saves by itself'), style: TextStyle(fontSize: 12.5, color: c.muted)),
      const SizedBox(height: 10),
      if (widget.fixed != null)
        Row(children: [
          Icon(LucideIcons.squareCheck, size: 15, color: c.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(widget.fixedLabel ?? tr('A task'), style: TextStyle(color: c.text2, fontWeight: FontWeight.w600))),
        ])
      else ...[
        Semantics(container: true, label: tr('What the note is about'), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final i in here) chip(i)])),
        const SizedBox(height: 10),
        Text(tr('Or about'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [for (final i in picks) chip(i)]),
      ],
      if (pick != null) ...[
        const SizedBox(height: 16),
        if (choice.pick == 'date')
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48), alignment: AlignmentDirectional.centerStart),
            icon: const Icon(LucideIcons.calendarDays, size: 16),
            label: Text(Day.valid(choice.where.day) ? Fmt.day(choice.where.day!) : tr(pick.label)),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(now.year + 1, now.month, now.day),
                  initialDate: Day.valid(choice.where.day) ? Day.parse(choice.where.day!) : now);
              if (d != null) _resolve(Day.iso(d));
            },
          )
        else ...[
          TextField(
            controller: _pickField,
            textDirection: pick.mono ? TextDirection.ltr : dirOf(_pickField.text),
            autocorrect: false,
            keyboardType: pick.mono ? TextInputType.url : TextInputType.text,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(labelText: tr(pick.label), hintText: tr(pick.hint)),
            onChanged: (_) => setState(() {}),
            onSubmitted: _resolve,
            onTapOutside: (_) {
              // Leaving the box settles what was typed; a tap on a suggestion settles it first.
              Future<void>.delayed(const Duration(milliseconds: 250), () {
                if (mounted && _choice == choice && _pickField.text.trim() != choice.typed) _resolve(_pickField.text);
              });
            },
          ),
          if (!choice.ready || _pickField.text.trim() != choice.typed)
            for (final s in _suggestions())
              ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                minTileHeight: 44,
                title: Text(pick.mono ? s.$1.replaceFirst(RegExp(r'^https?://'), '') : s.$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                    textDirection: pick.mono ? TextDirection.ltr : dirOf(s.$1), style: const TextStyle(fontSize: 13.5)),
                subtitle: s.$2.isEmpty ? null : Text(s.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                onTap: () {
                  _pickField.text = s.$1;
                  FocusScope.of(context).unfocus();
                  _resolve(s.$1);
                },
              ),
        ],
        const SizedBox(height: 8),
        if (choice.unknown.isNotEmpty)
          Row(children: [
            Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
            const SizedBox(width: 6),
            Expanded(child: Text(tr(choice.unknown), style: TextStyle(fontSize: 12.5, color: c.warn))),
          ])
        else if (!choice.ready)
          Text(tr(pick.empty) + (pick.tip == null ? '' : ' ${tr(pick.tip!)}'), style: TextStyle(fontSize: 12.5, color: c.muted)),
      ],
      if (ready) ...[
        const SizedBox(height: 14),
        TextField(
          key: ValueKey(e.uid),
          controller: _text,
          autofocus: pick == null,
          minLines: 4,
          maxLines: 12,
          keyboardType: TextInputType.multiline,
          textCapitalization: TextCapitalization.sentences,
          textDirection: dirOf(_text.text),
          decoration: InputDecoration(hintText: tr('Write the note')),
          onChanged: (v) {
            setState(() {});
            ref.read(notesStoreProvider.notifier).typed(e, v);
          },
        ),
        NoteFiles(e, canEdit: true),
        const SizedBox(height: 6),
        Row(children: [
          Expanded(child: NoteStatusLine(e, onTheirs: () => _text.text = e.text)),
          TextButton.icon(onPressed: () => attachTo(context, ref, e), icon: const Icon(LucideIcons.paperclip, size: 16), label: Text(tr('Add file'))),
        ]),
      ],
      const SizedBox(height: 14),
      FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Close'))),
    ]);
  }
}
