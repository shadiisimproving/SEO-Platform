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
import '../common/task_sheet.dart';
import 'search_common.dart';

/// Traffic → Channels and Leads (the web's screens-live.js channelsSimple / conversionsSimple, laid out like
/// ocean-traffic-search.js), and the pages a row opens (row-panel.js: channel, referring site, page).

Map<String, Object?> siteOf(WidgetRef ref) {
  final id = ref.watch(siteProvider);
  return {'site_id': ?id};
}

/// The period as days, for Google Analytics screens (UI.range.days()).
Map<String, Object?> daysOf(WidgetRef ref) => {...ref.watch(periodProvider).days(ref.watch(lastDayProvider)), ...siteOf(ref)};

List<num?> _field(List<Object?> days, String key) => [for (final r in days) r.map[key].number];

// ======================================================================================================
// Channels
// ======================================================================================================

class ChannelsScreen extends ConsumerStatefulWidget {
  const ChannelsScreen({super.key});
  @override
  ConsumerState<ChannelsScreen> createState() => _ChannelsState();
}

class _ChannelsState extends ConsumerState<ChannelsScreen> with AutomaticKeepAliveClientMixin, KeepTab {
  String _metric = 'sessions';
  String? _chartChannel;
  SortState _sort = const SortState('sessions', true);
  String _refQ = '';
  SortState _refSort = const SortState('sessions', true);

