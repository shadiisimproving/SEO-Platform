import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';
import 'today_words.dart';

/// Setting a site up (the web's mockup.js setupCard, simpler-screens line): "Set up site: 4 of 6 done", the next step, Hide.
/// The line opens the checklist, where each step but the first can be "Not used" (`PATCH links/sites/<id>` setup_not_used).
/// Shown only when the web shows it: for the site picked, or at All sites the first site with no keywords yet; never to
/// someone with chosen access (setting up is admin work).

final _setupHiddenProvider = NotifierProvider<_SetupHidden, List<String>>(_SetupHidden.new);

class _SetupHidden extends Notifier<List<String>> {
  static const _key = 'setupHidden';
  @override
  List<String> build() => ref.read(prefsProvider).getStringList(_key) ?? const [];
  void hide(String host) {
    state = [...state, host];
    ref.read(prefsProvider).setStringList(_key, state);
  }
}

/// Not used choices changed here, before the next answer from the server brings them.
final _notUsedProvider = NotifierProvider<_NotUsed, Map<String, List<String>>>(_NotUsed.new);

class _NotUsed extends Notifier<Map<String, List<String>>> {
  @override
  Map<String, List<String>> build() => const {};
  void put(String host, List<String> list) => state = {...state, host: list};
}

class _Step {
  const _Step(this.id, this.word, this.hint, this.action, this.done, this.skipped, {this.main = false});
  final String id, word, hint, action;
  final bool done, skipped, main;
}

List<_Step> _steps(Map<String, dynamic> facts, List<Map<String, dynamic>> sources, String host, List<String> notUsed) {
  bool has(String s) => sources.any((x) => x['host'] == host && x['source'] == s);
  final google = has('gsc') || has('ga4');
  return [
    _Step('site', 'Add a site', '', 'Add', true, false),
    _Step('google', 'Connect Google', 'Clicks, positions and visits', 'Connect', google, notUsed.contains('google'), main: true),
    _Step('keywords', 'Add keywords', 'The list to follow', 'Add', facts['keywords'] == true, notUsed.contains('keywords')),
    _Step('competitors', 'Add competitors', 'Who to compare with', 'Find', facts['competitors'] == true, notUsed.contains('competitors')),
    _Step('clarity', 'Connect Clarity', 'Sessions and scroll depth', 'Connect', has('clarity'), notUsed.contains('clarity')),
    _Step('checks', 'Run the first health test', 'No score until the first test', 'Open', facts['checks'] == true, notUsed.contains('checks')),
  ];
}

const _routes = {'google': '/more/settings', 'clarity': '/more/settings', 'keywords': '/keywords', 'competitors': '/competitors', 'checks': '/more/pages?tab=health'};

class SetupLine extends ConsumerWidget {
  const SetupLine({super.key, required this.data});
  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final setup = asList(data['setup']).map(asMap).toList();
    if (setup.isEmpty) return const SizedBox.shrink();
    final hidden = ref.watch(_setupHiddenProvider);
    final changed = ref.watch(_notUsedProvider);
    final sources = asList(data['sources']).map(asMap).toList();
    final picked = ref.watch(siteHostProvider);
    List<String> notUsedOf(Map<String, dynamic> f) => changed['${f['host']}'] ?? asList(f['not_used']).map((x) => '$x').toList();
    Map<String, dynamic>? facts;
    if (picked != null) {
      facts = setup.where((f) => f['host'] == picked).firstOrNull;
    } else {
      facts = setup.where((f) => f['keywords'] == false && !notUsedOf(f).contains('keywords')).firstOrNull;
    }
    if (facts == null || hidden.contains(facts['host'])) return const SizedBox.shrink();
    final host = '${facts['host']}';
    final steps = _steps(facts, sources, host, notUsedOf(facts));
    final finished = steps.where((s) => s.done || s.skipped).length;
    if (finished == steps.length) return const SizedBox.shrink();
    final next = steps.firstWhere((s) => !s.done && !s.skipped);
    final line = trf('Set up {host}: {done} of {all} done', {'host': host, 'done': finished, 'all': steps.length});
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          label: '$line. ${tr('Open the checklist')}',
          excludeSemantics: true,
          child: InkWell(
            onTap: () => _openChecklist(context, ref, facts!, sources),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Row(children: [
                Expanded(child: Text(line, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                Icon(LucideIcons.chevronRight, size: 18, color: c.muted),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 4),
        ExcludeSemantics(child: ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(value: finished / steps.length, minHeight: 5, color: c.blue, backgroundColor: c.track),
        )),
        const SizedBox(height: 6),
        Row(children: [
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => _run(context, ref, next.id, host),
            child: Text(tr(next.word), semanticsLabel: '${tr(next.word)} · $host'),
          ),
          const Spacer(),
          TextButton(
            onPressed: () {
              ref.read(_setupHiddenProvider.notifier).hide(host);
              toast(context, tr("Hidden. Still on the site's own Today."));
            },
            child: Text(tr('Hide')),
          ),
        ]),
      ]),
    );
  }
}

