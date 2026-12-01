import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../shell/top_bar.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import 'rank_trends_card.dart';
import 'refresh_data.dart';
import 'setup_line.dart';
import 'today_cards.dart';
import 'today_lists.dart';
import 'today_words.dart';

/// Today on the phone (owner's choice: numbers and the chart on top, like the web's Cobalt Today, today-ocean.js).
/// One call (GET today?…&include=setup,backlinks) draws most of it; positions, channels, rank trends and tasks are their
/// own calls, filled in where they land.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});
  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

/// The main answer for the site and period picked.
Req todayReq(WidgetRef ref, {bool watch = true}) {
  final site = watch ? ref.watch(siteProvider) : ref.read(siteProvider);
  final period = watch ? ref.watch(periodProvider) : ref.read(periodProvider);
  return Req('today', {'site_id': ?site, ...period.search(), 'include': 'setup,backlinks'});
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  String picked = 'leads';

  Future<void> _reloadAll() async {
    final req = todayReq(ref, watch: false);
    final data = ref.read(apiGet(req)).value;
    final side = data == null ? <Req>[] : sideReqs(ref, asMap(data));
    for (final r in side) {
      ref.invalidate(apiGet(r));
    }
    ref.invalidate(apiGet(rankTrendsReq(ref, watch: false)));
    ref.invalidate(apiGet(Req('tasks')));
    ref.invalidate(unreadProvider);
    await reload(ref, req);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    ref.watch(langProvider);
    final boot = ref.watch(bootProvider);
    final req = todayReq(ref);
    final answer = ref.watch(apiGet(req));
    final data = answer.value == null ? null : asMap(answer.value);

    final List<Widget> body;
    if (!access.can('today')) {
      body = [Empty(tr("You don't have access to this."), detail: tr('Ask an admin if you need it.'), icon: LucideIcons.lock)];
    } else if ((boot?.sites ?? const []).isEmpty) {
      body = [
        Empty(tr('Add a site first'), detail: tr('Connect Google to see leads, visits and clicks.'), action: access.canAdmin() ? tr('Open Settings') : null, onAction: () => context.push('/more/settings'), icon: LucideIcons.globe),
      ];
    } else {
      body = [
        Loaded(req, blocks: 5, data: (d) => TodayBody(data: asMap(d), picked: picked, onPick: (k) => setState(() => picked = k), redraw: _reloadAll)),
      ];
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _reloadAll,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 28),
            children: [
              const TopBar(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 12, 12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Semantics(header: true, child: Text(tr('Today'), style: Theme.of(context).textTheme.headlineLarge)),
                      const SizedBox(height: 2),
                      Text(longToday(), style: TextStyle(fontSize: 12.5, color: c.muted)),
                    ]),
                  ),
                  if (access.can('today') && (boot?.sites ?? const []).isNotEmpty && access.canEdit('today'))
                    Padding(padding: const EdgeInsets.only(top: 2), child: RefreshDataButton(redraw: _reloadAll)),
                ]),
              ),
              if (data != null) TodayHead(data: data),
              ...body,
            ],
          ),
        ),
      ),
    );
  }
}

/// The calls besides /api/today, which need its dates.
List<Req> sideReqs(WidgetRef ref, Map<String, dynamic> d) {
  final w = asMap(asMap(d['results'])['window']);
  if (w['from'] == null) return const [];
  final site = ref.read(siteProvider);
  return [positionsReq(site, w), channelsReq(site, w)];
}

Req positionsReq(int? site, Map<String, dynamic> w) => Req('rankings/positions', {'site_id': ?site, 'then': Day.add('${w['from']}', -1), 'to': w['to']});
Req channelsReq(int? site, Map<String, dynamic> w) {
  final ga = w['ga4'] == null ? w : asMap(w['ga4']);
  return Req('metrics/channels', {'site_id': ?site, 'from': ga['from'], 'to': ga['to']});
}

/// The dates compared and the sources, under the title (the web's simpler head).
class TodayHead extends ConsumerWidget {
  const TodayHead({super.key, required this.data});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final r = asMap(data['results']);
    final w = asMap(r['window']);
    final lines = <Widget>[];
    String against() {
      if (w['compare_unavailable'] == 'google') return tr('No comparison: Google keeps 16 months of data.');
      if (w['compare_unavailable'] != null) {
        return w['history_from'] != null ? tr('No comparison: stored data starts on {day}.').replaceAll('{day}', dayShort(asStr(w['history_from']))) : tr('No earlier period stored');
      }
      if (w['compare'] == 'none') return tr('No comparison');
      if (w['compare'] == 'yoy') return tr('vs last year');
      if (w['compare'] == 'custom' && w['compare_from'] != null) return '${tr('vs')} ${dayShort(asStr(w['compare_from']))} – ${dayShort(asStr(w['compare_to']))}';
      return tr('vs period before');
    }