  Req get _req => Req('metrics/channels', {...daysOf(ref), 'include': 'logos'});

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final req = _req;
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [
        Loaded(req, data: (raw) => _body(context, raw.map, req)),
      ]),
    );
  }

  Widget _head(J d, Req req) {
    final through = d['through'].str;
    final words = [periodWords(d['period'].map), if (Day.valid(through)) '${tr('Data through')} ${Fmt.dayShort(through!)}'].where((s) => s.isNotEmpty).join(' · ');
    return SourceLine(
      logo: 'google analytics',
      text: words.isEmpty ? tr('Google Analytics') : words,
      actions: [
        if (!const ['no_sites', 'not_connected', 'not_used'].contains(d['state'])) RefreshButton(after: () => reload(ref, req)),
        ExportButton(view: 'channels', params: () => {...daysOf(ref)}),
      ],
    );
  }

  Widget _body(BuildContext context, J d, Req req) {
    final head = _head(d, req);
    final blocked = ga4Blocked(context, d);
    if (blocked != null) return Column(children: [head, blocked]);
    final channels = d['channels'].list.map((e) => e.map).toList();
    if (channels.isEmpty) {
      final through = d['through'].str;
      return Column(children: [
        head,
        Empty(tr('No data in this period.'), detail: '${tr('Google Analytics has data through')} ${Day.valid(through) ? Fmt.dayShort(through!) : '—'}.', icon: LucideIcons.calendarX),
      ]);
    }
    final total = d['total'].map, before = d['before'] is Map ? d['before'].map : null, compared = d['compared'] is Map ? d['compared'].map : null;
    final days = d['days'].list, daysBefore = d['days_before'].list;
    final dayKeys = [for (final r in days) '${r.map['day']}'];
    final leadsOk = days.any((r) => r.map['leads'] != null);
    if (_metric == 'leads' && !leadsOk) _metric = 'sessions';
    final top = channels.first;
    final rate = ratePctOf(total);
    final rateNow = compared != null ? ratePctOf(compared) : rate;
    final leadWord = tr(ga4short('Leads', d));
    final rateTip = keyEvents(d) || mixedKinds(d)
        ? tr("Key event rate, at most: each key event counts as one visit, never more than the visits. Google Analytics' own rate counts visits with at least one key event, so it can be lower.")
        : null;

    final cards = NumWrap(cards: [
      NumCard(
        label: tr('Visits'), value: Fmt.n(total['sessions'].number),
        change: ChangePill(now: (compared ?? total)['sessions'].number, before: before?['sessions'].number),
        now: _field(days, 'sessions'), was: _field(daysBefore, 'sessions'),
        selected: _metric == 'sessions', onTap: () => setState(() => _metric = 'sessions'),
      ),
      NumCard(
        label: leadWord, value: Fmt.n(total['leads'].number),
        change: ChangePill(now: (compared ?? total)['leads'].number, before: before?['leads'].number),
        now: _field(days, 'leads'), was: _field(daysBefore, 'leads'),
        selected: _metric == 'leads', onTap: leadsOk ? () => setState(() => _metric = 'leads') : null,
      ),
      NumCard(
        label: tr(ga4short('Lead rate', d)), value: rate == null ? '—' : ratePct(rate), tip: rateTip,
        change: ChangePill(now: rateNow, before: ratePctOf(before), unit: 'pts'),
        now: [for (final r in days) ratePctOf(r.map)], was: [for (final r in daysBefore) ratePctOf(r.map)],
      ),
      NumCard(label: tr('Channels'), value: Fmt.n(channels.length), sub: trf('Most visits: {name}', {'name': tr('${top['channel']}')})),
    ]);

    // The hero: visits (or leads) each day, this period over the one before.
    final field = _metric;
    final word = field == 'leads' ? leadWord : tr('Visits');
    final shownNow = total[field].number;
    final wasSum = before?[field].number ?? (daysBefore.isEmpty ? null : daysBefore.fold<num>(0, (s, r) => s + (r.map[field].number ?? 0)));
    final cmpNow = compared?[field].number ?? shownNow;
    final hero = HeroChart(
      title: '$word ${tr('each day')}',
      days: dayKeys,
      now: _field(days, field),
      was: daysBefore.isEmpty ? null : _field(daysBefore, field),
      total: cmpNow,
      before: wasSum,
      extraWords: compared?[field] != null && wasSum != null ? '${tr('Sites with a period before')}: ${Fmt.n(wasSum)} → ${Fmt.n(cmpNow)}' : null,
      switcher: leadsOk ? Seg(items: [('sessions', tr('Visits')), ('leads', leadWord)], selected: field, onSelect: (v) => setState(() => _metric = v)) : null,
    );

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      ?savedNote(context, d),
      if (d['hid_rows'] == true) NoteLine(tr('Google Analytics hid some rows with few visits, so small numbers may be missing. A longer period may show them.')),
      cards,
      ...ga4Notes(context, ref, d),
      hero,
      _everyChannel(context, d, channels, req),
      _byChannel(d, dayKeys),
      _referrers(context, d),
    ]);
  }

  Widget _everyChannel(BuildContext context, J d, List<J> channels, Req req) {
    final c = C.of(context);
    final canEdit = ref.watch(accessProvider).canEdit('channels');
    final total = channels.fold<num>(0, (s, r) => s + (r['sessions'].number ?? 0));
    final rows = [...channels];
    num? key(J r) => switch (_sort.id) { 'share' => r['share'].number, 'leads' => r['leads'].number, 'rate' => r['rate'].number, 'change' => r['change'].number, _ => r['sessions'].number };
    if (_sort.id == 'name') {
      rows.sort((a, b) => tr('${a['channel']}').compareTo(tr('${b['channel']}')) * (_sort.descending ? -1 : 1));
    } else {
      rows.sort((a, b) {
        final x = key(a), y = key(b);
        if (x == null) return 1;
        if (y == null) return -1;
        return (_sort.descending ? y.compareTo(x) : x.compareTo(y));
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SubHead(padding: searchHeadPad, tr('Every channel'), count: channels.length, trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        TextButton.icon(onPressed: () => showChannelRules(context, ref, d['rules'].list, canEdit: canEdit, onChanged: () => reload(ref, req)), icon: const Icon(LucideIcons.pencil, size: 15), label: Text(tr('Channel rules'))),
      ])),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: SortButton(
            options: [
              SortOption('sessions', tr('Visits')), SortOption('share', tr('Share')), SortOption('leads', tr(ga4w('Leads', d))),
              SortOption('rate', tr(ga4w('Lead rate', d))), SortOption('change', tr('Change')), SortOption('name', tr('Channel'), descending: false),
            ],
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
          ),
        ),
      ),
      GrowingList<J>(
        items: rows,
        row: (context, r, i) {
          final name = '${r['channel']}';
          final ch = r['change'].number;
          return RowTile(
            title: Text(tr(name)),
            sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text([
                '${tr('Share')} ${sharePct(r['share'].number)}',
                '${tr(ga4w('Leads', d))} ${Fmt.n(r['leads'].number)}',
                '${tr(ga4w('Lead rate', d))} ${sharePct(r['rate'].number)}',
              ].join(' · ')),
              if (name == 'AI assistants') Padding(padding: const EdgeInsets.only(top: 2), child: Text('${tr('AI search')} →', style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600))),
            ]),
            trailing: BigNumber(Fmt.n(r['sessions'].number), change: ch == null ? null : Change(ch, unit: '%')),
            below: ShareBar(total == 0 ? 0 : (r['sessions'].number ?? 0) / total),
            onTap: () => context.push(Uri(path: '/traffic/channel', queryParameters: {'name': name}).toString()),
          );
        },
      ),
    ]);
  }

  /// Visits by channel: one channel's line at a time (a chip picks it), so the chart keeps the app's one-line look.
  Widget _byChannel(J d, List<String> dayKeys) {
    final names = d['series_names'].list.map((e) => '$e').toList();
    if (names.isEmpty) return const SizedBox.shrink();
    final pick = names.contains(_chartChannel) ? _chartChannel! : names.first;
    final values = [for (final r in d['series'].list) r.map['values'].map[pick].number];
    final days = [for (final r in d['series'].list) '${r.map['day']}'];
    final sum = values.fold<num>(0, (s, v) => s + (v ?? 0));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHead(tr('Visits by channel')),
        if (names.length > 1) ChipRow(items: [for (final n in names) ChipItem(n, tr(n))], selected: pick, onSelect: (v) => setState(() => _chartChannel = v)),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text('${tr(pick)}: ${Fmt.n(sum)} ${tr('visits')}', style: TextStyle(fontSize: 13, color: C.of(context).text2))),
        Padding(padding: const EdgeInsets.fromLTRB(4, 6, 14, 12), child: LineArea(now: values, labels: days.isEmpty ? dayKeys : days, height: 160, semantic: '${tr('Visits by channel')}: ${tr(pick)}')),
      ]),
    );
  }

  Widget _referrers(BuildContext context, J d) {
    final all = d['referrers'].list.map((e) => e.map).toList();
    final q = _refQ.trim().toLowerCase();
    final rows = all.where((r) => q.isEmpty || '${r['domain']}'.toLowerCase().contains(q)).toList();
    rows.sort((a, b) {
      if (_refSort.id == 'domain') return '${a['domain']}'.compareTo('${b['domain']}') * (_refSort.descending ? -1 : 1);
      final x = a[_refSort.id].number ?? -1, y = b[_refSort.id].number ?? -1;
      return _refSort.descending ? y.compareTo(x) : x.compareTo(y);
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SubHead(padding: searchHeadPad, tr('Referring sites'), count: all.length),
      if (all.isEmpty)
        Panel(child: Empty(tr('No referring sites in this period.'), icon: LucideIcons.link2))
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(children: [
            Expanded(child: SearchField(hint: tr('Search sites'), onChanged: (v) => setState(() => _refQ = v))),
            const SizedBox(width: 8),
            SortButton(
              options: [SortOption('sessions', tr('Visits')), SortOption('leads', tr(ga4w('Leads', d))), SortOption('domain', tr('Site'), descending: false)],
              value: _refSort,
              onChanged: (s) => setState(() => _refSort = s),
            ),
          ]),
        ),
        GrowingList<J>(
          items: rows,
          empty: Panel(child: Empty(tr('No site matches this search.'), icon: LucideIcons.searchX)),
          row: (context, r, i) => RowTile(
            leading: DomainLogo('${r['domain']}', size: 22),
            title: Text('${r['domain']}', overflow: TextOverflow.ellipsis),
            sub: Text('${tr(ga4w('Leads', d))} ${Fmt.n(r['leads'].number)}'),
            trailing: BigNumber(Fmt.n(r['sessions'].number), muted: true),
            onTap: () => context.push(Uri(path: '/traffic/referrer', queryParameters: {'domain': '${r['domain']}'}).toString()),
          ),
        ),
      ],
    ]);
  }
}

