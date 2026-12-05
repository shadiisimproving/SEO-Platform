import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'common.dart';
import 'content_tracker.dart';
import 'pages_list.dart';

/// Pages → Content: every page and its results, then the content tracker, social networks, page speed and Clarity, as the
/// web's Content screen (screens-live.js contentSimple, ocean-keywords-pages.js contentTop, content-tracker.js).
class ContentScreen extends ConsumerStatefulWidget {
  const ContentScreen({super.key});
  @override
  ConsumerState<ContentScreen> createState() => _ContentScreenState();
}

class _ContentScreenState extends ConsumerState<ContentScreen> {
  String _tab = 'pages';
  String _q = '';
  SortState _sort = const SortState('sessions', true);
  String _clarityView = '';
  String _crTab = 'pages';
  String _crQ = '';

  @override
  Widget build(BuildContext context) {
    final req = Req('metrics/content', {...daysQuery(ref), 'include': 'clarity,speed,clarity_reports'});
    final trackerReq = Req('content/tracker', daysQuery(ref));
    return RefreshIndicator(
      onRefresh: () => Future.wait([reload(ref, req), reload(ref, trackerReq)]),
      child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        Loaded(req, data: (raw) {
          final d = asMap(raw);
          final heat = d.m('clarity');
          final downloads = [for (final s in d.m('clarity_reports').ms('sites')) if (s['dashboard'] is Map) s];
          final tracked = ref.watch(apiGet(trackerReq)).value;
          final tabs = [
            ChipItem('pages', tr('All pages')),
            ChipItem('published', tr('Content tracker'), count: tracked == null ? null : asMap(tracked).m('summary').n('pieces')),
            ChipItem('social', tr('Social networks')),
            ChipItem('speed', tr('Page speed')),
            if (heat.y('has_data') || downloads.isNotEmpty) const ChipItem('clarity', 'Clarity'),
          ];
          final tab = tabs.any((t) => t.id == _tab) ? _tab : 'pages';
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SubTabs(tabs: tabs, selected: tab, onSelect: (v) => setState(() => _tab = v)),
            switch (tab) {
              'published' => const ContentTrackerView(),
              'social' => _social(context, d),
              'speed' => _speed(context, d, downloads),
              'clarity' => _clarity(context, heat, downloads),
              _ => _pages(context, d),
            },
          ]);
        }),
      ]),
    );
  }

  String _range() {
    final w = ref.watch(periodProvider).window(ref.watch(lastDayProvider));
    return Fmt.range(w.from, w.to);
  }

  Widget _source(BuildContext context, String source) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text('${tr(source)} · ${_range()}', style: TextStyle(fontSize: 12.5, color: C.of(context).muted)),
      );

  // ---- All pages ----------------------------------------------------------------------------------------------------
  Widget _pages(BuildContext context, Map<String, dynamic> d) {
    final c = C.of(context);
    final all = d.ms('pages');
    if (all.isEmpty) {
      final ga = d.m('ga4'), gsc = d.m('gsc');
      final blocked = sourceState(context, ga.s('state') == 'ok' ? gsc : ga, ga.s('state') == 'ok' ? 'Search Console' : 'Google Analytics');
      return blocked ?? Empty(tr('No data in this period.'), detail: tr('Pick a longer or earlier period.'), icon: LucideIcons.calendarX);
    }
    final rows = all.where((r) => r['unknown'] != true).toList();
    num sum(String k) => rows.fold<num>(0, (a, r) => a + (r.n(k) ?? 0));
    bool has(String k) => rows.any((r) => r[k] != null);
    String v(String k) => has(k) ? Fmt.n(sum(k).round()) : '—';
    final visits = sum('sessions');
    final total = d.n('total_pages') ?? rows.length;
    final withVisits = rows.where((r) => (r.n('sessions') ?? 0) > 0).length;
    final leads = leadWord('Leads', d);
    final kpis = KpiGrid([
      // Pages with visits or clicks in this period, not every page known (the Pages tab's count): said in the sub.
      Kpi(label: tr('Pages'), value: Fmt.n(total), sub: Text(has('sessions') ? '${tr('in this period')} · ${Fmt.n(withVisits)} ${tr('with visits')}' : tr('in this period'))),
      Kpi(label: tr('Visits'), value: v('sessions'), sub: Text(tr('Google Analytics'))),
      Kpi(label: tr(leads), value: v('leads'), sub: has('leads') && visits > 0 ? Text('${Fmt.n((sum('leads') / visits * 1000).round() / 10, decimals: 1)}$pctUnit ${tr('of visits')}') : null),
      Kpi(label: tr('Google clicks'), value: v('clicks'), sub: Text(tr('Search Console'))),
    ]);
    final types = <String, num>{};
    for (final r in rows) {
      final k = tr(r.s('category') ?? 'Other');
      types[k] = (types[k] ?? 0) + (r.n('sessions') ?? 0);
    }
    final typeList = types.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
    final topVisits = rows.where((r) => (r.n('sessions') ?? 0) > 0).toList()..sort((a, b) => b.n('sessions')!.compareTo(a.n('sessions')!));
    final topLeads = rows.where((r) => (r.n('leads') ?? 0) > 0).toList()..sort((a, b) => b.n('leads')!.compareTo(a.n('leads')!));
    final many = ref.watch(siteProvider) == null;
    String name(Map<String, dynamic> r) => many && r.s('host') != null ? '${r.s('host')}${r.s('path')}' : r.s('path') ?? '';

    var list = all.where((r) => _q.isEmpty || '${name(r)} ${r.s('category')}'.toLowerCase().contains(_q.toLowerCase())).toList();
    list.sort((a, b) {
      if (_sort.id == 'path') return _sort.descending ? name(b).compareTo(name(a)) : name(a).compareTo(name(b));
      final x = a.n(_sort.id), y = b.n(_sort.id);
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return _sort.descending ? y.compareTo(x) : x.compareTo(y);
    });
    // GA4's "(not set)" stays last whatever the sort (the server sends it last).
    list = [...list.where((r) => r['unknown'] != true), ...list.where((r) => r['unknown'] == true)];

    final gw = d.m('gsc_window');
    final w = ref.watch(periodProvider).window(ref.watch(lastDayProvider));
    final clicksDays = gw.s('from') != null && gw.s('to') != null && gw.s('to') != w.to && Day.valid(gw.s('from')) && Day.valid(gw.s('to'))
        ? trf('Google clicks: {a} – {b}.', {'a': Fmt.dayShort(gw.s('from')!), 'b': Fmt.dayShort(gw.s('to')!)})
        : null;

    Widget bars(List<Map<String, dynamic>> rs, String k) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Column(children: [
            for (final r in rs.take(6))
              InkWell(
                onTap: () => _open(context, r),
                child: BarRows(rows: [BarRow(name(r), (r.n(k) ?? 0).round(), leading: PageThumb('https://${r.s('host') ?? ref.watch(siteHostProvider) ?? ''}${r.s('path')}', size: 18))]),
              ),
          ]),
        );
    final palette = [c.blue, c.sky, c.soft, c.them, c.prev, c.line2];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _source(context, 'Google Analytics and Search Console'),
      if (clicksDays != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(clicksDays, style: TextStyle(fontSize: 12.5, color: c.muted))),
      kpis,
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Visits by page type')),
          if (typeList.isEmpty) Quiet(tr('No visits in this period.'))
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(text: Fmt.n(visits), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                  TextSpan(text: ' ${tr('visits')}', style: TextStyle(fontSize: 13, color: c.muted)),
                ])),
                const SizedBox(height: 8),
                ExcludeSemantics(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: SizedBox(height: 10, child: Row(children: [
                      for (var i = 0; i < typeList.length; i++) Expanded(flex: (typeList[i].value * 1000 / (visits == 0 ? 1 : visits)).round().clamp(1, 1000000), child: Container(color: palette[i % palette.length])),
                    ])),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (var i = 0; i < typeList.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(children: [
                          Container(width: 10, height: 10, decoration: BoxDecoration(color: palette[i % palette.length], borderRadius: BorderRadius.circular(3))),
                          const SizedBox(width: 6),
                          Expanded(child: Text(typeList[i].key, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                          Text(Fmt.n(typeList[i].value), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                          SizedBox(width: 44, child: Text(Fmt.pct(visits == 0 ? 0 : typeList[i].value / visits * 100), textAlign: TextAlign.end, style: TextStyle(fontSize: 12, color: c.muted))),
                        ]),
                      ),
                  ]),
                ),
              ]),
            ),
        ]),
      ),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Most visited pages'), trailing: Text(tr('visits'), style: TextStyle(fontSize: 12, color: c.muted))),
        if (topVisits.isEmpty) Quiet(tr('No visits in this period.')) else bars(topVisits, 'sessions'),
      ])),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Pages that bring {leads}').replaceAll('{leads}', tr(leads).toLowerCase())),
        if (topLeads.isEmpty) Quiet(tr('None in this period.')) else bars(topLeads, 'leads'),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: Row(children: [
          Expanded(child: SearchField(hint: tr('Search pages'), onChanged: (v) => setState(() => _q = v.trim()))),
          const SizedBox(width: 8),
          SortButton(
            options: [
              const SortOption('sessions', 'Visits'),
              SortOption('leads', leads),
              const SortOption('clicks', 'Google clicks'),
              const SortOption('position', 'Position', descending: false),
              const SortOption('ai', 'AI visits'),
              const SortOption('path', 'Page', descending: false),
            ],
            value: _sort,
            onChanged: (v) => setState(() => _sort = v),
          ),
        ]),
      ),
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('${tr('All pages')} · ${Fmt.n(list.length)}', style: Theme.of(context).textTheme.titleMedium)),
      GrowingList<Map<String, dynamic>>(
        items: list,
        empty: Empty(tr('No page matches.'), icon: LucideIcons.searchX),
        row: (ctx, r, _) {
          if (r['unknown'] == true) {
            return RowTile(
              title: Row(children: [
                Flexible(child: Text(tr('Unknown page (not set)'))),
                TapTip(message: tr("Google Analytics couldn't tell which page these visits landed on, often visits that left before the page loaded."), child: Padding(padding: const EdgeInsets.all(6), child: Icon(LucideIcons.info, size: 15, color: c.muted))),
              ]),
              sub: many && r.s('host') != null ? Text(r.s('host')!) : null,
              trailing: BigNumber(r.n('sessions') == null ? '—' : Fmt.n(r.n('sessions')), muted: r.n('sessions') == null),
            );
          }
          return RowTile(
            leading: PageThumb('https://${r.s('host') ?? ref.watch(siteHostProvider) ?? ''}${r.s('path')}', size: 44),
            title: Text(name(r), maxLines: 2, overflow: TextOverflow.ellipsis),
            sub: Text([tr(r.s('category') ?? ''), if ((r.n('jump_impressions') ?? 0) > 0) trf('Jump links: {n} impressions', {'n': Fmt.n(r.n('jump_impressions'))})].where((s) => s.isNotEmpty).join(' · ')),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              BigNumber(r.n('sessions') == null ? '—' : Fmt.n(r.n('sessions')), muted: r.n('sessions') == null),
              Text(tr('Visits'), style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
            below: Facts([
              _fact(context, leads, r.n('leads') == null ? '—' : Fmt.n(r.n('leads'))),
              _fact(context, 'Google clicks', r.n('clicks') == null ? '—' : Fmt.n(r.n('clicks'))),
              _fact(context, 'Position', r.n('position') == null ? '—' : Fmt.n(r.n('position'), decimals: 1)),
              _fact(context, 'AI visits', r.n('ai') == null ? '—' : Fmt.n(r.n('ai'))),
            ]),
            onTap: () => _open(context, r),
          );
        },
      ),
    ]);
  }

  Widget _fact(BuildContext context, String label, String value) {
    final c = C.of(context);
    return Text.rich(TextSpan(children: [
      TextSpan(text: '${tr(label)} ', style: TextStyle(color: c.muted)),
      TextSpan(text: value, style: TextStyle(color: c.text, fontWeight: FontWeight.w600)),
    ]), style: const TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()]));
  }

  void _open(BuildContext context, Map<String, dynamic> r) {
    if (r['unknown'] == true) return;
    final host = r.s('host') ?? ref.read(siteHostProvider);
    if (host == null) return;
    openPageView(context, 'https://$host${r.s('path')}');
  }

  // ---- Social networks ------------------------------------------------------------------------------------------------
  Widget _social(BuildContext context, Map<String, dynamic> d) {
    final rows = d.ms('social');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _source(context, 'Google Analytics'),
      Panel(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Social networks')),
          if (rows.isEmpty) Quiet(tr('No visits from social networks in this period.'))
          else
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: BarRows(rows: [
                for (final r in rows)
                  BarRow(
                    tr(r.s('source') ?? ''),
                    r.n('sessions') ?? 0,
                    leading: r.s('domain') == null ? null : DomainLogo(r.s('domain')!, size: 16),
                    trailing: r.l('sources').where((x) => x != null && x != r['source']).isEmpty
                        ? null
                        : TapTip(message: r.l('sources').where((x) => x != null && x != r['source']).join(', '), child: Icon(LucideIcons.info, size: 14, color: C.of(context).muted)),
                  ),
              ]),
            ),
        ]),
      ),
    ]);
  }

  // ---- Page speed -----------------------------------------------------------------------------------------------------
  Widget _speed(BuildContext context, Map<String, dynamic> d, List<Map<String, dynamic>> downloads) {
    final c = C.of(context);
    final runs = d.m('speed').ms('runs');
    num? sec(num? ms) => ms == null ? null : (ms / 100).round() / 10;
    String verdict(Map<String, dynamic> r) {
      if (r['field'] == null) return tr('Lab test only');
      final v = r['passed'] == true ? tr('Passed') : r['passed'] == false ? tr('Failed') : '—';
      return '$v · ${tr(r['field'] == 'site' ? 'whole site' : 'this page')}';
    }

    final one = downloads.length == 1 && ref.watch(siteProvider) != null ? downloads.first.m('dashboard') : null;
    final perf = one?.m('performance');
    Widget grade(num? v, num good, num poor, String text) {
      if (v == null) return const Text('—');
      final s = v <= good ? Sev.good : v <= poor ? Sev.warn : Sev.crit;
      return Row(mainAxisSize: MainAxisSize.min, children: [Text(text, style: const TextStyle(fontWeight: FontWeight.w700)), const SizedBox(width: 6), StatusTag(s, tr(v <= good ? 'good' : v <= poor ? 'needs work' : 'slow'))]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Page speed'), trailing: Text('PageSpeed Insights · ${tr('Home page')}', style: TextStyle(fontSize: 12, color: c.muted))),
          if (runs.isEmpty) Quiet(tr('No speed test yet. Refresh data runs one.'))
          else
            for (final r in runs)
              RowTile(
                leading: Icon(r['strategy'] == 'mobile' ? LucideIcons.smartphone : LucideIcons.monitor, size: 20, color: c.text2),
                title: Text('${r.s('host')} · ${tr(r['strategy'] == 'mobile' ? 'Phone' : 'Computer')}'),
                sub: Text(verdict(r)),
                trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  BigNumber(r.n('performance') == null ? '—' : Fmt.n(r.n('performance'))),
                  Text(tr('Lab score'), style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
                below: Facts([
                  _fact(context, 'Largest content (s)', sec(r.n('lcp_ms')) == null ? '—' : Fmt.n(sec(r.n('lcp_ms')), decimals: 1)),
                  _fact(context, 'Response (ms)', r.n('inp_ms') == null ? '—' : Fmt.n(r.n('inp_ms'))),
                  _fact(context, 'Layout shift', r.n('cls') == null ? '—' : Fmt.n((r.n('cls')! * 100).round() / 100, decimals: 2)),
                ]),
              ),
        ]),
      ),
      if (perf != null && perf.values.any((v) => v != null))
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Page speed, real visitors'), trailing: Text('${tr('Clarity download')} · ${_span(one!)}', style: TextStyle(fontSize: 12, color: c.muted))),
            FactRow(tr('Speed score'), Text('${perf.n('score') == null ? '—' : Fmt.n(perf.n('score')!.round())} / 100')),
            FactRow('${tr('Largest content')} (LCP)', grade(perf.n('lcp_ms'), 2500, 4000, perf.n('lcp_ms') == null ? '' : '${Fmt.n(sec(perf.n('lcp_ms')), decimals: 1)} s')),
            FactRow('${tr('Click response')} (INP)', grade(perf.n('inp_ms'), 200, 500, '${Fmt.n(perf.n('inp_ms'))} ms')),
            FactRow('${tr('Layout shift')} (CLS)', grade(perf.n('cls'), .1, .25, Fmt.n(perf.n('cls'), decimals: 2))),
            const SizedBox(height: 6),
          ]),
        ),
    ]);
  }

  String _span(Map<String, dynamic> r) {
    final a = r.s('period_start'), b = r.s('period_end');
    if (!Day.valid(a) || !Day.valid(b)) return '';
    return '${Fmt.dayShort(a!)} – ${Fmt.dayShort(b!)}';
  }

  // ---- Clarity --------------------------------------------------------------------------------------------------------
  Widget _clarity(BuildContext context, Map<String, dynamic> heat, List<Map<String, dynamic>> downloads) {
    final c = C.of(context);
    final live = heat.y('has_data');
    final views = [if (live) ChipItem('live', '${tr('Live data')} · ${_range()}'), if (downloads.isNotEmpty) ChipItem('download', tr('Clarity download'))];
    final view = views.any((v) => v.id == _clarityView) ? _clarityView : views.first.id;
    final one = downloads.length == 1 && ref.watch(siteProvider) != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (views.length > 1) ChipRow(items: views, selected: view, onSelect: (v) => setState(() => _clarityView = v)),
      if (view == 'live') ...[
        _source(context, 'Microsoft Clarity'),
        KpiGrid([
          Kpi(
            label: tr('Clarity sessions'), value: Fmt.n(heat.n('sessions')),
            sub: Text('${tr('Data through')} ${Day.valid(heat.s('through')) ? Fmt.dayShort(heat.s('through')!) : '—'}'),
            extra: (heat.n('sessions_only_days') ?? 0) > 0
                ? Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(trf(heat.n('sessions_only_days') == 1 ? '1 day has Clarity sessions only: no scroll depth or clicks.' : '{n} days have Clarity sessions only: no scroll depth or clicks.', {'n': Fmt.n(heat.n('sessions_only_days'))}), style: TextStyle(fontSize: 12, color: c.muted)),
                  )
                : null,
          ),
          Kpi(label: tr('Scroll depth'), value: heat.n('scroll_depth') == null ? '—' : Fmt.pct(heat.n('scroll_depth'))),
          Kpi(label: tr('Rage clicks'), value: heat.n('rage_clicks') == null ? '—' : Fmt.n(heat.n('rage_clicks'))),
          Kpi(label: tr('Dead clicks'), value: heat.n('dead_clicks') == null ? '—' : Fmt.n(heat.n('dead_clicks'))),
        ]),
      ] else
        _download(context, downloads, one),
    ]);
  }

  num? _real(Map<String, dynamic> d) => d.n('sessions') == null ? null : ((d.n('sessions')! - (d.n('bot_sessions') ?? 0)).clamp(0, double.infinity));

  Widget _download(BuildContext context, List<Map<String, dynamic>> sites, bool one) {
    final c = C.of(context);
    if (!one) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('from a Clarity download'), style: TextStyle(fontSize: 12.5, color: c.muted))),
        GrowingList<Map<String, dynamic>>(
          items: sites,
          row: (ctx, s, _) {
            final r = s.m('dashboard');
            final siteId = s.i('site_id');
            return RowTile(
              leading: DomainLogo(s.s('host') ?? '', them: false),
              title: Text(s.s('host') ?? ''),
              sub: Text(_span(r)),
              trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [BigNumber(Fmt.n(_real(r))), Text(tr('Real visits'), style: TextStyle(fontSize: 12, color: c.muted))]),
              below: Facts([
                _fact(context, 'Bots', Fmt.n(r.n('bot_sessions'))),
                _fact(context, 'Scroll depth', r.n('scroll_depth') == null ? '—' : Fmt.pct(r.n('scroll_depth'))),
                _fact(context, 'Dead clicks', r.m('insights').m('dead_clicks').n('share') == null ? '—' : Fmt.pct(r.m('insights').m('dead_clicks').n('share'))),
              ]),
              onTap: siteId == null ? null : () => ref.read(siteProvider.notifier).set(siteId),
            );
          },
        ),
      ]);
    }
    final r = sites.first.m('dashboard');
    final real = _real(r);
    final ins = r.m('insights');
    final sessions = r.n('sessions');
    final answer = sessions != null && sessions > 0
        ? '${Fmt.n(real)} ${tr('real visits')}: ${tr('Clarity counted')} ${Fmt.n(sessions)} ${tr('and marked')} ${Fmt.n(r.n('bot_sessions') ?? 0)} ${tr('as bots')} (${Fmt.pct(100 * (r.n('bot_sessions') ?? 0) / sessions)}).'
        : tr('No visits in this file.');
    Widget body;
    switch (_crTab) {
      case 'referrers':
        final list = r.ms('referrers').where((x) => _crQ.isEmpty || (x.s('source') ?? '').toLowerCase().contains(_crQ.toLowerCase())).toList();
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search sites'), onChanged: (v) => setState(() => _crQ = v.trim()))),
          GrowingList<Map<String, dynamic>>(
            items: list,
            empty: Empty(tr('No referrers in this file.')),
            row: (ctx, x, _) => RowTile(leading: DomainLogo(x.s('source') ?? '', size: 18), title: Text(x.s('source') ?? ''), trailing: Text(Fmt.n(x.n('sessions')), style: const TextStyle(fontWeight: FontWeight.w700))),
          ),
          if ((r.n('own_referrals') ?? 0) > 0) Quiet("${Fmt.n(r.n('own_referrals'))} ${tr("visits from the site's own pages left out.")}"),
        ]);
      case 'problems':
        final probs = [('Dead clicks', ins.m('dead_clicks')), ('Quick back clicks', ins.m('quick_back')), ('Rage clicks', ins.m('rage_clicks')), ('Excessive scrolling', ins.m('excessive_scrolling'))].where((p) => p.$2.isNotEmpty).toList();
        final errs = r.m('js_errors');
        body = Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SubHead(compact: true, padding: pagesHeadPad, tr('What visitors ran into')),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: BarRows(rows: [for (final p in probs) BarRow(tr(p.$1), p.$2.n('sessions') ?? 0)])),
            SubHead(compact: true, padding: pagesHeadPad, '${tr('JavaScript errors')}: ${Fmt.n(errs.n('total') ?? 0)}'),
            if (errs.l('top').isEmpty) Quiet(tr('None.'))
            else
              for (final x in errs.ms('top')) RowTile(title: Text(x.s('message') ?? '', style: const TextStyle(fontSize: 13)), trailing: Text(Fmt.n(x.n('sessions')))),
          ]),
        );
      case 'visitors':
        body = Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SubHead(compact: true, padding: pagesHeadPad, tr('Browsers')),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: BarRows(rows: [for (final b in r.ms('browsers').take(8)) BarRow(b.s('name') ?? '', b.n('sessions') ?? 0)])),
            const SizedBox(height: 6),
            FactRow(tr('Unique visitors'), Text(Fmt.n(r.n('unique_users')))),
            FactRow(tr("Returning visitors' visits"), Text(Fmt.n(r.n('returning_user_sessions')))),
            FactRow(tr('Pages per visit'), Text(r.n('pages_per_session') == null ? '—' : Fmt.n((r.n('pages_per_session')! * 100).round() / 100, decimals: 2))),
            FactRow(tr('Active time per visit'), Text('${Fmt.n(r.n('active_seconds'))} s')),
            for (final x in r.ms('smart_events')) FactRow('${tr(x.s('name') ?? '')} · ${tr('Smart event')}', Text(Fmt.n(x.n('sessions')))),
            const SizedBox(height: 6),
          ]),
        );
      default:
        final list = r.ms('top_pages').where((x) => _crQ.isEmpty || (x.s('url') ?? '').toLowerCase().contains(_crQ.toLowerCase())).toList();
        body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search pages'), onChanged: (v) => setState(() => _crQ = v.trim()))),
          GrowingList<Map<String, dynamic>>(
            items: list,
            empty: Empty(tr('No pages in this file.')),
            row: (ctx, x, _) => RowTile(
              title: Text(pathOnly(x.s('url') ?? '')),
              trailing: Text(Fmt.n(x.n('sessions')), style: const TextStyle(fontWeight: FontWeight.w700)),
              onTap: () => openPageView(context, x.s('url') ?? ''),
            ),
          ),
        ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 4), child: Text('${tr('Clarity download')} · ${_span(r)}', style: TextStyle(fontSize: 12.5, color: c.muted))),
      Quiet(answer, padding: const EdgeInsets.fromLTRB(16, 4, 16, 10)),
      KpiGrid([
        Kpi(label: tr('Real visits'), value: Fmt.n(real), sub: Text('${tr('of')} ${Fmt.n(sessions)}')),
        Kpi(label: tr('Scroll depth'), value: r.n('scroll_depth') == null ? '—' : Fmt.pct((r.n('scroll_depth')! * 10).round() / 10, decimals: 1)),
        Kpi(label: tr('Dead clicks'), value: ins.m('dead_clicks').n('share') == null ? '—' : Fmt.pct((ins.m('dead_clicks').n('share')! * 10).round() / 10, decimals: 1), sub: Text('${Fmt.n(ins.m('dead_clicks').n('sessions'))} ${tr('visits')}')),
      ]),
      ChipRow(
        items: [ChipItem('pages', tr('Top pages')), ChipItem('referrers', tr('Referrers')), ChipItem('problems', tr('Problems')), ChipItem('visitors', tr('Visitors'))],
        selected: _crTab,
        onSelect: (v) => setState(() {
          _crTab = v;
          _crQ = '';
        }),
      ),
      body,
    ]);
  }
}

