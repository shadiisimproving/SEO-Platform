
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
import 'refresh_data.dart';
import 'today_words.dart';

/// The number cards, the chart and the cards drawn from the two side calls (positions, channels), as today-ocean.js.

const _tab = [FontFeature.tabularFigures()];

/// A side answer: a quiet grey block while it loads, nothing when this person can't open it, its error sentence otherwise.
class SideLoaded extends ConsumerWidget {
  const SideLoaded(this.req, {super.key, required this.data, this.height = 60, this.hideOnError = false});
  final Req req;
  final Widget Function(Map<String, dynamic> data) data;
  final double height;
  final bool hideOnError;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final v = ref.watch(apiGet(req));
    return v.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      data: (d) => data(asMap(d)),
      loading: () => Semantics(label: tr('Loading…'), child: Container(height: height, margin: const EdgeInsets.symmetric(vertical: 4), decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(10)))),
      error: (e, _) => hideOnError || (e is ApiError && (e.noAccess || e.status == 403))
          ? const SizedBox.shrink()
          : Text(e is ApiError ? e.message : tr("That didn't load."), style: TextStyle(color: c.muted, fontSize: 12.5)),
    );
  }
}

/// Small change badge in the reader's language ("12 %" in French).
Widget pill(num? value, {bool percent = true}) => value == null ? const SizedBox.shrink() : Change(value, unit: percent ? (Words.lang == 'fr' ? ' %' : '%') : '');

/// The sum of the period before, from the graph's days, when every day has one (today-ocean.js beforeOf).
num? beforeOf(Map<String, dynamic> data) {
  final p = asList(data['points']).map(asMap).toList();
  if (p.isEmpty || p.any((x) => x['was'] == null)) return null;
  return p.fold<num>(0, (s, x) => s + (asNum(x['was']) ?? 0));
}

String metricLabel(String key, Map<String, dynamic> data) => key == 'leads' ? leadWord(data, short: true) : key == 'visits' ? 'Visits' : 'Google clicks';
const metricRoute = {'leads': '/more/traffic?tab=leads', 'visits': '/more/traffic?tab=channels', 'clicks': '/more/search?tab=overview'};

/// What a card says when it has no number: the source's real state.
String stateWord(Map<String, dynamic> data, String key) {
  if (data['state'] == 'not_set_up') return tr('Mark forms as GA4 key events');
  final name = key == 'clicks' ? 'Search Console' : 'GA4';
  switch (data['source']) {
    case 'waiting':
      return tr('Connected. Waiting for data');
    case 'failing':
      return '$name: ${tr('stopped working')}';
    case 'ok':
      return tr('No data in this period');
  }
  return '$name: ${tr('not connected')}';
}

// ---- the first numbers aren't in yet ------------------------------------------------------------

class FirstRunCard extends ConsumerWidget {
  const FirstRunCard({super.key, required this.results, required this.redraw});
  final Map<String, dynamic> results;
  final Future<void> Function() redraw;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final states = [asMap(results['clicks'])['source'], asMap(results['visits'])['source']].whereType<String>().toList();
    String badge, line;
    Widget? act;
    if (states.contains('waiting')) {
      badge = 'Waiting for first data';
      line = 'Google is connected. Fetch the first numbers now, or they come with the next run.';
      if (access.canEdit('today')) act = RefreshDataButton(redraw: redraw, main: true);
    } else if (states.contains('failing')) {
      badge = 'Data stopped';
      line = 'Google stopped answering. See Settings.';
      if (access.canAdmin()) act = OutlinedButton(onPressed: () => context.push('/more/settings'), child: Text(tr('Open Settings')));
    } else if (states.contains('ok')) {
      return const SizedBox.shrink();
    } else {
      badge = 'Not set up yet';
      line = 'Connect Google to see leads, visits and clicks.';
      if (access.canAdmin()) act = FilledButton(onPressed: () => context.push('/more/settings'), child: Text(tr('Connect Google')));
    }
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(states.contains('failing') ? LucideIcons.triangleAlert : LucideIcons.info, size: 16, color: states.contains('failing') ? c.warn : c.blueText),
          const SizedBox(width: 6),
          Text(tr(badge), style: TextStyle(fontWeight: FontWeight.w700, color: states.contains('failing') ? c.warn : c.blueText)),
        ]),
        const SizedBox(height: 6),
        Text(tr(line), style: TextStyle(color: c.text2)),
        if (act != null) Padding(padding: const EdgeInsets.only(top: 12), child: act),
      ]),
    );
  }
}

