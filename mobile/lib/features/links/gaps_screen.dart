import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'backlinks_screen.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Links → Link gaps (design/mockups/comp-gaps.js + ocean-market.js gapsTop): domains that link to my competitors but not to
/// me, from the files the owner uploads. Spam is flagged, never removed: the file's spam score decides, except the app's
/// hard facts (a redirect, a parked domain, no home page) flag it; the owner decides per row. Adding a domain makes a
/// prospect on Backlinks → In consideration; it never touches the Backlinks cards.
class GapsScreen extends ConsumerStatefulWidget {
  const GapsScreen({super.key});
  @override
  ConsumerState<GapsScreen> createState() => _GapsScreenState();
}

class _GapsScreenState extends ConsumerState<GapsScreen> {
  String filter = '', quality = 'all', reason = '', reach = 'any', pa = '', q = '';
  bool hide = false, old = false;
  bool? followed;
  SortState? sort;
  final picked = <String>{};
  String? openLinks;
  bool adding = false;
  String? _key;
  Timer? _watch;
  DateTime? _watchStart;

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  int? get rival {
    try {
      return int.tryParse(GoRouterState.of(context).uri.queryParameters['competitor'] ?? '');
    } catch (_) {
      return null;
    }
  }

  bool get fixed => rival != null;

  Req _req(int site) => Req('link-gaps', {'site_id': site, if (rival != null) 'competitor_id': rival});

  @override
  Widget build(BuildContext context) {
    final site = ref.watch(siteProvider);
    final key = '$site|$rival';
    if (_key != key) {
      // Another site or competitor: everything starts again (comp-gaps.js load).
      _key = key;
      filter = rival == null ? '' : '$rival';
      quality = 'all';
      reason = '';
      reach = 'any';
      pa = '';
      q = '';
      hide = false;
      old = false;
      followed = null;
      sort = null;
      picked.clear();
      openLinks = null;
    }
    if (site == null) {
      return ListView(
        children: [
          const SizedBox(height: 12),
          Empty(tr('Pick a site to see its link gaps.'), icon: LucideIcons.link2Off),
        ],
      );
    }
    final req = _req(site);
    final comps = ref.watch(apiGet(Req('competitors', {'site_id': site})));
    final edit = ref.watch(accessProvider).canEdit('competitors');
    final async = ref.watch(apiGet(req));
    Future<void> refresh() async {
      ref.invalidate(apiGet(Req('competitors', {'site_id': site})));
      await reload(ref, req);
    }

    return async.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      loading: () => ListView(children: const [SizedBox(height: 12), Loading()]),
      error: (e, _) => ListView(children: [Failed(e, onRetry: refresh)]),
      data: (raw) {
        final d = Map<String, Object?>.of(raw.map);
        // A competitor added just now isn't in the gap snapshot yet.
        final seen = {for (final c in d['competitors'].list) c.map['id']};
        d['competitors'] = [
          ...d['competitors'].list,
          for (final c in comps.value.map['competitors'].list)
            if (!seen.contains(c.map['id'])) {'id': c.map['id'], 'host': c.map['host'], 'has_data': false},
        ];
        _keepWatching(d, req);
        final g = _Gaps(this, d);
        final list = RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: EdgeInsets.only(top: 12, bottom: picked.isEmpty ? 24 : 96),
            children: g.body(context, site, edit),
          ),
        );
        return Stack(
          children: [
            Positioned.fill(child: list),
            if (picked.isNotEmpty) Positioned(left: 0, right: 0, bottom: 0, child: g.selectionBar(context, site)),
          ],
        );
      },
    );
  }

  /// While home pages are being read, ask again every 3 s for up to 3 minutes (comp-gaps.js keepWatching).
  void _keepWatching(Map<String, Object?> d, Req req) {
    final checking = (d['funnel'].map['checking'].number ?? 0) > 0;
    if (!checking) {
      _watchStart = null;
      return;
    }
    _watchStart ??= DateTime.now();
    if (DateTime.now().difference(_watchStart!) > const Duration(minutes: 3)) return;
    if (_watch?.isActive ?? false) return;
    _watch = Timer(const Duration(seconds: 3), () {
      if (mounted) ref.invalidate(apiGet(req));
    });
  }

  void set(VoidCallback f) => setState(f);
}

typedef Gap = Map<String, Object?>;

/// The list's rules, worked out from one answer.
class _Gaps {
  _Gaps(this.s, this.d);
  final _GapsScreenState s;
  final Map<String, Object?> d;

  List<Gap> get all => [
    for (final x in [...d['gaps'].list, ...d['filtered'].list]) x.map,
  ];
  List<Map<String, Object?>> get competitors => [for (final c in d['competitors'].list) c.map];
  Map<String, Object?> get funnel => d['funnel'].map;

  static String name(Gap g) => g['display'].str ?? g['domain'].str ?? '';
  static String domain(Gap g) => g['domain'].str ?? '';
  bool flagged(Gap g) => g['quality'] == 'spam';
  bool considered(Gap g) => g['in_consideration'] == true;
  bool isOld(Gap g) => g['old_link'] != null && !flagged(g);
  bool oldHidden(Gap g) => !s.old && isOld(g);
  bool canPick(Gap g) => !flagged(g) && !considered(g) && g['in_todo'] != true;
  bool get followKnown => all.any((g) => g['followed'] == true || g['followed'] == false);
  bool get followOn => s.followed ?? followKnown;

  List<Map<String, Object?>> linksOf(Gap g) => [for (final l in g['links'].list) l.map].where((l) => s.filter.isEmpty || '${l['competitor_id']}' == s.filter).toList();
  bool _linkHits(Map<String, Object?> l) => matches(s.q, [l['anchor'].str, l['source_title'].str, l['source_url'].str, l['target_url'].str]);
  Map<String, Object?>? topLink(Gap g) {
    final links = linksOf(g);
    final hits = s.q.trim().isNotEmpty ? links.where(_linkHits).toList() : <Map<String, Object?>>[];
    Map<String, Object?>? best;
    for (final l in hits.isNotEmpty ? hits : links) {
      if (best == null || (l['page_authority'].number ?? -1) > (best['page_authority'].number ?? -1)) best = l;
    }
    return best;
  }

  num? bestPa(Gap g) => topLink(g)?['page_authority'].number;
  bool reachOk(Gap g, String reach) => reach == 'any' || (reach == '1' ? g['competitor_count'].integer == 1 : (g['competitor_count'].integer ?? 0) >= int.parse(reach));
  bool strongEnough(Gap g) => s.pa.isEmpty || (bestPa(g) ?? -1) >= int.parse(s.pa);
  bool ofRival(Gap g) => s.filter.isEmpty || g['competitors'].list.any((c) => '${c.map['id']}' == s.filter);

  List<Gap> searched() => all.where((g) {
    final text = [
      name(g),
      domain(g),
      g['title'].str,
      for (final l in g['links'].list) ...[l.map['anchor'].str, l.map['source_title'].str, l.map['source_url'].str, l.map['target_url'].str],
    ];
    return matches(s.q, text) && !(s.hide && (considered(g) || g['in_todo'] == true)) && !(followOn && g['followed'] == false) && !oldHidden(g);
  }).toList();
  List<Gap> byRival() => searched().where((g) => ofRival(g) && reachOk(g, s.reach) && strongEnough(g)).toList();
  String reasonKey(Gap g) => '${g['flagged_by'] ?? ''}|${g['reason_words'] ?? ''}';
  bool qualityOk(Gap g) => s.quality == 'all' || (s.quality == 'app' ? !flagged(g) && g['app_flag'] != null : (s.quality == 'spam') == flagged(g));
  bool reasonOk(Gap g) => s.quality != 'spam' || s.reason.isEmpty || reasonKey(g) == s.reason;
  int statusRank(Gap g) => g['in_todo'] == true
      ? 3
      : considered(g)
      ? 2
      : g['lost_link'] == true
      ? 1
      : flagged(g)
      ? -1
      : 0;

