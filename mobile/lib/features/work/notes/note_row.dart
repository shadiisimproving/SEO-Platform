import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'notes_store.dart';

/// Right to left when the first letter that has a direction is Arabic or Hebrew (the web's dir="auto").
TextDirection dirOf(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) || (r >= 0xFB1D && r <= 0xFDFF) || (r >= 0xFE70 && r <= 0xFEFF)) return TextDirection.rtl;
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A) || (r >= 0xC0 && r <= 0x24F) || (r >= 0x370 && r <= 0x52F) || (r >= 0x3040 && r <= 0x9FFF)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.ltr;
}

String _bareUrl(String url) => url.replaceFirst(RegExp(r'^https?://'), '').replaceFirst(RegExp(r'^www\.'), '');

String siteHostOf(WidgetRef ref, int? siteId) {
  for (final s in [...?ref.read(bootProvider)?.sites]) {
    if (s.id == siteId) return s.host;
  }
  return '';
}

String _dayName(String iso) => Day.valid(iso) ? Fmt.day(iso) : iso;

/// The words a note's subject is searched by.
String whereText(NoteEntry e) {
  final w = e.where;
  return switch (w.scope) {
    'competitor' => w.competitor ?? '',
    'page' || 'section' => w.pageUrl ?? '',
    'keyword' => w.keyword ?? '',
    'date' => w.day == null ? '' : '${_dayName(w.day!)} ${w.day}',
    'domain' => w.domain ?? '',
    'task' => w.task ?? '',
    'screen' => screenName(w.screen),
    'site' => tr('Whole site'),
    _ => tr('All competitors'),
  };
}

/// A size in B, KB or MB, as the web writes it.
String fileSize(int bytes) {
  if (bytes < 1024) return '${Fmt.n(bytes)} B';
  if (bytes < 1024 * 1024) return '${Fmt.n((bytes / 1024).round())} KB';
  return '${Fmt.n((bytes / (1024 * 1024) * 10).round() / 10, decimals: 1)} MB';
}

/// Where a note belongs, as a link to that screen when there is one: a page, a keyword, a competitor, a task.
class NoteWhereLine extends ConsumerWidget {
  const NoteWhereLine(this.e, {super.key, this.everySite = true});
  final NoteEntry e;
  final bool everySite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final w = e.where;
    final host = w.siteId == null ? '' : siteHostOf(ref, w.siteId);
    IconData icon;
    String label;
    VoidCallback? open;
    var mono = false;
    switch (w.scope) {
      case 'competitor':
        icon = LucideIcons.crosshair;
        label = w.competitor ?? tr('A competitor');
        if (w.competitorId != null && access.can('competitors')) open = () => context.push('/competitors/${w.competitorId}');
      case 'page':
        icon = LucideIcons.fileText;
        mono = true;
        label = w.pageUrl == null ? tr('A page') : _bareUrl(w.pageUrl!);
        if (w.pageUrl != null) {
          // A competitor's page opens on their site; one of mine opens its page in the app.
          if (w.competitorId != null) {
            open = () => openLink(w.pageUrl!);
          } else if (access.can('pages')) {
            open = () => context.push('/pages/page?url=${Uri.encodeComponent(w.pageUrl!)}');
          } else {
            open = () => openLink(w.pageUrl!);
          }
        }
      case 'site':
        icon = LucideIcons.globe;
        label = tr(w.siteId == null ? 'All my sites' : 'Whole site');
      case 'screen':
        icon = LucideIcons.layoutDashboard;
        label = screenName(w.screen);
      case 'keyword':
        icon = LucideIcons.keyRound;
        label = w.keyword ?? tr('A keyword');
        if (w.keyword != null && access.can('keywords')) open = () => _openKeyword(context, ref, w.keyword!, w.siteId ?? ref.read(siteProvider));
      case 'section':
        icon = LucideIcons.folderOpen;
        mono = true;
        label = w.pageUrl == null ? tr('A folder') : '${_bareUrl(w.pageUrl!).replaceFirst(RegExp(r'/$'), '')}/…';
      case 'date':
        icon = LucideIcons.calendarDays;
        label = w.day == null ? tr('A date') : _dayName(w.day!);
      case 'domain':
        icon = LucideIcons.link2;
        mono = true;
        label = w.domain ?? tr('A linking website');
      case 'task':
        icon = LucideIcons.squareCheck;
        label = w.task ?? tr('A task');
        if (w.taskId != null && access.can('tasks')) open = () => context.push('/work/task/${w.taskId}');
      default:
        icon = LucideIcons.users;
        label = tr('All competitors');
    }
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textDirection: mono ? TextDirection.ltr : dirOf(label),
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: open == null ? c.text2 : c.blueText),
    );
    return Row(children: [
      Icon(icon, size: 15, color: c.muted),
      const SizedBox(width: 6),
      Flexible(
        child: open == null
            ? text
            : Semantics(
                link: true,
                child: InkWell(
                  onTap: open,
                  borderRadius: BorderRadius.circular(6),
                  child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 32), child: Align(alignment: AlignmentDirectional.centerStart, widthFactor: 1, child: text)),
                ),
              ),
      ),
      if (everySite && host.isNotEmpty) ...[
        const SizedBox(width: 8),
        TapTip(message: host, child: Semantics(label: '${tr('for')} $host', child: DomainLogo(host, them: false, size: 16))),
      ],
    ]);
  }

  /// A keyword opens its details when it's tracked on that site, else the Keywords list.
  static Future<void> _openKeyword(BuildContext context, WidgetRef ref, String keyword, int? siteId) async {
    var path = '/keywords';
    try {
      final Object? data = await ref.read(apiGet(Req('rankings', {'site_id': ?siteId})).future);
      final want = keyword.trim().toLowerCase();
      for (final Object? row in data.map['rows'].list) {
        final m = row.map;
        if ('${m['keyword'] ?? ''}'.trim().toLowerCase() == want && m['keyword_id'] != null) {
          path = '/keywords/keyword/${m['keyword_id']}';
          break;
        }
      }
    } catch (_) {/* the list still opens */}
    if (context.mounted) context.push(path);
  }
}

