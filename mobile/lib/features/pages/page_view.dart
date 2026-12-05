import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/files.dart';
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
import '../common/note_sheet.dart';
import '../common/task_sheet.dart';
import 'common.dart';
import 'health_words.dart';

/// One page of my sites, with everything the app knows about it (pages-view.js pageView): `/pages/page?url=<full address>`.
class PageViewScreen extends ConsumerStatefulWidget {
  const PageViewScreen({super.key, required this.url, this.tab});
  final String url;
  final String? tab;
  @override
  ConsumerState<PageViewScreen> createState() => _PageViewScreenState();
}

const _tabs = [
  ('search', 'Search', LucideIcons.search), ('visits', 'Visits', LucideIcons.activity), ('rankings', 'Rankings', LucideIcons.trendingUp),
  ('backlinks', 'Backlinks', LucideIcons.link2), ('tasks', 'Tasks', LucideIcons.squareCheck), ('notes', 'Notes', LucideIcons.stickyNote),
  ('technical', 'Technical', LucideIcons.heartPulse), ('content', 'Content', LucideIcons.fileText),
];

class _PageViewScreenState extends ConsumerState<PageViewScreen> with TickerProviderStateMixin {
  late final TabController _tabCtl = TabController(length: _tabs.length, vsync: this, initialIndex: () {
    final i = _tabs.indexWhere((t) => t.$1 == widget.tab);
    return i < 0 ? 0 : i;
  }());

  @override
  void initState() {
    super.initState();
    _tabCtl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabCtl.dispose();
    super.dispose();
  }

  String get url => widget.url;
  String get host => hostOf(url);

