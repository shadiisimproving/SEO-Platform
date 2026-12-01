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
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import 'csv_tools.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Import CSV: the web's bulkPanel (mockup.js) with bulk-links.js's rules, read on the phone (csv_tools.dart). Nothing is
/// saved before Import; rows with a problem stay out and can be fixed here or downloaded.
class BulkImportPage extends ConsumerStatefulWidget {
  const BulkImportPage({super.key, required this.data});
  final LinksData data;
  @override
  ConsumerState<BulkImportPage> createState() => _BulkImportPageState();
}

class _BulkImportPageState extends ConsumerState<BulkImportPage> {
  final _text = TextEditingController();
  String? _site, _fileNote, _error;
  List<String> _headers = [], _map = [];
  List<List<String>> _rows = [];
  bool _dayFirst = true, _busy = false;

  @override
  void initState() {
    super.initState();
    final sites = ref.read(bootProvider)?.sites ?? const <Site>[];
    _site = ref.read(siteHostProvider) ?? (sites.isNotEmpty ? sites.first.host : null);
  }

  List<String> get _hosts => [for (final s in ref.read(bootProvider)?.sites ?? const <Site>[]) s.host];

  void _read(String text) {
    final table = readTable(text);
    if (table.isEmpty) {
      setState(() {
        _headers = [];
        _rows = [];
        _map = [];
      });
      return;
    }
    final hasHeader = looksLikeHeader(table.first);
    final width = table.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    final headers = hasHeader ? table.first : [for (var i = 0; i < width; i++) '${tr('Column')} ${i + 1}'];
    final map = hasHeader ? matchColumns(headers) : [for (var i = 0; i < headers.length; i++) i == 0 ? 'src' : ''];
    // Keep what the person already matched by hand, if the columns are the same.
    if (_headers.join('|') == headers.join('|')) {
      for (var i = 0; i < _map.length && i < map.length; i++) {
        map[i] = _map[i];
      }
    }
    setState(() {
      _headers = headers;
      _map = map;
      _rows = hasHeader ? table.sublist(1) : table;
    });
  }

  Future<void> _pick() async {
    final files = await pickFiles(extensions: ['csv', 'tsv', 'txt']);
    if (files.isEmpty) return;
    final f = files.first;
    if (RegExp(r'\.xlsx?$', caseSensitive: false).hasMatch(f.name)) {
      setState(() => _fileNote = tr("Excel files aren't read. In Excel, Save as CSV UTF-8."));
      return;
    }
    try {
      checkUpload(f.name, f.bytes.length);
    } on CleanerError catch (e) {
      setState(() => _fileNote = tr(e.message));
      return;
    }
    _fileNote = null;
    _text.text = decodeCsv(f.bytes);
    _read(_text.text);
  }

  List<BulkRow> _check() => checkRows(
        rows: _rows,
        map: _map,
        sites: _hosts,
        defaultSite: _site ?? '',
        known: [for (final b in widget.data.links) (b.site, b.src)],
        dayFirst: _dayFirst,
      );

  String _rowWords(BulkRow r) {
    final said = r.detail.isNotEmpty ? '${tr(r.why)}: ${tr(r.detail)}' : tr(r.why);
    return r.hint.isNotEmpty ? '$said. ${tr(r.hint)}' : said;
  }