/// The line under a note: saving, saved, failed, a clash with a teammate's text, or when it last changed.
class NoteStatusLine extends ConsumerWidget {
  const NoteStatusLine(this.e, {super.key, this.onTheirs});
  final NoteEntry e;
  final VoidCallback? onTheirs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final store = ref.read(notesStoreProvider.notifier);
    Widget line(IconData? icon, String words, Color color, {bool spin = false}) => Row(children: [
          if (spin)
            SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 1.8, color: color))
          else if (icon != null)
            Icon(icon, size: 14, color: color),
          if (icon != null || spin) const SizedBox(width: 6),
          Expanded(child: Text(words, style: TextStyle(fontSize: 12.5, color: color))),
        ]);
    switch (e.status) {
      case NoteStatus.saving:
        return Semantics(liveRegion: true, child: line(null, tr('Saving…'), c.text2, spin: true));
      case NoteStatus.saved when e.savedAt != null:
        return Semantics(liveRegion: true, child: line(LucideIcons.check, '${trf('Saved {time}', {'time': DateFormat.Hm(Words.lang == 'fr' ? 'fr_FR' : 'en_GB').format(e.savedAt!)})}${e.composer ? '. ${tr('Joins the list when you leave.')}' : ''}', c.up));
      case NoteStatus.failed:
        return line(LucideIcons.triangleAlert, tr("Couldn't save. Kept on this computer; trying again."), c.warn);
      case NoteStatus.refused:
        return line(LucideIcons.octagonAlert, tr(e.message), c.down);
      case NoteStatus.waiting:
        return line(LucideIcons.info, tr(e.message), c.warn);
      case NoteStatus.emptied:
        return line(LucideIcons.info, tr("An empty note isn't kept."), c.text2);
      case NoteStatus.clash:
        final cl = e.clash ?? const {};
        final by = cl['updated_by'] == null ? '' : ' (${tr('changed')} ${trf('by {name}', {'name': cl['updated_by']})})';
        final theirs = '${cl['body'] ?? ''}'.trim();
        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: c.downPale, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.octagonAlert, size: 15, color: c.down),
              const SizedBox(width: 6),
              Expanded(child: Text("${tr("Someone else changed this note. Yours isn't saved yet.")}$by", style: TextStyle(fontSize: 12.5, color: c.down, fontWeight: FontWeight.w600))),
            ]),
            const SizedBox(height: 6),
            Text('${tr('It now says')}:', style: TextStyle(fontSize: 12.5, color: c.text2)),
            Text('“${theirs.length > 140 ? '${theirs.substring(0, 140)}…' : (theirs.isEmpty ? '—' : theirs)}”',
                textDirection: dirOf(theirs), style: TextStyle(fontSize: 13, color: c.text)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: FilledButton(onPressed: () => store.keepMine(e), child: Text(tr('Keep mine')))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () {
                store.useTheirs(e);
                onTheirs?.call();
              }, child: Text(tr('Use theirs')))),
            ]),
          ]),
        );
      default:
        if (e.updatedAt != null && !e.composer) {
          final by = e.updatedBy == null ? '' : ' ${trf('by {name}', {'name': e.updatedBy})}';
          final made = e.createdBy == null ? '' : ' · ${trf('Written by {name}', {'name': e.createdBy})}';
          final full = DateTime.tryParse(e.updatedAt!)?.toLocal();
          final when = full == null ? '' : DateFormat('d MMM y, HH:mm', Words.lang == 'fr' ? 'fr_FR' : 'en_GB').format(full);
          return TapTip(message: '$when$made', child: Text('${tr('Last changed')} ${Fmt.ago(e.updatedAt)}$by', style: TextStyle(fontSize: 12.5, color: c.muted)));
        }
        return const SizedBox.shrink();
    }
  }
}