/// Channel rules (the web's rules panel): rename channels by source/medium; past days change too.
Future<void> showChannelRules(BuildContext context, WidgetRef ref, List<Object?> rules, {required bool canEdit, required Future<void> Function() onChanged}) async {
  await openSheet<void>(context, title: tr('Channel rules'), tall: true, builder: (ctx) => _RulesForm(rules: [for (final r in rules) r.map], canEdit: canEdit, onChanged: onChanged, siteId: ref.read(siteProvider)));
}

class _RulesForm extends StatefulWidget {
  const _RulesForm({required this.rules, required this.canEdit, required this.onChanged, required this.siteId});
  final List<J> rules;
  final bool canEdit;
  final Future<void> Function() onChanged;
  final int? siteId;
  @override
  State<_RulesForm> createState() => _RulesFormState();
}

class _RulesFormState extends State<_RulesForm> {
  late List<J> _rules = widget.rules;
  final _pattern = TextEditingController(), _value = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _fresh() async {
    await widget.onChanged();
    // The rules come back with the channels: ask once more for the list shown here.
    try {
      final Object? d = await Api.instance.get('metrics/channels', query: {'from': '2000-01-01', 'to': '2000-01-01', if (widget.siteId != null) 'site_id': widget.siteId});
      if (mounted) setState(() => _rules = d.map['rules'].list.map((e) => e.map).toList());
    } catch (_) {/* the list stays as it was */}
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.post('rules', {'kind': 'channel', 'pattern': _pattern.text, 'value': _value.text, 'site_id': widget.siteId});
      _pattern.clear();
      _value.clear();
      if (mounted) toast(context, tr('Rule added'));
      await _fresh();
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove(J r) async {
    try {
      await Api.instance.delete('rules/${r['id']}');
      if (mounted) toast(context, tr('Rule removed'));
      await _fresh();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Rename channels by source/medium (* = anything). Past days change too.'), style: TextStyle(color: c.text2, fontSize: 13)),
      const SizedBox(height: 10),
      if (_rules.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(tr('No rules yet.'), style: TextStyle(color: c.muted))),
      for (final r in _rules)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('${r['pattern']}${r['value'] != null && '${r['value']}'.isNotEmpty ? ' → ${r['value']}' : ''}', style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5)),
          trailing: widget.canEdit ? TextButton(onPressed: () => _remove(r), child: Text(tr('Remove'))) : null,
        ),
      if (widget.canEdit) ...[
        const Divider(height: 24),
        TextField(controller: _pattern, autocorrect: false, decoration: InputDecoration(labelText: tr('Matches'), hintText: 'chatgpt.com/*')),
        const SizedBox(height: 10),
        TextField(controller: _value, decoration: InputDecoration(labelText: tr('Channel name'))),
        if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: TextStyle(color: c.down))),
        const SizedBox(height: 12),
        FilledButton(onPressed: _busy ? null : _add, child: Text(tr('Add rule'))),
      ],
    ]);
  }
}

// ======================================================================================================
// Leads (the web's Conversions)
// ======================================================================================================

class LeadsScreen extends ConsumerStatefulWidget {
  const LeadsScreen({super.key});
  @override
  ConsumerState<LeadsScreen> createState() => _LeadsState();
}

class _LeadsState extends ConsumerState<LeadsScreen> with AutomaticKeepAliveClientMixin, KeepTab {
  String _metric = 'leads';
  String _tab = 'pages';
  String _q = '';
  SortState _sort = const SortState('leads', true);

