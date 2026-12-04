import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/charts.dart';
import '../../../widgets/common.dart';
import '../comp_common.dart';
import 'd_common.dart';

/// Activity: how fast they publish and edit, them against you, and how old their site is
/// (design/mockups/comp-profile-tabs.js activityTab, editsCard, monthChart, historyBlock). Facts only; unknown is —, never 0.
class ActivityTab extends ConsumerWidget {
  const ActivityTab(this.comp, {super.key});
  final CompRef comp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () => reload(ref, insightsReq(comp)),
      child: ProfileAndInsights(comp, builder: (p, ins) {
        final theirHost = p.o('host').str ?? '';
        final myHost = myHostOf(p);
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            _Publish(ins: ins, myHost: myHost, theirHost: theirHost),
            _Edits(ins: ins, myHost: myHost, theirHost: theirHost),
            _History(ins: ins),
          ],
        );
      }),
    );
  }
}

String _fig(Object? v) => known(v) ? Fmt.n(v.number) : '—';
String _share(Object? v) => known(v) && v.number != null ? '${(v.number! * 100).round()}%' : '—';

/// "How fast they publish": the figures, then new pages per month as columns.
class _Publish extends StatelessWidget {
  const _Publish({required this.ins, required this.myHost, required this.theirHost});
  final Map<String, dynamic> ins;
  final String myHost, theirHost;
  @override
  Widget build(BuildContext context) {
    final r = ins.o('rhythm').map;
    final showMine = mineRead(ins);
    final months = r.o('months').list.map((m) => m.map).toList();
    final total = months.fold<num>(0, (n, m) => n + (m.o('theirs').number ?? 0));
    final myTotal = months.fold<num>(0, (n, m) => n + (m.o('mine').number ?? 0));
    final busy = months.where((m) => (m.o('theirs').number ?? 0) + (showMine ? (m.o('mine').number ?? 0) : 0) > 0).toList();
    final upd = r.o('updated_12m').map;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('How fast they publish'), sub: tr('New pages each month'), tip: tr('Counted from the dates on their pages.')),
        if (r.isNotEmpty && months.isNotEmpty)
          SideTable(
            label: tr('New and removed pages'),
            myHost: myHost,
            theirHost: theirHost,
            showMine: showMine,
            rows: [
              (tr('Added in 30 days'), _fig(r['my_new_30d']), _fig(r['new_30d'])),
              (tr('Removed, 30 days'), _fig(r['my_removed_30d']), _fig(r['removed_30d'])),
              (tr('Added, 12 months'), Fmt.n(myTotal), Fmt.n(total)),
              (tr('Updated, 12 months'), _share(upd['mine']), _share(upd['theirs'])),
            ],
          ),
        // "—" beside edits the app saw: the share needs update dates on enough pages (insights.updated_share_of), so say so.
        if (months.isNotEmpty && !known(upd['theirs']))
          QuietNote(tr('Updated, 12 months: too few of their pages carry a date.'), margin: const EdgeInsets.fromLTRB(14, 0, 14, 8)),
        if (months.isEmpty)
          DLine(tr('Fills in once their pages are read.'), tip: tr("A page's date comes from the page itself, the Wayback Machine, or the day the app first saw it."))
        else if (busy.length < 3) ...[
          if (busy.isNotEmpty)
            SideTable(
              label: tr('New pages each month'),
              myHost: myHost,
              theirHost: theirHost,
              showMine: showMine,
              rows: [for (final m in busy) (longMonth(m.o('month').str ?? ''), Fmt.n(m.o('mine').number ?? 0), Fmt.n(m.o('theirs').number ?? 0))],
            ),
        ] else
          _MonthChart(months: months, showMine: showMine, myHost: myHost, theirHost: theirHost, label: tr(showMine ? 'New pages each month, them against you' : 'Their new pages each month')),
        if (!showMine && months.isNotEmpty) QuietNote(notReadWords(ins), margin: const EdgeInsets.fromLTRB(14, 4, 14, 14)),
        const SizedBox(height: 4),
      ]),
    );
  }
}

/// Columns per month, them in purple, you in blue beside (when my pages are read).
class _MonthChart extends StatelessWidget {
  const _MonthChart({required this.months, required this.showMine, required this.myHost, required this.theirHost, required this.label});
  final List<Map<String, dynamic>> months;
  final bool showMine;
  final String myHost, theirHost, label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 6),
      ChartKey(myHost: myHost, theirHost: theirHost, showMine: showMine),
      Semantics(
        label: '$label. ${months.map((m) => '${longMonth(m.o('month').str ?? '')}: ${tr('Them')} ${Fmt.n(m.o('theirs').number ?? 0)}${showMine ? ', ${tr('You')} ${Fmt.n(m.o('mine').number ?? 0)}' : ''}').join('; ')}',
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 14, 12),
          child: Columns(
            values: [for (final m in months) m.o('theirs').number ?? 0],
            second: showMine ? [for (final m in months) m.o('mine').number ?? 0] : null,
            labels: [for (final m in months) shortMonth(m.o('month').str ?? '')],
            color: c.them,
            secondColor: c.blue,
          ),
        ),
      ),
    ]);
  }
}

