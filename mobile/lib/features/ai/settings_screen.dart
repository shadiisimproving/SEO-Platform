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
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'ai_common.dart';
import 'settings_account.dart';
import 'settings_catalog.dart';
import 'settings_domains.dart';
import 'settings_sites.dart';
import 'settings_team.dart';

/// Settings (design/mockups/mockup.js settingsPage, settings-live.js, keywords-real.js orderPicker, ai-settings.js).
/// Admins and full members see Connections · Sites · Team · Important domains · My account (only admins change things; the
/// server is the guard). A member with chosen access sees only My account, as on the web.

final sourcesReq = Req('sources');
final toolsReq = Req('tools');
final insightsAiReq = Req('insights/ai');

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessProvider);
    if (access.limited) {
      return Scaffold(appBar: AppBar(title: Text(tr('Settings'))), body: const AccountTab());
    }
    final tabs = [('Connections', const ConnectionsTab()), ('Sites', const SitesTab()), ('Team', const TeamTab()), ('Important domains', const DomainsTab()), ('My account', const AccountTab())];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('Settings')),
          bottom: TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: tr(t.$1))]),
        ),
        body: TabBarView(children: [for (final t in tabs) t.$2]),
      ),
    );
  }
}

// ---- what the server says, as each connection's status (settings-live.js apply(), keywords-real.js syncSettings()) ------

class ConnState {
  ConnState({required this.status, this.error = '', this.last4 = '', this.since, this.sites = 'all', this.unwired = const [], this.tool, this.total = 0});
  final String status; // ok, failing, off, nokey
  final String error, last4;
  final String? since;
  final Object sites; // "all" or a list of site hosts
  final List<String> unwired;
  final Map<String, Object?>? tool;
  final int total;
}

/// The brand file for a connection's logo (the two keyless tools use their engine's and the browser's).
/// What the phone adds to the web's words for a tool that doesn't run here: the browser tool works on the owner's Mac.
String? connWhere(Conn c) => c.id == 'browser' ? tr("Runs on the owner's Mac, where the app's server runs. Nothing runs on this phone.") : null;

String connLogo(Conn c) => const {'DuckDuckGo direct': 'duckduckgo', 'Browser on this Mac': 'chrome'}[c.logo] ?? c.logo;

const sourceOf = {'bing': 'bing', 'yandex': 'yandex', 'pagespeed': 'pagespeed'};

String? sinceWord(Object? iso) {
  if (iso == null) return null;
  final t = DateTime.tryParse('$iso');
  if (t == null) return null;
  final h = DateTime.now().difference(t).inMinutes / 60;
  final w = h < 48 ? '${h.round() < 1 ? 1 : h.round()} h' : '${(h / 24).round()} ${tr('d')}';
  return Words.lang == 'fr' ? 'il y a $w' : '$w ago';
}