  Req get _req => Req('metrics/conversions', daysOf(ref));

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final req = _req;
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: ListView(padding: const EdgeInsets.only(bottom: 32), children: [Loaded(req, data: (raw) => _body(context, raw.map, req))]),
    );
  }

  Widget _body(BuildContext context, J d, Req req) {
    final through = d['through'].str ?? (d['period'].map['trimmed'] == true ? d['period'].map['to'].str : null);
    final head = SourceLine(
      logo: 'google analytics',
      text: [periodWords(d['period'].map), if (Day.valid(through)) '${tr('Data through')} ${Fmt.dayShort(through!)}'].where((s) => s.isNotEmpty).join(' · '),
      actions: [
        if (!const ['no_sites', 'not_connected', 'not_used'].contains(d['state'])) RefreshButton(after: () => reload(ref, req)),
        ExportButton(view: 'conversions', params: () => {...daysOf(ref)}),
      ],
    );
    final blocked = ga4Blocked(context, d);
    if (blocked != null) return Column(children: [head, blocked]);
    if ((d['sessions'].number ?? 0) == 0) {
      return Column(children: [head, Empty(tr('No data in this period.'), detail: '${tr('Google Analytics has data through')} ${Day.valid(d['through'].str) ? Fmt.dayShort(d['through'].str!) : '—'}.', icon: LucideIcons.calendarX)]);
    }
    final set = d['key_events_set_up'] == true;
    final was = d['before'] is Map ? d['before'].map : null, compared = d['compared'] is Map ? d['compared'].map : null;
    final days = d['days'].list, daysBefore = d['days_before'].list;
    final leadsOk = set;
    if (!leadsOk) _metric = 'sessions';
    final leadWord = tr(ga4short('Leads', d));
    final rate = d['rate'].number;
    final cards = NumWrap(cards: [
      NumCard(
        label: tr('Visits'), value: Fmt.n(d['sessions'].number),
        change: ChangePill(now: compared?['sessions'].number ?? d['sessions'].number, before: was?['sessions'].number),
        now: _field(days, 'sessions'), was: _field(daysBefore, 'sessions'),
        selected: _metric == 'sessions', onTap: () => setState(() => _metric = 'sessions'),
      ),
      NumCard(
        label: leadWord, value: set ? Fmt.n(d['leads'].number) : '—', sub: set ? null : tr('Not set up'),
        change: set ? ChangePill(now: compared?['leads'].number ?? d['leads'].number, before: was?['leads'].number) : null,
        now: set ? _field(days, 'leads') : null, was: set ? _field(daysBefore, 'leads') : null,
        selected: _metric == 'leads', onTap: set ? () => setState(() => _metric = 'leads') : null,
      ),
      NumCard(
        label: tr(ga4short('Lead rate', d)), value: set && rate != null ? sharePct(rate) : '—', sub: set ? null : tr('Not set up'),
        change: set && rate != null ? ChangePill(now: (compared?['rate'].number ?? rate) * 100, before: was?['rate'].number == null ? null : was!['rate'].number! * 100, unit: 'pts') : null,
        now: set ? [for (final r in days) ratePctOf(r.map)] : null, was: set ? [for (final r in daysBefore) ratePctOf(r.map)] : null,
      ),
    ]);
    final field = _metric;
    final word = field == 'leads' ? leadWord : tr('Visits');
    final total = d[field].number;
    final wasSum = was?[field].number;
    final hero = HeroChart(
      title: '$word ${tr('each day')}',
      days: [for (final r in days) '${r.map['day']}'],
      now: _field(days, field),
      was: daysBefore.isEmpty ? null : _field(daysBefore, field),
      total: compared?[field].number ?? total,
      before: wasSum,
      switcher: leadsOk ? Seg(items: [('sessions', tr('Visits')), ('leads', leadWord)], selected: field, onSelect: (v) => setState(() => _metric = v)) : null,
    );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      head,
      ?savedNote(context, d),
      if (!set && d['lead_kind'] != 'leads') NoteLine(tr('No key events. Mark your forms as key events in GA4.'), warn: true),
      if (d['hid_rows'] == true) NoteLine(tr('Google Analytics hid some rows with few visits, so small numbers may be missing. A longer period may show them.')),
      cards,
      if (set) ...ga4Notes(context, ref, d),
      hero,
      _funnel(context, d),
      _tables(context, d),
    ]);
  }

  /// From visit to lead, by channel: one row per channel, visits as the bar, leads darker inside it.
  Widget _funnel(BuildContext context, J d) {
    final c = C.of(context);
    final list = d['funnel'].list.map((e) => e.map).toList();
    final max = list.fold<num>(1, (m, r) => (r['sessions'].number ?? 0) > m ? r['sessions'].number! : m);
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr(ga4w('From visit to lead, by channel', d))),
        if (list.isEmpty) Padding(padding: const EdgeInsets.all(14), child: Text(tr('No data in this period.'), style: TextStyle(color: c.muted))),
        for (final r in list)
          InkWell(
            onTap: () => context.push(Uri(path: '/traffic/channel', queryParameters: {'name': '${r['channel']}'}).toString()),
            child: Semantics(
              label: '${tr('${r['channel']}')}: ${Fmt.n(r['rated'].number ?? r['sessions'].number)} ${tr('visits')} → ${Fmt.n(r['leads'].number)} ${tr(ga4w('leads', d))} · ${sharePct(r['rate'].number)} · ${trf(ga4w("{n} visits didn't become a lead", d), {'n': Fmt.n(r['lost'].number)})}',
              excludeSemantics: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(tr('${r['channel']}'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14))),
                    Text('${Fmt.n(r['leads'].number)} ', style: const TextStyle(fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                    // Of the visits the rate counts (sites that record key events, "rated"), as "had no key event" below.
                    Text('${tr('of')} ${Fmt.n(r['rated'].number ?? r['sessions'].number)} · ${sharePct(r['rate'].number)}', style: TextStyle(color: c.text2, fontSize: 12.5)),
                  ]),
                  const SizedBox(height: 6),
                  ShareBar((r['sessions'].number ?? 0) / max, second: (r['leads'].number ?? 0) / max),
                  const SizedBox(height: 4),
                  Text(trf(ga4w("{n} visits didn't become a lead", d), {'n': Fmt.n(r['lost'].number)}), style: TextStyle(fontSize: 12, color: c.muted)),
                ]),
              ),
            ),
          ),
        if (list.isNotEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(14, 6, 14, 12), child: Wrap(spacing: 14, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 14, height: 6, decoration: BoxDecoration(color: c.soft, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 6), Text(tr('visits'), style: TextStyle(fontSize: 12, color: c.text2))]),
          Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 14, height: 6, decoration: BoxDecoration(color: c.blue, borderRadius: BorderRadius.circular(3))), const SizedBox(width: 6), Text(tr(ga4w('leads', d)), style: TextStyle(fontSize: 12, color: c.text2))]),
        ])),
      ]),
    );
  }

  Widget _tables(BuildContext context, J d) {
    final pages = d['pages'].list.map((e) => e.map).toList();
    final types = d['page_types'].list.map((e) => e.map).toList();
    final many = ref.watch(siteProvider) == null;
    final isPages = _tab == 'pages';
    final q = _q.trim().toLowerCase();
    var rows = (isPages ? pages : types).where((r) => q.isEmpty || '${r['path'] ?? tr('${r['type']}')}${r['host'] ?? ''}'.toLowerCase().contains(q)).toList();
    rows.sort((a, b) {
      final x = a[_sort.id].number ?? -1, y = b[_sort.id].number ?? -1;
      return _sort.descending ? y.compareTo(x) : x.compareTo(y);
    });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 4),
      ChipRow(
        items: [
          ChipItem('pages', tr(ga4w('Pages that bring leads', d)), count: d['pages_read'] == false ? null : pages.length),
          ChipItem('types', tr('Page types'), count: d['pages_read'] == false ? null : types.length),
        ],
        selected: _tab,
        onSelect: (v) => setState(() {
          _tab = v;
          _q = '';
        }),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          if (isPages) Expanded(child: SearchField(key: const ValueKey('leads-q'), hint: tr('Search pages'), onChanged: (v) => setState(() => _q = v))) else const Spacer(),
          const SizedBox(width: 8),
          SortButton(
            options: [SortOption('leads', tr(ga4w('Leads', d))), SortOption('sessions', tr('Visits')), SortOption('rate', tr(ga4w('Lead rate', d))), if (!isPages) SortOption('pages', tr('Pages'))],
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
          ),
        ]),
      ),
      GrowingList<J>(
        items: rows,
        // No page rows from Google Analytics at all is "not read", never "no page had one" beside a count of them.
        empty: Panel(child: Empty(tr(d['pages_read'] == false && q.isEmpty ? 'Google Analytics sent no page rows for this period.' : isPages ? (q.isEmpty ? ga4w('No page brought a lead in this period.', d) : 'No page matches this search.') : 'Nothing in this period.'), icon: LucideIcons.fileSearch)),
        row: (context, r, i) {
          final facts = '${tr('Visits')} ${Fmt.n(r['sessions'].number)} · ${tr(ga4w('Lead rate', d))} ${sharePct(r['rate'].number)}';
          if (!isPages) {
            return RowTile(title: Text(tr('${r['type']}')), sub: Text('${tr('Pages')} ${Fmt.n(r['pages'].number)} · $facts'), trailing: BigNumber(Fmt.n(r['leads'].number)));
          }
          final unknown = r['unknown'] == true;
          return RowTile(
            title: Text(unknown ? tr('Unknown page (not set)') : '${r['path']}', overflow: TextOverflow.ellipsis),
            sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(facts), if (many) HostTag(r['host'].str)]),
            trailing: BigNumber(Fmt.n(r['leads'].number)),
            onTap: unknown ? null : () => context.push(Uri(path: '/traffic/page', queryParameters: {'path': '${r['path']}', if (r['host'] != null) 'host': '${r['host']}'}).toString()),
          );
        },
      ),
    ]);
  }
}

