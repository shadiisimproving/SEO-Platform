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
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../common/note_sheet.dart';
import '../common/task_sheet.dart';
import 'ai_common.dart';
import 'ai_data.dart';
import 'ai_search_screen.dart' show actionTask;

/// The tabs of AI search's card (ai-search-view.js): Assistants, Page types, Landing pages, Cited pages, Questions to win,
/// Google AI report. Wide tables become rows; a row opens its own page.

Widget _connectGa(BuildContext context, String words) =>
    Empty(tr(words), icon: LucideIcons.chartColumn, action: tr('Connect'), onAction: () => context.push('/settings/connection/google'));

Widget _waiting() => Empty('${tr('Connected. Waiting for data')}.', detail: tr('Arrives after the next run. Refresh data starts one now.'), icon: LucideIcons.hourglass);

String _path(Object? url) {
  final u = Uri.tryParse('$url');
  if (u == null || !u.hasScheme) return '$url';
  return u.path.isEmpty ? '/' : '${u.path}${u.hasQuery ? '?${u.query}' : ''}';
}

void _openPage(BuildContext context, Map<String, Object?> r) =>
    context.push(Uri(path: '/ai/page', queryParameters: {'path': '${r['path']}', if (r['host'] != null) 'host': '${r['host']}'}).toString());

/// Five or more rows of 1 fold into one line (foldRows).
class _Folded extends StatefulWidget {
  const _Folded({required this.rows, required this.test, required this.word, required this.allWord, required this.row, required this.empty});
  final List<Map<String, Object?>> rows;
  final bool Function(Map<String, Object?>) test;
  final String word, allWord, empty;
  final Widget Function(BuildContext, Map<String, Object?>) row;
  @override
  State<_Folded> createState() => _FoldedState();
}

class _FoldedState extends State<_Folded> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ones = widget.rows.where(widget.test).length;
    final fold = ones >= 5;
    final shown = !fold || open ? widget.rows : widget.rows.where((r) => !widget.test(r)).toList();
    if (widget.rows.isEmpty) return Empty(tr(widget.empty), icon: LucideIcons.inbox);
    final line = fold
        ? Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 6, 8),
            child: Row(children: [
              Expanded(child: Text(open ? '' : trf(ones == widget.rows.length ? widget.allWord : widget.word, {'n': Fmt.n(ones)}), style: TextStyle(color: c.text2, fontSize: 13))),
              TextButton(onPressed: () => setState(() => open = !open), child: Text(tr(open ? 'Hide' : 'Show'))),
            ]),
          )
        : const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (shown.isNotEmpty) GrowingList<Map<String, Object?>>(items: shown, row: (ctx, r, _) => widget.row(ctx, r)),
      line,
    ]);
  }
}

// ---- Assistants ---------------------------------------------------------------------------------------------------------