ConnState connState(Conn c, Map<String, Object?> src, Map<String, Object?> tools) {
  final rows = src['site_sources'].list.map((e) => e.map).toList();
  final sites = src['sites'].list.map((e) => e.map).toList();
  Map<String, Object?>? row(String source, Object? siteId) => rows.where((r) => r['source'] == source && r['site_id'] == siteId).firstOrNull;
  if (c.group == 'serp') {
    final tool = tools['tools'].list.map((e) => e.map).where((t) => t['name'] == (c.tool ?? c.name)).firstOrNull;
    if (tool == null) return ConnState(status: c.auth == 'none' || c.auth == 'browser' ? 'nokey' : 'off');
    final keyless = tool['auth'] == 'none' || tool['auth'] == 'browser';
    return ConnState(
      status: keyless ? 'nokey' : tool['connected'] != true ? 'off' : tool['last_error'] != null ? 'failing' : 'ok',
      error: '${tool['last_error'] ?? ''}',
      last4: '${tool['last4'] ?? ''}'.replaceAll('…', ''),
      tool: tool,
    );
  }
  if (c.id == 'google') {
    final google = src['google'].list.map((e) => e.map).toList();
    final broken = google.where((g) => g['last_error'] != null).firstOrNull;
    final pull = rows.where((r) => (r['source'] == 'gsc' || r['source'] == 'ga4') && r['not_used'] != true && r['last_error'] != null).firstOrNull;
    final status = google.isEmpty ? 'off' : (broken != null && !google.any((g) => g['last_ok_at'] != null && g['last_error'] == null)) || pull != null ? 'failing' : 'ok';
    bool wired(Map<String, Object?>? r) => r != null && (r['not_used'] == true || (r['connection_id'] != null && r['property'] != null && '${r['property']}'.isNotEmpty));
    final using = <String>[];
    for (final s in sites) {
      final sc = row('gsc', s['id']), ga = row('ga4', s['id']);
      if ((sc != null && sc['not_used'] != true && sc['property'] != null) || (ga != null && ga['not_used'] != true && ga['property'] != null)) using.add('${s['host']}');
    }
    return ConnState(
      status: status,
      error: '${broken.map['last_error'] ?? pull.map['last_error'] ?? ''}',
      last4: '${google.firstOrNull.map['last4'] ?? ''}',
      since: sinceWord(google.firstOrNull.map['last_ok_at']),
      sites: using.length == sites.length && using.isNotEmpty ? 'all' : using,
      total: sites.length,
      unwired: google.isEmpty ? const [] : [for (final s in sites) if (!wired(row('gsc', s['id'])) && !wired(row('ga4', s['id']))) '${s['host']}'],
    );
  }
  if (c.id == 'clarity') {
    final held = [for (final s in sites) (s, row('clarity', s['id']))];
    final live = held.where((x) => x.$2.map['has_secret'] == true && x.$2.map['not_used'] != true).toList();
    final off = held.where((x) => x.$2.map['not_used'] == true).map((x) => '${x.$1['host']}').toList();
    return ConnState(
      status: live.isEmpty ? 'off' : live.any((x) => x.$2.map['last_error'] != null) ? 'failing' : 'ok',
      error: '${live.where((x) => x.$2.map['last_error'] != null).firstOrNull?.$2.map['last_error'] ?? ''}',
      since: sinceWord(live.where((x) => x.$2.map['last_ok_at'] != null).firstOrNull?.$2.map['last_ok_at']),
      sites: off.isEmpty ? 'all' : [for (final s in sites) if (!off.contains('${s['host']}')) '${s['host']}'],
      total: sites.length,
    );
  }
  final key = src['keys'].list.map((e) => e.map).where((k) => k['id'] == c.id).firstOrNull;
  if (key == null) return ConnState(status: c.auth == 'none' ? 'nokey' : 'off');
  final source = sourceOf[c.id];
  Object usedBy = 'all';
  if (source != null) {
    final off = [for (final s in sites) if (row(source, s['id']).map['not_used'] == true) '${s['host']}'];
    if (off.isNotEmpty) usedBy = [for (final s in sites) if (!off.contains('${s['host']}')) '${s['host']}'];
  }
  return ConnState(
    status: key['connected'] != true ? (c.id == 'pagespeed' ? 'nokey' : 'off') : key['last_error'] != null ? 'failing' : 'ok',
    error: '${key['last_error'] ?? ''}',
    last4: '${key['last4'] ?? ''}',
    since: sinceWord(key['last_ok_at']),
    sites: usedBy,
    total: sites.length,
  );
}

Widget connStatusPill(ConnState s) => switch (s.status) {
      'ok' => StatusPill(tr('Connected'), tone: Tone.good),
      'nokey' => StatusPill(tr('No key needed'), tone: Tone.good),
      'failing' => StatusPill(s.since == null ? tr('Failing') : '${tr('Failing')}, ${s.since}', tone: Tone.crit),
      _ => StatusPill(tr('Not connected')),
    };

// ---- Connections ----------------------------------------------------------------------------------------------------------

class ConnectionsTab extends ConsumerWidget {
  const ConnectionsTab({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return RefreshIndicator(
      onRefresh: () async {
        await reload(ref, sourcesReq);
        await reload(ref, toolsReq);
        await reload(ref, insightsAiReq);
      },
      child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 28), children: [
        Loaded(sourcesReq, blocks: 4, data: (src) => Loaded(toolsReq, blocks: 3, data: (tools) => _ConnList(src: src.map, tools: tools.map))),
        const AiInsightsCard(),
      ]),
    );
  }
}

