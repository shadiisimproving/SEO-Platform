import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/poll.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'ai_common.dart';
import 'settings_catalog.dart';
import 'settings_screen.dart';

/// One connection's page (the web's connectionPanel): what it is, its status and facts, the key (only its last 4 come back),
/// Test, credits, which sites use it, and how to connect it step by step. Google: robot JSON key or OAuth fields, and each
/// site's Search Console and GA4 property. Clarity: one token per site, and its two uploads. Only admins change anything.
class ConnectionPage extends ConsumerStatefulWidget {
  const ConnectionPage({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ConnectionPage> createState() => _ConnectionPageState();
}

const _resets = {
  'google': 'Daily', 'clarity': 'Daily', 'bing': 'Not published', 'yandex': 'Not published', 'pagespeed': 'Daily', 'openpagerank': 'Monthly', 'brightdata': 'Monthly, on the 1st', 'serpapi': 'Monthly',
  'hasdata': 'Monthly', 'searlo': 'Once only', 'semscraper-serp': 'Pay as you go', 'ddg': 'Nothing to refill', 'searxng': 'Nothing to refill', 'browser': 'Nothing to refill', 'moz': 'Monthly',
  'cloudflare': 'Every 5 minutes', 'indexnow': 'No fixed limit', 'openrouter': 'Daily', 'ahrefs': 'Monthly, per your plan',
};

class _ConnectionPageState extends ConsumerState<ConnectionPage> {
  final key = TextEditingController(), zone = TextEditingController(), url = TextEditingController(), country = TextEditingController();
  final json = TextEditingController(), client = TextEditingController(), secret = TextEditingController(), refresh = TextEditingController();
  final tokens = <int, TextEditingController>{};
  final notUsed = <int, bool>{};
  final props = <String, String>{}; // "<siteId>|sc" → property
  final propConn = <int, int>{};
  bool scopeSome = false;
  final keptSites = <int>{};
  String kind = 'robot';
  bool busy = false, filled = false, showAdd = false;
  Widget? result;
  List<String> scOptions = [];
  List<Map<String, Object?>> gaOptions = [];
  int? newGoogle;

  Conn get conn => connById(widget.id)!;

  void say(Widget w) => setState(() => result = w);
  void sayError(String m) => say(NoteLine(tr(m), tone: Tone.crit, padding: const EdgeInsets.only(top: 6)));

  @override
  void initState() {
    super.initState();
    json.addListener(() => setState(() {}));
  }

  void fill(Map<String, Object?> src, Map<String, Object?> tools, ConnState st) {
    if (filled) return;
    filled = true;
    final rows = src['site_sources'].list.map((e) => e.map).toList();
    for (final s in src['sites'].list.map((e) => e.map)) {
      final id = s['id'].integer!;
      final r = rows.where((x) => x['site_id'] == id && x['source'] == 'clarity').firstOrNull;
      notUsed[id] = r.map['not_used'] == true;
      tokens[id] = TextEditingController();
      for (final (k, source) in [('sc', 'gsc'), ('ga4', 'ga4')]) {
        final g = rows.where((x) => x['site_id'] == id && x['source'] == source).firstOrNull;
        props['$id|$k'] = g == null || g['not_used'] == true ? '' : '${g['property'] ?? ''}';
        if (g.map['connection_id'] != null) propConn[id] = g!['connection_id'].integer!;
      }
      final source = sourceOf[widget.id];
      if (source != null) {
        final r2 = rows.where((x) => x['site_id'] == id && x['source'] == source).firstOrNull;
        if (r2.map['not_used'] == true) {
          scopeSome = true;
        } else {
          keptSites.add(id);
        }
      }
    }
    zone.text = '${st.tool.map['zone'] ?? ''}';
    country.text = '${tools['settings'].map['mac_country'] ?? ''}';
    kind = 'robot';
    showAdd = src['google'].list.isEmpty;
  }

  Future<void> reloadAll() async {
    await reload(ref, sourcesReq);
    await reload(ref, toolsReq);
  }

  // ---- Google ----------------------------------------------------------------------------------------------------------
  Map<String, Object?>? typedGoogle() {
    if (kind == 'robot') return json.text.trim().isEmpty ? null : {'kind': 'robot', 'key': json.text.trim(), 'label': ''};
    final k = {'client_id': client.text.trim(), 'client_secret': secret.text.trim(), 'refresh_token': refresh.text.trim()};
    return k.values.any((v) => v.isNotEmpty) ? {'kind': 'oauth', 'key': k, 'label': ''} : null;
  }

  ({String? email, bool bad}) robotKey() {
    final raw = json.text.trim();
    if (raw.isEmpty) return (email: null, bad: false);
    try {
      final k = (jsonDecode(raw) as Object?).map;
      final e = k['client_email'].str;
      if (e != null && e.contains('@') && k['private_key'] != null) return (email: e, bad: false);
    } catch (_) {}
    return (email: null, bad: true);
  }

  void showGoogle(Map<String, Object?> a, List<Map<String, Object?>> sites) {
    final sc = a['search_console'].map, ga = a['ga4'].map;
    scOptions = sc['properties'].list.map((e) => '$e').toList();
    gaOptions = ga['properties'].list.map((e) => e.map).toList();
    // The obvious match is picked for a site with nothing picked yet (scMatch / gaMatch).
    for (final s in sites) {
      final id = s['id'].integer!, host = '${s['host']}'.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
      if ((props['$id|sc'] ?? '').isEmpty) {
        final labels = host.split('.');
        final parents = [for (var i = 1; i < labels.length - 1; i++) labels.sublist(i).join('.')].where((d) => d.contains('.'));
        final wanted = ['sc-domain:$host', 'https://$host/', 'https://www.$host/', 'http://$host/', 'http://www.$host/', for (final p in parents) 'sc-domain:$p'];
        props['$id|sc'] = wanted.firstWhere(scOptions.contains, orElse: () => '');
      }
      if ((props['$id|ga4'] ?? '').isEmpty) {
        String plain(String w) => w.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
        final base = plain(host.replaceFirst(RegExp(r'\.[^.]+$'), ''));
        final found = gaOptions.where((p) => plain('${p['name']}') == base).toList();
        if (found.length == 1) props['$id|ga4'] = '${found.first['id']}';
      }
    }
    Widget line(String name, Map<String, Object?> part) => part['ok'] == true
        ? StatusPill('$name: ${tr('works')} · ${Fmt.n(part['properties'].list.length)} ${tr(part['properties'].list.length == 1 ? 'property' : 'properties')}', tone: Tone.good)
        : NoteLine('$name: ${tr('${part['error'] ?? "It didn't work."}')}', tone: Tone.crit, padding: EdgeInsets.zero);
    say(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      line('Search Console', sc),
      const SizedBox(height: 6),
      line('GA4', ga),
      if (sc['ok'] == true && sc['properties'].list.isEmpty) NoteLine(tr('It sees no Search Console property yet: add its email there, then test again.'), padding: const EdgeInsets.only(top: 6)),
      if ((a['reading'].number ?? 0) > 0)
        NoteLine(tr(a['reading'] == 1 ? 'The stopped site is being read again; its numbers return in a few minutes.' : 'The stopped sites are being read again; their numbers return in a few minutes.'), padding: const EdgeInsets.only(top: 6)),
    ]));
  }

