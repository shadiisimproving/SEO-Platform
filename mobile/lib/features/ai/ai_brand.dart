import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'ai_common.dart';

/// AI search → What AI says (design/mockups/ai-brand.js; server /api/ai-brand, seo/ai_brand/). What ChatGPT, Perplexity,
/// Gemini, Google AI Mode and Google's AI Overviews answer about the company. Asking costs money: the price shows first, and
/// the AIs are asked only on the person's yes. Nothing runs on a schedule.
/// First open fills the question list by itself (server: service.seed_questions in state(), once per site, saved name only),
/// so the phone only has to ask GET /api/ai-brand.

Req brandReq(int siteId) => Req('ai-brand', {'site_id': siteId});

const brandInfo = [
  'Each AI is asked your questions once, signed out, only when you press the button.',
  'Tone: each answer that names you counts positive 1, neutral ½, negative 0; the score is their average.',
  'Sources: every site an answer cites, yours marked You.',
  'On your site?: each point is looked for in the pages of your site the app has read. Said: a page says it. Hinted: a page touches on it. Missing: no page says it.',
  'You or them?: x / y counts the points your site says or hints at, of the points the AIs made.',
];

const _engineWord = {'chatgpt': 'ChatGPT', 'perplexity': 'Perplexity', 'gemini': 'Gemini', 'ai_mode': 'Google AI Mode', 'ai_overview': 'Google AI Overviews'};
const _short = {'chatgpt': 'ChatGPT', 'perplexity': 'Perplexity', 'gemini': 'Gemini', 'ai_mode': 'AI Mode', 'ai_overview': 'AI Overviews'};
const _keyOf = {'brightdata': 'brightdata_ai', 'semscraper': 'semscraper'};
const _keyWord = {'brightdata': 'Bright Data AI scrapers', 'semscraper': 'Semscraper'};

String engineWord(String id) => tr(_engineWord[id] ?? id);
String engineShort(String id) => tr(_short[id] ?? id);

String _hostOf(Map<String, Object?> d, String id) {
  for (final e in d['engines'].list) {
    if (e.map['id'] == id) return '${e.map['host'] ?? ''}';
  }
  return '';
}

/// Which AIs said a point: their logos in a row, their names for screen readers.
class AiLogos extends StatelessWidget {
  const AiLogos({super.key, required this.d, required this.engines});
  final Map<String, Object?> d;
  final List<String> engines;
  @override
  Widget build(BuildContext context) => Semantics(
        label: engines.map(engineShort).join(', '),
        child: ExcludeSemantics(
          child: Wrap(spacing: 8, runSpacing: 4, children: [
            for (final e in engines)
              _hostOf(d, e) == 'google.com' ? const BrandLogo('google', size: 14) : DomainLogo(_hostOf(d, e), size: 14, them: false),
          ]),
        ),
      );
}

/// An AI's logo and short name (Google's two take Google's logo).
class AiMark extends StatelessWidget {
  const AiMark(this.id, this.host, {super.key, this.size = 16, this.long = false});
  final String id, host;
  final double size;
  final bool long;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (host == 'google.com') BrandLogo('google', size: size) else if (host.isNotEmpty) DomainLogo(host, size: size, them: false),
        const SizedBox(width: 5),
        Flexible(child: Text(long ? engineWord(id) : engineShort(id), overflow: TextOverflow.ellipsis)),
      ]);
}

Tone _toneTone(Object? t) => switch (t) { 'positive' => Tone.good, 'negative' => Tone.crit, 'mixed' => Tone.warn, _ => Tone.info };
String _toneName(Object? t) => tr(switch (t) { 'positive' => 'Positive', 'negative' => 'Negative', 'mixed' => 'Mixed', _ => 'Neutral' });

const _mark = {'said': (Tone.good, LucideIcons.check, 'Said'), 'hinted': (Tone.warn, LucideIcons.contrast, 'Hinted'), 'missing': (Tone.crit, LucideIcons.x, 'Missing')};
const _verdict = {'us': (Tone.good, 'You'), 'them': (Tone.crit, 'Them'), 'tie': (Tone.info, 'Tie'), 'none': (Tone.sec, 'Unclear')};

Widget verdictChip(Object? v) {
  final x = _verdict[v];
  return x == null ? const Text('—') : StatusPill(tr(x.$2), tone: x.$1, bare: true);
}

String _pathOf(Object? raw) {
  final url = raw?.toString();
  final u = Uri.tryParse(url ?? '');
  if (u == null || !u.hasScheme) return url ?? '';
  return u.path.isEmpty ? '/' : '${u.path}${u.hasQuery ? '?${u.query}' : ''}';
}

String _quote(Object? w) => Words.lang == 'fr' ? '« $w »' : '“$w”';

/// "On your site?": the mark, the page that says it, and a Task when no page does.
class SiteLine extends ConsumerWidget {
  const SiteLine({super.key, required this.p, required this.d, this.side = 'us', this.rival});
  final Map<String, Object?> p, d;
  final String side;
  final Map<String, Object?>? rival;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final o = p['onsite'].map;
    final m = _mark[o['mark']];
    if (m == null) return const SizedBox.shrink();
    final host = '${d['host'] ?? ''}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Semantics(label: '${tr('On your site?')} ${tr(m.$3)}', excludeSemantics: true, child: StatusPill(tr(m.$3), tone: m.$1, icon: m.$2)),
        if (o['url'] != null && o['mark'] != 'missing')
          InkWell(onTap: () => openLink('${o['url']}'), child: Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_pathOf('${o['url']}'), textDirection: TextDirection.ltr, style: TextStyle(color: C.of(context).blueText, fontSize: 12.5, decoration: TextDecoration.underline)))),
        if (o['mark'] == 'missing' && ref.watch(accessProvider).canEdit('tasks'))
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 10)),
            onPressed: () {
              final title = (side == 'them'
                      ? trf('Cover on your site: {p} (the AIs say it of {r})', {'p': _quote(p['text']), 'r': rival.map['name'] ?? rival.map['host'] ?? ''})
                      : trf('Say on your site: {p}', {'p': _quote(p['text'])}))
                  ;
              final t = title.length > 180 ? title.substring(0, 180) : title;
              showNewTask(context, ref,
                  title: t,
                  siteId: d['site_id'].integer,
                  description: tr(side == 'them'
                      ? 'The AIs give this point to a competitor, and no page of your site covers it. Add it to the page that fits best.'
                      : 'The AIs say this about you, but no page of your site does. Add it to the page that fits best.'),
                  about: TaskAbout(main: 'general', source: {
                    'type': 'search', 'label': t, 'host': host,
                    'facts': [plural(p['ais'].number, '{n} AI', '{n} AIs'), tr('What AI says')], 'link': '#ai', 'key': 'ai|onsite|$host|$side|${p['key']}',
                  }));
            },
            icon: const Icon(LucideIcons.plus, size: 14),
            label: Text(tr('Task')),
          ),
      ]),
    );
  }
}

/// The What AI says tab.
class AiBrandTab extends ConsumerStatefulWidget {
  const AiBrandTab({super.key, required this.siteId});
  final int siteId;
  @override
  ConsumerState<AiBrandTab> createState() => _AiBrandTabState();
}

class _AiBrandTabState extends ConsumerState<AiBrandTab> {
  String pick = '';
  bool allPoints = false, allRivals = false, checking = false, busy = false, asking = false;
  int polling = 0;
  Timer? timer;
  final nameField = TextEditingController();
  final akaField = TextEditingController();
  bool nameFilled = false;

