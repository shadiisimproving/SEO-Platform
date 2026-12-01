import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'kw_common.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';

/// Search volume (keywords-real.js openVolumes): Bing's own searches with the Bing key, or a file someone adds
/// (Keyword Planner's export works as it is). GET keyword-volumes, POST keyword-volumes/bing, POST/DELETE keyword-volumes/file.
Future<void> openVolumes(BuildContext context, WidgetRef ref, List<KwRow> rows) =>
    openSheet<void>(context, title: tr('Search volume'), tall: true, builder: (ctx) => _Volumes(siteId: ref.read(siteProvider) ?? (rows.isEmpty ? null : rows.first.siteId)));

class _Volumes extends ConsumerStatefulWidget {
  const _Volumes({required this.siteId});
  final int? siteId;
  @override
  ConsumerState<_Volumes> createState() => _VolumesState();
}

class _VolumesState extends ConsumerState<_Volumes> {
  Map<String, Object?>? _src;
  String? _error, _note;
  bool _busy = false;
  Timer? _bingPoll;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _bingPoll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final Object? a = await Api.instance.get('keyword-volumes');
      if (!mounted) return;
      setState(() {
        _src = a.map;
        _error = null;
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  bool get _running => widget.siteId != null && _src!['bing'].map['running_sites'].list.contains(widget.siteId);

  void _changed() {
    ref.invalidate(apiGet(rankingsReq));
    ref.read(kwChangedProvider.notifier).bump();
  }

  Future<void> _startBing() async {
    setState(() => _busy = true);
    try {
      await Api.instance.post('keyword-volumes/bing', {'site_id': widget.siteId});
      if (mounted) toast(context, tr('Bing started'));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
    await _load();
    if (mounted) setState(() => _busy = false);
    // Look again now and then while the job runs, so the volumes fill in.
    _bingPoll?.cancel();
    _bingPoll = Timer.periodic(const Duration(seconds: 5), (t) async {
      await _load();
      _changed();
      if (!mounted || !_running) t.cancel();
    });
  }

  Future<void> _addFile() async {
    final f = await pickFiles(extensions: const ['csv', 'tsv', 'txt']);
    if (f.isEmpty) return;
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      final a = (await Api.instance.upload('keyword-volumes/file', FormData.fromMap({'file': f.first.part}))) as Object?;
      final skipped = a.map['skipped'].integer ?? 0;
      if (mounted) toast(context, trf('Volumes added from {name}', {'name': a.map['name'].str ?? f.first.name}));
      _note = skipped > 0 ? trf(skipped == 1 ? '{n} row skipped: no number in the volume column.' : '{n} rows skipped: no number in the volume column.', {'n': Fmt.n(skipped)}) : null;
      _changed();
    } on ApiError catch (e) {
      _note = tr(e.message);
    }
    await _load();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _remove(String name) async {
    final ok = await confirmAction(context, title: trf('Remove the volumes from {name}?', {'name': name}), confirm: tr('Remove'), danger: true);
    if (!ok) return;
    try {
      await Api.instance.delete('keyword-volumes/file', query: {'name': name});
      if (mounted) toast(context, trf('Volumes from {name} removed', {'name': name}));
      _changed();
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (_error != null) return Failed(ApiError(_error!), onRetry: _load);
    final s = _src;
    if (s == null) return const Loading(blocks: 2);
    final bing = s['bing'].map;
    final files = s['files'].list;
    final canEdit = ref.watch(accessProvider).canEdit('keywords');
    final small = TextStyle(fontSize: 13, color: c.text2);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_note != null) NoteLine(_note!),
      const SizedBox(height: 6),
      Row(children: [const BrandLogo('bing', size: 16), const SizedBox(width: 6), Text(tr('From Bing'), style: Theme.of(context).textTheme.titleSmall)]),
      Text(tr("Bing's own searches, read with the key in Settings. Free."), style: small),
      const SizedBox(height: 6),
      if (bing['key'] != true)
        NoteLine(tr('Add the Bing Webmaster key in Settings first.'))
      else ...[
        if ((bing['keywords'].integer ?? 0) > 0) Text(trf(bing['keywords'] == 1 ? '{n} keyword has a Bing volume.' : '{n} keywords have a Bing volume.', {'n': Fmt.n(bing['keywords'].number)}), style: small),
        if (_running)
          NoteLine(tr('Bing is being read in the background. Volumes appear as each keyword comes back.'), icon: LucideIcons.refreshCw)
        else if (canEdit)
          Align(alignment: Alignment.centerLeft, child: OutlinedButton(onPressed: _busy || widget.siteId == null ? null : _startBing, child: Text(tr('Get Bing volumes')))),
      ],
      const SizedBox(height: 16),
      Text(tr('From a file'), style: Theme.of(context).textTheme.titleSmall),
      Text(tr("A CSV with a Keyword column and a Volume column. Country and Month are optional. Keyword Planner's export works as it is."), style: small),
      if (canEdit) Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(top: 6), child: OutlinedButton.icon(icon: const Icon(LucideIcons.paperclip, size: 16), onPressed: _busy ? null : _addFile, label: Text(tr('Add a file'))))),
      const SizedBox(height: 12),
      Text(tr('Files added'), style: Theme.of(context).textTheme.labelLarge),
      if (files.isEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('No file yet.'), style: TextStyle(color: c.muted))),
      for (final f in files)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(f.map['name'].str ?? ''),
          subtitle: Text('${trf(f.map['keywords'] == 1 ? '{n} keyword' : '{n} keywords', {'n': Fmt.n(f.map['keywords'].number)})}${f.map['added_at'] != null ? ' · ${Fmt.ago(f.map['added_at'].str)}' : ''}', style: small),
          trailing: canEdit ? IconButton(tooltip: tr('Remove'), icon: Icon(LucideIcons.trash2, color: c.down), onPressed: () => _remove(f.map['name'].str ?? '')) : null,
        ),
      const SizedBox(height: 10),
      Text("${tr("Search Console's impressions stay in their own column: they are your own impressions, not how often people search.")} ${tr("Google's own volume needs a Google Ads account: parked for now.")}", style: TextStyle(fontSize: 12, color: c.muted)),
    ]);
  }
}

