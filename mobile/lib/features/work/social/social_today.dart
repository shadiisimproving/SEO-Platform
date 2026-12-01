import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/models.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/sheets.dart';
import 'social_common.dart';

/// Social → Today: posts of your own and comments on other people's posts, written each morning. GET social/day and
/// social/settings; PATCH social/items/{id}; POST social/gather; POST social/targets.
class SocialToday extends ConsumerStatefulWidget {
  const SocialToday({super.key, required this.site, required this.head, required this.onOpenGuide});
  final Site site;
  final Widget head;
  final VoidCallback onOpenGuide;
  @override
  ConsumerState<SocialToday> createState() => _SocialTodayState();
}

class _SocialTodayState extends ConsumerState<SocialToday> {
  Map<String, Object?>? _day;
  Map<String, Object?>? _settings;
  Object? _error;
  bool _loading = true;
  bool _gathering = false;
  String? _chosenDay;

  /// Comments whose post was opened here: "Reply"/"Copy comment" becomes the main button then, as on the web.
  final Set<int> _opened = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = _day == null);
    try {
      final site = widget.site.id;
      final got = await Future.wait([
        Api.instance.get('social/day', query: {'site_id': site, if (_chosenDay != null) 'date': _chosenDay}),
        Api.instance.get('social/settings', query: {'site_id': site}),
      ]);
      if (!mounted) return;
      setState(() {
        _day = jMap(got[0]);
        _settings = jMap(got[1]);
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, Object?>> _list(String key) => [for (final i in jList(_day?[key])) jMap(i)];

  void _replace(Map<String, Object?> fresh) {
    final d = _day;
    if (d == null || !mounted) return;
    setState(() {
      for (final key in ['posts', 'comments']) {
        final list = [for (final i in jList(d[key])) jMap(i)];
        final at = list.indexWhere((i) => i['id'] == fresh['id']);
        if (at >= 0) {
          list[at] = fresh;
          d[key] = list;
        }
      }
    });
  }

  Future<Map<String, Object?>?> _patch(int id, Map<String, Object?> body) async {
    try {
      final fresh = jMap(await Api.instance.patch('social/items/$id', body));
      _replace(fresh);
      return fresh;
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
      return null;
    }
  }

  Future<void> _gather() async {
    setState(() => _gathering = true);
    try {
      final done = jMap(await Api.instance.post('social/gather', {'site_id': widget.site.id}));
      if (!mounted) return;
      setState(() => _day = jMap(done['day']));
      final n = (jInt(jMap(done['rss'])['added']) ?? 0) + (jInt(jMap(done['mail'])['added']) ?? 0);
      toast(context, trf('{n} new ideas from your sources', {'n': n}));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _gathering = false);
    }
  }

  Future<void> _pickDay() async {
    final d = _day!;
    final today = jStr(d['date'])!;
    final days = [today, ...jList(d['days']).map((x) => '$x').where((x) => x != today)];
    final picked = await pickOne<String>(context, title: tr('Day'), current: today, options: [for (final x in days) (x, Day.valid(x) ? Fmt.day(x) : x)]);
    if (picked == null || picked == today) return;
    setState(() {
      _chosenDay = picked;
      _day = null;
    });
    await _load();
  }

  Future<void> _addTarget() async {
    final made = await openSheet<Map<String, Object?>>(context, title: tr('Add a post to comment on'), builder: (ctx) => _AddTargetForm(siteId: widget.site.id));
    if (made != null && mounted) {
      setState(() => _day = made);
      toast(context, tr('Added. Its comment is written at the next run.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final edit = ref.watch(accessProvider).canEdit('social');
    final d = _day;
    final children = <Widget>[widget.head];
    if (d == null) {
      children.add(_loading || _error == null ? const Loading(blocks: 4) : Failed(_error!, onRetry: _load));
    } else {
      children.addAll(_content(d, edit));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: children),
    );
  }

  List<Widget> _content(Map<String, Object?> d, bool edit) {
    final c = C.of(context);
    final posts = _list('posts'), comments = _list('comments');
    final setUp = jMap(d['set_up']);
    final needsSetup = !jYes(setUp['token']) || (jInt(setUp['sources']) ?? 0) == 0;
    final waiting = jInt(d['waiting_comments']) ?? 0;
    final reasons = [for (final r in jList(d['skip_reasons'])) '$r'];
    Widget item(Map<String, Object?> i) => _DraftCard(
          key: ValueKey('draft-${i['id']}'),
          item: i,
          edit: edit,
          opened: _opened.contains(i['id']),
          reasons: reasons,
          patch: _patch,
          onOpened: () => setState(() => _opened.add(i['id'] as int)),
        );
    return [
      Panel(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Semantics(header: true, child: Text(_verdict(d, posts, comments), style: Theme.of(context).textTheme.headlineSmall)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (jList(d['days']).isNotEmpty)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _pickDay,
                icon: const Icon(LucideIcons.calendar, size: 16),
                label: Text(Day.valid(jStr(d['date'])) ? Fmt.day(jStr(d['date'])!) : '${d['date']}'),
              ),
            if (edit)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: _gathering ? null : _gather,
                icon: _gathering ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.refreshCw, size: 16),
                label: Text(tr('Read my sources now')),
              ),
          ]),
          const SizedBox(height: 8),
          ..._stages(d),
        ]),
      ),
      if (needsSetup) _setupCard(setUp),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('Your posts'), sub: tr("In Arabic, from today's topics")),
          if (posts.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 16),
              child: Text(tr((jInt(d['topics_48h']) ?? 0) > 0 ? 'No post drafts yet. They arrive with the morning run.' : 'No topics yet. Add websites or newsletters in the Writing guide.'),
                  style: TextStyle(color: c.text2, fontSize: 13.5)),
            )
          else
            for (var n = 0; n < posts.length; n++) ...[if (n > 0) Divider(height: 1, color: c.line), item(posts[n])],
        ]),
      ),
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('Comments'), sub: tr('Read the post first, then send your comment')),
          if (edit)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(onPressed: _addTarget, icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add a post to comment on'))),
              ),
            ),
          if (comments.isEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 16), child: Text(tr('No comments to check today.'), style: TextStyle(color: c.text2, fontSize: 13.5)))
          else
            for (var n = 0; n < comments.length; n++) ...[Divider(height: 1, color: c.line), item(comments[n])],
          if (waiting > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Text(
                trf(waiting == 1 ? "1 post waits for its comment: it's written at the next run." : "{n} posts wait for their comment: they're written at the next run.", {'n': waiting}),
                style: TextStyle(color: c.muted, fontSize: 12.5),
              ),
            ),
        ]),
      ),
      if (jList(d['trends']).isNotEmpty) _trendsCard(jList(d['trends'])),
    ];
  }

  String _verdict(Map<String, Object?> d, List<Map<String, Object?>> posts, List<Map<String, Object?>> comments) {
    int open(List<Map<String, Object?>> l) => l.where((i) => i['status'] == 'new' || i['status'] == 'approved').length;
    final p = open(posts), cm = open(comments);
    if (p > 0 || cm > 0) {
      final parts = [
        if (p > 0) trf(p == 1 ? '1 post' : '{n} posts', {'n': p}),
        if (cm > 0) trf(cm == 1 ? '1 comment' : '{n} comments', {'n': cm}),
      ];
      return trf('{what} to check', {'what': parts.join(tr(' and '))});
    }
    final done = [...posts, ...comments].where((i) => i['status'] == 'posted').length;
    if (done > 0) return trf(done == 1 ? 'All done: 1 posted' : 'All done: {n} posted', {'n': done});
    return tr(jMap(d['stages'])['writing'] != null ? 'Nothing left to check' : 'Drafts arrive each morning');
  }

  List<Widget> _stages(Map<String, Object?> d) {
    final c = C.of(context);
    final st = jMap(d['stages']);
    const names = {'rss': 'Websites', 'mail': 'Newsletters', 'grok': 'Grok (X trends)', 'writing': 'Writing'};
    Widget row(String key) {
      final s = st[key];
      final IconData icon;
      final Color col;
      final String words;
      var bad = false;
      if (s == null) {
        icon = LucideIcons.circle;
        col = c.muted;
        words = tr(key == 'writing' ? 'Not yet today' : 'Not read yet today');
      } else {
        final m = jMap(s);
        final ok = jYes(m['ok']);
        bad = !ok;
        icon = ok ? LucideIcons.circleCheck : LucideIcons.triangleAlert;
        col = ok ? c.up : c.down;
        words = ok ? trf(key == 'writing' ? '{n} drafts' : '{n} new', {'n': Fmt.n(jInt(m['count']) ?? 0)}) : (jStr(m['error']) ?? tr('Failed'));
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 16, color: col)),
          const SizedBox(width: 8),
          SizedBox(width: 120, child: Text(tr(names[key]!), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.text))),
          Expanded(child: Text(words, textDirection: dirOf(words), style: TextStyle(fontSize: 13, color: bad ? c.down : c.text2))),
        ]),
      );
    }

    final confirms = jList(jMap(st['mail'])['confirmations']);
    return [
      Semantics(label: tr("This morning's steps"), container: true, child: Column(children: [for (final k in names.keys) row(k)])),
      if (confirms.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: c.bluePale, borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(LucideIcons.mail, size: 16, color: c.blueText),
              const SizedBox(width: 6),
              Expanded(child: Text(tr('A newsletter asks you to confirm your sign-up'), style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
            ]),
            for (final cf in confirms)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${jStr(jMap(cf)['subject']) ?? ''} · ${jStr(jMap(cf)['sender']) ?? ''}', textDirection: dirOf(jStr(jMap(cf)['subject'])), style: TextStyle(fontSize: 13, color: c.text2)),
                  if (jList(jMap(cf)['links']).isNotEmpty)
                    TextButton.icon(
                      onPressed: () => openLink('${jList(jMap(cf)['links']).first}'),
                      icon: const Icon(LucideIcons.externalLink, size: 14),
                      label: Text(tr('Open the link')),
                    ),
                ]),
              ),
          ]),
        ),
    ];
  }

  Widget _setupCard(Map<String, Object?> setUp) {
    final c = C.of(context);
    final steps = [
      ((jStr(_settings?['niche']) ?? '').isNotEmpty, 'Say what you post about', 'Grok looks for trends and posts in your field.'),
      ((jInt(setUp['sources']) ?? 0) > 0, 'Add websites and newsletters', 'Their new articles become post ideas each morning.'),
      (jYes(setUp['token']), 'Connect the writing helper', "Claude writes in Anthropic's cloud on your Claude Pro plan and sends the drafts here."),
    ];
    final done = steps.where((s) => s.$1).length;
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(tr('Set up Social'), style: Theme.of(context).textTheme.titleMedium)),
          Text(trf('{n} of {m} done', {'n': Fmt.n(done), 'm': Fmt.n(steps.length)}), style: TextStyle(fontSize: 12.5, color: c.text2, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 8),
        ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: done / steps.length, minHeight: 6)),
        const SizedBox(height: 8),
        for (final s in steps)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(s.$1 ? LucideIcons.circleCheck : LucideIcons.circle, size: 18, color: s.$1 ? c.up : c.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(s.$2), style: TextStyle(fontWeight: FontWeight.w700, color: c.text, decoration: s.$1 ? TextDecoration.lineThrough : null)),
                  Text(tr(s.$3), style: TextStyle(fontSize: 12.5, color: c.text2)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: 6),
        FilledButton(onPressed: widget.onOpenGuide, child: Text(tr('Open the Writing guide'))),
      ]),
    );
  }

  Widget _trendsCard(List<Object?> trends) {
    final c = C.of(context);
    return Panel(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(trf('X trends today ({n})', {'n': trends.length}), style: Theme.of(context).textTheme.titleMedium),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final t in trends)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(jStr(jMap(t)['topic']) ?? '', textDirection: dirOf(jStr(jMap(t)['topic'])), style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                  if ((jStr(jMap(t)['why']) ?? '').isNotEmpty) Text(jStr(jMap(t)['why'])!, textDirection: dirOf(jStr(jMap(t)['why'])), style: TextStyle(fontSize: 12.5, color: c.text2)),
                  Wrap(spacing: 4, children: [
                    for (var n = 0; n < jList(jMap(t)['links']).length; n++)
                      TextButton(onPressed: () => openLink('${jList(jMap(t)['links'])[n]}'), child: Text(trf('Post {n}', {'n': n + 1}))),
                  ]),
                ]),
              ),
          ],
        ),
      ),
    );
  }
}

