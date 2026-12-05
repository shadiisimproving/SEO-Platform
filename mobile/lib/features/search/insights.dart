import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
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
import 'insight_words.dart';
import 'search_common.dart';
import 'traffic.dart' show siteOf, SwitchChart, DetailList, dayLine;

/// Search → Insights (insights-view.js, simpler screen): the answer on top (why clicks moved), three numbers, the eight
/// groups as chips, the status, then the findings; a finding opens its own page (InsightPage) with its numbers, charts,
/// what to do, the facts, AI on a click, who passed you, and Task / Track / Not useful / Add a note.

/// Which AI each site uses and whether its key is there (GET insights/ai).
final _aiReq = Req('insights/ai');

Color familyColour(C c, String family) => switch (family) { 'loss' => c.down, 'gain' => c.up, 'tech' => c.warn, 'info' => c.muted, _ => c.blueText };
Color familyPale(C c, String family) => switch (family) { 'loss' => c.downPale, 'gain' => c.upPale, 'tech' => c.warnPale, 'info' => c.track, _ => c.bluePale };

/// A small coloured word (the kind of a finding, Seasonal, Task open).
class Tag extends StatelessWidget {
  const Tag(this.text, {super.key, this.fg, this.bg, this.icon});
  final String text;
  final Color? fg, bg;
  final IconData? icon;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: bg ?? c.track, borderRadius: BorderRadius.circular(6)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 3), child: Icon(icon, size: 12, color: fg ?? c.text2)),
        Flexible(child: Text(text, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg ?? c.text2))),
      ]),
    );
  }
}

List<Widget> findingTags(BuildContext context, J f, {required bool many}) {
  final c = C.of(context);
  final e = f['evidence'].map;
  final fam = kindFamily(f);
  return [
    Tag(kindName(f), fg: familyColour(c, fam), bg: familyPale(c, fam)),
    if (e['confirmed'] == false) TapTip(message: tr('One rank check only. Check again before acting.'), child: Tag(tr('Check it'), fg: c.warn, bg: c.warnPale)),
    if (e['seasonal'] == true) Tag(tr('Seasonal')),
    if (e['uncertain'] == true) TapTip(message: tr('Too few clicks to be sure: a change this size happens by chance.'), child: Tag(tr('Could be chance'))),
    if (mixKinds.contains(f['kind']) && e['same_country'] == false && f['kind'] != 'no_demand') Tag(tr('Search Console position, all countries'), icon: LucideIcons.globe),
    if (f['task'] != null) Tag(tr(f['task'] == 'done' ? 'Task done' : 'Task open'), icon: LucideIcons.squareCheck),
    if (many && f['host'] != null) HostTag(f['host'].str),
  ];
}