  Future<void> _import() async {
    final checked = _check();
    final ready = checked.where((r) => r.state == 'ok').toList();
    final boot = ref.read(bootProvider);
    int idOf(String host) => boot!.sites.firstWhere((s) => s.host == host).id;
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    if (ready.length > maxBulkRows) {
      setState(() {
        _busy = false;
        _error = tr('At most 5,000 rows per upload. Split the file and try again.');
      });
      return;
    }
    Object? a;
    try {
      a = await Api.instance.post('backlinks/bulk', {
        'rows': [
          for (final r in ready)
            {
              'site_id': idOf(r.site!), 'source_url': r.record['src'], 'status': r.status,
              for (final k in ['target', 'anchor', 'link_type', 'placed', 'due', 'renewal', 'mediator', 'contact', 'platform', 'utm_source', 'utm_medium', 'utm_campaign', 'owner', 'notes', 'keyword', 'anchor_kind'])
                (k == 'target' ? 'target_url' : k): (r.record[k] ?? '').isEmpty ? null : r.record[k],
              'price_text': (r.record['cost'] ?? '').isEmpty ? null : r.record['cost'],
              'billed_text': (r.record['billed'] ?? '').isEmpty ? null : r.record['billed'],
            },
        ],
      });
    } on ApiError catch (e) {
      setState(() {
        _busy = false;
        _error = tr(e.message);
      });
      return;
    }
    await reloadLinks(ref);
    if (!mounted) return;
    final added = [for (final x in a.map['saved'].list) x.map['id'].integer];
    final skipped = [for (final x in a.map['skipped'].list) bare(x.map['source_url'].str), for (final r in checked.where((r) => r.state == 'dup')) bare(r.record['src'])];
    final notAdded = [for (var i = 0; i < checked.length; i++) if (checked[i].state == 'bad') (i, checked[i])];
    final oddDates = [for (var i = 0; i < checked.length; i++) if (checked[i].state == 'ok' && checked[i].oddDate.isNotEmpty) (i, checked[i])];
    final ctx = nav.context;
    if (notAdded.isNotEmpty || oddDates.isNotEmpty) {
      nav.pushReplacement(MaterialPageRoute<void>(builder: (_) => _ImportResult(added: added.length, notAdded: notAdded, oddDates: oddDates, headers: _headers, rowWords: _rowWords)));
    } else {
      nav.pop();
    }
    if (!ctx.mounted) return;
    final words = added.isEmpty
        ? tr('Nothing new')
        : '${added.length == 1 ? tr('1 backlink added') : '${Fmt.n(added.length)} ${tr('backlinks added')}'}${skipped.isNotEmpty ? '. ${tr('Skipped, already there')}: ${skipped.take(5).join(', ')}${skipped.length > 5 ? ' ${tr('and')} ${Fmt.n(skipped.length - 5)} ${tr('more')}' : ''}' : ''}';
    toast(ctx, words, action: added.isEmpty ? null : tr('Undo'), onAction: () async {
      final stuck = await deleteMany(ref, [for (final id in added) ?id]);
      if (ctx.mounted) toast(ctx, tr(stuck > 0 ? 'Some links could not be removed' : 'Backlinks removed'));
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final checked = _rows.isEmpty ? <BulkRow>[] : _check();
    final ok = checked.where((r) => r.state == 'ok').length, dup = checked.where((r) => r.state == 'dup').length;
    final bad = checked.where((r) => r.state == 'bad').length, odd = checked.where((r) => r.oddDate.isNotEmpty).length;
    final shown = [for (var i = 0; i < checked.length; i++) if (i < 8 || checked[i].state != 'ok') (i, checked[i])].take(60).toList();
    final hosts = _hosts;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Import CSV'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Text(tr('Only the source page is needed.'), style: TextStyle(color: c.text2)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _site,
          decoration: InputDecoration(labelText: tr('Site for rows without one')),
          items: [for (final h in hosts) DropdownMenuItem(value: h, child: Text(h))],
          onChanged: (v) => setState(() => _site = v),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)), onPressed: _pick, icon: const Icon(LucideIcons.fileUp, size: 18), label: Text(tr('choose a file'))),
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Excel and Google Sheets save as CSV.'), style: Theme.of(context).textTheme.bodySmall)),
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: shareTemplate, child: Text(tr('Download template')))),
        if (_fileNote != null) Note(_fileNote!, warn: true),
        TextField(
          controller: _text,
          minLines: 4,
          maxLines: 8,
          autocorrect: false,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(labelText: tr('Or paste from your sheet'), hintText: 'https://site.example/page;/our-page/;anchor', alignLabelWithHint: true),
          onChanged: _read,
        ),
        const SizedBox(height: 12),
        if (_rows.isEmpty)
          Text(tr('Paste or drop your list to preview it. Nothing is saved before Import.'), style: Theme.of(context).textTheme.bodySmall)
        else ...[
          Text(tr('Match your columns'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (var i = 0; i < _headers.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: DropdownButtonFormField<String>(
                initialValue: _map[i],
                isExpanded: true,
                decoration: InputDecoration(labelText: _headers[i], helperText: _map[i].isEmpty ? tr('Not imported') : null),
                items: [DropdownMenuItem(value: '', child: Text(tr('Ignore'))), for (final f in bulkFields) DropdownMenuItem(value: f.$1, child: Text(tr(f.$2)))],
                onChanged: (v) => setState(() => _map[i] = v ?? ''),
              ),
            ),
          if (!_map.contains('status'))
            () {
              String? likely;
              for (var i = 0; i < _headers.length; i++) {
                if (_map[i].isEmpty && RegExp(r'state|status|statut|[eé]tat', caseSensitive: false).hasMatch(_headers[i])) likely = _headers[i];
              }
              return Note(
                likely != null
                    ? '${tr('This column may be the status:')} $likely. ${tr('Ignored for now, so every link would import as Live. Set it to Status above.')}'
                    : tr('No Status column: every link imports as Live.'),
                warn: true,
                icon: LucideIcons.triangleAlert,
              );
            }(),
          if (checked.any((r) => r.ambiguousDate))
            DropdownButtonFormField<bool>(
              initialValue: _dayFirst,
              decoration: InputDecoration(labelText: tr('In this file, a date like 03/10/2026 means')),
              items: [DropdownMenuItem(value: true, child: Text(tr('3 October (day first)'))), DropdownMenuItem(value: false, child: Text(tr('10 March (month first)')))],
              onChanged: (v) => setState(() => _dayFirst = v ?? true),
            ),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Pill(ok == 1 ? tr('1 ready') : '${Fmt.n(ok)} ${tr('ready')}', tone: Tone.good),
            if (dup > 0) Pill('${Fmt.n(dup)} ${tr('to skip')}', tone: Tone.warn),
            if (bad > 0) Pill('${Fmt.n(bad)} ${tr('with a problem')}', tone: Tone.bad),
            if (odd > 0) Pill('${Fmt.n(odd)} ${tr('with a date to check')}', tone: Tone.warn),
          ]),
          const SizedBox(height: 10),
          for (final (n, r) in shown) _rowCard(context, n, r, hosts),
          if (checked.length > shown.length) Text('+ ${Fmt.n(checked.length - shown.length)}', style: TextStyle(color: c.muted)),
        ],
        FormError(_error),
      ]),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: FilledButton(
              onPressed: ok == 0 || _busy ? null : _import,
              child: Text(ok == 0 ? tr('Import') : ok == 1 ? tr('Import 1 backlink') : '${tr('Import')} ${Fmt.n(ok)} ${tr('backlinks')}'),
            ),
          ),
        ),
      ),
    );
  }

  /// A row as a small card: its number, address, what the check says, and a fix right here when one is possible.
  Widget _rowCard(BuildContext context, int n, BulkRow r, List<String> hosts) {
    final c = C.of(context);
    final tone = r.state == 'ok' ? c.up : r.state == 'dup' ? c.warn : c.down;
    Widget? fix;
    void put(int col, String v) {
      setState(() => _rows[n] = [for (var i = 0; i < (_rows[n].length > col ? _rows[n].length : col + 1); i++) i == col ? v : (i < _rows[n].length ? _rows[n][i] : '')]);
    }

    if (r.state == 'bad') {
      final srcAt = _map.indexOf('src'), statusAt = _map.indexOf('status'), siteAt = _map.indexOf('site');
      if (r.why == 'Not a full address' && srcAt >= 0) {
        fix = TextFormField(
          key: ValueKey('fix-$n'),
          initialValue: r.cells.length > srcAt ? r.cells[srcAt] : '',
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: '${tr('Source page')}: ${tr('Row')} ${n + 1}', hintText: 'https://'),
          onFieldSubmitted: (v) => put(srcAt, v.trim()),
        );
      } else if (r.why == 'Unknown status' && statusAt >= 0) {
        fix = DropdownButtonFormField<String>(
          decoration: InputDecoration(labelText: '${tr('Status')}: ${tr('Row')} ${n + 1}'),
          items: [for (final w in ['Live', 'Lost', 'Planned']) DropdownMenuItem(value: w, child: Text(tr(w)))],
          onChanged: (v) => put(statusAt, v ?? ''),
        );
      } else if (r.why == 'Not one of your sites' && siteAt >= 0) {
        fix = DropdownButtonFormField<String>(
          decoration: InputDecoration(labelText: '${tr('Site')}: ${tr('Row')} ${n + 1}'),
          items: [for (final h in hosts) DropdownMenuItem(value: h, child: Text(h))],
          onChanged: (v) => put(siteAt, v ?? ''),
        );
      }
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Text('${tr('Row')} ${n + 1}', style: TextStyle(fontSize: 12, color: c.muted)),
          const SizedBox(width: 8),
          Expanded(child: Text(bare(r.record['src']).isEmpty ? '—' : bare(r.record['src']), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          Icon(r.state == 'ok' ? LucideIcons.circleCheck : r.state == 'dup' ? LucideIcons.copy : LucideIcons.octagonAlert, size: 15, color: tone),
          const SizedBox(width: 6),
          Expanded(child: Text(_rowWords(r), style: TextStyle(fontSize: 13, color: tone))),
        ]),
        if (r.oddDate.isNotEmpty) Text('${tr('Check the date')}: ${r.oddDate}', style: TextStyle(fontSize: 12.5, color: c.warn)),
        if (fix != null) Padding(padding: const EdgeInsets.only(top: 8), child: fix),
      ]),
    );
  }
}

