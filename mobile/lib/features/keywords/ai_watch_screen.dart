import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../common/task_sheet.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';
import 'positions_screen.dart' show fold;

/// Keywords → AI Overview watch (the web's comp-ai.js with the new design's top, ocean-market.js aiTop): for my keywords,
/// does Google show an AI Overview, am I cited, who else is, and what changed. It only reads what checks found; a keyword
/// no AI-reading tool checked is "Not checked", never "No". GET ai-watch?site_id[&competitor_id]. A competitor's page opens
/// this tab with `?competitor=<id>`: then only that competitor's keywords and changes.
class AiWatchScreen extends ConsumerStatefulWidget {
  const AiWatchScreen({super.key});
  @override
  ConsumerState<AiWatchScreen> createState() => _AiWatchScreenState();
}

const _filters = [('all', 'All'), ('overview', 'AI Overview'), ('cited', "You're cited"), ('notcited', "You're not cited"), ('notcaptured', 'Not checked')];

bool _match(String f, Map<String, Object?> r) => switch (f) {
      'overview' => r['state'] == 'present',
      'cited' => r['cited_me'] == true,
      'notcited' => r['state'] == 'present' && r['cited_me'] == false,
      'notcaptured' => r['state'] == 'not_captured',
      _ => true,
    };

const _changeWords = {
  'overview_appeared': (LucideIcons.sparkles, 'New AI Overview for {keyword}'),
  'overview_gone': (LucideIcons.minus, 'AI Overview gone for {keyword}'),
  'me_cited': (LucideIcons.circleCheck, "You're now cited for {keyword}"),
  'me_dropped': (LucideIcons.link2Off, "You're no longer cited for {keyword}"),
  'rival_cited': (LucideIcons.crosshair, '{competitor} is now cited for {keyword}'),
  'rival_dropped': (LucideIcons.minus, '{competitor} is no longer cited for {keyword}'),
};