class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});
  @override
  ConsumerState<InsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends ConsumerState<InsightsScreen> with AutomaticKeepAliveClientMixin, KeepTab {
  String _tab = 'first', _status = 'open', _mixChip = 'all', _topField = 'clicks';
  bool _asc = false, _fold = false, _running = false;
  String _q = '';
  final Set<int> _gone = {};
  J? _weekly;

  Req get _req => Req('insights', {'group': _tab, 'status': _status, ...siteOf(ref)});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final req = _req;
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [Loaded(req, data: (raw) => _body(context, raw.map, req))]),
    );
  }

  Future<void> _run(Req req) async {
    setState(() => _running = true);
    final ok = await attempt(context, () => Api.instance.post('insights/run', {'site_id': ref.read(siteProvider)}), done: tr('Insights worked out again.'));
    if (mounted) setState(() => _running = false);
    if (ok) await reload(ref, req);
  }

  Widget _head(BuildContext context, J d, Req req) {
    final s = d['summary'].map;
    final site = ref.watch(siteProvider);
    final cq = site == null ? null : Req('search/countries', {'site_id': site});
    final countries = cq == null ? null : ref.watch(apiGet(cq)).value?.map;
    String updated() {
      final at = s['ran_at'].str;
      if (at == null) return '';
      final t = DateTime.tryParse(at);
      if (t == null) return '';
      final m = DateTime.now().difference(t.toLocal()).inMinutes;
      if (m < 2) return tr('Updated just now');
      if (m < 60) return trf('Updated {n} min ago', {'n': m});
      if (m < 1440) return trf('Updated {n} h ago', {'n': (m / 60).round()});
      final dd = (m / 1440).round();
      return dd == 1 ? tr('Updated yesterday') : trf('Updated {n} d ago', {'n': dd});
    }

    final names = countries == null ? null : (countries['countries'].list.isEmpty ? tr('not set') : countries['countries'].list.map((c) => countryName(c.map['key'].str)).join(', '));
    final canRun = s['ran_at'] != null && ref.watch(accessProvider).canEdit('insights');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SourceLine(
        logo: 'search console',
        text: [tr('Last 28 days vs the 28 before'), tr('final days only'), updated()].where((x) => x.isNotEmpty).join(' · '),
        actions: [
          if (canRun)
            _running
                ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                : IconButton(tooltip: tr('Refresh'), icon: const Icon(LucideIcons.refreshCw, size: 19), onPressed: () => _run(req)),
          ExportButton(view: 'insights', params: () => {'group': _tab, 'status': _status, ...siteOf(ref)}),
        ],
      ),
      if (names != null && s['ran_at'] != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 6, 4),
          child: Row(children: [
            Expanded(child: Text('${tr(countries!['chosen'] == true ? 'Countries' : 'Countries (by clicks)')}: $names', style: TextStyle(fontSize: 12.5, color: C.of(context).text2))),
            if (ref.watch(accessProvider).canEdit('insights')) TextButton(onPressed: () => _countriesSheet(context, countries, cq!, req), child: Text(Words.lang == 'fr' ? 'Modifier' : 'Change')),
          ]),
        ),
    ]);
  }

  Widget _body(BuildContext context, J d0, Req req) {
    var d = d0;
    final s = d['summary'];
    if (s == null) {
      return Column(children: [
        SourceLine(logo: 'search console', text: tr('Worked out daily from your Search Console data')),
        Empty(tr('No site yet'), detail: tr('Add a site and connect Search Console to get insights.'), action: tr('Open Settings'), onAction: () => context.go('/more/settings'), icon: LucideIcons.globe),
      ]);
    }
    final sm = s.map;
    if (sm['ran_at'] == null) {
      return Column(children: [
        _head(context, d, req),
        Empty(tr('Nothing worked out yet'), detail: tr('They run daily on their own. Run them now to see the first ones.'), action: ref.watch(accessProvider).canEdit('insights') ? tr('Run') : null, onAction: () => _run(req), icon: LucideIcons.lightbulb),
      ]);
    }
    if (_status == 'open' && _gone.isNotEmpty) d = {...d, 'rows': d['rows'].list.where((r) => !_gone.contains(r.map['id'].integer)).toList()};
    final cards = NumWrap(cards: [
      NumCard(label: tr('To recover'), value: Fmt.n(sm['to_recover'].number), sub: tr('clicks a month, all tabs'), tip: tr('Clicks a month at stake on the open findings that lost clicks, in every tab. Drops that could be chance are left out.')),
      NumCard(label: tr('To win'), value: Fmt.n(sm['to_win'].number), sub: tr('clicks a month, all tabs'), tip: tr('Clicks a month at stake on the open chances to win, in every tab, not counting a query or page already counted as a loss.')),
      NumCard(label: tr('Fixed in 30 days'), value: Fmt.n(sm['fixed'].number), sub: tr('findings, all tabs'), tip: tr('Findings done, or gone by themselves, in the last 30 days.')),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _head(context, d, req),
      ?_top(context, sm),
      cards,
      _tabsCard(context, d, req),
    ]);
  }

  // ---- the answer on top ------------------------------------------------------------------------------------
  Widget? _top(BuildContext context, J s) {
    final changes = s['changes'].list.map((e) => e.map).toList();
    if (changes.isEmpty) return null;
    final c = C.of(context);
    if (changes.length > 1) {
      final top = changes.take(3).toList();
      final max = top.fold<num>(1, (m, x) {
        final e = x['evidence'].map;
        final a = e['now'].map['clicks'].number ?? 0, b = e['before'].map['clicks'].number ?? 0;
        return [m, a, b].reduce((p, q) => p > q ? p : q);
      });
      return Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Clicks by site')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(tr('Last 28 days vs the 28 before'), style: TextStyle(fontSize: 12.5, color: c.muted))),
        for (final x in top) _siteRow(context, x, max),
        const SizedBox(height: 6),
      ]));
    }
    final ch = changes.first, e = ch['evidence'].map;
    final steady = e['steady'] == true;
    final days = s['days'].list.map((r) => r.map).toList();
    final from = e['from'].str ?? '';
    final byDay = {for (final r in days) '${r['day']}': r};
    final shown = days.where((r) => '${r['day']}'.compareTo(from) >= 0).toList();
    final hasImp = days.any((r) => r['impressions'] != null);
    final field = _topField;
    final now = e['now'].map[field].number, before = e['before'].map[field].number;
    final other = field == 'clicks' ? 'impressions' : 'clicks';
    final expl = e['pages'].list.map((p) => p.map).toList();
    final partsList = e['parts'].map.entries.where((x) => (x.value.number ?? 0).round() != 0).toList();
    final hidden = partsList.where((x) => x.key == 'hidden').toList();
    final named = partsList.where((x) => x.key != 'hidden').toList()..sort((a, b) => (b.value.number!.abs()).compareTo(a.value.number!.abs()));
    final hiddenLeads = hidden.isNotEmpty && hidden.first.value.number!.abs() > (e['change'].number ?? 0).abs() / 2;
    final why = hiddenLeads ? [...hidden, ...named] : [...named, ...hidden];
    final up = (e['change'].number ?? 0) > 0;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead('${tr(field == 'clicks' ? 'Clicks' : 'Impressions')} ${tr('each day')}'),
        if (hasImp) Seg(items: [('clicks', tr('Clicks')), ('impressions', tr('Impressions'))], selected: field, onSelect: (v) => setState(() => _topField = v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 0),
          child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(Fmt.n(now), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.8, fontFeatures: [FontFeature.tabularFigures()])),
            if (steady) Tag(tr('Steady')) else ChangePill(now: now, before: before),
            if (before != null) Text('${tr('vs')} ${Fmt.n(before)}', style: TextStyle(fontSize: 12.5, color: c.text2)),
            if (e['now'].map[other] != null) Row(mainAxisSize: MainAxisSize.min, children: [ChangePill(now: e['now'].map[other].number, before: e['before'].map[other].number), const SizedBox(width: 4), Text(tr(other == 'clicks' ? 'Clicks' : 'Impressions'), style: TextStyle(fontSize: 12.5, color: c.text2))]),
          ]),
        ),
        if (shown.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 14, 0),
            child: LineArea(
              now: [for (final r in shown) r[field].number],
              was: [for (final r in shown) byDay[Day.add('${r['day']}', -28)]?[field].number],
              labels: [for (final r in shown) '${r['day']}'],
              height: 170,
              semantic: tr('Last 28 days vs the 28 before'),
            ),
          ),
        if (shown.length > 1) const Legend(nowLabel: 'Last 28 days', beforeLabel: '28 days before'),
        ?_weeklyBlock(context, ch),
        if (!steady && expl.isNotEmpty) ...[
          SubHead(padding: searchHeadPad, tr('Which pages moved')),
          _bars(context, [for (final p in expl) (pathOf(p['page'].str), p['change'].number ?? 0, false)], onTap: (i) => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'page', 'value': '${expl[i]['page']}'}).toString())),
        ],
        if (!steady && why.isNotEmpty) ...[
          SubHead(padding: searchHeadPad, tr('Why')),
          _bars(context, [for (final w in why) (tr(up == ((w.value.number ?? 0) > 0) ? parts[w.key]!.$1 : parts[w.key]!.$1 == parts[w.key]!.$2 ? parts[w.key]!.$1 : ((w.value.number ?? 0) > 0 ? parts[w.key]!.$1 : parts[w.key]!.$2)), w.value.number ?? 0, w.key == 'hidden' && !hiddenLeads)]),
          if (hidden.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text("${tr('Hidden searches')}: ${tr("Searches Google counts but doesn't name.")}", style: TextStyle(fontSize: 12, color: c.muted))),
          Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6), child: TextButton(onPressed: () => context.push('/search/insight/${ch['id']}'), child: Text(tr(up ? 'See what gained' : 'See what lost'))))),
        ],
        const SizedBox(height: 6),
      ]),
    );
  }

  Widget _siteRow(BuildContext context, J x, num max) {
    final c = C.of(context);
    final e = x['evidence'].map;
    final now = e['now'].map['clicks'].number, before = e['before'].map['clicks'].number;
    return InkWell(
      onTap: () => context.push('/search/insight/${x['id']}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            DomainLogo('${x['host']}', size: 16, them: false),
            const SizedBox(width: 6),
            Expanded(child: Text('${x['host']}', overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))),
            Text('${Fmt.n(now)} ', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${tr('was')} ${Fmt.n(before)} ', style: TextStyle(fontSize: 12, color: c.muted)),
            if (e['steady'] == true) Tag(tr('Steady')) else ChangePill(now: now, before: before),
          ]),
          const SizedBox(height: 6),
          ShareBar(((now ?? 0) / max).toDouble()),
          const SizedBox(height: 3),
          Container(height: 4, alignment: Alignment.centerLeft, child: FractionallySizedBox(widthFactor: ((before ?? 0) / max).clamp(0, 1).toDouble(), child: Container(height: 4, decoration: BoxDecoration(color: c.prev, borderRadius: BorderRadius.circular(2))))),
          for (final p in e['explains'].list.take(3).map((p) => p.map))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Expanded(child: Text('${p['path']}', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.text2))),
                Text(signed(p['change'].number ?? 0), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: (p['change'].number ?? 0) < 0 ? c.down : c.up)),
              ]),
            ),
        ]),
      ),
    );
  }

  /// Two-sided bars: lost to the left, gained to the right of a centre line.
  Widget _bars(BuildContext context, List<(String, num, bool)> rows, {ValueChanged<int>? onTap}) {
    final c = C.of(context);
    final top = rows.fold<num>(1, (m, r) => r.$2.abs() > m ? r.$2.abs() : m);
    return Column(children: [
      for (var i = 0; i < rows.length; i++)
        InkWell(
          onTap: onTap == null ? null : () => onTap(i),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
            child: Row(children: [
              Expanded(flex: 5, child: Text(rows[i].$1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: rows[i].$3 ? c.muted : c.text))),
              Expanded(
                flex: 4,
                child: Row(children: [
                  Expanded(child: Align(alignment: Alignment.centerRight, child: rows[i].$2 < 0 ? FractionallySizedBox(widthFactor: (rows[i].$2.abs() / top).clamp(.04, 1).toDouble(), child: Container(height: 8, color: rows[i].$3 ? c.prev : c.down)) : null)),
                  Container(width: 1, height: 14, color: c.line2),
                  Expanded(child: Align(alignment: Alignment.centerLeft, child: rows[i].$2 > 0 ? FractionallySizedBox(widthFactor: (rows[i].$2 / top).clamp(.04, 1).toDouble(), child: Container(height: 8, color: rows[i].$3 ? c.prev : c.up)) : null)),
                ]),
              ),
              SizedBox(width: 52, child: Text(signed(rows[i].$2), textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: rows[i].$2 < 0 ? c.down : c.up))),
            ]),
          ),
        ),
    ]);
  }

  /// "AI summary": a paid answer on a click, only when the site's AI is ready.
  Widget? _weeklyBlock(BuildContext context, J change) {
    final ai = ref.watch(apiGet(_aiReq)).value?.map;
    if (ai == null) return null;
    final site = ai['sites'].list.map((x) => x.map).where((x) => x['id'] == change['site_id']).firstOrNull;
    if (site == null || ai['keys'].map[site['provider']] != true) return null;
    final held = _weekly != null && _weekly!['id'] == change['id'] && _weekly!['lang'] == Words.lang ? _weekly!['answer'].map : null;
    if (held != null) return AiAnswer(answer: held, onAgain: () => _askWeekly(context, change, site, again: true));
    return Align(
      alignment: Alignment.centerLeft,
      child: Padding(
        padding: const EdgeInsets.only(left: 6),
        child: TextButton.icon(onPressed: () => _askWeekly(context, change, site), icon: const Icon(LucideIcons.sparkles, size: 16), label: Text(tr('AI summary'))),
      ),
    );
  }

  Future<void> _askWeekly(BuildContext context, J change, J site, {bool again = false}) async {
    if (!await aiAllowed(context, ref, '${site['provider']}', 'AI summary')) return;
    if (!context.mounted) return;
    toast(context, tr('Writing…'));
    try {
      final Object? a = await Api.instance.post('insights/${change['id']}/ai', {'purpose': 'weekly', 'lang': Words.lang, 'again': again});
      setState(() => _weekly = {'id': change['id'], 'lang': a.map['language'] ?? Words.lang, 'answer': a});
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  // ---- the tabs ------------------------------------------------------------------------------------------------
  Widget _tabsCard(BuildContext context, J d, Req req) {
    final c = C.of(context);
    final counts = d['counts'].map;
    final sm = d['summary'].map;
    final needs = sm['needs'].map;
    final shown = insightTabs.where((t) => t.$1 != 'leads' || (counts['leads'].map['open'].number ?? 0) > 0 || (needs['lead_page'] != null && needs['lead_page'] != 'ga4') || (needs['lead_page'] == null)).toList();
    if (!shown.any((t) => t.$1 == _tab)) _tab = 'first';
    final notes = <(String, String?, VoidCallback?)>[];
    if (_tab == 'wins' && needs['low_ctr'] == 'brand_words') notes.add((tr('Low click rates need your brand words.'), tr('Add them on Overview'), () => context.go('/more/search?tab=overview')));
    if ((_tab == 'decline' && needs['decay'] != null) || (_tab == 'changed' && needs['page_down'] != null)) notes.add((tr('Needs more history: 16 weeks for slow decline, 8 for changes.'), null, null));
    final cDay = Day.valid(needs['segment_country'].str) ? needs['segment_country'].str : null, dDay = Day.valid(needs['segment_device'].str) ? needs['segment_device'].str : null;
    if (_tab == 'changed' && needs['page_down'] == null && (cDay != null || dDay != null)) {
      final w = cDay != null && dDay != null && cDay == dDay ? 'Country and device data start on {day}: too soon to compare them.' : cDay != null ? 'Country data starts on {day}: too soon to compare countries.' : 'Device data starts on {day}: too soon to compare devices.';
      notes.add((trf(w, {'day': Fmt.dayShort(cDay ?? dDay!)}), null, null));
    }
    if (_tab == 'leads' && needs['lead_page'] == 'key_events') notes.add((tr('No GA4 key events yet: mark your form or call event as one.'), null, null));
    final away = sm['technical_elsewhere'].map['pages'].integer ?? 0;
    if (_tab == 'technical' && away > 0) notes.add((trf(away == 1 ? "1 page Google didn't show this week has a problem." : "{n} pages Google didn't show this week have a problem.", {'n': away}), tr('See Site health'), () => context.go('/more/pages?tab=health')));
    if (_tab == 'changed' && needs['brand_split'] == 'brand_words') notes.add((tr('Add brand words to see when brand hides a loss.'), tr('Add them on Overview'), () => context.go('/more/search?tab=overview')));
    const hints = {
      'first': 'Biggest findings, one row per query or page.', 'mix': 'Rank checks beside Search Console: what neither shows alone.', 'changed': 'Pages first, then searches. Last 28 days vs the 28 before.',
      'decline': 'Pages and searches sliding a little every week.', 'wins': 'Searches worth a small push, by your own click rates.', 'leads': "Search clicks joined with GA4's key events over 90 days.",
      'technical': 'Addresses, broken pages and missing days, from Search Console.', 'impact': 'Done tasks and dated notes, before vs after.',
    };
    final rows = d['rows'].list.map((e) => e.map).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      ChipRow(
        items: [for (final t in shown) ChipItem(t.$1, tr(t.$2), count: t.$1 == 'first' ? null : ((counts[t.$1].map['open'].number ?? 0) > 0 ? counts[t.$1].map['open'].number : null))],
        selected: _tab,
        onSelect: (t) => setState(() {
          _tab = t;
          _q = '';
        }),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Text('${tr(hints[_tab]!)}${_tab == 'impact' ? ' ${tr('28 days before against 28 days starting a week after.')}' : ''}', style: TextStyle(fontSize: 12.5, color: c.muted)),
      ),
      for (final n in notes) NoteLine(n.$1, action: n.$2, onAction: n.$3),
      if (_tab == 'first')
        NoteLine(tr("Search findings only. Today's Do these first also lists site, link and lead problems."), icon: LucideIcons.listOrdered, action: tr('Open Today'), onAction: () => context.go('/today')),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(child: SearchField(key: ValueKey('in-q-$_tab'), hint: tr('Search findings'), onChanged: (v) => setState(() => _q = v))),
          const SizedBox(width: 8),
          SortButton(
            options: [SortOption('stake', tr(_tab == 'changed' ? 'Lost / month' : 'Clicks a month'))],
            value: SortState('stake', !_asc),
            onChanged: (s) => setState(() => _asc = !s.descending),
            extra: (ctx, setSheet) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Show'), style: Theme.of(ctx).textTheme.titleMedium),
                for (final s in insightStatuses)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr(s.$2), style: TextStyle(fontWeight: _status == s.$1 ? FontWeight.w700 : FontWeight.w500)),
                    trailing: _status == s.$1 ? Icon(LucideIcons.check, color: c.blue) : null,
                    onTap: () {
                      setState(() => _status = s.$1);
                      Navigator.pop(ctx);
                    },
                  ),
              ]),
            ),
          ),
        ]),
      ),
      if (_status != 'open') Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text('${tr('Show')}: ${tr(insightStatuses.firstWhere((s) => s.$1 == _status).$2)}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.text2))),
      if (_tab == 'mix') _mixTab(context, d, rows) else if (_tab == 'changed') _changedTab(context, rows) else _table(context, rows, away),
    ]);
  }

  bool _matches(J f) {
    final q = _q.trim().toLowerCase();
    if (q.isEmpty) return true;
    final many = ref.read(siteProvider) == null;
    return [titleOf(f), reasonOf(f), kindName(f), if (many) '${f['host']}', f['query'].str ?? '', ...f['evidence'].map['alike'].list.map((a) => '${a.map['query']}')].join(' ').toLowerCase().contains(q);
  }

  List<J> _ordered(List<J> rows) => _asc ? ([...rows]..sort((a, b) => (a['at_stake'].number ?? 0).compareTo(b['at_stake'].number ?? 0))) : rows;

  Widget _empty(String words) => Panel(child: Empty(tr(words), icon: LucideIcons.circleCheck));

  Widget _table(BuildContext context, List<J> all, int away) {
    if (all.isEmpty && _tab == 'impact') return _empty('Nothing measured yet. Mark a task done or add a dated note, and its before and after shows here.');
    if (all.isEmpty) return _empty(_status != 'open' ? 'Nothing here.' : _tab == 'technical' && away > 0 ? 'No problem on pages Google showed this week.' : 'Nothing here. Good news.');
    final found = _ordered(all.where(_matches).toList());
    if (found.isEmpty) return Panel(child: Empty(tr('No finding matches this search.'), icon: LucideIcons.searchX));
    return GrowingList<J>(items: found, row: (context, f, i) => FindingRow(f: f, many: ref.watch(siteProvider) == null));
  }

  Widget _mixTab(BuildContext context, J d, List<J> rows) {
    final c = C.of(context);
    final cov = d['coverage'].map;
    if ((cov['tracked'].number ?? 0) == 0) return Panel(child: Empty(tr('No tracked keywords yet'), detail: tr('Add keywords and check them.'), action: tr('Open Keywords'), onAction: () => context.go('/keywords')));
    if ((cov['checked'].number ?? 0) == 0) return Panel(child: Empty(tr('No rank checks yet'), detail: tr('Press Refresh in Keywords.'), action: tr('Open Keywords'), onAction: () => context.go('/keywords')));
    bool inChip((String, String, List<String>) chip, J f) => chip.$3.isEmpty || chip.$3.contains(f['kind']);
    final chip = mixChips.firstWhere((x) => x.$1 == _mixChip, orElse: () => mixChips.first);
    final drops = rows.where((f) => f['kind'] == 'rank_drop').length, rivals = rows.where((f) => f['kind'] == 'rival_passed' || f['kind'] == 'rival_gap').length;
    final oldest = cov['oldest_days'].number;
    final found = _ordered(rows.where((f) => inChip(chip, f) && _matches(f)).toList());
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 14, children: [
            Text('${tr('Tracked keywords')} ${Fmt.n(cov['tracked'].number)}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${tr('With Search Console data')} ${Fmt.n(cov['with_search'].number)}', style: TextStyle(color: c.text2)),
          ]),
          const SizedBox(height: 8),
          BarRows(rows: [
            BarRow(trf('Checked in the last {d} days', {'d': Fmt.n(cov['fresh_days'].number)}), cov['recent'].number ?? 0),
            if (drops > 0) BarRow(tr('Just dropped'), drops, color: c.down),
            if (rivals > 0) BarRow(tr('Rivals ahead'), rivals, color: c.down),
            BarRow(tr('Tracked keywords'), cov['tracked'].number ?? 0, color: c.prev),
          ]),
          const SizedBox(height: 6),
          Text('${oldest == null ? '' : oldest <= 1 ? '${tr('Oldest check: a day or less')} · ' : '${trf('Oldest check: {n} days', {'n': Fmt.n(oldest)})} · '}${tr('Refresh in Keywords')}', style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
      ),
      ChipRow(
        items: [
          for (final x in mixChips)
            if (rows.where((f) => inChip(x, f)).isNotEmpty || x.$1 == chip.$1) ChipItem(x.$1, tr(x.$2), count: rows.where((f) => inChip(x, f)).length),
        ],
        selected: chip.$1,
        onSelect: (v) => setState(() => _mixChip = v),
      ),
      if (found.isEmpty)
        _empty(rows.isNotEmpty ? 'No finding matches this search.' : _status == 'open' ? 'Nothing here. Good news.' : 'Nothing here.')
      else
        GrowingList<J>(items: found, row: (context, f, i) => FindingRow(f: f, many: ref.watch(siteProvider) == null, mix: true)),
    ]);
  }

  Widget _changedTab(BuildContext context, List<J> rows) {
    final c = C.of(context);
    if (rows.isEmpty) return _empty(_status == 'open' ? 'Nothing here. Good news.' : 'Nothing here.');
    final all = rows.where(_matches).toList();
    if (all.isEmpty) return Panel(child: Empty(tr('No finding matches this search.'), icon: LucideIcons.searchX));
    bool gain(J f) => f['kind'] == 'page_up' || (f['kind'] == 'odd_day' && f['evidence'].map['low'] != true) || (f['kind'] == 'segment' && f['evidence'].map['down'] != true);
    bool quiet(J f) => f['severity'] == 'info' || f['evidence'].map['uncertain'] == true;
    final gains = all.where(gain).toList(), rest = all.where((f) => !gain(f)).toList();
    final small = rest.where(quiet).toList(), main = rest.where((f) => !quiet(f)).toList();
    final pages = main.where((f) => f['kind'] == 'page_down' || f['kind'] == 'dropped_out').toList();
    final listed = {for (final f in pages) '${f['site_id']}|${f['page']}'};
    final searchesAll = main.where((f) => f['kind'] == 'query_down' || f['kind'] == 'ctr_drop').toList();
    final searches = searchesAll.where((f) => !listed.contains('${f['site_id']}|${f['page']}')).toList();
    final inside = searchesAll.length - searches.length;
    final site = main.where((f) => !const {'page_down', 'dropped_out', 'query_down', 'ctr_drop'}.contains(f['kind'])).toList();
    final many = ref.watch(siteProvider) == null;
    Widget block(String title, List<J> list, {String? note}) => list.isEmpty && note == null
        ? const SizedBox.shrink()
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (list.isNotEmpty) SubHead(padding: searchHeadPad, tr(title), count: list.length),
            if (note != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(note, style: TextStyle(fontSize: 12.5, color: c.muted))),
            if (list.isNotEmpty) GrowingList<J>(items: _ordered(list), row: (context, f, i) => FindingRow(f: f, many: many, changed: true)),
          ]);
    final foldWords = [if (gains.isNotEmpty) trf('Gains ({n})', {'n': gains.length}), if (small.isNotEmpty) trf('Small or uncertain ({n})', {'n': small.length})].join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (pages.isEmpty && searches.isEmpty && site.isEmpty) _empty(_status == 'open' ? 'Nothing clearly lost. Good news.' : 'Nothing here.'),
      block('Pages', pages),
      block('Searches', searches, note: inside == 0 ? null : (inside == 1 ? tr('1 more search is inside its page above.') : trf('{n} more searches are inside their page above.', {'n': inside}))),
      block('Whole site', site),
      if (foldWords.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
            onPressed: () => setState(() => _fold = !_fold),
            icon: Icon(_fold ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16),
            label: Text('$foldWords · ${tr(_fold ? 'Hide' : 'Show')}'),
          ),
        ),
      if (_fold) ...[
        block('Gains', gains),
        block('Small or uncertain', small, note: small.isEmpty ? null : tr('Under 3 clicks a month, or a change small enough to be chance. Left out of the totals.')),
      ],
    ]);
  }

  Future<void> _countriesSheet(BuildContext context, J d, Req cq, Req req) async {
    final picked = {for (final x in d['countries'].list) '${x.map['key']}'};
    final options = <String, num?>{for (final x in d['countries'].list) '${x.map['key']}': null, for (final x in d['top'].list) '${x.map['key']}': x.map['clicks'].number};
    final saved = await openSheet<bool>(context, title: tr('Target countries'), tall: true, builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
          final c = C.of(ctx);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${tr('Quick wins and Keywords read only these countries')}. ${trf('Up to {n}.', {'n': Fmt.n(d['most'].number)})}', style: TextStyle(color: c.text2, fontSize: 13)),
            Text(tr('None ticked: the top country by clicks, plus the second when it brings a quarter as many.'), style: TextStyle(color: c.muted, fontSize: 12)),
            const SizedBox(height: 8),
            if (options.isEmpty) Text(tr('No country data yet.'), style: TextStyle(color: c.muted)),
            for (final o in options.entries)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: picked.contains(o.key),
                onChanged: (v) => setSheet(() => v == true ? picked.add(o.key) : picked.remove(o.key)),
                title: Row(children: [Flag(twoLetters(o.key), size: 16), const SizedBox(width: 8), Expanded(child: Text(countryName(o.key)))]),
                subtitle: o.value == null ? null : Text('${Fmt.n(o.value)} ${tr('clicks')}'),
              ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: () async {
                try {
                  await Api.instance.put('search/countries', {'site_id': ref.read(siteProvider), 'countries': picked.toList()});
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiError catch (e) {
                  if (ctx.mounted) toast(ctx, e.message);
                }
              },
              child: Text(tr('Save')),
            ),
          ]);
        }));
    if (saved == true) {
      if (context.mounted) toast(context, tr('Saved. Applies from the next Search Console read.'));
      ref.invalidate(apiGet(cq));
      reload(ref, req);
    }
  }
}