  @override
  Widget build(BuildContext context) {
    final siteId = siteIdForHost(ref, host);
    if (siteId == null) {
      return Scaffold(appBar: AppBar(), body: Empty(tr("That page's site isn't one of yours."), icon: LucideIcons.globe));
    }
    final p = ref.watch(periodProvider);
    final profileReq = Req('site-pages/profile', {'site_id': siteId, 'url': url});
    final metricsReq = Req('metrics/page', {...p.days(ref.watch(lastDayProvider)), 'site_id': siteId, 'path': pathOf(url), 'host': host});
    final profile = ref.watch(apiGet(profileReq));
    final metrics = ref.watch(apiGet(metricsReq));
    final prof = profile.value == null ? null : asMap(profile.value);
    final access = ref.watch(accessProvider);
    final title = prof?.s('title')?.isNotEmpty == true ? prof!.s('title')! : pathOf(url);
    final tab = _tabs[_tabCtl.index].$1;

    return Scaffold(
      appBar: AppBar(
        title: Text(tr('All pages')),
        // Opened from a link, there's nothing to go back to: Back leads to the list of pages.
        leading: context.canPop() ? null : IconButton(tooltip: tr('All pages'), icon: const Icon(LucideIcons.arrowLeft), onPressed: () => context.go('/more/pages?tab=pages')),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([reload(ref, profileReq), reload(ref, metricsReq), reload(ref, tasksReq)]);
        },
        child: ListView(padding: const EdgeInsets.only(bottom: 28), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PageThumb(url, size: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(
                    container: true,
                    header: true,
                    link: true,
                    child: InkWell(
                      onTap: () => openLink(url),
                      child: Text.rich(TextSpan(children: [
                        TextSpan(text: title),
                        WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: const EdgeInsets.only(left: 6), child: Icon(LucideIcons.externalLink, size: 16, color: C.of(context).muted))),
                      ]), style: Theme.of(context).textTheme.headlineSmall),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('$host${pathOf(url)}', style: TextStyle(fontSize: 12.5, color: C.of(context).muted)),
                ]),
              ),
            ]),
          ),
          if (access.canEdit('notes') || access.canEdit('tasks'))
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (access.canEdit('notes'))
                  SizedBox(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
                      icon: const Icon(LucideIcons.stickyNote, size: 16),
                      label: Text(tr('Add a note'), overflow: TextOverflow.ellipsis),
                      onPressed: () async {
                        if (await showAddNote(context, ref, NoteAbout('page', label: pathOf(url), siteId: siteId, pageUrl: url))) {
                          reload(ref, Req('notes', {'page_url': url}));
                          _tabCtl.index = _tabs.indexWhere((t) => t.$1 == 'notes');
                        }
                      },
                    ),
                  ),
                if (access.canEdit('notes') && access.canEdit('tasks')) const SizedBox(height: 8),
                if (access.canEdit('tasks'))
                  SizedBox(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                      icon: const Icon(LucideIcons.plus, size: 16),
                      label: Text(tr('New task about this page'), overflow: TextOverflow.ellipsis),
                      onPressed: () => _newTask(siteId),
                    ),
                  ),
              ]),
            ),
          if (profile.hasError && prof == null)
            Failed(profile.error!, onRetry: () => ref.invalidate(apiGet(profileReq)))
          else ...[
            _numbers(context, prof, metrics.hasError ? const {'failed': true} : (metrics.value == null ? null : asMap(metrics.value))),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TabBar(
                  controller: _tabCtl,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [for (final t in _tabs) Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(t.$3, size: 15), const SizedBox(width: 6), Text(tr(t.$2)), _tabCount(t.$1, prof)]))],
                ),
                Divider(height: 1, color: C.of(context).line),
                _tabBody(context, tab, prof, metrics, metricsReq, siteId),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Future<void> _newTask(int siteId) async {
    if (await showNewTask(context, ref, siteId: siteId, about: TaskAbout(pages: [url], main: 'page'))) reload(ref, tasksReq);
  }

  Widget _tabCount(String id, Map<String, dynamic>? p) {
    if (p == null) return const SizedBox.shrink();
    final n = switch (id) {
      'rankings' => p.l('rankings').length,
      'backlinks' => p.l('backlinks').length,
      'technical' => techIssues(p),
      _ => 0,
    };
    if (n == 0) return const SizedBox.shrink();
    return Padding(padding: const EdgeInsets.only(left: 5), child: Text(Fmt.n(n), style: TextStyle(fontSize: 12, color: C.of(context).muted, fontWeight: FontWeight.w700)));
  }

  static List<Map<String, dynamic>> linksOf(Map<String, dynamic> p, String kind) => [for (final l in p.m('technical').l('links')) if (asMap(l)['category'] == kind) asMap(l)];
  static int techIssues(Map<String, dynamic> p) {
    final x = p.m('technical');
    final ins = x['inspection'];
    return x.l('health').length + linksOf(p, 'broken').length + (ins is Map && ins['verdict'] != 'PASS' ? 1 : 0);
  }

  Widget _numbers(BuildContext context, Map<String, dynamic>? p, Map<String, dynamic>? m) {
    final ok = m != null && m['failed'] != true;
    final tot = ok ? m.m('totals') : null, before = ok ? m.m('before') : null;
    final ins = p?.m('technical')['inspection'];
    final speed = p == null ? null : (p.m('technical').m('speed')['mobile'] ?? p.m('technical').m('speed')['desktop']);
    final tasks = ref.watch(apiGet(tasksReq)).value;
    final openTasks = tasks == null ? null : tasksAbout(tasks, host: host, page: url).where(taskOpen).length;
    const loading = '…';
    Widget? chg(String k, {bool invert = false, int decimals = 0}) {
      final a = tot?.n(k), b = before?.n(k);
      if (a == null || b == null) return null;
      final d = a - b;
      return Change(decimals > 0 ? (d * 10).round() / 10 : d, invert: invert, decimals: decimals);
    }

    final jump = ok ? m.m('jump').n('impressions') : null;
    return KpiGrid([
      Kpi(label: tr('Google clicks'), value: tot == null ? (m == null ? loading : '—') : (tot.n('clicks') == null ? '—' : Fmt.n(tot.n('clicks'))), change: chg('clicks')),
      Kpi(
        label: tr('Position'), value: tot == null ? (m == null ? loading : '—') : (tot.n('position') == null ? '—' : Fmt.n(tot.n('position'), decimals: 1)),
        change: chg('position', invert: true, decimals: 1),
        sub: jump != null && jump > 0 ? Text(trf('Jump links: {n} impressions', {'n': Fmt.n(jump)})) : null,
      ),
      Kpi(label: tr('Visits'), value: tot == null ? (m == null ? loading : '—') : (tot.n('sessions') == null ? '—' : Fmt.n(tot.n('sessions'))), change: chg('sessions')),
      Kpi(
        label: tr('Indexed'),
        value: p == null ? loading : ins is! Map ? tr('Not checked') : tr(ins['verdict'] == 'PASS' ? 'Yes' : 'No'),
        warn: ins is Map && ins['verdict'] != 'PASS',
        sub: ins is Map && ins['verdict'] != 'PASS' && ins['coverage'] != null ? Text('${ins['coverage']}') : null,
      ),
      if (p == null || speed != null)
        Kpi(
          label: tr('Lab speed'),
          value: speed == null ? loading : '${Fmt.n(asMap(speed).n('score'))}/100',
          change: speed == null ? null : _scoreTag(asMap(speed).n('score')),
          sub: speed == null ? null : Text(realVisitors(asMap(speed))),
        ),
      Kpi(label: tr('Open tasks'), value: openTasks == null ? loading : Fmt.n(openTasks)),
    ]);
  }

  Widget? _scoreTag(num? s) {
    if (s == null) return null;
    if (s >= 90) return StatusTag(Sev.good, tr('Good'));
    if (s < 50) return StatusTag(Sev.crit, tr('Slow'));
    return null;
  }

  static String realVisitors(Map<String, dynamic> s) {
    if (s['field'] == null) return tr('No real-visitor data');
    final verdict = s['passed'] == true ? tr('Passed') : s['passed'] == false ? tr('Failed') : '';
    return '${tr('Real visitors')}: $verdict ${tr(s['field'] == 'site' ? 'whole site' : 'this page')}'.trim();
  }

  Widget _wait() => const Padding(padding: EdgeInsets.only(top: 12), child: Loading(blocks: 2));

  Widget _tabBody(BuildContext context, String tab, Map<String, dynamic>? p, AsyncValue<dynamic> metrics, Req metricsReq, int siteId) {
    final c = C.of(context);
    if (tab == 'search' || tab == 'visits') {
      if (metrics.isLoading && !metrics.hasValue) return _wait();
      if (metrics.hasError && !metrics.hasValue) return Quiet(tr("The numbers didn't load."));
      final m = asMap(metrics.value);
      final days = m.ms('days');
      final search = tab == 'search';
      bool has(String k) => days.any((d) => d[k] != null);
      if (search && !has('clicks')) {
        return Quiet(m.m('gsc')['state'] == 'ok' ? tr('Google shows no clicks or impressions for this page in this period.') : tr("Connect Search Console to see this page's searches."));
      }
      if (!search && !has('sessions')) {
        return Quiet(m.m('ga4')['state'] == 'ok' ? tr('No visits to this page in this period.') : tr("Connect Google Analytics to see this page's visits."));
      }
      final chart = Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 14, 4),
        child: LineArea(
          now: [for (final d in days) asNum(d[search ? 'clicks' : 'sessions'])],
          labels: [for (final d in days) d.s('day') ?? ''],
          height: 170,
          semantic: tr(search ? 'Google clicks per day' : 'Visits per day'),
        ),
      );
      if (search) {
        final q = m.ms('queries');
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SubHead(compact: true, padding: pagesHeadPad, tr('Google clicks per day')),
          chart,
          SubHead(compact: true, padding: pagesHeadPad, tr('Searches that bring it'), trailing: Text(m.n('queries_total') == null ? '—' : Fmt.n(m.n('queries_total')), style: TextStyle(color: c.muted, fontWeight: FontWeight.w700))),
          if (q.isEmpty) Quiet(tr('No searches recorded for this page.'))
          else
            for (final r in q)
              RowTile(
                title: Text(r.s('query') ?? ''),
                sub: Text('${Fmt.n(r.n('impressions'))} ${tr('Impressions').toLowerCase()} · ${tr('Position')} ${Fmt.pos(r.n('position'))}'),
                trailing: BigNumber(Fmt.n(r.n('clicks')), change: r.n('clicks_before') == null ? null : Change((r.n('clicks') ?? 0) - r.n('clicks_before')!)),
              ),
        ]);
      }
      final ai = m.ms('ai_sources');
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SubHead(compact: true, padding: pagesHeadPad, tr('Visits per day')),
        chart,
        SubHead(compact: true, padding: pagesHeadPad, tr('AI assistants')),
        if (ai.isEmpty) Quiet(tr('No visits from AI assistants in this period.'))
        else
          for (final a in ai)
            RowTile(
              leading: DomainLogo(a.s('source') ?? '', size: 18),
              title: Text(a.s('source') ?? ''),
              trailing: Text('${Fmt.n(a.n('sessions'))} ${tr(a.n('sessions') == 1 ? 'visit' : 'visits')}', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        Quiet(tr("Microsoft Clarity counts the whole site only, so it isn't shown per page.")),
      ]);
    }
    if (tab == 'tasks') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        RelatedTasks(host: host, page: url),
        if (ref.watch(accessProvider).canEdit('tasks'))
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
            child: OutlinedButton.icon(icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('New task about this page')), onPressed: () => _newTask(siteId)),
          ),
      ]);
    }
    if (tab == 'notes') {
      return NotesList(about: NoteAbout('page', label: pathOf(url), siteId: siteId, pageUrl: url), title: tr('Notes on this page'), canEdit: ref.watch(accessProvider).canEdit('notes'));
    }
    if (p == null) return _wait();
    if (tab == 'rankings') {
      final rk = p.ms('rankings');
      if (rk.isEmpty) return Quiet(tr('No tracked keyword ranks with this page. Track keywords on the Keywords screen.'));
      const eng = {'google': 'Google', 'bing': 'Bing', 'yandex': 'Yandex', 'duckduckgo': 'DuckDuckGo'};
      return Column(children: [
        for (final r in rk)
          RowTile(
            onTap: r.i('keyword_id') == null ? null : () => context.push('/keywords/keyword/${r.i('keyword_id')}?site_id=$siteId'),
            trailing: r.i('keyword_id') == null ? null : Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
            title: Row(children: [Flexible(child: Text(r.s('keyword') ?? '')), if (r.s('country') != null) Padding(padding: const EdgeInsets.only(left: 6), child: Flag(r.s('country')))]),
            sub: Text(r.n('impressions') == null ? '' : '${Fmt.n(r.n('impressions'))} ${tr('Impressions').toLowerCase()}'),
            below: Facts([
              for (final e in r.m('engines').entries)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  BrandLogo(eng[e.key] ?? e.key, size: 14),
                  const SizedBox(width: 5),
                  Text('${eng[e.key] ?? e.key} ${Fmt.pos(asMap(e.value).n('position') ?? asMap(e.value).n('own'))}', style: TextStyle(fontSize: 13, color: c.text2, fontWeight: FontWeight.w600)),
                ]),
            ]),
          ),
      ]);
    }
    if (tab == 'backlinks') {
      final linked = p['linked'] is Map ? p.m('linked') : null;
      final line = linked != null
          ? Quiet('${tr("Search Console's Links report")}: ${Fmt.n(linked.n('incoming') ?? 0)} ${tr('links from')} ${Fmt.n(linked.n('sites') ?? 0)} ${tr('sites')}.')
          : null;
      final bl = p.ms('backlinks');
      if (bl.isEmpty) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Quiet(tr("No backlink you've logged points at this page.")), ?line]);
      Widget status(Map<String, dynamic> b) {
        if (b['status'] == 'lost') return StatusTag(Sev.crit, tr('Lost'));
        switch (b['verdict']) {
          case 'counts':
            return StatusTag(Sev.good, tr('Counts'));
          case 'weak':
            return StatusTag(Sev.warn, tr('Weak'));
          case 'none':
            return StatusTag(Sev.crit, tr("Doesn't count"));
        }
        return Text(tr(b['status'] == 'live' ? 'Live' : (b.s('status') ?? '')), style: TextStyle(fontSize: 12.5, color: c.text2));
      }

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ?line,
        for (final b in bl)
          RowTile(
            leading: DomainLogo(b.s('domain') ?? '', size: 20),
            title: Text(b.s('domain') ?? ''),
            sub: Text(b.s('anchor')?.isNotEmpty == true ? '“${b['anchor']}”' : '—'),
            trailing: status(b),
            onTap: b.s('source') == null ? null : () => openLink(b.s('source')!),
          ),
      ]);
    }
    if (tab == 'technical') return _technical(context, p);
    return _content(context, p);
  }

  Widget _technical(BuildContext context, Map<String, dynamic> p) {
    final c = C.of(context);
    final x = p.m('technical');
    final ins = x['inspection'];
    Widget speedLine(dynamic s) {
      if (s is! Map) return Text(tr('Not measured'), style: TextStyle(color: c.muted));
      final m = asMap(s);
      final lcp = m.n('lcp_ms');
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${Fmt.n(m.n('score'))}/100 ${tr('lab test')}${lcp == null ? '' : ' · LCP ${Fmt.n((lcp / 100).round() / 10, decimals: 1)} s'}'),
        Text(realVisitors(m), style: TextStyle(fontSize: 12.5, color: c.text2)),
      ]);
    }

    final health = [for (final h in x.l('health')) '$h'];
    final broken = linksOf(p, 'broken'), unsure = linksOf(p, 'unverified'), redirects = linksOf(p, 'redirect');
    Widget linkRow(Map<String, dynamic> l, IconData ic) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            Icon(ic, size: 14, color: c.warn),
            const SizedBox(width: 6),
            Expanded(child: LinkText(l.s('target') ?? '', text: pathOnly(l.s('target') ?? ''))),
            Text(l['status'] != null ? '${l['status']}' : (l.s('reason') ?? ''), style: TextStyle(fontSize: 12, color: c.text2)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      FactRow(
        tr('Indexed'),
        ins is! Map
            ? Text(tr('Not checked'), style: TextStyle(color: c.muted))
            : Text([
                tr(ins['verdict'] == 'PASS' ? 'Yes' : 'No'),
                if (ins['coverage'] != null) '${ins['coverage']}',
                if (ins['last_crawl'] != null) '${tr('crawled')} ${dayWord(asStr(ins['last_crawl']))}',
              ].join(' · '), style: TextStyle(color: ins['verdict'] == 'PASS' ? c.up : c.down)),
      ),
      if (ins is Map && ins['google_canonical'] != null && ins['google_canonical'] != url) FactRow(tr("Google's chosen address"), LinkText('${ins['google_canonical']}')),
      FactRow(tr('Speed on phone'), speedLine(x.m('speed')['mobile'])),
      FactRow(tr('Speed on computer'), speedLine(x.m('speed')['desktop'])),
      FactRow(
        tr('Health test'),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (health.isEmpty) Text(x['health_at'] != null ? tr('Nothing found') : tr('No health test yet'), style: TextStyle(color: c.muted))
          else
            for (final code in health)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
                  const SizedBox(width: 6),
                  Expanded(child: Text(tr(checkWords[code] ?? code))),
                ]),
              ),
          if (x['health_at'] != null) Text('${tr('Test of')} ${dayWord(x.s('health_at'))}', style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
      ),
      FactRow(
        tr('Broken links on it'),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (broken.isEmpty) Text(x['links_at'] != null ? tr('No broken links') : tr('No links check yet'), style: TextStyle(color: x['links_at'] != null ? c.up : c.muted))
          else
            for (final l in broken) linkRow(l, LucideIcons.link2Off),
          if (unsure.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  '${Fmt.n(unsure.length)} ${tr(unsure.length == 1 ? "link couldn't be checked" : "links couldn't be checked")}: ${tr("sites like Facebook, Instagram, LinkedIn or WhatsApp refuse automated checks. This doesn't mean they're broken.")}',
                  style: TextStyle(fontSize: 12.5, color: c.text2),
                ),
                children: [for (final l in unsure) LinkText(l.s('target') ?? '', text: l.s('target'))],
              ),
            ),
          if (x['links_at'] != null) Text('${tr('Check of')} ${dayWord(x.s('links_at'))}', style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
      ),
      if (redirects.isNotEmpty) FactRow(tr('Links that redirect'), Column(children: [for (final l in redirects) linkRow(l, LucideIcons.arrowRight)])),
      const SizedBox(height: 8),
    ]);
  }

  Widget _content(BuildContext context, Map<String, dynamic> p) {
    final c = C.of(context);
    final r = p.m('read');
    if (r['state'] != 'read') return Quiet(tr("The page reader hasn't read this page yet. Your site's pages are read every day."));
    final outline = headingOutline(r);
    final edits = p.ms('edits');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      FactRow(tr('Title'), Text('${r.s('title')?.isNotEmpty == true ? r['title'] : '—'}  ·  ${Fmt.n(r.n('title_length'))} ${tr('characters')}')),
      FactRow(tr('Description'), Text(r.s('meta_description')?.isNotEmpty == true ? '${r['meta_description']}  ·  ${Fmt.n(r.n('meta_length'))} ${tr('characters')}' : tr('None'))),
      FactRow(tr('Words'), Text(Fmt.n(r.n('word_count')))),
      FactRow(tr('Links'), Text('${Fmt.n(r.n('internal_links'))} ${tr('inside the site')} · ${Fmt.n(r.n('external_links'))} ${tr('to other sites')}')),
      if (r.l('schema_types').isNotEmpty) FactRow(tr('Structured data'), Text(r.l('schema_types').join(', '))),
      if (r['noindex'] == true) FactRow(tr('Robots'), Text('noindex', style: TextStyle(color: c.down, fontWeight: FontWeight.w700))),
      FactRow(tr('Read on'), Text(dayWord(r.s('last_checked_at')))),
      SubHead(compact: true, padding: pagesHeadPad, tr('Outline')),
      OutlineList(outline),
      if (edits.isNotEmpty) ...[
        SubHead(compact: true, padding: pagesHeadPad, tr('Changes seen')),
        for (final e in edits)
          FactRow(dayWord(e.s('at')), Text('${tr(e.s('kind') ?? '')}${e.n('words') != null ? ' · ${Fmt.n(e.n('words'))} ${tr('words')}' : ''}')),
      ],
      const SizedBox(height: 10),
    ]);
  }
}