class AssistantsTab extends StatelessWidget {
  const AssistantsTab({super.key, required this.d});
  final Map<String, Object?> d;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ga4 = stateOf(d, 'ga4');
    if (notOn.contains(ga4['state'])) return _connectGa(context, 'Connect Google Analytics to see which assistants send visits.');
    if (notReady(ga4)) return _waiting();
    final rows = d['sources'].list.map((e) => e.map).toList();
    if (rows.isEmpty) {
      return Empty(tr('No AI visits in this period: a real zero.'), detail: tr('Google Analytics has data, and none of it came from the assistants on the AI list.'), icon: LucideIcons.inbox);
    }
    final ke = d['key_events_set_up'] == true;
    final min = d['limits'].map['lead_rate_min_visits'].number ?? 30;
    // The donut: colour follows the assistant, not its rank; past five the rest fold into Other.
    final slots = [c.blue, c.sky, c.soft, c.ink, c.muted];
    final live = rows.where((r) => (r['sessions'].number ?? 0) > 0).toList();
    final top = live.take(5).toList(), rest = live.skip(5).toList();
    final taken = {for (final r in top) if (knownSlot[r['source']] != null) knownSlot[r['source']]!};
    final free = [for (var i = 0; i < 5; i++) if (!taken.contains(i)) i];
    final parts = <(String, num, Color)>[
      for (final r in top) ('${r['source']}', r['sessions'].number ?? 0, slots[knownSlot[r['source']] ?? free.removeAt(0)]),
      if (rest.isNotEmpty) (trf('Other ({n})', {'n': rest.length}), rest.fold<num>(0, (n, r) => n + (r['sessions'].number ?? 0)), c.prev),
    ];
    final total = live.fold<num>(0, (n, r) => n + (r['sessions'].number ?? 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (parts.length >= 2)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 14),
          child: Semantics(
            label: '${tr('Visits per assistant')}: ${parts.map((p) => '${p.$1} ${Fmt.pct(p.$2 * 100 / (total == 0 ? 1 : total))}').join(', ')}',
            child: ExcludeSemantics(child: Donut(parts: parts, center: Fmt.n(total))),
          ),
        ),
      GrowingList<Map<String, Object?>>(
        items: rows,
        row: (ctx, r, _) {
          final isNew = r['before'].number == 0 && (r['sessions'].number ?? 0) > 0;
          return RowTile(
            leading: DomainLogo('${r['source']}', size: 22),
            title: Text('${r['source']}', textDirection: TextDirection.ltr),
            sub: Facts([
              if (r['engaged'].number != null) Text('${tr('Engaged')} ${pctOf(r['engaged'].number)}${r['engaged_partial'] == true ? '*' : ''}'),
              if (r['engaged_change'].number != null) DeltaPill(r['engaged_change'].number, points: true),
              if (ke) Text('${tr(leadWord('Leads', d))} ${Fmt.n(r['leads'].number)}'),
              if (ke) Text('${tr(leadWord('Lead rate', d))} ${r['rate'].number == null ? '—' : pctOf(r['rate'].number)}'),
            ]),
            trailing: BigNumber(Fmt.n(r['sessions'].number), change: isNew ? const DeltaPill(null, isNew: true) : DeltaPill(r['change'].number)),
            onTap: () => ctx.push(Uri(path: '/ai/assistant', queryParameters: {'source': '${r['source']}'}).toString()),
          );
        },
      ),
      NoteLine(tr('Engaged: visits that stayed 10 seconds or more, saw two pages or sent a lead, as Google Analytics counts them.')),
      if (ke && rows.any((r) => r['rate'] == null)) NoteLine(trf('Lead rate shows from {n} AI visits.', {'n': Fmt.n(min)})),
      Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6, bottom: 6), child: TextButton(onPressed: () => context.go('/more/traffic'), child: Text('${tr('Compare with your other channels')} →')))),
    ]);
  }
}

// ---- Page types ---------------------------------------------------------------------------------------------------------

class TypesTab extends StatelessWidget {
  const TypesTab({super.key, required this.d, required this.onType});
  final Map<String, Object?> d;
  final ValueChanged<String> onType;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final ga4 = stateOf(d, 'ga4');
    if (notOn.contains(ga4['state'])) return _connectGa(context, 'Connect Google Analytics to see AI landing pages.');
    final rows = d['page_types'].list.map((e) => e.map).toList();
    final ke = d['key_events_set_up'] == true;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      NoteLine(tr('Page types as on Conversions: your rules in Settings, else each page\'s first folder.')),
      if (!ke) NoteLine(tr("Leads aren't tracked: mark your forms as key events in GA4."), tone: Tone.warn),
      if (rows.isEmpty) Empty(tr('No AI landing pages in this period.'), icon: LucideIcons.inbox),
      if (rows.isNotEmpty)
        GrowingList<Map<String, Object?>>(
          items: rows,
          row: (ctx, r, _) {
            final by = r['by'].list.map((e) => e.map).toList();
            return RowTile(
              title: Text(tr('${r['type']}')),
              sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([plural(r['pages'].number, '{n} page', '{n} pages'), '${tr('Share')} ${pctOf(r['share'].number ?? 0)}', if (ke) '${tr(leadWord('Leads', d))} ${Fmt.n(r['leads'].number)}', if (ke) '${tr(leadWord('Lead rate', d))} ${r['rate'].number == null ? '—' : pctOf(r['rate'].number)}'].join(' · ')),
                if (by.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 8, runSpacing: 4, children: [
                      for (final b in by.take(3))
                        Row(mainAxisSize: MainAxisSize.min, children: [DomainLogo('${b['source']}', size: 14), const SizedBox(width: 4), Text('${b['source']} ', style: TextStyle(fontSize: 12, color: c.text2)), Text(Fmt.n(b['sessions'].number), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700))]),
                      if (by.length > 3) Text('+${by.length - 3}', style: TextStyle(fontSize: 12, color: c.muted)),
                    ]),
                  ),
              ]),
              trailing: BigNumber(Fmt.n(r['sessions'].number)),
              onTap: () => onType('${r['type']}'),
            );
          },
        ),
    ]);
  }
}