class _ImportResult extends StatelessWidget {
  const _ImportResult({required this.added, required this.notAdded, required this.oddDates, required this.headers, required this.rowWords});
  final int added;
  final List<(int, BulkRow)> notAdded, oddDates;
  final List<String> headers;
  final String Function(BulkRow) rowWords;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget line((int, BulkRow) x, String words) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${tr('Row')} ${x.$1 + 1} · ${x.$2.record['src']?.isNotEmpty == true ? x.$2.record['src'] : (x.$2.cells.isEmpty ? '—' : x.$2.cells.first)}', style: const TextStyle(fontSize: 13.5)),
          subtitle: Text(words),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('Import result'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${Fmt.n(added)} ${tr('added')} · ${Fmt.n(notAdded.length)} ${tr('not added')}', style: TextStyle(color: c.text2)),
        if (notAdded.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('${tr('Not added')} ${Fmt.n(notAdded.length)}', style: Theme.of(context).textTheme.titleMedium),
          Text(tr('These rows stayed in your file. Fix them and import again.'), style: Theme.of(context).textTheme.bodySmall),
          for (final x in notAdded) line(x, rowWords(x.$2)),
          OutlinedButton.icon(
            icon: const Icon(LucideIcons.download, size: 16),
            label: Text(tr('Download rows not added')),
            onPressed: () => shareCsv('rows-not-added.csv', csvFile([
              [...headers, tr('Row check')],
              for (final x in notAdded) [...x.$2.cells, rowWords(x.$2)],
            ])),
          ),
        ],
        if (oddDates.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('${tr('Added, with a date to check')} ${Fmt.n(oddDates.length)}', style: Theme.of(context).textTheme.titleMedium),
          Text(tr('Unreadable dates, kept as typed: no renewal reminder for them.'), style: Theme.of(context).textTheme.bodySmall),
          for (final x in oddDates) line(x, x.$2.oddDate),
        ],
      ]),
      bottomNavigationBar: SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Done'))))),
    );
  }
}