  @override
  void didUpdateWidget(AiBrandTab old) {
    super.didUpdateWidget(old);
    if (old.siteId != widget.siteId) {
      pick = '';
      nameFilled = false;
      timer?.cancel();
      polling = 0;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  /// Follows a run every 5 s until the AIs have answered, then shows the answers.
  void follow(int runId) {
    if (polling == runId) return;
    polling = runId;
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 5), (_) async {
      try {
        final run = asMap(await Api.instance.get('ai-brand/runs/$runId'));
        if (!mounted || polling != runId) return;
        if (run['status'] == 'queued' || run['status'] == 'running') {
          ref.invalidate(apiGet(brandReq(widget.siteId)));
          return;
        }
        timer?.cancel();
        polling = 0;
        toast(context, tr(run['status'] == 'failed' ? 'No AI answered. See why in What AI says.' : 'The AIs answered.'));
        await reload(ref, brandReq(widget.siteId));
      } catch (_) {/* tried again in 5 s */}
    });
  }

  Future<void> ask(Map<String, Object?> d) async {
    setState(() => asking = true);
    Map<String, Object?> est;
    try {
      est = asMap(await Api.instance.post('ai-brand/estimate', {'site_id': widget.siteId}));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
      setState(() => asking = false);
      return;
    }
    setState(() => asking = false);
    if (!mounted) return;
    final usable = est['usable'].list.map((e) => '$e').toSet();
    if (usable.isEmpty) {
      toast(context, tr('Paste a Bright Data or Semscraper key in Settings first.'));
      return;
    }
    final picked = await openSheet<Set<String>>(context, title: tr('Ask the AIs'), builder: (ctx) => _AskSheet(est: est, picked: {...usable}));
    if (picked == null || picked.isEmpty || !mounted) return;
    try {
      final run = asMap(await Api.instance.post('ai-brand/runs', {'site_id': widget.siteId, 'engines': picked.toList()}));
      if (mounted) toast(context, trf('Asking {n}. The answers show here in a few minutes.', {'n': plural(run['total'].number, '{n} answer', '{n} answers')}));
      await reload(ref, brandReq(widget.siteId));
      if (run['id'] != null) follow(run['id'].integer!);
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
  }

  Future<void> saveName(Map<String, Object?> d) async {
    setState(() => busy = true);
    final aliases = akaField.text.split(',').map((w) => w.trim()).where((w) => w.isNotEmpty).toList();
    final ok = await act(context, () => Api.instance.put('ai-brand/brand', {'site_id': widget.siteId, 'brand': nameField.text, 'aliases': aliases}),
        done: 'Name saved. Your questions still use the old name: edit them, or suggest new ones.');
    if (ok) await reload(ref, brandReq(widget.siteId));
    if (mounted) setState(() => busy = false);
  }

  Future<void> checkAgain(Map<String, Object?> run) async {
    setState(() => checking = true);
    final ok = await act(context, () => Api.instance.post('ai-brand/runs/${run['id']}/check-site', {}), done: 'Checked against your pages again.');
    if (ok) await reload(ref, brandReq(widget.siteId));
    if (mounted) setState(() => checking = false);
  }

  Future<void> addHeadToHead() async {
    setState(() => busy = true);
    try {
      final found = asMap(await Api.instance.post('ai-brand/suggest', {'site_id': widget.siteId}));
      final vs = found['versus'].list.map((e) => e.map).toList();
      for (final v in vs) {
        await Api.instance.post('ai-brand/questions', {'site_id': widget.siteId, 'text': v['text'], 'source': 'suggested', 'rival_id': v['rival_id']});
      }
      if (mounted) toast(context, trf(vs.length == 1 ? '{n} head-to-head question added. Ask again to see who the AIs pick.' : '{n} head-to-head questions added. Ask again to see who the AIs pick.', {'n': vs.length}));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    }
    await reload(ref, brandReq(widget.siteId));
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final req = brandReq(widget.siteId);
    return Loaded(req, blocks: 2, data: (raw) {
      final d = raw.map;
      final running = d['running'].map;
      if (running.isNotEmpty && running['id'] != null) WidgetsBinding.instance.addPostFrameCallback((_) => follow(running['id'].integer!));
      return _draw(context, d);
    });
  }

  Widget _draw(BuildContext context, Map<String, Object?> d) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final canEdit = access.canEdit('ai');
    final keys = d['keys'].map;
    final last = d['last'].map;
    final out = <Widget>[];

    if (keys['brightdata'] != true && keys['semscraper'] != true && last.isEmpty) {
      final missing = keys.entries.where((e) => e.value != true).map((e) => e.key).toList();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Text(
            '${tr('To ask the AIs, paste a key in Settings:')} ${tr('Bright Data AI scrapers')} ${tr('for ChatGPT, Perplexity, Gemini and Google AI Mode')}, ${tr('or')} Semscraper ${tr('for Google AI Overviews.')}',
            style: TextStyle(color: c.text2, height: 1.4),
          ),
        ),
        if (access.canAdmin())
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final p in missing)
                (p == 'brightdata' ? FilledButton.new : OutlinedButton.new)(
                  onPressed: () => context.push('/settings/connection/${_keyOf[p]}'),
                  child: Text(trf('Connect {k}', {'k': tr(_keyWord[p] ?? p)})),
                ),
            ]),
          ),
      ]);
    }

    // The head: who is asked about, how many questions, Ask.
    final active = d['questions'].list.where((q) => q.map['active'] == true).length;
    final running = d['running'].map;
    out.add(Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 6, 6),
      child: Row(children: [
        Expanded(
          child: Text.rich(TextSpan(children: [
            TextSpan(text: '${tr('About')} ', style: TextStyle(color: c.muted)),
            TextSpan(text: '${d['brand']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' · ${plural(active, '{n} question', '{n} questions')}', style: TextStyle(color: c.text2)),
          ])),
        ),
        if (canEdit) TextButton(onPressed: () => context.push('/ai/brand/questions?site=${widget.siteId}'), child: Text(tr('Edit questions'))),
      ]),
    ));
    if (running.isNotEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: BusyLine(trf('Asking… {n} of {m} answers in', {'n': Fmt.n((running['done'].number ?? 0) + (running['failed'].number ?? 0)), 'm': Fmt.n(running['total'].number)})),
      ));
    } else if (canEdit && access.canSpend()) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Align(
          alignment: Alignment.centerLeft,
          child: (last.isEmpty ? FilledButton.icon : OutlinedButton.icon)(
            onPressed: active == 0 || asking ? null : () => ask(d),
            icon: asking ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.sparkles, size: 16),
            label: Text(tr(asking ? 'Working out the price…' : last.isEmpty ? 'Ask the AIs' : 'Ask again')),
          ),
        ),
      ));
    }

    // The name, while it is still a guess.
    if (d['brand_saved'] != true && canEdit) {
      if (!nameFilled) {
        nameField.text = '${d['brand'] ?? ''}';
        akaField.text = d['aliases'].list.join(', ');
        nameFilled = true;
      }
      out.add(Container(
        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.bluePale, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(trf("Is “{b}” your company's real name?", {'b': d['brand']}), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('${tr(d['brand_from'] == 'brand_words' ? 'It was guessed from your brand words.' : "It was guessed from your site's address.")} ${tr('The AIs are asked about this name, so use the one your customers know.')}',
              style: TextStyle(color: c.text2, fontSize: 13, height: 1.4)),
          const SizedBox(height: 10),
          LabeledField(label: tr('Company name the AIs should name'), child: TextField(controller: nameField, maxLength: 80, autofillHints: const [AutofillHints.organizationName], decoration: const InputDecoration(counterText: ''))),
          LabeledField(
            label: tr('Also known as'),
            help: trf('Other names the AIs may use for you, up to {n}, separated by commas. An answer naming any of them counts as naming you.', {'n': d['max_aliases'] ?? 5}),
            child: TextField(controller: akaField, decoration: InputDecoration(hintText: tr('Another name, the company behind it, your web address'))),
          ),
          Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: busy ? null : () => saveName(d), child: Text(tr('Save names')))),
        ]),
      ));
    }

    if (d['reader'] == 'none') {
      out.add(Row(children: [
        Expanded(child: NoteLine(tr('Pick an AI in Settings to get the summary.'))),
        if (access.canAdmin()) TextButton(onPressed: () => context.go('/more/settings'), child: Text('${tr('Settings')} ›')),
        const SizedBox(width: 6),
      ]));
    }

    if (d['questions'].list.isEmpty) {
      out.add(Empty(tr('Add the questions to ask, or let the app suggest some from your brand and keywords.'),
          icon: LucideIcons.messageCircleQuestion,
          action: canEdit ? tr('Suggest questions') : null,
          onAction: () => context.push('/ai/brand/questions?site=${widget.siteId}&suggest=1')));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
    }

    final failed = d['failed'].map;
    if (failed.isNotEmpty && (last.isEmpty || (failed['id'].number ?? 0) > (last['id'].number ?? 0)) && running.isEmpty) {
      out.add(NoteLine(trf('The last run got no answer: {why}', {'why': tr('${failed['error'] ?? 'unknown error'}')}), tone: Tone.crit));
    }
    if (last.isEmpty) {
      if (running.isEmpty) out.add(Empty(tr('No answers yet. Press Ask the AIs: the price shows first.'), icon: LucideIcons.sparkles));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
    }

    final run = last;
    final p = run['picture'].map;
    final ordinary = (p['answers'].number ?? 0) > 0 || p['engines'].list.any((r) => (r.map['asked'].number ?? 0) > 0);
    final engines = run['engines'].list.map((e) => '$e').toList();
    final id = engines.contains(pick) ? pick : '';

    if (ordinary) out.add(_verdictBlock(p));
    out.add(ChipRow(
      items: [ChipItem('', tr('All AIs')), for (final e in engines) ChipItem(e, engineShort(e), leading: _aiLogo(d, e, 14))],
      selected: id,
      onSelect: (v) => setState(() => pick = v),
    ));
    if (ordinary) {
      out.add(_aiRows(d, run, id));
      if (id.isNotEmpty) out.add(_pickedLine(d, run, id));
      out.add(_points(d, run, id));
    }
    out.add(_headToHead(d, run, id));
    if (ordinary) {
      out.add(_rivals(run, id));
      out.add(_sources(d, run, id));
      out.add(_since(d));
    }
    out.add(NoteLine(trf('One answer per AI, read signed out on {d}. AIs answer differently each time.', {'d': dayOf(run['created_at'])})));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  Widget _aiLogo(Map<String, Object?> d, String e, double size) {
    final h = _hostOf(d, e);
    return h == 'google.com' ? BrandLogo('google', size: size) : h.isEmpty ? SizedBox(width: size) : DomainLogo(h, size: size, them: false);
  }

  Widget _verdictBlock(Map<String, Object?> p) {
    final c = C.of(context);
    final named = trf(p['answered_by'] == 1 ? 'Named by {n} of {m} AI' : 'Named by {n} of {m} AIs', {'n': Fmt.n(p['named_by'].number), 'm': Fmt.n(p['answered_by'].number)});
    final cited = (p['answers'].number ?? 0) > 0
        ? ((p['cited_mine'].number ?? 0) > 0 ? trf('Your site is cited in {n} of {m} answers.', {'n': Fmt.n(p['cited_mine'].number), 'm': Fmt.n(p['answers'].number)}) : tr("Your site isn't cited in these answers."))
        : null;
    return Semantics(
      container: true,
      label: tr('All AIs together'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(named, style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: (p['named_by'].number ?? 0) > 0 ? c.text : c.warn)),
            if (p['tone_score'].number != null) Text('· ${trf('{n}% positive', {'n': Fmt.n(p['tone_score'].number)})}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            if (p['tone_change'].number != null)
              p['tone_change'].number == 0 ? Text(tr('same as last run'), style: TextStyle(color: c.muted, fontSize: 12.5)) : Change(p['tone_change'].number, unit: ' ${tr('pts')}'),
            if (p['tone_word'] != null) StatusPill(_toneName(p['tone_word']), tone: _toneTone(p['tone_word'])),
          ]),
          if (cited != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(cited, style: TextStyle(color: (p['cited_mine'].number ?? 0) > 0 ? c.text2 : c.warn, fontSize: 13))),
        ]),
      ),
    );
  }

  /// One row per AI: names you, tone, cites your site, how many sites. A row picks that AI; Read answers opens them.
  Widget _aiRows(Map<String, Object?> d, Map<String, Object?> run, String id) {
    final c = C.of(context);
    final rows = run['picture'].map['engines'].list.map((e) => e.map).toList();
    return GrowingList<Map<String, Object?>>(
      items: rows,
      row: (ctx, r, _) {
        final e = '${r['engine']}';
        final answered = r['answered'].number ?? 0;
        final failedAll = answered == 0 && (r['failed'].number ?? 0) > 0;
        final named = failedAll
            ? Text(tr("Didn't answer"), style: TextStyle(color: c.down))
            : answered == 0
                ? Text(tr('No answer'), style: TextStyle(color: c.muted))
                : (r['named'].number ?? 0) > 0
                    ? Text('${tr('Names you')}: ${tr('Yes')}${answered > 1 ? ' (${trf('{n} of {m}', {'n': r['named'], 'm': answered})})' : ''}', style: TextStyle(color: c.up))
                    : Text('${tr('Names you')}: ${tr('No')}', style: TextStyle(color: c.warn));
        final firstError = failedAll ? run['answers'].list.map((a) => a.map).firstWhere((a) => a['engine'] == e && a['status'] == 'failed', orElse: () => {})['error'] : null;
        return RowTile(
          selected: id == e,
          leading: _aiLogo(d, e, 22),
          title: Text(engineWord(e)),
          sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            named,
            if (answered > 0)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text('${tr('Tone')}: ${r['tone_score'].number == null ? '—' : trf('{n}%', {'n': Fmt.n(r['tone_score'].number)})}'),
                  if (r['tone_change'].number != null && r['tone_change'].number != 0) Change(r['tone_change'].number, unit: ' ${tr('pts')}'),
                  if (r['tone_word'] != null) StatusPill(_toneName(r['tone_word']), tone: _toneTone(r['tone_word'])),
                ]),
              ),
            if (answered > 0)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text('${tr('Cites your site')}: ${(r['cited_mine'].number ?? 0) > 0 ? '${tr('Yes')} · ${plural(r['cited_mine'].number, '{n} answer', '{n} answers')}' : tr('No')} · ${tr('Sources')} ${Fmt.n(r['sources'].number)}'),
              ),
            if (firstError != null) Padding(padding: const EdgeInsets.only(top: 3), child: Text(tr('$firstError'), style: TextStyle(color: c.down, fontSize: 12))),
            if (!failedAll && (r['failed'].number ?? 0) > 0) Padding(padding: const EdgeInsets.only(top: 3), child: Text(trf("{n} didn't answer", {'n': r['failed']}), style: TextStyle(color: c.warn, fontSize: 12))),
          ]),
          trailing: IconButton(
            tooltip: trf("Open {ai}'s answers", {'ai': engineWord(e)}),
            icon: const Icon(LucideIcons.chevronRight),
            onPressed: () => ctx.push('/ai/brand/answers/$e?site=${widget.siteId}'),
          ),
          onTap: () => setState(() => pick = pick == e ? '' : e),
        );
      },
    );
  }

  Widget _pickedLine(Map<String, Object?> d, Map<String, Object?> run, String id) {
    final c = C.of(context);
    final said = run['answers'].list.map((a) => a.map).where((a) => a['engine'] == id && a['status'] == 'done' && a['no_answer'] != true).toList();
    Map<String, Object?>? lead;
    for (final test in [
      (Map<String, Object?> a) => a['brand_named'] == true && a['tone'] == 'negative' && a['summary'] != null,
      (Map<String, Object?> a) => a['brand_named'] == true && a['summary'] != null,
      (Map<String, Object?> a) => a['summary'] != null,
    ]) {
      lead ??= said.where(test).firstOrNull;
    }
    lead ??= said.firstOrNull;
    final words = said.isEmpty
        ? tr(id == 'ai_overview' ? 'Google showed no AI Overview for these questions.' : 'No answer.')
        : lead.map['summary'] != null
            ? '${lead!['summary']}'
            : '“${_snip(lead.map['answer_text'])}”';
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(words, style: TextStyle(color: said.isEmpty ? c.muted : c.text, height: 1.4)),
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => context.push('/ai/brand/answers/$id?site=${widget.siteId}'),
          child: Text('${trf("Read {ai}'s answers", {'ai': engineShort(id)})} ›'),
        ),
      ]),
    );
  }

  Widget _points(Map<String, Object?> d, Map<String, Object?> run, String id) {
    final c = C.of(context);
    final p = run['picture'].map;
    List<Map<String, Object?>> keep(Object? list) => list.list.map((e) => e.map).where((x) => id.isEmpty || x['engines'].list.contains(id)).toList();
    final pros = keep(p['pros']), cons = keep(p['cons']);
    if (pros.isEmpty && cons.isEmpty) return const SizedBox.shrink();
    final most = allPoints ? 1 << 30 : 5;
    Widget col(List<Map<String, Object?>> items, Tone tone, IconData icon, String title, String none) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: Row(children: [
              Icon(icon, size: 16, color: tone == Tone.good ? c.up : c.down),
              const SizedBox(width: 6),
              Text(tr(title), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              Text(Fmt.n(items.length), style: TextStyle(color: c.muted)),
            ]),
          ),
          if (items.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 6), child: Text(tr(none), style: TextStyle(color: c.muted, fontSize: 13))),
          for (final x in items.take(most))
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${x['text']}', style: const TextStyle(fontSize: 14, height: 1.4)),
                SiteLine(p: x, d: d),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Wrap(spacing: 6, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(plural(x['ais'].number, '{n} AI', '{n} AIs'), style: TextStyle(color: c.muted, fontSize: 12)),
                    for (final e in x['engines'].list.map((e) => '$e'))
                      Semantics(
                        button: true,
                        label: trf("Open {ai}'s answer", {'ai': engineWord(e)}),
                        child: InkWell(
                          onTap: () {
                            final ids = x['answers'].list.map((a) => a.map).where((a) => a['engine'] == e).map((a) => a['id']).join(',');
                            context.push('/ai/brand/answers/$e?site=${widget.siteId}&focus=$ids');
                          },
                          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 36, minWidth: 36), child: Center(widthFactor: 1, child: ExcludeSemantics(child: _aiLogo(d, e, 16)))),
                        ),
                      ),
                  ]),
                ),
              ]),
            ),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 20),
      SubHead(tr('What the AIs say about you'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 4)),
      _siteCard(d, run, [...pros, ...cons]),
      col(pros, Tone.good, LucideIcons.plus, 'Strengths', 'No strengths named.'),
      col(cons, Tone.crit, LucideIcons.minus, 'Weak points', 'No weak points named.'),
      if (pros.length > 5 || cons.length > 5)
        Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6), child: TextButton(onPressed: () => setState(() => allPoints = !allPoints), child: Text(tr(allPoints ? 'Show fewer' : 'Show all points'))))),
    ]);
  }

  Widget _siteCard(Map<String, Object?> d, Map<String, Object?> run, List<Map<String, Object?>> points) {
    final c = C.of(context);
    final o = run['onsite'].map;
    if (o.isEmpty) return const SizedBox.shrink();
    final canEdit = ref.watch(accessProvider).canEdit('ai');
    final checkBtn = canEdit
        ? TextButton(onPressed: checking ? null : () => checkAgain(run), child: Text(tr(checking ? 'Checking…' : 'Check again')))
        : const SizedBox.shrink();
    if ((o['pages'].number ?? 0) == 0) {
      return Panel(
        margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('On your site?'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(tr('None of your pages has been read yet, so nothing can be checked.'), style: TextStyle(color: c.text2, fontSize: 13)),
          if (canEdit)
            Wrap(spacing: 8, children: [
              OutlinedButton(
                onPressed: () => act(context, () => Api.instance.post('ai-brand/read-pages', {'site_id': widget.siteId}), done: 'Your pages are being read. Press Check again in a few minutes.'),
                child: Text(tr('Read my pages')),
              ),
              checkBtn,
            ]),
        ]),
      );
    }
    final cnt = {'said': 0, 'hinted': 0, 'missing': 0};
    for (final p in points) {
      final m = '${p['onsite'].map['mark']}';
      if (cnt.containsKey(m)) cnt[m] = cnt[m]! + 1;
    }
    final by = o['by'] == 'ai' ? tr('read by your AI') : tr('by word match');
    return Panel(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      padding: const EdgeInsets.all(12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MarkRing(
          parts: [(cnt['said']!, c.up), (cnt['hinted']!, c.warn), (cnt['missing']!, c.down)],
          label: trf('{s} said, {h} hinted, {m} missing', {'s': cnt['said'], 'h': cnt['hinted'], 'm': cnt['missing']}),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('On your site?'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Wrap(spacing: 10, runSpacing: 4, children: [
              for (final m in ['said', 'hinted', 'missing'])
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(_mark[m]!.$2, size: 13, color: m == 'said' ? c.up : m == 'hinted' ? c.warn : c.down),
                  const SizedBox(width: 3),
                  Text('${tr(_mark[m]!.$3)} ', style: TextStyle(fontSize: 12.5, color: c.text2)),
                  Text(Fmt.n(cnt[m]), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ]),
            ]),
            const SizedBox(height: 4),
            Text(trf(o['pages'] == 1 ? 'Checked against {n} page of your site, {by}.' : 'Checked against {n} pages of your site, {by}.', {'n': Fmt.n(o['pages'].number), 'by': by}), style: TextStyle(color: c.muted, fontSize: 12)),
            if (o['note'] != null) Text(trf('AI not used this time: {why}', {'why': tr('${o['note']}')}), style: TextStyle(color: c.muted, fontSize: 12)),
            checkBtn,
          ]),
        ),
      ]),
    );
  }

  Widget _headToHead(Map<String, Object?> d, Map<String, Object?> run, String id) {
    final c = C.of(context);
    final canEdit = ref.watch(accessProvider).canEdit('ai');
    final listed = d['questions'].list.map((e) => e.map).where((q) => q['rival_id'] != null).toList();
    final rivals = d['rivals'].list.map((e) => e.map).toList();
    final versus = run['versus'].list.map((e) => e.map).toList();
    final head = SubHead(tr('You or them?'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 4));
    final out = <Widget>[const Divider(height: 20), head];
    if (rivals.isEmpty && versus.isEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 6, 8),
        child: Row(children: [
          Expanded(child: Text(tr('Follow a competitor to ask the AIs to choose between you.'), style: TextStyle(color: c.text2))),
          TextButton(onPressed: () => context.go('/competitors'), child: Text('${tr('Competitors')} ›')),
        ]),
      ));
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
    }
    final unasked = rivals.where((r) => !listed.any((q) => q['rival_id'] == r['id'])).toList();
    if (versus.isEmpty) {
      final allListed = listed.isNotEmpty && unasked.isEmpty;
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
        child: Text(
          allListed
              ? tr("Your head-to-head questions haven't been asked yet. Ask again: the price shows first.")
              : trf(unasked.length == 1 ? 'Ask the AIs to choose between you and the competitor you follow: “{b} or {r}?”' : 'Ask the AIs to choose between you and each of the {n} competitors you follow: “{b} or {r}?”',
                  {'n': unasked.length, 'b': d['brand'], 'r': unasked.firstOrNull.map['name'] ?? ''}),
          style: TextStyle(color: c.text2, height: 1.4),
        ),
      ));
      if (!allListed && canEdit) {
        out.add(Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: busy ? null : addHeadToHead,
              icon: const Icon(LucideIcons.plus, size: 15),
              label: Text(trf(unasked.length == 1 ? 'Add {n} head-to-head question' : 'Add {n} head-to-head questions', {'n': unasked.length})),
            ),
          ),
        ));
      }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
    }
    Map<String, int> covered(List<Map<String, Object?>> pts) {
      final marks = pts.map((p) => p['onsite'].map['mark']).whereType<String>().toList();
      return {'n': marks.where((m) => m != 'missing').length, 'of': marks.length};
    }

    out.add(GrowingList<Map<String, Object?>>(
      items: versus,
      row: (ctx, v, _) {
        List<Map<String, Object?>> keep(Object? l) => l.list.map((e) => e.map).where((p) => id.isEmpty || p['engines'].list.contains(id)).toList();
        final us = covered(keep(v['us'])), them = covered(keep(v['them']));
        final verdict = id.isEmpty ? v['verdict'] : v['by_engine'].map[id];
        final failed = (v['answered'].number ?? 0) == 0 && (v['failed'].number ?? 0) > 0;
        final trend = id.isEmpty ? v['trend'] : null;
        return RowTile(
          leading: DomainLogo('${v['host']}', size: 22),
          title: Text('${v['name'] ?? v['host']}'),
          sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${tr('The AIs pick')}:'),
              if (failed) Text(tr("Didn't answer"), style: TextStyle(color: c.down)) else verdictChip(verdict),
              if (trend == 'first') Text(tr('1st reading'), style: TextStyle(color: c.muted, fontSize: 12)),
              if (trend == 'same') Text(tr('Same'), style: TextStyle(color: c.muted, fontSize: 12)),
              if (trend == 'up' || trend == 'down') StatusPill(tr(trend == 'up' ? 'Better' : 'Worse'), tone: trend == 'up' ? Tone.good : Tone.crit, icon: trend == 'up' ? LucideIcons.trendingUp : LucideIcons.arrowDown),
            ]),
            const SizedBox(height: 3),
            Text('${tr('Your points on your site')} ${us['of'] == 0 ? '—' : trf('{n} / {m}', {'n': us['n'], 'm': us['of']})} · ${tr('Their points you cover')} ${them['of'] == 0 ? '—' : trf('{n} / {m}', {'n': them['n'], 'm': them['of']})}'),
          ]),
          trailing: const Icon(LucideIcons.chevronRight, size: 18),
          onTap: () => ctx.push('/ai/brand/vs/${v['rival_id']}?site=${widget.siteId}${id.isEmpty ? '' : '&ai=$id'}'),
        );
      },
    ));
    if (unasked.isNotEmpty) {
      out.add(Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 6, 6),
        child: Row(children: [
          Expanded(child: Text(trf(unasked.length == 1 ? '{n} competitor you follow has no head-to-head question yet.' : '{n} competitors you follow have no head-to-head question yet.', {'n': unasked.length}), style: TextStyle(color: c.muted, fontSize: 12.5))),
          if (canEdit) TextButton(onPressed: busy ? null : addHeadToHead, child: Text(tr('Add them'))),
        ]),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }

  Widget _rivals(Map<String, Object?> run, String id) {
    final c = C.of(context);
    final p = run['picture'].map;
    final list = p['competitors'].list.map((e) => e.map).where((x) => id.isEmpty || x['engines'].list.contains(id)).toList();
    if (list.isEmpty) return const SizedBox.shrink();
    final of = id.isEmpty ? ((p['answered_by'].number ?? 1) < 1 ? 1 : p['answered_by'].number!) : 1;
    final most = allRivals ? list.length : 8;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 20),
      SubHead(tr('Competitors named'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 4)),
      for (final x in list.take(most))
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text('${x['name']}', style: const TextStyle(fontWeight: FontWeight.w600))),
              Text(
                id.isEmpty ? plural(x['ais'].number, '{n} AI', '{n} AIs') : plural(x['by_engine'].map[id].number ?? 0, '{n} answer', '{n} answers'),
                style: TextStyle(color: c.text2, fontSize: 12.5),
              ),
            ]),
            const SizedBox(height: 4),
            ShareBar(((id.isEmpty ? (x['ais'].number ?? 0) : 1) / of * 100).clamp(0, 100), color: c.them),
          ]),
        ),
      if (list.length > 8)
        Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.only(left: 6), child: TextButton(onPressed: () => setState(() => allRivals = !allRivals), child: Text(allRivals ? tr('Show fewer') : trf('Show all {n}', {'n': list.length}))))),
    ]);
  }

  Widget _sources(Map<String, Object?> d, Map<String, Object?> run, String id) {
    final c = C.of(context);
    var rows = run['sources'].list.map((e) => e.map).toList();
    if (id.isNotEmpty) {
      rows = rows.where((s) => s['engines'].list.contains(id)).map((s) => {...s, 'answers': s['by_engine'].map[id].number ?? 0}).toList()
        ..sort((a, b) {
          final x = (b['answers'].number ?? 0).compareTo(a['answers'].number ?? 0);
          if (x != 0) return x;
          final m = (b['mine'] == true ? 1 : 0).compareTo(a['mine'] == true ? 1 : 0);
          return m != 0 ? m : '${a['host']}'.compareTo('${b['host']}');
        });
    }
    final head = SubHead(tr('Sources the AIs cite'), padding: const EdgeInsets.fromLTRB(14, 0, 14, 4));
    if (rows.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [const Divider(height: 20), head, NoteLine(tr('No sources cited in these answers.'))]);
    }
    const groups = [('mine', 'Your site'), ('competitor', 'Competitors'), ('social', 'Social & forums'), ('other', 'Press & other')];
    final colors = {'mine': c.blue, 'competitor': c.them, 'social': c.sky, 'other': c.prev};
    final g = {for (final x in groups) x.$1: (sites: 0, cites: 0)};
    for (final s in rows) {
      final k = g.containsKey(s['group']) ? '${s['group']}' : 'other';
      g[k] = (sites: g[k]!.sites + 1, cites: g[k]!.cites + (s['answers'].integer ?? 0));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 20),
      head,
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 2, 14, 8),
        child: Semantics(
          label: groups.map((x) => '${tr(x.$2)}: ${g[x.$1]!.cites}').join(', '),
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: SizedBox(
              height: 10,
              child: Row(children: [
                for (final x in groups)
                  if (g[x.$1]!.cites > 0) Expanded(flex: g[x.$1]!.cites, child: Container(color: colors[x.$1], margin: const EdgeInsets.only(right: 2))),
              ]),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: Wrap(spacing: 12, runSpacing: 6, children: [
          for (final x in groups)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 9, height: 9, decoration: BoxDecoration(color: colors[x.$1], shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text('${tr(x.$2)} ', style: TextStyle(fontSize: 12.5, color: g[x.$1]!.sites == 0 ? c.muted : c.text2)),
              Text(Fmt.n(g[x.$1]!.sites), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              Text(' · ${plural(g[x.$1]!.cites, '{n} citation', '{n} citations')}', style: TextStyle(fontSize: 12, color: c.muted)),
            ]),
        ]),
      ),
      GrowingList<Map<String, Object?>>(
        items: rows,
        step: 15,
        row: (ctx, s, _) {
          final urls = s['urls'].list.map((e) => e.map).toList();
          return RowTile(
            leading: DomainLogo('${s['host']}', size: 18, them: s['mine'] != true),
            title: Row(children: [
              Flexible(child: Text('${s['host']}', textDirection: TextDirection.ltr)),
              if (s['mine'] == true) const Padding(padding: EdgeInsets.only(left: 6), child: Who('You', you: true)),
            ]),
            sub: Text([
              if (s['group'] == 'competitor') tr('Competitor'),
              if (s['group'] == 'social') tr('Social & forums'),
              if (urls.length > 1) trf('{n} pages', {'n': urls.length}),
              if (id.isEmpty) s['engines'].list.map((e) => engineShort('$e')).join(', '),
            ].join(' · ')),
            trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              BigNumber(Fmt.n(s['answers'].number), muted: true),
              Text(tr('Answers citing it'), style: TextStyle(fontSize: 11, color: c.muted)),
            ]),
            onTap: () => openLink(urls.isNotEmpty ? '${urls.first['url']}' : 'https://${s['host']}/'),
          );
        },
      ),
    ]);
  }

  Widget _since(Map<String, Object?> d) {
    final c = C.of(context);
    final s = d['since'].map;
    if (s.isEmpty) return const SizedBox.shrink();
    final nw = s['new'].list.map((e) => '$e').toList(), lost = s['lost'].list.map((e) => '$e').toList();
    Widget hosts(List<String> l) => Wrap(spacing: 10, runSpacing: 6, children: [for (final h in l) HostMark(h, size: 14)]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Divider(height: 20),
      SubHead(trf('Since the last run ({d})', {'d': dayOf(s['previous_at'])}), padding: const EdgeInsets.fromLTRB(14, 0, 14, 4)),
      if (nw.isEmpty && lost.isEmpty) NoteLine(tr('Same sources as last time.')),
      if (nw.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [StatusPill(trf('New ({n})', {'n': nw.length}), tone: Tone.good, icon: LucideIcons.plus), const SizedBox(height: 6), hosts(nw)]),
        ),
      if (lost.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [StatusPill(trf('Lost ({n})', {'n': lost.length}), tone: Tone.crit, icon: LucideIcons.minus), const SizedBox(height: 6), hosts(lost)]),
        ),
      if (c.text == c.text) const SizedBox.shrink(),
    ]);
  }
}