/// A data source that isn't ready (screens-live.js stateCard): says why and offers Settings. Null when it's fine.
Widget? sourceState(BuildContext context, Map<String, dynamic> src, String name) {
  final state = src.s('state');
  final n = tr(name);
  void settings() => GoRouter.of(context).go('/more/settings');
  switch (state) {
    case 'no_sites':
      return Empty(tr('No site yet'), detail: tr('Add a site to see its data.'), icon: LucideIcons.globe);
    case 'not_connected':
      return Empty('$n: ${tr('not connected')}', detail: tr("Connect it in Settings and pick this site's property."), action: tr('Connect'), onAction: settings, icon: LucideIcons.plugZap);
    case 'not_used':
      return Empty('$n: ${tr('not used')}', detail: tr("This site doesn't use it, as you said. Change that in Settings."), action: tr('Open Settings'), onAction: settings, icon: LucideIcons.plugZap);
    case 'failing':
      return Empty('$n: ${tr('stopped working')}', detail: src.s('error'), action: tr('Fix'), onAction: settings, icon: LucideIcons.triangleAlert);
    case 'waiting':
      return Empty(tr('Connected. Waiting for data'), detail: tr('Arrives after the next run. Refresh data starts one now.'), icon: LucideIcons.clock);
  }
  return null;
}
