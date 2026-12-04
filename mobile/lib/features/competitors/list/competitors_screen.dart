import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../shell/screen.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../comp_common.dart';
import 'add_sheet.dart';
import 'beat_section.dart';
import 'changes_section.dart';
import 'links_section.dart';
import 'list_data.dart';
import 'rival_card.dart';

/// The Competitors screen (web: design/mockups/comp-summary.js on the simpler screens, ocean-market.js summaryTop,
/// comp-setup.js): what's missing, four number cards, a card per competitor (and one for my site), then Changes, They beat
/// you on and Shared links. It only reads, except Add, Tracking and Remove.
class CompetitorsScreen extends ConsumerStatefulWidget {
  const CompetitorsScreen({super.key});
  @override
  ConsumerState<CompetitorsScreen> createState() => _CompetitorsScreenState();
}

/// The four collective questions, each loading and failing on its own (comp-summary.js fetchSection).
Req collectiveReq(String part, int? site, {int days = 30}) => Req('collective/$part', {'site_id': ?site, if (part == 'moves' && days != 30) 'days': days});

class _CompetitorsScreenState extends ConsumerState<CompetitorsScreen> {
  String _low = 'moves';
  String _find = '';
  int _days = 30;
  String _rival = ''; // one competitor's id picked for Changes and They beat you on ('' = all)
  final _lowKey = GlobalKey();
  final _findField = TextEditingController();

  Future<void> _refresh(int? site) async {
    await Future.wait([
      for (final p in ['rivals', 'keywords', 'links']) reload(ref, collectiveReq(p, site)),
      reload(ref, collectiveReq('moves', site, days: _days)),
      if (site != null) reload(ref, competitorsReq(site)),
    ]);
  }

