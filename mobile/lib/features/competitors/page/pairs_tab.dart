import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../comp_common.dart';
import 'compare.dart';
import 'e_pair_form.dart';
import 'e_pairs_common.dart';

/// A competitor's page → Page vs page: my pages beside theirs, furthest behind first (comp-pairs.js listBody, with the
/// competitor fixed). Chips filter by who's ahead; Sort orders by my page or a position; tap opens the comparison.
class PairsTab extends ConsumerStatefulWidget {
  const PairsTab(this.comp, {super.key});
  final CompRef comp;
  @override
  ConsumerState<PairsTab> createState() => _PairsTabState();
}

class _PairsTabState extends ConsumerState<PairsTab> {
  static const _findFrom = 11; // a search box from this many rows, as on the web
  String? _verdict; // null until the list is in: it opens on "They're ahead" when there are any
  String _q = '';
  SortState _sort = const SortState('usual', true);
  Timer? _watch;
  DateTime? _watchStarted;
  bool _expired = false;

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }

  /// While a page is being read, look again every 2 s for a minute (the web's keepWatching).
  void _keepWatching(List<J> pairs) {
    final waiting = pairs.any((p) => isWaiting(p['my_state'].str) || isWaiting(p['their_state'].str));
    if (!waiting) {
      _watch?.cancel();
      _watch = null;
      _watchStarted = null;
      if (_expired) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? setState(() => _expired = false) : null);
      return;
    }
    if (_watch != null || _expired) return;
    _watchStarted ??= DateTime.now();
    _watch = Timer(const Duration(seconds: 2), () async {
      _watch = null;
      if (!mounted) return;
      if (DateTime.now().difference(_watchStarted!) > const Duration(seconds: 60)) {
        setState(() => _expired = true);
        return;
      }
      await reload(ref, pairsReq(widget.comp));
    });
  }

  Future<void> _open(J p) async {
    await context.push('/competitors/${widget.comp.id}/pairs/${p['id']}?site=${widget.comp.siteId}');
    if (mounted) ref.invalidate(apiGet(pairsReq(widget.comp)));
  }

  Future<void> _add(String host) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final r = await openPairForm(context, comp: widget.comp, competitorHost: host);
    if (r == null || !mounted) return;
    toastVia(messenger, tr("Pair added. Rankings won't replace it."));
    ref.invalidate(apiGet(pairsReq(widget.comp)));
    if (r.id != null) await _open({'id': r.id});
  }

  @override
  Widget build(BuildContext context) {
    final req = pairsReq(widget.comp);
    final profile = jo(ref.watch(apiGet(profileReq(widget.comp))).value);
    final host = profile['host'].str ?? '';
    final canEdit = ref.watch(accessProvider).canEdit('competitors');
    return RefreshIndicator(
      onRefresh: () => reload(ref, req),
      child: Loaded(req, data: (data) {
        final pairs = [for (final p in jo(data)['pairs'].l) p.o];
        _keepWatching(pairs);
        return ListView(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          physics: const AlwaysScrollableScrollPhysics(),
          children: _body(pairs, host.isNotEmpty ? host : (pairs.isEmpty ? '' : pairs.first['competitor'].str ?? ''), canEdit),
        );
      }),
    );
  }

  List<Widget> _body(List<J> pairs, String host, bool canEdit) {
    final c = C.of(context);
    final addButton = canEdit
        ? Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: OutlinedButton.icon(onPressed: () => _add(host), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add a pair'))),
          )
        : const SizedBox.shrink();
    if (pairs.isEmpty) {
      return [
        Empty(tr('No pairs yet'), detail: '${tr('Add one by hand.')} ${tr('Pairs appear once a competitor ranks for the same keywords as you.')}', icon: LucideIcons.columns3,
            action: canEdit ? tr('Add a pair') : null, onAction: canEdit ? () => _add(host) : null),
      ];
    }
    final counts = {'behind': 0, 'ahead': 0, 'level': 0, 'none': 0};
    for (final p in pairs) {
      counts[verdictOf(p).kind] = counts[verdictOf(p).kind]! + 1;
    }
    final verdict = _verdict ?? (counts['behind']! > 0 ? 'behind' : 'all');
    final q = _q.toLowerCase();
    bool found(J p) =>
        q.isEmpty ||
        [p['my_url'], p['my_title'], p['competitor'], p['their_url'], ...p['ranking'].o['keywords'].l.map((k) => k.o['keyword'])].any((x) => '${x ?? ''}'.toLowerCase().contains(q));
    var shown = pairs.where(found).where((p) => verdict == 'all' || verdictOf(p).kind == verdict).toList();
    shown = _sorted(shown);

    // A competitor none of whose pages can be read is said once, not on every row.
    final read = pairs.where((p) => p['their_facts'] != null).length;
    final lastState = pairs.map((p) => p['their_state'].str).where((s) => s != null && !isWaiting(s) && s != 'read').firstOrNull;
    final rivalNote = read == 0 && lastState != null
        ? QuietNote(trf(lastState == 'robots' || lastState == 'blocked' ? '{host} blocks reading: rankings only.' : "{host} couldn't be read this time: rankings only.", {'host': host}))
        : null;
    final reading = <String>{
      for (final p in shown) ...[if (isWaiting(p['my_state'].str)) p['my_url'].str ?? '', if (isWaiting(p['their_state'].str)) p['their_url'].str ?? ''],
    };

    return [
      ChipRow(
        items: [
          ChipItem('all', tr('All'), count: pairs.length),
          ChipItem('behind', tr("They're ahead"), count: counts['behind']),
          ChipItem('ahead', tr("You're ahead"), count: counts['ahead']),
          if (counts['level']! > 0) ChipItem('level', tr('Even'), count: counts['level']),
        ],
        selected: verdict,
        onSelect: (v) => setState(() => _verdict = v),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Row(children: [
          if (pairs.length >= _findFrom || _q.isNotEmpty) ...[
            Expanded(child: SearchField(hint: tr('Search pages and keywords'), onChanged: (v) => setState(() => _q = v.trim()))),
            const SizedBox(width: 8),
          ] else
            Expanded(child: Text(tr('Your pages beside the competitor page ranking with them most, furthest behind first. Pairs you change stay.'), style: TextStyle(fontSize: 12.5, color: c.text2))),
          if (pairs.length < _findFrom && _q.isEmpty) const SizedBox(width: 8),
          SortButton(
            options: const [
              SortOption('usual', 'Furthest behind first'),
              SortOption('page', 'My page', descending: false),
              SortOption('mine', 'You', descending: false),
              SortOption('theirs', 'Them', descending: false),
            ],
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
          ),
        ]),
      ),
      ?rivalNote,
      if (reading.isNotEmpty && !_expired)
        QuietNote(trf(reading.length == 1 ? 'Reading {n} page…' : 'Reading {n} pages…', {'n': Fmt.n(reading.length)}), icon: LucideIcons.refreshCw),
      if (shown.isEmpty)
        Empty(tr('Nothing here'), detail: tr(_q.isNotEmpty ? 'No pair matches this search.' : 'No pair matches this filter.'))
      else
        GrowingList<J>(items: shown, row: (context, p, _) => _row(p)),
      addButton,
    ];
  }

  List<J> _sorted(List<J> list) {
    final usual = [...list]..sort((a, b) {
        final d = pressure(b).compareTo(pressure(a));
        return d != 0 ? d : (a['my_url'].str ?? '').compareTo(b['my_url'].str ?? '');
      });
    if (_sort.id == 'usual') return _sort.descending ? usual : usual.reversed.toList();
    Object? value(J p) => switch (_sort.id) {
          'page' => pathOf(p['my_url'].str),
          'mine' => leadKeyword(p)?.keyword['my_position'].number,
          _ => leadKeyword(p)?.keyword['their_position'].number,
        };
    final dir = _sort.descending ? -1 : 1;
    return usual
      ..sort((a, b) {
        final x = value(a), y = value(b);
        if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0); // not in the results always last
        return (x is num ? x.compareTo(y as num) : '$x'.compareTo('$y')) * dir;
      });
  }

  Widget _row(J p) {
    final c = C.of(context);
    final lead = leadKeyword(p);
    final k = lead?.keyword;
    final waiting = isWaiting(p['my_state'].str) || isWaiting(p['their_state'].str);
    final title = (p['my_title'].str ?? '').isNotEmpty ? p['my_title'].str! : pathOf(p['my_url'].str);
    Widget pos(bool you) {
      final v = k?[you ? 'my_position' : 'their_position'].number;
      return Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(tr(you ? 'You' : 'Them'), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: you ? c.blueText : c.themText)),
        Text(k == null ? '—' : posWords(v, k['depth'].number),
            style: TextStyle(fontSize: v == null ? 15 : 19, fontWeight: FontWeight.w700, color: v == null ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
      ]);
    }

    return RowTile(
      onTap: () => _open(p),
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SideValue(you: true, child: Text(pathOf(p['my_url'].str), maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(height: 2),
        SideValue(you: false, child: Text(pathOf(p['their_url'].str), maxLines: 1, overflow: TextOverflow.ellipsis)),
      ]),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [pos(true), const SizedBox(width: 12), pos(false)]),
      below: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        VerdictBadge(verdictOf(p)),
        if (k != null)
          Text(
            '“${k['keyword'].str}”${lead!.rest > 0 ? '  + ${Fmt.n(lead.rest)} ${tr('more')}' : ''}',
            style: TextStyle(fontSize: 12.5, color: c.text2),
          )
        else
          Text(tr('None'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        if (p['source'] == 'manual') SmallTag(tr('Your choice'), you: true),
        if (waiting) StateBadge('not_read', expired: _expired),
      ]),
    );
  }
}