/// One draft: a post of your own, or a comment on someone's post. The words can be edited (saved after a short pause),
/// then sent: X opens its post box with the words in it; LinkedIn gets the words copied and opens.
class _DraftCard extends StatefulWidget {
  const _DraftCard({super.key, required this.item, required this.edit, required this.opened, required this.reasons, required this.patch, required this.onOpened});
  final Map<String, Object?> item;
  final bool edit, opened;
  final List<String> reasons;
  final Future<Map<String, Object?>?> Function(int id, Map<String, Object?> body) patch;
  final VoidCallback onOpened;
  @override
  State<_DraftCard> createState() => _DraftCardState();
}

class _DraftCardState extends State<_DraftCard> {
  late final TextEditingController _text = TextEditingController(text: jStr(widget.item['text']) ?? '');
  Timer? _timer;
  String _mark = '';
  bool _busy = false;

  Map<String, Object?> get i => widget.item;
  int get id => i['id'] as int;
  String get platform => jStr(i['platform']) ?? 'x';
  bool get locked => i['status'] == 'posted' || i['status'] == 'skipped' || !widget.edit;

  @override
  void didUpdateWidget(covariant _DraftCard old) {
    super.didUpdateWidget(old);
    // A fresh answer from the server: show its words unless the person is still typing.
    final fresh = jStr(i['text']) ?? '';
    if (_timer == null && fresh != _text.text && fresh.trim() != _text.text.trim()) _text.text = fresh;
  }