/// One finding in a list: its tags, what it's about, the line of facts, and clicks a month at stake.
class FindingRow extends StatelessWidget {
  const FindingRow({super.key, required this.f, required this.many, this.mix = false, this.changed = false});
  final J f;
  final bool many, mix, changed;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final e = f['evidence'].map;
    final n = figures(f);
    final fact = mix ? '' : factOf(f);
    final stake = f['at_stake'].number ?? 0;
    final numbers = mix
        ? [
            '${tr('Search Console')} ${dec1(e['position'].number)}',
            '${tr('Last check')} ${e['scraped'] != null ? Fmt.n(e['scraped'].number) : e['depth'] != null ? '>${e['depth']}' : '—'}',
            if (e['impressions'] != null) '${tr('Impressions')} ${Fmt.n(e['impressions'].number)}',
          ]
        : [
            if (n.clicks != null) '${tr('Clicks')} ${Fmt.n(n.clicks)}${changed && e['clicks_before'] != null && f['kind'] != 'decay' ? ' (${tr('was')} ${Fmt.n(e['clicks_before'].number)})' : ''}',
            if (n.impressions != null && !changed) '${tr('Impressions')} ${Fmt.n(n.impressions)}',
            if (n.position != null) '${tr('Position')} ${n.before != null ? '${dec1(n.before)} → ' : ''}${dec1(n.position)}',
            if (n.change.isNotEmpty) n.change,
          ];
    return RowTile(
      title: Text(subjectOf(f), maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (fact.isNotEmpty) Text(fact),
        if (numbers.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(numbers.join(' · '), style: TextStyle(color: c.muted, fontFeatures: const [FontFeature.tabularFigures()]))),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 4, children: findingTags(context, f, many: many)),
      ]),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        BigNumber(stake >= 1 ? Fmt.n(stake.round()) : '—', muted: stake < 1),
        Text(tr(changed && lossKinds.contains(f['kind']) ? 'Lost / month' : 'Clicks a month'), style: TextStyle(fontSize: 12, color: c.muted)),
      ]),
      onTap: () => context.push('/search/insight/${f['id']}'),
    );
  }
}

