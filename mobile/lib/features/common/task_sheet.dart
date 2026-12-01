import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';

/// What a new task is about, as the server keeps it (seo/tasks/service.py): pages and keywords have their own lists;
/// other things go in about.items ({kind, ref, label}); the finding it came from goes in source.
class TaskAbout {
  const TaskAbout({this.pages = const [], this.keywords = const [], this.items = const [], this.main = '', this.source});
  final List<String> pages, keywords;
  final List<Map<String, String>> items; // {kind: ranking|backlink|domain|technical|competitor|note, ref, label}
  final String main; // page | keyword | ranking | backlink | domain | technical | competitor | note | general
  final Map<String, Object?>? source; // {type, label, host, facts, link, key}
}

/// "Task" button, everywhere: a sheet to create a task about what's on screen. Same fields as the web's quick task:
/// title, who does it, when, how urgent, a description. Returns true when one was made.
Future<bool> showNewTask(BuildContext context, WidgetRef ref, {String title = '', int? siteId, TaskAbout about = const TaskAbout(), String description = ''}) async {
  final boot = ref.read(bootProvider);
  final site = siteId ?? ref.read(siteProvider);
  final assignees = (boot?.assignees['${site ?? 'all'}'] as Map?)?.keys.map((e) => '$e').toList() ?? boot?.team ?? const <String>[];
  final made = await openSheet<bool>(context, title: tr('New task'), tall: true, builder: (ctx) => _TaskForm(
        title: title, siteId: site, about: about, description: description, assignees: assignees, me: boot?.user.name,
      ));
  if (made == true && context.mounted) toast(context, tr('Task created'));
  return made == true;
}

class _TaskForm extends StatefulWidget {
  const _TaskForm({required this.title, required this.siteId, required this.about, required this.description, required this.assignees, required this.me});
  final String title, description;
  final int? siteId;
  final TaskAbout about;
  final List<String> assignees;
  final String? me;
  @override
  State<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<_TaskForm> {
  late final _title = TextEditingController(text: widget.title);
  late final _desc = TextEditingController(text: widget.description);
  String? _owner;
  String? _due;
  String _priority = 'medium';
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      setState(() => _error = tr('Give the task a title.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final a = widget.about;
    try {
      await Api.instance.post('tasks', {
        'title': _title.text.trim(),
        if (_desc.text.trim().isNotEmpty) 'description': _desc.text.trim(),
        'status': 'todo',
        'priority': _priority,
        if (widget.siteId != null) 'site_id': widget.siteId,
        if (_owner != null) 'owner_label': _owner,
        if (_due != null) 'due': _due,
        if (a.pages.isNotEmpty) 'pages': a.pages,
        if (a.keywords.isNotEmpty) 'keywords': a.keywords,
        if (a.items.isNotEmpty || a.main.isNotEmpty) 'about': {'main': a.main, 'items': a.items},
        if (a.source != null) 'source': a.source,
      });
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final a = widget.about;
    final aboutWords = [...a.pages, ...a.keywords.map((k) => '“$k”'), ...a.items.map((i) => i['label'] ?? '')].where((s) => s.isNotEmpty).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (aboutWords.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.link, size: 15, color: c.muted),
            const SizedBox(width: 6),
            Expanded(child: Text('${tr('About')}: ${aboutWords.take(3).join(', ')}${aboutWords.length > 3 ? ' +${aboutWords.length - 3}' : ''}', style: TextStyle(color: c.text2, fontSize: 13))),
          ]),
        ),
      TextField(controller: _title, autofocus: widget.title.isEmpty, maxLength: 300, decoration: InputDecoration(labelText: tr('Title'), counterText: '')),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<String?>(
            initialValue: _owner,
            decoration: InputDecoration(labelText: tr('Assigned to')),
            items: [
              DropdownMenuItem(value: null, child: Text(tr('No one yet'))),
              for (final n in widget.assignees) DropdownMenuItem(value: n, child: Text(n == widget.me ? '$n (${tr('you')})' : n, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) => setState(() => _owner = v),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
            icon: const Icon(LucideIcons.calendar, size: 16),
            label: Text(_due == null ? tr('Due date') : Fmt.day(_due!), overflow: TextOverflow.ellipsis),
            onPressed: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime.now().subtract(const Duration(days: 1)), lastDate: DateTime.now().add(const Duration(days: 730)), initialDate: DateTime.now().add(const Duration(days: 7)));
              if (d != null) setState(() => _due = Day.iso(d));
            },
          ),
        ),
      ]),
      const SizedBox(height: 12),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'low', label: Text(tr('Low'))),
          ButtonSegment(value: 'medium', label: Text(tr('Medium'))),
          ButtonSegment(value: 'high', label: Text(tr('High'))),
        ],
        selected: {_priority},
        onSelectionChanged: (s) => setState(() => _priority = s.first),
      ),
      const SizedBox(height: 12),
      TextField(controller: _desc, minLines: 3, maxLines: 8, decoration: InputDecoration(labelText: tr('Description'), alignLabelWithHint: true)),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: c.down))),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Create task'))),
    ]);
  }
}