  Future<void> testGoogle(Map<String, Object?> src) async {
    setState(() => busy = true);
    try {
      var id = src['google'].list.firstOrNull.map['id'].integer;
      final typed = typedGoogle();
      if (typed != null) {
        final made = asMap(await Api.instance.post('google-connections', typed));
        newGoogle = made['id'].integer;
        id = newGoogle;
        json.clear();
        client.clear();
        secret.clear();
        refresh.clear();
        await reload(ref, sourcesReq);
      }
      if (id == null) {
        sayError('Paste the key first.');
        return;
      }
      showGoogle(asMap(await Api.instance.post('google-connections/$id/test', {})), src['sites'].list.map((e) => e.map).toList());
    } on ApiError catch (e) {
      sayError(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> saveGoogle(Map<String, Object?> src) async {
    final typed = typedGoogle();
    if (typed != null) {
      newGoogle = asMap(await Api.instance.post('google-connections', typed))['id'].integer;
      json.clear();
      client.clear();
      secret.clear();
      refresh.clear();
    }
    final google = src['google'].list.map((e) => e.map).toList();
    if (newGoogle == null && google.isEmpty) throw ApiError('Paste the key first.');
    final fallback = newGoogle ?? google.first['id'].integer;
    final rows = src['site_sources'].list.map((e) => e.map).toList();
    for (final s in src['sites'].list.map((e) => e.map)) {
      final id = s['id'].integer!;
      final connectionId = google.length > 1 && propConn[id] != null && newGoogle == null ? propConn[id] : fallback;
      for (final (k, source) in [('sc', 'gsc'), ('ga4', 'ga4')]) {
        final value = props['$id|$k'] ?? '';
        final was = rows.where((r) => r['site_id'] == id && r['source'] == source).firstOrNull;
        if (value.isEmpty && was == null) continue;
        await Api.instance.put('sites/$id/sources/$source', {'property': value, 'connection_id': connectionId, 'not_used': value.isEmpty});
      }
    }
    newGoogle = null;
  }

  Future<void> afterGoogleSaved() async {
    final src = asMap(await ref.read(apiGet(sourcesReq).future));
    final st = connState(conn, src, const {});
    final rows = src['site_sources'].list.map((e) => e.map).toList();
    final fresh = src['sites'].list.map((e) => e.map).where((s) => ['gsc', 'ga4'].any((source) {
          final r = rows.where((x) => x['site_id'] == s['id'] && x['source'] == source).firstOrNull;
          return r != null && r['not_used'] != true && r['connection_id'] != null && r['property'] != null && r['data_through'] == null;
        })).toList();
    if (!mounted) return;
    if (st.unwired.isNotEmpty) {
      final hosts = st.unwired.length == 1 ? st.unwired.first : '${st.unwired.length} ${tr('sites')}';
      toast(context, trf('Connection saved. {hosts}: no Search Console or GA4 property picked, so nothing is read there.', {'hosts': hosts}));
      if (fresh.isEmpty) return;
    }
    if (fresh.isEmpty) {
      toast(context, tr('Connection saved'));
      return;
    }
    final go = await confirmAction(context, title: tr('Connection saved. Fetch the first numbers now?'), confirm: tr('Fetch my first numbers'));
    if (!go) return;
    try {
      final jobs = <int>[];
      for (final s in fresh) {
        final a = asMap(await Api.instance.post('sites/${s['id']}/collect', {}));
        for (final j in a['jobs'].list) {
          final id = j.map['id'].integer;
          if (id != null) jobs.add(id);
        }
      }
      if (mounted) toast(context, tr('Reading the latest data…'));
      if (jobs.isNotEmpty) {
        await for (final _ in poll('collect-jobs', query: {'ids': jobs.join(',')}, done: (a) => asMap(a)['jobs'].list.every((j) => const ['done', 'dead', 'waiting'].contains(j.map['status'])))) {}
      }
      forgetAll(ref);
      if (mounted) toast(context, tr('Up to date'));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
  }

  // ---- save, test, disconnect ------------------------------------------------------------------------------------------
  Future<void> save(Map<String, Object?> src, ConnState st) async {
    final c = conn;
    setState(() {
      busy = true;
      result = null;
    });
    try {
      var changed = true;
      if (c.group == 'serp') {
        if (c.auth == 'browser') {
          changed = country.text.trim().toUpperCase() != '${(asMap(await ref.read(apiGet(toolsReq).future)))['settings'].map['mac_country'] ?? ''}';
          if (changed) await Api.instance.patch('tools/settings', {'mac_country': country.text.trim().toUpperCase()});
        } else if (c.auth != 'none' && c.auth != 'app') {
          final k = (c.auth == 'url' ? url.text : key.text).trim();
          changed = k.isNotEmpty || (c.auth == 'key+zone' && st.status != 'off' && zone.text.trim() != '${st.tool.map['zone'] ?? ''}');
          if (changed) {
            await Api.instance.put('connections/${Uri.encodeComponent(c.tool!)}', {'key': k, if (c.auth == 'key+zone') 'zone': zone.text.trim()});
          } else if (st.status == 'off') {
            throw ApiError(c.auth == 'url' ? 'Paste the address first.' : 'Paste the key first.');
          }
        } else {
          changed = false;
        }
      } else if (c.id == 'google') {
        await saveGoogle(src);
      } else if (c.id == 'clarity') {
        final rows = src['site_sources'].list.map((e) => e.map).toList();
        for (final s in src['sites'].list.map((e) => e.map)) {
          final id = s['id'].integer!;
          final none = notUsed[id] == true;
          final token = tokens[id]?.text.trim() ?? '';
          final was = rows.where((r) => r['site_id'] == id && r['source'] == 'clarity').firstOrNull;
          if (token.isNotEmpty && !none) {
            await Api.instance.put('sites/$id/sources/clarity', {'token': token, 'not_used': false});
          } else if (none || was != null) {
            await Api.instance.put('sites/$id/sources/clarity', {'not_used': none});
          }
        }
      } else {
        final k = key.text.trim();
        if (k.isNotEmpty) {
          await Api.instance.put('app-keys/${c.id}', {'key': k});
        } else if (st.status == 'off') {
          throw ApiError('Paste the key first.');
        }
        final source = sourceOf[c.id];
        if (source != null) {
          for (final s in src['sites'].list.map((e) => e.map)) {
            final id = s['id'].integer!;
            await Api.instance.put('sites/$id/sources/$source', {'not_used': scopeSome && !keptSites.contains(id)});
          }
        }
      }
      key.clear();
      url.clear();
      for (final t in tokens.values) {
        t.clear();
      }
      await reloadAll();
      forgetAll(ref);
      if (!mounted) return;
      if (c.id == 'google') {
        await afterGoogleSaved();
      } else {
        toast(context, tr(changed ? 'Connection saved' : 'Nothing changed'));
      }
      if (mounted) Navigator.of(context).maybePop();
    } on ApiError catch (e) {
      sayError(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> test(Map<String, Object?> src) async {
    final c = conn;
    if (c.id == 'google') return testGoogle(src);
    if (c.id == 'clarity') {
      say(NoteLine(tr("No test: it would spend 1 of Clarity's 10 daily requests. The first pull shows if the token works.")));
      return;
    }
    setState(() => busy = true);
    try {
      if (c.group == 'serp') {
        if (key.text.trim().isNotEmpty || url.text.trim().isNotEmpty) {
          say(NoteLine(tr('Save the key first.')));
          return;
        }
        final a = asMap(await Api.instance.post('tools/${Uri.encodeComponent(c.tool!)}/test', {}));
        if (a['ok'] == true) {
          say(StatusPill([
            tr('${a['message'] ?? 'Works.'}'),
            if (a['searches_left'].number != null) '${Fmt.n(a['searches_left'].number)} ${tr('left')}',
            if (a['balance'].number != null) '${tr('Balance')}: ${money(a['balance'].number, '${a['currency'] ?? 'EUR'}')}',
          ].join(' '), tone: Tone.good));
        } else {
          say(NoteLine(tr('${a['message'] ?? "It didn't work."}'), tone: a['ok'] == null ? Tone.sec : Tone.crit, padding: EdgeInsets.zero));
        }
      } else {
        final k = key.text.trim();
        if (k.isNotEmpty) {
          await Api.instance.put('app-keys/${c.id}', {'key': k});
          key.clear();
        }
        final a = asMap(await Api.instance.post('app-keys/${c.id}/test', {}));
        if (a['ok'] == true) {
          final left = a['left'].number;
          say(StatusPill(
              '${tr('Works.')}${left == null ? '' : c.id == 'semscraper' ? ' ${tr('Balance')}: ${money(left, 'EUR')}' : ' ${Fmt.n(left)} ${tr('of')} ${Fmt.n(a['of'].number)} ${tr(c.id == 'firecrawl' ? 'credits left this month' : 'free requests left today')}'}',
              tone: Tone.good));
        } else if (a['ok'] == null) {
          say(NoteLine(tr('${a['message'] ?? "This key can't be checked until it's first used."}'), padding: EdgeInsets.zero));
        } else {
          say(NoteLine(tr('${a['error'] ?? a['message'] ?? "It didn't work."}'), tone: Tone.crit, padding: EdgeInsets.zero));
        }
        await reload(ref, sourcesReq);
      }
    } on ApiError catch (e) {
      sayError(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> disconnect() async {
    final c = conn;
    final ok = await confirmAction(context, title: tr('Remove this key?'), detail: tr("You'd have to paste it again."), confirm: tr('Remove'), danger: true);
    if (!ok || !mounted) return;
    final done = await act(context, () => c.group == 'serp' ? Api.instance.delete('connections/${Uri.encodeComponent(c.tool!)}') : Api.instance.delete('app-keys/${c.id}'), done: 'Disconnected');
    if (done) {
      await reloadAll();
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  // ---- drawing ---------------------------------------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    final c = connById(widget.id);
    if (c == null) return Scaffold(appBar: AppBar(), body: Empty(tr('That connection doesn’t exist.')));
    return Scaffold(
      appBar: AppBar(title: Text(tr(c.name))),
      body: SizedBox(width: double.infinity, child: Loaded(sourcesReq, data: (src) => Loaded(toolsReq, data: (tools) => _draw(context, c, src.map, tools.map)))),
    );
  }

  Widget _draw(BuildContext context, Conn c, Map<String, Object?> src, Map<String, Object?> tools) {
    final col = C.of(context);
    final st = connState(c, src, tools);
    fill(src, tools, st);
    final admin = ref.watch(accessProvider).canAdmin();
    final tool = st.tool ?? (c.id == 'semscraper' ? tools['tools'].list.map((e) => e.map).where((t) => t['name'] == 'Semscraper').firstOrNull : null);
    final sites = src['sites'].list.map((e) => e.map).toList();
    final canTest = c.auth != 'none' && c.auth != 'browser' && admin;
    final runs = {'site': 'Daily, automatically', 'serp': tool.map['manual_only'] == true ? 'Only if picked in Refresh' : 'On Refresh only', 'extra': 'Only when used'}[c.group]!;
    final engines = c.group == 'serp' ? tool.map['engines'].list.map((e) => '$e').toList() : const <String>[];
    final usedBy = st.sites is List ? ((st.sites as List).isEmpty ? '—' : (st.sites as List).join(', ')) : tr('All sites');
    final steps = c.steps;
    Widget keyField(TextEditingController ctl, String label, String last4, {bool enabled = true}) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            controller: ctl,
            enabled: admin && enabled,
            obscureText: true,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontFamily: 'monospace'),
            decoration: InputDecoration(labelText: tr(label), hintText: last4.isEmpty ? tr('Paste the key') : '•••• •••• $last4', floatingLabelBehavior: last4.isEmpty ? FloatingLabelBehavior.auto : FloatingLabelBehavior.always),
          ),
        );

    final fields = <Widget>[];
    if (c.auth == 'key' || c.auth == 'key+zone') {
      fields.add(keyField(key, 'API key', st.last4));
      if (c.auth == 'key+zone') {
        fields.add(LabeledField(
          label: tr('Zone name'),
          help: tr('Your SERP API\'s name, such as serp_api1.'),
          child: TextField(controller: zone, enabled: admin, autocorrect: false, style: const TextStyle(fontFamily: 'monospace')),
        ));
      }
    } else if (c.auth == 'app') {
      fields.add(NoteLine(tr('Uses the key saved under Extras → Semscraper. What AI says uses it too.'), icon: LucideIcons.keyRound, padding: const EdgeInsets.only(bottom: 8)));
      fields.add(Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton(
          onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ConnectionPage(id: 'semscraper'))),
          child: Text(tr(st.status == 'off' ? 'Paste the Semscraper key' : 'Open the Semscraper key')),
        ),
      ));
    } else if (c.auth == 'url') {
      fields.add(Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(controller: url, enabled: admin, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(labelText: tr('Address'), hintText: 'https://')),
      ));
    } else if (c.auth == 'browser') {
      fields.add(LabeledField(
        label: tr("This Mac's country"),
        help: tr('Results count for this country only.'),
        child: TextField(controller: country, enabled: admin, maxLength: 2, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(hintText: 'AE', counterText: '')),
      ));
    } else if (c.auth == 'per-site') {
      final rows = src['site_sources'].list.map((e) => e.map).toList();
      fields.add(SubHead(tr('Which site uses what'), padding: const EdgeInsets.only(bottom: 4)));
      fields.add(Text(tr('One token per site. A site without one raises no alert.'), style: TextStyle(color: col.muted, fontSize: 12.5)));
      fields.add(const SizedBox(height: 10));
      for (final s in sites) {
        final id = s['id'].integer!;
        final r = rows.where((x) => x['site_id'] == id && x['source'] == 'clarity').firstOrNull;
        fields.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          keyField(tokens[id]!, '${s['host']}', '${r.map['last4'] ?? ''}', enabled: notUsed[id] != true),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: notUsed[id] == true,
            onChanged: admin ? (v) => setState(() => notUsed[id] = v == true) : null,
            title: Text(tr('Not used')),
            controlAffinity: ListTileControlAffinity.leading,
          ),
        ]));
      }
    } else if (c.auth == 'google') {
      fields.addAll(_googleFields(context, src, admin));
    } else {
      fields.add(NoteLine(tr('Nothing to paste.'), padding: const EdgeInsets.only(bottom: 8)));
    }

    return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 32), children: [
      Row(children: [
        if (hasBrandLogo(connLogo(c))) Padding(padding: const EdgeInsets.only(right: 10), child: BrandLogo(connLogo(c), size: 32)),
        Expanded(child: Text(tr(c.desc), style: TextStyle(color: col.text2, height: 1.4))),
      ]),
      const SizedBox(height: 14),
      Panel(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(children: [
          FactRow(tr('Status'), Align(alignment: Alignment.centerLeft, child: connStatusPill(st))),
          FactRow(tr('Price'), Text([tr(c.price), if (tool.map['price'] != null) '${c.auth == 'app' ? '' : '${tr('after that')} '}${tr('${tool!['price']}')}'].join(' · '))),
          FactRow(tr('Limit'), Text(tr(c.limit))),
          FactRow(tr('Refills'), Text(tr(_resets[c.id] ?? 'Not published'))),
          FactRow(tr('Runs'), Text(tr(runs))),
          if (engines.isNotEmpty)
            FactRow(tr('Engines'), Wrap(spacing: 8, runSpacing: 4, children: [for (final e in engines) Row(mainAxisSize: MainAxisSize.min, children: [BrandLogo(e, size: 14), const SizedBox(width: 4), Text(rankEngines.where((x) => x.$1 == e).firstOrNull?.$2 ?? e)])])),
          FactRow(tr('Used by'), Text(usedBy)),
        ]),
      ),
      if (st.status == 'failing' && st.error.isNotEmpty) NoteLine(tr(st.error), tone: Tone.crit, padding: const EdgeInsets.only(bottom: 12)),
      if (connWhere(c) != null) NoteLine(connWhere(c)!, padding: const EdgeInsets.only(bottom: 12)),
      if (c.note != null) NoteLine(tr(c.note!), padding: const EdgeInsets.only(bottom: 12)),
      ..._paidSwitch(c, tool, admin),
      ...fields,
      if (canTest) ...[
        Text(tr('Stored encrypted; only the last 4 characters show.'), style: TextStyle(color: col.muted, fontSize: 12.5)),
        const SizedBox(height: 8),
        Row(children: [
          OutlinedButton(onPressed: busy ? null : () => test(src), child: Text(tr(busy ? 'Testing…' : 'Test'))),
        ]),
      ],
      if (result != null) Padding(padding: const EdgeInsets.only(top: 10), child: result!),
      if (tool != null && tool['left'].number != null && (tool['of'].number ?? 0) > 0 && c.group == 'serp') ...[
        SubHead(tr('Credits'), padding: const EdgeInsets.only(top: 16, bottom: 6)),
        ShareBar(tool['left'].number! / tool['of'].number! * 100),
        const SizedBox(height: 5),
        Text('${Fmt.n(tool['left'].number)} ${tr('of')} ${Fmt.n(tool['of'].number)} ${tr('left')} · ${tr('${tool['refills'] ?? ''}')}', style: TextStyle(color: col.text2, fontSize: 12.5)),
      ],
      if (sourceOf[c.id] != null) ...[
        SubHead(tr('Which sites?'), padding: const EdgeInsets.only(top: 16, bottom: 4)),
        RadioGroup<bool>(
          groupValue: scopeSome,
          onChanged: (v) => admin ? setState(() => scopeSome = v == true) : null,
          child: Column(children: [
            RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: false, enabled: admin, title: Text(tr('All sites, also new ones'))),
            RadioListTile<bool>(contentPadding: EdgeInsets.zero, value: true, enabled: admin, title: Text(tr('Only these sites'))),
          ]),
        ),
        if (scopeSome)
          for (final s in sites)
            CheckboxListTile(
              contentPadding: const EdgeInsets.only(left: 24),
              controlAffinity: ListTileControlAffinity.leading,
              value: keptSites.contains(s['id'].integer),
              onChanged: admin ? (v) => setState(() => v == true ? keptSites.add(s['id'].integer!) : keptSites.remove(s['id'].integer)) : null,
              title: Text('${s['host']}'),
            ),
        Text(tr('Sites left out won\'t use it.'), style: TextStyle(color: col.muted, fontSize: 12.5)),
      ],
      if (steps.isNotEmpty)
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            initiallyExpanded: !(canTest && st.status != 'off'),
            title: Text('${tr(c.auth == 'browser' ? 'How to use it' : c.auth == 'none' ? 'How it works' : 'How to connect')} · ${steps.length} ${tr(steps.length == 1 ? 'step' : 'steps')}', style: const TextStyle(fontWeight: FontWeight.w600)),
            children: [
              StepsList(steps),
              if (c.risk != null) NoteLine(tr(c.risk!), tone: Tone.warn, padding: const EdgeInsets.only(bottom: 10)),
              if (c.url != null && !steps.any((s) => s.url != null))
                Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => openLink(c.url!), icon: const Icon(LucideIcons.externalLink, size: 15), label: Text(tr('Official page')))),
            ],
          ),
        ),
      if (c.id == 'clarity' && admin) ...[const SizedBox(height: 8), const _ClarityUploads()],
      const SizedBox(height: 18),
      if (admin && c.auth != 'none' && c.auth != 'app')
        FilledButton(onPressed: busy ? null : () => save(src, st), child: Text(tr('Save'))),
      if (admin && (st.status == 'ok' || st.status == 'failing' || (c.group == 'serp' && st.last4.isNotEmpty)) && c.auth != 'app' && c.id != 'google' && c.id != 'clarity')
        TextButton(onPressed: busy ? null : disconnect, style: TextButton.styleFrom(foregroundColor: col.down), child: Text(tr('Disconnect'))),
      if (!admin) NoteLine(tr('Only an admin can do that.'), padding: const EdgeInsets.only(top: 8)),
    ]);
  }

  /// Paid use for a search tool (keywords-real.js connExtras): every search costs, so it stays off until switched on.
  List<Widget> _paidSwitch(Conn c, Map<String, Object?>? tool, bool admin) {
    if (tool == null || (c.group != 'serp' && c.id != 'semscraper')) return const [];
    final col = C.of(context);
    Future<void> flip(bool on) async {
      final ok = await act(context, () => Api.instance.put('tools/${Uri.encodeComponent('${tool['name']}')}/paid', {'on': on}));
      if (ok) await reload(ref, toolsReq);
    }

    if (tool['always_paid'] == true) {
      return [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: tool['paid_on'] == true,
          onChanged: admin && tool['connected'] == true ? flip : null,
          title: Text(tr(c.group == 'serp' ? 'Allow paid use' : 'Also check rankings and AI Overviews with it')),
          subtitle: Text(tr('Paid on every search: €0.30 per 1,000. Every Refresh shows its price in euros before anything is spent.'), style: TextStyle(color: col.muted, fontSize: 12.5)),
        ),
        if (tool['free_serps_left'].number != null)
          NoteLine(trf("About {n} of the first {of} free Semscraper searches left, by the app's count. Free ones cost nothing.", {'n': Fmt.n(tool['free_serps_left'].number), 'of': Fmt.n(tool['free_serps_of'].number ?? 1000)}), padding: const EdgeInsets.only(bottom: 10)),
      ];
    }
    if (tool['paid_per'] == null) {
      return tool['auth'] == 'key' || tool['auth'] == 'key+zone' ? [NoteLine(tr('No pay-as-you-go price: paid use unavailable.'), padding: const EdgeInsets.only(bottom: 10))] : const [];
    }
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: tool['paid_on'] == true,
        onChanged: admin ? flip : null,
        title: Text(tr('Allow paid use')),
        subtitle: Text(tr('Refresh still uses free credits first; each run asks its own limit.'), style: TextStyle(color: col.muted, fontSize: 12.5)),
      ),
    ];
  }

  List<Widget> _googleFields(BuildContext context, Map<String, Object?> src, bool admin) {
    final col = C.of(context);
    final google = src['google'].list.map((e) => e.map).toList();
    final sites = src['sites'].list.map((e) => e.map).toList();
    final out = <Widget>[];
    if (google.isNotEmpty) {
      out.add(SubHead(tr('Google connections'), padding: const EdgeInsets.only(bottom: 6)));
      for (final g in google) {
        out.add(Panel(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${g['label']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('${tr(g['kind'] == 'robot' ? 'Robot key' : 'OAuth keys')} · ${g['last4']}', style: TextStyle(color: col.text2, fontSize: 12.5)),
            if (g['robot_email'] != null && g['robot_email'] != g['label']) CopyRow('${g['robot_email']}'),
            if (g['last_error'] != null) NoteLine('${g['last_error']}', tone: Tone.crit, padding: const EdgeInsets.only(top: 4)),
            if (admin)
              Row(children: [
                TextButton(
                  onPressed: busy
                      ? null
                      : () async {
                          setState(() => busy = true);
                          try {
                            showGoogle(asMap(await Api.instance.post('google-connections/${g['id']}/test', {})), sites);
                            await reload(ref, sourcesReq);
                          } on ApiError catch (e) {
                            sayError(e.message);
                          } finally {
                            if (mounted) setState(() => busy = false);
                          }
                        },
                  child: Text(tr('Test')),
                ),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: col.down),
                  onPressed: busy
                      ? null
                      : () async {
                          final ok = await confirmAction(context, title: tr('Remove this Google connection?'), detail: tr('Sites keep their data, and stop updating until they use another one.'), confirm: tr('Remove'), danger: true);
                          if (!ok || !context.mounted) return;
                          if (await act(context, () => Api.instance.delete('google-connections/${g['id']}'), done: 'Disconnected')) await reloadAll();
                        },
                  child: Text(tr('Remove')),
                ),
              ]),
          ]),
        ));
      }
      if (admin) {
        out.add(Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(onPressed: () => setState(() => showAdd = !showAdd), icon: Icon(showAdd ? LucideIcons.minus : LucideIcons.plus, size: 16), label: Text(tr('Add another Google connection'))),
        ));
      }
    }
    if (showAdd && admin) {
      final rk = robotKey();
      out.add(NoteLine(tr('Done once, by whoever runs Google for the team. About 20 minutes.'), padding: const EdgeInsets.only(bottom: 8)));
      out.add(Text(tr('Which kind of key?'), style: const TextStyle(fontWeight: FontWeight.w600)));
      out.add(RadioGroup<String>(
        groupValue: kind,
        onChanged: (v) => setState(() => kind = v ?? 'robot'),
        child: Column(children: [
          RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'robot', title: Text('${tr('Robot key')} · ${tr('Suggested')}'), subtitle: Text(tr('A Google service account. No token, never expires.'))),
          RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'oauth', title: Text(tr('OAuth keys')), subtitle: Text(tr('Client ID, secret and refresh token from your Google account. More steps.'))),
        ]),
      ));
      out.add(Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: ValueKey(kind),
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: google.isEmpty,
          title: Text(tr('How to get these keys'), style: const TextStyle(fontWeight: FontWeight.w600)),
          children: [
            StepsList(kind == 'robot' ? googleRobotSteps : googleOauthSteps),
            NoteLine(tr(kind == 'robot' ? googleRobotNote : googleOauthNote), padding: const EdgeInsets.only(bottom: 10)),
          ],
        ),
      ));
      if (kind == 'robot') {
        out.add(LabeledField(
          label: tr('Robot key file (JSON)'),
          child: TextField(
            controller: json,
            minLines: 4,
            maxLines: 8,
            autocorrect: false,
            enableSuggestions: false,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: InputDecoration(
              hintText: google.isEmpty ? tr('Paste the JSON key') : '${tr('Robot key saved')} (${google.first['last4']}). ${tr('Paste a new one to replace it.')}',
              errorText: rk.bad ? tr("That isn't the whole key file. Paste everything in the file, from the first { to the last }.") : null,
              errorMaxLines: 3,
            ),
          ),
        ));
        if (rk.email != null) {
          out.add(Text(tr('Add this email in Search Console and Google Analytics'), style: TextStyle(color: col.text2, fontSize: 12.5)));
          out.add(CopyRow(rk.email!));
          out.add(const SizedBox(height: 10));
        }
      } else {
        out.add(Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(controller: client, obscureText: true, decoration: InputDecoration(labelText: tr('Client ID')))));
        out.add(Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(controller: secret, obscureText: true, decoration: InputDecoration(labelText: tr('Client secret')))));
        out.add(Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(controller: refresh, obscureText: true, decoration: InputDecoration(labelText: tr('Refresh token')))));
      }
    }
    // Which site uses what: each site's Search Console and GA4 property.
    out.add(SubHead(tr('Which site uses what'), padding: const EdgeInsets.only(top: 10, bottom: 4)));
    out.add(Text(tr('Not used is fine: no alert is raised.'), style: TextStyle(color: col.muted, fontSize: 12.5)));
    if (scOptions.isEmpty && gaOptions.isEmpty && google.isNotEmpty) out.add(NoteLine(tr('Press Test to list the properties this key can see.'), padding: const EdgeInsets.only(top: 6)));
    for (final s in sites) {
      final id = s['id'].integer!;
      out.add(Panel(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${s['host']}', style: const TextStyle(fontWeight: FontWeight.w700), textDirection: TextDirection.ltr),
          const SizedBox(height: 8),
          _PropPicker(label: 'Search Console', value: props['$id|sc'] ?? '', options: [for (final o in scOptions) (o, o)], hint: 'sc-domain:example.com', enabled: admin, onChanged: (v) => setState(() => props['$id|sc'] = v)),
          const SizedBox(height: 8),
          _PropPicker(label: 'GA4', value: props['$id|ga4'] ?? '', options: [for (final p in gaOptions) ('${p['id']}', '${p['name']} (${p['id']})')], hint: '123456789', enabled: admin, onChanged: (v) => setState(() => props['$id|ga4'] = v)),
          if (google.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _PropPicker(
                label: tr('Google connection'),
                value: '${propConn[id] ?? google.first['id']}',
                options: [for (final g in google) ('${g['id']}', '${g['label']}')],
                enabled: admin,
                typed: false,
                onChanged: (v) => setState(() => propConn[id] = int.parse(v)),
              ),
            ),
          if ((props['$id|sc'] ?? '').isEmpty && scOptions.isNotEmpty)
            NoteLine(
              trf(google.any((g) => g['robot_email'] != null) ? "{host} isn't shared with {robot} in Search Console yet. Add it as a user there, then press Test again." : "{host} isn't in this key's Search Console list yet. Share the property with it, then press Test again.",
                  {'host': s['host'], 'robot': google.where((g) => g['robot_email'] != null).firstOrNull.map['robot_email'] ?? ''}),
              tone: Tone.crit,
              padding: const EdgeInsets.only(top: 6),
            ),
        ]),
      ));
    }
    return out;
  }
}