  void _jump(String part) {
    setState(() => _low = part);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _lowKey.currentContext;
      if (ctx != null) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _findField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final site = ref.watch(siteProvider);
    final host = ref.watch(siteHostProvider);
    final access = ref.watch(accessProvider);
    final canEdit = access.canEdit('competitors');
    final rivalsV = ref.watch(apiGet(collectiveReq('rivals', site)));
    final keywordsV = ref.watch(apiGet(collectiveReq('keywords', site)));
    final movesV = ref.watch(apiGet(collectiveReq('moves', site, days: _days)));
    final linksV = ref.watch(apiGet(collectiveReq('links', site)));
    final listV = site == null ? null : ref.watch(apiGet(competitorsReq(site)));

    final rivalsData = rivalsV.value == null ? null : asMap(rivalsV.value);
    final listRows = listV?.value == null ? null : asMap(listV!.value)['competitors'].l.map((x) => x.m).toList();
    final listById = {for (final l in listRows ?? const <Map<String, Object?>>[]) l['id'].integer: l};
    final listPending = site != null && listV != null && listV.value == null && !listV.hasError;

    // allRivals(): the summary's rows (only those On) plus the ones the list adds, on Pages only or Off.
    List<Map<String, Object?>> allRivals() {
      if (rivalsData == null) return const [];
      final rows = rivalsData['rivals'].l.map((x) => x.m).toList();
      if (site == null || listRows == null) return rows;
      final have = rows.map((r) => r['id'].integer).toSet();
      final mineSite = rivalsData['sites'].l.map((x) => x.m).firstWhere((s) => s['id'].integer == site, orElse: () => {'id': site, 'host': host ?? ''});
      return [
        ...rows,
        for (final l in listRows)
          if (!have.contains(l['id'].integer))
            {'id': l['id'], 'host': l['host'], 'display': l['display'], 'crawl': l['crawl'], 'edits_30d': l['edits_30d'], 'ranks_on': null, 'they_ahead': null, 'i_ahead': null, 'not_found': 0, 'sites': [mineSite]},
      ];
    }

    final rivals = allRivals();
    String trackingOfRow(Map<String, Object?> r) => listById[r['id'].integer]?['tracking'].str ?? 'on';
    final counts = {'on': 0, 'pages': 0, 'off': 0};
    for (final r in rivals) {
      counts[trackingOfRow(r)] = (counts[trackingOfRow(r)] ?? 0) + 1;
    }
    final noneOn = rivals.isNotEmpty && counts['on'] == 0;
    final allOff = rivals.isNotEmpty && counts['off'] == rivals.length;

    final children = <Widget>[];

    // ---- what's missing (comp-setup.js) ----
    if (site != null && rivalsData != null && !listPending) {
      final setup = _setupLine(context, rivalsData, rivals.length, site, host ?? '', canEdit);
      if (setup != null) children.add(setup);
    }

    if (rivalsV.hasError && rivalsData == null) {
      children.add(Failed(rivalsV.error!, onRetry: () => ref.invalidate(apiGet(collectiveReq('rivals', site)))));
    } else if (rivalsData == null || listPending) {
      children.add(const Loading(blocks: 4));
    } else if (rivals.isEmpty) {
      children.add(site != null
          ? Empty(tr('Know one already?'), detail: tr('Add its address by hand, up to 200 at once.'), icon: LucideIcons.crosshair, action: canEdit ? tr('Add competitors') : null, onAction: () => openAddCompetitors(context, ref, site: site))
          : Column(children: [
              Empty(tr('No competitors yet'), detail: tr('Upload keywords in Find competitors to see who ranks against you.'), icon: LucideIcons.crosshair, action: canEdit ? tr('Add competitors') : null, onAction: () => openAddCompetitors(context, ref, site: site)),
            ]));
    } else {
      // ---- the four number cards (ocean-market.js summaryTop) ----
      children.add(_numbers(context, rivals, keywordsV.value == null ? null : asMap(keywordsV.value), movesV.value == null ? null : asMap(movesV.value), linksV.value == null ? null : asMap(linksV.value), noneOn));
      // ---- head: watching words + Add ----
      children.add(_head(context, rivals.length, counts, canEdit, site));
      // ---- find box ----
      if (rivals.length > 1 || _find.isNotEmpty) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: SearchField(hint: tr('Find a competitor'), controller: _findField, onChanged: (v) => setState(() => _find = v.trim())),
        ));
      }
      // ---- cards ----
      final shown = rivals.where((r) => _matches(r, _find)).toList();
      if (_find.isEmpty) {
        for (final m in rivalsData['mine'].l.map((x) => x.m)) {
          children.add(YouCard(m));
        }
      }
      if (_find.isNotEmpty && shown.isEmpty) {
        children.add(Empty(trf('No competitor matches “{text}”.', {'text': _find}), icon: LucideIcons.searchX, action: tr('Show all'), onAction: () {
          _findField.clear();
          setState(() => _find = '');
        }));
      }
      for (final r in shown) {
        children.add(RivalCard(
          r,
          list: listById[r['id'].integer],
          allSites: site == null,
          canEdit: canEdit,
          picked: _rival == '${r['id']}',
          onPick: () => _pick('${r['id']}'),
          onChanged: () => _refresh(site),
        ));
      }
      final notes = _watchNote(context, rivals, listById);
      if (notes != null) children.add(notes);

      // ---- the lower tabs: Changes / They beat you on / Shared links ----
      final f = linksV.value == null ? null : asMap(linksV.value)['funnel'].m;
      children.add(Padding(
        key: _lowKey,
        padding: const EdgeInsets.only(top: 8),
        child: ChipRow(
          selected: _low,
          onSelect: (id) => setState(() => _low = id),
          items: [
            ChipItem('moves', tr('Changes'), count: _positive(movesV.value == null ? null : asMap(movesV.value)['total'].number)),
            ChipItem('keywords', tr('They beat you on'), count: _positive(keywordsV.value == null ? null : asMap(keywordsV.value)['total'].number)),
            ChipItem('links', tr('Shared links'), count: f == null ? null : _positive(f['good'].number)),
          ],
        ),
      ));
      final pickedRival = _rival.isEmpty ? null : rivals.where((r) => '${r['id']}' == _rival).firstOrNull;
      if (pickedRival != null) {
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: InputChip(
              avatar: DomainLogoSmall(pickedRival['host'].str ?? ''),
              label: Text(trf('Showing only {rival}: show all competitors', {'rival': nameOf(pickedRival)}), overflow: TextOverflow.ellipsis),
              onDeleted: () => setState(() => _rival = ''),
              onPressed: () => setState(() => _rival = ''),
            ),
          ),
        ));
      }
      switch (_low) {
        case 'moves':
          children.add(ChangesSection(
            value: movesV,
            days: _days,
            rivalId: _rival,
            rivalHost: pickedRival?['host'].str,
            rivalName: pickedRival == null ? null : nameOf(pickedRival),
            allOff: allOff,
            onDays: (d) => setState(() => _days = d),
            onRetry: () => ref.invalidate(apiGet(collectiveReq('moves', site, days: _days))),
            onShowAll: () => setState(() => _rival = ''),
          ));
        case 'keywords':
          children.add(BeatSection(
            value: keywordsV,
            noneOn: noneOn,
            rivalHost: pickedRival?['host'].str,
            onRetry: () => ref.invalidate(apiGet(collectiveReq('keywords', site))),
          ));
        default:
          children.add(LinksSection(
            value: linksV,
            allOff: allOff,
            canEdit: canEdit,
            onRetry: () => ref.invalidate(apiGet(collectiveReq('links', site))),
            onChanged: () => reload(ref, collectiveReq('links', site)),
          ));
      }
    }

    return MainScreen(
      title: tr('Competitors'),
      sub: rivalsData == null ? null : _basis(rivalsData['coverage'].m),
      period: false,
      onRefresh: () => _refresh(site),
      children: children,
    );
  }

  num? _positive(num? n) => n == null || n == 0 ? null : n;

  void _pick(String id) {
    setState(() => _rival = _rival == id ? '' : id);
    if (_rival.isNotEmpty) _jump(_low == 'links' ? 'moves' : _low);
  }

  static String _fold(String s) {
    const from = 'àáâäãåçèéêëìíîïñòóôöõùúûüýÿ', to = 'aaaaaaceeeeiiiinooooouuuuyy';
    final b = StringBuffer();
    for (final ch in s.toLowerCase().split('')) {
      final i = from.indexOf(ch);
      b.write(i < 0 ? ch : to[i]);
    }
    return b.toString().replaceFirst(RegExp(r'^www\.'), '').trim();
  }

  bool _matches(Map<String, Object?> r, String find) => find.isEmpty || _fold('${r['display'] ?? ''} ${r['host'] ?? ''} ${r['about'].m['title'] ?? ''}').contains(_fold(find));

  /// "{checked} of {total} keywords checked · SerpApi · checked 3 h ago" (basisHtml).
  String? _basis(Map<String, Object?> c) {
    final total = c['keywords'].integer ?? 0, checked = c['checked'].integer ?? 0;
    if (total == 0 || checked == 0) return null;
    final when = c['newest'] == c['oldest']
        ? trf('checked {when}', {'when': agoShort(c['newest'].str)})
        : trf('newest check {newest}, oldest {oldest}', {'newest': agoShort(c['newest'].str), 'oldest': agoShort(c['oldest'].str)});
    final tools = c['tools'].l.map((x) => '$x').join(', ');
    return [trf('{checked} of {total} keywords checked', {'checked': Fmt.n(checked), 'total': Fmt.n(total)}), if (tools.isNotEmpty) tools, when].join(' · ');
  }

  /// comp-setup.js: the one line that says what's missing, with the one or two places that fix it.
  Widget? _setupLine(BuildContext context, Map<String, Object?> d, int rivals, int site, String host, bool canEdit) {
    final c = d['coverage'].m;
    final keywords = c['keywords'].integer ?? 0, checked = c['checked'].integer ?? 0;
    String words;
    List<(String, String, IconData)> buttons;
    final find = ('find', tr('Find competitors'), LucideIcons.target);
    final addKw = ('keywords', tr('Add keywords'), LucideIcons.keyRound);
    if (rivals == 0 && keywords == 0) {
      words = trf('No competitors or keywords for {host} yet.', {'host': host});
      buttons = [find, addKw];
    } else if (rivals == 0) {
      words = trf('No competitors yet for {host}.', {'host': host});
      buttons = [find]; // Add by hand sits in the empty card under this line, so it isn't said twice
    } else if (keywords == 0) {
      words = trf('No keyword list for {host}, so no positions to compare.', {'host': host});
      buttons = [addKw, ('check', tr('Keyword check'), LucideIcons.listOrdered)];
    } else if (checked == 0) {
      words = trf('{n} keywords saved, not checked yet: positions show —.', {'n': Fmt.n(keywords)});
      buttons = [('keywords', tr('Open Keywords'), LucideIcons.keyRound), ('check', tr('Keyword check'), LucideIcons.listOrdered)];
    } else {
      return null;
    }
    final col = C.of(context);
    void go(String what) {
      switch (what) {
        case 'find':
          context.push('/competitors/find?site=$site');
        case 'check':
          context.go('/keywords?tab=check');
        default:
          context.go('/keywords');
      }
    }

    return Semantics(
      liveRegion: true,
      child: Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.info, size: 17, color: col.blue),
            const SizedBox(width: 8),
            Expanded(child: Text(words, style: TextStyle(color: col.text, fontSize: 13.5, height: 1.4))),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < buttons.length; i++)
              if (buttons[i].$1 != 'find' || canEdit)
                i == 0
                    ? FilledButton.icon(onPressed: () => go(buttons[i].$1), icon: Icon(buttons[i].$3, size: 16), label: Text(buttons[i].$2))
                    : OutlinedButton.icon(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)), onPressed: () => go(buttons[i].$1), icon: Icon(buttons[i].$3, size: 16), label: Text(buttons[i].$2)),
          ]),
        ]),
      ),
    );
  }

  /// "keywords · of 12 tracked": different keywords. When some are tracked on several sites, Keywords' Tracked counts a
  /// row per site (14), so this says "different keywords" and the reader sees why the two differ.
  String _ofTracked(Map<String, Object?> cov) {
    final n = cov['keywords'].number ?? 0, rows = cov['tracked_rows'].number;
    if (rows != null && rows > n) return trf('of {n} different keywords', {'n': Fmt.n(n)});
    return '${tr('keywords')} · ${tr('of')} ${Fmt.n(n)} ${tr('tracked')}';
  }

  /// ocean-market.js summaryTop: unknown is unknown (—), never 0; still loading is "…".
  Widget _numbers(BuildContext context, List<Map<String, Object?>> rivals, Map<String, Object?>? kw, Map<String, Object?>? mv, Map<String, Object?>? ln, bool noneOn) {
    final c = C.of(context);
    String val(Object? v, {bool loading = false}) => loading ? '…' : (v == null ? '—' : Fmt.n(v as num));
    final reading = rivals.where((r) => r['crawl'].m['baseline_done'].yes).length;
    final kwTotal = kw == null ? null : ((kw['coverage'].m['checked'].integer ?? 0) > 0 && !noneOn ? kw['total'].number : null);
    final f = ln?['funnel'].m;
    final links = ln == null ? null : ((ln['rivals_with_data'].integer ?? 0) > 0 ? (f?['good']).number : null);
    final days = mv?['days'].integer ?? _days;
    return NumGrid([
      NumCard(
        label: tr('Competitors'),
        value: Fmt.n(rivals.length),
        under: Text('${Fmt.n(reading)} ${tr('with pages read')}'),
      ),
      NumCard(
        label: tr('They beat you on'),
        value: val(kwTotal, loading: kw == null),
        under: kw == null ? null : Text(kwTotal == null ? (noneOn ? tr('None tracked for keywords') : tr('None checked yet')) : _ofTracked(kw['coverage'].m), style: TextStyle(color: kwTotal != null && kwTotal > 0 ? c.themText : null)),
        selected: _low == 'keywords',
        onTap: () => _jump('keywords'),
      ),
      NumCard(
        label: tr('Changes'),
        value: val(mv?['total'].number, loading: mv == null),
        under: mv == null ? null : Text(trf('last {n} days', {'n': Fmt.n(days)})),
        selected: _low == 'moves',
        onTap: () => _jump('moves'),
      ),
      NumCard(
        label: tr('Shared links'),
        value: val(links, loading: ln == null),
        under: f == null ? null : Text('${tr('good domains')} · ${Fmt.n(f['shared'].number ?? 0)} ${tr('link to 2+')}'),
        selected: _low == 'links',
        onTap: () => _jump('links'),
      ),
    ]);
  }

  /// "Watching 3 competitors." and Add (comp-summary.js watchingWords + the head's main button).
  Widget _head(BuildContext context, int all, Map<String, int> counts, bool canEdit, int? site) {
    final c = C.of(context);
    final watched = (counts['on'] ?? 0) + (counts['pages'] ?? 0);
    String words;
    if (watched == 0) {
      words = plural(all, '{n} competitor, paused: set it to On to compare keywords.', '{n} competitors, all paused: set one to On to compare.');
    } else {
      final first = (counts['off'] ?? 0) > 0
          ? trf(watched == 1 ? 'Watching 1 of {n} competitors.' : 'Watching {w} of {n} competitors.', {'w': Fmt.n(watched), 'n': Fmt.n(all)})
          : plural(all, 'Watching {n} competitor.', 'Watching {n} competitors.');
      words = (counts['on'] ?? 0) > 0 ? first : '$first ${tr('None tracked for keywords: set one to On.')}';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
      child: Row(children: [
        Expanded(child: Text(words, style: TextStyle(color: c.text2, fontSize: 13))),
        if (canEdit) ...[
          const SizedBox(width: 8),
          FilledButton.icon(
            onPressed: () => openAddCompetitors(context, ref, site: site),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: Text(tr(site == null ? 'Add competitors' : 'Add a competitor')),
          ),
        ],
      ]),
    );
  }

  /// Under the cards, once per kind: how many block bots or failed their last read (comp-list.js watchNotes).
  Widget? _watchNote(BuildContext context, List<Map<String, Object?>> rivals, Map<int?, Map<String, Object?>> listById) {
    final live = rivals.where((r) => listById[r['id'].integer]?['tracking'] != 'off').toList();
    List<String> hostsWith(String s) => live.where((r) => r['crawl'].m['status'] == s).map(compName).toList();
    String names(List<String> h) => h.take(3).join(', ') + (h.length > 3 ? ' ${trf('and {n} more', {'n': Fmt.n(h.length - 3)})}' : '');
    final blocked = hostsWith('blocked'), failed = hostsWith('failed');
    final lines = [
      if (blocked.isNotEmpty) trf(blocked.length == 1 ? '{n} blocks bots: {hosts} — edits can\'t be tracked.' : '{n} block bots: {hosts} — edits can\'t be tracked.', {'n': Fmt.n(blocked.length), 'hosts': names(blocked)}),
      if (failed.isNotEmpty) trf('Read failed ×{n}: {hosts} — retries at the next daily read.', {'n': Fmt.n(failed.length), 'hosts': names(failed)}),
    ];
    if (lines.isEmpty) return null;
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final l in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.triangleAlert, size: 14, color: c.warn),
              const SizedBox(width: 6),
              Expanded(child: Text(l, style: TextStyle(fontSize: 12.5, color: c.text2))),
            ]),
          ),
      ]),
    );
  }
}
