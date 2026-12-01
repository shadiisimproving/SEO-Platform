import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../../widgets/lists.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';

/// Resources has no pages of its own: a resource opens in a sheet.
final List<RouteBase> resourcesRoutes = [];

final _req = Req('resources');

// Offered before anyone has tagged anything; tags already used come first, most used first (web: screens-live.js).
const _starterTags = ['Brief', 'Report', 'Guide', 'Login', 'Template', 'Checklist'];
bool _sameTag(String a, String b) => a.toLowerCase() == b.toLowerCase();

List<String> _knownTags(List<Map<String, Object?>> rows) {
  final count = <String, int>{};
  for (final r in rows) {
    for (final tag in _tagsOf(r)) {
      final name = count.keys.firstWhere((k) => _sameTag(k, '$tag'), orElse: () => '$tag');
      count[name] = (count[name] ?? 0) + 1;
    }
  }
  final used = count.entries.toList()..sort((a, b) => b.value != a.value ? b.value.compareTo(a.value) : a.key.compareTo(b.key));
  return [...used.map((e) => e.key), ..._starterTags.where((t) => !used.any((u) => _sameTag(u.key, t)))];
}

/// Work → Resources (the web's resourcesPage): links and documents, per site, with tags.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});
  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen> {
  String _tag = '';
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final canEdit = ref.watch(accessProvider).canEdit('resources');
    final host = ref.watch(siteHostProvider);
    return RefreshIndicator(
      onRefresh: () => reload(ref, _req),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(top: 12, bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 10),
            child: Row(children: [
              Expanded(child: Text(tr('Links and documents, per site'), style: TextStyle(fontSize: 13, color: c.text2))),
              if (canEdit)
                FilledButton.icon(
                  onPressed: () => _edit(context, null, const []),
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(tr('Add a resource')),
                ),
            ]),
          ),
          Loaded(_req, data: (data) {
            final rows = [for (final Object? r in data.map['resources'].list) r.map];
            final onSite = rows.where((r) => host == null || r['host'] == null || r['host'] == host).toList();
            if (onSite.isEmpty) {
              return Empty(tr('No resources yet'), detail: tr('Keep briefs, login pages, reports and links here for the team.'), icon: LucideIcons.bookmark,
                  action: canEdit ? tr('Add a resource') : null, onAction: () => _edit(context, null, rows));
            }
            final used = _knownTags(rows).where((t) => onSite.any((r) => _tagsOf(r).any((x) => _sameTag('$x', t)))).toList();
            if (_tag.isNotEmpty && !used.any((t) => _sameTag(t, _tag))) _tag = '';
            final needle = _search.trim().toLowerCase();
            final shown = onSite.where((r) {
              if (_tag.isNotEmpty && !_tagsOf(r).any((x) => _sameTag('$x', _tag))) return false;
              if (needle.isEmpty) return true;
              return '${r['title']} ${r['notes'] ?? ''} ${_tagsOf(r).join(' ')} ${r['host'] ?? tr('All sites')} ${r['url'] ?? ''}'.toLowerCase().contains(needle);
            }).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: SearchField(hint: tr('Search resources'), onChanged: (v) => setState(() => _search = v)),
              ),
              if (used.isNotEmpty)
                Semantics(
                  container: true,
                  label: tr('Filter by tag'),
                  child: ChipRow(
                    items: [
                      ChipItem('', tr('All'), count: onSite.length),
                      for (final t in used) ChipItem(t, t, count: onSite.where((r) => _tagsOf(r).any((x) => _sameTag('$x', t))).length),
                    ],
                    selected: _tag,
                    onSelect: (t) => setState(() => _tag = t),
                  ),
                ),
              GrowingList<Map<String, Object?>>(
                items: shown,
                empty: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), child: Text(tr('No matches.'), style: TextStyle(color: c.muted, fontSize: 13))),
                row: (context, r, _) => _ResourceRow(r, canEdit: canEdit, onEdit: () => _edit(context, r, rows)),
              ),
            ]);
          }),
        ],
      ),
    );
  }

  Future<void> _edit(BuildContext context, Map<String, Object?>? r, List<Map<String, Object?>> rows) async {
    final said = await openSheet<String>(context, title: tr(r == null ? 'Add a resource' : 'Edit resource'), tall: true, builder: (ctx) => _ResourceForm(r: r, known: _knownTags(rows)));
    if (!context.mounted || said == null) return;
    await reload(ref, _req);
    if (!context.mounted) return;
    if (said == 'saved') {
      toast(context, tr('Resource saved'));
    } else if (said == 'deleted' && r != null) {
      final id = r['id'];
      toast(context, tr('Resource deleted'), action: tr('Undo'), onAction: () async {
        try {
          await Api.instance.post('resources/$id/restore', {});
        } on ApiError catch (e) {
          if (context.mounted) toast(context, e.message);
        }
        reload(ref, _req);
      });
    }
  }
}