  @override
  void dispose() {
    final pending = _timer != null;
    _timer?.cancel();
    if (pending) _save(_text.text, quiet: true);
    _text.dispose();
    super.dispose();
  }

  void _onChanged(String v) {
    setState(() => _mark = '');
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 900), () {
      _timer = null;
      _save(v);
    });
  }

  Future<void> _save(String value, {bool quiet = false}) async {
    if (value.trim().isEmpty || value.trim() == (jStr(i['text']) ?? '').trim()) return;
    if (!quiet && mounted) setState(() => _mark = tr('saving…'));
    final fresh = await widget.patch(id, {'text': value});
    if (!quiet && mounted) setState(() => _mark = fresh != null ? tr('saved') : '');
  }

  static String? _tweetId(String? url) => RegExp(r'/status/(\d+)').firstMatch(url ?? '')?.group(1);

  Future<void> _send() async {
    final words = _text.text.trim();
    if (words.isEmpty) {
      toast(context, tr('Write something first.'));
      return;
    }
    if (platform == 'x' && xLength(words) > xLimit) {
      toast(context, trf("It's over X's {n} characters. Shorten it first.", {'n': xLimit}));
      return;
    }
    final String url;
    if (platform == 'x') {
      final reply = i['kind'] == 'comment' ? _tweetId(jStr(i['source_url'])) : null;
      url = 'https://x.com/intent/post?text=${Uri.encodeComponent(words)}${reply != null ? '&in_reply_to=$reply' : ''}';
    } else {
      url = i['kind'] == 'comment' ? (jStr(i['source_url']) ?? 'https://www.linkedin.com/feed/') : 'https://www.linkedin.com/feed/?shareActive=true';
    }
    final copied = await copyText(words);
    await openLink(url);
    if (!mounted) return;
    if (platform == 'linkedin') toast(context, tr(copied ? 'Copied. Paste it in LinkedIn and press Post.' : "Couldn't copy: select the text and copy it."));
    _timer?.cancel();
    _timer = null;
    setState(() => _busy = true);
    await widget.patch(id, {if (words != (jStr(i['text']) ?? '').trim()) 'text': words, 'status': 'approved'});
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _status(String to) async {
    setState(() => _busy = true);
    final f = await widget.patch(id, {'status': to});
    if (!mounted) return;
    setState(() => _busy = false);
    if (f != null && f['status'] == 'posted') toast(context, tr('Marked posted. It now teaches the guide.'));
  }

  Future<void> _skip() async {
    const none = '\u0000';
    final reason = await pickOne<String>(context, title: tr('Why skip it? One tap teaches the guide.'), options: [
      for (final r in widget.reasons) (r, tr(r)),
      (none, tr('No reason')),
    ]);
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    await widget.patch(id, {'status': 'skipped', 'reason': reason == none ? null : reason});
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _rewrite() async {
    final angle = await askText(context,
        title: tr('Your angle: what should it say instead?'),
        hint: tr('For example: focus on the cost for a small business'),
        initial: jStr(i['angle']) ?? '',
        lines: 2,
        confirm: 'Rewrite at the next run');
    if (angle == null || !mounted) return;
    setState(() => _busy = true);
    final f = await widget.patch(id, {'angle': angle, 'status': 'rewrite'});
    if (!mounted) return;
    setState(() => _busy = false);
    if (f != null) toast(context, tr('It will be written again at the next run, with your angle.'));
  }

  void _openPost() {
    final u = jStr(i['source_url']);
    if (u != null) openLink(u);
    widget.onOpened();
  }

  Future<void> _copy() async {
    final ok = await copyText(_text.text);
    if (mounted) toast(context, tr(ok ? 'Copied' : "Couldn't copy: select it and copy it."));
  }

  Widget? _pill() {
    return switch (i['status']) {
      'approved' => Pill(tr('Opened, not marked posted'), icon: LucideIcons.clock, tone: 'warn'),
      'posted' => Pill(tr('Posted'), icon: LucideIcons.circleCheck, tone: 'good'),
      'skipped' => Pill(tr('Skipped'), icon: LucideIcons.x),
      'rewrite' => Pill(tr('Rewriting next run'), icon: LucideIcons.rotateCcw),
      _ => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final isPost = i['kind'] == 'post';
    final done = i['status'] == 'posted' || i['status'] == 'skipped';
    final limit = limitOf(platform);
    final count = charCount(platform, _text.text);
    final over = count > limit;
    final lang = jStr(i['lang']);
    const origins = {'rss': 'From a website:', 'mail': 'From a newsletter:', 'grok': 'From an X trend:'};
    final topic = jStr(i['topic_title']);
    final pill = _pill();
    return Opacity(
      opacity: done ? .75 : 1,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            PlatformTag(platform),
            if (!isPost) Pill(tr(lang == 'ar' ? 'Arabic' : 'English')),
            ?pill,
          ]),
          if (isPost && topic != null && topic.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InkWell(
                onTap: jStr(i['topic_link']) == null ? null : () => openLink(jStr(i['topic_link'])!),
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${tr(origins[i['topic_origin']] ?? 'About:')} ', style: TextStyle(color: c.muted)),
                    TextSpan(text: topic, style: TextStyle(color: jStr(i['topic_link']) == null ? c.text : c.blueText, fontWeight: FontWeight.w600)),
                  ]),
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
          if (!isPost) ...[
            const SizedBox(height: 8),
            Text.rich(TextSpan(children: [
              TextSpan(text: jStr(i['source_author']) ?? tr('A post'), style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
              TextSpan(
                text: [
                  if (jStr(i['source_at']) != null) agoWords(jStr(i['source_at'])),
                  if (platform == 'linkedin') tr("LinkedIn links can't be checked") else if (i['link_checked'] == true) tr('Link checked'),
                ].where((s) => s.isNotEmpty).map((s) => ' · $s').join(),
                style: TextStyle(color: c.muted),
              ),
            ]), style: const TextStyle(fontSize: 13)),
            if ((jStr(i['source_text']) ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Quote(jStr(i['source_text'])!)),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _text,
            readOnly: locked,
            onChanged: locked ? null : _onChanged,
            minLines: isPost ? 4 : 3,
            maxLines: 16,
            textDirection: lang == 'ar' ? TextDirection.rtl : dirOf(_text.text),
            keyboardType: TextInputType.multiline,
            style: TextStyle(fontSize: lang == 'ar' ? 16 : 14.5, height: 1.5, color: c.text),
            decoration: InputDecoration(labelText: tr(isPost ? 'Post text' : 'Comment text'), alignLabelWithHint: true, fillColor: locked ? c.sunk : c.card),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Semantics(
              liveRegion: true,
              child: Text(
                [trf('{n} of {max}', {'n': Fmt.n(count), 'max': Fmt.n(limit)}), if (i['edited'] == true) tr('edited'), if (_mark.isNotEmpty) _mark].join(' · '),
                style: TextStyle(fontSize: 12, color: over ? c.down : c.muted, fontWeight: over ? FontWeight.w700 : FontWeight.w400, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
            ),
          ),
          const SizedBox(height: 8),
          _actions(),
        ]),
      ),
    );
  }

  Widget _actions() {
    final c = C.of(context);
    final copy = OutlinedButton.icon(onPressed: _copy, icon: const Icon(LucideIcons.copy, size: 16), label: Text(tr('Copy')));
    if (!widget.edit) return Wrap(spacing: 8, runSpacing: 8, children: [copy]);
    final status = i['status'];
    ButtonStyle tall(ButtonStyle? s) => (s ?? const ButtonStyle()).merge(ButtonStyle(minimumSize: WidgetStateProperty.all(const Size(0, 44))));
    if (status == 'rewrite') {
      return Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text(tr('Written again at the next run.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        TextButton.icon(onPressed: _busy ? null : () => _status('new'), icon: const Icon(LucideIcons.x, size: 16), label: Text(tr('Keep this version'))),
      ]);
    }
    if (status == 'posted' || status == 'skipped') {
      return Wrap(spacing: 8, runSpacing: 8, children: [
        TextButton.icon(
          onPressed: _busy ? null : () => _status('new'),
          icon: const Icon(LucideIcons.rotateCcw, size: 16),
          label: Text(tr(status == 'posted' ? 'Not posted after all' : 'Bring it back')),
        ),
        copy,
      ]);
    }
    final isPost = i['kind'] == 'post';
    final opened = widget.opened || status == 'approved';
    final sendLabel = isPost
        ? (platform == 'x' ? 'Post on X' : 'Copy and open LinkedIn')
        : (platform == 'x' ? 'Reply on X' : 'Copy comment');
    final sendIcon = platform == 'x' ? const Icon(LucideIcons.send, size: 16) : const Icon(LucideIcons.copy, size: 16);
    final send = (isPost || opened)
        ? FilledButton.icon(style: tall(null), onPressed: _busy ? null : _send, icon: sendIcon, label: Text(tr(sendLabel)))
        : OutlinedButton.icon(style: tall(null), onPressed: _busy ? null : _send, icon: sendIcon, label: Text(tr(sendLabel)));
    return Wrap(spacing: 8, runSpacing: 8, children: [
      if (!isPost)
        if (opened)
          OutlinedButton.icon(style: tall(null), onPressed: _openPost, icon: const Icon(LucideIcons.externalLink, size: 16), label: Text(tr('Open the post')))
        else
          FilledButton.icon(style: tall(null), onPressed: _openPost, icon: const Icon(LucideIcons.externalLink, size: 16), label: Text(tr('Open the post'))),
      send,
      if (status == 'approved') OutlinedButton.icon(style: tall(null), onPressed: _busy ? null : () => _status('posted'), icon: const Icon(LucideIcons.check, size: 16), label: Text(tr('Mark posted'))),
      copy,
      TextButton.icon(onPressed: _busy ? null : _rewrite, icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Rewrite'))),
      TextButton.icon(onPressed: _busy ? null : _skip, icon: const Icon(LucideIcons.x, size: 16), label: Text(tr('Skip'))),
    ]);
  }
}

/// "Add a post to comment on": its address, its text (LinkedIn needs it), and the language to comment in.
class _AddTargetForm extends StatefulWidget {
  const _AddTargetForm({required this.siteId});
  final int siteId;
  @override
  State<_AddTargetForm> createState() => _AddTargetFormState();
}

class _AddTargetFormState extends State<_AddTargetForm> {
  final _url = TextEditingController();
  final _text = TextEditingController();
  String _lang = 'en';
  String? _error;
  bool _busy = false;

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final day = jMap(await Api.instance.post('social/targets', {'site_id': widget.siteId, 'url': _url.text.trim(), 'text': _text.text, 'lang': _lang}));
      if (mounted) Navigator.pop(context, day);
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _url,
        autofocus: true,
        keyboardType: TextInputType.url,
        decoration: InputDecoration(labelText: tr("The post's address"), hintText: 'https://x.com/… or https://www.linkedin.com/posts/…'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _text,
        minLines: 3,
        maxLines: 8,
        decoration: InputDecoration(labelText: tr("The post's text (needed for LinkedIn: Claude can't open it)"), alignLabelWithHint: true),
      ),
      const SizedBox(height: 12),
      Text(tr('Comment in'), style: TextStyle(fontSize: 13, color: c.text2)),
      const SizedBox(height: 6),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [ButtonSegment(value: 'en', label: Text(tr('English'))), ButtonSegment(value: 'ar', label: Text(tr('Arabic')))],
        selected: {_lang},
        onSelectionChanged: (s) => setState(() => _lang = s.first),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: ErrorLine(_error!)),
      const SizedBox(height: 8),
      Text(tr('Its comment is written at the next morning run.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
      const SizedBox(height: 14),
      FilledButton.icon(onPressed: _busy ? null : _add, icon: const Icon(LucideIcons.plus, size: 16), label: Text(tr('Add'))),
    ]);
  }
}