// ---- row 1: the number cards ---------------------------------------------------------------------

class NumberCards extends StatelessWidget {
  const NumberCards({super.key, required this.results, required this.picked, required this.onPick, this.positions});
  final Map<String, dynamic> results;
  final String picked;
  final ValueChanged<String> onPick;
  final Req? positions;

  Widget _kpi(BuildContext context, String key) {
    final c = C.of(context);
    final data = asMap(results[key]);
    final has = data['value'] != null && data['state'] != 'not_set_up';
    final before = has ? beforeOf(data) : null;
    final value = asNum(data['value']);
    // Leads are few: a percentage of the period before says it better than a count.
    final change = !has ? null : (key == 'leads' && before != null ? changePct(value!, before) : asNum(data['change']));
    final String sub;
    if (!has) {
      sub = stateWord(data, key);
    } else if (before != null) {
      sub = '${tr('was')} ${Fmt.n(before)}';
    } else if (data['change'] == null) {
      sub = tr(data['blank'] == true ? 'Counting changed' : data['note'] == 'little_before' ? 'Too little data before' : 'No earlier period');
    } else {
      sub = '';
    }
    final pts = asList(data['points']).map(asMap).toList();
    final canChart = pts.any((p) => p['now'] != null);
    final label = tr(metricLabel(key, data));
    final valueText = data['state'] == 'not_set_up' ? tr('Not set up') : (value == null ? '—' : Fmt.n(value));
    return _NumCard(
      label: label,
      value: valueText,
      small: data['state'] == 'not_set_up',
      change: has ? pill(change) : null,
      sub: sub,
      selected: picked == key && canChart,
      semantic: '$label: $valueText. $sub',
      chart: has && canChart ? MiniArea(now: [for (final p in pts) asNum(p['now'])], was: [for (final p in pts) asNum(p['was'])], color: c.blue) : null,
      onTap: canChart ? () => onPick(key) : () => context.push(metricRoute[key]!),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget pair(Widget a, Widget b) => IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 8), Expanded(child: b)]));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Column(children: [
        pair(_kpi(context, 'leads'), _kpi(context, 'visits')),
        const SizedBox(height: 8),
        pair(_kpi(context, 'clicks'), positions == null ? const SizedBox.shrink() : _PageOneCard(req: positions!)),
      ]),
    );
  }
}

class _NumCard extends StatelessWidget {
  const _NumCard({required this.label, required this.value, required this.sub, required this.onTap, required this.semantic, this.change, this.chart, this.selected = false, this.small = false, this.extra});
  final String label, value, sub, semantic;
  final Widget? change, chart, extra;
  final bool selected, small;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: true,
      selected: selected,
      label: semantic,
      excludeSemantics: true,
      child: Material(
        color: c.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: selected ? c.blue : c.line, width: selected ? 2 : 1)),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 9),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.25, fontWeight: FontWeight.w600, color: c.text2))),
                ?change,
              ]),
              const SizedBox(height: 2),
              Text(value, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: small ? 17 : 25, fontWeight: FontWeight.w700, letterSpacing: -.7, height: 1.2, fontFeatures: _tab)),
              if (sub.isNotEmpty) Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
              if (extra != null) Padding(padding: const EdgeInsets.only(top: 6), child: extra!),
              const Spacer(),
              if (chart != null) Padding(padding: const EdgeInsets.only(top: 6), child: chart!),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Keywords on page 1: Search Console average position at most 10.5, now against the day before the period.
/// Search Console's own 7-day average, not our rank checks: Keywords' Top 10 counts those, so the two can differ.
/// A window with no reading at all for any keyword is a blank (—), never 0.
bool hasReading(List<Map<String, dynamic>> rows, String field) => rows.any((r) => asNum(r[field]) != null);

int countIn(List<Map<String, dynamic>> rows, String field, double lo, double hi) => rows.where((r) {
      final v = asNum(r[field]);
      return v != null && v > lo && v <= hi;
    }).length;