class _AiWatchScreenState extends ConsumerState<AiWatchScreen> with AutomaticKeepAliveClientMixin {
  String _filter = 'all', _rival = '', _q = '';
  bool _allChanges = false, _numbers = false;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final site = workingSite(ref);
    String? competitor;
    try {
      competitor = GoRouterState.of(context).uri.queryParameters['competitor'];
    } catch (_) {/* not under a route that has one */}
    final fixed = int.tryParse(competitor ?? '');
    if (site == null) return ListView(children: [Empty(tr('Add a site first'), detail: tr('Keywords belong to a site.'))]);
    final req = Req('ai-watch', {'site_id': site, 'competitor_id': ?fixed});
    // A Refresh that ends may have checked these keywords: the watch reads them again.
    ref.listen(kwChangedProvider, (_, _) => reload(ref, req));
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 24), children: [
        const SiteChip(),
        const RunTray(),
        Loaded(req, blocks: 4, data: (d) => _body(context, d.map, fixed, site)),
      ]),
    );
  }

  Widget _body(BuildContext context, Map<String, Object?> d, int? fixed, int site) {
    final s = d['summary'].map;
    if ((s['tracked'].integer ?? 0) == 0) return Empty(tr('No keyword checked yet'), detail: tr('Add your keywords, then check them.'), icon: LucideIcons.sparkles);
    final keywords = [for (final k in d['keywords'].list) k.map];
    final changes = [for (final x in d['changes'].list) x.map];
    final id = fixed == null ? null : '$fixed';
    final mine = changes.where((x) => id == null || '${x['competitor_id']}' == id).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (id != null) ..._fixedTop(context, s, keywords, id) else ..._top(context, s, keywords),
      ..._note(context, s),
      ..._table(context, keywords, id),
      if (id == null) _overTime(context, [for (final p in d['trend'].list) p.map]),
      _changes(context, mine, site),
    ]);
  }

  // ---- the top: four number cards and who AI Overviews cite ----------------------------------------------------------
  List<Widget> _top(BuildContext context, Map<String, Object?> s, List<Map<String, Object?>> keywords) {
    final c = C.of(context);
    final ids = <String, int?>{for (final k in keywords) for (final x in k['competitors_cited'].list) x.map['host'].str ?? '': x.map['id'].integer};
    final rivals = [for (final r in s['rivals'].list) r.map];
    final top = rivals.firstOrNull;
    final withO = s['with_overview'].integer ?? 0;
    final tools = s['tools'].list;
    final host = ref.watch(bootProvider)?.sites.where((x) => x.id == workingSite(ref)).firstOrNull?.host ?? '';
    Widget card(String label, Widget value, String sub, {VoidCallback? onTap, Color? tone}) => Expanded(
          child: Material(
            color: c.card,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Container(
                constraints: const BoxConstraints(minHeight: 84),
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: tone ?? c.text2, fontWeight: FontWeight.w600)),
                  DefaultTextStyle.merge(style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: c.text, fontFeatures: const [FontFeature.tabularFigures()]), child: value),
                  Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
              ),
            ),
          ),
        );
    final max = math.max(1, withO);
    Widget bar(String name, int n, bool you, int? id) => InkWell(
          onTap: !you && id != null ? () => context.push('/competitors/$id') : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            child: Row(children: [
              DomainLogo(name, size: 18, them: !you),
              const SizedBox(width: 8),
              SizedBox(width: 120, child: Text(name.isEmpty ? tr('You') : name, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: you ? c.blueText : c.themText, fontWeight: FontWeight.w600))),
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(99), child: Stack(children: [Container(height: 7, color: c.track), FractionallySizedBox(widthFactor: n / max, child: Container(height: 7, color: you ? c.blue : c.them))]))),
              SizedBox(width: 34, child: Text(Fmt.n(n), textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        );
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
        child: Row(children: [
          card(tr('With AI Overview'), Text(Fmt.n(withO)), '${tr('of')} ${Fmt.n(s['captured'].number)} ${tr('checked')}${tools.isNotEmpty ? ' · ${tools.join(', ')}' : ''}', onTap: () => setState(() => _filter = 'overview')),
          const SizedBox(width: 8),
          card(tr("You're cited"), Text(Fmt.n(s['cited_me'].number)), '${tr('of')} ${Fmt.n(withO)} ${tr('overviews')}', onTap: () => setState(() => _filter = 'cited'), tone: c.blueText),
        ]),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Row(children: [
          card(tr('Not checked'), Text(Fmt.n(s['not_captured'].number)), '${tr('of')} ${Fmt.n(s['tracked'].number)} ${tr('keywords')}', onTap: () => setState(() => _filter = 'notcaptured')),
          const SizedBox(width: 8),
          card(
            tr('Competitor cited most'),
            top == null ? const Text('—') : Row(children: [DomainLogo(top['host'].str ?? '', size: 18), const SizedBox(width: 6), Flexible(child: Text(top['host'].str ?? '', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, color: c.themText)))]),
            top == null ? tr('None cited yet') : '${Fmt.n(top['keywords'].number)} ${tr('keywords')}',
            onTap: top == null || ids[top['host'].str] == null ? null : () => context.push('/competitors/${ids[top['host'].str]}'),
          ),
        ]),
      ),
      Panel(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Who AI Overviews cite'), trailing: withO > 0 ? Padding(padding: const EdgeInsets.only(right: 8), child: Text('${tr('out of')} ${Fmt.n(withO)} ${tr('overviews')}', style: TextStyle(fontSize: 12, color: c.muted))) : null),
          if (withO == 0)
            Padding(padding: const EdgeInsets.all(14), child: Text(tr('No AI Overview found yet.'), style: TextStyle(color: c.text2)))
          else ...[
            Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 4), child: Wrap(spacing: 14, children: [Who(tr('You'), you: true), Who(tr('Competitors'))])),
            bar(host, s['cited_me'].integer ?? 0, true, null),
            for (final r in rivals.take(7)) bar(r['host'].str ?? '', r['keywords'].integer ?? 0, false, ids[r['host'].str]),
          ],
        ]),
      ),
    ];
  }

  List<Widget> _fixedTop(BuildContext context, Map<String, Object?> s, List<Map<String, Object?>> keywords, String id) {
    final theirs = keywords.where((r) => r['state'] == 'present' && r['competitors_cited'].list.any((x) => '${x.map['id']}' == id)).toList();
    final known = (s['captured'].integer ?? 0) > 0;
    final both = theirs.where((r) => r['cited_me'] == true).length;
    final withO = s['with_overview'].integer ?? 0;
    final c = C.of(context);
    Widget cell(String label, String value, String sub) => Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
            Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
          ]),
        );
    return [
      Panel(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          cell(tr("They're cited"), known ? Fmt.n(theirs.length) : '—', '${tr('of')} ${Fmt.n(withO)} ${tr(withO == 1 ? 'overview' : 'overviews')}'),
          cell(tr("You're cited too"), known && theirs.isNotEmpty ? Fmt.n(both) : '—', theirs.isNotEmpty ? '${tr('of')} ${Fmt.n(theirs.length)}' : tr('None to compare')),
          cell(tr('Not captured'), Fmt.n(s['not_captured'].number), '${tr('of')} ${Fmt.n(s['tracked'].number)}'),
        ]),
      ),
    ];
  }

  /// Only the one action stays in view, and only while something isn't checked: Connect, or Check them (the Refresh flow).
  List<Widget> _note(BuildContext context, Map<String, Object?> s) {
    final c = C.of(context);
    final n = s['not_captured'].integer ?? 0;
    final tools = [for (final t in s['ai_tools'].list) '$t'];
    final canSpend = ref.watch(accessProvider).canSpend();
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
        child: Row(children: [
          TapTip(
            message: '${tr('Updates with each check; never spends credits itself. Google only.')} ${tr('Not checked: no tool that sees AI Overviews (SerpApi) has checked the keyword yet. One may exist.')}',
            child: Icon(LucideIcons.info, size: 18, color: c.muted, semanticLabel: tr('Updates with each check; never spends credits itself. Google only.')),
          ),
          const SizedBox(width: 8),
          if (n > 0 && tools.isEmpty) Expanded(child: Text(tr('Connect a tool that sees AI Overviews, such as SerpApi.'), style: TextStyle(fontSize: 12.5, color: c.text2))),
          if (n > 0 && tools.isNotEmpty) ...[
            Expanded(child: Text(trf(n == 1 ? 'Not checked yet: {n} keyword' : 'Not checked yet: {n} keywords', {'n': Fmt.n(n)}), style: TextStyle(fontSize: 12.5, color: c.text2))),
            if (canSpend)
              OutlinedButton.icon(
                icon: const Icon(LucideIcons.refreshCw, size: 15),
                onPressed: () => openRefreshSheet(context, ref, ids: [for (final i in s['not_checked_ids'].list) ?i.integer], engines: ['google'], mode: 'pick', picked: tools),
                label: Text(tr('Check them')),
              ),
          ],
        ]),
      ),
    ];
  }

  // ---- the keywords --------------------------------------------------------------------------------------------------
  List<Widget> _table(BuildContext context, List<Map<String, Object?>> all, String? fixed) {
    final c = C.of(context);
    final q = fold(_q.trim());
    final searched = all.where((r) => q.isEmpty || fold(r['keyword'].str ?? '').contains(q)).toList();
    final rivals = <String, String>{for (final r in all) for (final x in r['competitors_cited'].list) '${x.map['id']}': x.map['host'].str ?? ''};
    final sortedRivals = rivals.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    final rival = fixed ?? (rivals.containsKey(_rival) ? _rival : '');
    bool cites(Map<String, Object?> r, String id) => r['competitors_cited'].list.any((x) => '${x.map['id']}' == id);
    final rows = rival.isEmpty ? searched : searched.where((r) => cites(r, rival)).toList();
    final shown = rows.where((r) => _match(_filter, r)).toList();
    final tools = {for (final r in shown) r['tool']};
    final once = shown.length > 1 && tools.length == 1 && shown.first['tool'] != null && {for (final r in shown) Fmt.ago(r['checked_at'].str)}.length == 1;
    return [
      if (all.length >= 11 || _q.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search keywords'), onChanged: (v) => setState(() => _q = v))),
      if (fixed == null && sortedRivals.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: PickField(
            label: tr('Competitor cited'),
            value: rival,
            anyLabel: '${tr('All competitors')} (${Fmt.n(searched.length)})',
            choices: [for (final e in sortedRivals) (e.key, '${e.value} (${Fmt.n(searched.where((r) => cites(r, e.key)).length)})')],
            onChanged: (v) => setState(() => _rival = v),
          ),
        ),
      ChipRow(
        items: [for (final f in _filters) if (fixed == null || f.$1 == 'all' || f.$1 == _filter || rows.any((r) => _match(f.$1, r))) ChipItem(f.$1, tr(f.$2), count: rows.where((r) => _match(f.$1, r)).length)],
        selected: _filter,
        onSelect: (v) => setState(() => _filter = v),
      ),
      if (fixed != null && rows.isEmpty)
        Empty(tr('Not cited yet'), detail: tr('No AI Overview checked cites them.'))
      else if (shown.isEmpty)
        Empty(tr('No keywords here'), detail: tr('No keyword matches.'))
      else ...[
        GrowingList<Map<String, Object?>>(items: shown, row: (context, r, i) => _row(context, r, once)),
        if (once) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(trf('All checked with {tool}, {when}.', {'tool': shown.first['tool'], 'when': Fmt.ago(shown.first['checked_at'].str)}), style: TextStyle(fontSize: 12.5, color: c.muted))),
      ],
    ];
  }

  Widget _row(BuildContext context, Map<String, Object?> r, bool once) {
    final c = C.of(context);
    final state = r['state'].str;
    final overview = state == 'present'
        ? Tag(tr('AI Overview'), tone: Tone.blue, icon: LucideIcons.sparkles)
        : state == 'not_captured'
            ? Tag(tr('Not checked'), icon: LucideIcons.shieldQuestion)
            : Tag('${tr('AI Overview')}: ${tr('No')}');
    final others = [for (final o in r['others_cited'].list) '$o'];
    return RowTile(
      onTap: () => context.push('/keywords/keyword/${r['keyword_id']}?site_id=${workingSite(ref)}&engine=google'),
      title: Text(r['keyword'].str ?? ''),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          overview,
          if (state != 'not_captured' && r['cited_me'] != null)
            r['cited_me'] == true ? Tag('${tr('You cited')} ✓', tone: Tone.blue) : Text('${tr('You cited')}: ${tr('No')}', style: TextStyle(fontSize: 12, color: c.muted)),
          if (!once && r['tool'] != null) Row(mainAxisSize: MainAxisSize.min, children: [BrandLogo(r['tool'].str!, size: 13), const SizedBox(width: 4), Text(Fmt.ago(r['checked_at'].str), style: TextStyle(fontSize: 12, color: c.muted))]),
        ]),
        for (final u in r['my_cited_urls'].list) Padding(padding: const EdgeInsets.only(top: 2), child: PageLinkText('$u', label: Uri.tryParse('$u')?.path ?? '$u', size: 12)),
        if (r['competitors_cited'].list.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in r['competitors_cited'].list)
                ActionChip(
                  visualDensity: VisualDensity.compact,
                  avatar: DomainLogo(x.map['host'].str ?? '', size: 16),
                  label: Text(x.map['host'].str ?? '', style: TextStyle(fontSize: 12.5, color: c.themText, fontWeight: FontWeight.w600)),
                  tooltip: '${tr('Open competitor')}: ${x.map['host']}',
                  onPressed: () => context.push('/competitors/${x.map['id']}'),
                ),
            ]),
          ),
        if (others.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${tr('Other sites cited')}: ${others.join(', ')}', style: TextStyle(fontSize: 12, color: c.text2))),
      ]),
    );
  }

  // ---- over time: the share with an AI Overview, and the share citing you -----------------------------------------------
  Widget _overTime(BuildContext context, List<Map<String, Object?>> trend) {
    final c = C.of(context);
    String pct(num a, num b) => b == 0 ? '0%' : Fmt.pct(a * 100 / b);
    return Panel(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Over time')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: TapTip(message: tr('A share, because the number of keywords checked changes from day to day.'), child: Text(tr('Share of keywords checked each day.'), style: TextStyle(fontSize: 12.5, color: c.text2)))),
        if (trend.length < 2)
          Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr('A trend needs checks on 2 different days.'), style: TextStyle(color: c.muted)))
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Wrap(spacing: 14, children: [
              _legend(context, c.blue, tr('With AI Overview'), false),
              _legend(context, c.blue, tr("You're cited"), true),
            ]),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(4, 0, 24, 0), child: _ShareChart(trend: trend)),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(onPressed: () => setState(() => _numbers = !_numbers), icon: Icon(_numbers ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 16), label: Text(tr('See the numbers'))),
          ),
          if (_numbers)
            for (final p in trend)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(Fmt.day(p['day'].str!), style: const TextStyle(fontSize: 13))),
                  Text('${Fmt.n(p['overviews'].number)}/${Fmt.n(p['checked'].number)} (${pct(p['overviews'].number ?? 0, p['checked'].number ?? 0)})', style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
                  const SizedBox(width: 12),
                  Text('${Fmt.n(p['cited_me'].number)} (${pct(p['cited_me'].number ?? 0, p['checked'].number ?? 0)})', style: TextStyle(fontSize: 13, color: c.blueText, fontFeatures: const [FontFeature.tabularFigures()])),
                ]),
              ),
        ],
      ]),
    );
  }

  Widget _legend(BuildContext context, Color col, String words, bool dashed) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 18, height: 3, child: dashed ? Row(children: [Container(width: 6, height: 3, color: col), const SizedBox(width: 4), Container(width: 6, height: 3, color: col)]) : Container(color: col)),
        const SizedBox(width: 6),
        Text(words, style: TextStyle(fontSize: 12, color: C.of(context).text2)),
      ]);

  // ---- what changed ----------------------------------------------------------------------------------------------------
  Widget _changes(BuildContext context, List<Map<String, Object?>> changes, int site) {
    final c = C.of(context);
    final shown = _allChanges ? changes : changes.take(40).toList();
    final oneTool = changes.isNotEmpty && {for (final x in changes) x['tool']}.length == 1 ? changes.first['tool'].str : null;
    final days = <String, List<Map<String, Object?>>>{};
    for (final x in shown) {
      days.putIfAbsent((x['at'].str ?? '').substring(0, 10), () => []).add(x);
    }
    final host = ref.watch(bootProvider)?.sites.where((s) => s.id == site).firstOrNull?.host;
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    return Panel(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead('${tr('What changed')}${oneTool != null ? ' · $oneTool' : ''}'),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 6), child: TapTip(message: tr('Changes only compare two checks by the same tool, so a change of tool never shows as a change.'), child: Text(tr('Same tool only'), style: TextStyle(fontSize: 12.5, color: c.text2)))),
        if (changes.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr('Nothing yet: needs two checks of a keyword by the same tool.'), style: TextStyle(color: c.muted))),
        for (final day in days.entries) ...[
          Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 2), child: Text(Fmt.day(day.key), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.muted))),
          for (final x in day.value)
            () {
              final w = _changeWords[x['kind']] ?? (LucideIcons.info, 'Something changed for {keyword}');
              final text = trf(w.$2, {'keyword': x['keyword'] ?? '', 'competitor': x['competitor'] ?? ''});
              return Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
                child: Row(children: [
                  Icon(w.$1, size: 17, color: x['competitor'] != null ? c.them : c.blue),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: x['competitor_id'] != null ? () => context.push('/competitors/${x['competitor_id']}') : () => context.push('/keywords/keyword/${x['keyword_id']}?site_id=$site&engine=google'),
                      child: Text(text, style: const TextStyle(fontSize: 13.5)),
                    ),
                  ),
                  if (oneTool == null && x['tool'] != null) Padding(padding: const EdgeInsets.only(left: 6), child: BrandLogo(x['tool'].str!, size: 14)),
                  if (canTask)
                    TextButton(
                      onPressed: () => showNewTask(context, ref,
                          title: text,
                          siteId: site,
                          about: TaskAbout(
                            keywords: [?x['keyword'].str],
                            items: [if (x['competitor'] != null) {'kind': 'competitor', 'ref': '${x['competitor_id'] ?? ''}', 'label': x['competitor'].str!}],
                            main: x['competitor'] != null ? 'competitor' : 'keyword',
                            source: {'type': 'competitor', 'label': text, 'host': host, 'facts': [?x['keyword'].str, ?x['competitor'].str], 'link': '#competitors/ai', 'key': 'ai|$site|${x['kind']}|${x['keyword']}|${x['competitor'] ?? ''}'},
                          )),
                      child: Text(tr('Task')),
                    ),
                ]),
              );
            }(),
        ],
        if (changes.length > shown.length) TextButton(onPressed: () => setState(() => _allChanges = true), child: Text('${tr('Show all')} (${Fmt.n(changes.length)})')),
      ]),
    );
  }
}