// ======================================================================================================
// Detail pages: a channel, a referring site, a page (row-panel.js KINDS)
// ======================================================================================================

/// The row panel's numbers: value, its change and "before → now" under it.
class DetailNumbers extends StatelessWidget {
  const DetailNumbers(this.items, {super.key});
  final List<({String label, String value, Widget? change, String? sub})> items;
  @override
  Widget build(BuildContext context) => NumWrap(cards: [for (final n in items) NumCard(label: n.label, value: n.value, change: n.change, sub: n.sub)]);
}

String? _beforeNow(num? before, num? now, String Function(num) f) => before == null || now == null ? null : '${f(before)} → ${f(now)}';

List<({String label, String value, Widget? change, String? sub})> _trafficNumbers(J d, {String first = 'Visits'}) {
  final t = d['totals'].map, b = d['before'].map;
  String rate(num v) => sharePct(v);
  return [
    (label: tr(first), value: Fmt.n(t['sessions'].number), change: ChangePill(now: t['sessions'].number, before: b['sessions'].number), sub: _beforeNow(b['sessions'].number, t['sessions'].number, (v) => Fmt.n(v))),
    (label: tr(ga4short('Leads', d)), value: Fmt.n(t['leads'].number), change: ChangePill(now: t['leads'].number, before: b['leads'].number), sub: _beforeNow(b['leads'].number, t['leads'].number, (v) => Fmt.n(v))),
    (
      label: tr(ga4short('Lead rate', d)), value: t['rate'].number == null ? '—' : rate(t['rate'].number!),
      change: ChangePill(now: t['rate'].number == null ? null : t['rate'].number! * 100, before: b['rate'].number == null ? null : b['rate'].number! * 100, unit: 'pts'),
      sub: _beforeNow(b['rate'].number, t['rate'].number, rate),
    ),
  ];
}

/// The row panel's chart: a switch between its lines, this period over the one before on the same days.
class SwitchChart extends StatefulWidget {
  const SwitchChart({super.key, required this.lines, this.empty = 'No data in this period.'});
  final List<({String label, List<String> days, List<num?> now, List<num?>? was, bool invert})> lines;
  final String empty;
  @override
  State<SwitchChart> createState() => _SwitchChartState();
}