final Map<int, Future<Uint8List?>> _imageCache = {};

Future<Uint8List?> noteImage(int id) => _imageCache.putIfAbsent(id, () async {
      try {
        return Uint8List.fromList(await Api.instance.bytes('note-files/$id'));
      } catch (_) {
        _imageCache.remove(id);
        return null;
      }
    });

/// A note's pictures and files: a picture opens large, a file downloads. Being added: "Adding photo.jpg…".
class NoteFiles extends ConsumerWidget {
  const NoteFiles(this.e, {super.key, required this.canEdit});
  final NoteEntry e;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final files = e.files.where((f) => !f.removed).toList();
    if (files.isEmpty && e.uploading.isEmpty) return const SizedBox.shrink();
    final store = ref.read(notesStoreProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in files)
          if (f.isImage)
            Semantics(
              button: true,
              label: f.name,
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _viewImage(context, f, canEdit ? () => store.removeFile(e, f) : null),
                child: Container(
                  width: 76, height: 76,
                  decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
                  clipBehavior: Clip.antiAlias,
                  child: FutureBuilder<Uint8List?>(
                    future: noteImage(f.id),
                    builder: (_, snap) => snap.data == null
                        ? Icon(LucideIcons.image, color: c.muted, size: 22)
                        : Image.memory(snap.data!, fit: BoxFit.cover, errorBuilder: (_, _, _) => Icon(LucideIcons.image, color: c.muted)),
                  ),
                ),
              ),
            )
          else
            Container(
              constraints: const BoxConstraints(maxWidth: 300),
              decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _download(context, f),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(LucideIcons.fileText, size: 16, color: c.text2),
                          const SizedBox(width: 6),
                          Flexible(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, textDirection: dirOf(f.name), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text))),
                          const SizedBox(width: 6),
                          Text(fileSize(f.size), style: TextStyle(fontSize: 12, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
                        ]),
                      ),
                    ),
                  ),
                ),
                if (canEdit)
                  IconButton(
                    tooltip: trf('Remove {name}', {'name': f.name}),
                    icon: Icon(LucideIcons.x, size: 16, color: c.text2),
                    onPressed: () => store.removeFile(e, f),
                  ),
              ]),
            ),
        for (final name in e.uploading)
          Container(
            constraints: const BoxConstraints(minHeight: 44, maxWidth: 300),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
            child: Semantics(
              liveRegion: true,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 1.8, color: c.blue)),
                const SizedBox(width: 8),
                Flexible(child: Text(trf('Adding {name}…', {'name': name}), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.text2))),
              ]),
            ),
          ),
      ]),
    );
  }

  static Future<void> _download(BuildContext context, NoteFile f) async {
    try {
      await downloadFile('note-files/${f.id}', filename: f.name);
    } on ApiError catch (err) {
      if (context.mounted) toast(context, err.message);
    }
  }

  /// A picture, large, with Download and Remove.
  static void _viewImage(BuildContext context, NoteFile f, VoidCallback? remove) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final c = C.of(ctx);
        return Dialog(
          insetPadding: const EdgeInsets.all(12),
          backgroundColor: c.card,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
              child: Row(children: [
                Expanded(child: Text(f.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.titleSmall)),
                IconButton(tooltip: tr('Close'), onPressed: () => Navigator.pop(ctx), icon: const Icon(LucideIcons.x)),
              ]),
            ),
            Flexible(
              child: FutureBuilder<Uint8List?>(
                future: noteImage(f.id),
                builder: (_, snap) => snap.data == null
                    ? const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
                    : InteractiveViewer(child: Image.memory(snap.data!, fit: BoxFit.contain)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    icon: const Icon(LucideIcons.download, size: 16),
                    label: Text(tr('Download')),
                    onPressed: () => _download(ctx, f),
                  ),
                ),
                if (remove != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: c.down),
                      icon: const Icon(LucideIcons.trash2, size: 16),
                      label: Text(tr('Remove')),
                      onPressed: () {
                        Navigator.pop(ctx);
                        remove();
                      },
                    ),
                  ),
                ],
              ]),
            ),
          ]),
        );
      },
    );
  }
}