/// "How often they edit": pages they already had where the app saw a change, from the day it started watching.
class _Edits extends StatelessWidget {
  const _Edits({required this.ins, required this.myHost, required this.theirHost});
  final Map<String, dynamic> ins;
  final String myHost, theirHost;

  static String _since(String iso) {
    final today = Day.iso(DateTime.now());
    if (iso == today) return tr('Since today');
    if (iso == Day.add(today, -1)) return tr('Since yesterday');
    return trf('Since {day}', {'day': Day.valid(iso) ? Fmt.day(iso) : iso});
  }

  @override
  Widget build(BuildContext context) {
    final r = ins.o('rhythm').map;
    final showMine = mineRead(ins);
    final since = r.o('edits_since').map.o('theirs').str;
    final from = since != null && since.length >= 7 ? since.substring(0, 7) : null;
    final months = from == null ? <Map<String, dynamic>>[] : r.o('edits').list.map((m) => m.map).where((m) => (m.o('month').str ?? '').compareTo(from) >= 0).toList();
    final total = r.o('edited_pages').map.o('theirs').number ?? months.fold<num>(0, (n, m) => n + (m.o('theirs').number ?? 0));
    final myTotal = r.o('edited_pages').map.o('mine').number ?? months.fold<num>(0, (n, m) => n + (m.o('mine').number ?? 0));
    final now = months.isEmpty ? null : months.last;
    final two = now != null && months.length > 1;
    final busy = months.where((m) => (m.o('theirs').number ?? 0) + (showMine ? (m.o('mine').number ?? 0) : 0) > 0).toList();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('How often they edit'), sub: tr('Pages edited each month'),
            tip: tr('Pages they already had where the app saw a change: title, text, headings and so on. A page counts once, however many things changed. Counted from the day the app started watching.')),
        if (from == null)
          DLine(tr('Fills in once the app has read their pages twice.'))
        else ...[
          SideTable(
            label: tr('Pages edited'),
            myHost: myHost,
            theirHost: theirHost,
            showMine: showMine,
            rows: [
              (_since(since!), Fmt.n(myTotal), Fmt.n(total)),
              if (two) (tr('This month'), Fmt.n(now.o('mine').number ?? 0), Fmt.n(now.o('theirs').number ?? 0)),
            ],
          ),
          if (busy.isNotEmpty) _MonthChart(months: months, showMine: showMine, myHost: myHost, theirHost: theirHost, label: tr(showMine ? 'Edits each month, them against you' : 'Their edits each month')),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }
}

/// "How old their site is": the dates, then the pages the archive first saved each year.
class _History extends StatelessWidget {
  const _History({required this.ins});
  final Map<String, dynamic> ins;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final f = ins.o('facts').map, h = f.o('history').map;
    final years = ins.o('rhythm').map.o('by_year').list.map((y) => y.map).toList();
    final ok = h.o('status').str == 'ok' && years.isNotEmpty;
    final figs = <(String, String)>[
      if (f.o('registered_on').str != null) (tr('Registered'), monthYear(f.o('registered_on').str!)),
      if (f.o('first_capture').str != null) (tr('Online since'), monthYear(f.o('first_capture').str!)),
      if (ok) (tr('Archived pages'), '${Fmt.n(h.o('archived_pages').number ?? 0)}${h.o('capped').yes ? '+' : ''}'),
      if (f.o('expires_on').str != null) (tr('Renews'), monthYear(f.o('expires_on').str!)),
    ];
    final status = h.o('status').str;
    final lookingUp = status != 'failed' && status != 'ok' && h['message'] == null;
    final why = status == 'failed'
        ? tr("The Wayback Machine didn't answer. Trying again tomorrow.")
        : status == 'ok'
            ? tr('The Wayback Machine has no copy of this site.')
            : h['message'] != null
                ? tr('The Wayback Machine is busy. Trying again in a few minutes.')
                : tr('Looking them up in the Wayback Machine…');
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DHead(tr('How old their site is'), tip: tr('From the Wayback Machine and the domain registry. The archive misses pages, so counts are lower than the monthly chart.')),
        if (figs.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final x in figs)
                Container(
                  constraints: const BoxConstraints(minWidth: 140),
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                  decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(10), border: Border.all(color: c.line)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.$1, style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
                    Text(x.$2, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                  ]),
                ),
            ]),
          ),
        if (ok) ...[
          Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 4), child: Text(tr('Pages first archived, by year'), style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.text2))),
          Semantics(
            label: '${tr('Pages first archived, by year')}: ${years.map((y) => '${y['year']}: ${Fmt.n(y.o('pages').number ?? 0)}').join(', ')}',
            excludeSemantics: true,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 4, 14, 12),
              child: Columns(values: [for (final y in years) y.o('pages').number ?? 0], labels: [for (final y in years) '${y['year']}'], color: c.them, height: 140),
            ),
          ),
        ] else
          DLine(why, tip: lookingUp ? tr("It takes a minute or two after a competitor is added, then it's checked again each month.") : null),
        const SizedBox(height: 4),
      ]),
    );
  }
}