class _SwitchChartState extends State<SwitchChart> {
  int _at = 0;
  @override
  Widget build(BuildContext context) {
    if (widget.lines.isEmpty) return const SizedBox.shrink();
    final l = widget.lines[_at.clamp(0, widget.lines.length - 1)];
    final hasWas = l.was != null && l.was!.whereType<num>().isNotEmpty;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (widget.lines.length == 1) PanelHead(l.label) else const SizedBox(height: 8),
        if (widget.lines.length > 1) Seg(items: [for (var i = 0; i < widget.lines.length; i++) ('$i', widget.lines[i].label)], selected: '$_at', onSelect: (v) => setState(() => _at = int.parse(v))),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 14, 0),
          child: l.now.whereType<num>().isEmpty
              ? SizedBox(height: 120, child: Center(child: Text(tr(widget.empty), style: TextStyle(color: C.of(context).muted))))
              : LineArea(now: l.now, was: hasWas ? l.was : null, labels: l.days, invert: l.invert, height: 160, semantic: l.label),
        ),
        if (l.now.whereType<num>().isNotEmpty) Legend(before: hasWas) else const SizedBox(height: 12),
      ]),
    );
  }
}

/// rowPanel.chart: every day of the period on the axis, the period before lined up with it.
({String label, List<String> days, List<num?> now, List<num?>? was, bool invert}) dayLine(String label, List<Object?> rows, String key, {List<Object?>? before, J? period, bool invert = false, bool everyDay = true}) {
  final list = rows.map((r) => r.map).where((r) => r['day'] != null).toList();
  final start = period?['from'].str ?? (list.isEmpty ? null : '${list.first['day']}');
  final end = period?['to'].str ?? (list.isEmpty ? null : '${list.last['day']}');
  final days = <String>[];
  if (everyDay && Day.valid(start) && Day.valid(end)) {
    for (var d = start!; d.compareTo(end!) <= 0 && days.length < 800; d = Day.add(d, 1)) {
      days.add(d);
    }
  } else {
    days.addAll(list.map((r) => '${r['day']}'.substring(0, 10)));
  }
  final byDay = {for (final r in list) '${r['day']}'.substring(0, 10): r[key].number};
  final now = [for (final d in days) byDay[d]];
  List<num?>? was;
  final cf = period?['compare_from'].str;
  if (before != null && before.isNotEmpty && Day.valid(cf) && Day.valid(start)) {
    final shift = Day.parse(start!).difference(Day.parse(cf!)).inDays;
    final w = <String, num?>{};
    for (final r in before) {
      final m = r.map;
      if (Day.valid(m['day'].str)) w[Day.add(m['day'].str!, shift)] = m[key].number;
    }
    was = [for (final d in days) w[d]];
  }
  return (label: label, days: days, now: now, was: was, invert: invert);
}

Widget _changeCell(num? change) => change == null ? const SizedBox.shrink() : Change(change, unit: '%');

/// A list inside a detail page: its title with the real count, up to [limit] rows, then "15 of 40".
class DetailList extends StatelessWidget {
  const DetailList({super.key, required this.title, required this.rows, this.total, this.limit = 15, this.empty = 'Nothing in this period.', this.more, this.onMore});
  final String title;
  final List<Widget> rows;
  final int? total;
  final int limit;
  final String empty;
  final String? more;
  final VoidCallback? onMore;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final n = total ?? rows.length;
    final shown = rows.take(limit).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SubHead(padding: searchHeadPad, title, count: total == null && rows.isEmpty ? null : n), // no rows read at all: a blank, never 0
      Panel(
        child: shown.isEmpty
            ? Padding(padding: const EdgeInsets.all(16), child: Text(tr(empty), style: TextStyle(color: c.muted)))
            : Column(children: [
                for (var i = 0; i < shown.length; i++) ...[if (i > 0) Divider(height: 1, color: c.line), shown[i]],
                if (n > shown.length || more != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                    child: Row(children: [
                      if (n > shown.length) Text('${Fmt.n(shown.length)} ${tr('of')} ${Fmt.n(n)}', style: TextStyle(color: c.muted, fontSize: 12.5)),
                      const Spacer(),
                      if (more != null) TextButton(onPressed: onMore, child: Text(more!)),
                    ]),
                  ),
              ]),
      ),
    ]);
  }
}