/// AI only on a click, and paid answers only for people who may spend, after saying what it costs (confirmSpend).
Future<bool> aiAllowed(BuildContext context, WidgetRef ref, String provider, String what) async {
  if (provider == 'claude') {
    if (!ref.read(accessProvider).canSpend()) {
      toast(context, tr("You can't spend credits. Ask an admin."));
      return false;
    }
    return confirmSpend(context, title: tr(what), lines: [tr('Sends only the numbers above and the page\'s title and headings.'), tr('Each answer is kept. AI never changes what\'s found or how it\'s ranked.')], cost: tr('Claude (Anthropic key)'), confirm: 'Go ahead');
  }
  return true;
}

/// An answer written by AI: who wrote it, what it cost, the words, Copy and Ask again.
class AiAnswer extends StatelessWidget {
  const AiAnswer({super.key, required this.answer, this.onAgain, this.onStepTask});
  final J answer;
  final VoidCallback? onAgain;
  final void Function(int index)? onStepTask;
  static const _models = {'claude-haiku-5-5': 'Claude Haiku 5.5', 'claude-sonnet-5-5': 'Claude Sonnet 5.5'};
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final by = answer['provider'] == 'claude' ? (_models[answer['model']] ?? '${answer['model']}') : tr('a free model');
    final cost = answer['cost'].number;
    final costWords = cost == null || cost == 0 ? '' : ' · \$${cost < .01 ? cost.toStringAsFixed(4) : cost.toStringAsFixed(2)}';
    final weaker = answer['provider'] == 'openrouter' || answer['weaker'] == true;
    final p = answer['parsed'].map;
    final text = '${answer['text'] ?? ''}';
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.bluePale, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(LucideIcons.sparkles, size: 14, color: c.blueText),
          const SizedBox(width: 6),
          Expanded(child: Text('${tr('Written by AI')} · $by$costWords', style: TextStyle(fontSize: 12, color: c.blueText, fontWeight: FontWeight.w600))),
          if (weaker) TapTip(message: tr('Free models are weaker than Claude: check what it says.'), child: Tag(tr('Weaker'), fg: c.warn, bg: c.warnPale)),
        ]),
        const SizedBox(height: 8),
        if (p.isNotEmpty) ...[
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text('${p['cause']}', style: const TextStyle(fontWeight: FontWeight.w700))),
            Tag(tr(const {'sure': 'Sure', 'likely': 'Likely', 'guess': 'A guess'}[p['sure']] ?? 'A guess')),
          ]),
          if (p['proof'].list.isNotEmpty) ...[
            Padding(padding: const EdgeInsets.only(top: 8, bottom: 2), child: Text(tr('Proof'), style: const TextStyle(fontWeight: FontWeight.w600))),
            for (final x in p['proof'].list) Text('• $x', style: TextStyle(color: c.text2)),
          ],
          Padding(padding: const EdgeInsets.only(top: 8, bottom: 2), child: Text(tr('Do this'), style: const TextStyle(fontWeight: FontWeight.w600))),
          for (var i = 0; i < p['do'].list.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${i + 1}. ', style: const TextStyle(fontWeight: FontWeight.w700)),
                Expanded(child: Text('${p['do'].list[i]}')),
                if (onStepTask != null) TextButton(onPressed: () => onStepTask!(i), child: Text(tr('Make it a task'))),
              ]),
            ),
        ] else
          SelectableText(text.replaceAll(RegExp(r'^\s*#{2,3}\s+', multiLine: true), '')),
        Row(children: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) toast(context, tr('Copied'));
            },
            child: Text(tr('Copy')),
          ),
          if (onAgain != null) TextButton(onPressed: onAgain, child: Text(tr('Ask again'))),
        ]),
      ]),
    );
  }
}

// ======================================================================================================
// One finding
// ======================================================================================================

const _aiAsk = {'explain': 'Explain', 'why_dropped': 'Explain with AI', 'titles': 'Suggest titles', 'brief': 'Write a brief', 'faq': 'Write an FAQ', 'compete': 'Which page to keep', 'weekly': 'AI summary'};

class InsightPage extends ConsumerStatefulWidget {
  const InsightPage({super.key, required this.id});
  final int id;
  @override
  ConsumerState<InsightPage> createState() => _InsightPageState();
}

class _InsightPageState extends ConsumerState<InsightPage> {
  final Map<String, J> _asked = {}; // purpose → answer asked here, in this language
  final Set<String> _writing = {};
  J? _rivals;
  bool _rivalsFailed = false;
  int _polls = 0;
  Timer? _timer;
  final Set<int> _rvOpen = {};