// ---- Landing pages ------------------------------------------------------------------------------------------------------

class PagesTab extends ConsumerWidget {
  const PagesTab({super.key, required this.d, this.type, required this.onClear});
  final Map<String, Object?> d;
  final String? type;
  final VoidCallback onClear;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final ga4 = stateOf(d, 'ga4');
    if (notOn.contains(ga4['state'])) return _connectGa(context, 'Connect Google Analytics to see AI landing pages.');
    if (notReady(ga4)) return _waiting();
    final min = d['limits'].map['cta_min_visits'].number ?? 10;
    final all = d['pages'].list.map((e) => e.map).toList();
    final t = type != null && d['page_types'].list.any((x) => x.map['type'] == type) ? type : null;
    final list = t == null ? all : all.where((p) => p['type'] == t).toList();
    final ke = d['key_events_set_up'] == true;
    final none = all.where((p) => (p['leads'].number ?? 0) == 0).length;
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (t != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
          child: Row(children: [
            InputChip(label: Text(trf('Page type: {t}', {'t': tr(t)})), onDeleted: onClear, deleteButtonTooltipMessage: tr('Show all page types')),
            const SizedBox(width: 8),
            Text(trf('{n} of {m} pages', {'n': list.length, 'm': all.length}), style: TextStyle(color: c.muted, fontSize: 12.5)),
          ]),
        ),
      if (all.isNotEmpty && ke) NoteLine(trf('{n} of {m} pages: AI visits, no lead. Task button from {min} visits.', {'n': none, 'm': all.length, 'min': Fmt.n(min)})),
      if (all.isNotEmpty && !ke) NoteLine(tr("Leads aren't tracked: mark your forms as key events in GA4."), tone: Tone.warn),
      if (d['google_clicks_known'] == true)
        NoteLine(tr('Google clicks: Search Console, same days, for the same page.'))
      else
        NoteLine(tr("Connect Search Console to see each page's Google clicks beside its AI visits."), tone: Tone.warn),
      _Folded(
        rows: list,
        test: (r) => r['sessions'].number == 1,
        word: '{n} pages with one AI visit each',
        allWord: '{n} pages got one AI visit each; none stands out yet.',
        empty: 'No AI landing pages in this period.',
        row: (ctx, r) {
          final task = ke && (r['leads'].number ?? 0) == 0 && (r['sessions'].number ?? 0) >= min && canTask;
          return RowTile(
            title: Text('${r['path']}', textDirection: TextDirection.ltr),
            sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([
                if (t == null && r['type'] != null) tr('${r['type']}'),
                if (ref.read(siteProvider) == null && r['host'] != null) '${r['host']}',
                '${tr('Google clicks')} ${r['google'].number == null ? '—' : Fmt.n(r['google'].number)}',
                if (ke) '${tr(leadWord('Leads', d))} ${Fmt.n(r['leads'].number)}',
              ].join(' · ')),
            ]),
            trailing: BigNumber(Fmt.n(r['sessions'].number)),
            below: task
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => actionTask(ctx, ref, {'kind': 'cta', 'host': r['host'], 'path': r['path'], 'visits': r['sessions'], 'key': 'ai|cta|${r['host']}|${r['path']}'}),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: Text(tr('Task')),
                    ),
                  )
                : null,
            onTap: () => _openPage(ctx, r),
          );
        },
      ),
    ]);
  }
}

// ---- Cited pages --------------------------------------------------------------------------------------------------------