/// Picks photos or files for a note and adds them (25 MB each).
Future<void> attachTo(BuildContext context, WidgetRef ref, NoteEntry e) async {
  final how = await pickOne<String>(context, title: tr('Add file'), options: [('photo', tr('Photo')), ('file', tr('File'))],
      leading: (v) => Icon(v == 'photo' ? LucideIcons.image : LucideIcons.paperclip, size: 18));
  if (how == null) return;
  List<PickedFile> files;
  try {
    files = await pickFiles(many: true, images: how == 'photo');
  } catch (_) {
    return;
  }
  if (files.isEmpty) return;
  await ref.read(notesStoreProvider.notifier).addFiles(e, files);
}

/// One note in a list: what it's about, its words (changed in place, saved by themselves), its files, and its status.
class NoteRow extends ConsumerStatefulWidget {
  const NoteRow(this.e, {super.key, this.showWhere = true, this.everySite = true});
  final NoteEntry e;
  final bool showWhere, everySite;
  @override
  ConsumerState<NoteRow> createState() => _NoteRowState();
}

class _NoteRowState extends ConsumerState<NoteRow> {
  late final _field = TextEditingController(text: widget.e.text);
  final _focus = FocusNode();
  late final NotesStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(notesStoreProvider.notifier);
    _focus.addListener(() {
      if (!_focus.hasFocus) _store.flush(widget.e);
    });
  }

  @override
  void dispose() {
    _store.flush(widget.e);
    _field.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _sync() {
    if (_field.text != widget.e.text) _field.value = TextEditingValue(text: widget.e.text, selection: TextSelection.collapsed(offset: widget.e.text.length));
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(notesStoreProvider);
    final c = C.of(context);
    final e = widget.e;
    final canEdit = ref.watch(accessProvider).canEdit('notes');
    if (!_focus.hasFocus) _sync();
    final store = ref.read(notesStoreProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.showWhere) Padding(padding: const EdgeInsets.only(right: 8), child: NoteWhereLine(e, everySite: widget.everySite)),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: TextField(
            controller: _field,
            focusNode: _focus,
            readOnly: !canEdit,
            minLines: 1,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            textDirection: dirOf(_field.text),
            style: TextStyle(fontSize: 14.5, height: 1.45, color: c.text),
            decoration: InputDecoration(
              hintText: tr('Add text'),
              filled: false,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 8),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
            ),
            onChanged: (v) {
              setState(() {}); // the direction follows the words
              store.typed(e, v);
            },
          ),
        ),
        NoteFiles(e, canEdit: canEdit),
        Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: NoteStatusLine(e, onTheirs: _sync))),
          if (canEdit) ...[
            IconButton(tooltip: tr('Add file'), icon: Icon(LucideIcons.paperclip, size: 18, color: c.text2), onPressed: () => attachTo(context, ref, e)),
            IconButton(tooltip: tr('Delete this note'), icon: Icon(LucideIcons.trash2, size: 18, color: c.text2), onPressed: () => store.remove(e)),
          ],
        ]),
      ]),
    );
  }
}

/// Hands the store a way to show messages (Undo, failures) from this screen.
void lendMessenger(BuildContext context, WidgetRef ref) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  ref.read(notesStoreProvider.notifier).say = (m, {action, onAction}) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(m), action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {})));
  };
}
