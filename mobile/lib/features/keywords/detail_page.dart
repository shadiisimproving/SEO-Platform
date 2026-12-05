import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/access.dart';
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
import '../common/note_sheet.dart';
import '../common/task_sheet.dart';
import 'kw_common.dart';
import 'kw_places.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';

/// A keyword's details (the web's keyword side panel, keywords-real.js paintPanel): its numbers, the position over time
/// (upside down: 1 at the top) with what was done, the other pages ranking, each tool's last result with Refresh, other
/// places, the history of checks, the competitors on that results page (purple, a tap opens them), the AI Overview,
/// and Task, Note, Stop following (with Undo).
class KeywordDetailPage extends ConsumerStatefulWidget {
  const KeywordDetailPage({super.key, required this.keywordId, required this.siteId, required this.engine});
  final int keywordId;
  final int siteId;
  final String engine;
  @override
  ConsumerState<KeywordDetailPage> createState() => _KeywordDetailPageState();
}

class _KeywordDetailPageState extends ConsumerState<KeywordDetailPage> {
  int _span = 90;
  String? _line; // tool|location|depth of the history shown
  final Set<String> _hidden = {};
  final Set<String> _recentAsked = {};

  Req get _req => Req('rankings/${widget.keywordId}', {'site_id': widget.siteId, 'engine': widget.engine});

