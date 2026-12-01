import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api.dart';
import '../../core/load.dart';
import '../../core/format.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'backlink_form.dart';
import 'bulk_import.dart';
import 'csv_tools.dart';
import 'gsc_import.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// The actions several Backlinks lists and pages share.

Future<void> openBacklinkForm(BuildContext context, WidgetRef ref, {required LinksData data, Backlink? edit, Backlink? copy, Prospect? prospect, String? src, String? target, String? site}) {
  return Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => BacklinkFormPage(data: data, edit: edit, copy: copy, prospect: prospect, src: src, target: target, site: site),
  ));
}

Future<void> openBulkImport(BuildContext context, WidgetRef ref, LinksData data) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => BulkImportPage(data: data)));

Future<void> openGscImport(BuildContext context, WidgetRef ref, LinksData data) => showGscImport(context, ref, data);

/// A file the app wrote (a CSV for a mediator, the template) handed to the phone: the share sheet, or a download in a browser.
Future<void> shareCsv(String name, String text) async {
  final bytes = Uint8List.fromList(utf8.encode(text));
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: name, mimeType: 'text/csv')], fileNameOverrides: [name]));
}

Future<void> shareTemplate() => shareCsv('backlinks-template.csv', '﻿$templateText');

/// The Task button of a link (mockup.js backlinkFind).
Future<void> taskForBacklink(BuildContext context, WidgetRef ref, Backlink b) {
  final from = bare(b.src);
  return showNewTask(context, ref,
      title: '${tr('Backlink')}: $from',
      siteId: b.siteId,
      about: TaskAbout(main: 'backlink', items: [
        {'kind': 'backlink', 'ref': '${b.id}', 'label': _label(b)},
      ], source: {
        'type': 'backlink', 'label': from, 'host': b.site, 'facts': [?b.target, tr(b.status)], 'link': '#backlinks/${b.id}', 'key': 'backlink|${b.id}',
      }));
}

String _label(Backlink b) {
  final s = '${b.domain}${b.target != null ? ' → ${b.target!.startsWith('http') ? pathOf(b.target) : b.target}' : ''}';
  return s.length > 300 ? s.substring(0, 300) : s;
}