String _snip(Object? words, [int n = 160]) {
  final s = '${words ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
  return s.length > n ? '${s.substring(0, n - 1)}…' : s;
}

/// Ask the AIs: which AIs, the count and the price, then Ask now.
class _AskSheet extends StatefulWidget {
  const _AskSheet({required this.est, required this.picked});
  final Map<String, Object?> est;
  final Set<String> picked;
  @override
  State<_AskSheet> createState() => _AskSheetState();
}

class _AskSheetState extends State<_AskSheet> {
  late final Set<String> picked = widget.picked;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final est = widget.est;
    final qs = (est['questions'].integer ?? 0) < (est['max_questions'].integer ?? 10) ? (est['questions'].integer ?? 0) : (est['max_questions'].integer ?? 10);
    final lines = <({String provider, int n, num each, String currency})>[];
    for (final l in est['lines'].list.map((e) => e.map)) {
      final n = l['engines'].list.where((e) => picked.contains('$e')).length * qs;
      if (n > 0) lines.add((provider: '${l['provider']}', n: n, each: l['each'].number ?? 0, currency: '${l['currency'] ?? 'USD'}'));
    }
    final total = lines.fold<int>(0, (s, l) => s + l.n);
    final price = lines.map((l) => '${tr(_keyWord[l.provider] ?? l.provider)}: ${trf('{n} × {p}', {'n': Fmt.n(l.n), 'p': money(l.each, l.currency)})} = ${money(l.each * l.n, l.currency)}').join(' · ');
    final versus = est['versus'].integer ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final e in est['engines'].list.map((x) => x.map))
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: picked.contains(e['id']),
          onChanged: e['connected'] == true ? (v) => setState(() => v == true ? picked.add('${e['id']}') : picked.remove(e['id'])) : null,
          title: AiMark('${e['id']}', '${e['host'] ?? ''}', long: true),
          subtitle: e['connected'] == true ? null : Text(tr('needs a key'), style: TextStyle(color: c.muted)),
        ),
      const SizedBox(height: 8),
      Text(
        '${trf('This asks {q} to {n}: {a}.', {'q': plural(qs, '{n} question', '{n} questions'), 'n': plural(picked.length, '{n} AI', '{n} AIs'), 'a': plural(total, '{n} answer', '{n} answers')})}${versus > 0 ? ' ${trf(versus == 1 ? 'Including {n} head-to-head question.' : 'Including {n} head-to-head questions.', {'n': versus})}' : ''}',
        style: TextStyle(color: c.text2, height: 1.4),
      ),
      if (price.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Icon(LucideIcons.coins, size: 18, color: c.warn),
            const SizedBox(width: 8),
            Expanded(child: Text(price, style: TextStyle(color: c.warn, fontWeight: FontWeight.w600))),
          ]),
        ),
      if (picked.isEmpty) NoteLine(tr('Pick at least one AI.'), tone: Tone.warn, padding: const EdgeInsets.only(top: 8)),
      const SizedBox(height: 14),
      FilledButton(onPressed: total == 0 ? null : () => Navigator.pop(context, picked), child: Text(tr('Ask now'))),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
    ]);
  }
}