/// Two shares over real time (checks are irregular): with an AI Overview (solid, soft fill) and citing you (dashed).
/// The toolkit's LineArea draws "now vs before"; this one has two series of the same period, so it lives here.
class _ShareChart extends StatelessWidget {
  const _ShareChart({required this.trend});
  final List<Map<String, Object?>> trend;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final t0 = Day.parse(trend.first['day'].str!);
    double x(Map<String, Object?> p) => Day.parse(p['day'].str!).difference(t0).inDays.toDouble();
    double share(Map<String, Object?> p, String k) => (p['checked'].number ?? 0) == 0 ? 0 : (p[k].number ?? 0) / p['checked'].number!;
    final words = trend.map((p) => '${Fmt.day(p['day'].str!)}: ${trf('{a} of {b} keywords had an AI Overview', {'a': Fmt.n(p['overviews'].number), 'b': Fmt.n(p['checked'].number)})}. ${trf('{a} cited you', {'a': Fmt.n(p['cited_me'].number)})}.').join(' ');
    return Semantics(
      label: '${tr('Share of keywords checked each day.')} $words',
      child: SizedBox(
        height: 180,
        child: LineChart(LineChartData(
          minY: 0,
          maxY: 1,
          minX: 0,
          maxX: math.max(1, x(trend.last)),
          gridData: FlGridData(show: true, drawVerticalLine: false, horizontalInterval: .5, getDrawingHorizontalLine: (_) => FlLine(color: c.line, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 40, interval: .5, getTitlesWidget: (v, _) => Text(Fmt.pct(v * 100), style: TextStyle(fontSize: 11, color: c.muted)))),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                interval: math.max(1, x(trend.last)),
                getTitlesWidget: (v, _) => Padding(padding: const EdgeInsets.only(top: 5), child: Text(Fmt.dayShort(Day.add(trend.first['day'].str!, v.round())), style: TextStyle(fontSize: 11, color: c.muted))),
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => c.ink,
              getTooltipItems: (items) => [
                for (final it in items)
                  LineTooltipItem('${it.barIndex == 0 ? tr('With AI Overview') : tr("You're cited")}: ${Fmt.pct(it.y * 100)}', TextStyle(color: c.onInk, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final p in trend) FlSpot(x(p), share(p, 'overviews'))],
              color: c.blue,
              barWidth: 2.4,
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(show: true, gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.blue.withValues(alpha: .18), c.blue.withValues(alpha: 0)])),
            ),
            LineChartBarData(spots: [for (final p in trend) FlSpot(x(p), share(p, 'cited_me'))], color: c.blue, barWidth: 2, dashArray: const [5, 4], dotData: const FlDotData(show: true)),
          ],
        )),
      ),
    );
  }
}