class CitedTab extends StatelessWidget {
  const CitedTab({super.key, required this.d});
  final Map<String, Object?> d;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final cp = d['copilot'].map;
    final sites = cp['sites'].list.map((e) => e.map).toList();
    if (sites.isEmpty) {
      return Empty(tr('See which pages Copilot cites: in Clarity, AI visibility → Export, then upload it.'), icon: LucideIcons.fileText, action: tr('Upload a Clarity AI download'), onAction: () => context.push('/settings/connection/clarity'));
    }
    final rows = [for (final s in sites) for (final p in s['pages'].list) {...p.map, 'host': s['host']}];
    final min = d['limits'].map['click_min_citations'].number ?? 5;
    bool noVisit(Map<String, Object?> r) => r['visits'].number == 0 && (r['bing_visits'].number ?? 0) == 0 && (r['citations'].number ?? 0) >= min;
    final flagged = rows.where(noVisit).length;
    final one = sites.length == 1 ? sites.first : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (one != null) NoteLine(trf('Visits: Google Analytics, from Copilot, and from Bing search apart, {a} – {b}.', {'a': shortDayOf(one['period_start']), 'b': dayOf(one['period_end'])})),
      if (flagged > 0) NoteLine(flagged == 1 ? tr('1 page cited, no visit') : trf('{n} pages cited, no visit', {'n': flagged}), tone: Tone.warn),
      _Folded(
        rows: rows,
        test: (r) => r['citations'].number == 1,
        word: '{n} pages cited once each',
        allWord: 'Copilot cited {n} pages once each; none stands out yet.',
        empty: 'No cited pages in this download.',
        row: (ctx, r) => RowTile(
          title: Row(children: [
            Flexible(child: Text(_path(r['url'] ?? r['path']), textDirection: TextDirection.ltr)),
            if (noVisit(r)) Padding(padding: const EdgeInsets.only(left: 6), child: Semantics(label: tr('Cited, no visit'), child: Icon(LucideIcons.triangleAlert, size: 15, color: c.warn))),
          ]),
          sub: Text([
            '${tr('Copilot visits')} ${r['visits'].number == null ? '—' : Fmt.n(r['visits'].number)}',
            '${tr('Bing search visits')} ${r['bing_visits'].number == null ? '—' : Fmt.n(r['bing_visits'].number)}',
          ].join(' · ')),
          trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [BigNumber(Fmt.n(r['citations'].number)), Text(tr('Citations'), style: TextStyle(fontSize: 11.5, color: c.muted))]),
          onTap: () => _openPage(ctx, {'path': _path(r['url'] ?? r['path']), 'host': r['host']}),
        ),
      ),
    ]);
  }
}

// ---- Questions to win ---------------------------------------------------------------------------------------------------

class QuestionsTab extends ConsumerWidget {
  const QuestionsTab({super.key, required this.d});
  final Map<String, Object?> d;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final cp = d['copilot'].map;
    final sites = cp['sites'].list.map((e) => e.map).toList();
    if (sites.isEmpty) {
      return Empty(tr("See the Copilot questions others win: upload Clarity's AI download."), icon: LucideIcons.messageCircleQuestion, action: tr('Upload a Clarity AI download'), onAction: () => context.push('/settings/connection/clarity'));
    }
    final withQ = sites.where((s) => s['queries'] != null && s['queries'].list.isNotEmpty).toList();
    if (withQ.isEmpty) {
      return Empty(tr("No questions in this download. Include them in Clarity's export, then upload again."), action: tr('Upload a Clarity AI download'), onAction: () => context.push('/settings/connection/clarity'));
    }
    final below = d['limits'].map['faq_share_below'].number ?? 20;
    final rows = [for (final s in withQ) for (final q in s['queries'].list) {...q.map, 'host': s['host']}]
      ..sort((a, b) {
        final x = (a['share'].number ?? 100).compareTo(b['share'].number ?? 100);
        return x != 0 ? x : (b['citations'].number ?? 0).compareTo(a['citations'].number ?? 0);
      });
    final low = rows.where((r) => r['share'].number != null && r['share'].number! < below).length;
    final canTask = ref.watch(accessProvider).canEdit('tasks');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: NoteLine(trf("{n} of {m} questions give you under {s} of Copilot's answers.", {'n': low, 'm': rows.length, 's': shareOf(below)}))),
        InfoButton(const ['Best page: the page Google already shows for that search.']),
      ]),
      GrowingList<Map<String, Object?>>(
        items: rows,
        row: (ctx, r, _) {
          final weak = r['share'].number != null && r['share'].number! < below;
          final page = r['page'].map;
          return RowTile(
            title: Text('${r['query']}'),
            sub: Text(page.isEmpty
                ? '${tr('Best page')}: ${tr('No page yet')}'
                : '${tr('Best page')}: ${page['path']}${page['match'] == 'close' ? ' · ${trf('via “{q}”', {'q': page['query']})}' : ''}'),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(shareOf(r['share'].number), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: weak ? c.warn : c.text)),
              Text(tr('Share'), style: TextStyle(fontSize: 11.5, color: c.muted)),
            ]),
            below: weak && canTask
                ? Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => actionTask(ctx, ref, {'kind': 'faq', 'host': r['host'], 'query': r['query'], 'share': r['share'], 'citations': r['citations'], 'page': r['page'], 'key': 'ai|faq|${r['host']}|${'${r['query']}'.toLowerCase()}'}),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: Text(tr('Task')),
                    ),
                  )
                : null,
            onTap: page.isEmpty ? null : () => _openPage(ctx, {'path': page['path'], 'host': r['host']}),
          );
        },
      ),
    ]);
  }
}

