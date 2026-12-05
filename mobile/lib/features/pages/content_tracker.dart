import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/models.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'common.dart';
import 'pages_list.dart';

/// Content → Content tracker (content-tracker.js): every published piece of my sites and whether it worked.
/// GET content/tracker, GET content/tracker/piece, POST content/tracker (track, stop with Undo, edit).

const _dateFrom = {'typed': 'Typed', 'page': 'From the page', 'sitemap': 'From the sitemap', 'archive': 'Wayback Machine', 'first_seen': 'First seen by the app'};
const _filters = [('', 'All pieces'), ('clicks', 'Bring clicks'), ('noclicks', 'No clicks yet'), ('leads', 'Bring leads'), ('top10', 'Top 10')];

bool _inTop10(Map<String, dynamic> r) => r.m('position').n('value') != null && r.m('position').n('value')! <= 10;
bool _pass(String f, Map<String, dynamic> r) => switch (f) {
      'clicks' => (r.n('clicks') ?? 0) > 0,
      'noclicks' => r['after_period'] != true && r.n('clicks') != null && r.n('clicks') == 0,
      'leads' => (r.n('leads') ?? 0) > 0,
      'top10' => _inTop10(r),
      _ => true,
    };

String _day(String? iso) => iso == null || iso.length < 10 || !Day.valid(iso.substring(0, 10)) ? '' : Fmt.day(iso.substring(0, 10));
String _short(String? iso) => iso == null || iso.length < 10 || !Day.valid(iso.substring(0, 10)) ? '' : Fmt.dayShort(iso.substring(0, 10));

/// Saves to the tracker, then asks the list again.
Future<Map<String, dynamic>> saveTracker(WidgetRef ref, Map<String, Object?> body) async {
  final saved = await Api.instance.post('content/tracker', body);
  await reload(ref, Req('content/tracker', daysQuery(ref)));
  return asMap(saved);
}

String positionWords(Map<String, dynamic> p) {
  if (p['from'] == 'check') return trf('Checked {day} · {tool}', {'day': _short(p.s('read_on')), 'tool': p.s('tool') ?? ''});
  return trf('Monthly · {day}', {'day': _short(p.s('read_on'))});
}

class ContentTrackerView extends ConsumerStatefulWidget {
  const ContentTrackerView({super.key});
  @override
  ConsumerState<ContentTrackerView> createState() => _ContentTrackerViewState();
}

class _ContentTrackerViewState extends ConsumerState<ContentTrackerView> {
  String _filter = '';
  String _q = '';
  SortState _sort = const SortState('published', true);
  final _busy = <String>{};