void _run(BuildContext context, WidgetRef ref, String id, String host) {
  final route = _routes[id];
  if (route == null) return;
  if (ref.read(siteProvider) == null) {
    for (final s in ref.read(bootProvider)?.sites ?? const []) {
      if (s.host == host) ref.read(siteProvider.notifier).set(s.id);
    }
  }
  context.push(route);
}

Future<void> _openChecklist(BuildContext context, WidgetRef ref, Map<String, dynamic> facts, List<Map<String, dynamic>> sources) async {
  final host = '${facts['host']}';
  final step = await openSheet<String>(context, title: '${tr('Set up')} $host', tall: true, builder: (ctx) => _Checklist(facts: facts, sources: sources));
  if (step != null && context.mounted) _run(context, ref, step, host);
}

class _Checklist extends ConsumerStatefulWidget {
  const _Checklist({required this.facts, required this.sources});
  final Map<String, dynamic> facts;
  final List<Map<String, dynamic>> sources;
  @override
  ConsumerState<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends ConsumerState<_Checklist> {
  bool saving = false;

  Future<void> _toggle(String host, List<String> current, String id, bool on) async {
    final next = [...current.where((x) => x != id), if (on) id];
    final before = current;
    ref.read(_notUsedProvider.notifier).put(host, next);
    setState(() => saving = true);
    try {
      await Api.instance.patch('links/sites/${widget.facts['site_id']}', {'setup_not_used': next});
    } on ApiError catch (e) {
      ref.read(_notUsedProvider.notifier).put(host, before);
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final host = '${widget.facts['host']}';
    final notUsed = ref.watch(_notUsedProvider)[host] ?? asList(widget.facts['not_used']).map((x) => '$x').toList();
    final steps = _steps(widget.facts, widget.sources, host, notUsed);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('Any order, any time. Missing one? Choose Not used: no alert.'), style: TextStyle(color: c.text2, fontSize: 13)),
      const SizedBox(height: 8),
      for (final s in steps)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Container(
              width: 26, height: 26, alignment: Alignment.center,
              decoration: BoxDecoration(color: s.done || s.skipped ? c.upPale : c.track, shape: BoxShape.circle),
              child: s.done || s.skipped ? Icon(LucideIcons.check, size: 15, color: c.up) : null,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(s.word), style: const TextStyle(fontWeight: FontWeight.w600)),
                if (s.hint.isNotEmpty) Text(tr(s.hint), style: TextStyle(fontSize: 12.5, color: c.text2)),
              ]),
            ),
            if (s.id == 'site')
              Text(tr('Added'), style: TextStyle(color: c.up, fontWeight: FontWeight.w600, fontSize: 13))
            else if (s.done)
              Text(tr('Done'), style: TextStyle(color: c.up, fontWeight: FontWeight.w600, fontSize: 13))
            else ...[
              Semantics(
                label: '${tr('Not used')}: ${tr(s.word)}',
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Checkbox(value: s.skipped, onChanged: saving ? null : (v) => _toggle(host, notUsed, s.id, v ?? false)),
                  ExcludeSemantics(child: Text(tr('Not used'), style: TextStyle(fontSize: 12.5, color: c.text2))),
                ]),
              ),
              const SizedBox(width: 4),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: s.skipped ? null : () => Navigator.pop(context, s.id),
                child: Text(tr(s.action)),
              ),
            ],
          ]),
        ),
      const SizedBox(height: 12),
      FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Done for now'))),
    ]);
  }
}
