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
import 'ai_common.dart';
import 'settings_screen.dart';

/// Settings → Sites (settings-live.js sitesTab, keyEventsCard; mockup.js addSitePanel and the site setup checklist).

const _sources = [('gsc', 'Search Console'), ('ga4', 'GA4'), ('clarity', 'Clarity'), ('bing', 'Bing Webmaster'), ('yandex', 'Yandex Webmaster')];

/// One source's word for a site (sourceWord): Not used, Failing, the day its data reaches, Connected, Waiting, Not set up.
(String, Tone) sourceWord(Map<String, Object?> src, int siteId, String source) {
  final r = src['site_sources'].list.map((e) => e.map).where((x) => x['site_id'] == siteId && x['source'] == source).firstOrNull;
  if (r.map['not_used'] == true) return (tr('Not used'), Tone.sec);
  if (r.map['last_error'] != null) return (tr('Failing'), Tone.crit);
  if (r.map['last_ok_at'] != null && r.map['data_through'] != null) return (shortDayOf(r!['data_through']), Tone.good);
  if (r.map['last_ok_at'] != null) return (tr('Connected'), Tone.good);
  final set = source == 'clarity'
      ? r.map['has_secret'] == true
      : source == 'gsc' || source == 'ga4'
          ? r.map['connection_id'] != null && r.map['property'] != null
          : src['keys'].list.any((k) => k.map['id'] == source && k.map['connected'] == true);
  return (tr(set ? 'Waiting for data' : 'Not set up'), Tone.sec);
}

/// Refresh data for one site, followed until its reads end.
Future<void> collectSite(BuildContext context, WidgetRef ref, int siteId) async {
  try {
    final a = asMap(await Api.instance.post('sites/$siteId/collect', {}));
    final ids = [for (final j in a['jobs'].list) ?j.map['id'].integer];
    if (!context.mounted) return;
    toast(context, tr(a['started'].list.isNotEmpty || ids.isNotEmpty ? 'Reading the latest data…' : "Nothing to read: connect a data source, or it's already running."));
    if (ids.isNotEmpty) {
      await for (final _ in poll('collect-jobs', query: {'ids': ids.join(',')}, done: (x) => asMap(x)['jobs'].list.every((j) => const ['done', 'dead', 'waiting'].contains(j.map['status'])))) {}
      forgetAll(ref);
      if (context.mounted) toast(context, tr('Up to date'));
    }
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
  }
}

class SitesTab extends ConsumerWidget {
  const SitesTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final admin = ref.watch(accessProvider).canAdmin();
    return RefreshIndicator(
      onRefresh: () => reload(ref, sourcesReq),
      child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 28), children: [
        Loaded(sourcesReq, data: (raw) {
          final src = raw.map;
          final sites = src['sites'].list.map((e) => e.map).toList();
          if (sites.isEmpty) {
            return Empty(tr('No site yet'), detail: tr('Add a site to see its data.'), icon: LucideIcons.globe, action: admin ? tr('Add a site') : null, onAction: () => context.push('/settings/add-site'));
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Your sites'), trailing: admin ? Padding(padding: const EdgeInsets.only(right: 10), child: FilledButton.icon(onPressed: () => context.push('/settings/add-site'), icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add a site')))) : null), // 16 from the edge, as the page's other margins
            const SizedBox(height: 6),
            for (final s in sites)
              Panel(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    DomainLogo('${s['host']}', size: 22, them: false),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${s['host']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15), textDirection: TextDirection.ltr)),
                  ]),
                  const SizedBox(height: 8),
                  for (final (id, name) in _sources)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(child: Text(tr(name), style: TextStyle(color: c.text2, fontSize: 13))),
                        Builder(builder: (_) {
                          final (w, t) = sourceWord(src, s['id'].integer!, id);
                          return Semantics(label: t == Tone.good && w != tr('Connected') ? '${tr(name)}: ${tr('Data through')} $w' : null, child: StatusPill(w, tone: t));
                        }),
                      ]),
                    ),
                  Wrap(spacing: 8, children: [
                    TextButton(onPressed: () => context.push('/settings/site/${s['id']}/setup'), child: Text(tr('Set up'))),
                    TextButton.icon(onPressed: () => collectSite(context, ref, s['id'].integer!), icon: const Icon(LucideIcons.refreshCw, size: 15), label: Text(tr('Refresh data'))),
                  ]),
                ]),
              ),
            KeyEventsCard(src: src),
          ]);
        }),
      ]),
    );
  }
}