class _PageOneCard extends StatelessWidget {
  const _PageOneCard({required this.req});
  final Req req;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final label = tr('On page 1');
    return SideLoaded(req, height: 120, data: (d) {
      final rows = asMap(d['rows']).values.map(asMap).toList();
      final known = hasReading(rows, 'now'), knewThen = hasReading(rows, 'then');
      final now = countIn(rows, 'now', 0, 10.5), then = countIn(rows, 'then', 0, 10.5);
      final share = rows.isEmpty ? 0.0 : now / rows.length, was = rows.isEmpty ? 0.0 : then / rows.length;
      Widget bar(double f, Color col) => ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: Stack(children: [Container(height: 5, color: c.track), FractionallySizedBox(widthFactor: f.clamp(0, 1), child: Container(height: 5, color: col))]),
          );
      final sub = rows.isEmpty
          ? tr('No keywords tracked yet.')
          : !known
              ? tr('No Search Console impressions in these 7 days')
              : [
                  'Search Console',
                  if (knewThen) '${tr('was')} ${Fmt.n(then)}',
                  '${tr('of')} ${Fmt.n(rows.length)} ${tr('tracked')}',
                ].join(' · ');
      return _NumCard(
        label: label,
        value: known ? Fmt.n(now) : '—',
        change: known && knewThen ? pill(now - then, percent: false) : null,
        sub: sub,
        semantic: '$label: ${known ? Fmt.n(now) : '—'}. $sub',
        extra: !known ? null : Column(children: [bar(share, c.blue), if (knewThen) ...[const SizedBox(height: 3), bar(was, c.prev)]]),
        onTap: () => context.push('/keywords'),
      );
    });
  }
}

// ---- what Google Analytics says about its own numbers (ga4-words.js notes) ---------------------

class Ga4Notes extends ConsumerWidget {
  const Ga4Notes({super.key, required this.results});
  final Map<String, dynamic> results;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final leads = asMap(results['leads']), visits = asMap(results['visits']);
    if (leads['state'] == 'no_ga4') return const SizedBox.shrink();
    final limited = ref.watch(accessProvider).limited;
    final out = <(bool warn, String text)>[];
    final settings = tr(limited ? 'An admin picks which are leads in Settings → Sites.' : 'Pick which are leads in Settings → Sites.');
    for (final o in asList(results['other_hosts']).map(asMap)) {
      final hosts = asList(o['hosts']).map((h) => '${asMap(h)['host']}').join(', ');
      out.add((true, '${tr('This Google Analytics property also records {hosts}: check its data streams. Those visits are left out.').replaceAll('{hosts}', hosts)} (${o['host']})'));
    }
    final kind = leads['state'] == 'not_set_up' ? null : leads['kind'];
    if (kind == 'key_events') out.add((false, '${tr('Counting every Google Analytics key event, not only enquiries.')} $settings'));
    if (kind == 'mixed') {
      final hosts = asList(leads['key_event_hosts']).take(3).join(', ');
      out.add((false, '${tr('Sites without lead events picked count every key event')}${hosts.isEmpty ? '' : ' ($hosts)'}. $settings'));
    }
    const change = {
      'stopped': 'Google Analytics recorded no key event from {day}{host}.',
      'started': 'Google Analytics started counting about one key event per visit on {day}{host}.',
      'rose': 'Google Analytics started counting many more key events per visit on {day}{host}.',
      'fell': 'Google Analytics stopped counting a key event on most visits on {day}{host}.',
    };
    final changes = asList(leads['changes']).map(asMap).toList();
    final many = changes.map((x) => x['host']).toSet().length > 1;
    for (final x in changes.take(3)) {
      out.add((true, '${tr(change[x['kind']] ?? change['rose']!).replaceAll('{day}', Day.valid(asStr(x['day'])) ? Fmt.day(asStr(x['day'])!) : '${x['day']}').replaceAll('{host}', many && x['host'] != null ? ' (${x['host']})' : '')} ${tr('So no change is shown.')}'));
    }
    if (visits['note'] == 'little_before') out.add((false, tr('Too little data before to compare visits.')));
    final left = visits['change'] != null ? asList(visits['left_out']).map((x) => '${asMap(x)['host']}').toList() : <String>[];
    final kept = asInt(visits['compared']) ?? 0;
    if (left.isNotEmpty && visits['note'] != 'little_before' && kept > 0) {
      out.add((false, '${tr('Visits change on {n} of {m} sites: too little data before on').replaceAll('{n}', Fmt.n(kept)).replaceAll('{m}', Fmt.n(kept + left.length))} ${left.take(3).join(', ')}.'));
    }
    final unusual = asMap(visits['unusual']);
    if (unusual.isNotEmpty) {
      for (final run in [...asList(unusual['runs']), ...asList(unusual['runs_before'])].take(2).map(asMap)) {
        out.add((true, tr('Unusual days {a} – {b}: {n} visits, about {u} a day usually.')
            .replaceAll('{a}', dayShort(asStr(run['from']))).replaceAll('{b}', dayShort(asStr(run['to']))).replaceAll('{n}', Fmt.n(asNum(run['visits']))).replaceAll('{u}', Fmt.n(asNum(run['usual'])))));
      }
      final ch = asNum(unusual['change']);
      if (ch != null) out.add((false, tr('Visits change without those days: {c}.').replaceAll('{c}', '${ch > 0 ? '+' : ch < 0 ? '−' : ''}${Fmt.pct(ch.abs())}')));
    }
    if (out.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (final n in out)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: Icon(n.$1 ? LucideIcons.triangleAlert : LucideIcons.info, size: 14, color: n.$1 ? c.warn : c.blueText)),
              const SizedBox(width: 7),
              Expanded(child: Text(n.$2, style: TextStyle(fontSize: 12.5, color: c.text2))),
            ]),
          ),
      ]),
    );
  }
}