class _ConnList extends ConsumerWidget {
  const _ConnList({required this.src, required this.tools});
  final Map<String, Object?> src, tools;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final states = {for (final x in connections) x.id: connState(x, src, tools)};
    final on = states.values.where((s) => s.status == 'ok' || s.status == 'nokey').length;
    final failing = states.values.where((s) => s.status == 'failing').length;
    final unlinked = states.values.where((s) => s.status != 'failing' && s.unwired.isNotEmpty).length;
    final credit = tools['tools'].list.map((e) => e.map).where((t) => t['connected'] == true && t['left'].number != null && (t['of'].number ?? 0) > 0).toList()
      ..sort((a, b) => (a['left'].number! / a['of'].number!).compareTo(b['left'].number! / b['of'].number!));
    final lowest = credit.firstOrNull;
    final order = tools['order'].map['google'].list.map((e) => '$e').toList();
    final serp = connections.where((x) => x.group == 'serp').toList()
      ..sort((a, b) {
        int at(Conn x) {
          final i = order.indexOf(x.tool ?? x.name);
          return i < 0 ? 99 : i;
        }
        return at(a).compareTo(at(b));
      });
    Widget card(String title, String hint, List<Conn> list, {Widget? extra}) => Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelHead(tr(title)),
            Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 6), child: Text(tr(hint), style: TextStyle(color: c.muted, fontSize: 12.5))),
            ?extra,
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              _ConnRow(conn: list[i], state: states[list[i].id]!),
            ],
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TileGrid([
        KpiTile(label: tr('Connected'), value: Fmt.n(on), sub: Text('${tr('of')} ${connections.length}')),
        KpiTile(
          label: tr('Running out first'),
          value: lowest == null ? '—' : Fmt.n(lowest['left'].number),
          sub: Text(lowest == null ? tr('No credit tools connected') : '${tr('of')} ${Fmt.n(lowest['of'].number)} · ${tr('${lowest['name']}')}'),
        ),
        KpiTile(
          label: tr('Needs a fix'),
          value: Fmt.n(failing + unlinked),
          sub: failing + unlinked == 0
              ? Text(tr('Nothing to fix'))
              : StatusPill(tr(failing > 0 ? 'Failing' : 'Site not linked'), tone: failing > 0 ? Tone.crit : Tone.warn),
        ),
      ]),
      card('Your site data', 'Runs daily once connected.', connections.where((x) => x.group == 'site').toList()),
      card('Rankings: Refresh tools', 'Refresh tries these in order, free first. Reorder with the arrows.', serp, extra: const Padding(padding: EdgeInsets.fromLTRB(14, 0, 14, 8), child: _OrderButton())),
      card('Extras', 'Optional, off until connected.', connections.where((x) => x.group == 'extra').toList()),
    ]);
  }
}

class _OrderButton extends StatelessWidget {
  const _OrderButton();
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(onPressed: () => context.push('/settings/rank-tools'), icon: const Icon(LucideIcons.arrowUpDown, size: 16), label: Text(tr('Main tool and order'))),
      );
}

class _ConnRow extends StatelessWidget {
  const _ConnRow({required this.conn, required this.state});
  final Conn conn;
  final ConnState state;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final tool = state.tool;
    final left = tool.map['left'].number, of = tool.map['of'].number;
    final sites = state.sites is List ? state.sites as List : null;
    return InkWell(
      onTap: () => context.push('/settings/connection/${conn.id}'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: hasBrandLogo(connLogo(conn)) ? BrandLogo(connLogo(conn), size: 26) : Icon(LucideIcons.plug, size: 24, color: c.text2)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(conn.name), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              Padding(padding: const EdgeInsets.only(top: 2), child: Text(tr(conn.desc), style: TextStyle(color: c.text2, fontSize: 12.5))),
              if (connWhere(conn) != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(connWhere(conn)!, style: TextStyle(color: c.muted, fontSize: 12.5))),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  connStatusPill(state),
                  Text(tr(conn.price), style: TextStyle(color: c.muted, fontSize: 12)),
                  if (sites != null && state.status != 'off') Text(sites.isEmpty ? tr('No sites') : trf('{n} of {m} sites', {'n': sites.length, 'm': state.total}), style: TextStyle(color: c.muted, fontSize: 12)),
                  if (state.unwired.isNotEmpty) StatusPill(tr('Site not linked'), tone: Tone.warn),
                ]),
              ),
              if (left != null && of != null && of > 0 && state.status == 'ok')
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    ShareBar(left / of * 100, height: 5),
                    const SizedBox(height: 3),
                    Text('${Fmt.n(left)} ${tr('of')} ${Fmt.n(of)} ${tr('left')} · ${tr('${tool.map['refills'] ?? ''}')}', style: TextStyle(color: c.muted, fontSize: 12)),
                  ]),
                ),
            ]),
          ),
          Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
        ]),
      ),
    );
  }
}

// ---- Rankings: the main tool and each engine's order ----------------------------------------------------------------------

const rankEngines = [('google', 'Google'), ('bing', 'Bing'), ('duckduckgo', 'DuckDuckGo'), ('yandex', 'Yandex')];

class RankToolsPage extends ConsumerStatefulWidget {
  const RankToolsPage({super.key});
  @override
  ConsumerState<RankToolsPage> createState() => _RankToolsPageState();
}

class _RankToolsPageState extends ConsumerState<RankToolsPage> {
  String engine = 'google';
  bool busy = false;

