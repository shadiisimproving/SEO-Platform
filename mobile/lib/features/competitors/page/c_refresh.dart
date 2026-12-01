import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/sheets.dart';
import 'c_shared.dart';

/// "Refresh" for keywords picked on a competitor's page: the Keywords screen's own Refresh flow (keywords-real.js
/// openRefresh / updatePreview / confirmRefresh), on the phone. POST refresh/preview shows what it spends, nothing runs
/// before Confirm, then POST refresh/runs starts it. Automatic tools, free ones first, no paid credits.
/// Returns the run (its id and status), or null when nothing started.
Future<Map<String, dynamic>?> refreshKeywords(BuildContext context, {required List<int> ids, required String engine, required int siteId}) {
  return openSheet<Map<String, dynamic>>(context, title: tr('Refresh'), builder: (_) => _RefreshSheet(ids: ids, engine: engine, siteId: siteId));
}

class _RefreshSheet extends StatefulWidget {
  const _RefreshSheet({required this.ids, required this.engine, required this.siteId});
  final List<int> ids;
  final String engine;
  final int siteId;
  @override
  State<_RefreshSheet> createState() => _RefreshSheetState();
}

class _RefreshSheetState extends State<_RefreshSheet> {
  Map<String, dynamic>? _preview;
  String? _error;
  bool _recent = false, _busy = false;
  int _asked = 0;
  final String _token = 'm${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${math.Random().nextInt(1 << 30).toRadixString(36)}';