// ---- Google AI report ---------------------------------------------------------------------------------------------------

class ReportTab extends ConsumerStatefulWidget {
  const ReportTab({super.key, required this.data});
  final Map<String, Object?> data;
  @override
  ConsumerState<ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends ConsumerState<ReportTab> {
  String q = '';
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = widget.data['sites'].list.map((e) => e.map).toList();
    if (sites.isEmpty) return const SizedBox.shrink();
    String span(Map<String, Object?> s) => '${shortDayOf(s['period_start'])} – ${dayOf(s['period_end'])}';
    final from = NoteLine(tr('from Search Console, uploaded'));
    if (sites.length > 1 || ref.watch(siteProvider) == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        from,
        GrowingList<Map<String, Object?>>(
          items: sites,
          row: (ctx, s, _) => RowTile(
            title: Text('${s['host']}', textDirection: TextDirection.ltr),
            sub: Text('${span(s)} · ${plural(s['pages_count'].number, '{n} page', '{n} pages')}'),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [BigNumber(Fmt.n(s['impressions'].number)), Text(tr('Impressions'), style: TextStyle(fontSize: 11.5, color: c.muted))]),
          ),
        ),
        NoteLine(tr('Pick a site to see its pages.')),
      ]);
    }
    final r = sites.first;
    final b = r['before'].map['impressions'].number;
    final change = b != null && b > 0 ? (((r['impressions'].number ?? 0) - b) / b * 100).round() : null;
    final period = '${span(r)}${r['period_known'] == false ? ' (${tr('about: the file had no dates')})' : ''}';
    final countries = r['countries'].list.take(3).map((x) => '${x.map['key']} ${Fmt.n(x.map['impressions'].number)}').join(' · ');
    final all = r['pages'].list.map((e) => e.map).toList();
    final found = q.isEmpty ? all : all.where((p) => '${p['key']}'.toLowerCase().contains(q.toLowerCase())).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      from,
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
        child: Text(
          '${trf('Your pages were shown {n} times, {p}.', {'n': Fmt.n(r['impressions'].number), 'p': period})}${change == null ? '' : ' ${trf(change >= 0 ? 'Up {p}% on the upload before.' : 'Down {p}% on the upload before.', {'p': change.abs()})}'}',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
      ),
      if (countries.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(trf('Most from: {list}', {'list': countries}), style: TextStyle(color: c.text2, fontSize: 12.5))),
      if (all.length > 10) Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: SearchField(hint: tr('Search pages'), onChanged: (v) => setState(() => q = v))),
      if (found.isEmpty && all.isNotEmpty) Empty(tr('No page matches.')),
      GrowingList<Map<String, Object?>>(
        items: found,
        row: (ctx, p, _) => RowTile(
          title: Text(_path(p['key']), textDirection: TextDirection.ltr),
          trailing: Text(Fmt.n(p['impressions'].number), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, fontFeatures: [FontFeature.tabularFigures()])),
          onTap: () => openLink('${p['key']}'),
        ),
      ),
    ]);
  }
}