  Future<void> move(List<String> order, String tool, int by) async {
    final from = order.indexOf(tool), to = from + by;
    if (from < 0 || to < 0 || to >= order.length) return;
    final next = [...order]..removeAt(from)..insert(to, tool);
    setState(() => busy = true);
    final ok = await act(context, () => Api.instance.put('tools/order', {'engine': engine, 'order': next}));
    if (ok) await reload(ref, toolsReq);
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final admin = ref.watch(accessProvider).canAdmin();
    return SubPage(
      title: tr('Rankings: Refresh tools'),
      onRefresh: () => reload(ref, toolsReq),
      children: [
        Loaded(toolsReq, data: (raw) {
          final t = raw.map;
          final tools = t['tools'].list.map((e) => e.map).toList();
          final main = '${t['settings'].map['main_tool'] ?? ''}';
          final usable = tools.where((x) => x['connected'] == true || x['auth'] == 'none' || x['auth'] == 'browser' || x['name'] == main).toList();
          final chosen = tools.where((x) => x['name'] == main).firstOrNull;
          final order = t['order'].map[engine].list.map((e) => '$e').toList();
          final aiFirst = t['first_for_ai'].map[engine].list;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(tr('Main tool'), style: Theme.of(context).textTheme.titleMedium)),
                  InfoButton(const ["Every ranking in the app comes from this tool. If it hasn't checked a keyword yet, the next tool in the order is shown, with its name. The other tools' results are in each keyword's details."]),
                ]),
                const SizedBox(height: 6),
                OutlinedButton(
                  onPressed: !admin || busy
                      ? null
                      : () async {
                          final v = await pickOne<String>(context, title: tr('Main tool'), current: main, options: [('', tr('None: the order below')), for (final x in usable) ('${x['name']}', '${x['name']}')], leading: (v) => v.isEmpty ? const SizedBox(width: 20) : BrandLogo(v, size: 18));
                          if (v == null || v == main || !context.mounted) return;
                          final ok = await act(context, () => Api.instance.patch('tools/settings', {'main_tool': v}));
                          if (ok) {
                            await reload(ref, toolsReq);
                            forgetAll(ref);
                            if (context.mounted) toast(context, v.isEmpty ? tr('No main tool') : trf('{tool} is the main tool', {'tool': v}));
                          }
                        },
                  child: Row(children: [
                    if (main.isNotEmpty) Padding(padding: const EdgeInsets.only(right: 8), child: BrandLogo(main, size: 18)),
                    Expanded(child: Text(main.isEmpty ? tr('None: the order below') : main)),
                    const Icon(LucideIcons.chevronDown, size: 16),
                  ]),
                ),
                if (chosen.map['always_paid'] == true && chosen.map['paid_on'] != true)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      NoteLine(trf("{tool}'s paid use is off, so the next tool in the order checks instead.", {'tool': main}), tone: Tone.warn, padding: EdgeInsets.zero),
                      if (admin)
                        TextButton(
                          onPressed: () async {
                            final ok = await act(context, () => Api.instance.put('tools/${Uri.encodeComponent(main)}/paid', {'on': true}));
                            if (ok) await reload(ref, toolsReq);
                          },
                          child: Text(tr('Switch it on')),
                        ),
                    ]),
                  ),
              ]),
            ),
            SubHead(tr('Order for')),
            ChipRow(items: [for (final e in rankEngines) ChipItem(e.$1, e.$2, leading: BrandLogo(e.$1, size: 14))], selected: engine, onSelect: (v) => setState(() => engine = v)),
            if (aiFirst.isNotEmpty && t['first_for_ai_why'] != null) NoteLine(tr('${t['first_for_ai_why']}')),
            Panel(
              child: Column(children: [
                for (var i = 0; i < order.length; i++) ...[
                  if (i > 0) Divider(height: 1, color: c.line),
                  Builder(builder: (context) {
                    final name = order[i];
                    final tool = tools.where((x) => x['name'] == name).firstOrNull ?? const <String, Object?>{};
                    final keyless = tool['auth'] == 'none' || tool['auth'] == 'browser';
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                      child: Row(children: [
                        SizedBox(width: 22, child: Text('${i + 1}', style: TextStyle(color: c.muted, fontWeight: FontWeight.w700))),
                        BrandLogo(name, size: 20),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              keyless ? tr('No key needed') : tool['connected'] == true ? (tool['left'].number != null ? '${Fmt.n(tool['left'].number)} ${tr('of')} ${Fmt.n(tool['of'].number)} ${tr('left')}' : tr('Connected')) : tr('Not connected'),
                              style: TextStyle(color: c.text2, fontSize: 12.5),
                            ),
                          ]),
                        ),
                        if (admin) ...[
                          IconButton(tooltip: '${tr('Move up')}: $name', onPressed: i == 0 || busy ? null : () => move(order, name, -1), icon: const Icon(LucideIcons.arrowUp, size: 18)),
                          IconButton(tooltip: '${tr('Move down')}: $name', onPressed: i == order.length - 1 || busy ? null : () => move(order, name, 1), icon: const Icon(LucideIcons.arrowDown, size: 18)),
                        ],
                      ]),
                    );
                  }),
                ],
              ]),
            ),
          ]);
        }),
      ],
    );
  }
}