class _ResourceRow extends StatelessWidget {
  const _ResourceRow(this.r, {required this.canEdit, required this.onEdit});
  final Map<String, Object?> r;
  final bool canEdit;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final url = r['url'].str;
    final title = '${r['title'] ?? ''}';
    final notes = r['notes'].str;
    final tags = _tagsOf(r);
    final host = r['host'].str;
    return RowTile(
      onTap: canEdit ? onEdit : (url == null ? null : () => openLink(url)),
      title: Text(title, textDirection: _dir(title)),
      sub: notes == null || notes.isEmpty ? null : Text(notes, maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: _dir(notes)),
      below: Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        for (final t in tags)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
            child: Text('$t', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: c.text2)),
          ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (host != null) ...[DomainLogo(host, them: false, size: 16), const SizedBox(width: 5)] else ...[Icon(LucideIcons.layers, size: 14, color: c.muted), const SizedBox(width: 5)],
          Text(host ?? tr('All sites'), style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
      ]),
      trailing: url == null
          ? null
          : IconButton(
              tooltip: '${tr('Open')} ${title.isEmpty ? url : title}',
              icon: Icon(LucideIcons.externalLink, size: 18, color: c.blueText),
              onPressed: () => openLink(url),
            ),
    );
  }
}

TextDirection _dir(String text) {
  for (final r in text.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) || (r >= 0xFB1D && r <= 0xFDFF) || (r >= 0xFE70 && r <= 0xFEFF)) return TextDirection.rtl;
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) return TextDirection.ltr;
  }
  return TextDirection.ltr;
}

/// Add or change a resource: title, link, site, tags (picked or typed), notes. Pops 'saved' or 'deleted'.
class _ResourceForm extends ConsumerStatefulWidget {
  const _ResourceForm({required this.r, required this.known});
  final Map<String, Object?>? r;
  final List<String> known;
  @override
  ConsumerState<_ResourceForm> createState() => _ResourceFormState();
}

