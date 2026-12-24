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
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'ai_common.dart';
import 'settings_screen.dart';

/// Settings → Important domains (settings-live.js domainsTab, indexNowCard): Moz and Cloudflare only ever run on these, from a
/// button; IndexNow tells Bing and other search engines about new pages.

final domainsReq = Req('important-domains');

/// Cloudflare's bucket (">200000") said as "Outside the top 200,000".
String popularityWords(Object? v) {
  final m = RegExp(r'\d[\d,]*').firstMatch('$v');
  if (m == null) return tr('$v');
  final n = Fmt.n(num.parse(m.group(0)!.replaceAll(',', '')));
  return trf('$v'.trim().startsWith('>') ? 'Outside the top {n}' : 'Top {n}', {'n': n});
}

class DomainsTab extends ConsumerStatefulWidget {
  const DomainsTab({super.key});
  @override
  ConsumerState<DomainsTab> createState() => _DomainsTabState();
}

class _DomainsTabState extends ConsumerState<DomainsTab> {
  final field = TextEditingController();
  String q = '', error = '';
  bool busy = false;

  Future<void> run(Future<Object?> Function() call, {String? done}) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await call();
      await reload(ref, domainsReq);
      if (done != null && mounted) toast(context, done);
    } on ApiError catch (e) {
      setState(() => error = tr(e.message));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final admin = access.canAdmin();
    return RefreshIndicator(
      onRefresh: () => reload(ref, domainsReq),
      child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 28), children: [
        Loaded(domainsReq, data: (raw) {
          final d = raw.map;
          final domains = d['domains'].list.map((e) => e.map).toList();
          final waiting = domains.where((x) => x['fetched_at'] == null).length;
          final found = q.isEmpty ? domains : domains.where((x) => '${x['domain']}'.contains(q.toLowerCase())).toList();
          final left = d['rows_left'].integer ?? 0;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr('Important domains')),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Text(d['moz_connected'] == true ? '${Fmt.n(left)} ${tr('of')} ${Fmt.n(d['rows_free'].number)} ${tr('Moz rows left this month')}' : tr("Moz isn't connected"), style: TextStyle(color: c.muted, fontSize: 12.5)),
            ),
            Row(children: [
              Expanded(child: NoteLine(tr('Moz runs only on these domains, and only when you press the button.'))),
              InfoButton(const ['Moz gives few free rows. Results are kept, so a row is never used twice in a month.']),
            ]),
            if (admin)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Row(children: [
                  Expanded(child: TextField(controller: field, autocorrect: false, keyboardType: TextInputType.url, decoration: InputDecoration(hintText: 'example.com', labelText: tr('Add a domain')))),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: busy
                        ? null
                        : () => run(() async {
                              final r = await Api.instance.post('important-domains', {'domain': field.text.trim()});
                              field.clear();
                              return r;
                            }),
                    child: Text(tr('Add')),
                  ),
                ]),
              ),
            if (admin)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  if (access.canSpend())
                    OutlinedButton(
                      onPressed: busy || d['moz_connected'] != true || waiting == 0 || left == 0
                          ? null
                          : () async {
                              final ok = await confirmSpend(context,
                                  title: tr('Get Moz data'),
                                  lines: [tr('Moz runs only on these domains, and only when you press the button.')],
                                  cost: '${Fmt.n(waiting < left ? waiting : left)} ${tr('of')} ${Fmt.n(left)} ${tr('Moz rows left this month')}',
                                  confirm: 'Get Moz data');
                              if (!ok || !context.mounted) return;
                              setState(() => busy = true);
                              try {
                                final a = asMap(await Api.instance.post('important-domains/moz', {}));
                                await reload(ref, domainsReq);
                                if (!context.mounted) return;
                                if (a['error'] != null) {
                                  toast(context, tr('${a['error']}'));
                                } else {
                                  toast(context, '${Fmt.n(a['fetched'].number)} ${tr('domains updated')}${(a['held_back'].number ?? 0) > 0 ? ' · ${Fmt.n(a['held_back'].number)} ${tr('held back: no free rows left')}' : ''}');
                                }
                              } on ApiError catch (e) {
                                if (context.mounted) toast(context, tr(e.message));
                              } finally {
                                if (mounted) setState(() => busy = false);
                              }
                            },
                      child: Text('${tr('Get Moz data')}${waiting > 0 ? ' ($waiting)' : ''}'),
                    ),
                  OutlinedButton(
                    onPressed: busy || d['radar_connected'] != true || domains.isEmpty ? null : () => run(() => Api.instance.post('important-domains/popularity', {}), done: tr('Popularity updated')),
                    child: Text(tr('Get popularity')),
                  ),
                ]),
              ),
            if (error.isNotEmpty) NoteLine(error, tone: Tone.crit),
            if (domains.length > 10) Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 10), child: SearchField(hint: tr('Search domains'), onChanged: (v) => setState(() => q = v))),
            if (found.isEmpty) Empty(tr(domains.isEmpty ? 'No domains yet. Add the ones worth a closer look.' : 'No domain matches.'), icon: LucideIcons.globe),
            GrowingList<Map<String, Object?>>(
              items: found,
              row: (ctx, x, _) {
                String blank(Object? v) => v.number == null ? '—' : Fmt.n(v.number);
                return RowTile(
                  leading: DomainLogo('${x['domain']}', size: 20),
                  title: Text('${x['domain']}', textDirection: TextDirection.ltr),
                  sub: x['domain_authority'] == null && x['linking_domains'] == null && x['external_links'] == null && x['popularity'] == null
                      ? null
                      : Text([
                          '${tr('Moz Domain Authority')} ${blank(x['domain_authority'])}',
                          '${tr('Linking domains')} ${blank(x['linking_domains'])}',
                          '${tr('Links')} ${blank(x['external_links'])}',
                          '${tr('Popularity')} ${x['popularity'] == null ? '—' : popularityWords(x['popularity'])}',
                        ].join(' · ')),
                  trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    BigNumber(x['authority'] == null ? '—' : '${x['authority']}', muted: x['authority'] == null),
                    Text(tr('Authority'), style: TextStyle(fontSize: 11, color: c.muted)),
                  ]),
                  below: admin
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: busy ? null : () => run(() => Api.instance.post('important-domains', {'domain': x['domain'], 'important': false})),
                            child: Text(tr('Remove')),
                          ),
                        )
                      : null,
                );
              },
            ),
            const _IndexNowCard(),
          ]);
        }),
      ]),
    );
  }
}