// ---- AI on Search insights (ai-settings.js) --------------------------------------------------------------------------------

class AiInsightsCard extends ConsumerStatefulWidget {
  const AiInsightsCard({super.key});
  @override
  ConsumerState<AiInsightsCard> createState() => _AiInsightsCardState();
}

class _AiInsightsCardState extends ConsumerState<AiInsightsCard> {
  final cap = TextEditingController();
  bool filled = false;

  Future<void> save(Map<String, Object?> body, String what) async {
    final ok = await act(context, () => Api.instance.put('insights/ai', body), done: what);
    if (ok) await reload(ref, insightsAiReq);
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final admin = ref.watch(accessProvider).canAdmin();
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHead(tr('AI on Search insights'), trailing: InfoButton(const ["Each answer is kept. AI never changes what's found or how it's ranked.", 'With No AI, nothing leaves the app.'])),
        Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 4), child: Text(tr('AI runs only on a click.'), style: TextStyle(color: c.muted, fontSize: 12.5))),
        NoteLine(tr("Sent: the clicked insight's queries, page addresses and clicks, plus the page's title and headings. Never leads. OpenRouter's free models may keep it.")),
        Loaded(insightsAiReq, blocks: 2, data: (raw) {
          final d = raw.map;
          if (!filled) {
            cap.text = '${d['cap'] ?? ''}';
            filled = true;
          }
          const names = {'none': 'No AI (nothing is sent)', 'openrouter': 'Free models (OpenRouter)', 'claude': 'Claude (Anthropic key)'};
          final sites = d['sites'].list.map((e) => e.map).toList();
          final keys = d['keys'].map;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in sites)
              ListTile(
                title: Text('${s['host']}', textDirection: TextDirection.ltr),
                subtitle: Text(tr(names['${s['provider']}'] ?? '${s['provider']}')),
                trailing: admin ? const Icon(LucideIcons.chevronDown, size: 18) : null,
                onTap: !admin
                    ? null
                    : () async {
                        final v = await pickOne<String>(context, title: '${tr('AI for')} ${s['host']}', current: '${s['provider']}', options: [for (final e in names.entries) (e.key, tr(e.value))]);
                        if (v != null && v != s['provider']) await save({'sites': [{'id': s['id'], 'provider': v}]}, 'AI choice saved');
                      },
              ),
            if (sites.any((s) => s['provider'] == 'openrouter') && keys['openrouter'] != true)
              _KeyNote(text: "OpenRouter isn't connected.", id: 'openrouter'),
            if (sites.any((s) => s['provider'] == 'claude') && keys['claude'] != true) _KeyNote(text: "Anthropic isn't connected.", id: 'anthropic'),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Claude this month'), style: TextStyle(color: c.text2, fontSize: 12.5, fontWeight: FontWeight.w600)),
                Text('${money(d['spent'].number, 'USD')} ${tr('of')} ${money(d['cap'].number, 'USD')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                Text('${Fmt.n(d['requests'].number)} ${tr(d['requests'] == 1 ? 'answer' : 'answers')}', style: TextStyle(color: c.muted, fontSize: 12.5)),
              ]),
            ),
            if (admin)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                child: Row(children: [
                  Expanded(child: TextField(controller: cap, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Monthly cap (\$)')))),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: () => save({'cap': cap.text}, 'Cap saved'), child: Text(tr('Save'))),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
              child: Text(tr('Claude Haiku 5.5: explanations, titles, weekly summary. Claude Sonnet 5.5: briefs and FAQs. Nothing that could pass the cap is sent.'), style: TextStyle(color: c.muted, fontSize: 12.5)),
            ),
          ]);
        }),
      ]),
    );
  }
}

class _KeyNote extends StatelessWidget {
  const _KeyNote({required this.text, required this.id});
  final String text, id;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: NoteLine(tr(text), tone: Tone.warn)),
        TextButton(onPressed: () => context.push('/settings/connection/$id'), child: Text(tr('Connect it'))),
        const SizedBox(width: 6),
      ]);
}