  @override
  Widget build(BuildContext context) {
    ref.listen(kwChangedProvider, (_, _) => reload(ref, _req));
    final v = ref.watch(apiGet(_req));
    return v.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => Scaffold(appBar: AppBar(), body: const Loading(blocks: 4)),
      error: (e, _) => Scaffold(appBar: AppBar(), body: Failed(e, onRetry: () => ref.invalidate(apiGet(_req)))),
      data: (d) => _page(context, d.map),
    );
  }

  Widget _page(BuildContext context, Map<String, Object?> d) {
    final c = C.of(context);
    final row = KwRow(d['row'].map);
    final e = d['engine'].str ?? widget.engine;
    final view = row.view(e);
    final access = ref.watch(accessProvider);
    final place = row.country.isNotEmpty ? countryName(row.country) : tr('Any country');
    final own = ownTool[e];
    final rivals = ref.watch(apiGet(Req('competitors', {'site_id': widget.siteId}))).value;
    final rivalIds = {for (final r in rivals.map['competitors'].list) (r.map['host'].str ?? ''): r.map['id'].integer};
    return DetailPage(
      title: row.keyword,
      sub: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        BrandLogo(e, size: 14),
        Text('${engineName(e)} · $place · ${tr('Desktop')}'),
        if (row.country.isNotEmpty) Flag(row.country),
        if (ref.watch(siteProvider) == null) Text('· ${row.site}'),
      ]),
      actions: [
        IconButton(tooltip: tr('Add a note'), icon: const Icon(LucideIcons.stickyNote), onPressed: () => showAddNote(context, ref, NoteAbout('keyword', keyword: row.keyword, siteId: row.siteId, label: '“${row.keyword}”'))),
      ],
      bottom: Row(children: [
        if (access.canEdit('tasks')) Expanded(child: FilledButton.icon(icon: const Icon(LucideIcons.plus, size: 16), onPressed: () => _task(row, e, view), label: Text(tr('Task')))),
        if (access.canEdit('tasks') && access.canEdit('keywords')) const SizedBox(width: 10),
        if (access.canEdit('keywords')) Expanded(child: OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44), foregroundColor: c.down), icon: const Icon(LucideIcons.eyeOff, size: 16), onPressed: () => _stop(row), label: Text(tr('Stop following')))),
      ]),
      children: [
        const RunTray(),
        Panel(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(children: [
            FactRow(tr('Position'), Row(children: [
              Text(posText(view.main), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(width: 8),
              if (view.change != null) Change(view.change),
              if (view.main != null) Padding(padding: const EdgeInsets.only(left: 8), child: Text('${tr('${view.main!['tool']}')} · ${ageWords(view.main!['age_days'].number)}', style: TextStyle(fontSize: 12, color: c.text2))),
            ])),
            if (own != null)
              FactRow(tr(own), Text(view.own == null ? '—' : '${dec1(view.own)} ${tr('average')}${e == 'google' && row.ownCountry != null ? ' · ${tr('in its country')} ${dec1(row.ownCountry!['position'].number)}' : ''}')),
            FactRow(tr('Ranking now'), view.main?['url'] == null ? const Text('—') : PageLinkText(view.main!['url'].str!, label: pageLabel(view.main!['url'].str), size: 13.5)),
            if (e == 'google' && row.gscPage != null) FactRow(tr('Most shown in Search Console'), PageLinkText(row.gscPage!, label: pageLabel(row.gscPage), size: 13.5)),
            FactRow(tr('Volume'), _volume(context, row)),
            if (row.impressionsOf(e) != null) FactRow(tr('Impressions (28 days)'), Text(Fmt.n(row.impressionsOf(e)))),
          ]),
        ),
        _timeline(context, row, view, d),
        ..._otherPages(context, row),
        SubHead(padding: kwHeadPad, '${tr('Results')} · $place'),
        _results(context, row, e, view, d, access),
        if (view.notRanked && access.canSpend())
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Align(alignment: Alignment.centerLeft, child: OutlinedButton.icon(icon: const Icon(LucideIcons.searchCode, size: 16), onPressed: () => _deeper(row, e, view, d), label: Text(tr('Check deeper'))))),
        SubHead(padding: kwHeadPad, '${tr('Other locations')}${view.away.isNotEmpty ? ' · ${tr('not compared with')} $place' : ''}'),
        if (view.away.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('None yet'), style: TextStyle(color: c.muted)))
        else
          Panel(
            child: Column(children: [
              for (final a in view.away)
                ListTile(
                  leading: BrandLogo(a['tool'].str ?? '', size: 18),
                  title: Row(children: [Flag(a['location'].str), const SizedBox(width: 6), Flexible(child: Text(countryName(a['location'].str)))]),
                  trailing: Text('${posText(a)} · ${ageWords(a['age_days'].number)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
            ]),
          ),
        ..._history(context, d),
        SubHead(padding: kwHeadPad, tr('Competitors on this page')),
        _competitors(context, d, rivalIds),
        if (e == 'google') ...[
          SubHead(padding: kwHeadPad, tr('AI Overview')),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Align(alignment: Alignment.centerLeft, child: AioTag(row.aiState, full: true))),
        ],
        SubHead(padding: kwHeadPad, tr('All results')),
        _checks(context, d),
      ],
    );
  }

  Widget _volume(BuildContext context, KwRow row) {
    final c = C.of(context);
    final v = row.volume;
    if (v == null) return Text(tr("No search volume yet. Add a file or get Bing's in Volumes."), style: TextStyle(color: c.text2, fontSize: 13));
    String month(String? m) => m == null || m.length < 7 ? '' : Fmt.dayShort('$m-15').split(' ').last;
    final src = '${v['source'] == 'bing' ? tr('Bing searches') : trf('From file: {name}', {'name': v['name'].str ?? ''})}${v['month'] != null ? ' · ${month(v['month'].str)} ${v['month'].str!.substring(0, 4)}' : ''}';
    final months = v['months'].list;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('${Fmt.n(v['searches'].number)} · $src'),
      if (months.length > 1) Text(months.map((m) => '${m.map['month']} ${Fmt.n(m.map['searches'].number)}').join(' · '), style: TextStyle(fontSize: 12, color: c.muted)),
    ]);
  }

  // ---- Position over time, with what was done ---------------------------------------------------------------------
  static const _kinds = {'link': 'Bought link', 'found': 'Backlink found', 'edit': 'Page edit', 'task': 'Task done', 'boost': 'Boost URL', 'google': 'Google update'};

  Widget _timeline(BuildContext context, KwRow row, KwView view, Map<String, Object?> d) {
    final c = C.of(context);
    final src = ref.watch(rankSourceProvider);
    final to = Day.iso(DateTime.now());
    final from = Day.add(to, -_span);
    final pages = [?row.page, ?view.main?['url'].str];
    final req = Req('rankings/${widget.keywordId}/timeline', {'site_id': widget.siteId, 'from': from, 'to': to, if (pages.isNotEmpty) 'page': pages});
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SubHead(padding: kwHeadPad, tr('Position over time')),
      Seg<String>(items: [('gsc', tr('Search Console')), ('checks', tr('Our checks'))], value: src, onChanged: (v) => ref.read(rankSourceProvider.notifier).set(v)),
      Seg<int>(items: [(90, tr('3 months')), (180, tr('6 months')), (365, tr('12 months'))], value: _span, onChanged: (v) => setState(() => _span = v)),
      Loaded(req, blocks: 1, data: (t) {
        final tl = t.map;
        List<(String, num?)> series;
        if (src == 'gsc') {
          series = [for (final p in tl['series'].list) (p.map['day'].str ?? '', p.map['p'].number)];
        } else {
          final line = _shownLine(d);
          series = [
            for (final p in line?['points'].list ?? const <Object?>[])
              if (p.map['suspect'] != true && (p.map['at'].str ?? '').substring(0, 10).compareTo(tl['from'].str ?? '') >= 0) ((p.map['at'].str ?? '').substring(0, 10), p.map['p'].number),
          ];
        }
        final known = series.where((x) => x.$2 != null).toList();
        final markers = [for (final m in tl['markers'].list) m.map].where((m) => !_hidden.contains(m['kind'])).toList();
        final bands = [for (final b in tl['bands'].list) b.map].where((b) => !_hidden.contains(b['kind'])).toList();
        final undated = _hidden.contains('link') ? const <Object?>[] : tl['undated'].list;
        final kinds = _kinds.keys.where((k) => tl['markers'].list.any((m) => m.map['kind'] == k) || tl['bands'].list.any((b) => b.map['kind'] == k) || (k == 'link' && tl['undated'].list.isNotEmpty)).toList();
        final lead = known.length > 1 ? (first: known.first, last: known.last) : null;
        final moved = lead == null ? null : lead.first.$2!.round() - lead.last.$2!.round();
        final all = [...markers.map((m) => (m, false)), ...bands.map((b) => (b, true))]..sort((a, b) => (b.$1['day'].str ?? '').compareTo(a.$1['day'].str ?? ''));
        final urlLines = [for (final l in tl['url_lines'].list) l.map].where((l) => l['points'].list.isNotEmpty && !(l['url'].str ?? '').contains('?')).toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (lead != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(Fmt.n(lead.last.$2!.round().clamp(1, 1000)), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                if (moved != null && moved != 0) Change(moved),
                Text(
                  '${trf('{a} ({d1}) → {b} ({d2})', {'a': dec1(lead.first.$2), 'd1': Fmt.dayShort(lead.first.$1), 'b': dec1(lead.last.$2), 'd2': Fmt.dayShort(lead.last.$1)})}${src == 'gsc' ? ' · ${tl['scope'] == 'all' ? tr('all countries') : countryName(row.country)}${tl['weekly'] == true ? ' · ${tr('weekly averages')}' : ''}' : ''}',
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ]),
            ),
          if (known.length >= 2)
            Panel(
              padding: const EdgeInsets.fromLTRB(4, 12, 12, 8),
              child: Column(children: [
                PosChart(
                  points: series,
                  dots: src != 'gsc',
                  semantic: '${tr('Position over time')}: ${Fmt.dayShort(known.first.$1)} ${dec1(known.first.$2)}, ${Fmt.dayShort(known.last.$1)} ${dec1(known.last.$2)}',
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 30, top: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text(Fmt.dayShort(series.first.$1), style: TextStyle(fontSize: 11, color: c.muted)),
                    Text(tr('1 = top. One dot per check.').split('.').first, style: TextStyle(fontSize: 11, color: c.muted)),
                    Text(Fmt.dayShort(series.last.$1), style: TextStyle(fontSize: 11, color: c.muted)),
                  ]),
                ),
              ]),
            )
          else
            Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: NoteLine(tr(src == 'gsc' ? 'No Search Console impressions for this keyword in this period.' : 'Our checks started on 11 Nov 2026: too few to draw yet.'))),
          if (src == 'gsc' && urlLines.length >= 2)
            Panel(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PanelHead(tr('Position by page')),
                for (final l in urlLines)
                  FactRow(pageLabel(l['url'].str), Text(l['impressions'] != null ? '${Fmt.n(l['impressions'].number)} ${tr('impr.')}' : '')),
              ]),
            ),
          SubHead(padding: kwHeadPad, tr('What we did')),
          if (kinds.isNotEmpty)
            ChipRow(
              items: [for (final k in kinds) ChipItem(k, tr(_kinds[k]!), leading: Icon(_hidden.contains(k) ? LucideIcons.eyeOff : LucideIcons.eye, size: 15))],
              selected: '',
              onSelect: (k) => setState(() => _hidden.contains(k) ? _hidden.remove(k) : _hidden.add(k)),
            ),
          if (all.isEmpty && undated.isEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('Nothing logged for this keyword in this period: bought links, page edits, finished tasks, boosts.'), style: TextStyle(fontSize: 13, color: c.muted)))
          else
            Panel(
              child: Column(children: [
                for (final x in all) _markRow(context, x.$1, x.$2),
                for (final u in undated)
                  ListTile(
                    dense: true,
                    title: Text(u.map['text'].str ?? ''),
                    subtitle: Text('${tr('No date')} · ${tr('Bought link')}${u.map['placed'] != null ? ' · ${u.map['placed']}' : ''}'),
                  ),
              ]),
            ),
        ]);
      }),
    ]);
  }

  Widget _markRow(BuildContext context, Map<String, Object?> m, bool band) {
    final c = C.of(context);
    final kind = m['kind'].str ?? '';
    final words = switch (kind) {
      'link' || 'found' => '${m['text'] ?? ''}${(m['count'].integer ?? 1) > 1 ? ' +${(m['count'].integer ?? 1) - 1}' : ''}${m['detail'] != null ? ' · ${m['detail']}' : ''}',
      'edit' => '${tr('Changed')}: ${m['text'] ?? ''}',
      'google' || 'boost' => '${m['kind'] == 'google' ? googleUpdateName('${m['text'] ?? ''}') : m['text'] ?? m['url'] ?? ''} · ${m['rolling'] == true ? tr('still rolling out') : '${tr('until')} ${m['end'] == null ? '' : Fmt.dayShort(m['end'].str!.substring(0, 10))}'}',
      _ => '${m['text'] ?? ''}',
    };
    final day = m['day'].str;
    return ListTile(
      dense: true,
      minTileHeight: 44,
      leading: SizedBox(width: 52, child: Text(day == null ? '' : Fmt.dayShort(day.substring(0, 10)), style: TextStyle(fontSize: 12, color: c.muted))),
      title: Text(words, style: const TextStyle(fontSize: 13.5)),
      subtitle: Text(tr(_kinds[kind] ?? kind), style: TextStyle(fontSize: 12, color: c.text2)),
      onTap: m['url'] != null && (kind == 'link' || kind == 'found' || kind == 'google') ? () => _open(m['url'].str!) : null,
    );
  }

  void _open(String url) => openLink(url);

  List<Widget> _otherPages(BuildContext context, KwRow row) {
    final others = row.otherPages;
    if (!row.twoPages || others.isEmpty) return const [];
    final c = C.of(context);
    return [
      SubHead(padding: kwHeadPad, '${tr('Other pages ranking')} · ${Fmt.n(others.length)}'),
      Panel(
        child: Column(children: [
          for (final p in others)
            ListTile(
              title: PageLinkText(p['url'].str ?? '', label: pageLabel(p['url'].str), size: 13.5),
              trailing: Text([if (p['position'] != null) '#${Fmt.n(p['position'].number)}', if (p['impressions'] != null) '${Fmt.n(p['impressions'].number)} ${tr('impr.')}'].join(' · '), style: TextStyle(fontSize: 12.5, color: c.text2)),
            ),
        ]),
      ),
    ];
  }

  // ---- each tool's last result, with its own Refresh -------------------------------------------------------------------
  Widget _results(BuildContext context, KwRow row, String e, KwView view, Map<String, Object?> d, Access access) {
    final c = C.of(context);
    final latest = <String, Map<String, Object?>>{};
    if (view.main != null) latest['${view.main!['tool']}'] = view.main!;
    for (final x in view.others) {
      latest['${x['tool']}'] = x;
    }
    final onlySuspect = <String>{};
    for (final x in view.suspects) {
      final t = '${x['tool']}';
      if (!latest.containsKey(t) || onlySuspect.contains(t)) {
        latest[t] = x;
        onlySuspect.add(t);
      }
    }
    final tools = [for (final t in d['tools'].list) t.map];
    final listed = [
      for (final name in d['order'].list)
        ?tools.where((t) => t['name'] == name && (t['connected'] == true || latest.containsKey(name))).firstOrNull,
    ];
    final suspects = view.suspects.where((x) => latest['${x['tool']}'] != x).toList();
    if (listed.isEmpty && suspects.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('Not checked'), style: TextStyle(color: c.muted)));
    Widget status(Map<String, Object?> x) {
      if (x['verdict'] == 'suspect' || x['status'] == 'suspect') return TapTip(message: _why(x['why'].map) ?? tr('Suspect result'), child: Tag(tr('Suspect result'), tone: Tone.warn));
      if (x['verdict'] == 'unverifiable') return TapTip(message: tr('First check with this tool, and nothing to compare it with yet.'), child: Tag(tr('Not confirmed yet')));
      return Icon(LucideIcons.check, size: 16, color: c.up, semanticLabel: tr('OK'));
    }

    return Panel(
      child: Column(children: [
        for (final t in listed)
          () {
            final name = '${t['name']}';
            final x = latest[name];
            final elsewhere = x == null ? view.away.where((a) => a['tool'] == name).firstOrNull : null;
            final canRun = t['connected'] == true && t['engines'].list.contains(e);
            final empty = t['left'] != null && (t['left'].number ?? 0) < ((t['credits_per_search'].number ?? 1) < 1 ? 1 : (t['credits_per_search'].number ?? 1)) && t['paid_on'] != true;
            return Opacity(
              opacity: onlySuspect.contains(name) ? .6 : 1,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(children: [
                  BrandLogo(name, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr(name), style: const TextStyle(fontWeight: FontWeight.w600)),
                      Row(children: [
                        Text(x != null ? ageWords(x['age_days'].number) : (elsewhere != null ? '${ageWords(elsewhere['age_days'].number)} · ${tr('Another location')}' : tr('never')), style: TextStyle(fontSize: 12, color: c.text2)),
                        if (t['left'] != null) Text(' · ${Fmt.n(t['left'].number)} ${tr('left')}', style: TextStyle(fontSize: 12, color: c.muted)),
                      ]),
                    ]),
                  ),
                  if (x != null) ...[status(x), const SizedBox(width: 10), Text(posText(x), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))],
                  if (!canRun)
                    Padding(padding: const EdgeInsets.only(left: 8), child: Text(tr('Not connected'), style: TextStyle(fontSize: 12, color: c.muted)))
                  else if (access.canSpend())
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: TapTip(
                        message: empty ? tr('No free checks left.') : tr('Refresh'),
                        child: IconButton(
                          tooltip: tr('Refresh'),
                          onPressed: empty ? null : () => _recheck(row, e, view, t),
                          icon: Icon(LucideIcons.refreshCw, size: 18, color: empty ? c.muted : c.blue),
                        ),
                      ),
                    ),
                ]),
              ),
            );
          }(),
        for (final x in suspects)
          ListTile(
            leading: BrandLogo('${x['tool']}', size: 18),
            title: Text(tr('${x['tool']}')),
            subtitle: Text(_why(x['why'].map) ?? tr('Suspect result')),
            trailing: Text(posText(x), style: TextStyle(color: c.muted, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }

  String? _why(Map<String, Object?> why) {
    if (why['kind'] == 'cross') return trf('Other tools saw other sites: fewer than {n} of its top 10 in common with {tool} ({day}).', {'n': why['sites'], 'tool': tr(why['tool'].str ?? ''), 'day': why['day'] == null ? '' : Fmt.day(why['day'].str!.substring(0, 10))});
    if (why['kind'] == 'query') return trf('Its page showed results for “{query}”, not for this keyword.', {'query': why['query']});
    return null;
  }

  /// One tool, this keyword, this engine. It spends a search, so it asks first (and again past the 12-hour guard).
  Future<void> _recheck(KwRow row, String e, KwView view, Map<String, Object?> t) async {
    final name = '${t['name']}';
    if (t['always_paid'] == true && t['paid_on'] != true) {
      toast(context, trf('{tool} costs money on every search: switch on its paid use in Settings, then allow paid use for this Refresh.', {'tool': name}));
      return;
    }
    final again = _recentAsked.contains(name);
    final left = t['left'].number;
    final ok = await confirmSpend(
      context,
      title: tr('Refresh'),
      lines: ['${row.keyword} · ${engineName(e)}', tr(name)],
      cost: t['always_paid'] == true ? tr('${t['price'] ?? ''}') : (left != null ? trf('Uses {n} of your {left} free {tool} search', {'n': 1, 'left': Fmt.n(left), 'tool': tr(name)}) : null),
      confirm: again ? 'Refresh anyway? 1 credit' : 'Refresh',
    );
    if (!ok || !mounted) return;
    try {
      final Object? run = await Api.instance.post('refresh/runs', {
        'keyword_ids': [widget.keywordId],
        'engines': [e],
        'depth': view.main?['depth'].integer ?? 10,
        'mode': 'pick',
        'picked': [name],
        'include_recent': again,
        'token': runToken(),
        if (t['always_paid'] == true) ...{'allow_paid': true, 'paid_cap': 1},
      });
      _recentAsked.remove(name);
      ref.read(kwRunsProvider.notifier).follow(run.map, ids: [widget.keywordId], engines: [e]);
    } on ApiError catch (err) {
      if (!mounted) return;
      if (!again && err.message.contains('Checked recently')) {
        setState(() => _recentAsked.add(name));
      }
      toast(context, tr(err.message));
    }
  }

  /// Check deeper: past the depth already searched, with the tools whose last result didn't find the site.
  void _deeper(KwRow row, String e, KwView view, Map<String, Object?> d) {
    final tools = [for (final t in d['tools'].list) t.map];
    final missed = [?view.main, ...view.others].where((x) => x['status'] == 'ok' && x['p'] == null && tools.any((t) => t['name'] == x['tool'])).toList();
    final now = [view.main?['depth'].integer ?? 10, ...missed.map((x) => x['depth'].integer ?? 10)].reduce((a, b) => a > b ? a : b);
    final next = [20, 30, 50].firstWhere((x) => x > now, orElse: () => 50);
    if (missed.isEmpty) {
      openRefreshSheet(context, ref, ids: [row.keywordId], engines: [e], depth: next);
      return;
    }
    final names = [for (final x in missed) '${x['tool']}'];
    final ready = names.where((n) => tools.any((t) => t['name'] == n && t['connected'] == true)).toList();
    openRefreshSheet(context, ref, ids: [row.keywordId], engines: [e], depth: next, mode: 'pick', picked: ready, deeper: (keyword: row.keyword, tools: names));
  }

  // ---- the history of one tool's checks ------------------------------------------------------------------------------
  Map<String, Object?>? _shownLine(Map<String, Object?> d) {
    final lines = [for (final l in d['lines'].list) l.map];
    if (lines.isEmpty) return null;
    String key(Map<String, Object?> x) => '${x['tool']}|${x['location']}|${x['depth']}';
    final main = KwRow(d['row'].map).view(d['engine'].str ?? widget.engine).main;
    final wanted = _line ?? (main != null ? key(main) : key(lines.first));
    return lines.where((l) => key(l) == wanted).firstOrNull ?? lines.first;
  }

  List<Widget> _history(BuildContext context, Map<String, Object?> d) {
    final c = C.of(context);
    final lines = [for (final l in d['lines'].list) l.map];
    final shown = _shownLine(d);
    String key(Map<String, Object?> x) => '${x['tool']}|${x['location']}|${x['depth']}';
    return [
      SubHead(padding: kwHeadPad, tr('Position history')),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text(tr('1 = top. One row per check, newest first.'), style: TextStyle(fontSize: 12, color: c.muted))), // a list here, not the web's dotted chart
      if (shown == null)
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('None yet'), style: TextStyle(color: c.muted)))
      else ...[
        if (lines.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: PickField(
              label: tr('Tool'),
              value: key(shown),
              choices: [for (final l in lines) (key(l), '${tr(l['tool'].str ?? '')} · ${countryName(l['location'].str)} · ${tr('Top')} ${l['depth']}')],
              onChanged: (v) => setState(() => _line = v),
            ),
          ),
        Panel(
          child: Column(children: [
            for (final p in shown['points'].list.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(children: [
                  Expanded(child: Text(Fmt.day((p.map['at'].str ?? '').substring(0, 10)), style: TextStyle(fontSize: 13, color: c.text2))),
                  if (p.map['suspect'] == true) Padding(padding: const EdgeInsets.only(right: 8), child: Tag(tr('Suspect result'), tone: Tone.warn)),
                  Text(p.map['p'] != null ? '#${Fmt.n(p.map['p'].number)}' : (p.map['suspect'] == true ? '?' : '>${shown['depth']}'), style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                ]),
              ),
          ]),
        ),
      ],
    ];
  }

  Widget _competitors(BuildContext context, Map<String, Object?> d, Map<String, int?> ids) {
    final c = C.of(context);
    final list = d['competitors'].list.take(20).map((x) => x.map).toList();
    if (list.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('None yet'), style: TextStyle(color: c.muted)));
    return Panel(
      child: Column(children: [
        for (final x in list)
          () {
            final host = x['host'].str ?? '';
            final id = ids[host];
            final mine = x['mine'] == true, rival = x['rival'] == true;
            return InkWell(
              onTap: rival && id != null ? () => context.push('/competitors/$id') : (x['url'] != null ? () => _open(x['url'].str!) : null),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                child: Row(children: [
                  SizedBox(width: 36, child: Text('#${Fmt.n(x['position'].number)}', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()]))),
                  if (x['hidden'] != true) Padding(padding: const EdgeInsets.only(right: 8), child: DomainLogo(host, size: 18, them: !mine)),
                  Expanded(
                    child: x['hidden'] == true
                        ? Text(tr('Hidden by Google'), style: TextStyle(color: c.muted))
                        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(host, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: mine ? FontWeight.w700 : FontWeight.w500)),
                            if (mine) Who(tr('You'), you: true),
                            if (rival) Who(tr('Competitor')),
                          ]),
                  ),
                  if (x['change'] != null && x['change'] != 0) Change(x['change'].number) else Text('—', style: TextStyle(color: c.muted)),
                  if (rival && id != null) Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
                ]),
              ),
            );
          }(),
      ]),
    );
  }

  Widget _checks(BuildContext context, Map<String, Object?> d) {
    final c = C.of(context);
    final list = d['checks'].list.take(30).map((x) => x.map).toList();
    if (list.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('Not checked'), style: TextStyle(color: c.muted)));
    return Panel(
      child: Column(children: [
        for (final x in list)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    BrandLogo(x['tool'].str ?? '', size: 14),
                    const SizedBox(width: 6),
                    Flexible(child: Text('${tr(x['tool'].str ?? '')} · ${x['location'] ?? '—'} · ${tr('Top')} ${x['depth']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
                  ]),
                  Text(Fmt.day((x['checked_at'].str ?? '').substring(0, 10)), style: TextStyle(fontSize: 12, color: c.text2)),
                  if (x['url'] != null) PageLinkText(x['url'].str!, label: pageLabel(x['url'].str), size: 12),
                  if (x['status'] == 'failed' && x['error'] != null) Text(sentences(x['error'].str!), style: TextStyle(fontSize: 12, color: c.down)),
                ]),
              ),
              if (x['status'] == 'failed')
                Tag(tr('Failed'), tone: Tone.down, icon: LucideIcons.octagonAlert)
              else ...[
                if (x['status'] == 'suspect') Padding(padding: const EdgeInsets.only(right: 6), child: Tag(tr('Suspect result'), tone: Tone.warn)),
                Text(x['p'] != null ? '#${Fmt.n(x['p'].number)}' : (x['status'] == 'suspect' ? '?' : '>${x['depth']}'), style: const TextStyle(fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
      ]),
    );
  }

  void _task(KwRow row, String e, KwView view) {
    final p = view.main?['p'].number, ch = view.change, engine = engineName(e);
    final title = ch != null && ch != 0 && p != null
        ? '${row.keyword} ${tr(ch < 0 ? 'fell' : 'rose')} #${Fmt.n(p + ch)} → #${Fmt.n(p)} ${tr('on')} $engine'
        : p != null
            ? '${row.keyword} ${tr('is at')} #${Fmt.n(p)} ${tr('on')} $engine'
            : '${row.keyword}: ${tr('not found on')} $engine';
    showNewTask(context, ref,
        title: title,
        siteId: row.siteId,
        about: TaskAbout(
          keywords: [row.keyword],
          pages: [?row.page],
          main: 'keyword',
          source: {
            'type': 'keyword',
            'label': '${row.keyword} · $engine',
            'host': row.site,
            'facts': [if (p != null) '#${Fmt.n(p)} · ${view.main!['tool']} · ${ageWords(view.main!['age_days'].number)}', ?row.page],
            'link': '#keywords?site=${Uri.encodeComponent(row.site)}&kw=${Uri.encodeComponent(row.id)}',
            'key': 'keyword|${row.siteId}|${row.keywordId}|$e',
          },
        ));
  }

  Future<void> _stop(KwRow row) async {
    final ok = await confirmAction(context, title: tr('Stop following this keyword on this site? Its past checks stay.'), confirm: tr('Stop following'), danger: true);
    if (!ok || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final changed = ref.read(kwChangedProvider.notifier);
    final container = ProviderScope.containerOf(context);
    try {
      await Api.instance.delete('rankings/${row.keywordId}', query: {'site_id': row.siteId});
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      return;
    }
    if (mounted) context.canPop() ? context.pop() : context.go('/keywords');
    container.invalidate(apiGet(rankingsReq));
    changed.bump();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
        content: Text('${tr('Stopped following')}: ${row.keyword}'),
        action: SnackBarAction(
          label: tr('Undo'),
          onPressed: () async {
            try {
              await Api.instance.send('POST', 'rankings/${row.keywordId}/restore', body: {}, query: {'site_id': row.siteId});
            } catch (_) {/* the list shows what's there */}
            container.invalidate(apiGet(rankingsReq));
            changed.bump();
          },
        ),
      ));
  }
}