  Req get _req => Req('insights/${widget.id}');

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _loadRivals(int from) async {
    try {
      final Object? r = await Api.instance.get('insights/$from/rivals');
      if (!mounted) return;
      setState(() {
        _rivals = r.map;
        _rivalsFailed = false;
      });
      if (r.map['status'] == 'reading' && _polls < 20) {
        _polls++;
        _timer = Timer(Duration(milliseconds: 3000 + _polls * 1000), () => _loadRivals(from));
      }
    } catch (_) {
      if (mounted) setState(() => _rivalsFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(apiGet(_req));
    ref.watch(apiGet(_aiReq));
    return v.when(
      skipLoadingOnReload: true,
      loading: () => DetailPage(title: tr('Insight'), children: const [Loading(blocks: 4)]),
      error: (e, _) => DetailPage(title: tr('Insight'), children: [Failed(e, onRetry: () => ref.invalidate(apiGet(_req)))]),
      data: (raw) {
        final f = raw.map;
        final from = f['rivals_from'].integer;
        if (from != null && _rivals == null && !_rivalsFailed && _timer == null) {
          _timer = Timer(Duration.zero, () => _loadRivals(from));
        }
        return _page(context, f);
      },
    );
  }

  Widget _page(BuildContext context, J f) {
    final c = C.of(context);
    final e = f['evidence'].map;
    final change = f['kind'] == 'change';
    final many = ref.watch(siteProvider) == null;
    final access = ref.watch(accessProvider);
    final title = change ? tr('Change breakdown') : titleOf(f);
    final sub = change
        ? ''
        : [kindName(f), if (many && f['host'] != null) '${f['host']}', if (f['task'] != null) tr(f['task'] == 'done' ? 'Task done' : 'Task open')].join(' · ');
    final onPage = !change && f['page'] != null && pageIsSubject.contains(f['kind']);
    final done = (f['kind'] == 'task_result' || f['kind'] == 'note_result') && e['ready'] == true;
    num? pick(String k) => done ? e['after'].map[k].number : e[k].number;
    num? pickBefore(String k) => done ? e['before'].map[k].number : e['${k}_before'].number;
    final stake = f['at_stake'].number ?? 0;
    final cards = change
        ? [
            NumCard(label: tr('Clicks'), value: Fmt.n(e['now'].map['clicks'].number), change: ChangePill(now: e['now'].map['clicks'].number, before: e['before'].map['clicks'].number), sub: '${Fmt.n(e['before'].map['clicks'].number)} → ${Fmt.n(e['now'].map['clicks'].number)}'),
            NumCard(label: tr('Impressions'), value: Fmt.n(e['now'].map['impressions'].number), change: ChangePill(now: e['now'].map['impressions'].number, before: e['before'].map['impressions'].number)),
          ]
        : [
            NumCard(
              label: tr(f['group'] == 'changed' && lossKinds.contains(f['kind']) ? 'Lost / month' : 'Clicks a month at stake'),
              value: stake >= 1 ? Fmt.n(stake.round()) : '—',
              sub: leadsLine(e).isNotEmpty ? leadsLine(e) : (stake >= 1 ? null : tr('Not counted for this kind')),
              tip: stakeWords(f).isEmpty ? null : stakeWords(f),
            ),
            if (pick('clicks') != null || pickBefore('clicks') != null)
              NumCard(label: tr('Clicks'), value: Fmt.n(pick('clicks')), change: ChangePill(now: pick('clicks'), before: pickBefore('clicks')), sub: pickBefore('clicks') == null ? null : '${Fmt.n(pickBefore('clicks'))} → ${Fmt.n(pick('clicks'))}'),
            if (pick('impressions') != null || pickBefore('impressions') != null)
              NumCard(label: tr('Impressions'), value: Fmt.n(pick('impressions')), change: ChangePill(now: pick('impressions'), before: pickBefore('impressions'))),
            if (pick('position') != null || pickBefore('position') != null)
              NumCard(label: tr('Position'), value: dec1(pick('position')), change: ChangePill(now: pick('position'), before: pickBefore('position'), unit: 'places'), sub: pickBefore('position') == null ? null : '${dec1(pickBefore('position'))} → ${dec1(pick('position'))}'),
            if (e['click_rate'] != null) NumCard(label: tr('Click rate'), value: '${Fmt.n(e['click_rate'].number, decimals: 1)}%', sub: e['expected_rate'] == null ? null : trf('usual {u}%', {'u': Fmt.n(e['expected_rate'].number, decimals: 1)})),
          ];
    final series = f['series'].list;
    final lines = [
      if (series.length > 1) dayLine(tr('Clicks, day by day'), series, 'clicks', everyDay: false),
      if (series.length > 1 && f['kind'] != 'odd_day' && !change && series.where((p) => p.map['position'] != null).length > 1) dayLine(tr('Position'), series, 'position', everyDay: false, invert: true),
    ];
    final canTask = access.canEdit('tasks') && !change && f['task'] == null;
    final canTrack = access.canEdit('keywords') && !change && f['query'] != null && e['tracked'] != true && !mixKinds.contains(f['kind']);
    final canDismiss = access.canEdit('insights') && !change;
    return DetailPage(
      title: title,
      sub: sub.isEmpty ? null : Text(sub),
      actions: [if (onPage || (f['page'] != null && !change)) IconButton(tooltip: tr('Open page'), icon: const Icon(LucideIcons.externalLink, size: 19), onPressed: () => openAddress(f['page'].str))],
      bottom: change
          ? null
          : Wrap(spacing: 8, runSpacing: 8, children: [
              if (canTask) FilledButton.icon(onPressed: () => _task(context, f), icon: const Icon(LucideIcons.squareCheck, size: 16), label: Text(tr('Create task'))),
              if (canTrack)
                OutlinedButton.icon(
                  onPressed: () async {
                    if (await showTrack(context, ref, ['${f['query']}'], host: f['host'].str)) reload(ref, _req);
                  },
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: Text(tr('Track')),
                ),
              if (canDismiss && f['status'] == 'dismissed') OutlinedButton(onPressed: () => _dismiss(context, f, undo: true), child: Text(Words.lang == 'fr' ? 'La remettre' : 'Bring it back')),
              if (canDismiss && f['status'] == 'open') OutlinedButton(onPressed: () => _dismiss(context, f), child: Text(Words.lang == 'fr' ? 'Pas utile' : 'Not useful')),
              if (access.canEdit('notes') && (f['query'] != null || f['page'] != null))
                OutlinedButton.icon(onPressed: () => _note(context, f), icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Add a note'))),
            ]),
      children: [
        if (change) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(_answer(f), style: TextStyle(color: c.text2))),
        NumWrap(cards: cards),
        if (lines.isNotEmpty) SwitchChart(lines: lines),
        ..._aiSection(context, f),
        if (!change) ..._todo(context, f),
        if (f['rivals_from'] != null) ..._rivalsSection(context, f),
        ..._facts(context, f),
        if (f['status'] == 'dismissed') NoteLine(tr('Hidden as not useful. Comes back if it doubles.')),
      ],
    );
  }

  String _answer(J ch) {
    final e = ch['evidence'].map;
    final now = e['now'].map, before = e['before'].map;
    if (e['steady'] == true) return trf('Clicks are steady: {a} in the last 28 days, {b} before.', {'a': Fmt.n(now['clicks'].number), 'b': Fmt.n(before['clicks'].number)});
    final up = (e['change'].number ?? 0) > 0;
    var s = trf(up ? 'Clicks rose {p}% ({b} → {a}).' : 'Clicks fell {p}% ({b} → {a}).', {'p': Fmt.n((e['percent'].number ?? 0).abs()), 'a': Fmt.n(now['clicks'].number), 'b': Fmt.n(before['clicks'].number)});
    final bi = before['impressions'].number, ni = now['impressions'].number;
    if (bi != null && bi != 0 && ni != null) {
      final p = ((ni - bi) / bi * 100).round();
      s += ' ${trf(p >= 0 ? 'Impressions rose {p}%.' : 'Impressions fell {p}%.', {'p': Fmt.n(p.abs())})}';
    }
    return s;
  }

  List<Widget> _todo(BuildContext context, J f) {
    final c = C.of(context);
    final e = f['evidence'].map;
    final onPage = f['page'] != null && pageIsSubject.contains(f['kind']);
    final words = <Widget>[
      if ((f['at_stake'].number ?? 0) >= 1 && stakeWords(f).isNotEmpty) Text('${tr('How clicks at stake are counted')}: ${stakeWords(f)}', style: TextStyle(fontSize: 12.5, color: c.muted)),
      if (e['ai_overview'] is Map)
        Text(trf('Counted at {p}%: an AI Overview shows on this search ({d}) and takes some clicks.', {'p': Fmt.n(((e['ai_overview'].map['share'].number ?? 0) * 100).round()), 'd': Day.valid('${e['ai_overview'].map['checked']}'.split('T').first) ? Fmt.dayShort('${e['ai_overview'].map['checked']}'.split('T').first) : ''}), style: TextStyle(fontSize: 12.5, color: c.muted)),
      if (f['page'] != null && !onPage) InkWell(onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'page', 'value': '${f['page']}'}).toString()), child: Text(pathOf(f['page'].str), style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600))),
      if (reasonOf(f).isNotEmpty) Text(reasonOf(f)),
      if (f['kind'] == 'no_demand') Text(tr('It may be too rare for Google to report.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
      if (onPageLine(f).isNotEmpty) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(LucideIcons.fileText, size: 15, color: c.muted), const SizedBox(width: 6), Expanded(child: Text(onPageLine(f)))]),
      if (doLine(f).isNotEmpty) Text(doLine(f), style: const TextStyle(fontWeight: FontWeight.w600)),
    ];
    if (words.isEmpty) return const [];
    return [
      SubHead(padding: searchHeadPad, tr('What to do')),
      Panel(padding: const EdgeInsets.fromLTRB(14, 12, 14, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final w in words) Padding(padding: const EdgeInsets.only(bottom: 6), child: w)])),
    ];
  }

  // ---- AI ------------------------------------------------------------------------------------------------------
  List<Widget> _aiSection(BuildContext context, J f) {
    final info = f['ai'].map;
    final purposes = info['purposes'].list.map((p) => '$p').toList();
    if (purposes.isEmpty) return const [];
    final c = C.of(context);
    final ai = ref.watch(apiGet(_aiReq)).value?.map;
    final provider = '${info['provider'] ?? 'none'}';
    final kept = {...info['kept'].map[Words.lang].map.map((k, v) => MapEntry(k, v.map)), ..._asked};
    final head = SubHead(tr('With AI'), trailing: provider == 'none' ? null : Padding(padding: const EdgeInsets.only(right: 6), child: Text(tr(provider == 'claude' ? 'Claude (Anthropic key)' : 'Free models (OpenRouter)'), style: TextStyle(fontSize: 12, color: c.muted))));
    if (provider == 'none') {
      final admin = ref.watch(accessProvider).canAdmin();
      return [
        head,
        NoteLine(tr('No AI chosen yet, so nothing is sent. Pick one in Settings → AI.'), action: admin ? tr('Pick the AI for this site') : null, onAction: admin ? () => _pickAi(context, f) : null),
      ];
    }
    final ready = ai?['keys'].map[provider] == true;
    if (!ready && kept.isEmpty) {
      return [head, NoteLine(tr(provider == 'claude' ? 'Paste an Anthropic key in Settings to use Claude here.' : 'Connect OpenRouter in Settings, or pick Claude for this site.'), action: tr('Open Settings'), onAction: () => context.go('/more/settings'))];
    }
    return [
      head,
      for (final p in purposes)
        if (kept[p] != null) AiAnswer(answer: kept[p]!, onAgain: ready ? () => _askAi(context, f, p, provider, again: true) : null, onStepTask: p == 'why_dropped' ? (i) => _stepTask(context, f, kept[p]!, i) : null),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
        child: Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in purposes)
            if (kept[p] == null)
              OutlinedButton.icon(
                onPressed: !ready || _writing.contains(p) ? null : () => _askAi(context, f, p, provider),
                icon: _writing.contains(p) ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.sparkles, size: 15),
                label: Text(_writing.contains(p) ? tr('Writing…') : tr(_aiAsk[p] ?? p)),
              ),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
        child: Text(tr(purposes.contains('why_dropped') ? 'Sends only the facts on this panel, the page\'s title and headings, and what the sites above you changed.' : 'Sends only the numbers above and the page\'s title and headings.'), style: TextStyle(fontSize: 12, color: c.muted)),
      ),
    ];
  }

  Future<void> _askAi(BuildContext context, J f, String purpose, String provider, {bool again = false}) async {
    if (!await aiAllowed(context, ref, provider, _aiAsk[purpose] ?? purpose)) return;
    setState(() => _writing.add(purpose));
    try {
      final Object? a = await Api.instance.post('insights/${f['id']}/ai', {'purpose': purpose, 'lang': Words.lang, 'again': again});
      if (mounted) setState(() => _asked[purpose] = a.map);
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _writing.remove(purpose));
    }
  }

  Future<void> _pickAi(BuildContext context, J f) async {
    final pick = await pickOne<String>(context, title: trf('AI for {site}', {'site': '${f['host']}'}), options: [('none', tr('No AI (nothing is sent)')), ('openrouter', tr('Free models (OpenRouter)')), ('claude', tr('Claude (Anthropic key)'))], current: 'none');
    if (pick == null || pick == 'none' || !context.mounted) return;
    if (await attempt(context, () => Api.instance.put('insights/ai', {'sites': [{'id': f['site_id'], 'provider': pick}]}), done: tr('AI choice saved'))) {
      ref.invalidate(apiGet(_aiReq));
      reload(ref, _req);
    }
  }

  // ---- task, note, not useful ----------------------------------------------------------------------------------
  Future<void> _task(BuildContext context, J f, {({String title, String key, String description, List<String> facts})? step}) async {
    final e = f['evidence'].map;
    final keywords = f['query'] != null ? ['${f['query']}'] : e['queries'].list.map((q) => '${q.map['query'] ?? ''}').where((q) => q.isNotEmpty).take(5).toList();
    final made = await showNewTaskSimple(context, ref,
        siteId: f['site_id'].integer,
        title: step?.title ?? titleOf(f),
        keywords: keywords,
        pages: f['page'] != null ? ['${f['page']}'] : const [],
        description: step?.description ?? [if (e['path'] != null) '${f['page']}', onPageLine(f), doLine(f)].where((s) => s.isNotEmpty).join('\n'),
        source: {
          'type': 'search', 'key': step?.key ?? f['key'], 'label': '${tr('Search insights')}: ${kindName(f)}', 'host': f['host'],
          'facts': [...?step?.facts, reasonOf(f), if ((f['at_stake'].number ?? 0) >= 1) '${Fmt.n(f['at_stake'].number!.round())} ${tr('clicks a month at stake')}'].where((s) => s.isNotEmpty).toList(),
          'link': '#insights/${f['id']}',
        });
    if (made) reload(ref, _req);
  }

  void _stepTask(BuildContext context, J f, J answer, int i) {
    final p = answer['parsed'].map;
    final step = '${p['do'].list[i]}';
    _task(context, f, step: (
      title: step.length > 140 ? '${step.substring(0, 139)}…' : step,
      key: '${f['key']}#step${i + 1}',
      description: [step, '', '${tr('Cause')}: ${p['cause']}', ...p['proof'].list.map((x) => '- $x')].join('\n'),
      facts: ['${p['cause']}'],
    ));
  }

  Future<void> _note(BuildContext context, J f) async {
    final site = f['site_id'].integer ?? ref.read(siteProvider);
    final options = [if (f['query'] != null) ('keyword', '“${f['query']}”'), if (f['page'] != null) ('page', pathOf(f['page'].str))];
    var which = options.first.$1;
    if (options.length > 1) {
      final pick = await pickOne<String>(context, title: tr('Add a note'), options: options);
      if (pick == null) return;
      which = pick;
    }
    if (!context.mounted) return;
    await showAddNote(context, ref, which == 'keyword' ? NoteAbout('keyword', keyword: '${f['query']}', siteId: site, label: '“${f['query']}”') : NoteAbout('page', pageUrl: '${f['page']}', siteId: site, label: pathOf(f['page'].str)));
  }

  Future<void> _dismiss(BuildContext context, J f, {bool undo = false}) async {
    final id = f['id'].integer!;
    try {
      await Api.instance.post('insights/$id/dismiss', {'undo': undo});
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
      return;
    }
    // Every list of findings is asked again.
    for (final g in insightTabs) {
      for (final s in insightStatuses) {
        ref.invalidate(apiGet(Req('insights', {'group': g.$1, 'status': s.$1, if (ref.read(siteProvider) != null) 'site_id': ref.read(siteProvider)})));
      }
    }
    ref.invalidate(apiGet(_req));
    if (!context.mounted) return;
    if (undo) {
      toast(context, tr('Brought back'));
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    context.pop();
    messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
      content: Text(tr('Hidden. Comes back if it doubles.')),
      action: SnackBarAction(label: tr('Undo'), onPressed: () async {
        try {
          await Api.instance.post('insights/$id/dismiss', {'undo': true});
          for (final g in insightTabs) {
            for (final s in insightStatuses) {
              ref.invalidate(apiGet(Req('insights', {'group': g.$1, 'status': s.$1, if (ref.read(siteProvider) != null) 'site_id': ref.read(siteProvider)})));
            }
          }
        } catch (_) {/* nothing more to say */}
      }),
    ));
  }

  // ---- who passed you ------------------------------------------------------------------------------------------
  List<Widget> _rivalsSection(BuildContext context, J f) {
    final c = C.of(context);
    final r = _rivals;
    final head = SubHead(padding: searchHeadPad, tr('Who passed you'));
    if (_rivalsFailed) return [head, NoteLine(tr("Couldn't load who passed you."), action: tr('Try again'), onAction: () => _loadRivals(f['rivals_from'].integer!))];
    if (r == null) return [head, const Padding(padding: EdgeInsets.fromLTRB(16, 0, 16, 12), child: LinearProgressIndicator(minHeight: 2))];
    final cards = r['cards'].list.map((x) => x.map).toList();
    final notFollowed = r['not_followed'].list.map((x) => x.map).toList();
    final me = r['me'].map;
    String pos(J p) => p['before'] != null ? '${Fmt.n(p['before'].number)} → ${Fmt.n(p['now'].number)}' : Fmt.n(p['now'].number);
    final canFollow = ref.watch(accessProvider).canEdit('competitors');
    return [
      head,
      if (r['keyword'] != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('${tr('On')} “${r['keyword']}” · ${tr('You')} ${me['before'] != null ? '${Fmt.n(me['before'].number)} → ' : ''}${me['now'] == null ? '—' : Fmt.n(me['now'].number)}${me['url'] != null ? ' · ${pathOf(me['url'].str)}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2))),
      if (cards.isEmpty) NoteLine(tr(notFollowed.isNotEmpty ? 'No site you follow is above you on this search.' : "Nobody passed you on this search's last check.")),
      if (cards.isNotEmpty && r['status'] == 'reading') NoteLine(tr('Reading their pages now. This takes a minute.'), icon: LucideIcons.loader),
      if (cards.isNotEmpty && r['status'] == 'waiting') NoteLine(tr("Today's page reads are used up. The rest are read tomorrow.")),
      for (var i = 0; i < cards.length; i++) _rivalCard(context, cards[i], i, pos),
      if (notFollowed.isNotEmpty) ...[
        SubHead(padding: searchHeadPad, tr('Above you, not followed')),
        Panel(
          child: Column(children: [
            for (final n in notFollowed)
              RowTile(
                leading: DomainLogo('${n['host']}', size: 20),
                title: Text('${n['host']}'),
                sub: Text('${tr('pos.')} ${Fmt.n(n['position'].map['now'].number)}${n['tracking'] == 'off' ? ' · ${tr('Paused')}' : ''}'),
                trailing: canFollow ? OutlinedButton(onPressed: () => _follow(context, f, n), child: Text(tr(n['tracking'] == 'off' ? 'Follow again' : 'Follow'))) : null,
                onTap: () => openAddress(n['url'].str),
              ),
          ]),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr("Followed sites' pages are read and compared. Others are only listed."), style: TextStyle(fontSize: 12, color: c.muted))),
      ],
    ];
  }

  Widget _rivalCard(BuildContext context, J card, int i, String Function(J) pos) {
    final c = C.of(context);
    const fields = {'title': 'Title', 'meta': 'Description', 'h1': 'Main heading', 'headings': 'Headings', 'words': 'Words', 'years': 'Years named', 'questions': 'FAQ questions', 'sections': 'Text', 'schema': 'Structured data', 'modified': 'Last updated', 'published': 'Published'};
    String plain(Object? v) => v == null || v == '' || (v is List && v.isEmpty) ? '—' : v is num ? Fmt.n(v) : (v is List ? v.join(', ') : '$v');
    String when() {
      if (card['read'] != true) return tr('Not read yet');
      if (card['unreadable'] == true) return tr("Couldn't read their page");
      const sources = {'stored': 'Our stored copy', 'wayback': 'From the Wayback Machine'};
      final src = sources[card['before_source']];
      if (src == null) return tr('No earlier copy: what they have now');
      final at = '${card['before_at'] ?? ''}'.split('T').first;
      return '${trf(card['changed'] == true ? 'Changed since {d}' : 'No change since {d}', {'d': Day.valid(at) ? Fmt.day(at) : ''})} · ${tr(src)}';
    }

    Widget fieldRow(J r) {
      final added = r['added'].list, removed = r['removed'].list;
      final value = added.isNotEmpty || removed.isNotEmpty
          ? [...added.take(3).map((x) => '+ $x'), ...removed.take(2).map((x) => '− $x')].join('\n')
          : r['before'] == null
              ? plain(r['after'])
              : '${plain(r['before'])} → ${plain(r['after'])}';
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(fields[r['field']] ?? '${r['field']}'), style: TextStyle(fontSize: 12, color: c.muted, fontWeight: FontWeight.w600)),
          Text(value, style: const TextStyle(fontSize: 13)),
          if (r['field'] != 'sections') Row(children: [Who(tr('You'), you: true), const SizedBox(width: 6), Expanded(child: Text(plain(r['mine']), style: TextStyle(fontSize: 12.5, color: c.text2)))]),
        ]),
      );
    }

    final extra = card['extra'].list.map((x) => x.map).toList();
    final open = _rvOpen.contains(i);
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          DomainLogo('${card['host']}', size: 20),
          const SizedBox(width: 8),
          Expanded(child: Who('${card['host']}')),
          if (card['passed'] == true) Padding(padding: const EdgeInsets.only(right: 6), child: Tag(tr('Passed you'), fg: c.down, bg: c.downPale)),
          Text(pos(card['position'].map), style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
        InkWell(onTap: () => openAddress(card['url'].str), child: Padding(padding: const EdgeInsets.only(top: 4), child: Text(pathOf(card['url'].str), style: TextStyle(color: c.blueText, fontSize: 12.5)))),
        Text(when(), style: TextStyle(fontSize: 12, color: c.muted)),
        for (final r in card['rows'].list) fieldRow(r.map),
        if (open) for (final r in extra) fieldRow(r),
        if (extra.isNotEmpty) Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: () => setState(() => open ? _rvOpen.remove(i) : _rvOpen.add(i)), child: Text(open ? tr('Show less') : trf('+{n} more', {'n': card['more'] ?? extra.length})))),
      ]),
    );
  }

  Future<void> _follow(BuildContext context, J f, J n) async {
    final site = f['site_id'].integer ?? ref.read(siteProvider);
    final id = n['competitor_id'].integer;
    try {
      if (id != null) {
        await Api.instance.put('competitors/$id/tracking', {'site_id': site, 'tracking': 'on'});
      } else {
        await Api.instance.post('competitors', {'site_id': site, 'address': '${n['host']}'});
      }
      final Object? r = await Api.instance.post('insights/${f['rivals_from']}/rivals');
      if (!mounted) return;
      setState(() => _rivals = r.map);
      if (context.mounted) toast(context, trf('Following {h}. Its page is read now.', {'h': '${n['host']}'}));
      if (r.map['status'] == 'reading') {
        _polls = 1;
        _timer = Timer(const Duration(seconds: 3), () => _loadRivals(f['rivals_from'].integer!));
      }
    } on ApiError catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  // ---- the facts behind it -------------------------------------------------------------------------------------
  List<Widget> _facts(BuildContext context, J f) {
    final c = C.of(context);
    final e = f['evidence'].map;
    final kind = '${f['kind']}';
    final out = <Widget>[];
    void list(String title, List<Widget> rows) {
      if (rows.isEmpty) return;
      out.add(DetailList(title: tr(title), rows: rows, limit: 20));
    }

    Widget q(J x, {String? tag}) => RowTile(
          title: Text('${x['query']}'),
          sub: Text([
            ?tag,
            if (x['position_before'] != null || x['position'] != null) '${tr('pos.')} ${x['position_before'] != null ? '${dec1(x['position_before'].number)} → ' : ''}${dec1(x['position'].number)}',
            if (x['impressions'] != null && x['clicks_before'] == null) '${Fmt.n(x['impressions'].number)} ${tr('impressions')}',
          ].join(' · ')),
          trailing: Text(x['clicks_before'] != null ? '${Fmt.n(x['clicks_before'].number)} → ${Fmt.n(x['clicks'].number)}' : '${Fmt.n(x['clicks'].number)} ${tr('clicks')}', style: const TextStyle(fontWeight: FontWeight.w600)),
          onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'query', 'value': '${x['query']}'}).toString()),
        );

    if (kind == 'change') {
      final ps = e['parts'].map.entries.where((x) => (x.value.number ?? 0).round() != 0).toList()..sort((a, b) => b.value.number!.abs().compareTo(a.value.number!.abs()));
      out.add(SubHead(padding: searchHeadPad, tr('Why')));
      out.add(FactList([for (final p in ps) (tr((p.value.number ?? 0) > 0 ? parts[p.key]!.$1 : parts[p.key]!.$2), signed(p.value.number!))]));
      if (e['last_year'] is Map) {
        final ly = e['last_year'].map;
        out.add(NoteLine('${e['seasonal'] == true ? '${tr('Seasonal')}: ' : ''}${trf('Same weeks last year: {a} → {b} clicks ({p}%).', {'a': Fmt.n(ly['clicks_before'].number), 'b': Fmt.n(ly['clicks'].number), 'p': signed(ly['percent'].number ?? 0)})}'));
      }
      if (e['brand'] is Map) {
        final b = e['brand'].map;
        out.add(SubHead(padding: searchHeadPad, tr('Brand and non-brand searches')));
        out.add(FactList([(tr('Brand'), '${Fmt.n(b['brand'].map['clicks_before'].number)} → ${Fmt.n(b['brand'].map['clicks'].number)}'), (tr('Non-brand'), '${Fmt.n(b['other'].map['clicks_before'].number)} → ${Fmt.n(b['other'].map['clicks'].number)}')]));
      }
      final movers = e['movers'].map.entries.where((x) => x.value.list.isNotEmpty).toList()..sort((a, b) => (e['parts'].map[b.key].number ?? 0).abs().compareTo((e['parts'].map[a.key].number ?? 0).abs()));
      for (final g in movers.take(3)) {
        final up = (e['parts'].map[g.key].number ?? 0) > 0;
        list(up ? parts[g.key]!.$1 : parts[g.key]!.$2, [
          for (final m in g.value.list.map((x) => x.map))
            RowTile(
              title: Text('${m['query']}'),
              sub: Text('${m['position_before'] != null ? '${tr('pos.')} ${dec1(m['position_before'].number)} → ${dec1(m['position'].number)} · ' : ''}${Fmt.n(m['impressions_before'].number)} → ${Fmt.n(m['impressions'].number)} ${tr('impressions')}'),
              trailing: Text(signed(m['effect'].number ?? 0), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]);
      }
      return out;
    }

    if (mixKinds.contains(kind)) {
      out.add(SubHead(padding: searchHeadPad, tr('The facts behind it')));
      out.add(FactList([
        (tr(e['same_country'] == true ? 'Search Console position, same country' : 'Search Console position, all countries'), dec1(e['position'].number)),
        (tr('Last check'), e['scraped'] != null ? Fmt.n(e['scraped'].number) : e['depth'] != null ? '>${e['depth']}' : '—'),
        if (e['was'] != null) (tr('Previous check'), Fmt.n(e['was'].number)),
        if (e['expected_rate'] != null) (tr('Usual rate'), '${Fmt.n(e['expected_rate'].number, decimals: 1)}%'),
      ]));
      final checked = '${e['checked'] ?? ''}'.split('T').first;
      out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(trf('Checked {d} with {tool} from {place}, top {n}.', {'d': Day.valid(checked) ? Fmt.dayShort(checked) : '', 'tool': '${e['tool'] ?? ''}', 'place': '${e['location'] ?? '—'}', 'n': Fmt.n(e['depth'].number ?? 0)}), style: TextStyle(fontSize: 12, color: c.muted))));
      if (e['clicked_page'] != null) out.add(FactList([(tr('Shown'), pathOf(e['ranking_page'].str)), (tr('Clicked'), pathOf(e['clicked_page'].str))]));
      list('Who ranks for it', [
        for (final r in e['results'].list.map((x) => x.map))
          RowTile(
            leading: Text('${r['position']}', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
            title: Row(children: [DomainLogo('${r['host']}', size: 16, them: r['mine'] != true), const SizedBox(width: 6), Flexible(child: r['mine'] == true ? Who('${r['host']}', you: true) : r['rival'] == true ? Who('${r['host']}') : Text('${r['host']}'))]),
            onTap: r['url'] == null ? null : () => openAddress(r['url'].str),
          ),
      ]);
      if (e['also'].list.isNotEmpty) out.add(NoteLine('${tr('Also')}: ${e['also'].list.map((k) => tr(insightKinds['$k']?.$1 ?? '$k')).join(', ')}'));
      return out;
    }

    if (f['detail'] is Map && pagePanelKinds.contains(kind)) {
      final dt = f['detail'].map;
      final sp = e['split'].map;
      if (sp.isNotEmpty) {
        out.add(SubHead(padding: searchHeadPad, tr('Why')));
        out.add(FactList([
          (tr('Ranking'), signed(sp['ranking'].number ?? 0)),
          (tr('Click rate'), signed(sp['click_rate'].number ?? 0)),
          (tr('Searches'), signed(sp['searches'].number ?? 0)),
          if ((sp['other'].number ?? 0).round() != 0) (tr('Hidden searches'), signed(sp['other'].number!)),
        ]));
        out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr('Clicks lost or won by each cause, over its own searches.'), style: TextStyle(fontSize: 12, color: c.muted))));
      }
      const qTag = {'places': 'Lost places', 'new': 'New', 'gone': 'Gone', 'other_page': 'Another page took it', 'click_rate': 'Same place, fewer clicks'};
      final aio = dt['aio'].map;
      final qs = e['queries'].list.take(5).map((x) => x.map).toList();
      if (qs.isEmpty) {
        out.add(SubHead(padding: searchHeadPad, tr('Searches behind it')));
        out.add(NoteLine(tr('Google names none of its searches: they are all too rare.')));
      } else {
        list('Searches behind it', [for (final x in qs) q(x, tag: [if (x['tag'] != null) tr(qTag[x['tag']] ?? '${x['tag']}'), if (aio[x['query']] != null) tr('AI Overview')].join(' · '))]);
      }
      final g = dt['google'] is Map ? dt['google'].map : e['google'].map;
      out.add(SubHead(padding: searchHeadPad, tr('Google index')));
      if (g.isEmpty) {
        out.add(NoteLine(tr("Not asked yet: Google's answer comes with the next index check.")));
      } else {
        const states = {'indexed': 'Indexed', 'not_indexed': 'Not indexed', 'unknown': "Google doesn't know this page", 'error': "Couldn't ask Google"};
        final asked = '${g['checked'] ?? ''}'.split('T').first, crawled = '${g['crawled'] ?? ''}'.split('T').first;
        out.add(FactList([
          (tr(states[g['state']] ?? '${g['state']}'), Day.valid(asked) ? trf('Asked {d}', {'d': Fmt.dayShort(asked)}) : ''),
          if (g['coverage'] != null && g['state'] != 'indexed') (tr('Coverage'), '${g['coverage']}'),
          if (Day.valid(crawled)) (tr('Last crawl'), Fmt.dayShort(crawled)),
          if (g['google_canonical'] != null) (tr('Google chose another address'), pathOf(g['google_canonical'].str)),
        ]));
      }
      final ed = dt['edit'].map;
      if (ed.isNotEmpty) {
        out.add(SubHead(padding: searchHeadPad, tr('Did my page change?')));
        final since = '${ed['since'] ?? ''}'.split('T').first;
        if (ed['read'] != true) {
          out.add(NoteLine(tr("The page reader hasn't read this page yet, so its edits can't be seen.")));
        } else if (ed['events'].list.isEmpty) {
          out.add(NoteLine(trf('No edit seen in the {n} days before {d}.', {'n': Fmt.n(ed['days'].number ?? 14), 'd': Day.valid(since) ? Fmt.dayShort(since) : ''})));
        } else {
          const ek = {'title': 'Title', 'meta': 'Description', 'h1': 'Main heading', 'headings': 'Headings', 'canonical': 'Canonical', 'robots': 'Robots', 'schema': 'Structured data', 'content': 'Text'};
          out.add(FactList([for (final ev in ed['events'].list.map((x) => x.map)) (tr(ek[ev['kind']] ?? '${ev['kind']}'), '${ev['before'] ?? ''} → ${ev['after'] ?? ''}')]));
        }
      }
      if (e['last_year'] is Map) {
        final ly = e['last_year'].map;
        out.add(SubHead(padding: searchHeadPad, tr('Same weeks last year')));
        out.add(FactList([(tr('Clicks'), '${Fmt.n(ly['clicks_before'].number)} → ${Fmt.n(ly['clicks'].number)} (${signed(ly['percent'].number ?? 0)}%)')]));
        if (e['seasonal'] == true) out.add(NoteLine('${tr('Seasonal')}: ${tr('So it counts half.')}'));
      }
      if (dt['console'] != null) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
          child: OutlinedButton.icon(onPressed: () => openAddress(dt['console'].str), icon: const Icon(LucideIcons.externalLink, size: 16), label: Text(tr('Open in Search Console'))),
        ));
        out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr('This page, last 28 days against the 28 before.'), style: TextStyle(fontSize: 12, color: c.muted))));
      }
      return out;
    }

    // Every other kind: its numbers, then what's behind it.
    final rows = <(String, String)>[
      if (e['peak'] != null) (tr('Best 4 weeks, a week'), dec1(e['peak'].number)),
      if (e['last'] != null) (tr('Last 4 weeks, a week'), dec1(e['last'].number)),
      if (e['usual'] != null) (tr('Usual that weekday'), Fmt.n(e['usual'].number!.round())),
      if (e['expected_rate'] != null) (tr('Usual rate'), '${Fmt.n(e['expected_rate'].number, decimals: 1)}%'),
      if (e['target_rate'] != null) (trf('Usual at position {p}', {'p': '${e['target']}'}), '${Fmt.n(e['target_rate'].number, decimals: 1)}%'),
      if (Day.valid(e['last_seen'].str)) (tr('Last seen on Google'), Fmt.day(e['last_seen'].str!)),
    ];
    if (rows.isNotEmpty) {
      out.add(SubHead(padding: searchHeadPad, tr('The facts behind it')));
      out.add(FactList(rows));
    }
    if (e['last_year'] is Map) {
      final ly = e['last_year'].map;
      out.add(NoteLine('${e['seasonal'] == true ? '${tr('Seasonal')}: ' : ''}${trf('Same weeks last year: {a} → {b} clicks ({p}%).', {'a': Fmt.n(ly['clicks_before'].number), 'b': Fmt.n(ly['clicks'].number), 'p': signed(ly['percent'].number ?? 0)})}${e['seasonal'] == true ? ' ${tr('So it counts half.')}' : ''}'));
    }
    if (leadsLine(e).isNotEmpty) {
      final lr = e['lead_rate'].map;
      out.add(NoteLine('${leadsLine(e)} ${tr('at stake')} (${trf(lr['basis'] == 'page' ? 'this page converts {r}% of visits' : 'the site converts {r}% of visits', {'r': Fmt.n(lr['rate'].number ?? 0, decimals: 1)})})'));
    }
    if (f['page'] != null && !pageIsSubject.contains(kind)) out.add(NoteLine('${tr('Page that ranks')}: ${pathOf(f['page'].str)}', icon: LucideIcons.fileText));
    final qsTitle = const {'questions': 'Questions', 'topic': 'Its biggest searches', 'page_near': 'Searches just past page 1'}[kind] ?? 'Queries behind it';
    list(qsTitle, [for (final x in e['queries'].list.map((x) => x.map)) q(x)]);
    if (e['variants'].list.isNotEmpty) {
      list('Its addresses on Google', [
        for (final v in e['variants'].list.map((x) => x.map))
          RowTile(title: Text('${v['page']}', overflow: TextOverflow.ellipsis), sub: Text('${tr('pos.')} ${dec1(v['position'].number)} · ${Fmt.n(v['clicks'].number)} ${tr('clicks')}'), trailing: Text(Fmt.n(v['impressions'].number))),
      ]);
      out.add(NoteLine(tr('Google adds them up once they point to one.')));
    }
    if (e['pages'].list.isNotEmpty) {
      list('Pages sharing it', [
        for (final p in e['pages'].list.map((x) => x.map))
          RowTile(
            title: Text(pathOf(p['page'].str), overflow: TextOverflow.ellipsis),
            sub: Text('${tr('pos.')} ${dec1(p['position'].number)} · ${Fmt.n(p['clicks'].number)} ${tr('clicks')}'),
            trailing: Text('${Fmt.n(p['share'].number)}%', style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'page', 'value': '${p['page']}'}).toString()),
          ),
      ]);
    }
    if (e['before'] is Map && e['after'] is Map) {
      final b = e['before'].map, a = e['after'].map;
      final doneDay = '${e['done'] ?? ''}'.split('T').first;
      out.add(SubHead(padding: searchHeadPad, trf('28 days before {d} vs 28 days from a week after', {'d': Day.valid(doneDay) ? Fmt.dayShort(doneDay) : ''})));
      out.add(FactList([
        (tr('Clicks'), '${Fmt.n(b['clicks'].number)} → ${Fmt.n(a['clicks'].number)}'),
        (tr('Impressions'), '${Fmt.n(b['impressions'].number)} → ${Fmt.n(a['impressions'].number)}'),
        (tr('Position'), '${dec1(b['position'].number)} → ${dec1(a['position'].number)}'),
        (tr('Click rate'), '${b['click_rate'] ?? '—'}% → ${a['click_rate'] ?? '—'}%'),
      ]));
      out.add(Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr(e['on'] == 'site' ? "Whole site, around the note's day." : e['on'] == 'keywords' ? "The task's keywords." : "The task's pages."), style: TextStyle(fontSize: 12, color: c.muted))));
    }
    if (kind == 'data_gaps') {
      out.add(NoteLine([
        if (e['partial'].list.isNotEmpty) '${tr('Days partly read')}: ${e['partial'].list.map((x) => Day.valid(x.str) ? Fmt.dayShort(x.str!) : '$x').join(', ')}.',
        if (e['verify'] is Map) trf('The last “Matches Search Console” check found {n} days that differ.', {'n': Fmt.n(e['verify'].map['days'].number)}),
      ].join(' ')));
    }
    if (e['causes'].list.isNotEmpty) {
      out.add(NoteLine('${tr('The last health test or Links Checker saw')}: ${e['causes'].list.map(causeWord).join(', ')}.', warn: true));
    } else if (kind == 'dropped_out') {
      out.add(NoteLine(tr("The last health test found nothing wrong. Check Search Console's page indexing report.")));
    }
    return out;
  }
}