class ChannelPage extends ConsumerWidget {
  const ChannelPage({super.key, required this.name});
  final String name;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final req = Req('metrics/channel', {'name': name, ...daysOf(ref)});
    final host = ref.watch(siteHostProvider);
    return ref.watch(apiGet(req)).when(
          skipLoadingOnReload: true,
          loading: () => DetailPage(title: tr(name), sub: Text(tr('Channel')), children: const [Loading(blocks: 4)]),
          error: (e, _) => DetailPage(title: tr(name), children: [Failed(e, onRetry: () => ref.invalidate(apiGet(req)))]),
          data: (raw) {
            final d = raw.map;
            List<J> rowsOf(String key) => d[key].list.map((e) => e.map).toList();
            return DetailPage(
              title: tr(name),
              sub: Text([tr('Channel'), periodWords(d['period'].map)].where((s) => s.isNotEmpty).join(' · ')),
              bottom: _foot(context, ref, task: () => showNewTask(context, ref,
                  title: '${tr('Look into a channel')}: ${tr(name)}',
                  about: TaskAbout(main: 'general', source: {'type': 'other', 'label': tr(name), 'host': host, 'facts': _facts(d), 'link': '#channels', 'key': 'channel|${host ?? ''}|$name'})),
                  note: () => showAddNote(context, ref, NoteAbout('screen', screen: 'channels', siteId: ref.read(siteProvider), label: tr(name))),
                  extra: name == 'AI assistants' ? OutlinedButton.icon(onPressed: () => context.go('/more/ai'), icon: const Icon(LucideIcons.sparkles, size: 16), label: Text(tr('Open AI search'))) : null),
              children: [
                if (d['state'] != null) ?savedNote(context, d),
                DetailNumbers([..._trafficNumbers(d), (label: tr('Share'), value: sharePct(d['totals'].map['share'].number), change: null, sub: null)]),
                SwitchChart(lines: [
                  dayLine(tr('Visits'), d['days'].list, 'sessions', before: d['days_before'].list, period: d['period'].map),
                  dayLine(tr(ga4w('Leads', d)), d['days'].list, 'leads', before: d['days_before'].list, period: d['period'].map),
                ]),
                DetailList(title: tr('Sources'), total: d['sources_total'].integer, rows: [
                  for (final r in rowsOf('sources'))
                    RowTile(
                      leading: '${r['source']}'.contains('.') ? DomainLogo('${r['source']}', size: 18) : null,
                      title: Text('${r['source']}'),
                      sub: Text('${tr(ga4w('Leads', d))} ${Fmt.n(r['leads'].number)}'),
                      trailing: BigNumber(Fmt.n(r['sessions'].number), muted: true, change: _changeCell(r['change'].number)),
                    ),
                ]),
                DetailList(title: tr('Mediums'), total: d['mediums_total'].integer, rows: [
                  for (final r in rowsOf('mediums'))
                    RowTile(title: Text('${r['medium']}'), sub: Text('${tr(ga4w('Leads', d))} ${Fmt.n(r['leads'].number)}'), trailing: BigNumber(Fmt.n(r['sessions'].number), muted: true, change: _changeCell(r['change'].number))),
                ]),
              ],
            );
          },
        );
  }
}

List<String> _facts(J d) => [
      if (d['totals'].map['sessions'] != null) '${tr('Visits')}: ${Fmt.n(d['totals'].map['sessions'].number)}',
      if (periodWords(d['period'].map).isNotEmpty) periodWords(d['period'].map),
    ];

/// The foot of a detail page: Task (when Tasks can be edited), Add a note, and one more.
Widget _foot(BuildContext context, WidgetRef ref, {required VoidCallback task, VoidCallback? note, Widget? extra}) {
  final access = ref.watch(accessProvider);
  final canTask = access.canEdit('tasks');
  final canNote = access.canEdit('notes');
  return Wrap(spacing: 8, runSpacing: 8, children: [
    if (canTask) FilledButton.icon(onPressed: task, icon: const Icon(LucideIcons.squareCheck, size: 16), label: Text(tr('Task'))),
    if (canNote && note != null) OutlinedButton.icon(onPressed: note, icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Add a note'))),
    ?extra,
  ]);
}

class ReferrerPage extends ConsumerWidget {
  const ReferrerPage({super.key, required this.domain});
  final String domain;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final req = Req('metrics/referrer', {'domain': domain, ...daysOf(ref)});
    final host = ref.watch(siteHostProvider);
    return ref.watch(apiGet(req)).when(
          skipLoadingOnReload: true,
          loading: () => DetailPage(title: domain, children: const [Loading(blocks: 4)]),
          error: (e, _) => DetailPage(title: domain, children: [Failed(e, onRetry: () => ref.invalidate(apiGet(req)))]),
          data: (raw) {
            final d = raw.map;
            final many = ref.watch(siteProvider) == null;
            return DetailPage(
              title: domain,
              sub: Row(children: [DomainLogo(domain, size: 16), const SizedBox(width: 6), Expanded(child: Text([tr('Referring site'), periodWords(d['period'].map)].where((s) => s.isNotEmpty).join(' · ')))]),
              bottom: _foot(context, ref,
                  task: () => showNewTask(context, ref,
                      title: '${tr('Look into a referring site')}: $domain',
                      about: TaskAbout(main: 'domain', items: [{'kind': 'domain', 'ref': domain, 'label': domain}], source: {'type': 'other', 'label': domain, 'host': host, 'facts': _facts(d), 'link': '#channels', 'key': 'referrer|${host ?? ''}|$domain'})),
                  note: () => showAddNote(context, ref, NoteAbout('domain', siteId: ref.read(siteProvider), domain: domain, label: domain)),
                  extra: OutlinedButton.icon(onPressed: () => openAddress('https://$domain'), icon: const Icon(LucideIcons.externalLink, size: 16), label: Text(tr('Open site')))),
              children: [
                DetailNumbers(_trafficNumbers(d)),
                SwitchChart(lines: [
                  dayLine(tr('Visits'), d['days'].list, 'sessions', before: d['days_before'].list, period: d['period'].map),
                  dayLine(tr(ga4w('Leads', d)), d['days'].list, 'leads', before: d['days_before'].list, period: d['period'].map),
                ]),
                DetailList(title: tr('Landing pages'), total: d['pages_total'].integer, empty: 'No landing pages in this period.', rows: [
                  for (final r in d['pages'].list.map((e) => e.map))
                    RowTile(
                      title: Text('${r['path']}', overflow: TextOverflow.ellipsis),
                      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${tr(ga4w('Leads', d))} ${Fmt.n(r['leads'].number)}'), if (many) HostTag(r['host'].str)]),
                      trailing: BigNumber(Fmt.n(r['sessions'].number), muted: true),
                      onTap: () => context.push(Uri(path: '/traffic/page', queryParameters: {'path': '${r['path']}', if (r['host'] != null) 'host': '${r['host']}'}).toString()),
                    ),
                ]),
              ],
            );
          },
        );
  }
}