// ---- one AI's answers -----------------------------------------------------------------------------------------------------

class BrandAnswersPage extends ConsumerWidget {
  const BrandAnswersPage({super.key, required this.siteId, required this.engine, this.focus = const []});
  final int siteId;
  final String engine;
  final List<int> focus;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final req = brandReq(siteId);
    return Scaffold(
      appBar: AppBar(title: Text(engineWord(engine))),
      body: SizedBox(width: double.infinity, child: Loaded(req, data: (raw) {
        final d = raw.map;
        final run = d['last'].map;
        if (run.isEmpty) return Empty(tr('No answers yet. Press Ask the AIs: the price shows first.'));
        final all = run['answers'].list.map((e) => e.map).where((a) => a['engine'] == engine).toList();
        final order = [...all.where((a) => focus.contains(a['id'].integer)), ...all.where((a) => !focus.contains(a['id'].integer))];
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: Text(trf('Read signed out on {d}', {'d': dayOf(run['created_at'])}), style: TextStyle(color: c.muted))),
          for (final a in order)
            Panel(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('${a['question']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (a['status'] == 'done' && a['no_answer'] != true) StatusPill(tr(a['brand_named'] == true ? 'Names you' : "Doesn't name you"), tone: a['brand_named'] == true ? Tone.good : Tone.warn),
                  if (a['brand_named'] == true && a['tone'] != null) StatusPill(_toneName(a['tone']), tone: _toneTone(a['tone'])),
                ]),
                if (a['status'] == 'failed') NoteLine(trf("Didn't answer: {why}", {'why': tr('${a['error'] ?? 'unknown error'}')}), tone: Tone.crit, padding: const EdgeInsets.only(top: 6)),
                if (a['no_answer'] == true) NoteLine(tr('Google showed no AI Overview for this question.'), padding: const EdgeInsets.only(top: 6)),
                if (a['summary'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text.rich(TextSpan(children: [
                      TextSpan(text: '${tr('AI summary')}  ', style: TextStyle(fontWeight: FontWeight.w700, color: c.blueText, fontSize: 12.5)),
                      TextSpan(text: '${a['summary']}'),
                    ])),
                  )
                else if (a['read_error'] != null)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('${a['read_error']}'), style: TextStyle(color: c.muted, fontSize: 12.5))),
                for (final w in a['pros'].list) Padding(padding: const EdgeInsets.only(top: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(LucideIcons.plus, size: 14, color: c.up), const SizedBox(width: 6), Expanded(child: Text('$w'))])),
                for (final w in a['cons'].list) Padding(padding: const EdgeInsets.only(top: 4), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(LucideIcons.minus, size: 14, color: c.down), const SizedBox(width: 6), Expanded(child: Text('$w'))])),
                if (a['answer_text'] != null)
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      initiallyExpanded: focus.isEmpty || focus.contains(a['id'].integer),
                      title: Text(tr('The full answer'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
                      children: [SelectableText('${a['answer_text']}', style: TextStyle(color: c.text2, height: 1.45))],
                    ),
                  ),
                if (a['sources'].list.isNotEmpty) ...[
                  Text(trf('Sources ({n})', {'n': a['sources'].list.length}), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  for (final s in a['sources'].list.map((e) => e.map))
                    InkWell(
                      onTap: () => openLink('${s['url'] ?? 'https://${s['host']}/'}'),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(children: [
                          DomainLogo('${s['host']}', size: 14, them: s['mine'] != true),
                          const SizedBox(width: 8),
                          Expanded(child: Text('${s['title'] ?? s['url'] ?? s['host']}', style: TextStyle(color: c.blueText))),
                          if (s['mine'] == true) const Who('You', you: true),
                        ]),
                      ),
                    ),
                ],
              ]),
            ),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(tr('AIs answer differently each time.'), style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]);
      })),
    );
  }
}