  @override
  Widget build(BuildContext context) {
    final req = Req('content/tracker', daysQuery(ref));
    final canEdit = ref.watch(accessProvider).canEdit('content');
    return Loaded(req, data: (raw) {
      final d = asMap(raw);
      if (d.m('gsc').s('state') == 'no_sites') return Empty(tr('No site yet'), detail: tr('Add a site to see its data.'));
      final items = d.ms('items');
      final add = canEdit ? () => _openAdd(context) : null;
      final suggestions = canEdit ? d.ms('suggestions') : const <Map<String, dynamic>>[];
      if (items.isEmpty) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Empty(tr('No published piece tracked yet'), detail: tr('Articles show here once the page reader has read your site and found their publish date. You can also add any page.'),
              action: add == null ? null : tr('Add a page'), onAction: add, icon: LucideIcons.newspaper),
          if (suggestions.isNotEmpty) _suggestions(context, suggestions),
        ]);
      }
      final s = d.m('summary');
      final counts = <String, num>{
        '': s.n('pieces') ?? items.length, 'clicks': s.n('with_clicks') ?? 0, 'noclicks': items.where((r) => _pass('noclicks', r)).length,
        'leads': s.n('with_leads') ?? 0, 'top10': s.n('top10') ?? 0,
      };
      final missing = [if (d.m('gsc').s('state') != 'ok') tr('Search Console'), if (d.m('ga4').s('state') != 'ok') tr('Google Analytics')];
      final many = ref.watch(siteProvider) == null;
      var rows = items.where((r) => _pass(_filter, r)).where((r) => _q.isEmpty || '${r.s('title')} ${r.s('path')} ${r.s('query')}'.toLowerCase().contains(_q.toLowerCase())).toList();
      rows = _sorted(rows);
      final w = ref.watch(periodProvider).window(ref.watch(lastDayProvider));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (missing.isNotEmpty)
          NoteBox(trf('{names}: not connected, so some numbers show —.', {'names': missing.join(', ')}), sev: Sev.warn, action: tr('Connect'), onAction: () => context.go('/more/settings')),
        ChipRow(items: [for (final f in _filters) ChipItem(f.$1, tr(f.$2), count: counts[f.$1])], selected: _filter, onSelect: (v) => setState(() => _filter = v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(children: [
            Expanded(child: SearchField(hint: tr('Search content'), onChanged: (v) => setState(() => _q = v.trim()))),
            const SizedBox(width: 8),
            SortButton(
              options: const [
                SortOption('published', 'Published'), SortOption('position', 'Google position', descending: false), SortOption('sessions', 'Visits'),
                SortOption('clicks', 'Google clicks'), SortOption('avg_position', 'Avg. position', descending: false), SortOption('leads', 'Leads'), SortOption('title', 'Content', descending: false),
              ],
              value: _sort,
              onChanged: (v) => setState(() => _sort = v),
            ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${tr(_filters.firstWhere((f) => f.$1 == _filter).$2)} · ${Fmt.n(rows.length)}', style: Theme.of(context).textTheme.titleMedium),
                Text('${Fmt.range(w.from, w.to)} · ${tr('from the publish date')}', style: TextStyle(fontSize: 12, color: C.of(context).muted)),
              ]),
            ),
            if (add != null) OutlinedButton.icon(onPressed: add, icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add a page'))),
          ]),
        ),
        GrowingList<Map<String, dynamic>>(items: rows, empty: Empty(tr('No piece matches.'), icon: LucideIcons.searchX), row: (ctx, r, _) => _row(ctx, r, many)),
        Quiet(tr('A lead counts on the page the visit landed on. Position: your rank check when the query is a tracked keyword, else Search Console\'s average over 28 days.'), padding: const EdgeInsets.fromLTRB(16, 0, 16, 12)),
        if (suggestions.isNotEmpty) _suggestions(context, suggestions),
      ]);
    });
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> rows) {
    num? val(Map<String, dynamic> r) => _sort.id == 'position' ? r.m('position').n('value') : r.n(_sort.id);
    return [...rows]..sort((a, b) {
        if (_sort.id == 'published' || _sort.id == 'title') {
          final x = _sort.id == 'title' ? '${a.s('title') ?? ''} ${a.s('path')}'.toLowerCase() : a.s('published') ?? '';
          final y = _sort.id == 'title' ? '${b.s('title') ?? ''} ${b.s('path')}'.toLowerCase() : b.s('published') ?? '';
          if (x.isEmpty != y.isEmpty) return x.isEmpty ? 1 : -1;
          return _sort.descending ? y.compareTo(x) : x.compareTo(y);
        }
        final x = val(a), y = val(b);
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return _sort.descending ? y.compareTo(x) : x.compareTo(y);
      });
  }

  Widget _row(BuildContext context, Map<String, dynamic> r, bool many) {
    final c = C.of(context);
    final p = r.m('position');
    final pos = p.isEmpty ? '—' : (p.n('value') != null ? Fmt.pos(p.n('value')) : trf('Not in top {n}', {'n': Fmt.n(p.n('out_of') ?? 100)}));
    String n(String k) => r.n(k) == null ? '—' : Fmt.n(r.n(k));
    return RowTile(
      leading: PageThumb(r.s('url') ?? '', size: 44),
      title: Text(r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? '', maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Text([
        '${many ? r.s('host') ?? '' : ''}${r.s('path')}',
        if (r.s('published') != null) '${tr('Published')} ${_day(r.s('published'))}',
      ].join(' · '), maxLines: 2, overflow: TextOverflow.ellipsis),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        BigNumber(pos, muted: p.isEmpty || p.n('value') == null),
        Text(tr('Google position'), style: TextStyle(fontSize: 11.5, color: c.muted)),
      ]),
      below: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(LucideIcons.target, size: 14, color: c.muted),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              r.s('query') == null ? tr('Pick a query') : '${r.s('query')}${r.s('query_from') == 'search_console' ? ' · ${tr('Suggested')}' : ''}',
              style: TextStyle(fontSize: 13, color: r.s('query') == null ? c.blueText : c.text2, fontWeight: FontWeight.w500),
            ),
          ),
        ]),
        const SizedBox(height: 4),
        Wrap(spacing: 10, runSpacing: 2, children: [
          for (final (label, k) in [('Visits', 'sessions'), ('Google clicks', 'clicks'), ('Avg. position', 'avg_position'), ('Leads', 'leads')])
            Text.rich(TextSpan(children: [
              TextSpan(text: '${tr(label)} ', style: TextStyle(color: c.muted)),
              TextSpan(text: k == 'avg_position' && r.n(k) != null ? Fmt.n((r.n(k)! * 10).round() / 10, decimals: 1) : n(k), style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
            ]), style: const TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()])),
        ]),
      ]),
      onTap: () => context.push('/pages/content-piece?site=${r.i('site_id')}&page=${Uri.encodeComponent(r.s('path') ?? '')}'),
    );
  }

  Widget _suggestions(BuildContext context, List<Map<String, dynamic>> list) {
    final many = ref.watch(siteProvider) == null;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead('${tr('New pages found')} · ${Fmt.n(list.length)}'),
        Quiet(tr('Dated in the last 90 days, not tracked yet'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 6)),
        for (final s in list)
          RowTile(
            leading: PageThumb(s.s('url') ?? '', size: 36),
            title: Text(s.s('title')?.isNotEmpty == true ? s.s('title')! : s.s('path') ?? ''),
            sub: Text('${many ? s.s('host') ?? '' : ''}${s.s('path')} · ${_day(s.s('published'))} · ${tr(_dateFrom[s.s('published_from')] ?? '')}'),
            trailing: OutlinedButton.icon(
              icon: const Icon(LucideIcons.plus, size: 16),
              label: Text(tr('Track')),
              onPressed: _busy.contains('${s.i('site_id')}|${s.s('path')}')
                  ? null
                  : () async {
                      final key = '${s.i('site_id')}|${s.s('path')}';
                      setState(() => _busy.add(key));
                      try {
                        final saved = await saveTracker(ref, {'site_id': s.i('site_id'), 'page': s.s('path'), 'removed': false});
                        if (context.mounted) toast(context, trf('Tracking {page}', {'page': saved.s('path') ?? s.s('path')}));
                      } on ApiError catch (e) {
                        if (context.mounted) toast(context, tr(e.message));
                      } finally {
                        if (mounted) setState(() => _busy.remove(key));
                      }
                    },
            ),
          ),
      ]),
    );
  }

  Future<void> _openAdd(BuildContext context) async {
    final sites = ref.read(bootProvider)?.sites ?? const <Site>[];
    final picked = ref.read(siteProvider);
    var siteId = picked ?? (sites.isEmpty ? null : sites.first.id);
    final page = TextEditingController(), query = TextEditingController();
    String? published;
    String? error;
    var busy = false;
    final done = await openSheet<String>(context, title: tr('Track a page'), builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          final c = C.of(ctx);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Any page of your site: an article, a guide, a service page.'), style: TextStyle(color: c.text2)),
            const SizedBox(height: 12),
            if (picked == null)
              DropdownButtonFormField<int>(
                initialValue: siteId,
                decoration: InputDecoration(labelText: tr('Site')),
                items: [for (final s in sites) DropdownMenuItem(value: s.id, child: Text(s.host))],
                onChanged: (v) => set(() => siteId = v),
              ),
            if (picked == null) const SizedBox(height: 12),
            TextField(controller: page, autofocus: true, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(labelText: '${tr('Page address')} *', hintText: '/guide-2026/')),
            const SizedBox(height: 12),
            TextField(controller: query, decoration: InputDecoration(labelText: tr('Target query'), hintText: tr('Optional: Search Console suggests one'))),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
              icon: const Icon(LucideIcons.calendar, size: 16),
              label: Text(published == null ? tr('Published') : Fmt.day(published!)),
              onPressed: () async {
                final d = await showDatePicker(context: ctx, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: DateTime.now());
                if (d != null) set(() => published = Day.iso(d));
              },
            ),
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Left empty, the date the app finds is used.'), style: TextStyle(fontSize: 12.5, color: c.muted))),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(error!, style: TextStyle(color: c.down))),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (page.text.trim().isEmpty) {
                        set(() => error = tr('Say which page.'));
                        return;
                      }
                      set(() {
                        busy = true;
                        error = null;
                      });
                      try {
                        final saved = await saveTracker(ref, {
                          'site_id': siteId, 'page': page.text.trim(), 'removed': false,
                          if (query.text.trim().isNotEmpty) 'target_query': query.text.trim(),
                          'published_on': ?published,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, saved.s('path') ?? page.text.trim());
                      } on ApiError catch (e) {
                        set(() {
                          busy = false;
                          error = tr(e.message);
                        });
                      }
                    },
              child: Text(tr('Track')),
            ),
          ]);
        }));
    if (done != null && context.mounted) toast(context, trf('Tracking {page}', {'page': done}));
  }
}

