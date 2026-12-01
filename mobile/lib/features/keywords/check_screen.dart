import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'kw_common.dart';
import 'kw_places.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';
import 'positions_screen.dart' show fold;

/// Keywords → Check any keyword (the web's comp-probe.js): type keywords, check them (the cost is shown first, nothing
/// searches by itself), and see which competitors rank for each and where you are. These stay out of your keyword list
/// until Track. GET keyword-check, POST keyword-check/keywords | estimate | run, track, DELETE + restore.
class CheckScreen extends ConsumerStatefulWidget {
  const CheckScreen({super.key});
  @override
  ConsumerState<CheckScreen> createState() => _CheckScreenState();
}

const _engineNames = {'google': 'Google', 'bing': 'Bing', 'duckduckgo': 'DuckDuckGo', 'yandex': 'Yandex'};

class _CheckScreenState extends ConsumerState<CheckScreen> with AutomaticKeepAliveClientMixin {
  final _words = TextEditingController();
  String _country = '', _language = '', _q = '';
  String? _addError;
  bool _adding = false, _following = false;
  SortState? _sort;
  int? _formSite;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  Req _req(int site) => Req('keyword-check', {'site_id': site});
  static bool _busy(Map<String, Object?> run) => run['status'] == 'queued' || run['status'] == 'running';
  static String _many(num n, String one, String other, [Map<String, Object?> v = const {}]) => trf((Words.lang == 'fr' ? n < 2 : n == 1) ? one : other, {'n': Fmt.n(n), ...v});

  /// While a check runs, the list follows it until it ends.
  Future<void> _follow(int site) async {
    if (_following) return;
    _following = true;
    try {
      await for (final _ in poll('keyword-check', query: {'site_id': site}, first: const Duration(seconds: 2), slowest: const Duration(seconds: 10), most: const Duration(minutes: 30), done: (a) => !_busy(a['run'].map))) {
        if (!mounted) return;
        await reload(ref, _req(site));
      }
      ref.read(kwChangedProvider.notifier).bump();
    } catch (_) {/* the list shows its own error */} finally {
      _following = false;
    }
  }

  Future<void> _check(int site, List<int>? only) async {
    Object? e;
    try {
      e = await Api.instance.post('keyword-check/estimate', {'site_id': site, 'only': ?only});
    } on ApiError catch (err) {
      if (mounted) toast(context, tr(err.message));
      return;
    }
    if (!mounted) return;
    final est = e.map;
    final searches = est['searches'].integer ?? 0, recent = est['recent'].integer ?? 0, hours = est['hours'].integer ?? 12;
    if (searches == 0 && recent > 0) {
      toast(context, '${tr('Nothing to check now.')} ${_many(recent, 'Checked in the last {hours} hours: no search spent.', 'All checked in the last {hours} hours: no search spent.', {'hours': Fmt.n(hours)})}');
      return;
    }
    final tools = est['tools'].list.map((x) => '${x.map['tool']} ${x.map['free_left'] == null ? tr('no limit') : trf('{n} left', {'n': Fmt.n(x.map['free_left'].number)})}').join(' · ');
    final canNow = est['can_now'].integer ?? 0;
    final ok = await confirmSpend(
      context,
      title: _many(searches, 'Check {n} keyword on {engine}?', 'Check {n} keywords on {engine}?', {'engine': _engineNames[est['engine']] ?? '${est['engine']}'}),
      lines: [
        _many(searches, '{n} search, free checks only.', '{n} searches, free checks only.'),
        tools.isEmpty ? tr('No search tool connected.') : '${tr('Free checks:')} $tools',
        if (recent > 0) _many(recent, '{n} keyword skipped: checked in the last {hours} hours.', '{n} keywords skipped: checked in the last {hours} hours.', {'hours': Fmt.n(hours)}),
        if (canNow < searches) trf('Only {n} can be checked now; the rest wait for free checks.', {'n': Fmt.n(canNow)}),
      ],
      confirm: 'Check them',
    );
    if (!ok || !mounted || canNow == 0) return;
    try {
      await Api.instance.post('keyword-check/run', {'site_id': site, 'only': ?only});
      await reload(ref, _req(site));
      _follow(site);
    } on ApiError catch (err) {
      final m = RegExp(r'^(All c|C)hecked in the last (\d+) hours: no search spent\.$').firstMatch(err.message);
      if (mounted) {
        toast(context, m == null ? tr(err.message) : trf(m.group(1) == 'C' ? 'Checked in the last {hours} hours: no search spent.' : 'All checked in the last {hours} hours: no search spent.', {'hours': m.group(2)}));
      }
    }
  }