// ---- the main chart --------------------------------------------------------------------------------

class MainChart extends StatelessWidget {
  const MainChart({super.key, required this.results, required this.picked, required this.onPick, this.channels});
  final Map<String, dynamic> results;
  final String picked;
  final ValueChanged<String> onPick;
  final Req? channels;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final data = asMap(results[picked]);
    final pts = asList(data['points']).map(asMap).toList();
    final value = asNum(data['value']);
    final before = beforeOf(data);
    final change = picked == 'leads' && before != null && value != null ? changePct(value, before) : asNum(data['change']);
    var best = 0;
    for (var i = 0; i < pts.length; i++) {
      if ((asNum(pts[i]['now']) ?? 0) > (asNum(pts[best]['now']) ?? 0)) best = i;
    }
    final words = [
      if (before != null) '${tr('vs')} ${Fmt.n(before)}',
      if (pts.isNotEmpty) '${tr('best day')} ${Fmt.n(asNum(pts[best]['now']) ?? 0)} ${tr('on')} ${dayShort(asStr(pts[best]['day']))}',
    ].join(' · ');
    final choices = ['leads', 'visits', 'clicks'].where((k) => asList(asMap(results[k])['points']).any((p) => asMap(p)['now'] != null)).toList();
    final label = tr(metricLabel(picked, data));
    final hasWas = pts.any((p) => p['was'] != null);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead('$label ${tr('each day')}', action: tr('Open'), onAction: () => context.push(metricRoute[picked]!)),
        if (choices.length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(selectedBackgroundColor: c.ink, selectedForegroundColor: c.onInk, minimumSize: const Size(0, 40), visualDensity: VisualDensity.compact),
              segments: [for (final k in choices) ButtonSegment(value: k, label: Text(tr(metricLabel(k, asMap(results[k]))), maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, height: 1.15)))],
              selected: {picked},
              onSelectionChanged: (s) => onPick(s.first),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            Text(value == null ? '—' : Fmt.n(value), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.5, fontFeatures: _tab)),
            pill(change),
            Text(words, style: TextStyle(fontSize: 12.5, color: c.text2)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 10, 14, 4),
          child: LineArea(
            now: [for (final p in pts) asNum(p['now'])],
            was: hasWas ? [for (final p in pts) asNum(p['was'])] : null,
            labels: [for (final p in pts) '${p['day']}'],
            semantic: '$label ${tr('each day')}, ${dayShort(asStr(pts.first['day']))} – ${dayShort(asStr(pts.last['day']))}',
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: Wrap(spacing: 14, children: [
            _Key(color: c.blue, label: tr('This period')),
            if (hasWas) _Key(color: c.prev, label: tr('Period before'), dashed: true),
          ]),
        ),
        if (channels != null)
          SideLoaded(channels!, hideOnError: true, height: 0, data: (d) {
            final rows = mergedChannels(asList(d['channels']), 'leads').take(6).toList();
            if (rows.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Divider(color: c.line),
                const SizedBox(height: 8),
                Text(tr('Where they came from'), style: Theme.of(context).textTheme.titleSmall),
                BarRows(rows: [for (final r in rows) BarRow(tr(r.$1), r.$2.round())]),
              ]),
            );
          }),
      ]),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.color, required this.label, this.dashed = false});
  final Color color;
  final String label;
  final bool dashed;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        dashed
            ? Row(children: [for (var i = 0; i < 3; i++) Container(width: 3, height: 2, margin: const EdgeInsets.only(right: 2), color: color)])
            : Container(width: 14, height: 2.5, color: color),
        const SizedBox(width: 5),
        Text(label, style: TextStyle(fontSize: 12, color: C.of(context).text2)),
      ]);
}