/// A property choice: the ones the key sees, Not used, or one typed by hand.
class _PropPicker extends StatelessWidget {
  const _PropPicker({required this.label, required this.value, required this.options, required this.onChanged, this.hint = '', this.enabled = true, this.typed = true});
  final String label, value, hint;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final bool enabled, typed;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final shown = options.where((o) => o.$1 == value).firstOrNull?.$2 ?? (value.isEmpty ? tr('Not used') : value);
    return Row(children: [
      SizedBox(width: 110, child: Text(label, style: TextStyle(color: c.text2, fontSize: 13))),
      Expanded(
        child: OutlinedButton(
          onPressed: !enabled
              ? null
              : () async {
                  final v = await pickOne<String>(context, title: label, current: value, options: [
                    ...options,
                    if (!options.any((o) => o.$1 == value) && value.isNotEmpty) (value, value),
                    if (typed) ('', tr('Not used')),
                    if (typed) ('__other', tr('Type another…')),
                  ]);
                  if (v == null || !context.mounted) return;
                  if (v == '__other') {
                    final t = await askText(context, title: label, hint: hint, initial: value);
                    if (t != null) onChanged(t.trim());
                  } else {
                    onChanged(v);
                  }
                },
          child: Row(children: [
            Expanded(child: Text(shown, overflow: TextOverflow.ellipsis, style: TextStyle(color: value.isEmpty ? c.muted : c.text))),
            const Icon(LucideIcons.chevronDown, size: 16),
          ]),
        ),
      ),
    ]);
  }
}