class _IndexNowCard extends ConsumerStatefulWidget {
  const _IndexNowCard();
  @override
  ConsumerState<_IndexNowCard> createState() => _IndexNowCardState();
}

class _IndexNowCardState extends ConsumerState<_IndexNowCard> {
  final urls = TextEditingController();
  int? site;
  bool busy = false;
  String error = '';
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    site ??= ref.read(siteProvider) ?? sites.firstOrNull?.id;
    final admin = ref.watch(accessProvider).canAdmin();
    return Panel(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('Tell Bing and other search engines about new pages')),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr("IndexNow. Google doesn't take part."), style: TextStyle(color: c.muted, fontSize: 12.5))),
        Loaded(sourcesReq, blocks: 1, data: (raw) {
          final on = raw.map['keys'].list.any((k) => k.map['id'] == 'indexnow' && k.map['connected'] == true);
          if (!on || sites.isEmpty) {
            return Empty(tr('Connect IndexNow first: paste its key, and put the key file on your site.'), icon: LucideIcons.send, action: admin ? tr('Connect') : null, onAction: () => context.push('/settings/connection/indexnow'));
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              LabeledField(
                label: tr('Site'),
                child: DropdownButtonFormField<int>(initialValue: site, items: [for (final s in sites) DropdownMenuItem(value: s.id, child: Text(s.host))], onChanged: (v) => setState(() => site = v)),
              ),
              LabeledField(
                label: tr('Addresses, one per line'),
                child: TextField(controller: urls, minLines: 4, maxLines: 8, keyboardType: TextInputType.multiline, autocorrect: false, decoration: const InputDecoration(hintText: 'https://')),
              ),
              if (error.isNotEmpty) NoteLine(error, tone: Tone.crit, padding: const EdgeInsets.only(bottom: 8)),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton(
                  onPressed: busy || !admin
                      ? null
                      : () async {
                          setState(() {
                            busy = true;
                            error = '';
                          });
                          try {
                            final a = asMap(await Api.instance.post('indexnow', {'site_id': site, 'urls': urls.text}));
                            urls.clear();
                            if (context.mounted) toast(context, '${Fmt.n(a['sent'].number)} ${tr('addresses sent')}${a['pending_key_check'] == true ? ' · ${tr('Key still being checked.')}' : ''}');
                          } on ApiError catch (e) {
                            setState(() => error = tr(e.message));
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(tr('Send')),
                ),
              ),
            ]),
          );
        }),
      ]),
    );
  }
}