// ---- you or them: both sides of one head-to-head ---------------------------------------------------------------------------

class BrandVsPage extends ConsumerWidget {
  const BrandVsPage({super.key, required this.siteId, required this.rivalId, this.onlyAi = ''});
  final int siteId, rivalId;
  final String onlyAi;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('You or them?'))),
      body: SizedBox(width: double.infinity, child: Loaded(brandReq(siteId), data: (raw) {
        final d = raw.map;
        final run = d['last'].map;
        final v = run['versus'].list.map((e) => e.map).where((x) => x['rival_id'].integer == rivalId).firstOrNull;
        if (v == null) return Empty(tr("That run isn't there any more."));
        List<Map<String, Object?>> keep(Object? l) => l.list.map((e) => e.map).where((p) => onlyAi.isEmpty || p['engines'].list.contains(onlyAi)).toList();
        final us = keep(v['us']), them = keep(v['them']);
        final answers = v['answers'].list.map((id) => run['answers'].list.map((a) => a.map).where((a) => a['id'] == id).firstOrNull).whereType<Map<String, Object?>>().toList();
        Map<String, int> covered(List<Map<String, Object?>> pts) {
          final marks = pts.map((p) => p['onsite'].map['mark']).whereType<String>().toList();
          return {'n': marks.where((m) => m != 'missing').length, 'of': marks.length};
        }

        Widget column(String side, String host, String name, List<Map<String, Object?>> pts) {
          final cv = covered(pts);
          final col = side == 'us' ? c.blue : c.them;
          return Container(
            margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: c.line)),
            clipBehavior: Clip.antiAlias,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(height: 4, color: col),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                child: Row(children: [
                  DomainLogo(host, size: 20, them: side != 'us'),
                  const SizedBox(width: 8),
                  Expanded(child: Text(trf('{x}, by the AIs', {'x': name}), style: TextStyle(fontWeight: FontWeight.w700, color: side == 'us' ? c.blueText : c.themText))),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                child: Text(cv['of'] == 0 ? tr('No points named.') : trf(side == 'us' ? '{n} of {m} on your site' : '{n} of {m} covered on your site', {'n': cv['n'], 'm': cv['of']}), style: TextStyle(color: c.muted, fontSize: 12.5)),
              ),
              for (final p in pts)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${p['text']}', style: const TextStyle(height: 1.4)),
                    SiteLine(p: p, d: d, side: side, rival: v),
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: AiLogos(d: d, engines: [for (final e in p['engines'].list) '$e']),
                    ),
                  ]),
                ),
            ]),
          );
        }

        final verdict = onlyAi.isEmpty ? v['verdict'] : v['by_engine'].map[onlyAi];
        return ListView(padding: const EdgeInsets.only(bottom: 24), children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Text(trf('{b} or {r}?', {'b': d['brand'], 'r': v['name'] ?? v['host']}), style: Theme.of(context).textTheme.headlineSmall),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 10), child: Text(trf('Asked on {d}', {'d': dayOf(run['created_at'])}), style: TextStyle(color: c.muted))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(tr('The AIs pick'), style: TextStyle(color: c.muted)),
              verdictChip(verdict),
              if (onlyAi.isEmpty && (v['trend'] == 'up' || v['trend'] == 'down'))
                StatusPill(tr(v['trend'] == 'up' ? 'Better' : 'Worse'), tone: v['trend'] == 'up' ? Tone.good : Tone.crit, icon: v['trend'] == 'up' ? LucideIcons.trendingUp : LucideIcons.arrowDown),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(spacing: 10, runSpacing: 8, children: [
              for (final e in v['by_engine'].map.entries) Row(mainAxisSize: MainAxisSize.min, children: [AiMark(e.key, _hostOf(d, e.key), size: 13), const SizedBox(width: 4), verdictChip('${e.value}')]),
            ]),
          ),
          if (v['read_by'] == 'words') NoteLine(tr("Read from the answers' words. Pick an AI in Settings → AI for a closer reading.")),
          column('us', '${d['host']}', '${d['brand']}', us),
          column('them', '${v['host']}', '${v['name'] ?? v['host']}', them),
          SubHead('${tr('Sources the AIs used')} · ${v['sources'].list.length}'),
          if (v['sources'].list.isEmpty) NoteLine(tr('No sources cited in these answers.')),
          GrowingList<Map<String, Object?>>(
            items: v['sources'].list.map((e) => e.map).toList(),
            row: (ctx, s, _) {
              final urls = s['urls'].list.map((e) => e.map).toList();
              final first = urls.firstOrNull;
              return RowTile(
                leading: DomainLogo('${s['host']}', size: 16, them: s['mine'] != true),
                title: Text(first == null ? '${s['host']}' : '${s['host']}${_pathOf('${first['url']}') == '/' ? '' : _pathOf('${first['url']}')}', textDirection: TextDirection.ltr, style: TextStyle(color: c.blueText)),
                sub: Text([
                  if (first == null) tr('(home page: the answer gave no address)'),
                  if (first.map['title'] != null) _snip(first!['title'], 70),
                  if (urls.length > 1) trf(urls.length == 2 ? '+{n} page' : '+{n} pages', {'n': urls.length - 1}),
                  plural(s['answers'].number, '{n} answer', '{n} answers'),
                ].join(' · ')),
                trailing: s['mine'] == true ? const Who('You', you: true) : null,
                onTap: () => openLink(first == null ? 'https://${s['host']}/' : '${first['url']}'),
              );
            },
          ),
          SubHead('${tr('The answers')} · ${answers.length}'),
          for (final a in answers)
            Panel(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: a['status'] == 'failed'
                  ? Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [AiMark('${a['engine']}', _hostOf(d, '${a['engine']}')), const SizedBox(width: 8), Expanded(child: Text(trf("Didn't answer: {why}", {'why': tr('${a['error'] ?? 'unknown error'}')}), style: TextStyle(color: c.down)))]))
                  : a['no_answer'] == true
                      ? Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [AiMark('${a['engine']}', _hostOf(d, '${a['engine']}')), const SizedBox(width: 8), Text(tr('No answer.'), style: TextStyle(color: c.muted))]))
                      : Theme(
                          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            tilePadding: EdgeInsets.zero,
                            title: AiMark('${a['engine']}', _hostOf(d, '${a['engine']}')),
                            subtitle: Text(_snip(a['summary'] ?? a['answer_text'], 90), style: TextStyle(color: c.text2, fontSize: 12.5)),
                            children: [SelectableText('${a['answer_text'] ?? ''}', style: TextStyle(color: c.text2, height: 1.45)), const SizedBox(height: 8)],
                          ),
                        ),
            ),
          for (final q in v['questions'].list) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text('${tr('Question asked:')} $q', style: TextStyle(color: c.muted, fontSize: 12.5))),
        ]);
      })),
    );
  }
}

