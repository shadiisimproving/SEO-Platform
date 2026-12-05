import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import 'common.dart';
import 'health_test.dart' show AlertBanner;

/// Site health → Uptime (design/mockups/uptime.js): is each of my sites up, and when do its certificate and domain name
/// run out. Unknown is shown as unknown, never as up.

const _why = {
  'never_checked': 'Not checked', 'too_old': 'No recent check.', 'not_watching': 'Watching is off.', 'turned_away': 'The site blocked the app.',
  'robots': 'Its robots.txt blocks the app.', 'rate_limited': 'The site asked to slow down.', 'our_connection': 'This computer had no internet.',
  'refused': 'Not a public website, so not read.', 'server_error': 'The server answered with an error.', 'page_error': 'The start page answered with an error.',
  'no_answer': "The site didn't answer, twice.", 'redirect_loop': 'The start page redirects too many times.',
};
const _whyTips = {
  'rate_limited': "So this check can't tell whether it's up.", 'our_connection': 'So this says nothing about the site.',
  'never_checked': 'On the live site this runs by itself. On this Mac, only when you press Run.', 'turned_away': "So this check can't tell whether it's up.",
  'robots': "It doesn't let the app read the start page, so this check can't tell whether it's up.",
};
const _outage = {'server_error': 'Server error', 'page_error': 'Page error', 'no_answer': 'No answer', 'redirect_loop': 'Too many redirects'};

class UptimeView extends ConsumerStatefulWidget {
  const UptimeView({super.key});
  @override
  ConsumerState<UptimeView> createState() => _UptimeViewState();
}

class _UptimeViewState extends ConsumerState<UptimeView> {
  bool _ready = false;
  String? _failed;
  List<Map<String, dynamic>> _sites = [], _alerts = [];
  num _every = 15, _stale = 45, _alertDays = 14;
  final _checking = <int>{};
  bool _showAll = false;
  Timer? _fresh;