// ---- Leads from Google Analytics: which key events are real enquiries ------------------------------------------------------

class KeyEventsCard extends ConsumerWidget {
  const KeyEventsCard({super.key, required this.src});
  final Map<String, Object?> src;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final rows = src['site_sources'].list.map((e) => e.map).toList();
    bool gaSet(Object? id) => rows.any((r) => r['site_id'] == id && r['source'] == 'ga4' && r['not_used'] != true && r['connection_id'] != null && r['property'] != null);
    final sites = src['sites'].list.map((e) => e.map).where((s) => gaSet(s['id'])).toList();
    if (sites.isEmpty) return const SizedBox.shrink();
    return Panel(
      margin: const EdgeInsets.fromLTRB(12, 6, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Leads from Google Analytics')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(tr('Tick the key events that are real enquiries'), style: TextStyle(color: c.muted, fontSize: 12.5))),
        NoteLine(tr('Google Analytics counts every key event, such as a booking page view. Until you tick some, screens say Key events, not Leads.')),
        for (final s in sites) _KeyEventsSite(siteId: s['id'].integer!, host: '${s['host']}'),
      ]),
    );
  }
}

class _KeyEventsSite extends ConsumerStatefulWidget {
  const _KeyEventsSite({required this.siteId, required this.host});
  final int siteId;
  final String host;
  @override
  ConsumerState<_KeyEventsSite> createState() => _KeyEventsSiteState();
}

class _KeyEventsSiteState extends ConsumerState<_KeyEventsSite> {
  Set<String>? ticked;
  bool busy = false;
  String error = '';
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final admin = ref.watch(accessProvider).canAdmin();
    final req = Req('ga4/key-events', {'site_id': widget.siteId});
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Loaded(req, blocks: 1, data: (raw) {
        final k = raw.map;
        final events = k['events'].list.map((e) => e.map).toList();
        ticked ??= {for (final e in events) if (e['lead'] == true) '${e['name']}'};
        final other = k['other_hosts'].list.map((e) => '${e.map['host']}').toList();
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(widget.host, style: const TextStyle(fontWeight: FontWeight.w700), textDirection: TextDirection.ltr)),
            if (k['kind'] == 'leads') StatusPill(tr('Leads picked'), tone: Tone.good) else if (events.isNotEmpty) StatusPill(tr('Counting every key event')),
          ]),
          if (other.isNotEmpty) NoteLine(trf('This Google Analytics property also records {hosts}: check its data streams. Those visits are left out.', {'hosts': other.join(', ')}), tone: Tone.warn, padding: const EdgeInsets.only(top: 6)),
          if ((k['reread_days'].number ?? 0) > 0) NoteLine(trf('History still being read: {n} days left. Until then, leads on those days show as 0.', {'n': Fmt.n(k['reread_days'].number)}), tone: Tone.warn, padding: const EdgeInsets.only(top: 6)),
          if (events.isEmpty)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('No key event read yet. They appear here once Google Analytics has been read again.'), style: TextStyle(color: c.muted, fontSize: 13)))
          else ...[
            for (final e in events)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: ticked!.contains('${e['name']}'),
                onChanged: admin ? (v) => setState(() => v == true ? ticked!.add('${e['name']}') : ticked!.remove('${e['name']}')) : null,
                title: Text('${e['name']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 13.5)),
                subtitle: Text([
                  if (e['key_events'] != null) '${Fmt.n(e['key_events'].number)} ${tr('in 12 months')}',
                  if (e['last_day'] != null) '${tr('last')} ${shortDayOf(e['last_day'])}',
                ].join(' · ')),
              ),
            if (admin)
              Row(children: [
                FilledButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() {
                            busy = true;
                            error = '';
                          });
                          try {
                            await Api.instance.put('ga4/key-events', {'site_id': widget.siteId, 'names': ticked!.toList()});
                            forgetAll(ref);
                            if (context.mounted) toast(context, tr(ticked!.isNotEmpty ? 'Saved: these key events are your leads' : 'Saved: every key event is counted, as Key events'));
                          } on ApiError catch (x) {
                            error = tr(x.message);
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(tr('Save')),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('Ticked: counts as a lead. Past days change too.'), style: TextStyle(color: c.muted, fontSize: 12))),
              ]),
            if (error.isNotEmpty) NoteLine(error, tone: Tone.crit, padding: const EdgeInsets.only(top: 6)),
          ],
        ]);
      }),
    );
  }
}