class _ResourceFormState extends ConsumerState<_ResourceForm> {
  late final _title = TextEditingController(text: widget.r?['title'].str ?? '');
  late final _url = TextEditingController(text: widget.r?['url'].str ?? '');
  late final _notes = TextEditingController(text: widget.r?['notes'].str ?? '');
  final _tagField = TextEditingController();
  late List<String> _tags = [for (final t in widget.r == null ? const [] : _tagsOf(widget.r!)) '$t'];
  int? _site;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final picked = ref.read(siteProvider);
    _site = widget.r == null ? picked : widget.r!['site_id'] as int?;
    final access = ref.read(accessProvider);
    final sites = ref.read(bootProvider)?.sites ?? const [];
    if (_site == null && access.limited && !access.everySite() && sites.isNotEmpty) _site = sites.first.id;
  }

  @override
  void dispose() {
    for (final f in [_title, _url, _notes, _tagField]) {
      f.dispose();
    }
    super.dispose();
  }

  void _addTag(String raw) {
    final tag = raw.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).join(' ');
    final cut = tag.length > 40 ? tag.substring(0, 40) : tag;
    setState(() {
      if (cut.isNotEmpty && !_tags.any((x) => _sameTag(x, cut))) _tags.add(widget.known.firstWhere((k) => _sameTag(k, cut), orElse: () => cut));
      _tagField.clear();
    });
  }

  void _toggle(String tag) {
    if (_tags.any((x) => _sameTag(x, tag))) {
      setState(() => _tags = _tags.where((x) => !_sameTag(x, tag)).toList());
    } else {
      _addTag(tag);
    }
  }

  Future<void> _save() async {
    if (_tagField.text.trim().isNotEmpty) _addTag(_tagField.text); // a tag typed without Enter still counts
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = {'title': _title.text, 'url': _url.text, 'tags': _tags, 'notes': _notes.text, 'site_id': _site};
    try {
      final id = widget.r?['id'];
      id == null ? await Api.instance.post('resources', body) : await Api.instance.put('resources/$id', body);
      if (mounted) Navigator.pop(context, 'saved');
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    setState(() => _busy = true);
    try {
      await Api.instance.delete('resources/${widget.r!['id']}');
      if (mounted) Navigator.pop(context, 'deleted');
    } on ApiError catch (e) {
      setState(() {
        _error = tr(e.message);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    final typed = _tagField.text.trim();
    final list = widget.known.where((t) => typed.isEmpty || t.toLowerCase().contains(typed.toLowerCase())).toList();
    final isNew = typed.isNotEmpty && !widget.known.any((k) => _sameTag(k, typed)) && !_tags.any((k) => _sameTag(k, typed));
    final editing = widget.r != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _title, autofocus: widget.r == null, textDirection: _dir(_title.text), onChanged: (_) => setState(() {}), decoration: InputDecoration(labelText: tr('Title'))),
      const SizedBox(height: 12),
      TextField(
        controller: _url,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textDirection: TextDirection.ltr,
        decoration: InputDecoration(labelText: tr('Link'), hintText: 'https://'),
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<int?>(
        initialValue: _site,
        isExpanded: true,
        decoration: InputDecoration(labelText: tr('Site')),
        items: [
          if (!(access.limited && !access.everySite())) DropdownMenuItem(value: null, child: Text(tr('All sites'))),
          for (final s in sites) DropdownMenuItem(value: s.id, child: Text(s.host, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _site = v),
      ),
      const SizedBox(height: 14),
      Text(tr('Tags'), style: TextStyle(fontSize: 13, color: c.text2)),
      const SizedBox(height: 6),
      if (_tags.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in _tags)
              InputChip(
                label: Text(t),
                onDeleted: () => setState(() => _tags = _tags.where((x) => !_sameTag(x, t)).toList()),
                deleteButtonTooltipMessage: trf('Remove {tag}', {'tag': t}),
              ),
          ]),
        ),
      TextField(
        controller: _tagField,
        maxLength: 40,
        textInputAction: TextInputAction.done,
        onChanged: (v) {
          if (v.endsWith(',')) {
            _addTag(v.substring(0, v.length - 1));
          } else {
            setState(() {});
          }
        },
        onSubmitted: (v) => v.trim().isEmpty ? null : _addTag(v),
        decoration: InputDecoration(hintText: tr('Type a tag, then Enter'), counterText: ''),
      ),
      const SizedBox(height: 8),
      Semantics(
        container: true,
        label: tr('Your tags'),
        child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in list)
            FilterChip(
              label: Text(t),
              selected: _tags.any((x) => _sameTag(x, t)),
              onSelected: (_) => _toggle(t),
              materialTapTargetSize: MaterialTapTargetSize.padded,
            ),
          if (isNew)
            ActionChip(
              avatar: const Icon(LucideIcons.plus, size: 14),
              label: Text(trf('Add “{tag}”', {'tag': typed})),
              onPressed: () => _addTag(typed),
            ),
        ]),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: _notes,
        minLines: 3,
        maxLines: 8,
        textDirection: _dir(_notes.text),
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: tr('Notes'), alignLabelWithHint: true),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(liveRegion: true, child: Text(_error!, style: TextStyle(color: c.down))),
        ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save'))),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
      if (editing)
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: c.down),
          onPressed: _busy ? null : _delete,
          icon: const Icon(LucideIcons.trash2, size: 16),
          label: Text(tr('Delete')),
        ),
      if (editing && widget.r!['created_by'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            '${trf('Written by {name}', {'name': widget.r!['created_by']})}${widget.r!['created_at'] == null ? '' : ' · ${Fmt.ago(widget.r!['created_at'] as String)}'}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.muted),
          ),
        ),
    ]);
  }
}

List<Object?> _tagsOf(Map<String, Object?> r) => r['tags'].list;