/// Clarity's two uploads (settings-live.js): the old archive (one .json) and dashboard downloads (several .csv). Each is read
/// first (preview=1) to show what it adds, then added on the person's yes.
class _ClarityUploads extends ConsumerStatefulWidget {
  const _ClarityUploads();
  @override
  ConsumerState<_ClarityUploads> createState() => _ClarityUploadsState();
}

class _ClarityUploadsState extends ConsumerState<_ClarityUploads> {
  List<PickedFile> archive = [], reports = [];
  int? reportSite;
  Widget? archiveResult, reportResult;
  bool busy = false;

  String days(num? n) => '${Fmt.n(n)} ${tr(n == 1 ? 'day' : 'days')}';

  Future<void> sendArchive(bool preview) async {
    if (archive.isEmpty) return;
    setState(() {
      busy = true;
      archiveResult = Text(tr(preview ? 'Reading the file…' : 'Adding the days…'));
    });
    try {
      final form = FormData()..files.add(MapEntry('file', archive.first.part));
      if (preview) form.fields.add(const MapEntry('preview', '1'));
      final a = asMap(await Api.instance.upload('clarity-archive', form));
      final sites = a['sites'].list.map((e) => e.map).toList();
      final toAdd = sites.fold<num>(0, (n, s) => n + (s['added'].number ?? 0));
      if (!preview) {
        forgetAll(ref);
        if (mounted) toast(context, '${days(toAdd)} ${tr('added')}');
      }
      final missing = a['missing_sites'].list.map((e) => e.map).toList();
      setState(() => archiveResult = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final s in sites)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${s['host']}'),
                subtitle: Text('${days(s['added'].number)} ${tr(preview ? 'to add' : 'added')}${(s['kept'].number ?? 0) > 0 ? ', ${days(s['kept'].number)} ${tr('already here')}' : ''}${s['first_day'] != null ? ' · ${dayOf(s['first_day'])} – ${dayOf(s['last_day'])}' : ''}'),
              ),
            if (missing.isNotEmpty)
              NoteLine('${tr("These sites aren't in the app, so their days are skipped. Add them as your sites, then upload again:")} ${missing.map((s) => '${s['host']} (${days(s['days'].number)})').join(', ')}', tone: Tone.warn),
            if (!preview) NoteLine(tr('Now on Content, for periods that include those dates.')),
            if (preview && toAdd > 0) Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => sendArchive(false), child: Text('${tr('Add')} ${days(toAdd)}'))),
            if (preview && toAdd == 0) NoteLine(tr('Nothing new to add.')),
          ]));
    } on ApiError catch (e) {
      setState(() => archiveResult = NoteLine(tr(e.message), tone: Tone.crit));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> sendReports(bool preview) async {
    if (reports.isEmpty) return;
    setState(() {
      busy = true;
      reportResult = Text(tr(preview ? 'Reading the files…' : 'Adding them…'));
    });
    try {
      final form = FormData();
      for (final f in reports) {
        form.files.add(MapEntry('file', f.part));
      }
      if (reportSite != null) form.fields.add(MapEntry('site_id', '$reportSite'));
      if (preview) form.fields.add(const MapEntry('preview', '1'));
      final a = asMap(await Api.instance.upload('clarity-reports', form));
      final files = a['files'].list.map((e) => e.map).toList();
      final good = files.where((f) => f['error'] == null).length;
      if (!preview) {
        forgetAll(ref);
        if (mounted) toast(context, '${Fmt.n(good)} ${tr(good == 1 ? 'file added' : 'files added')}');
      }
      const kindWord = {'dashboard': 'Dashboard', 'ai': 'AI visibility'};
      setState(() => reportResult = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final f in files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${f['error'] != null ? f['file'] : f['host']}'),
                subtitle: f['error'] != null
                    ? Text(tr('${f['error']}'), style: TextStyle(color: C.of(context).down))
                    : Text('${f['kinds'].list.map((k) => '${tr(kindWord['${k.map['kind']}'] ?? '${k.map['kind']}')}${k.map['replaces'] == true ? ' (${tr(preview ? 'replaces the current one' : 'replaced')})' : ''}').join(', ')} · ${dayOf(f['period_start'])} – ${dayOf(f['period_end'])}'),
              ),
            if (!preview) NoteLine(tr('Now on Content and AI search.')),
            if (preview && good > 0) Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: () => sendReports(false), child: Text('${tr('Add')} ${Fmt.n(good)} ${tr(good == 1 ? 'file' : 'files')}'))),
          ]));
    } on ApiError catch (e) {
      setState(() => reportResult = NoteLine(tr(e.message), tone: Tone.crit));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    Widget fold(String title, List<Widget> children) => Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(tilePadding: EdgeInsets.zero, title: Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w600)), expandedCrossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      fold('Clarity dashboard downloads', [
        Text(tr('In Clarity, Dashboard → Export, for each site. Upload the .csv files here, several at once; each keeps its own period. They show on Content and AI search.'), style: TextStyle(color: c.text2, fontSize: 13)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            final v = await pickOne<int?>(context, title: tr('Site'), current: reportSite, options: [(null, tr('From the file')), for (final s in sites) (s.id, s.host)]);
            setState(() => reportSite = v);
            if (reports.isNotEmpty) sendReports(true);
          },
          child: Text('${tr('Site')}: ${reportSite == null ? tr('From the file') : sites.where((s) => s.id == reportSite).firstOrNull?.host ?? ''}'),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final f = await pickFiles(extensions: ['csv'], many: true);
                  if (f.isEmpty) return;
                  reports = f;
                  sendReports(true);
                },
          icon: const Icon(LucideIcons.arrowUp, size: 16),
          label: Text(reports.isEmpty ? tr('Files') : reports.map((f) => f.name).join(', ')),
        ),
        ?reportResult,
      ]),
      fold('Old Clarity data', [
        Text(tr('Upload the file scripts/clarity_archive_export.py made on your Mac. It only adds missing days, so uploading twice is safe.'), style: TextStyle(color: c.text2, fontSize: 13)),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: busy
              ? null
              : () async {
                  final f = await pickFiles(extensions: ['json']);
                  if (f.isEmpty) return;
                  archive = f;
                  sendArchive(true);
                },
          icon: const Icon(LucideIcons.arrowUp, size: 16),
          label: Text(archive.isEmpty ? tr('File') : archive.first.name),
        ),
        ?archiveResult,
      ]),
    ]);
  }
}
