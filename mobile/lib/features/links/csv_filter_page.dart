import 'dart:typed_data';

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
import '../../widgets/logos.dart';
import 'consideration_section.dart';
import 'csv_tools.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Filter a backlink CSV (mockup.js openCleaner + cleaner.js): only filters a file read on the phone, and adds the links
/// the person picks to In consideration. Spam is flagged and shown, never added.
class CsvFilterPage extends ConsumerStatefulWidget {
  const CsvFilterPage({super.key, required this.data});
  final LinksData data;
  @override
  ConsumerState<CsvFilterPage> createState() => _CsvFilterPageState();
}

class _CsvFilterPageState extends ConsumerState<CsvFilterPage> {
  String? site, error, file, saveError;
  Uint8List? bytes;
  List<String> askHeaders = [];
  CleanResult? result;
  final picked = <int>{};
  int? da, pa, spam;
  String stage = 'new', owner = '';
  int? rating;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    final sites = ref.read(bootProvider)?.sites ?? const <Site>[];
    site = ref.read(siteHostProvider) ?? (sites.isNotEmpty ? sites.first.host : null);
  }

  Future<void> _pick() async {
    final files = await pickFiles(extensions: ['csv', 'tsv', 'txt']);
    if (files.isEmpty) return;
    final f = files.first;
    try {
      checkUpload(f.name, f.bytes.length);
    } on CleanerError catch (e) {
      setState(() => error = tr(e.message));
      return;
    }
    bytes = f.bytes;
    file = f.name;
    _run();
  }

  void _run([int? urlColumn]) {
    try {
      final r = cleanCsv(bytes!, knownDomains(widget.data, site ?? ''), needSpam: false, keepSpam: true, urlColumn: urlColumn);
      setState(() {
        result = r;
        error = null;
        askHeaders = [];
        picked.clear();
        da = pa = spam = null;
      });
    } on CleanerError catch (e) {
      setState(() {
        if (e.code == 'missing_columns' && e.headers.isNotEmpty) {
          askHeaders = e.headers;
          error = null;
        } else {
          error = e.code == 'missing_columns' && Words.lang == 'fr'
              ? '${tr('Missing columns')} : ${e.missing.map((m) => tr(m == 'backlink_url' ? 'URL' : 'spam score')).join(', ')}. ${tr('Headers found')} : ${e.headers.join(', ')}.'
              : tr(e.message);
        }
      });
    }
  }

  bool _matches(CleanRow r) => (da == null || (r.authority != null && r.authority! >= da!)) && (pa == null || (r.pageAuthority != null && r.pageAuthority! >= pa!)) && (spam == null || (r.spamScore != null && r.spamScore! <= spam!));
  bool _selectable(CleanRow r) => !r.flagged && _matches(r);

  Future<void> _add() async {
    final r = result!;
    final siteId = (ref.read(bootProvider)?.sites ?? const <Site>[]).firstWhere((s) => s.host == site).id;
    final nav = Navigator.of(context);
    final rows = [
      for (final i in picked.toList()..sort())
        {'url': r.rows[i].url, 'authority': r.rows[i].authority, 'page_authority': r.rows[i].pageAuthority, 'spam_score': r.rows[i].spamScore, 'stage': stage, 'rating': rating, 'owner': owner.trim().isEmpty ? null : owner.trim()},
    ];
    setState(() {
      busy = true;
      saveError = null;
    });
    final added = <int>[];
    var skipped = 0;
    ApiError? failed;
    // In batches, so a long list can't hit the limit on one request (comp-gaps.js saveCsvProspects).
    for (var at = 0; at < rows.length && failed == null; at += 2000) {
      try {
        final Object? a = await Api.instance.post('prospects', {'site_id': siteId, 'file': file, 'authority_label': r.authorityLabel, 'rows': rows.sublist(at, at + 2000 > rows.length ? rows.length : at + 2000)});
        added.addAll([for (final x in a.map['added'].list) ?x.map['id'].integer]);
        skipped += a.map['skipped'].list.length;
      } on ApiError catch (e) {
        failed = e;
      }
    }
    if (failed != null && added.isEmpty) {
      setState(() {
        busy = false;
        saveError = '${tr('Nothing was saved.')} ${tr(failed!.message)}';
      });
      return;
    }
    await reloadLinks(ref);
    if (!mounted) return;
    final ctx = nav.context;
    nav.pop();
    if (!ctx.mounted) return;
    if (failed != null) {
      toast(ctx, '${Fmt.n(added.length)} ${tr('saved')}. ${tr("The rest wasn't saved. Add them again.")}');
      return;
    }
    final n = added.length;
    final words = n > 0 ? '${Fmt.n(n)} ${tr(n == 1 ? 'link added to In consideration' : 'links added to In consideration')}' : tr('Nothing new');
    toast(ctx, '$words${skipped > 0 ? '. ${Fmt.n(skipped)} ${tr('skipped (one link per domain, no spam)')}' : ''}', action: n > 0 ? tr('Undo') : null, onAction: () async {
      try {
        for (var at = 0; at < added.length; at += 2000) {
          await Api.instance.post('prospects/remove', {'ids': added.sublist(at, at + 2000 > added.length ? added.length : at + 2000)});
        }
      } on ApiError catch (e) {
        if (ctx.mounted) toast(ctx, tr(e.message));
      }
      await reloadLinks(ref);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final r = result;
    final hosts = [for (final s in ref.watch(bootProvider)?.sites ?? const <Site>[]) s.host];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Filter a backlink CSV'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
        Note(tr('Prospects only: filters a CSV and adds the links you keep to In consideration. No rankings or link tracking.')),
        if (r == null) ...[
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: site,
            decoration: InputDecoration(labelText: tr('Prospects for')),
            items: [for (final h in hosts) DropdownMenuItem(value: h, child: Text(h))],
            onChanged: (v) => setState(() => site = v),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)), onPressed: site == null ? null : _pick, icon: const Icon(LucideIcons.filter, size: 18), label: Text(tr('choose a file'))),
          Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('SEMrush or Ubersuggest export, up to 10 MB.'), style: Theme.of(context).textTheme.bodySmall)),
          FormError(error),
          if (askHeaders.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: DropdownButtonFormField<int>(
                decoration: InputDecoration(labelText: tr('Which column holds the link?')),
                hint: Text(tr('Choose a column')),
                items: [for (var i = 0; i < askHeaders.length; i++) DropdownMenuItem(value: i, child: Text(askHeaders[i]))],
                onChanged: (v) {
                  if (v != null) _run(v);
                },
              ),
            ),
          const SizedBox(height: 12),
          for (final rule in [
            'Flags rows with spam score above 30 (shown, can\'t be added). Drops rows with no usable URL.',
            'Flags domains already in In consideration, Done or Links you didn\'t add.',
            'Nothing is added until you pick and confirm.',
          ])
            Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• ${tr(rule)}', style: TextStyle(fontSize: 13, color: c.text2))),
        ] else
          ..._result(context, r),
      ]),
      bottomNavigationBar: r == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(color: c.card, border: Border(top: BorderSide(color: c.line))),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Row(children: [
                    TextButton(onPressed: () => setState(() => result = null), child: Text(tr('Choose another file'))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton(
                        onPressed: picked.isEmpty || busy ? null : _add,
                        child: Text(picked.isEmpty ? tr('Add to In consideration') : '${tr('Add')} ${Fmt.n(picked.length)} ${tr('to In consideration')}', overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }

  List<Widget> _result(BuildContext context, CleanResult r) {
    final c = C.of(context);
    final matching = [for (var i = 0; i < r.rows.length; i++) if (_matches(r.rows[i])) i];
    final good = matching.where((i) => !r.rows[i].flagged).toList();
    picked.removeWhere((i) => !_matches(r.rows[i]));
    Widget stat(String label, int v) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr(label), style: TextStyle(fontSize: 12, color: c.text2)),
            Text(Fmt.n(v), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ]),
        );
    Widget numberBox(String label, int? v, void Function(int?) put) => Expanded(
          child: TextFormField(
            initialValue: v?.toString() ?? '',
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: tr(label)),
            onChanged: (x) => setState(() => put(int.tryParse(x.trim()))),
          ),
        );
    return [
      FormError(saveError),
      const SizedBox(height: 6),
      Row(children: [stat('Total', r.total), stat('Kept', r.kept), stat('Flagged as spam', r.removedSpam)]),
      const SizedBox(height: 6),
      Row(children: [stat('Left out', r.removedNoUrl), stat('Duplicates', r.duplicates), const Expanded(child: SizedBox())]),
      const SizedBox(height: 8),
      Text('$file · ${r.sourceLabel} · ${tr('for')} $site${r.unknownSpam > 0 ? ' · ${Fmt.n(r.unknownSpam)} ${tr('without spam score, kept as unknown')}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2)),
      if (r.kept == 0) Note(tr('No links left after filtering.')) else ...[
        const SizedBox(height: 12),
        Row(children: [numberBox('Authority at least', da, (v) => da = v), const SizedBox(width: 8), numberBox('Page authority at least', pa, (v) => pa = v)]),
        const SizedBox(height: 8),
        Row(children: [numberBox('Spam at most', spam, (v) => spam = v), const SizedBox(width: 8), const Expanded(child: SizedBox())]),
        const SizedBox(height: 6),
        Text('${Fmt.n(matching.length)} ${tr('of')} ${Fmt.n(r.rows.length)}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        Wrap(spacing: 4, children: [
          TextButton(onPressed: () => setState(() => picked..clear()..addAll(good)), child: Text('${tr('Select all good ones')} (${Fmt.n(good.length)})')),
          TextButton(onPressed: () => setState(() => picked..clear()..addAll(good.where((i) => r.rows[i].duplicateOf == null))), child: Text('${tr('Select new links only')} (${Fmt.n(good.where((i) => r.rows[i].duplicateOf == null).length)})')),
          TextButton(onPressed: () => setState(picked.clear), child: Text(tr('Clear'))),
        ]),
        Container(
          decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            for (final i in matching.take(200)) ...[
              if (i != matching.first) Divider(height: 1, color: c.line),
              () {
                final row = r.rows[i];
                return CheckboxListTile(
                  value: picked.contains(i),
                  onChanged: _selectable(row) ? (v) => setState(() => v == true ? picked.add(i) : picked.remove(i)) : null,
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: DomainLogo(row.domain, size: 24),
                  title: Text(bare(row.url), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5)),
                  subtitle: Wrap(spacing: 8, runSpacing: 2, children: [
                    Fact('DA', row.authority == null ? '—' : '${row.authority}'),
                    Fact('PA', row.pageAuthority == null ? '—' : '${row.pageAuthority}'),
                    Fact(tr('Spam score'), row.spamScore == null ? tr('unknown') : Fmt.n(row.spamScore, decimals: row.spamScore! % 1 == 0 ? 0 : 1)),
                    if (row.flagged) Pill(tr('Spam'), tone: Tone.bad),
                    if (row.duplicateOf != null) Pill(tr(dupWords[row.duplicateOf]!), tone: Tone.warn, icon: LucideIcons.copy),
                  ]),
                );
              }(),
            ],
            if (matching.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(tr('No links match these filters'))),
          ]),
        ),
        if (matching.length > 200) Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('First 200 shown; the Select buttons cover every kept row.'), style: Theme.of(context).textTheme.bodySmall)),
        const SizedBox(height: 16),
        Text(tr('For added links'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: stage,
          decoration: InputDecoration(labelText: tr('Status')),
          items: [for (final s in prospectStages) DropdownMenuItem(value: s.$1, child: Text(tr(s.$2)))],
          onChanged: (v) => stage = v ?? 'new',
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int?>(
          initialValue: rating,
          decoration: InputDecoration(labelText: tr('Rating')),
          items: [DropdownMenuItem(value: null, child: Text(tr('Not rated'))), for (final n in [5, 4, 3, 2, 1]) DropdownMenuItem(value: n, child: Text('$n'))],
          onChanged: (v) => rating = v,
        ),
        const SizedBox(height: 10),
        TextFormField(initialValue: owner, maxLength: 120, decoration: InputDecoration(labelText: tr('Owner'), counterText: ''), onChanged: (v) => owner = v),
      ],
    ];
  }
}