// ---- Add a site --------------------------------------------------------------------------------------------------------------

class AddSitePage extends ConsumerStatefulWidget {
  const AddSitePage({super.key});
  @override
  ConsumerState<AddSitePage> createState() => _AddSitePageState();
}

class _AddSitePageState extends ConsumerState<AddSitePage> {
  final address = TextEditingController();
  String kind = 'own';
  int? owner;
  bool busy = false;
  String error = '';

  Future<void> add() async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      if (kind == 'competitor') {
        if (owner == null) throw ApiError('Add your own website first, then its competitors.');
        if (address.text.trim().isEmpty) throw ApiError("Type the website's address.");
        await Api.instance.post('competitors', {'site_id': owner, 'address': address.text.trim()});
      } else {
        await Api.instance.post('sites', {'address': address.text.trim(), 'kind': 'own'});
      }
      await ref.read(sessionProvider.notifier).refreshBoot();
      forgetAll(ref);
      if (!mounted) return;
      toast(context, tr('Site added'));
      leave(context);
    } on ApiError catch (e) {
      setState(() => error = tr(e.message));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    owner ??= ref.read(siteProvider) ?? sites.firstOrNull?.id;
    return SubPage(
      title: tr('Add a site'),
      bottom: FilledButton(onPressed: busy ? null : add, child: Text(tr('Add'))),
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Yours, or a competitor to watch'), style: TextStyle(color: c.muted)),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Address'),
              child: TextField(controller: address, autofocus: true, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(hintText: 'https://', errorText: error.isEmpty ? null : error, errorMaxLines: 3)),
            ),
            Text(tr('Whose site?'), style: TextStyle(fontWeight: FontWeight.w600, color: c.text2)),
            RadioGroup<String>(
              groupValue: kind,
              onChanged: (v) => setState(() => kind = v ?? 'own'),
              child: Column(children: [
                RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'own', title: Text(tr('My site'))),
                RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'competitor', title: Text(tr('A competitor'))),
              ]),
            ),
            if (kind == 'competitor')
              sites.isEmpty
                  ? NoteLine(tr('Add your own website first, then its competitors.'), padding: EdgeInsets.zero)
                  : LabeledField(
                      label: tr('Competitor of which site?'),
                      child: DropdownButtonFormField<int>(
                        initialValue: owner,
                        items: [for (final s in sites) DropdownMenuItem(value: s.id, child: Text(s.host))],
                        onChanged: (v) => setState(() => owner = v),
                      ),
                    ),
            NoteLine(tr('Only your own sites go in the links checker.'), padding: const EdgeInsets.only(top: 6)),
          ]),
        ),
      ],
    );
  }
}

// ---- A site's setup checklist -------------------------------------------------------------------------------------------------

class SiteSetupPage extends ConsumerStatefulWidget {
  const SiteSetupPage({super.key, required this.siteId});
  final int siteId;
  @override
  ConsumerState<SiteSetupPage> createState() => _SiteSetupPageState();
}

