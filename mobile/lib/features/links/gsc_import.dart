import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../widgets/sheets.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Import from Search Console (backlinks-seo.js openGsc / sendGsc): its API has no Links data, so the person downloads the
/// export and uploads it here (.csv or the .zip as downloaded). POST /api/backlinks/gsc-import.
Future<void> showGscImport(BuildContext context, WidgetRef ref, LinksData data) {
  return openSheet<void>(context, title: tr('Import from Search Console'), tall: true, builder: (_) => _GscForm(ref: ref));
}

class _GscForm extends StatefulWidget {
  const _GscForm({required this.ref});
  final WidgetRef ref;
  @override
  State<_GscForm> createState() => _GscFormState();
}

class _GscFormState extends State<_GscForm> {
  int? site;
  PickedFile? file;
  String? error;
  List<String>? done;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final sites = widget.ref.read(bootProvider)?.sites ?? const <Site>[];
    site = widget.ref.read(siteProvider) ?? (sites.isNotEmpty ? sites.first.id : null);
  }

  Future<void> _send() async {
    if (file == null) {
      setState(() => error = tr('Choose the file Search Console downloaded.'));
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final Object? a = await Api.instance.upload('backlinks/gsc-import', FormData.fromMap({'file': file!.part, 'site_id': '$site'}));
      final m = a.map;
      final kinds = [for (final k in m['kinds'].list) '$k'];
      final lines = <String>[
        if (kinds.contains('latest')) ...['${Fmt.n(m['added'].number)} ${tr("new links you didn't add")}', '${Fmt.n(m['seen'].number)} ${tr('logged links Google sees')}'],
        if (kinds.contains('sites')) '${Fmt.n(m['domains'].number)} ${tr('linking sites')}',
        if (kinds.contains('pages')) '${Fmt.n(m['pages'].number)} ${tr('of your pages have links; each is read monthly for Reclaim.')}',
        if ((m['skipped'].number ?? 0) > 0) '${Fmt.n(m['skipped'].number)} ${tr('rows skipped: own pages or duplicates')}',
      ];
      setState(() {
        done = lines;
        busy = false;
        file = null;
      });
      await reloadLinks(widget.ref);
    } on ApiError catch (e) {
      setState(() {
        busy = false;
        error = tr(e.message);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sites = widget.ref.read(bootProvider)?.sites ?? const <Site>[];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Note(tr('Download from Search Console, then upload here. About a minute per site.')),
      for (final (i, s) in [
        'In Search Console, open Links (left menu).',
        'Export external links (top right) → Latest links → Download CSV.',
        'Upload it below. Top linking sites or Top linked pages work too.',
      ].indexed)
        Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('${i + 1}. ${tr(s)}', style: Theme.of(context).textTheme.bodyMedium)),
      const SizedBox(height: 10),
      DropdownButtonFormField<int>(
        initialValue: site,
        decoration: InputDecoration(labelText: tr('Our site')),
        items: [for (final s in sites) DropdownMenuItem(value: s.id, child: Text(s.host))],
        onChanged: (v) => setState(() => site = v),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
        icon: const Icon(LucideIcons.fileUp, size: 18),
        label: Text(file?.name ?? tr('File'), overflow: TextOverflow.ellipsis),
        onPressed: () async {
          final f = await pickFiles(extensions: ['csv', 'zip']);
          if (f.isNotEmpty) setState(() => file = f.first);
        },
      ),
      FormError(error),
      if (done != null) Note(done!.join('\n'), icon: LucideIcons.circleCheck, good: true),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: busy ? null : _send,
        icon: const Icon(LucideIcons.listPlus, size: 16),
        label: Text(tr(busy ? 'Uploading…' : done != null ? 'Upload another' : 'Upload')),
      ),
    ]);
  }
}