// ---- the questions editor ------------------------------------------------------------------------------------------------

class BrandQuestionsPage extends ConsumerStatefulWidget {
  const BrandQuestionsPage({super.key, required this.siteId, this.suggestFirst = false});
  final int siteId;
  final bool suggestFirst;
  @override
  ConsumerState<BrandQuestionsPage> createState() => _BrandQuestionsPageState();
}

class _BrandQuestionsPageState extends ConsumerState<BrandQuestionsPage> {
  final name = TextEditingController(), aka = TextEditingController(), add = TextEditingController();
  bool filled = false, busy = false;
  String error = '';
  List<Map<String, Object?>>? suggestions;

  @override
  void initState() {
    super.initState();
    if (widget.suggestFirst) WidgetsBinding.instance.addPostFrameCallback((_) => suggest());
  }

  Future<void> change(Future<void> Function() call, {String? done}) async {
    setState(() {
      busy = true;
      error = '';
    });
    try {
      await call();
      await reload(ref, brandReq(widget.siteId));
      if (done != null && mounted) toast(context, tr(done));
    } on ApiError catch (e) {
      error = tr(e.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> suggest() async {
    setState(() => busy = true);
    try {
      final r = asMap(await Api.instance.post('ai-brand/suggest', {'site_id': widget.siteId}));
      suggestions = [
        for (final s in r['suggestions'].list) {'text': '$s'},
        for (final v in r['versus'].list) {'text': v.map['text'], 'rival_id': v.map['rival_id'], 'host': v.map['host']},
      ];
    } on ApiError catch (e) {
      suggestions = null;
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> addSuggested(List<Map<String, Object?>> list) => change(() async {
        for (final one in list) {
          await Api.instance.post('ai-brand/questions', {'site_id': widget.siteId, 'text': one['text'], 'source': 'suggested', if (one['rival_id'] != null) 'rival_id': one['rival_id']});
        }
        setState(() => suggestions = suggestions?.where((s) => !list.contains(s)).toList());
      });

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Questions for the AIs'))),
      body: SizedBox(width: double.infinity, child: Loaded(brandReq(widget.siteId), data: (raw) {
        final d = raw.map;
        if (!filled) {
          name.text = '${d['brand'] ?? ''}';
          aka.text = d['aliases'].list.join(', ');
          filled = true;
        }
        final qs = d['questions'].list.map((e) => e.map).toList();
        final active = qs.where((q) => q['active'] == true).length;
        final max = d['max_questions'].integer ?? 10;
        return ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 28), children: [
          Text(tr('Your own, and suggestions you can edit.'), style: TextStyle(color: c.muted)),
          const SizedBox(height: 14),
          LabeledField(label: tr('Company name the AIs should name'), child: TextField(controller: name, maxLength: 80, decoration: const InputDecoration(counterText: ''))),
          LabeledField(
            label: tr('Also known as'),
            help: trf('Other names the AIs may use for you, up to {n}, separated by commas. An answer naming any of them counts as naming you.', {'n': d['max_aliases'] ?? 5}),
            child: TextField(controller: aka, decoration: InputDecoration(hintText: tr('Another name, the company behind it, your web address'))),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton(
              onPressed: busy ? null : () => change(() => Api.instance.put('ai-brand/brand', {'site_id': widget.siteId, 'brand': name.text, 'aliases': aka.text.split(',').map((w) => w.trim()).where((w) => w.isNotEmpty).toList()}), done: 'Name saved'),
              child: Text(tr('Save')),
            ),
          ),
          const Divider(height: 28),
          Text(trf('Ticked questions are asked, at most {n} a run. Asked in {l}.', {'n': max, 'l': tr(d['language'] == 'fr' ? 'French' : 'English')}), style: TextStyle(color: c.text2)),
          const SizedBox(height: 8),
          if (qs.isEmpty) Text(tr('No questions yet.'), style: TextStyle(color: c.muted)),
          for (final q in qs)
            _QuestionRow(
              key: ValueKey(q['id']),
              q: q,
              disabled: busy || (q['active'] != true && active >= max),
              onActive: (v) => change(() => Api.instance.put('ai-brand/questions/${q['id']}', {'active': v})),
              onText: (t) => change(() => Api.instance.put('ai-brand/questions/${q['id']}', {'text': t})),
              onDelete: () => change(() => Api.instance.delete('ai-brand/questions/${q['id']}')),
            ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: add,
                maxLength: 400,
                decoration: InputDecoration(labelText: tr('Add a question'), hintText: d['language'] == 'fr' ? 'Que pensez-vous de …' : 'What do you think of …', counterText: ''),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: busy
                  ? null
                  : () => change(() async {
                        await Api.instance.post('ai-brand/questions', {'site_id': widget.siteId, 'text': add.text});
                        add.clear();
                      }),
              child: Text(tr('Add')),
            ),
          ]),
          if (error.isNotEmpty) NoteLine(error, tone: Tone.crit, padding: const EdgeInsets.only(top: 8)),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(onPressed: busy ? null : suggest, icon: const Icon(LucideIcons.sparkles, size: 16), label: Text(tr('Suggest questions'))),
          ),
          if (suggestions != null) ...[
            const SizedBox(height: 10),
            if (suggestions!.isEmpty)
              Text(tr("No new suggestions: they're all in the list."), style: TextStyle(color: c.muted))
            else ...[
              Row(children: [
                Expanded(child: Text(tr('Suggestions'), style: Theme.of(context).textTheme.titleMedium)),
                TextButton(onPressed: busy ? null : () => addSuggested([...suggestions!]), child: Text(tr('Add all'))),
              ]),
              for (final s in suggestions!)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${s['text']}'),
                  subtitle: s['rival_id'] != null ? Row(children: [DomainLogo('${s['host']}', size: 12), const SizedBox(width: 4), Text(tr('You or them'))]) : null,
                  trailing: TextButton(onPressed: busy ? null : () => addSuggested([s]), child: Text(tr('Add'))),
                ),
            ],
          ],
        ]);
      })),
    );
  }
}