class _SiteSetupPageState extends ConsumerState<SiteSetupPage> {
  Map<String, bool>? facts;
  List<String>? notUsed;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final id = widget.siteId;
      final r = await Future.wait([
        Api.instance.get('links/sites'),
        Api.instance.get('competitors', query: {'site_id': id}),
        Api.instance.get('competitors/suggestions', query: {'site_id': id}),
        Api.instance.get('health/sites/$id/audits'),
      ]);
      final site = asMap(r[0])['sites'].list.map((e) => e.map).where((s) => s['id'] == id).firstOrNull;
      setState(() {
        notUsed = site.map['setup_not_used'].list.map((e) => '$e').toList();
        facts = {
          'competitors': asMap(r[1])['competitors'].list.isNotEmpty,
          'keywords': (asMap(r[2])['keywords_total'].number ?? 0) > 0,
          'checks': asMap(r[3])['audits'].list.isNotEmpty,
        };
      });
    } on ApiError catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<void> setNotUsed(String id, bool on) async {
    final next = [...notUsed!.where((x) => x != id), if (on) id];
    setState(() => notUsed = next);
    final ok = await act(context, () => Api.instance.patch('links/sites/${widget.siteId}', {'setup_not_used': next}));
    if (ok) {
      await reload(ref, sourcesReq);
    } else {
      load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final host = ref.watch(bootProvider)?.sites.where((s) => s.id == widget.siteId).firstOrNull?.host ?? '';
    final admin = ref.watch(accessProvider).canAdmin();
    return SubPage(
      title: '${tr('Set up')} $host',
      onRefresh: load,
      bottom: FilledButton(onPressed: () => leave(context), child: Text(tr('Done for now'))),
      children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(tr('Any order, any time. Missing one? Choose Not used: no alert.'), style: TextStyle(color: c.text2))),
        if (error != null) Failed(ApiError(error!), onRetry: load),
        if (facts == null && error == null) const Loading(blocks: 3),
        if (facts != null)
          Loaded(sourcesReq, data: (raw) {
            final src = raw.map;
            final rows = src['site_sources'].list.map((e) => e.map).toList();
            bool linked(String source) => rows.any((r) => r['site_id'] == widget.siteId && r['source'] == source && r['not_used'] != true && (source == 'clarity' ? r['has_secret'] == true : r['connection_id'] != null && r['property'] != null));
            final steps = [
              ('site', 'Add a site', null, true, ''),
              ('google', 'Connect Google', 'Clicks, positions and visits', linked('gsc') || linked('ga4'), 'Connect'),
              ('keywords', 'Add keywords', 'The list to follow', facts!['keywords']!, 'Add'),
              ('competitors', 'Add competitors', 'Who to compare with', facts!['competitors']!, 'Find'),
              ('clarity', 'Connect Clarity', 'Sessions and scroll depth', linked('clarity'), 'Connect'),
              ('checks', 'Run the first health test', 'No score until the first test', facts!['checks']!, 'Open'),
            ];
            final done = steps.where((s) => s.$4 || notUsed!.contains(s.$1)).length;
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(trf('{done} of {all} done', {'done': done, 'all': steps.length}), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ShareBar(done / steps.length * 100),
                ]),
              ),
              GrowingList<(String, String, String?, bool, String)>(
                items: steps,
                row: (ctx, s, _) {
                  final skipped = s.$1 != 'site' && notUsed!.contains(s.$1);
                  return RowTile(
                    leading: Icon(s.$4 || skipped ? LucideIcons.circleCheck : LucideIcons.circle, color: s.$4 || skipped ? c.up : c.muted, size: 22),
                    title: Text(tr(s.$2)),
                    sub: s.$3 == null ? null : Text(tr(s.$3!)),
                    trailing: s.$1 == 'site'
                        ? StatusPill(tr('Added'), tone: Tone.good)
                        : s.$4
                            ? StatusPill(doneWord(), tone: Tone.good)
                            : null,
                    below: s.$1 == 'site' || s.$4
                        ? null
                        : Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            OutlinedButton(
                              onPressed: () {
                                ref.read(siteProvider.notifier).set(widget.siteId);
                                switch (s.$1) {
                                  case 'google' || 'clarity':
                                    ctx.push('/settings/connection/${s.$1}');
                                  case 'keywords':
                                    ctx.go('/keywords');
                                  case 'competitors':
                                    ctx.go('/competitors');
                                  default:
                                    ctx.go('/more/pages?tab=health');
                                }
                              },
                              child: Text(tr(s.$5)),
                            ),
                            if (admin)
                              Row(mainAxisSize: MainAxisSize.min, children: [
                                Checkbox(value: skipped, onChanged: (v) => setNotUsed(s.$1, v == true), semanticLabel: '${tr('Not used')}: ${tr(s.$2)}'),
                                Text(tr('Not used')),
                              ]),
                          ]),
                  );
                },
              ),
            ]);
          }),
      ],
    );
  }
}