// ---- an assistant's own page ----------------------------------------------------------------------------------------------

class AssistantPage extends ConsumerWidget {
  const AssistantPage({super.key, required this.source});
  final String source;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final req = Req('metrics/assistant', {'source': source, ...ref.watch(periodProvider).days(ref.watch(lastDayProvider)), ...siteQ(ref)});
    final host = ref.watch(siteHostProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Assistant'))),
      body: RefreshIndicator(
        onRefresh: () => reload(ref, req),
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: HostMark(source, size: 24, bold: true)),
          Loaded(req, data: (raw) {
            final d = raw.map;
            final t = d['totals'].map, b = d['before'].map;
            num? ch(num? now, num? was) => now == null || was == null || was == 0 ? null : (now - was) / was * 100;
            final weeks = d['weekly'].list.map((e) => e.map).toList();
            final pages = d['pages'];
            final rateNeeds = t['rate'] == null && t['rate_needs'].number != null && (t['sessions'].number ?? 0) < t['rate_needs'].number!;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TileGrid([
                KpiTile(label: tr('AI visits'), value: Fmt.n(t['sessions'].number), change: DeltaPill(ch(t['sessions'].number, b['sessions'].number))),
                KpiTile(label: tr(leadWord('Leads', d)), value: Fmt.n(t['leads'].number), change: b['leads'].number == null || t['leads'].number == null ? null : Change(t['leads'].number! - b['leads'].number!)),
                KpiTile(label: tr(leadWord('Lead rate', d)), value: t['rate'].number == null ? '—' : pctOf(t['rate'].number), sub: rateNeeds ? Text(trf('Needs {n} visits', {'n': Fmt.n(t['rate_needs'].number)})) : null),
                KpiTile(label: tr('Share of AI visits'), value: t['share'].number == null ? '—' : pctOf(t['share'].number)),
              ]),
              if (weeks.length > 1)
                Panel(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(tr('AI visits per week'), style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 8),
                    Columns(values: [for (final w in weeks) w['sessions'].number ?? 0], labels: [for (final w in weeks) shortDayOf(w['end'])]),
                  ]),
                ),
              SubHead(tr('Landing pages')),
              if (pages == null)
                NoteLine(tr("Google Analytics didn't name this assistant, so not where it landed either."))
              else if (pages.list.isEmpty)
                Empty(tr('No landing pages in this period.'))
              else
                GrowingList<Map<String, Object?>>(
                  items: pages.list.map((e) => e.map).toList(),
                  row: (ctx, r, _) => RowTile(
                    title: Text('${r['path']}', textDirection: TextDirection.ltr),
                    sub: Text('${tr(leadWord('Leads', d))} ${Fmt.n(r['leads'].number)}'),
                    trailing: BigNumber(Fmt.n(r['sessions'].number)),
                    onTap: () => _openPage(ctx, r),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  if (ref.watch(accessProvider).canEdit('tasks'))
                    OutlinedButton.icon(
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: Text(tr('Task')),
                      onPressed: () => showNewTask(context, ref,
                          title: '${tr('Look into an assistant')}: $source',
                          about: TaskAbout(main: 'general', source: {'type': 'other', 'label': source, 'host': host, 'facts': ['${tr('Visits')}: ${Fmt.n(t['sessions'].number)}'], 'link': '#ai', 'key': 'assistant|${host ?? ''}|$source'})),
                    ),
                  if (ref.watch(accessProvider).canEdit('notes'))
                    OutlinedButton.icon(
                      icon: const Icon(LucideIcons.notebookPen, size: 15),
                      label: Text(tr('Add a note')),
                      onPressed: () => showAddNote(context, ref, NoteAbout('domain', label: source, domain: source, siteId: ref.read(siteProvider))),
                    ),
                ]),
              ),
              Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 0), child: Text(tr('Some AI visits show as Direct or Organic Search.'), style: TextStyle(color: c.muted, fontSize: 12.5))),
            ]);
          }),
        ]),
      ),
    );
  }
}

// ---- a landing page's own page ------------------------------------------------------------------------------------------