  @override
  void initState() {
    super.initState();
    _load();
    // Read again every minute while on screen, so "Online" never goes stale (uptime.js keepFresh).
    _fresh = Timer.periodic(const Duration(minutes: 1), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _fresh?.cancel();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final a = asMap(await Api.instance.get('uptime/sites'));
      _sites = a.ms('sites');
      _every = a.n('every_minutes') ?? _every;
      _stale = a.n('unknown_after_minutes') ?? _stale;
      _alertDays = a.n('alert_days') ?? _alertDays;
      _failed = null;
      try {
        _alerts = asMap(await Api.instance.get('alerts')).ms('alerts');
      } catch (_) {}
    } on ApiError catch (e) {
      if (!quiet) _failed = e.message;
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _seen(int id) async {
    setState(() => _alerts = [for (final a in _alerts) a.i('id') == id ? {...a, 'seen': true} : a]);
    try {
      await Api.instance.post('alerts/$id/seen', {'seen': true});
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  void _replace(Map<String, dynamic> s) => setState(() => _sites = [for (final x in _sites) x.i('id') == s.i('id') ? s : x]);

  Future<void> _check(Map<String, dynamic> s) async {
    final id = s.i('id')!;
    if (_checking.contains(id)) return;
    final before = s.s('last_checked_at');
    setState(() => _checking.add(id));
    void stop(String? message) {
      if (!mounted) return;
      setState(() => _checking.remove(id));
      if (message != null) toast(context, message);
    }

    try {
      await Api.instance.post('uptime/sites/$id/check', {});
    } on ApiError catch (e) {
      stop(tr(e.message));
      return;
    }
    final started = DateTime.now();
    while (mounted) {
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      try {
        await _load(quiet: true);
      } catch (_) {}
      final now = _sites.where((x) => x.i('id') == id).firstOrNull;
      if (now != null && now.s('last_checked_at') != before) {
        stop('${now.s('host')}: ${tr(now['state'] == 'up' ? 'Online' : now['state'] == 'down' ? 'Offline' : 'Unknown')}');
        return;
      }
      if (DateTime.now().difference(started) > const Duration(seconds: 90)) {
        stop(tr('Still waiting. Come back soon.'));
        return;
      }
    }
  }

  Future<void> _patch(int id, Map<String, Object?> body, String done) async {
    try {
      final r = asMap(await Api.instance.patch('uptime/sites/$id', body));
      _replace(r);
      if (mounted) toast(context, tr(done));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
      _load(quiet: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (!_ready) return const Loading(blocks: 3);
    if (_failed != null) {
      return Failed(ApiError(_failed!), onRetry: () {
        setState(() {
          _ready = false;
          _failed = null;
        });
        _load();
      });
    }
    if (_sites.isEmpty) return Empty(tr('No sites added yet'), detail: tr('Add your own site first.'), icon: LucideIcons.globe);
    final picked = ref.watch(siteHostProvider);
    final shown = picked != null && !_showAll ? _sites.where((s) => s.s('host') == picked).toList() : _sites;
    const order = {'down': 0, 'unknown': 1, 'up': 2};
    final sorted = [...shown]..sort((a, b) {
        final o = (order[a.s('state')] ?? 1).compareTo(order[b.s('state')] ?? 1);
        return o != 0 ? o : (a.s('host') ?? '').compareTo(b.s('host') ?? '');
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (shown.isNotEmpty) _kpis(context, shown),
      NoteBox('${trf('Checked every {every} min.', {'every': Fmt.n(_every)})} ${trf('Expiry alerts {days} days ahead.', {'days': Fmt.n(_alertDays)})} '
          '${trf('On the live site each site is read every {every} minutes. After {stale} minutes with no check it shows as Unknown, never as Online.', {'every': Fmt.n(_every), 'stale': Fmt.n(_stale)})}'),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
        child: Wrap(spacing: 14, children: [
          _key(context, c.up, tr('Online')),
          _key(context, c.down, tr('Outage')),
          _key(context, c.line2, tr('Not watched')),
        ]),
      ),
      for (final s in sorted)
        for (final al in _alerts.where((x) => x['seen'] != true && x.i('site_id') == s.i('id') && const ['uptime_down', 'ssl_expiry', 'domain_expiry'].contains(x['kind'])))
          AlertBanner(al, onSeen: () => _seen(al.i('id')!)),
      if (shown.isEmpty)
        Empty(tr('Not one of your own sites'), detail: tr('Uptime watches your own sites only.'), action: tr('Show all your sites'), onAction: () => setState(() => _showAll = true))
      else
        for (final s in sorted) _card(context, s),
    ]);
  }

  Widget _key(BuildContext context, Color col, String word) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: col, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 5),
        Text(word, style: TextStyle(fontSize: 12, color: C.of(context).text2)),
      ]);

  Widget _kpis(BuildContext context, List<Map<String, dynamic>> sites) {
    final up = sites.where((s) => s['state'] == 'up').length, down = sites.where((s) => s['state'] == 'down').length;
    final outages = sites.fold<int>(0, (n, s) => n + s.l('incidents').length);
    // Every check of every site counted once (a site watched a day weighs a day), and never rounded up to 100% when a
    // check failed: "100% · 1 outage" read as a contradiction (99.92 and two sites at 100 averaged and rounded).
    num ups = 0, downs = 0;
    for (final s in sites) {
      if (s.n('uptime_percent') == null) continue;
      for (final d in s.ms('days')) {
        ups += d.n('up') ?? 0;
        downs += d.n('down') ?? 0;
      }
    }
    num? avg = ups + downs == 0 ? null : (ups * 1000 / (ups + downs)).round() / 10;
    if (avg != null && downs > 0 && avg >= 100) avg = math.min(99.99, (ups * 10000 / (ups + downs)).floor() / 100);
    Map<String, dynamic>? soonest(String k) {
      final list = [for (final s in sites) if (s.m(k).s('expires') != null) s.m(k)]..sort((a, b) => a.s('expires')!.compareTo(b.s('expires')!));
      return list.firstOrNull;
    }

    int daysTo(String iso) => Day.parse(iso.substring(0, 10)).difference(DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day)).inDays;
    String expiry(Map<String, dynamic>? e) => e == null ? tr('Unknown') : '${tr('in')} ${Fmt.n(daysTo(e.s('expires')!))} ${tr('days')}';
    final cert = soonest('certificate'), dom = soonest('domain');
    final one = sites.length == 1;
    return KpiGrid([
      Kpi(
        label: tr(one ? 'Status' : 'Sites online'),
        value: one ? tr(up > 0 ? 'Online' : down > 0 ? 'Offline' : 'Unknown') : '${Fmt.n(up)} / ${Fmt.n(sites.length)}',
        warn: down > 0,
        change: one ? _stateTag(sites.first) : null,
        sub: Text(one
            ? (sites.first.s('last_checked_at') != null ? '${tr('Last check')} ${stampWord(sites.first.s('last_checked_at'))}' : tr('Not checked'))
            : down > 0 ? '${Fmt.n(down)} ${tr('offline')}' : sites.length - up > 0 ? '${Fmt.n(sites.length - up)} ${tr('unknown')}' : tr('All answering')),
      ),
      Kpi(label: tr('Online, last 30 days'), value: avg == null ? '—' : '${Fmt.n(avg, decimals: avg == avg.roundToDouble() ? 0 : (avg * 10 == (avg * 10).roundToDouble() ? 1 : 2))}$pctUnit', sub: Text('${Fmt.n(outages)} ${tr(outages == 1 ? 'outage' : 'outages')}')),
      Kpi(label: tr('Security certificate'), value: cert == null ? '—' : dayWord(cert.s('expires')), sub: Text(expiry(cert)), warn: cert != null && cert['state'] != 'ok'),
      Kpi(label: tr('Domain name'), value: dom == null ? '—' : dayWord(dom.s('expires')), sub: Text(expiry(dom)), warn: dom != null && dom['state'] != 'ok'),
    ]);
  }

  Widget _stateTag(Map<String, dynamic> s) => switch (s.s('state')) {
        'up' => StatusTag(Sev.good, tr('Online')),
        'down' => StatusTag(Sev.crit, tr('Offline')),
        _ => StatusTag(Sev.info, tr('Unknown')),
      };

  Widget? _expiryTag(Map<String, dynamic> e) => switch (e.s('state')) {
        'expired' => StatusTag(Sev.crit, tr('Expired')),
        'expiring' => StatusTag(Sev.warn, '${e.n('days_left')} ${tr(e.n('days_left') == 1 ? 'day left' : 'days left')}'),
        'ok' => StatusTag(Sev.good, tr('OK')),
        _ => null,
      };

  Widget _card(BuildContext context, Map<String, dynamic> s) {
    final c = C.of(context);
    final id = s.i('id')!;
    final busy = _checking.contains(id);
    final canEdit = ref.watch(accessProvider).canEdit('health');
    final reason = s.s('reason');
    final days = s.ms('days');
    final cert = s.m('certificate'), dom = s.m('domain');
    Widget fact(String label, Widget value, [Widget? sub]) => Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            DefaultTextStyle.merge(style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700), child: value),
            if (sub != null) Padding(padding: const EdgeInsets.only(top: 3), child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12.5, color: c.text2), child: sub)),
          ]),
        );
    Widget certificate() {
      if (cert['https'] != true) return fact(tr('Security certificate'), Text('—', style: TextStyle(color: c.muted)), Text(tr('No HTTPS.')));
      if (cert['problem'] == 'untrusted') return fact(tr('Security certificate'), StatusTag(Sev.crit, tr("Can't be verified")), Text(tr('Browsers warn visitors.')));
      if (cert.s('expires') == null) return fact(tr('Security certificate'), Text(tr('Unknown'), style: TextStyle(color: c.muted)), Text(tr(cert.s('checked_at') != null ? "Couldn't be read." : 'Not read yet.')));
      return fact(tr('Security certificate'), Text(dayWord(cert.s('expires'))), Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        ?_expiryTag(cert),
        if (cert.s('checked_at') != null) Text('${tr('Read on')} ${Fmt.dayShort(cert.s('checked_at')!.substring(0, 10))}'),
      ]));
    }

    Widget domain() {
      final manual = dom['source'] == 'manual';
      final where = manual
          ? tr('Entered by hand.')
          : dom['problem'] == 'no_rdap'
              ? tr('No public date. Enter it by hand.')
              : dom['problem'] == 'rdap_failed'
                  ? tr("Last known date: the registry didn't answer.")
                  : dom['source'] == 'rdap'
                      ? tr('From the registry')
                      : tr('Not read yet.');
      final showForm = (dom['problem'] == 'no_rdap' || manual) && canEdit;
      return fact('${tr('Domain name')} ${dom.s('name') ?? ''}', dom.s('expires') != null ? Text(dayWord(dom.s('expires'))) : Text(tr('Unknown'), style: TextStyle(color: c.muted)),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [?_expiryTag(dom), Text(where)]),
            if (showForm)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Wrap(spacing: 8, children: [
                  OutlinedButton.icon(
                    icon: const Icon(LucideIcons.calendar, size: 16),
                    label: Text(tr(manual ? 'Change date' : 'Save date')),
                    onPressed: () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: context,
                        helpText: '${tr('Domain expiry date')}: ${s.s('host')}',
                        firstDate: now.subtract(const Duration(days: 365)),
                        lastDate: now.add(const Duration(days: 3650)),
                        initialDate: manual && dom.s('expires') != null ? Day.parse(dom.s('expires')!.substring(0, 10)) : now.add(const Duration(days: 365)),
                      );
                      if (d != null) _patch(id, {'domain_expires_on': Day.iso(d)}, 'Date saved');
                    },
                  ),
                  if (manual) TextButton.icon(icon: const Icon(LucideIcons.x, size: 16), label: Text(tr('Clear')), onPressed: () => _patch(id, {'domain_expires_on': null}, 'Date cleared')),
                ]),
              ),
          ]));
    }

    final percent = s.n('uptime_percent');
    final notWatched = s.n('days_not_watched') ?? 0;
    return Panel(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
          child: Row(children: [
            DomainLogo(s.s('host') ?? '', them: false),
            const SizedBox(width: 8),
            Expanded(child: Text(s.s('host') ?? '', overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
            _stateTag(s),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Text(s.s('last_checked_at') != null ? '${tr('Last check')} ${stampWord(s.s('last_checked_at'))}' : tr('Not checked'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
        if (reason != null && _why[reason] != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 8, 0),
            child: Row(children: [
              Expanded(child: Text('${tr(_why[reason]!)}${s['http_status'] != null && s['state'] == 'down' ? ' (${s['http_status']})' : ''}', style: TextStyle(fontSize: 13, color: s['state'] == 'down' ? c.down : c.text2))),
              if (_whyTips[reason] != null) TapTip(message: tr(_whyTips[reason]!), child: Padding(padding: const EdgeInsets.all(8), child: Icon(LucideIcons.info, size: 15, color: c.muted))),
            ]),
          ),
        if (canEdit) SwitchLine(label: tr('Watch'), value: s['watching'] == true, onChanged: (on) => _patch(id, {'watching': on}, on ? 'Watching on' : 'Watching off')),
        if (canEdit)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: OutlinedButton.icon(
              onPressed: busy ? null : () => _check(s),
              icon: busy ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: c.muted)) : const Icon(LucideIcons.refreshCw, size: 16),
              label: Text(tr(busy ? 'Checking…' : s.s('last_checked_at') != null ? 'Refresh' : 'Check')),
            ),
          ),
        fact(tr('Online, last 30 days'), Text(percent == null ? '—' : '${Fmt.n(percent, decimals: percent == percent.roundToDouble() ? 0 : 2)}$pctUnit'),
            percent == null ? Text(tr('No checks in 30 days')) : notWatched > 0 ? Text('${Fmt.n(notWatched)} ${tr('of')} 30 ${tr(notWatched == 1 ? 'day not watched' : 'days not watched')}.') : null),
        certificate(),
        domain(),
        if (days.isNotEmpty) _strip(context, s, days),
        if (s.l('incidents').isNotEmpty) ...[
          SubHead(compact: true, padding: pagesHeadPad, tr('Outages')),
          for (final i in s.ms('incidents'))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
              child: Row(children: [
                i.s('ended_at') != null ? StatusTag(Sev.info, tr('Ended')) : StatusTag(Sev.crit, tr('Still down')),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${stampWord(i.s('started_at'))} · ${Fmt.n(i.n('minutes'))} min · ${tr(_outage[i.s('reason')] ?? 'Outage')}${i['http_status'] != null ? ' (${i['http_status']})' : ''}',
                      style: TextStyle(fontSize: 12.5, color: c.text2)),
                ),
              ]),
            ),
        ],
      ]),
    );
  }

  Widget _strip(BuildContext context, Map<String, dynamic> s, List<Map<String, dynamic>> days) {
    final c = C.of(context);
    final on = days.where((d) => d['state'] == 'up').length, bad = days.where((d) => d['state'] == 'down').length;
    String tip(Map<String, dynamic> d) =>
        '${dayWord(d.s('day'))}: ${d['state'] == 'up' ? tr('Online') : d['state'] == 'down' ? '${tr('Offline')} (${Fmt.n(d.n('down'))} ${tr('of')} ${Fmt.n((d.n('up') ?? 0) + (d.n('down') ?? 0))} ${tr('checks')})' : tr('Not watched')}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: Semantics(
        container: true,
        label: '${tr('Last 30 days')}: ${Fmt.n(on)} ${tr('online')}, ${Fmt.n(bad)} ${tr('with an outage')}, ${Fmt.n(s.n('days_not_watched') ?? 0)} ${tr('not watched')}',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
            height: 28,
            child: Row(children: [
              for (final d in days)
                Expanded(
                  child: TapTip(
                    message: tip(d),
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(color: d['state'] == 'up' ? c.up : d['state'] == 'down' ? c.down : c.line2, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 4),
          Row(children: [
            Text(dayWord(days.first.s('day')), style: TextStyle(fontSize: 12, color: c.muted)),
            const Spacer(),
            Text(dayWord(days.last.s('day')), style: TextStyle(fontSize: 12, color: c.muted)),
          ]),
        ]),
      ),
    );
  }
}