/// One page of my site: visits, leads, Google clicks, position, AI visits (GET metrics/page).
class TrafficPagePage extends ConsumerWidget {
  const TrafficPagePage({super.key, required this.path, this.host});
  final String path;
  final String? host;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final req = Req('metrics/page', {'path': path, if (host != null) 'host': host, ...daysOf(ref)});
    return ref.watch(apiGet(req)).when(
          skipLoadingOnReload: true,
          loading: () => DetailPage(title: path, children: const [Loading(blocks: 4)]),
          error: (e, _) => DetailPage(title: path, children: [Failed(e, onRetry: () => ref.invalidate(apiGet(req)))]),
          data: (raw) {
            final d = raw.map;
            final t = d['totals'].map, b = d['before'].map;
            final pageHost = d['host'].str ?? host;
            final url = d['url'].str ?? 'https://${pageHost ?? ''}$path';
            final many = ref.watch(siteProvider) == null;
            final jump = d['jump'] is Map ? d['jump'].map['impressions'].number : null;
            final sub = [tr('Page'), if (d['category'] != null) tr('${d['category']}'), if (many && pageHost != null) pageHost, if (jump != null && jump > 0) trf('Jump links: {n} impressions', {'n': Fmt.n(jump)})].join(' · ');
            return DetailPage(
              title: path,
              sub: Text(sub),
              actions: [IconButton(tooltip: tr('Open page'), icon: const Icon(LucideIcons.externalLink, size: 19), onPressed: () => openAddress(url))],
              bottom: _foot(context, ref,
                  task: () => showNewTask(context, ref,
                      title: '${tr('Look into a page')}: $path',
                      about: TaskAbout(main: 'page', pages: [url], source: {'type': 'other', 'label': path, 'host': pageHost, 'facts': _facts(d), 'link': '#conversions', 'key': 'page|$pageHost|$path'})),
                  note: () => showAddNote(context, ref, NoteAbout('page', siteId: ref.read(siteProvider), pageUrl: url, label: path))),
              children: [
                NumWrap(cards: [
                  NumCard(label: tr('Visits'), value: Fmt.n(t['sessions'].number), change: ChangePill(now: t['sessions'].number, before: b['sessions'].number),
                      sub: d['ga4'].map['state'] == 'not_connected' ? tr('Google Analytics not connected') : _beforeNow(b['sessions'].number, t['sessions'].number, (v) => Fmt.n(v))),
                  NumCard(label: tr(ga4short('Leads', d)), value: Fmt.n(t['leads'].number), change: ChangePill(now: t['leads'].number, before: b['leads'].number)),
                  NumCard(label: tr(ga4short('Lead rate', d)), value: sharePct(t['rate'].number),
                      change: ChangePill(now: t['rate'].number == null ? null : t['rate'].number! * 100, before: b['rate'].number == null ? null : b['rate'].number! * 100, unit: 'pts')),
                  NumCard(label: tr('Google clicks'), value: Fmt.n(t['clicks'].number), change: ChangePill(now: t['clicks'].number, before: b['clicks'].number),
                      sub: d['gsc'].map['state'] == 'not_connected' ? tr('Search Console not connected') : null),
                  NumCard(label: tr('Position'), value: dec1(t['position'].number), change: ChangePill(now: t['position'].number, before: b['position'].number, unit: 'places')),
                  NumCard(label: tr('AI visits'), value: Fmt.n(t['ai'].number), change: ChangePill(now: t['ai'].number, before: b['ai'].number)),
                ]),
                SwitchChart(lines: [
                  dayLine(tr('Visits'), d['days'].list, 'sessions', before: d['days_before'].list, period: d['periods'].map['ga4'] is Map ? d['periods'].map['ga4'].map : d['period'].map),
                  dayLine(tr('Google clicks'), d['days'].list, 'clicks', before: d['days_before'].list, period: d['periods'].map['gsc'] is Map ? d['periods'].map['gsc'].map : d['period'].map),
                ]),
                DetailList(
                  title: tr('Searches that bring it'), total: d['queries_total'].integer, empty: 'No searches in this period.',
                  more: d['addresses'].list.isEmpty ? null : tr('See all'),
                  onMore: () => context.go(Uri(path: '/more/search', queryParameters: {'tab': 'overview', 'page': '${d['addresses'].list.first}'}).toString()),
                  rows: [
                    for (final r in d['queries'].list.map((e) => e.map))
                      RowTile(
                        title: Text('${r['query']}'),
                        sub: Text('${tr('Impressions')} ${Fmt.n(r['impressions'].number)} · ${tr('Position')} ${dec1(r['position'].number)}'),
                        trailing: BigNumber(Fmt.n(r['clicks'].number), muted: true),
                        onTap: () => context.push(Uri(path: '/search/detail', queryParameters: {'dim': 'query', 'value': '${r['query']}'}).toString()),
                      ),
                  ],
                ),
                DetailList(
                  title: tr('Where AI visits come from'), total: d['ai_sources_total'].integer, empty: 'No AI visits in this period.',
                  more: tr('See all'), onMore: () => context.go('/more/ai'),
                  rows: [
                    for (final r in d['ai_sources'].list.map((e) => e.map))
                      RowTile(
                        leading: '${r['source']}'.contains('.') ? DomainLogo('${r['source']}', size: 18) : null,
                        title: Text('${r['source']}'),
                        trailing: BigNumber(Fmt.n(r['sessions'].number), muted: true, change: _changeCell(r['change'].number)),
                      ),
                  ],
                ),
              ],
            );
          },
        );
  }
}