/// [(level, text)] from a page reader's h1 list and headings ([["h2", "Why us"], …]).
List<(int, String)> headingOutline(Map<String, dynamic> r, {bool skipH1InHeadings = true}) {
  int level(Object? h) => int.tryParse('$h'.replaceAll(RegExp(r'\D'), '')) ?? 2;
  return [
    for (final h in r.l('h1')) (1, '$h'),
    for (final h in r.l('headings'))
      if (h is List && h.length > 1 && (!skipH1InHeadings || level(h[0]) > 1)) (level(h[0]), '${h[1]}'),
  ];
}

/// A page's headings, indented by level, with their H1/H2 marks.
class OutlineList extends StatelessWidget {
  const OutlineList(this.items, {super.key});
  final List<(int, String)> items;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (items.isEmpty) return Quiet(tr('No headings on this page.'));
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final (lvl, text) in items)
          Padding(
            padding: EdgeInsets.only(left: (lvl.clamp(1, 6) - 1) * 14.0, bottom: 5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: lvl == 1 ? c.bluePale : c.track, borderRadius: BorderRadius.circular(5)),
                child: Text('H$lvl', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: lvl == 1 ? c.blueText : c.text2)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(text, style: TextStyle(fontSize: 13.5, fontWeight: lvl == 1 ? FontWeight.w700 : FontWeight.w500))),
            ]),
          ),
      ]),
    );
  }
}