  Future<void> _add(int site) async {
    if (_words.text.trim().isEmpty) {
      setState(() => _addError = tr('Type at least one keyword, one on each line.'));
      return;
    }
    setState(() {
      _adding = true;
      _addError = null;
    });
    try {
      final Object? a = await Api.instance.post('keyword-check/keywords', {'site_id': site, 'keywords': _words.text, 'country': _country, 'language': _language});
      _words.clear();
      await reload(ref, _req(site));
      final added = a.map['added'].integer ?? 0, already = a.map['already'].integer ?? 0;
      if (mounted) toast(context, already > 0 ? trf('{added} added, {already} already there.', {'added': Fmt.n(added), 'already': Fmt.n(already)}) : _many(added, '{n} keyword added.', '{n} keywords added.'));
    } on ApiError catch (e) {
      setState(() => _addError = tr(e.message));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _track(int site, Map<String, Object?> k) async {
    try {
      await Api.instance.post('keyword-check/keywords/${k['id']}/track', {'site_id': site});
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      return;
    }
    await reload(ref, _req(site));
    ref.invalidate(apiGet(rankingsReq));
    ref.read(kwChangedProvider.notifier).bump();
    if (mounted) toast(context, trf('“{k}” is now tracked. Refresh checks it from now on.', {'k': k['keyword']}));
  }

  /// Removed at once, with Undo that puts it back in its place. Its checks are kept either way.
  Future<void> _remove(int site, Map<String, Object?> k) async {
    Object? a;
    try {
      a = await Api.instance.delete('keyword-check/keywords/${k['id']}', query: {'site_id': site});
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      return;
    }
    await reload(ref, _req(site));
    if (!mounted) return;
    toast(context, trf('“{k}” removed.', {'k': k['keyword']}), action: tr('Undo'), onAction: () async {
      try {
        await Api.instance.post('keyword-check/keywords/${k['id']}/restore', {'site_id': site, 'place': a.map['undo'].map['place']});
      } on ApiError catch (e) {
        if (mounted) toast(context, tr(e.message));
      }
      if (mounted) await reload(ref, _req(site));
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final site = workingSite(ref);
    if (site == null) return ListView(children: [Empty(tr('Add a site first'), detail: tr('Keywords belong to a site.'))]);
    return RefreshIndicator(
      onRefresh: () => reload(ref, _req(site)),
      child: ListView(padding: const EdgeInsets.only(top: 4, bottom: 24), children: [
        const SiteChip(),
        Loaded(_req(site), blocks: 3, data: (d) => _body(context, site, d.map)),
      ]),
    );
  }

  Widget _body(BuildContext context, int site, Map<String, Object?> d) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final list = [for (final k in d['keywords'].list) k.map];
    final run = d['run'].map;
    if (_busy(run) && !_following) Future.microtask(() => _follow(site));
    if (_formSite != site) {
      _formSite = site;
      _country = (d['country'].str ?? '').toUpperCase();
      _language = d['language'].str ?? '';
    }
    final checked = list.where((k) => k['checked'] == true).toList();
    num best(Map<String, Object?> k) => k['competitors'].list.fold<num>(99, (m, x) => (x.map['position'].number ?? 99) < m ? x.map['position'].number! : m);
    final behind = checked.where((k) => k['competitors'].list.isNotEmpty && (k['me'] == null || best(k) < (k['me'].map['position'].number ?? 99))).length;
    final mine = checked.where((k) => k['me'] != null).length;
    final lead = checked.where((k) => k['me'] != null && (k['competitors'].list.isEmpty || (k['me'].map['position'].number ?? 99) < best(k))).length;
    final q = fold(_q.trim());
    var found = list.where((k) => q.isEmpty || fold(k['keyword'].str ?? '').contains(q)).toList();
    final s = _sort;
    if (s != null) {
      Object? value(Map<String, Object?> k) => switch (s.id) {
            'keyword' => (k['keyword'].str ?? '').toLowerCase(),
            'me' => k['me'].map['position'].number,
            _ => k['checked'] == true ? k['competitors'].list.length : null,
          };
      found = [...found]..sort((a, b) {
          final x = value(a), y = value(b);
          if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0);
          final r = x is String ? x.compareTo(y as String) : (x as num).compareTo(y as num);
          return s.descending ? -r : r;
        });
    }
    final samePlace = list.length > 1 && {for (final k in list) '${k['country']}|${k['language']}'}.length == 1;
    final sameTool = samePlace && checked.isNotEmpty && {for (final k in checked) k['tool']}.length == 1 && checked.first['tool'] != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (list.isEmpty)
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (i, w) in ['Type a few keywords below', 'Check them: nothing is searched until you confirm', 'See which competitors rank, and where you are'].indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  CircleAvatar(radius: 12, backgroundColor: c.bluePale, child: Text('${i + 1}', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.blueText))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(tr(w))),
                ]),
              ),
          ]),
        )
      else ...[
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(tr('See where your competitors rank for these. Nothing is searched until you confirm.'), style: TextStyle(fontSize: 13, color: c.text2))),
        if (access.canSpend())
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: FilledButton.icon(icon: const Icon(LucideIcons.search, size: 16), onPressed: _busy(run) ? null : () => _check(site, null), label: Text(_many(list.length, 'Check {n} keyword', 'Check all {n} keywords'))),
          ),
        _grid(context, [
          (tr('Keywords checked'), Fmt.n(checked.length), '${tr('of')} ${Fmt.n(list.length)}', null),
          (tr('You rank'), checked.isEmpty ? '—' : Fmt.n(mine), '${tr('in the top')} ${Fmt.n(d['depth'].number ?? 10)}', true),
          (tr('A competitor is above you'), checked.isEmpty ? '—' : Fmt.n(behind), tr("or you're not there"), false),
          (tr('You lead'), checked.isEmpty ? '—' : Fmt.n(lead), '', null),
        ]),
      ],
      ..._runLine(context, run, list.length),
      if ((d['competitors_hidden'].integer ?? 0) > 0)
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(_many(d['competitors_hidden'].number!, '{n} competitor hidden: Pages only or Off.', '{n} competitors hidden: Pages only or Off.'), style: TextStyle(fontSize: 12.5, color: c.text2))),
      if (list.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Row(children: [
            if (list.length >= 11 || _q.isNotEmpty) ...[Expanded(child: SearchField(hint: tr('Search keywords'), onChanged: (v) => setState(() => _q = v))), const SizedBox(width: 8)] else const Spacer(),
            SortButton(
              options: const [SortOption('keyword', 'Keyword', descending: false), SortOption('me', 'You', descending: false), SortOption('rivals', 'Competitors ranking')],
              value: _sort ?? const SortState('', false),
              onChanged: (v) => setState(() => _sort = v),
            ),
          ]),
        ),
      if (samePlace)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Row(children: [
            Text('${tr('All rows:')} ', style: TextStyle(fontSize: 12.5, color: c.text2)),
            if ((list.first['country'].str ?? '').isNotEmpty) Flag(list.first['country'].str),
            Text(' ${[if ((list.first['country'].str ?? '').isEmpty) tr('Any country'), if ((list.first['language'].str ?? '').isNotEmpty) languageName(list.first['language'].str), if (sameTool) checked.first['tool'].str].join(' · ')}', style: TextStyle(fontSize: 12.5, color: c.text2)),
          ]),
        ),
      if (list.isNotEmpty && found.isEmpty) Empty(tr('No keyword matches.'), detail: _q.trim()),
      if (found.isNotEmpty)
        GrowingList<Map<String, Object?>>(items: found, row: (context, k, i) => _row(context, site, k, d, samePlace, sameTool, _busy(run), access.canSpend(), access.canEdit('competitors'), access.canEdit('keywords'))),
      _form(context, site, list.isEmpty, access.canEdit('competitors')),
    ]);
  }

  Widget _grid(BuildContext context, List<(String, String, String, bool?)> cells) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        childAspectRatio: 1.75,
        children: [
          for (final x in cells)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
              decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(x.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: x.$4 == null ? c.text2 : (x.$4! ? c.blueText : c.themText), fontWeight: FontWeight.w600)),
                Text(x.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
                if (x.$3.isNotEmpty) Text(x.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
              ]),
            ),
        ],
      ),
    );
  }

  List<Widget> _runLine(BuildContext context, Map<String, Object?> run, int total) {
    if (run.isEmpty) return const [];
    final c = C.of(context);
    Widget pad(Widget w) => Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: w);
    if (_busy(run)) {
      return [
        pad(NoteLine(trf('Checking: {done} of {total} keywords on {engine}.', {'done': Fmt.n((run['checked'].integer ?? 0) + (run['failed'].integer ?? 0)), 'total': Fmt.n(run['total'].number), 'engine': _engineNames[run['engine']] ?? ''}), icon: LucideIcons.refreshCw)),
      ];
    }
    if (run['status'] == 'waiting') return [pad(NoteLine('${trf('Checked {done} of {total}.', {'done': Fmt.n(run['checked'].number), 'total': Fmt.n(run['total'].number)})} ${tr(run['reason'].str ?? '')}', warn: true))];
    if (run['reason'] != null) return [pad(NoteLine(tr(run['reason'].str!)))];
    if (total == 0) return const [];
    return [Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(trf('Checked {when}, with {tool}.', {'when': Fmt.ago(run['finished_at'].str), 'tool': run['tool'] ?? '—'}), style: TextStyle(fontSize: 12.5, color: c.text2)))];
  }

  Widget _row(BuildContext context, int site, Map<String, Object?> k, Map<String, Object?> d, bool samePlace, bool sameTool, bool running, bool canSpend, bool canEdit, bool canTrack) {
    final c = C.of(context);
    final comps = [for (final x in k['competitors'].list) x.map];
    final me = k['me'].map;
    return RowTile(
      onTap: k['tracked'] == true ? () => context.push('/keywords/keyword/${k['id']}?site_id=$site&engine=${d['engine'] ?? 'google'}') : null,
      title: Row(children: [
        Flexible(child: Text(k['keyword'].str ?? '')),
        if (!samePlace && (k['country'].str ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(left: 5), child: Flag(k['country'].str)),
        if (!samePlace && (k['language'].str ?? '').isNotEmpty) Text(' · ${k['language']}', style: TextStyle(fontSize: 12, color: c.muted, fontWeight: FontWeight.w500)),
      ]),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (k['checked'] != true)
          Text(tr('Not checked'), style: TextStyle(color: c.muted))
        else ...[
          if (comps.isEmpty) Text(trf('None in the top {n}.', {'n': Fmt.n(d['depth'].number ?? 10)}), style: TextStyle(color: c.muted)),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in comps)
              ActionChip(
                visualDensity: VisualDensity.compact,
                avatar: DomainLogo(x['host'].str ?? '', size: 16),
                label: Text('${x['display'] ?? x['host']} #${Fmt.n(x['position'].number)}', style: TextStyle(fontSize: 12.5, color: c.themText, fontWeight: FontWeight.w600)),
                onPressed: x['id'] == null ? null : () => context.push('/competitors/${x['id']}'),
              ),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(children: [
              Text(Fmt.ago(k['checked_at'].str), style: TextStyle(fontSize: 12, color: c.muted)),
              if (!sameTool && k['tool'] != null) Padding(padding: const EdgeInsets.only(left: 6), child: BrandLogo(k['tool'].str!, size: 13)),
            ]),
          ),
        ],
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (k['tracked'] == true)
              Tag(tr('Tracked'), tone: Tone.up, icon: LucideIcons.circleCheck)
            else if (canTrack)
              TextButton.icon(onPressed: () => _track(site, k), icon: const Icon(LucideIcons.listPlus, size: 16), label: Text(tr('Track'))),
            if (canSpend) TextButton.icon(onPressed: running ? null : () => _check(site, [k['id'].integer!]), icon: const Icon(LucideIcons.search, size: 16), label: Text(tr('Refresh'))),
            if (canEdit) IconButton(tooltip: trf('Remove {k}', {'k': k['keyword']}), onPressed: () => _remove(site, k), icon: Icon(LucideIcons.x, size: 18, color: c.muted)),
          ]),
        ),
      ]),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Who(tr('You'), you: true),
        const SizedBox(height: 4),
        BigNumber(me.isNotEmpty ? '#${Fmt.n(me['position'].number)}' : (k['checked'] == true ? '—' : ''), muted: me.isEmpty),
      ]),
    );
  }

  Widget _form(BuildContext context, int site, bool empty, bool canEdit) {
    if (!canEdit) return const SizedBox.shrink();
    final c = C.of(context);
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('Add keywords'), style: Theme.of(context).textTheme.titleMedium),
        Text(tr(empty ? 'No keywords yet: type some to see which competitors rank where.' : 'One per line. Kept apart from your keyword list.'), style: TextStyle(fontSize: 12.5, color: c.text2)),
        const SizedBox(height: 10),
        TextField(controller: _words, minLines: 3, maxLines: 8, decoration: InputDecoration(hintText: tr('running shoes\ntrail running shoes'), labelText: tr('Keywords, one per line'), alignLabelWithHint: true, errorText: _addError)),
        const SizedBox(height: 10),
        CountryField(value: _country, onChanged: (v) => setState(() => _country = v)),
        const SizedBox(height: 10),
        LanguageField(value: _language, onChanged: (v) => setState(() => _language = v)),
        const SizedBox(height: 12),
        FilledButton.icon(icon: const Icon(LucideIcons.plus, size: 16), onPressed: _adding ? null : () => _add(site), label: Text(tr('Add'))),
      ]),
    );
  }
}