  Map<String, Object?> _body() => {
        'keyword_ids': widget.ids,
        'engines': [widget.engine],
        'depth': 10,
        'mode': 'auto',
        'picked': <String>[],
        'include_recent': _recent,
        'allow_paid': false,
      };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final asked = ++_asked;
    setState(() {
      _error = null;
      _preview = null;
    });
    try {
      final a = asMap(await Api.instance.post('refresh/preview', _body()));
      if (mounted && asked == _asked) setState(() => _preview = a);
    } on ApiError catch (e) {
      if (mounted && asked == _asked) setState(() => _error = tr(e.message));
    }
  }

  Future<void> _confirm() async {
    setState(() => _busy = true);
    try {
      final run = asMap(await Api.instance.post('refresh/runs', {..._body(), 'token': _token}));
      if (mounted) Navigator.pop(context, run);
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = tr(e.message);
        });
      }
    }
  }

  String _money(Map<String, dynamic> a) {
    final loc = Words.lang == 'fr' ? 'fr_FR' : 'en_GB';
    final usd = a.n('cost') ?? 0, eur = a.n('cost_eur') ?? 0;
    return [
      if (usd > 0) NumberFormat.currency(locale: loc, symbol: r'$').format(usd),
      if (eur > 0) NumberFormat.currency(locale: loc, symbol: '€', decimalDigits: eur < 0.01 ? 4 : 2).format(eur),
    ].join(' + ');
  }

  String _p(num n, String one, String other, Map<String, Object?> v) => trf(n == 1 ? one : other, {'n': Fmt.n(n), ...v});

  /// One plain line: what this spends from each tool's free searches, what is paid, and what it costs (costLine).
  String _costLine(Map<String, dynamic> a) {
    final parts = <String>[];
    for (final p in a.ms('tools').where((p) => (p.i('checks') ?? 0) > 0)) {
      final tool = tr(p.s('name') ?? '');
      final checks = p.i('checks') ?? 0, credits = p.i('credits') ?? 0, paid = p.i('paid_credits') ?? 0;
      if (p['left'] == null) parts.add(_p(checks, '{n} {tool} search, no credits needed', '{n} {tool} searches, no credits needed', {'tool': tool}));
      if (p['left'] != null && credits > 0) parts.add(_p(credits, 'Uses {n} of your {left} free {tool} search', 'Uses {n} of your {left} free {tool} searches', {'tool': tool, 'left': Fmt.n(p.n('left'))}));
      if (paid > 0) parts.add(_p(paid, '{n} paid {tool} search', '{n} paid {tool} searches', {'tool': tool}));
    }
    final paidAny = (a.n('cost') ?? 0) > 0 || (a.n('cost_eur') ?? 0) > 0;
    final end = paidAny ? tr('Up to {money}.').replaceAll('{money}', _money(a)) : tr('No charge.');
    return '${parts.join(' · ')}${parts.isEmpty ? '' : '. '}$end';
  }

  String _confirmWords(Map<String, dynamic> a) {
    final used = a.ms('tools').where((p) => (p.i('checks') ?? 0) > 0);
    final n = used.fold<int>(0, (s, p) {
      final credits = (p.i('credits') ?? 0) + (p.i('paid_credits') ?? 0);
      return s + (p['left'] == null ? (p.i('checks') ?? 0) : (credits > 0 ? credits : (p.i('checks') ?? 0)));
    });
    final label = _p(n, 'Refresh · {n} search', 'Refresh · {n} searches', {});
    final paidAny = (a.n('cost') ?? 0) > 0 || (a.n('cost_eur') ?? 0) > 0;
    return paidAny ? tr('{label} · up to {money}').replaceAll('{label}', label).replaceAll('{money}', _money(a)) : label;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final a = _preview;
    Widget note(IconData icon, Color col, String text) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, size: 16, color: col), const SizedBox(width: 8), Expanded(child: Text(text, style: TextStyle(color: c.text2, fontSize: 13)))]),
        );
    final children = <Widget>[
      Text(many(widget.ids.length, '{n} keyword', '{n} keywords'), style: TextStyle(color: c.text2)),
      const SizedBox(height: 4),
      Row(children: [Text('${tr('Engines')}: ', style: TextStyle(color: c.text2)), ToolLogos(engine: widget.engine), Text(engineName(widget.engine)), Text(' · ${tr('Top')} 10', style: TextStyle(color: c.text2))]),
      Text(tr('Automatic: free first'), style: TextStyle(color: c.text2, fontSize: 13)),
    ];
    if (_error != null) children.add(note(LucideIcons.octagonAlert, c.down, _error!));
    if (a == null && _error == null) children.add(const Padding(padding: EdgeInsets.all(18), child: Center(child: CircularProgressIndicator(strokeWidth: 2.5))));
    if (a != null) {
      final checks = a.i('checks') ?? 0;
      children.add(Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: checks > 0 ? c.warnPale : c.sunk, borderRadius: BorderRadius.circular(10)),
        child: Row(children: [
          Icon(LucideIcons.coins, size: 18, color: checks > 0 ? c.warn : c.muted),
          const SizedBox(width: 8),
          Expanded(child: Text(checks > 0 ? _costLine(a) : tr('Nothing to check.'), style: TextStyle(color: checks > 0 ? c.warn : c.text2, fontWeight: FontWeight.w600))),
        ]),
      ));
      final noTools = a.l('no_tools_for');
      if (noTools.isNotEmpty) {
        children.add(note(LucideIcons.triangleAlert, c.warn, '${tr('No tool can search')} ${noTools.map((e) => engineName('$e')).join(', ')}. ${tr('It will be skipped.')} ${tr('Connect one in Settings.')}'));
      }
      final runsOut = a.i('runs_out_after');
      if (runsOut != null) children.add(note(LucideIcons.triangleAlert, c.warn, '${tr('Runs out after')} ${Fmt.n(runsOut)} ${tr(runsOut == 1 ? 'check' : 'checks')}.'));
      final running = a.ms('running').toList();
      if (running.isNotEmpty) {
        children.add(note(LucideIcons.info, c.text2, '${tr('Already refreshing:')} ${running.take(5).map((x) => x.s('keyword') ?? '').join(', ')}${running.length > 5 ? ' +${running.length - 5}' : ''}'));
      }
      final recent = a.ms('recent').toList();
      if (recent.isNotEmpty || _recent) {
        if (recent.isNotEmpty) {
          children.add(Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text('${tr('Checked within')} ${Fmt.n(a.n('just_checked_hours'))} ${tr('h, left out:')} ${recent.take(5).map((x) => x.s('keyword') ?? '').join(', ')}${recent.length > 5 ? ' +${recent.length - 5}' : ''}',
                style: TextStyle(color: c.text2, fontSize: 13)),
          ));
        }
        children.add(SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr('Refresh them too')),
          value: _recent,
          onChanged: (v) {
            setState(() => _recent = v);
            _load();
          },
        ));
      }
      children.add(const SizedBox(height: 14));
      children.add(FilledButton(onPressed: checks > 0 && !_busy ? _confirm : null, child: Text(checks > 0 ? _confirmWords(a) : tr('Refresh'))));
      final used = a.ms('tools').where((p) => (p.i('checks') ?? 0) > 0).toList();
      if (used.isNotEmpty && used.every((p) => p['left'] == null && (p.i('paid_credits') ?? 0) == 0)) {
        children.add(Padding(padding: const EdgeInsets.only(top: 6), child: Center(child: Text(tr('Free tools only'), style: TextStyle(color: c.text2, fontSize: 12.5)))));
      }
    }
    children.add(TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

/// One line about a run while it goes and once it ends (the Keywords tray's words).
String runWords(Map<String, dynamic> run) {
  final status = run.s('status');
  final done = run.i('done') ?? 0, failed = run.i('failed') ?? 0, total = run.i('total') ?? 0;
  if (status == 'queued' || status == 'running') return '${tr('Refreshing')} · ${Fmt.n(done + failed)} / ${Fmt.n(total)}';
  final saved = '${Fmt.n(done)} ${tr('saved')}${failed > 0 ? ' · ${Fmt.n(failed)} ${tr('failed')}' : ''}';
  if (status == 'cancelled') return '${tr('Stopped')} · $saved';
  if (status == 'stopped') return '${tr(RegExp('No free tools left').hasMatch(run.s('stop_reason') ?? '') ? 'Stopped: no free tools left' : 'Stopped')} · $saved';
  return '${tr('Finished')} · $saved';
}