// ---- visits by channel -------------------------------------------------------------------------------

class ChannelsCard extends StatelessWidget {
  const ChannelsCard({super.key, required this.req});
  final Req req;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Consumer(builder: (context, ref, _) {
      final v = ref.watch(apiGet(req));
      if (v.hasError && v.error is ApiError && ((v.error as ApiError).noAccess || (v.error as ApiError).status == 403)) return const SizedBox.shrink();
      return Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Visits by channel'), action: tr('Traffic'), onAction: () => context.push('/more/traffic?tab=channels')),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: SideLoaded(req, height: 120, data: (d) {
              final rows = mergedChannels(asList(d['channels']), 'sessions');
              final total = rows.fold<num>(0, (s, r) => s + r.$2);
              if (total == 0) return Text(tr('No data in this period'), style: TextStyle(color: c.muted));
              final top = rows.take(5).toList();
              final rest = rows.skip(5).fold<num>(0, (s, r) => s + r.$2);
              final list = [...top, if (rest > 0) ('Other', rest)];
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(Fmt.n(total), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, fontFeatures: _tab)),
                  const SizedBox(width: 6),
                  Text(tr('visits'), style: TextStyle(color: c.text2)),
                ]),
                const SizedBox(height: 4),
                BarRows(rows: [
                  for (final r in list)
                    BarRow(tr(r.$1), r.$2, trailing: SizedBox(width: 40, child: Text(Fmt.pct(r.$2 * 100 / total), textAlign: TextAlign.right, style: TextStyle(fontSize: 12, color: c.muted, fontFeatures: _tab)))),
                ]),
              ]);
            }),
          ),
        ]),
      );
    });
  }
}

// ---- keyword positions -------------------------------------------------------------------------------

const _buckets = [('Top 3', 0.0, 3.5), ('4 – 10', 3.5, 10.5), ('11 – 20', 10.5, 20.5), ('Lower', 20.5, double.infinity)];

class PositionsCard extends StatelessWidget {
  const PositionsCard({super.key, required this.req, required this.then});
  final Req req;
  final String then;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Consumer(builder: (context, ref, _) {
      final v = ref.watch(apiGet(req));
      if (v.hasError && v.error is ApiError && ((v.error as ApiError).noAccess || (v.error as ApiError).status == 403)) return const SizedBox.shrink();
      return Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PanelHead(tr('Keyword positions'), action: tr('Keywords'), onAction: () => context.push('/keywords')),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            child: SideLoaded(req, height: 140, data: (d) {
              final rows = asMap(d['rows']).values.map(asMap).toList();
              if (rows.isEmpty) return Text(tr('No keywords tracked yet.'), style: TextStyle(color: c.muted));
              // Tracked keywords but no Search Console reading in either window: say so, never an empty chart.
              final knewThen = hasReading(rows, 'then');
              if (!hasReading(rows, 'now') && !knewThen) {
                return Text('${tr('No Search Console impressions in these 7 days')} · ${Fmt.n(rows.length)} ${tr('tracked')}', style: TextStyle(color: c.muted));
              }
              final groups = [for (final b in _buckets) (tr(b.$1), countIn(rows, 'now', b.$2, b.$3), countIn(rows, 'then', b.$2, b.$3))];
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Semantics(
                  label: groups.map((g) => '${g.$1}: ${Fmt.n(g.$2)}${knewThen ? ', ${tr('was')} ${Fmt.n(g.$3)}' : ''}').join('. '),
                  child: ExcludeSemantics(child: PairedBars(groups: groups, height: 140)),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 14, runSpacing: 4, children: [
                  _Key(color: c.blue, label: tr('Now')),
                  // The day before has no Search Console reading: a blank, not bars of 0.
                  if (knewThen) _Key(color: c.prev, label: dayShort(then)) else Text('${dayShort(then)}: —', style: TextStyle(fontSize: 12, color: c.muted)),
                  Text('Search Console · ${Fmt.n(rows.length)} ${tr('tracked')}', style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
              ]);
            }),
          ),
        ]),
      );
    });
  }
}