class AiLandingPage extends ConsumerWidget {
  const AiLandingPage({super.key, required this.path, this.host});
  final String path;
  final String? host;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final req = Req('metrics/page', {'path': path, 'host': host, ...ref.watch(periodProvider).days(ref.watch(lastDayProvider)), ...siteQ(ref)});
    final access = ref.watch(accessProvider);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Page'))),
      body: RefreshIndicator(
        onRefresh: () => reload(ref, req),
        child: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(path, textDirection: TextDirection.ltr, style: Theme.of(context).textTheme.headlineSmall)),
          Loaded(req, data: (raw) {
            final d = raw.map;
            final t = d['totals'].map, b = d['before'].map;
            final url = '${d['url'] ?? 'https://${d['host'] ?? host ?? ''}$path'}';
            num? ch(num? now, num? was) => now == null || was == null || was == 0 ? null : (now - was) / was * 100;
            final ai = d['ai_sources'].list.map((e) => e.map).toList();
            final qs = d['queries'].list.map((e) => e.map).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (d['category'] != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(tr('${d['category']}'), style: TextStyle(color: c.text2))),
              TileGrid([
                KpiTile(label: tr('AI visits'), value: Fmt.n(t['ai'].number), change: DeltaPill(ch(t['ai'].number, b['ai'].number))),
                KpiTile(label: tr('Visits'), value: Fmt.n(t['sessions'].number), change: DeltaPill(ch(t['sessions'].number, b['sessions'].number))),
                KpiTile(label: tr(leadWord('Leads', d)), value: Fmt.n(t['leads'].number), change: t['leads'].number == null || b['leads'].number == null ? null : Change(t['leads'].number! - b['leads'].number!)),
                KpiTile(label: tr('Google clicks'), value: Fmt.n(t['clicks'].number), change: DeltaPill(ch(t['clicks'].number, b['clicks'].number))),
              ]),
              SubHead(tr('Where AI visits come from')),
              if (ai.isEmpty)
                Empty(tr('No AI visits in this period.'))
              else
                GrowingList<Map<String, Object?>>(
                  items: ai,
                  row: (ctx, r, _) => RowTile(
                    leading: DomainLogo('${r['source']}', size: 20),
                    title: Text('${r['source']}'),
                    trailing: BigNumber(Fmt.n(r['sessions'].number), change: DeltaPill(r['change'].number)),
                    onTap: () => ctx.push(Uri(path: '/ai/assistant', queryParameters: {'source': '${r['source']}'}).toString()),
                  ),
                ),
              SubHead(tr('Searches that bring it')),
              if (qs.isEmpty)
                Empty(tr('No searches in this period.'))
              else
                GrowingList<Map<String, Object?>>(
                  items: qs,
                  row: (ctx, r, _) => RowTile(
                    title: Text('${r['query']}'),
                    sub: Text('${tr('Impressions')} ${Fmt.n(r['impressions'].number)} · ${tr('Position')} ${Fmt.pos(r['position'].number)}'),
                    trailing: BigNumber(Fmt.n(r['clicks'].number)),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  OutlinedButton.icon(onPressed: () => openLink(url), icon: const Icon(LucideIcons.externalLink, size: 15), label: Text(tr('Open the page'))),
                  if (access.canEdit('tasks'))
                    OutlinedButton.icon(
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: Text(tr('Task')),
                      onPressed: () => showNewTask(context, ref,
                          title: '${tr('Look into a page')}: $path',
                          siteId: siteIdOfHost(ref, d['host']) ?? ref.read(siteProvider),
                          about: TaskAbout(pages: [url], main: 'page', source: {'type': 'other', 'label': path, 'host': d['host'], 'facts': ['${tr('Visits')}: ${Fmt.n(t['sessions'].number)}'], 'link': '#ai', 'key': 'page|${d['host']}|$path'})),
                    ),
                  if (access.canEdit('notes'))
                    OutlinedButton.icon(
                      icon: const Icon(LucideIcons.notebookPen, size: 15),
                      label: Text(tr('Add a note')),
                      onPressed: () => showAddNote(context, ref, NoteAbout('page', label: path, pageUrl: url, siteId: siteIdOfHost(ref, d['host']) ?? ref.read(siteProvider))),
                    ),
                ]),
              ),
            ]);
          }),
        ]),
      ),
    );
  }
}

// ---- the AI list ("Edit the AI list") ------------------------------------------------------------------------------------