class _QuestionRow extends StatefulWidget {
  const _QuestionRow({super.key, required this.q, required this.disabled, required this.onActive, required this.onText, required this.onDelete});
  final Map<String, Object?> q;
  final bool disabled;
  final ValueChanged<bool> onActive;
  final ValueChanged<String> onText;
  final VoidCallback onDelete;
  @override
  State<_QuestionRow> createState() => _QuestionRowState();
}

class _QuestionRowState extends State<_QuestionRow> {
  late final field = TextEditingController(text: '${widget.q['text']}');
  final focus = FocusNode();
  @override
  void initState() {
    super.initState();
    focus.addListener(() {
      if (!focus.hasFocus) _save();
    });
  }

  void _save() {
    final t = field.text.trim();
    if (t.isNotEmpty && t != widget.q['text']) widget.onText(t);
  }

  @override
  void dispose() {
    focus.dispose();
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final q = widget.q;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Checkbox(
          value: q['active'] == true,
          onChanged: widget.disabled && q['active'] != true ? null : (v) => widget.onActive(v == true),
          semanticLabel: tr('Ask this one'),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: field, focusNode: focus, maxLength: 400, minLines: 1, maxLines: 4, decoration: InputDecoration(counterText: '', labelText: tr('Question')), onSubmitted: (_) => _save()),
            if (q['rival_id'] != null)
              Padding(padding: const EdgeInsets.only(top: 4), child: StatusPill(tr('You or them'), tone: Tone.info, icon: LucideIcons.swords))
            else if (q['source'] == 'suggested')
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(tr('suggested'), style: TextStyle(color: c.muted, fontSize: 12))),
          ]),
        ),
        IconButton(tooltip: trf('Remove: {q}', {'q': q['text']}), onPressed: widget.onDelete, icon: Icon(LucideIcons.trash2, size: 18, color: c.text2)),
      ]),
    );
  }
}