    if (w['from'] != null) lines.add(Text('${dayShort(asStr(w['from']))} – ${dayShort(asStr(w['to']))} · ${against()}', style: TextStyle(fontSize: 12.5, color: c.text2)));
    // The sources as one line that opens Settings: Connect when none is connected, a warning when one stopped.
    final sources = asList(data['sources']).map(asMap).toList();
    final picked = ref.watch(siteHostProvider);
    final hosts = picked != null ? [picked] : asList(data['sites']).map((s) => '${asMap(s)['host']}').toList();
    final noGoogle = hosts.where((h) => !sources.any((s) => s['host'] == h && (s['source'] == 'gsc' || s['source'] == 'ga4'))).toList();
    String hostsWord(List<String> hs) => hs.length == 1 ? hs.first : '${Fmt.n(hs.length)} ${tr('sites')}';
    final String word;
    var warn = false;
    if (sources.isEmpty) {
      word = noGoogle.isNotEmpty ? '${hostsWord(noGoogle)}$colon${tr('connect Google')}' : tr('Connect Google');
      warn = true;
    } else {
      final ok = sources.where((s) => s['ok'] == true).length, waiting = sources.where((s) => s['waiting'] == true).length;
      warn = !(ok == sources.length || ok + waiting == sources.length);
      word = '${Fmt.n(ok)} ${tr('of')} ${Fmt.n(sources.length)} ${tr('sources OK')}${waiting > 0 ? ' · ${Fmt.n(waiting)} ${tr('waiting for data')}' : ''}';
    }
    final settings = access.canAdmin();
    lines.add(Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Semantics(container: true, button: settings, child: InkWell(
        onTap: settings ? () => context.push('/more/settings') : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(warn ? LucideIcons.triangleAlert : LucideIcons.circleCheck, size: 14, color: warn ? c.warn : c.up),
            const SizedBox(width: 6),
            Flexible(child: Text(word, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600))),
            if (settings) Icon(LucideIcons.chevronRight, size: 14, color: c.muted),
          ]),
        ),
      ),)
    ));
    // Caveats: Google Analytics ending on another day, background work behind.
    final ga = asMap(w['ga4']);
    if (ga.isNotEmpty && ga['to'] != w['to']) {
      lines.add(Text(tr("Visits and leads: {a} – {b}, where Google Analytics' data ends.").replaceAll('{a}', dayShort(asStr(ga['from']))).replaceAll('{b}', dayShort(asStr(ga['to']))),
          style: TextStyle(fontSize: 12, color: c.muted)));
    }
    final stale = asList(data['lanes']).map(asMap).where((l) => l['stale'] == true).toList();
    if (stale.isNotEmpty) {
      final m = asInt(stale.first['minutes']);
      lines.add(Text('${tr('Background work')}$colon${tr('Last ran')} ${m == null ? tr('never') : _agoMinutes(m)}', style: TextStyle(fontSize: 12, color: c.muted)));
    }
    if (data['google_stopped'] == true && r['through'] != null) {
      lines.add(Text('${tr('Google numbers stop at')} ${dayShort(asStr(r['through']))}.', style: TextStyle(fontSize: 12, color: c.warn)));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines));
  }
}

String _agoMinutes(int minutes) {
  if (minutes < 1) return tr('just now');
  final word = minutes < 60 ? '$minutes min' : minutes < 2880 ? '${(minutes / 60).round()} h' : '${(minutes / 1440).round()} ${tr('d')}';
  return Words.lang == 'fr' ? 'il y a $word' : '$word ago';
}

/// Everything under the head, from one answer.
class TodayBody extends ConsumerWidget {
  const TodayBody({super.key, required this.data, required this.picked, required this.onPick, required this.redraw});
  final Map<String, dynamic> data;
  final String picked;
  final ValueChanged<String> onPick;
  final Future<void> Function() redraw;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessProvider);
    final site = ref.watch(siteProvider);
    final r = asMap(data['results']);
    final w = asMap(r['window']);
    bool hasPoints(String k) => asList(asMap(r[k])['points']).any((p) => asMap(p)['now'] != null);
    final shown = hasPoints(picked) ? picked : (['leads', 'visits', 'clicks'].firstWhere(hasPoints, orElse: () => picked));
    final hasData = ['leads', 'visits', 'clicks'].any((k) => asMap(r[k])['value'] != null);
    final sites = asList(data['sites']).map(asMap).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!hasData) FirstRunCard(results: r, redraw: redraw),
      if (!access.limited) SetupLine(data: data),
      NumberCards(results: r, picked: shown, onPick: onPick, positions: w['from'] == null || !access.can('keywords') ? null : positionsReq(site, w)),
      Ga4Notes(results: r),
      if (hasPoints(shown)) MainChart(results: r, picked: shown, onPick: onPick, channels: w['from'] == null || !access.can('channels') ? null : channelsReq(site, w)),
      TodoCard(data: data, redraw: redraw),
      if (w['from'] != null && access.can('channels')) ChannelsCard(req: channelsReq(site, w)),
      if (w['from'] != null && access.can('keywords')) PositionsCard(req: positionsReq(site, w), then: Day.add('${w['from']}', -1)),
      PagesCard(data: data),
      if (access.can('competitors')) RivalsCard(data: data),
      WorkCard(data: data),
      if (access.can('keywords') || access.can('overview')) const RankTrendsCard(),
      if (site == null && sites.length > 1) SitesCard(sites: sites),
    ]);
  }
}