class AiListPage extends ConsumerStatefulWidget {
  const AiListPage({super.key});
  @override
  ConsumerState<AiListPage> createState() => _AiListPageState();
}

class _AiListPageState extends ConsumerState<AiListPage> {
  final field = TextEditingController();
  bool busy = false;
  String error = '';

  Future<void> change(Future<void> Function() call) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await call();
      forgetAll(ref);
      if (mounted) toast(context, tr('AI list saved. Numbers recounted.'));
    } on ApiError catch (e) {
      error = tr(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final req = aiReq(ref);
    final site = ref.watch(siteProvider);
    final canEdit = ref.watch(accessProvider).canEdit('ai');
    return Scaffold(
      appBar: AppBar(title: Text(tr('The AI list'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Loaded(req, data: (raw) {
          final d = raw.map;
          final rules = d['ai_rules'].list.map((e) => e.map).toList();
          final domains = d['domains'].list.map((e) => '$e').toList();
          // The server's ai_rules carry no kind (2026-12-01), so a rule is an added site when its pattern is on the list,
          // and a removed one when it isn't (the web's kind test never finds the removed ones).
          bool listed(Map<String, Object?> r) => r['kind'] == 'ai_domain' || (r['kind'] == null && domains.map((x) => x.toLowerCase()).contains('${r['pattern']}'.toLowerCase()));
          final added = {for (final r in rules.where(listed)) '${r['pattern']}'.toLowerCase(): r};
          final off = rules.where((r) => r['kind'] == 'ai_domain_off' || !listed(r)).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              container: true,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(trf('{n} on the list', {'n': domains.length}), style: TextStyle(color: c.muted)),
                const SizedBox(height: 6),
                Text(tr('Visits from these count as AI, whatever their Google Analytics channel. Changes apply to past days too.'), style: TextStyle(color: c.text2, height: 1.4)),
              ]),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final name in domains)
                Container(
                  padding: const EdgeInsets.only(left: 10),
                  decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.line2)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    DomainLogo(name, size: 16, them: false),
                    const SizedBox(width: 6),
                    Text(name, textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                    if (canEdit)
                      IconButton(
                        tooltip: trf('Take {d} off the list', {'d': name}),
                        icon: const Icon(LucideIcons.x, size: 16),
                        onPressed: busy
                            ? null
                            : () {
                                final rule = added[name.toLowerCase()];
                                change(() async {
                                  if (rule != null) {
                                    await Api.instance.delete('rules/${rule['id']}');
                                  } else {
                                    await Api.instance.post('rules', {'kind': 'ai_domain_off', 'pattern': name, 'site_id': site});
                                  }
                                });
                              },
                      )
                    else
                      const SizedBox(width: 10, height: 36),
                  ]),
                ),
            ]),
            if (off.isNotEmpty) ...[
              Padding(padding: const EdgeInsets.only(top: 16, bottom: 4), child: Text('${tr('Removed')}:', style: TextStyle(color: c.muted))),
              for (final r in off)
                Row(children: [
                  Expanded(child: Text('${r['pattern']}', textDirection: TextDirection.ltr)),
                  if (canEdit) TextButton(onPressed: busy ? null : () => change(() => Api.instance.delete('rules/${r['id']}')), child: Text(tr('Put back'))),
                ]),
            ],
            if (canEdit) ...[
              const SizedBox(height: 18),
              Row(children: [
                Expanded(
                  child: TextField(
                    controller: field,
                    autocorrect: false,
                    keyboardType: TextInputType.url,
                    decoration: InputDecoration(hintText: 'assistant.example', labelText: tr('Add a site to this list')),
                    onSubmitted: (_) => _add(site),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: busy ? null : () => _add(site), child: Text(tr('Add'))),
              ]),
            ],
            if (error.isNotEmpty) NoteLine(error, tone: Tone.crit, padding: const EdgeInsets.only(top: 8)),
          ]);
        }),
      ]),
    );
  }

  void _add(int? site) {
    final v = field.text.trim();
    if (v.isEmpty) return;
    change(() async {
      await Api.instance.post('rules', {'kind': 'ai_domain', 'pattern': v, 'site_id': site});
      field.clear();
    });
  }
}