/// Delete one link: asked first, can't be undone (mockup.js #bl-delete).
Future<bool> deleteBacklink(BuildContext context, WidgetRef ref, Backlink b) async {
  final ok = await confirmAction(context, title: tr('Delete this backlink?'), detail: "${b.src}\n\n${tr("Can't be undone. Its traffic and history go too.")}", confirm: tr('Delete'), danger: true);
  if (!ok) return false;
  try {
    await Api.instance.delete('backlinks/${b.id}');
  } on ApiError catch (e) {
    if (e.status != 404) {
      if (context.mounted) toast(context, tr(e.message));
      return false;
    }
  }
  await reloadLinks(ref);
  if (context.mounted) toast(context, tr('Backlink deleted'));
  return true;
}

/// Many links at once, five at a time (mockup.js removeLinks). Returns how many couldn't be removed.
Future<int> deleteMany(WidgetRef ref, List<int> ids) async {
  final left = [...ids];
  var stuck = 0;
  await Future.wait(List.generate(5, (_) async {
    while (left.isNotEmpty) {
      final id = left.removeLast();
      try {
        await Api.instance.delete('backlinks/$id');
      } on ApiError catch (e) {
        if (e.status != 404) stuck++;
      }
    }
  }));
  await reloadLinks(ref);
  return stuck;
}

/// Spam mark: it goes in the disavow file (backlinks-seo.js toggleDisavow).
Future<void> toggleDisavow(BuildContext context, WidgetRef ref, Backlink b) async {
  final on = !b.disavow;
  try {
    await Api.instance.post('backlinks/${b.id}/disavow', {'disavow': on});
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return;
  }
  await reloadLinks(ref);
  if (context.mounted) toast(context, tr(on ? 'Marked as spam' : 'Spam mark removed'));
}

/// In consideration → To do: a mediator is needed, a link type helps (links-todo.js openMove / saveMove).
Future<bool> moveToTodo(BuildContext context, WidgetRef ref, LinksData data, List<Prospect> prospects) async {
  final done = await openSheet<Map<String, Object?>>(context, title: tr('Move to To do'), builder: (ctx) => _MoveForm(names: data.mediatorNames, prospects: prospects));
  if (done == null) return false;
  await reloadLinks(ref);
  if (!context.mounted) return true;
  final n = done['saved'].list.length, skipped = done['skipped'].list.length;
  final words = '${Fmt.n(n)} ${tr(n == 1 ? 'link moved to To do' : 'links moved to To do')}${skipped > 0 ? '. ${Fmt.n(skipped)} ${tr('already logged, left in place')}' : ''}';
  toast(context, words, action: n > 0 ? tr('Undo') : null, onAction: () async {
    try {
      await Api.instance.post('backlinks/todo/move-back', {'ids': [for (final r in done['saved'].list) r.map['id']], 'details': done['details']});
    } on ApiError catch (e) {
      if (context.mounted) toast(context, tr(e.message));
    }
    await reloadLinks(ref);
  });
  return true;
}

class _MoveForm extends StatefulWidget {
  const _MoveForm({required this.names, required this.prospects});
  final List<String> names;
  final List<Prospect> prospects;
  @override
  State<_MoveForm> createState() => _MoveFormState();
}

class _MoveFormState extends State<_MoveForm> {
  final _mediator = TextEditingController();
  final _type = TextEditingController(text: 'Guest post');
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    final m = _mediator.text.trim();
    if (m.isEmpty) {
      setState(() => _error = tr('Choose a mediator.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final Object? a = await Api.instance.post('backlinks/todo/move', {'prospect_ids': [for (final p in widget.prospects) p.id], 'mediator': m, 'link_type': _type.text.trim()});
      if (mounted) Navigator.pop(context, a.map);
    } on ApiError catch (e) {
      setState(() {
        _busy = false;
        _error = tr(e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.prospects.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${Fmt.n(n)} ${tr(n == 1 ? 'link' : 'links')}', style: TextStyle(color: C.of(context).text2)),
      const SizedBox(height: 12),
      NameField(controller: _mediator, label: '${tr('Mediator')} *', names: widget.names, autofocus: true),
      const SizedBox(height: 12),
      NameField(controller: _type, label: tr('Link type'), names: [for (final t in linkTypes) tr(t)]),
      const SizedBox(height: 8),
      Text(tr("You add each article's Google Docs link in To do."), style: Theme.of(context).textTheme.bodySmall),
      FormError(_error),
      const SizedBox(height: 12),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Move'))),
    ]);
  }
}

/// A text field with suggestions from a list (the web's <datalist>): pick a known name or type a new one.
class NameField extends StatelessWidget {
  const NameField({super.key, required this.controller, required this.label, required this.names, this.autofocus = false, this.helper, this.onChanged});
  final TextEditingController controller;
  final String label;
  final List<String> names;
  final bool autofocus;
  final String? helper;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    return RawAutocomplete<String>(
      textEditingController: controller,
      focusNode: FocusNode(),
      optionsBuilder: (v) {
        final q = v.text.toLowerCase().trim();
        return names.where((n) => q.isEmpty || n.toLowerCase().contains(q)).take(8);
      },
      onSelected: (v) => onChanged?.call(v),
      fieldViewBuilder: (context, c, focus, submit) => TextField(
        controller: c,
        focusNode: focus,
        autofocus: autofocus,
        onChanged: onChanged,
        decoration: InputDecoration(labelText: label, helperText: helper, suffixIcon: names.isEmpty ? null : const Icon(LucideIcons.chevronsUpDown, size: 16)),
      ),
      optionsViewBuilder: (context, onSelected, options) {
        final c = C.of(context);
        return Align(
          alignment: Alignment.topLeft,
          child: Material(
            color: c.card,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.line2)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 240, maxWidth: 340),
              child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                for (final o in options) ListTile(dense: true, title: Text(o), onTap: () => onSelected(o)),
              ]),
            ),
          ),
        );
      },
    );
  }
}

/// A prospect leaves In consideration, with Undo putting it back (mockup.js data-prospect-remove + comp-gaps.js prospectRestored).
Future<void> removeProspects(BuildContext context, WidgetRef ref, List<Prospect> list) async {
  try {
    if (list.length == 1) {
      await Api.instance.delete('prospects/${list.first.id}');
    } else {
      await Api.instance.post('prospects/remove', {'ids': [for (final p in list) p.id]});
    }
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return;
  }
  await reloadLinks(ref);
  if (!context.mounted) return;
  final words = list.length == 1 ? '${tr('Removed from In consideration')}: ${list.first.domain}' : '${Fmt.n(list.length)} ${tr('removed')}';
  toast(context, words, action: tr('Undo'), onAction: () async {
    await restoreProspects(ref, list);
    await reloadLinks(ref);
  });
}

/// Ticked rows, one action sheet: the label of a ticked set.
String selectedWords(int n) => trf('{n} selected', {'n': n});

Widget sectionEmpty(String title, String detail, {String? action, VoidCallback? onAction, IconData icon = LucideIcons.inbox}) =>
    Panel(child: Empty(title, detail: detail, action: action, onAction: onAction, icon: icon));