/// One tracked piece: its numbers, month by month, and what's tracked (query, publish date, title) to change.
/// `/pages/content-piece?site=<site id>&page=<path>`
class ContentPieceScreen extends ConsumerStatefulWidget {
  const ContentPieceScreen({super.key, required this.siteId, required this.page});
  final int siteId;
  final String page;
  @override
  ConsumerState<ContentPieceScreen> createState() => _ContentPieceScreenState();
}

class _ContentPieceScreenState extends ConsumerState<ContentPieceScreen> {
  final _query = TextEditingController(), _title = TextEditingController();
  String? _published;
  bool _filled = false, _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final listReq = Req('content/tracker', daysQuery(ref));
    final canEdit = ref.watch(accessProvider).canEdit('content');
    return Loaded(listReq, data: (raw) {
      final items = asMap(raw).ms('items');
      final r = items.where((x) => x.i('site_id') == widget.siteId && x.s('path') == widget.page).firstOrNull;
      if (r == null) return Scaffold(appBar: AppBar(), body: Empty(tr('No piece matches.'), icon: LucideIcons.searchX));
      if (!_filled) {
        _filled = true;
        _query.text = r['query_from'] == 'typed' ? r.s('query') ?? '' : '';
        _title.text = r['title_from'] == 'typed' ? r.s('title') ?? '' : '';
        _published = r['published_from'] == 'typed' ? r.s('published') : null;
      }
      final pieceReq = Req('content/tracker/piece', {'site_id': widget.siteId, 'page': widget.page, 'query': r.s('query')});
      final c = C.of(context);
      final p = r.m('position');
      final w = ref.watch(periodProvider).window(ref.watch(lastDayProvider));
      String n(String k) => r.n(k) == null ? '—' : Fmt.n(r.n(k));
      return DetailPage(
        title: r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? '',
        sub: LinkText(r.s('url') ?? '', text: '${r.s('host')}${r.s('path')} ↗'),
        bottom: Row(children: [
          if (canEdit) ...[
            Expanded(
              child: FilledButton(
                onPressed: _busy ? null : () => _save(r),
                child: Text(tr('Save')),
              ),
            ),
            const SizedBox(width: 8),
          ],
          if (ref.watch(accessProvider).canEdit('tasks'))
            IconButton.outlined(
              tooltip: tr('New task'),
              icon: const Icon(LucideIcons.squareCheck, size: 18),
              onPressed: () => showNewTask(context, ref, siteId: widget.siteId,
                  title: trf('Rework {title}', {'title': r.s('title')?.isNotEmpty == true ? r.s('title')! : r.s('path') ?? ''}),
                  about: TaskAbout(pages: [r.s('url') ?? ''], keywords: [?r.s('query')], main: 'page')),
            ),
          if (canEdit) ...[
            const SizedBox(width: 8),
            TextButton(style: TextButton.styleFrom(foregroundColor: c.down), onPressed: _busy ? null : () => _stop(r), child: Text(tr('Stop tracking'))),
          ],
          if (!canEdit) Expanded(child: OutlinedButton(onPressed: () => openLink(r.s('url') ?? ''), child: Text(tr('Open page')))),
        ]),
        children: [
          Panel(child: Column(children: [
            FactRow(tr('Published'), Text(r.s('published') == null ? '—' : '${_day(r.s('published'))} · ${tr(_dateFrom[r.s('published_from')] ?? '')}')),
            FactRow(
              tr('Google position'),
              p.isEmpty
                  ? const Text('—')
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(p.n('value') != null ? Fmt.pos(p.n('value')) : trf('Not in top {n}', {'n': Fmt.n(p.n('out_of') ?? 100)}), style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (p.s('via') != null) Text('${tr('via')} ${p.s('via')}', style: TextStyle(fontSize: 12, color: c.muted)),
                      Text(positionWords(p), style: TextStyle(fontSize: 12, color: c.muted)),
                    ]),
            ),
            FactRow(tr('Visits'), Text(n('sessions'))),
            FactRow(tr('Google clicks'), Text(n('clicks'))),
            FactRow(tr('Avg. position'), Text(r.n('avg_position') == null ? '—' : Fmt.n((r.n('avg_position')! * 10).round() / 10, decimals: 1))),
            FactRow(tr('Leads'), Text(n('leads'))),
            Quiet(trf('Numbers for {period}, counted from {day}.', {'period': Fmt.range(w.from, w.to), 'day': r.s('counted_from') == null ? '—' : _day(r.s('counted_from'))})),
          ])),
          Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Month by month')),
            Loaded(pieceReq, blocks: 1, data: (pr) {
              final piece = asMap(pr);
              final months = piece.ms('months');
              final first = months.indexWhere((m) => m['position'] != null || m['clicks'] != null || m['sessions'] != null);
              final shown = first < 0 ? <Map<String, dynamic>>[] : months.sublist(first).reversed.toList();
              if (shown.isEmpty) return Quiet(tr('No Search Console or Analytics data for this page yet.'));
              return Column(children: [
                for (final m in shown)
                  RowTile(
                    title: Text(_month(m.s('month'))),
                    below: Wrap(spacing: 10, children: [
                      for (final (label, k) in [('Position', 'position'), ('Google clicks', 'clicks'), ('Visits', 'sessions'), ('Leads', 'leads')])
                        Text.rich(TextSpan(children: [
                          TextSpan(text: '${tr(label)} ', style: TextStyle(color: c.muted)),
                          TextSpan(text: m.n(k) == null ? '—' : (k == 'position' ? Fmt.pos(m.n(k)) : Fmt.n(m.n(k))), style: const TextStyle(fontWeight: FontWeight.w600)),
                          if (k == 'position' && m.s('via') != null && m.n('position') != null) TextSpan(text: ' ${tr('via')}', style: TextStyle(color: c.muted)),
                        ]), style: const TextStyle(fontSize: 12.5)),
                    ]),
                  ),
              ]);
            }),
          ])),
          if (canEdit)
            Panel(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SubHead(compact: true, tr('What you track'), padding: const EdgeInsets.fromLTRB(0, 10, 0, 8)),
                TextField(controller: _query, decoration: InputDecoration(labelText: tr('Target query'), hintText: r['query_from'] == 'search_console' ? r.s('query') : tr('Type or pick a search'))),
                Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr("Left empty, Search Console's top search for the page is used."), style: TextStyle(fontSize: 12.5, color: c.muted))),
                Loaded(pieceReq, blocks: 0, data: (pr) {
                  final ch = asMap(pr).m('choices');
                  final sc = ch.ms('search_console');
                  final others = [...ch.l('tasks'), ...ch.l('keywords')].map((x) => '$x').where((q) => !sc.any((s) => s.s('query') == q)).toSet().toList();
                  if (sc.isEmpty && others.isEmpty) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (sc.isNotEmpty) Text(tr('Searches that bring it'), style: TextStyle(fontSize: 12.5, color: c.muted)),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final s in sc.take(5))
                          ActionChip(label: Text('${s.s('query')} · ${Fmt.n(s.n('clicks'))}'), onPressed: () => setState(() => _query.text = s.s('query') ?? '')),
                        for (final q in others.take(6)) ActionChip(label: Text(q), onPressed: () => setState(() => _query.text = q)),
                      ]),
                    ]),
                  );
                }),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  icon: const Icon(LucideIcons.calendar, size: 16),
                  label: Text(_published == null ? tr('Published') : '${tr('Published')}: ${Fmt.day(_published!)}'),
                  onPressed: () async {
                    final d = await showDatePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime.now().add(const Duration(days: 365)), initialDate: _published != null ? Day.parse(_published!) : DateTime.now());
                    if (d != null) setState(() => _published = Day.iso(d));
                  },
                ),
                if (_published != null) TextButton(onPressed: () => setState(() => _published = null), child: Text(tr('Clear'))),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    r.s('published') != null && r['published_from'] != 'typed'
                        ? trf('Found: {day}, {from}. Type a date to change it.', {'day': _day(r.s('published')), 'from': tr(_dateFrom[r.s('published_from')] ?? '').toLowerCase()})
                        : tr('Left empty, the date the app finds is used.'),
                    style: TextStyle(fontSize: 12.5, color: c.muted),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(controller: _title, decoration: InputDecoration(labelText: tr('Title'), hintText: r['title_from'] == 'typed' ? '' : (r.s('title') ?? r.s('path')))),
                if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: c.down))),
              ]),
            ),
        ],
      );
    });
  }

  String _month(String? m) {
    if (m == null || m.length < 7) return m ?? '';
    final d = '$m-01';
    if (!Day.valid(d)) return m;
    final s = Fmt.day(d); // "1 Nov 2026" → "Nov 2026"
    return s.substring(s.indexOf(' ') + 1);
  }

  Future<void> _save(Map<String, dynamic> r) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await saveTracker(ref, {'site_id': r.i('site_id'), 'page': r.s('path'), 'target_query': _query.text.trim(), 'published_on': _published ?? '', 'title': _title.text.trim()});
      ref.invalidate(apiGet(Req('content/tracker/piece', {'site_id': widget.siteId, 'page': widget.page, 'query': r.s('query')})));
      if (!mounted) return;
      toast(context, tr('Saved'));
      _filled = false;
      if (context.canPop()) context.pop();
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop(Map<String, dynamic> r) async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final listReq = Req('content/tracker', daysQuery(ref));
    try {
      await saveTracker(ref, {'site_id': r.i('site_id'), 'page': r.s('path'), 'removed': true});
      if (!mounted) return;
      if (context.canPop()) context.pop();
      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
        content: Text(trf('Stopped tracking {page}', {'page': r.s('path')})),
        action: SnackBarAction(label: tr('Undo'), onPressed: () async {
          try {
            await Api.instance.post('content/tracker', {'site_id': r.i('site_id'), 'page': r.s('path'), 'removed': false});
            container.invalidate(apiGet(listReq));
          } on ApiError catch (e) {
            messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
          }
        }),
      ));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