  List<Gap> shown() {
    final list = byRival().where((g) => qualityOk(g) && reasonOk(g)).toList();
    return sortRows<Gap>(list, s.sort, {
      'domain': (g) => name(g),
      'links': (g) => g['competitor_count'].integer,
      'authority': (g) => g['authority'].number == null ? null : (g['scale_rank'].number ?? 0) * -100000 + g['authority'].number!,
      'spam': (g) => g['spam_score'].number,
      'pa': bestPa,
      'count': (g) => linksOf(g).isEmpty ? null : (s.filter.isNotEmpty ? linksOf(g).length : [g['link_count'].integer ?? 0, linksOf(g).length].reduce((a, b) => a > b ? a : b)),
      'status': statusRank,
    });
  }

  String spamWhy(Gap g) {
    final words = tr(g['reason_words'].str ?? 'Flagged as spam');
    return g['flagged_by'] == 'system' ? '${tr('Flagged by the system')}: $words' : words;
  }

  List<Widget> body(BuildContext context, int site, bool edit) {
    final c = C.of(context);
    final comps = competitors;
    final acts = edit
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Actions2([
              FilledButton.icon(onPressed: () => _upload(context, site, _uploadTarget()), icon: const Icon(LucideIcons.listPlus, size: 16), label: Text(tr('Upload links'))),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: () => _edit(context, null, [
                  for (final c in comps)
                    if (!s.fixed || c['id'] == s.rival) c,
                ]),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: Text(tr('Add a domain')),
              ),
              TapTipIcon(
                tr(
                  'Spam is flagged, never removed, and only good ones can be added. From your uploads and domains added by hand: no paid tool, no AI. Adding a domain creates no backlink and leaves the Backlinks top cards alone.',
                ),
              ),
            ]),
          )
        : null;
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Text(tr('Sites linking to your competitors, not to you'), style: TextStyle(color: c.text2, fontSize: 13)),
    );
    if (comps.isEmpty) {
      return [head, Empty(tr('No competitors yet'), detail: tr('Add a competitor first.'), icon: LucideIcons.crosshair, action: tr('Find competitors'), onAction: () => context.go('/competitors'))];
    }
    final mine = s.fixed ? comps.where((c) => c['id'] == s.rival).firstOrNull : null;
    if ((s.fixed && mine?['has_data'] != true) || !comps.any((c) => c['has_data'] == true)) {
      return [
        head,
        ?acts,
        Panel(
          child: Empty(
            tr('No links yet'),
            detail: tr(s.fixed ? 'Upload a CSV of their links, or add a domain.' : "Upload a CSV of a competitor's links, or add a domain."),
            icon: LucideIcons.link2Off,
            action: edit ? tr('Upload a CSV') : null,
            onAction: () => _upload(context, site, s.fixed ? s.rival! : comps.first['id'].integer!),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Text(
            tr("Export the CSV from a free SEMrush or Ubersuggest account. Domains that don't link to you appear here, with spam flagged."),
            style: TextStyle(fontSize: 12.5, color: c.muted),
          ),
        ),
      ];
    }
    if (all.isEmpty) {
      final checking = funnel['checking'].number ?? 0;
      return [
        head,
        ?acts,
        _summary(context, site),
        Panel(
          child: checking > 0
              ? Empty(tr('Checking for spam…'), detail: tr('Domains appear as their home pages are read.'), icon: LucideIcons.refreshCw)
              : Empty(tr('No domains left'), detail: tr('All already link to you or are yours.')),
        ),
        ..._leftOut(context),
      ];
    }
    final list = shown();
    final reasons = _reasonsLine(context);
    final filtersOn = (s.reach != 'any' ? 1 : 0) + (s.pa.isNotEmpty ? 1 : 0) + (s.quality != 'all' ? 1 : 0) + (s.hide ? 1 : 0) + (s.old ? 1 : 0);
    final on = <(String, VoidCallback)>[
      if (!s.fixed && s.filter.isNotEmpty) (comps.firstWhere((c) => '${c['id']}' == s.filter, orElse: () => {'host': s.filter})['host'].str ?? '', () => s.set(() => s.filter = '')),
      if (s.reach != 'any') ('${tr('Links to')}: ${s.reach == '1' ? tr('Only 1') : trf('{n} or more', {'n': s.reach})}', () => s.set(() => s.reach = 'any')),
      if (s.pa.isNotEmpty) ('${tr('Page authority')}: ${trf('{n} or more', {'n': s.pa})}', () => s.set(() => s.pa = '')),
      if (s.quality != 'all')
        (
          tr(const {'good': 'Good ones', 'spam': 'Flagged as spam', 'app': 'App flagged'}[s.quality]!),
          () => s.set(() {
            s.quality = 'all';
            s.reason = '';
          }),
        ),
      if (s.old) (tr('Include old links'), () => s.set(() => s.old = false)),
      if (s.hide) (tr('Hide added ones'), () => s.set(() => s.hide = false)),
    ];
    return [
      head,
      ?acts,
      _summary(context, site),
      if (s.fixed)
        ChipRow(
          items: [
            ChipItem('any', tr('All'), count: searched().where((g) => ofRival(g) && strongEnough(g)).length),
            ChipItem('2', tr('Shared links'), count: searched().where((g) => ofRival(g) && strongEnough(g) && reachOk(g, '2')).length),
          ],
          selected: s.reach == '2' ? '2' : 'any',
          onSelect: (v) => s.set(() => s.reach = v),
        ),
      SearchSort(
        hint: tr('Search domains'),
        q: s.q,
        onSearch: (v) => s.set(() {
          s.q = v;
          _trim();
        }),
        sort: _sortButton(context, filtersOn),
      ),
      OnChips(on),
      ?reasons,
      if (list.isEmpty)
        Panel(child: Empty(tr('Nothing matches these filters'), detail: tr('Change the filters to see more.')))
      else
        GrowingList<Gap>(items: list, row: (context, g, _) => _row(context, site, g, edit)),
      ..._leftOut(context),
      if (edit) listEnd(tr('Long-press a row to select several.')),
    ];
  }

  int _uploadTarget() {
    final comps = competitors;
    if (s.fixed) return s.rival!;
    return (comps.where((c) => c['has_data'] != true).firstOrNull ?? comps.first)['id'].integer!;
  }

  void _trim() {
    final open = shown().where(canPick).map(domain).toSet();
    s.picked.removeWhere((x) => !open.contains(x));
  }

  /// Domains found split into good / spam / old, then a bar per competitor (purple: theirs), each a button for that filter.
  Widget _summary(BuildContext context, int site) {
    final c = C.of(context);
    final f = funnel;
    final found = f['found'].integer ?? 0;
    final oldN = f['old'].integer ?? 0;
    final oldOut = s.old ? 0 : oldN;
    final good = (f['good'].integer ?? 0) - oldOut;
    final spam = f['filtered'].integer ?? 0;
    final appFlagged = s.old ? (f['app_flagged'].integer ?? 0) : (f['app_flagged_current'].integer ?? f['app_flagged'].integer ?? 0);
    final goodRows = all.where((g) => !flagged(g) && !oldHidden(g)).toList();
    final goodSent = goodRows.length;
    final checking = f['checking'].integer ?? 0;
    final empty = !s.fixed && competitors.any((x) => x['has_data'] == true) ? competitors.where((x) => x['has_data'] != true).toList() : <Map<String, Object?>>[];
    final open = all.where((g) => canPick(g) && !oldHidden(g)).length;
    final added = goodRows.where((g) => considered(g) || g['in_todo'] == true).length;
    final per = [
      for (final comp in competitors) (id: comp['id'].integer!, host: comp['host'].str ?? '', n: goodRows.where((g) => g['competitors'].list.any((r) => r.map['id'] == comp['id'])).length),
    ].where((x) => x.n > 0).toList()..sort((a, b) => b.n - a.n);
    final most = per.isEmpty ? 1 : per.first.n;
    final out = <Widget>[];
    if (found > 0) {
      final parts = [(good, c.blue, 'Good ones', 'good'), (spam, c.down, 'Flagged as spam', 'spam'), if (oldN > 0) (oldN, c.prev, s.old ? 'Old links, included' : 'Old links, left out', '')];
      out.add(
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Domains found'), style: Theme.of(context).textTheme.titleMedium),
              Text(tr('linking to competitors, not to you'), style: TextStyle(fontSize: 12.5, color: c.muted)),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(Fmt.n(found), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                  Text(' ${tr('domains')}  ', style: TextStyle(color: c.text2)),
                  Text(
                    Fmt.n(good),
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: c.blueText),
                  ),
                  Flexible(
                    child: Text(' ${tr('good ones to ask')}', style: TextStyle(color: c.text2)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      children: [
                        for (final p in parts)
                          if (p.$1 > 0)
                            Expanded(
                              flex: p.$1,
                              child: Container(color: p.$2),
                            ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final p in parts)
                    ActionChip(
                      avatar: Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(color: p.$2, shape: BoxShape.circle),
                      ),
                      label: Text('${tr(p.$3)} ${Fmt.n(p.$1)}'),
                      onPressed: p.$4.isEmpty
                          ? () => s.set(() => s.old = !s.old)
                          : () => s.set(() {
                              s.quality = s.quality == p.$4 ? 'all' : p.$4;
                              s.reason = '';
                              _trim();
                            }),
                    ),
                  if (appFlagged > 0)
                    ActionChip(
                      avatar: Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
                      tooltip: tr("The file's spam score keeps them, but the app's own check flagged them. Each row says what it saw."),
                      label: Text('${tr('App flagged')} ${Fmt.n(appFlagged)}'),
                      onPressed: () => s.set(() => s.quality = 'app'),
                    ),
                ],
              ),
              if (good > goodSent)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(trf('{sent} of {total}, most competitors first', {'sent': Fmt.n(goodSent), 'total': Fmt.n(good)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
                ),
            ],
          ),
        ),
      );
    }
    if (per.isNotEmpty && !s.fixed) {
      out.add(
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelHead(
                tr('Good ones by competitor'),
                trailing: per.length > 6 ? Text(tr('top 6'), style: TextStyle(fontSize: 12, color: c.muted)) : null,
              ),
              for (final p in per.take(6))
                Semantics(
                  button: true,
                  label: trf("Show only {rival}'s domains", {'rival': p.host}),
                  child: InkWell(
                    onTap: () => s.set(() {
                      s.filter = s.filter == '${p.id}' ? '' : '${p.id}';
                      _trim();
                    }),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            DomainLogo(p.host, size: 18),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 120,
                              child: Text(
                                p.host,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, fontWeight: s.filter == '${p.id}' ? FontWeight.w700 : FontWeight.w500),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(value: p.n / most, minHeight: 8, color: c.them, backgroundColor: c.themPale),
                              ),
                            ),
                            SizedBox(
                              width: 40,
                              child: Text(
                                Fmt.n(p.n),
                                textAlign: TextAlign.right,
                                style: TextStyle(fontWeight: FontWeight.w700, color: c.themText),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      );
    }
    final extra = <Widget>[
      if (checking > 0) Pill('${Fmt.n(checking)} ${tr('Being checked')}', icon: LucideIcons.refreshCw),
      if (empty.isNotEmpty)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            Text(tr('No links yet for'), style: TextStyle(fontSize: 12.5, color: c.text2)),
            for (final e in empty.take(8)) Tooltip(message: e['host'].str ?? '', child: DomainLogo(e['host'].str ?? '', size: 18)),
            if (empty.length > 8) Text('+${empty.length - 8}', style: TextStyle(fontSize: 12.5, color: c.text2)),
            if (s.ref.read(accessProvider).canEdit('competitors')) TextButton(onPressed: () => _upload(context, site, empty.first['id'].integer!), child: Text(tr('Add links'))),
          ],
        ),
      if (open > 0 && s.ref.read(accessProvider).canEdit('competitors'))
        FilledButton.icon(
          onPressed: s.adding
              ? null
              : () {
                  s.picked.addAll(all.where((g) => canPick(g) && !oldHidden(g)).map(domain));
                  _addPicked(context, site);
                },
          icon: const Icon(LucideIcons.plus, size: 16),
          label: Text('${tr('Add all good ones')} (${Fmt.n(open)})'),
        ),
      // Good ones counts every good domain; the button only those not added yet: say how many are, so 8 and (7) agree.
      if (open > 0 && added > 0 && s.ref.read(accessProvider).canEdit('competitors'))
        Text(trf('{n} already added', {'n': Fmt.n(added)}), style: TextStyle(fontSize: 12.5, color: c.text2)),
    ];
    if (extra.isNotEmpty) out.add(Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: Actions2(extra)));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  /// With Flagged as spam on: each reason once, with how many domains it flagged. Each one narrows the list.
  Widget? _reasonsLine(BuildContext context) {
    if (s.quality != 'spam') return null;
    final groups = <String, (Gap, int)>{};
    for (final g in byRival().where(flagged)) {
      final k = reasonKey(g);
      groups[k] = (groups[k]?.$1 ?? g, (groups[k]?.$2 ?? 0) + 1);
    }
    if (s.reason.isNotEmpty && !groups.containsKey(s.reason)) s.reason = '';
    if (groups.isEmpty) return null;
    final list = groups.entries.toList()..sort((a, b) => b.value.$2 - a.value.$2);
    return ChipRow(
      items: [for (final e in list) ChipItem(e.key, spamWhy(e.value.$1), count: e.value.$2, leading: e.value.$1['flagged_by'] == 'system' ? const Icon(LucideIcons.settings, size: 14) : null)],
      selected: s.reason,
      onSelect: (v) => s.set(() {
        s.reason = s.reason == v ? '' : v;
        _trim();
      }),
    );
  }

  List<Widget> _leftOut(BuildContext context) {
    final c = C.of(context);
    final n = d['already_linking'].integer ?? 0;
    final hiddenNf = followOn ? all.where((g) => g['followed'] == false && matches(s.q, [name(g), domain(g), g['title'].str])).length : 0;
    final hiddenOld = s.old ? 0 : all.where((g) => isOld(g) && matches(s.q, [name(g), domain(g), g['title'].str])).length;
    final scales = {
      for (final g in all)
        if (g['scale_rank'] != null) g['scale_rank'],
    };
    Widget line(String words, [String? act, VoidCallback? onAct]) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(words, style: TextStyle(fontSize: 12.5, color: c.text2)),
          if (act != null) TextButton(onPressed: onAct, child: Text(act)),
        ],
      ),
    );
    return [
      if (n > 0) line(n == 1 ? tr("1 domain already links to you, so it's left out.") : "${Fmt.n(n)} ${tr("domains already link to you, so they're left out.")}"),
      if (scales.length > 1 && d['score_scale'] != null)
        line(trf("Strength: {tool} scores are compared first; other tools' scores come after, on their own scale.", {'tool': toolOf(d['score_scale'].str)})),
      if (hiddenNf > 0)
        line(
          hiddenNf == 1 ? tr('1 domain with only nofollow, sponsored or ugc links is hidden.') : trf('{n} domains with only nofollow, sponsored or ugc links are hidden.', {'n': Fmt.n(hiddenNf)}),
          tr('Show them'),
          () => s.set(() => s.followed = false),
        ),
      if (hiddenOld > 0)
        line(
          hiddenOld == 1
              ? tr('1 domain whose links were last seen more than 6 months before its file is left out.')
              : trf('{n} domains whose links were last seen more than 6 months before their file are left out.', {'n': Fmt.n(hiddenOld)}),
          tr('Show them'),
          () => s.set(() => s.old = true),
        ),
    ];
  }

  Widget _sortButton(BuildContext context, int filtersOn) {
    final rivals = competitors.where((c) => c['has_data'] == true).toList();
    final base = searched().where((g) => reachOk(g, s.reach)).toList();
    final most = all.fold<int>(int.tryParse(s.reach) ?? 0, (m, g) => (g['competitor_count'].integer ?? 0) > m ? g['competitor_count'].integer! : m);
    final reachRows = searched().where((g) => ofRival(g) && strongEnough(g)).toList();
    final unknown = funnel['follow_unknown'].integer ?? 0;
    return SortButton(
      options: const [
        SortOption('domain', 'Domain', descending: false),
        SortOption('links', 'Links to'),
        SortOption('authority', 'Strength'),
        SortOption('pa', 'Page authority'),
        SortOption('spam', 'Spam score'),
        SortOption('count', 'Links'),
        SortOption('status', 'Status'),
      ],
      value: s.sort ?? const SortState('', true),
      onChanged: (v) => s.set(() {
        s.sort = v;
        _trim();
      }),
      extra: (ctx, setSheet) {
        void change(VoidCallback f) {
          setSheet(f);
          s.set(_trim);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!s.fixed) ...[
              SheetLabel(tr('Competitor')),
              SheetChips(
                items: [
                  ChipItem('', tr('All competitors'), count: base.length, leading: const Icon(LucideIcons.users, size: 14)),
                  for (final r in rivals) ChipItem('${r['id']}', r['host'].str ?? '', count: base.where((g) => g['competitors'].list.any((x) => x.map['id'] == r['id'])).length),
                ],
                selected: s.filter,
                onSelect: (v) => change(() => s.filter = v),
              ),
            ],
            SheetLabel(tr('Links to')),
            SheetChips(
              items: [
                ChipItem('any', tr('Any number'), count: reachRows.length),
                ChipItem('1', tr('Only 1'), count: reachRows.where((g) => reachOk(g, '1')).length),
                for (var n = 2; n <= most; n++) ChipItem('$n', trf('{n} or more', {'n': n}), count: reachRows.where((g) => reachOk(g, '$n')).length),
              ],
              selected: s.reach,
              onSelect: (v) => change(() => s.reach = v),
            ),
            SheetLabel(tr('Page authority')),
            SheetChips(
              items: [
                ChipItem('', tr('Any')),
                for (final n in [10, 20, 30, 40, 50]) ChipItem('$n', trf('{n} or more', {'n': n})),
              ],
              selected: s.pa,
              onSelect: (v) => change(() => s.pa = v),
            ),
            SheetLabel(tr('Spam filter')),
            SheetChips(
              items: [
                ChipItem('all', tr('All'), count: byRival().length),
                ChipItem('good', tr('Good ones'), count: byRival().where((g) => !flagged(g)).length),
                ChipItem('spam', tr('Flagged as spam'), count: byRival().where(flagged).length),
                if (byRival().any((g) => !flagged(g) && g['app_flag'] != null) || s.quality == 'app')
                  ChipItem('app', tr('App flagged'), count: byRival().where((g) => !flagged(g) && g['app_flag'] != null).length),
              ],
              selected: s.quality,
              onSelect: (v) => change(() {
                s.quality = v;
                s.reason = '';
              }),
            ),
            if (all.any(isOld))
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                value: s.old,
                title: Text('${tr('Include old links')} ${Fmt.n(all.where(isOld).length)}'),
                subtitle: Text(tr('Domains whose links were last seen more than 6 months before their file. Probably gone.')),
                onChanged: (v) => change(() => s.old = v),
              ),
            SwitchListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 20), value: s.hide, title: Text(tr('Hide added ones')), onChanged: (v) => change(() => s.hide = v)),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              value: followOn,
              title: Text(tr('Followed links only')),
              subtitle: Text(
                !followKnown
                    ? tr("This file doesn't say which links are followed")
                    : unknown > 0
                    ? trf('{n} not known: their file doesn\'t say', {'n': Fmt.n(unknown)})
                    : tr('Leaves out domains whose file says every link is nofollow, sponsored or ugc. Lost links in a file are never listed.'),
              ),
              onChanged: followKnown ? (v) => change(() => s.followed = v) : null,
            ),
            if (filtersOn > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => change(() {
                      s.reach = 'any';
                      s.pa = '';
                      s.quality = 'all';
                      s.hide = false;
                      s.reason = '';
                      s.old = false;
                    }),
                    child: Text(tr('Clear filters')),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  // ---- a row -----------------------------------------------------------------------------------------------------------
  Widget _row(BuildContext context, int site, Gap g, bool edit) {
    final c = C.of(context);
    final dom = domain(g);
    final isConsidered = considered(g) || g['in_todo'] == true;
    final isFlagged = flagged(g) && !isConsidered;
    final selected = s.picked.contains(dom);
    final links = linksOf(g);
    final total = s.filter.isNotEmpty ? links.length : [g['link_count'].integer ?? 0, links.length].reduce((a, b) => a > b ? a : b);
    final pa = bestPa(g);
    final spam = g['spam_score'].number;
    final open = s.openLinks == dom && links.isNotEmpty;
    final tags = <Widget>[
      if (isFlagged) Pill(tr('Spam'), tone: Tone.bad, icon: LucideIcons.ban, tip: spamWhy(g)),
      if (g['lost_link'] == true) Pill(tr('Lost link'), tone: Tone.warn, icon: LucideIcons.link2Off),
      if (g['in_todo'] == true) Pill(tr('In To do'), tone: Tone.you, icon: LucideIcons.clock) else if (isConsidered) Pill(tr('In consideration'), tone: Tone.you),
      if (g['is_competitor'] == true) Pill(tr('Competitor')),
      if (g['kept'] == true) Pill(tr('Kept by you')),
      if (g['page_note'] == 'unread') Pill(tr('Home page not read'), tip: tr("The site blocked the app; that doesn't make it spam.")),
      if (isOld(g)) Pill(trf('Old link (last seen {day})', {'day': dayWords(g['old_link'].map['last_seen'].str)}), icon: LucideIcons.calendarDays),
    ];
    final why = _why(context, g, isFlagged);
    final logos = [for (final x in g['competitors'].list) x.map['host'].str ?? ''];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          selected: selected,
          child: RowTile(
            selected: selected,
            leading: selected ? Icon(LucideIcons.circleCheck, size: 28, color: c.blue) : DomainLogo(dom, size: 28),
            title: Text(name(g), overflow: TextOverflow.ellipsis),
            sub: g['title'].str == null ? null : Text(g['title'].str!, maxLines: 1, overflow: TextOverflow.ellipsis),
            trailing: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      g['authority'].number == null ? '—' : Fmt.n(g['authority'].number),
                      style: TextStyle(fontWeight: FontWeight.w700, color: c.text),
                    ),
                    if (g['authority'].number != null && g['authority_label'].str != null) ...[
                      const SizedBox(width: 4),
                      if (hasBrandLogo(toolOf(g['authority_label'].str)))
                        Tooltip(message: g['authority_label'].str!, child: BrandLogo(toolOf(g['authority_label'].str), size: 14))
                      else
                        Text(toolOf(g['authority_label'].str), style: TextStyle(fontSize: 11, color: c.muted)),
                    ],
                    if (g['authority_by_hand'] == true)
                      Padding(
                        padding: const EdgeInsets.only(left: 3),
                        child: Tooltip(
                          message: tr('Typed by hand'),
                          child: Icon(LucideIcons.pencil, size: 12, color: c.muted),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  [if (pa != null) '${tr('Page')} ${Fmt.n(pa)}', if (spam != null) '${tr('Spam')} ${Fmt.n(spam, decimals: spam % 1 == 0 ? 0 : 1)}'].join(' · '),
                  style: TextStyle(fontSize: 12, color: c.muted),
                ),
              ],
            ),
            below: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Tooltip(
                      message: tr('Competitors it links to'),
                      child: Text(
                        Fmt.n(g['competitor_count'].integer),
                        style: TextStyle(fontWeight: FontWeight.w700, color: c.themText),
                      ),
                    ),
                    const SizedBox(width: 6),
                    for (final h in logos.take(6))
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Tooltip(message: h, child: DomainLogo(h, size: 18)),
                      ),
                    if (logos.length > 6) Text('+${logos.length - 6}', style: TextStyle(fontSize: 12, color: c.muted)),
                    const Spacer(),
                    if (links.isNotEmpty)
                      TextButton.icon(
                        style: TextButton.styleFrom(minimumSize: const Size(44, 36), padding: const EdgeInsets.symmetric(horizontal: 8)),
                        onPressed: () => s.set(() => s.openLinks = open ? null : dom),
                        icon: Icon(open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16),
                        label: Text(total == 1 ? tr('1 link') : trf('{n} links', {'n': Fmt.n(total)})),
                      ),
                    if (g['sample_url'].str != null)
                      IconButton(tooltip: '${tr('Example link')}: ${bare(g['sample_url'].str)}', icon: const Icon(LucideIcons.externalLink, size: 18), onPressed: () => openLink(g['sample_url'].str!)),
                    if (edit) IconButton(tooltip: trf('More for {domain}', {'domain': name(g)}), icon: const Icon(LucideIcons.ellipsis, size: 18), onPressed: () => _menu(context, site, g, isFlagged)),
                  ],
                ),
                if (tags.isNotEmpty) Wrap(spacing: 6, runSpacing: 4, children: tags),
                ?why,
              ],
            ),
            onTap: s.picked.isNotEmpty ? (canPick(g) ? () => _toggle(dom) : null) : () => s.set(() => s.openLinks = open ? null : dom),
            onLongPress: edit && canPick(g) ? () => _toggle(dom) : null,
          ),
        ),
        if (open) _links(context, g, links, total),
      ],
    );
  }

  void _toggle(String dom) => s.set(() => s.picked.contains(dom) ? s.picked.remove(dom) : s.picked.add(dom));

  /// Why: the spam reason, the score the app overruled, or what the app saw on a row the file's score keeps.
  Widget? _why(BuildContext context, Gap g, bool isFlagged) {
    final c = C.of(context);
    final f = g['app_flag'].map;
    Widget line(IconData icon, String words, {Color? color, String? tip}) {
      final w = Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color ?? c.text2),
            const SizedBox(width: 5),
            Expanded(
              child: Text(words, style: TextStyle(fontSize: 12.5, color: color ?? c.text2)),
            ),
          ],
        ),
      );
      return tip == null ? w : Tooltip(message: tip, triggerMode: TooltipTriggerMode.tap, child: w);
    }

    final day = f['at'].str != null ? dayWords(f['at'].str) : '';
    if (isFlagged && g['app_flag'] != null && f['over_file'] != null) {
      final seen = f['reason'] == 'leads_elsewhere' && f['to'] != null ? trf('Redirects to {site}', {'site': f['to']}) : tr(f['words'].str ?? 'Flagged as spam');
      final tip = tr("A redirect, a parked domain or no home page beats the file's spam score. Not spam puts it back in Good ones.");
      return line(
        LucideIcons.settings,
        '${tr('Flagged by the system')}: $seen · ${trf('file score {score} overruled', {'score': Fmt.n(f['over_file'].number)})}',
        tip: day.isNotEmpty ? '${trf('Checked on {day}.', {'day': day})} $tip' : tip,
      );
    }
    if (isFlagged && s.quality != 'spam') return line(g['flagged_by'] == 'system' ? LucideIcons.settings : LucideIcons.ban, spamWhy(g));
    if (g['app_flag'] == null || g['kept'] == true || flagged(g)) return null;
    final seen = f['reason'] == 'leads_elsewhere' && f['to'] != null ? trf('redirects to {site}', {'site': f['to']}) : tr(f['words'].str ?? 'Flagged as spam').toLowerCase();
    final words = f['weak'] == true && day.isNotEmpty ? trf('The app saw: {what} on {day}', {'what': seen, 'day': day}) : trf('The app saw: {what}', {'what': seen});
    return line(
      f['weak'] == true ? LucideIcons.clock : LucideIcons.triangleAlert,
      words,
      color: c.warn,
      tip: day.isNotEmpty ? trf("Checked on {day}. The file's spam score keeps it in Good ones.", {'day': day}) : null,
    );
  }

  /// All of a domain's links under its row: anchor text, page authority, linking page, points to. Strongest first.
  Widget _links(BuildContext context, Gap g, List<Map<String, Object?>> links, int total) {
    final c = C.of(context);
    final ordered = s.q.trim().isNotEmpty ? [...links.where(_linkHits), ...links.where((l) => !_linkHits(l))] : links;
    return Container(
      color: c.sunk,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final l in ordered.take(50)) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          l['anchor'].str ?? tr('No anchor text'),
                          style: TextStyle(fontWeight: FontWeight.w600, color: l['anchor'] == null ? c.muted : c.text),
                        ),
                      ),
                      Fact(tr('Page authority'), l['page_authority'].number == null ? '—' : Fmt.n(l['page_authority'].number)),
                    ],
                  ),
                  Row(
                    children: [
                      Text('${tr('Linking page')} ', style: TextStyle(fontSize: 12, color: c.muted)),
                      Flexible(child: SourceLink(l['source_url'].str ?? '', text: pathOf(l['source_url'].str), size: 12.5)),
                    ],
                  ),
                  Row(
                    children: [
                      Text('${tr('Points to')} ', style: TextStyle(fontSize: 12, color: c.muted)),
                      if (l['target_url'].str == null)
                        Text('—', style: TextStyle(color: c.muted))
                      else ...[
                        if (l['host'].str != null) Padding(padding: const EdgeInsets.only(right: 4), child: DomainLogo(l['host'].str!, size: 14)),
                        Flexible(child: SourceLink(l['target_url'].str!, text: pathOf(l['target_url'].str), size: 12.5)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: c.line),
          ],
          if (total > links.length)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(trf('{shown} of {total}, strongest first', {'shown': Fmt.n(links.length), 'total': Fmt.n(total)}), style: TextStyle(fontSize: 12, color: c.muted)),
            ),
        ],
      ),
    );
  }

  void _menu(BuildContext context, int site, Gap g, bool isFlagged) {
    final dom = domain(g);
    openSheet<void>(
      context,
      title: name(g),
      builder: (ctx) => Column(
        children: [
          if (isFlagged)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.undo2),
              title: Text(tr(g['reason'] == 'my_choice' ? 'Undo' : 'Not spam')),
              subtitle: g['flagged_by'] == 'system' ? Text(tr("Overrides the app's check: back to Good ones.")) : null,
              onTap: () {
                Navigator.pop(ctx);
                _decide(context, site, dom, g['reason'] == 'my_choice' ? 'auto' : 'keep');
              },
            ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.pencil),
            title: Text(tr('Edit')),
            onTap: () {
              Navigator.pop(ctx);
              _edit(context, g, competitors);
            },
          ),
          if (!isFlagged && !flagged(g) && g['in_todo'] != true)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.ban),
              title: Text(tr('Mark as spam')),
              subtitle: considered(g) ? Text(tr('Takes it off In consideration')) : null,
              onTap: () {
                Navigator.pop(ctx);
                _decide(context, site, dom, 'spam');
              },
            ),
          if (s.ref.read(accessProvider).canEdit('tasks')) ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(LucideIcons.squareCheck),
            title: Text(tr('Task')),
            onTap: () {
              Navigator.pop(ctx);
              _task(context, site, [dom]);
            },
          ),
        ],
      ),
    );
  }

  // ---- actions -----------------------------------------------------------------------------------------------------------
  Future<void> _after(int site) async {
    s.ref.invalidate(apiGet(s._req(site)));
    await reloadLinks(s.ref);
  }

  Future<void> _decide(BuildContext context, int site, String dom, String decision) async {
    Object? a;
    try {
      a = await Api.instance.post('link-gaps/decide', {'site_id': site, 'domain': dom, 'decision': decision});
    } on ApiError catch (e) {
      if (context.mounted) toast(context, tr(e.message));
      return;
    }
    s.picked.remove(dom);
    final removed = a.map['prospects_removed'].list;
    await _after(site);
    if (decision == 'auto' || !context.mounted) return;
    final words = decision == 'keep'
        ? '$dom: ${tr('not spam: ready to add')}'
        : removed.isNotEmpty
        ? '$dom: ${tr('marked as spam and taken off In consideration')}'
        : '$dom: ${tr("marked as spam, can't be added")}';
    toast(
      context,
      words,
      action: tr('Undo'),
      onAction: () async {
        await Api.instance.post('link-gaps/decide', {'site_id': site, 'domain': dom, 'decision': 'auto', if (removed.isNotEmpty) 'restore': removed}).catchError((_) => null);
        await _after(site);
      },
    );
  }

  Future<void> _addPicked(BuildContext context, int site) async {
    final domains = [...s.picked];
    if (domains.isEmpty || s.adding) return;
    s.set(() => s.adding = true);
    Object? a;
    try {
      a = await Api.instance.post('link-gaps/add', {'site_id': site, 'domains': domains});
    } on ApiError catch (e) {
      s.set(() => s.adding = false);
      if (context.mounted) toast(context, tr(e.message));
      return;
    }
    final added = [for (final x in a.map['added'].list) '$x'];
    final skipped = a.map['skipped'].list.length;
    final Object? rows = await Api.instance.get('prospects', query: {'site_id': site}).catchError((_) => null);
    final ids = [
      for (final r in rows.map['prospects'].list)
        if (added.contains(r.map['domain'])) ?r.map['id'].integer,
    ];
    s.set(() {
      s.adding = false;
      s.picked.clear();
    });
    await _after(site);
    if (!context.mounted) return;
    final n = added.length;
    toast(
      context,
      '${Fmt.n(n)} ${tr(n == 1 ? 'domain added to In consideration' : 'domains added to In consideration')}${skipped > 0 ? '. ${Fmt.n(skipped)} ${tr('skipped')}' : ''}',
      action: n > 0 ? tr('Undo') : null,
      onAction: () async {
        for (final id in ids) {
          await Api.instance.delete('prospects/$id').catchError((_) => null);
        }
        await _after(site);
      },
    );
  }

  /// Straight to Backlinks → To do: a mediator is needed (comp-gaps.js openTodo / saveTodo).
  Future<void> _todo(BuildContext context, int site) async {
    final domains = [...s.picked];
    final names = [for (final m in (s.ref.read(apiGet(mediatorsReq)).value).map['mediators'].list) m.map['name'].str ?? ''];
    final mediator = TextEditingController();
    final type = TextEditingController(text: 'Guest post');
    final result = await openSheet<Map<String, Object?>>(
      context,
      title: tr('Add to To do'),
      builder: (ctx) {
        String? error;
        var busy = false;
        return StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${Fmt.n(domains.length)} ${tr(domains.length == 1 ? 'domain' : 'domains')}', style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 10),
              NameField(controller: mediator, label: '${tr('Mediator')} *', names: names, autofocus: true),
              const SizedBox(height: 10),
              NameField(controller: type, label: tr('Link type'), names: [for (final t in linkTypes) t]),
              const SizedBox(height: 6),
              Text(tr('Straight to Backlinks → To do, skipping In consideration. Add each article\'s Google Docs link there.'), style: Theme.of(ctx).textTheme.bodySmall),
              FormError(error),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        if (mediator.text.trim().isEmpty) {
                          set(() => error = tr('Choose a mediator.'));
                          return;
                        }
                        set(() => busy = true);
                        var ids = <int>[];
                        try {
                          // The server only moves what is in consideration, so they pass through it on the way.
                          final Object? a = await Api.instance.post('link-gaps/add', {'site_id': site, 'domains': domains});
                          final added = {for (final x in a.map['added'].list) '$x'};
                          final Object? rows = await Api.instance.get('prospects', query: {'site_id': site});
                          ids = [
                            for (final r in rows.map['prospects'].list)
                              if (added.contains(r.map['domain'])) ?r.map['id'].integer,
                          ];
                          Object? moved;
                          if (ids.isNotEmpty) moved = await Api.instance.post('backlinks/todo/move', {'prospect_ids': ids, 'mediator': mediator.text.trim(), 'link_type': type.text.trim()});
                          if (ctx.mounted) Navigator.pop(ctx, {'skipped': a.map['skipped'].list.length, 'saved': moved.map['saved'].list, 'logged': moved.map['skipped'].list.length});
                        } on ApiError catch (e) {
                          set(() {
                            busy = false;
                            error = ids.isNotEmpty ? '${tr('Added to In consideration, not To do')}: ${tr(e.message)}' : tr(e.message);
                          });
                        }
                      },
                child: Text(tr('Add to To do')),
              ),
            ],
          ),
        );
      },
    );
    if (result == null) {
      await _after(site);
      return;
    }
    s.picked.clear();
    await _after(site);
    if (!context.mounted) return;
    final made = result['saved'].list;
    final n = made.length, logged = result['logged'].integer ?? 0, skipped = result['skipped'].integer ?? 0;
    final words =
        '${Fmt.n(n)} ${tr(n == 1 ? 'domain added to To do' : 'domains added to To do')}'
        '${logged > 0 ? '. ${Fmt.n(logged)} ${tr(logged == 1 ? 'is already in Backlinks: kept in In consideration' : 'are already in Backlinks: kept in In consideration')}' : ''}'
        '${skipped > 0 ? '. ${Fmt.n(skipped)} ${tr('skipped')}' : ''}';
    toast(
      context,
      words,
      action: n > 0 ? tr('Undo') : null,
      onAction: () async {
        try {
          final Object? back = await Api.instance.post('backlinks/todo/move-back', {
            'ids': [for (final r in made) r.map['id']],
          });
          for (final r in back.map['prospects'].list) {
            await Api.instance.delete('prospects/${r.map['id']}').catchError((_) => null);
          }
        } on ApiError catch (_) {}
        await _after(site);
      },
    );
  }

  void _task(BuildContext context, int site, List<String> domains) {
    final names = [
      for (final dom in domains) name(all.firstWhere((g) => domain(g) == dom, orElse: () => {'domain': dom})),
    ];
    showNewTask(
      context,
      s.ref,
      title: '${tr('Get a link from')} ${names.take(3).join(', ')}${names.length > 3 ? ' +${names.length - 3}' : ''}',
      siteId: site,
      about: TaskAbout(
        main: 'domain',
        items: [
          for (final n in names.take(40)) {'kind': 'domain', 'ref': n.toLowerCase(), 'label': n},
        ],
        source: {
          'type': 'competitor',
          'label': '${tr('Link gaps')}: ${Fmt.n(names.length)} ${tr(names.length == 1 ? 'domain' : 'domains')}',
          'facts': names.take(20).toList(),
          'link': '#competitors/gaps',
        },
      ),
    );
  }

  Future<void> _spamPicked(BuildContext context, int site) async {
    final domains = [...s.picked];
    s.set(() => s.adding = true);
    final done = <String>[];
    for (final dom in domains) {
      try {
        await Api.instance.post('link-gaps/decide', {'site_id': site, 'domain': dom, 'decision': 'spam'});
        done.add(dom);
      } on ApiError catch (e) {
        if (context.mounted) toast(context, tr(e.message));
        break;
      }
    }
    s.set(() {
      s.adding = false;
      s.picked.removeAll(done);
    });
    await _after(site);
    if (done.isEmpty || !context.mounted) return;
    toast(
      context,
      '${Fmt.n(done.length)} ${tr(done.length == 1 ? 'domain marked as spam' : 'domains marked as spam')}',
      action: tr('Undo'),
      onAction: () async {
        for (final dom in done) {
          await Api.instance.post('link-gaps/decide', {'site_id': site, 'domain': dom, 'decision': 'auto'}).catchError((_) => null);
        }
        await _after(site);
      },
    );
  }

  Widget selectionBar(BuildContext context, int site) => SelectionBar(
        count: s.picked.length,
        onClear: () => s.set(s.picked.clear),
        actions: [
          TextButton(onPressed: s.adding ? null : () => _addPicked(context, site), child: Text(tr('In consideration'))),
          TextButton(onPressed: s.adding ? null : () => _todo(context, site), child: Text(tr('To do'))),
          IconButton(
            tooltip: tr('More'),
            color: C.of(context).sky,
            icon: const Icon(LucideIcons.ellipsis),
            onPressed: s.adding
                ? null
                : () => openSheet<void>(context, title: selectedWords(s.picked.length), builder: (ctx) => Column(children: [
                      if (s.ref.read(accessProvider).canEdit('tasks')) ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(LucideIcons.squareCheck),
                        title: Text(tr('Create task')),
                        onTap: () {
                          Navigator.pop(ctx);
                          _task(context, site, [...s.picked]);
                        },
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(LucideIcons.ban),
                        title: Text(tr('Mark as spam')),
                        onTap: () {
                          Navigator.pop(ctx);
                          _spamPicked(context, site);
                        },
                      ),
                    ])),
          ),
        ],
      );

  // ---- upload and edit ---------------------------------------------------------------------------------------------------
  Future<void> _upload(BuildContext context, int site, int competitorId) async {
    final comps = competitors;
    var who = competitorId;
    PickedFile? file;
    Map<String, Object?>? result;
    String? error;
    var busy = false;
    await openSheet<void>(context, title: tr("Upload a competitor's links"), tall: true, builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
          final c = C.of(ctx);
          if (result != null) {
            final r = result!;
            Widget stat(String label, Object? v) => Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr(label), style: TextStyle(fontSize: 12, color: c.text2)),
                    Text(Fmt.n(v.number ?? 0), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                  ]),
                );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${tr('Links to')} ${comps.firstWhere((x) => x['id'] == who, orElse: () => {})['host'].str ?? ''}${r['source_label'] != null ? ' · ${r['source_label']}' : ''}',
                  style: TextStyle(color: c.text2),
                ),
                const SizedBox(height: 10),
                Row(children: [stat('Rows', r['total']), stat('Domains', r['domains']), stat('Flagged as spam', r['flagged'] ?? r['removed_spam']), stat('No address', r['removed_no_url'])]),
                Note(tr('Next, each home page is read once to flag spam. Nothing is removed; only good ones can be added.')),
                const SizedBox(height: 8),
                FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Done'))),
                TextButton(onPressed: () => set(() => result = null), child: Text(tr('Upload another'))),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr("A CSV of this competitor's links from a free SEMrush or Ubersuggest account, with a URL or domain column."), style: TextStyle(fontSize: 13, color: c.text2)),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: who,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('Competitor')),
                items: [
                  for (final x in comps)
                    DropdownMenuItem(
                      value: x['id'].integer,
                      child: Text(
                        '${x['host']} · ${tr(x['has_file'] == true
                            ? 'File uploaded'
                            : x['has_data'] == true
                            ? 'Links found'
                            : 'No file yet')}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => set(() {
                  who = v ?? who;
                  error = null;
                }),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                icon: const Icon(LucideIcons.fileUp, size: 18),
                label: Text(file?.name ?? tr('File'), overflow: TextOverflow.ellipsis),
                onPressed: () async {
                  final f = await pickFiles(extensions: ['csv', 'tsv', 'txt']);
                  if (f.isNotEmpty) {
                    set(() {
                      file = f.first;
                      error = null;
                    });
                  }
                },
              ),
              FormError(error),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: file == null || busy
                    ? null
                    : () async {
                        set(() => busy = true);
                        try {
                          final Object? a = await Api.instance.upload('link-gaps/import', FormData.fromMap({'file': file!.part, 'site_id': '$site', 'competitor_id': '$who'}));
                          set(() {
                            result = a.map;
                            busy = false;
                            file = null;
                          });
                          s.ref.invalidate(apiGet(s._req(site)));
                          s.ref.invalidate(apiGet(Req('competitors', {'site_id': site})));
                        } on ApiError catch (e) {
                          final m = RegExp(r'^This CSV has no URL or domain column\. Headers found: (.*)\.$').firstMatch(e.message);
                          set(() {
                            busy = false;
                            error = m != null && Words.lang == 'fr' ? "Ce CSV n'a pas de colonne URL ou domaine. En-têtes trouvés : ${m[1]}." : tr(e.message);
                          });
                        }
                      },
                icon: const Icon(LucideIcons.listPlus, size: 16),
                label: Text(tr(busy ? 'Uploading…' : 'Upload')),
              ),
            ],
          );
        },
      ),
    );
  }

  /// Facts typed by hand from tools with no connection here; or a domain added by hand (comp-gaps.js COMP.editGap).
  Future<void> _edit(BuildContext context, Gap? g, List<Map<String, Object?>> rivals) async {
    final site = s.ref.read(siteProvider)!;
    final Map<String, Object?> typed = g == null ? const {} : g['edit'].map;
    final dom = TextEditingController();
    final score = TextEditingController(text: typed['authority'].str ?? '');
    final tool = TextEditingController(text: typed['authority_label'].str ?? '');
    final url = TextEditingController(text: typed['sample_url'].str ?? '');
    final mine = [for (final r in g?['competitors'].list ?? const <Object?>[]) r.map];
    final shownRivals = [...rivals, ...mine.where((r) => !rivals.any((x) => x['id'] == r['id']))];
    final before = {for (final r in mine) r['id'].integer};
    final ticked = <int?>{...before, if (g == null && rivals.length == 1) rivals.first['id'].integer};
    String autoWords() {
      if (g == null) return '';
      if (g['auto_authority'].number != null) {
        final label = g['auto_authority_label'].str;
        return '${tr('From your files')}: ${Fmt.n(g['auto_authority'].number)}${label == null ? '' : ' · ${toolOf(label)}'}';
      }
      if (g['top_percent'].number != null) return '${tr('From Common Crawl')}: ${tr('Top')} ${Fmt.n(g['top_percent'].number, decimals: 1)}%';
      return tr('No score from a file yet');
    }

    final outcome = await openSheet<String>(
      context,
      title: g == null ? tr('Add a domain') : '${tr('Edit domain')}: ${name(g)}',
      tall: true,
      builder: (ctx) {
        String? error;
        var busy = false;
        return StatefulBuilder(
          builder: (ctx, set) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr(g == null ? 'Found in a tool not connected here' : 'From a tool not connected here. Uploads never overwrite it.'), style: Theme.of(ctx).textTheme.bodySmall),
              FormError(error),
              const SizedBox(height: 8),
              if (g == null) ...[
                TextField(
                  controller: dom,
                  autofocus: true,
                  autocorrect: false,
                  decoration: InputDecoration(labelText: '${tr('Domain or link')} *', hintText: 'example.com'),
                ),
                const SizedBox(height: 10),
              ],
              TextField(controller: score, autofocus: g != null, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: tr('Authority score, 0 to 100'))),
              const SizedBox(height: 10),
              NameField(controller: tool, label: tr('Tool'), names: const ['Ahrefs', 'SEMrush', 'Moz', 'Majestic', 'Ubersuggest']),
              if (g != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(autoWords(), style: Theme.of(ctx).textTheme.bodySmall),
                ),
              const SizedBox(height: 10),
              Text(tr('Links to'), style: Theme.of(ctx).textTheme.titleSmall),
              for (final r in shownRivals)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: ticked.contains(r['id'].integer),
                  secondary: DomainLogo(r['host'].str ?? '', size: 20),
                  title: Text(r['host'].str ?? ''),
                  onChanged: (v) => set(() => v == true ? ticked.add(r['id'].integer) : ticked.remove(r['id'].integer)),
                ),
              TextField(
                controller: url,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(labelText: tr('Example link'), hintText: g == null ? 'https://example.com/page' : (g['sample_url'].str ?? 'https://${domain(g)}/')),
              ),
              if (typed['at'] != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('${tr('Edited')} ${dayWords(typed['at'].str)}${typed['by'] != null ? ' · ${typed['by']}' : ''}', style: Theme.of(ctx).textTheme.bodySmall),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: busy
                    ? null
                    : () async {
                        final chosen = [for (final t in ticked) ?t];
                        if (g == null && dom.text.trim().isEmpty) {
                          set(() => error = tr('Say which domain.'));
                          return;
                        }
                        if (chosen.isEmpty) {
                          set(() => error = tr(g != null ? 'A domain needs at least one competitor. To hide it, mark it as spam.' : 'Pick a competitor.'));
                          return;
                        }
                        set(() => busy = true);
                        final raw = score.text.trim();
                        try {
                          if (g == null) {
                            final Object? a = await Api.instance.post('link-gaps/add-domain', {
                              'domain': dom.text.trim(),
                              'competitors': chosen,
                              'authority': raw.isEmpty ? null : num.tryParse(raw) ?? raw,
                              'authority_label': tool.text.trim(),
                              'sample_url': url.text.trim(),
                            });
                            final m = a.map;
                            final words = [
                              '${m['domain']}: ${tr(m['existing'] == true ? 'already listed, so it was updated' : 'added')}.',
                              if (m['flagged'] == true) tr("Its name looks like spam, so it's flagged."),
                              if (m['links_to'].list.isNotEmpty) "${tr('It already links to')} ${m['links_to'].list.join(', ')}, ${tr("so it's left out there.")}",
                            ];
                            if (ctx.mounted) Navigator.pop(ctx, words.join(' '));
                          } else {
                            await Api.instance.post('link-gaps/edit', {
                              'domain': domain(g),
                              'authority': raw.isEmpty ? null : num.tryParse(raw) ?? raw,
                              'authority_label': tool.text.trim(),
                              'sample_url': url.text.trim(),
                              'add_competitors': chosen.where((id) => !before.contains(id)).toList(),
                              'remove_competitors': before.where((id) => id != null && !chosen.contains(id)).toList(),
                            });
                            if (ctx.mounted) Navigator.pop(ctx, '${name(g)}: ${tr('saved')}');
                          }
                        } on ApiError catch (e) {
                          set(() {
                            busy = false;
                            error = tr(e.message);
                          });
                        }
                      },
                child: Text(tr(g == null ? 'Add' : 'Save')),
              ),
              if (g != null && g['edit'] != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: typed['hand_only'] == true ? C.of(ctx).down : null),
                  onPressed: () async {
                    try {
                      await Api.instance.post('link-gaps/edit/reset', {'domain': domain(g)});
                      if (ctx.mounted) Navigator.pop(ctx, '!reset');
                    } on ApiError catch (e) {
                      set(() => error = tr(e.message));
                    }
                  },
                  child: Text(tr(typed['hand_only'] == true ? 'Remove domain' : 'Back to automatic')),
                ),
            ],
          ),
        );
      },
    );
    if (outcome == null) return;
    await _after(site);
    if (!context.mounted) return;
    if (outcome == '!reset') {
      toast(
        context,
        '${name(g!)}: ${tr(typed['hand_only'] == true ? 'removed' : 'back to automatic')}',
        action: tr('Undo'),
        onAction: () async {
          final again = {'domain': domain(g), 'authority': typed['authority'], 'authority_label': typed['authority_label'].str ?? '', 'sample_url': typed['sample_url'].str ?? ''};
          await (typed['hand_only'] == true
                  ? Api.instance.post('link-gaps/add-domain', {...again, 'competitors': typed['added']})
                  : Api.instance.post('link-gaps/edit', {...again, 'add_competitors': typed['added'], 'remove_competitors': typed['removed']}))
              .catchError((_) => null);
          await _after(site);
        },
      );
    } else {
      toast(context, outcome);
    }
  }
}
