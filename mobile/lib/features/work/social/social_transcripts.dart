import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/models.dart';
import '../../../core/poll.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'social_common.dart';

/// Social → Video transcripts (design/mockups/social-transcripts.js): Instagram and TikTok videos turned into text, in
/// named batches. Add by pasting links, from a file, or from a TikTok account's latest videos. Each video tries its
/// captions first, then Groq's free speech-to-text. API: seo/web/social_transcripts_api.py.
class VideoTranscripts extends ConsumerStatefulWidget {
  const VideoTranscripts({super.key, required this.site, required this.head});
  final Site site;
  final Widget head;
  @override
  ConsumerState<VideoTranscripts> createState() => _VideoTranscriptsState();
}

const _langNames = {
  'ar': 'Arabic', 'fr': 'French', 'en': 'English', 'es': 'Spanish', 'de': 'German', 'it': 'Italian', 'pt': 'Portuguese', 'tr': 'Turkish', 'ru': 'Russian',
  'hi': 'Hindi', 'ur': 'Urdu', 'fa': 'Persian',
};

bool _working(Map<String, Object?> c) => (jInt(c['queued']) ?? 0) + (jInt(c['working']) ?? 0) > 0;
String _clock(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
String _plural(int n, String one, String many) => trf(n == 1 ? one : many, {'n': Fmt.n(n)});

class _VideoTranscriptsState extends ConsumerState<VideoTranscripts> {
  Map<String, Object?>? _list;
  Object? _error;
  final Map<int, Map<String, Object?>> _detail = {};
  final Set<int> _open = {};
  final Set<int> _full = {};
  StreamSubscription<Map<String, dynamic>>? _watch;

  // Adding videos
  String _mode = 'paste';
  final _name = TextEditingController();
  final _paste = TextEditingController();
  final _account = TextEditingController();
  final _key = TextEditingController();
  final _cookies = TextEditingController();
  Map<String, Object?>? _found; // from pasted text
  Map<String, Object?>? _file; // from a file
  String _fileName = '';
  int _count = 10;
  List<Map<String, Object?>>? _videos; // a TikTok account's
  final Set<String> _picked = {};
  String _busy = '';
  String? _addError, _keyError, _cookiesNote;
  Timer? _findTimer;
  int _findSeq = 0;

  int get site => widget.site.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _watch?.cancel();
    _findTimer?.cancel();
    for (final c in [_name, _paste, _account, _key, _cookies]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = jMap(await Api.instance.get('social/transcripts', query: {'site_id': site}));
      if (!mounted) return;
      setState(() {
        _list = l;
        _error = null;
      });
      for (final id in [..._open]) {
        await _loadBatch(id);
      }
      _follow();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadBatch(int id) async {
    try {
      final b = jMap(await Api.instance.get('social/transcripts/batches/$id'));
      if (mounted) setState(() => _detail[id] = b);
    } on ApiError catch (e) {
      if (e.status == 404 && mounted) {
        setState(() {
          _open.remove(id);
          _detail.remove(id);
        });
      }
    }
  }

  bool _anyWorking(Map<String, Object?>? l) => jList(l?['batches']).any((b) => _working(jMap(jMap(b)['counts'])));

  /// While a batch is still being written out, its numbers and rows come back by themselves.
  void _follow() {
    if (_watch != null || !_anyWorking(_list)) return;
    _watch = poll('social/transcripts', query: {'site_id': site}, done: (l) => !_anyWorking(l), first: const Duration(seconds: 4), slowest: const Duration(seconds: 20), most: const Duration(minutes: 60))
        .listen((l) async {
      if (!mounted) return;
      setState(() => _list = l);
      for (final id in [..._open]) {
        await _loadBatch(id);
      }
    }, onError: (_) => _watch = null, onDone: () => _watch = null);
  }

  String _defaultName() => trf('Videos {date}', {'date': Fmt.dayShort(Day.iso(DateTime.now()))});

  List<String> _toAdd() {
    if (_mode == 'paste') return _found != null && !jYes(_found!['too_many']) ? [for (final v in jList(_found!['videos'])) '${jMap(v)['url']}'] : [];
    if (_mode == 'file') return _file != null && !jYes(_file!['too_many']) ? [for (final v in jList(_file!['videos'])) '${jMap(v)['url']}'] : [];
    return [for (final v in _videos ?? const <Map<String, Object?>>[]) if (_picked.contains(v['url'])) '${v['url']}'];
  }

  void _findLater(String words) {
    _findTimer?.cancel();
    setState(() => _addError = null);
    _findTimer = Timer(const Duration(milliseconds: 350), () async {
      final seq = ++_findSeq;
      if (words.trim().isEmpty) {
        setState(() => _found = null);
        return;
      }
      try {
        final f = jMap(await Api.instance.post('social/transcripts/find', {'text': words}));
        if (seq == _findSeq && mounted) setState(() => _found = f);
      } on ApiError catch (e) {
        if (seq == _findSeq && mounted) setState(() => _addError = e.message);
      }
    });
  }

  Future<void> _pickFile() async {
    final files = await pickFiles(extensions: const ['txt', 'csv', 'xlsx', 'xlsm', 'docx']);
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    setState(() {
      _fileName = f.name;
      _file = null;
      _addError = null;
      _busy = 'file';
    });
    try {
      final got = jMap(await Api.instance.upload('social/transcripts/file', FormData.fromMap({'file': f.part})));
      if (mounted) setState(() => _file = got);
    } on ApiError catch (e) {
      if (mounted) setState(() => _addError = e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _listAccount() async {
    final url = _account.text.trim();
    if (url.isEmpty) {
      setState(() => _addError = tr("Paste an account's address, like https://www.tiktok.com/@name."));
      return;
    }
    setState(() {
      _busy = 'account';
      _addError = null;
      _videos = null;
    });
    try {
      final got = jMap(await Api.instance.post('social/transcripts/account', {'site_id': site, 'url': url, 'count': _count}));
      if (!mounted) return;
      setState(() {
        _videos = [for (final v in jList(got['videos'])) jMap(v)];
        _picked
          ..clear()
          ..addAll(_videos!.map((v) => '${v['url']}'));
        final at = RegExp(r'@([\w.\-]+)').firstMatch(url)?.group(1);
        if (_name.text.isEmpty && at != null) _name.text = '@$at · ${_defaultName()}';
      });
    } on ApiError catch (e) {
      if (mounted) setState(() => _addError = e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _start() async {
    final urls = _toAdd();
    if (urls.isEmpty || _busy.isNotEmpty) return;
    setState(() {
      _busy = 'start';
      _addError = null;
    });
    try {
      final made = jMap(await Api.instance.post('social/transcripts/batches', {
        'site_id': site,
        'name': _name.text.trim().isEmpty ? _defaultName() : _name.text.trim(),
        'origin': _mode,
        'urls': urls,
      }));
      if (!mounted) return;
      final id = jInt(made['id'])!;
      setState(() {
        _name.clear();
        _paste.clear();
        _found = null;
        _file = null;
        _fileName = '';
        _account.clear();
        _videos = null;
        _picked.clear();
        _open.add(id);
        _detail[id] = made;
        _busy = '';
      });
      toast(context, _plural(jInt(jMap(made['counts'])['total']) ?? urls.length, '{n} video is being written out', '{n} videos are being written out'));
      await _load();
    } on ApiError catch (e) {
      if (mounted) {
        setState(() {
          _addError = e.message;
          _busy = '';
        });
      }
    }
  }

  Future<void> _saveKey() async {
    final key = _key.text.trim();
    if (key.isEmpty) {
      setState(() => _keyError = tr('Paste the key first.'));
      return;
    }
    setState(() {
      _busy = 'key';
      _keyError = null;
    });
    try {
      await Api.instance.put('app-keys/groq', {'key': key});
      final tested = jMap(await Api.instance.post('app-keys/groq/test', {}));
      if (tested['ok'] == false) {
        if (mounted) setState(() => _keyError = jStr(tested['note']));
      } else {
        _key.clear();
        if (mounted) toast(context, tr('Groq is connected.'));
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _keyError = e.status == 403 ? tr('Only an admin can add keys. Ask an admin to paste it.') : e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
    await _load();
  }

  Future<void> _saveCookies() async {
    final words = _cookies.text.trim();
    if (!words.contains('instagram.com')) {
      setState(() => _cookiesNote = tr("These don't look like Instagram cookies: the file should have lines with instagram.com."));
      return;
    }
    setState(() {
      _busy = 'cookies';
      _cookiesNote = null;
    });
    try {
      await Api.instance.put('app-keys/instagram', {'key': words});
      _cookies.clear();
      if (mounted) setState(() => _cookiesNote = tr('Saved. Failed Instagram videos can be tried again now.'));
    } on ApiError catch (e) {
      if (mounted) setState(() => _cookiesNote = e.status == 403 ? tr('Only an admin can save them.') : e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _act(Future<void> Function() fn) async {
    try {
      await fn();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
    await _load();
  }

  Future<void> _toggle(int id) async {
    if (_open.contains(id)) {
      setState(() => _open.remove(id));
      return;
    }
    setState(() => _open.add(id));
    await _loadBatch(id);
  }

  Future<void> _rename(Map<String, Object?> b) async {
    final name = await askText(context, title: tr('New name for this batch'), initial: jStr(b['name']) ?? '', confirm: 'Rename');
    if (name == null || name.trim().isEmpty) return;
    await _act(() => Api.instance.patch('social/transcripts/batches/${b['id']}', {'name': name.trim()}));
  }

  Future<void> _delete(Map<String, Object?> b) async {
    final yes = await confirmAction(context,
        title: trf('Delete "{name}"?', {'name': jStr(b['name']) ?? ''}), detail: tr("Its transcripts are deleted too. This can't be undone."), confirm: tr('Delete'), danger: true);
    if (!yes) return;
    final id = jInt(b['id'])!;
    setState(() {
      _open.remove(id);
      _detail.remove(id);
    });
    await _act(() => Api.instance.delete('social/transcripts/batches/$id'));
  }

  Future<void> _download(Map<String, Object?> b) async {
    final kind = await pickOne<String>(context, title: tr('Download all'), options: [('docx', tr('Word')), ('xlsx', tr('Excel')), ('txt', tr('Text'))], leading: (_) => const Icon(LucideIcons.fileText, size: 18));
    if (kind == null) return;
    final safe = (jStr(b['name']) ?? 'transcripts').replaceAll(RegExp(r'[^\w\- ]+', unicode: true), '').trim().replaceAll(RegExp(r'[\s\-]+'), '-');
    try {
      await downloadFile('social/transcripts/batches/${b['id']}/download', query: {'format': kind}, filename: '${safe.isEmpty ? 'transcripts' : safe}.$kind');
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  Future<void> _copyAll(Map<String, Object?> d) async {
    final words = jList(d['items'])
        .map(jMap)
        .where((i) => i['status'] == 'done' && (jStr(i['transcript']) ?? '').isNotEmpty)
        .map((i) => '${jStr(i['title']) ?? i['url']}\n${i['url']}\n\n${i['transcript']}')
        .join('\n\n———\n\n');
    final ok = await copyText(words);
    if (mounted) toast(context, tr(ok ? 'All transcripts copied' : "Couldn't copy. Select the text and copy it yourself."));
  }

  @override
  Widget build(BuildContext context) {
    final l = _list;
    final children = <Widget>[widget.head];
    if (l == null) {
      children.add(_error == null ? const Loading(blocks: 3) : Failed(_error!, onRetry: _load));
    } else {
      final edit = ref.watch(accessProvider).canEdit('social');
      children.addAll([
        if (!jYes(l['groq']) && edit) _groqCard(),
        if (edit) _addCard(),
        _batchesCard(l, edit),
        if (edit) _cookiesCard(),
      ]);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: children),
    );
  }

  Widget _groqCard() {
    final c = C.of(context);
    return Panel(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardHead(tr('Connect Groq to write out videos without captions')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(
              tr("Most videos have no captions the app can read, so their words come from Groq's free speech-to-text. It costs nothing: a free account has a few hours of audio a day."),
              style: TextStyle(fontSize: 12.5, color: c.text2),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(onPressed: () => openLink('https://console.groq.com/keys'), icon: const Icon(LucideIcons.externalLink, size: 14), label: const Text('console.groq.com/keys')),
            ),
            Text(tr('Paste the key here. It is kept sealed, like every other key.'), style: TextStyle(fontSize: 12.5, color: c.text2)),
            const SizedBox(height: 8),
            TextField(controller: _key, obscureText: true, autocorrect: false, decoration: InputDecoration(labelText: tr('Groq key'), hintText: 'gsk_…')),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy == 'key' ? null : _saveKey,
              icon: const Icon(LucideIcons.keyRound, size: 16),
              label: Text(tr(_busy == 'key' ? 'Checking…' : 'Save and check')),
            ),
            if (_keyError != null) Padding(padding: const EdgeInsets.only(top: 8), child: ErrorLine(_keyError!)),
          ]),
        ),
      ]),
    );
  }

  Widget _foundLine(Map<String, Object?>? found) {
    if (found == null) return const SizedBox.shrink();
    final c = C.of(context);
    final videos = [for (final v in jList(found['videos'])) jMap(v)];
    final parts = [videos.isNotEmpty ? _plural(videos.length, '{n} video found', '{n} videos found') : tr('No Instagram or TikTok video links yet')];
    if (jYes(found['too_many'])) parts.add(tr('over 200: split them into two batches'));
    final tt = videos.where((v) => v['platform'] == 'tiktok').length, ig = videos.length - tt;
    final accounts = jList(found['accounts']);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Semantics(
          liveRegion: true,
          child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(parts.join(', '), style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
            if (tt > 0) Row(mainAxisSize: MainAxisSize.min, children: [const BrandLogo('tiktok', size: 14), const SizedBox(width: 3), Text('$tt', style: TextStyle(color: c.text2))]),
            if (ig > 0) Row(mainAxisSize: MainAxisSize.min, children: [const BrandLogo('instagram', size: 14), const SizedBox(width: 3), Text('$ig', style: TextStyle(color: c.text2))]),
          ]),
        ),
        if (accounts.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(_plural(accounts.length, '{n} account link is not a video.', '{n} account links are not videos.'), style: TextStyle(fontSize: 12.5, color: c.text2)),
          TextButton(
            onPressed: () => setState(() {
              _mode = 'account';
              _account.text = '${jMap(accounts.first)['url']}';
            }),
            child: Text(tr("List that account's videos")),
          ),
        ],
      ]),
    );
  }

  Widget _modeBody() {
    final c = C.of(context);
    if (_mode == 'paste') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _paste,
          minLines: 5,
          maxLines: 10,
          autocorrect: false,
          keyboardType: TextInputType.multiline,
          onChanged: _findLater,
          decoration: InputDecoration(labelText: tr('Video links'), hintText: tr('Paste links here, one per line or mixed with any other text'), alignLabelWithHint: true),
        ),
        _foundLine(_found),
      ]);
    }
    if (_mode == 'file') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Material(
          color: c.sunk,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: c.line2)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: _busy == 'file' ? null : _pickFile,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                Icon(LucideIcons.paperclip, size: 20, color: c.text2),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_fileName.isEmpty ? tr('Choose a file') : _fileName, style: TextStyle(fontWeight: FontWeight.w700, color: c.text)),
                    Text(tr('.txt, .csv, Excel or Word, up to 5 MB. Links are found in any column.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
        if (_busy == 'file') Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('Reading the file…'), style: TextStyle(color: c.muted, fontSize: 13))) else _foundLine(_file),
      ]);
    }
    final videos = _videos;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: _account, keyboardType: TextInputType.url, autocorrect: false, decoration: InputDecoration(labelText: tr('TikTok account address'), hintText: 'https://www.tiktok.com/@name')),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: _count,
            decoration: InputDecoration(labelText: tr('How many videos')),
            items: [for (final n in const [10, 25, 50]) DropdownMenuItem(value: n, child: Text(trf('Latest {n}', {'n': n})))],
            onChanged: (v) => setState(() => _count = v ?? 10),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
          onPressed: _busy == 'account' ? null : _listAccount,
          icon: const Icon(LucideIcons.search, size: 16),
          label: Text(tr(_busy == 'account' ? 'Listing…' : 'List videos')),
        ),
      ]),
      const SizedBox(height: 6),
      Text(tr("Instagram doesn't let the app list an account: paste its video links instead."), style: TextStyle(fontSize: 12.5, color: c.muted)),
      if (videos != null) ...[
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: Text(trf('{n} of {all} ticked', {'n': _picked.length, 'all': videos.length}), style: TextStyle(fontWeight: FontWeight.w700, color: c.text))),
          TextButton(
            onPressed: () => setState(() {
              if (_picked.length == videos.length) {
                _picked.clear();
              } else {
                _picked.addAll(videos.map((v) => '${v['url']}'));
              }
            }),
            child: Text(tr(_picked.length == videos.length ? 'Untick all' : 'Tick all')),
          ),
        ]),
        for (final v in videos)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: _picked.contains(v['url']),
            onChanged: (on) => setState(() => on == true ? _picked.add('${v['url']}') : _picked.remove('${v['url']}')),
            title: Text(jStr(v['title']) ?? '${v['url']}', maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: dirOf(jStr(v['title']))),
            secondary: jInt(v['duration']) != null ? Text(_clock(jInt(v['duration'])!), style: TextStyle(color: c.muted, fontSize: 12.5, fontFeatures: const [FontFeature.tabularFigures()])) : null,
          ),
      ],
    ]);
  }

  Widget _addCard() {
    final c = C.of(context);
    final count = _toAdd().length;
    const modes = [('paste', 'Paste links', LucideIcons.listPlus), ('file', 'Upload a file', LucideIcons.paperclip), ('account', 'A TikTok account', LucideIcons.user)];
    return Panel(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardHead(tr('Add videos'), sub: tr('Instagram and TikTok, up to 200 at a time')),
        ChipRow(
          wrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          items: [for (final m in modes) ChipItem(m.$1, tr(m.$2), leading: Icon(m.$3, size: 15, color: _mode == m.$1 ? c.onInk : c.text2))],
          selected: _mode,
          onSelect: (id) => setState(() {
            _mode = id;
            _addError = null;
          }),
        ),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _modeBody()),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(controller: _name, maxLength: 120, decoration: InputDecoration(labelText: tr('Batch name'), hintText: _defaultName(), counterText: '')),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: FilledButton.icon(
            onPressed: count > 0 && _busy.isEmpty ? _start : null,
            icon: const Icon(LucideIcons.fileText, size: 16),
            label: Text(_busy == 'start' ? tr('Starting…') : (count > 0 ? _plural(count, 'Write out {n} video', 'Write out {n} videos') : tr('Write out the videos'))),
          ),
        ),
        if (_addError != null) Padding(padding: const EdgeInsets.fromLTRB(14, 10, 14, 0), child: ErrorLine(_addError!)),
      ]),
    );
  }

  Widget _batchesCard(Map<String, Object?> l, bool edit) {
    final c = C.of(context);
    final all = [for (final b in jList(l['batches'])) jMap(b)];
    if (all.isEmpty) {
      return Panel(child: Empty(tr('No batches yet. Add videos above: each batch keeps its transcripts together.'), icon: LucideIcons.fileVideo));
    }
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        CardHead(tr('Batches')),
        for (var n = 0; n < all.length; n++) ...[
          if (n > 0) Divider(height: 1, color: c.line),
          _batchRow(all[n], edit),
        ],
      ]),
    );
  }

  Widget _progress(Map<String, Object?> counts) {
    final c = C.of(context);
    final total = jInt(counts['total']) ?? 0;
    if (total == 0) return const SizedBox.shrink();
    final doneN = jInt(counts['done']) ?? 0, failed = jInt(counts['failed']) ?? 0;
    final working = _working(counts);
    final words = working ? trf('{done} of {all} done', {'done': Fmt.n(doneN), 'all': Fmt.n(total)}) : _plural(doneN, '{n} transcript', '{n} transcripts');
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(working ? LucideIcons.clock : LucideIcons.circleCheck, size: 14, color: working ? c.blueText : c.up),
          const SizedBox(width: 5),
          Flexible(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: words, style: TextStyle(color: c.text2)),
              if (failed > 0) TextSpan(text: ' · ${_plural(failed, '{n} failed', '{n} failed')}', style: TextStyle(color: c.down, fontWeight: FontWeight.w600)),
            ]), style: const TextStyle(fontSize: 12.5, fontFeatures: [FontFeature.tabularFigures()])),
          ),
        ]),
        if (working)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Semantics(
              label: tr('Progress'),
              value: '${doneN + failed} / $total',
              child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (doneN + failed) / total, minHeight: 5)),
            ),
          ),
      ]),
    );
  }

  Widget _batchRow(Map<String, Object?> b, bool edit) {
    final c = C.of(context);
    final id = jInt(b['id'])!;
    final open = _open.contains(id);
    const origins = {'paste': 'Pasted', 'file': 'From a file', 'account': 'From an account'};
    final sub = [tr(origins[b['origin']] ?? ''), stampWords(jStr(b['created_at'])), if (jStr(b['by']) != null) jStr(b['by'])!].where((s) => s.isNotEmpty).join(' · ');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          onTap: () => _toggle(id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 12, 14, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 20, color: c.text2),
              const SizedBox(width: 6),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(jStr(b['name']) ?? '', textDirection: dirOf(jStr(b['name'])), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: c.text)),
                  Text(sub, style: TextStyle(fontSize: 12.5, color: c.muted)),
                  _progress(jMap(b['counts'])),
                ]),
              ),
            ]),
          ),
        ),
      ),
      if (open) _batchBody(b, edit),
    ]);
  }

  Widget _batchBody(Map<String, Object?> b, bool edit) {
    final c = C.of(context);
    final d = _detail[jInt(b['id'])];
    if (d == null) return Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Text(tr('Loading…'), style: TextStyle(color: c.muted)));
    final counts = jMap(d['counts']);
    final done = jInt(counts['done']) ?? 0, failed = jInt(counts['failed']) ?? 0;
    return Container(
      color: c.sunk,
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            if (done > 0) OutlinedButton.icon(onPressed: () => _download(d), icon: const Icon(LucideIcons.download, size: 16), label: Text(tr('Download all'))),
            if (done > 0) OutlinedButton.icon(onPressed: () => _copyAll(d), icon: const Icon(LucideIcons.copy, size: 16), label: Text(tr('Copy all'))),
            if (failed > 0 && edit)
              OutlinedButton.icon(
                onPressed: () => _act(() => Api.instance.post('social/transcripts/batches/${d['id']}/retry', {})),
                icon: const Icon(LucideIcons.rotateCcw, size: 16),
                label: Text(_plural(failed, 'Try the failed one again', 'Try the {n} failed again')),
              ),
            if (edit) TextButton.icon(onPressed: () => _rename(d), icon: const Icon(LucideIcons.pencil, size: 16), label: Text(tr('Rename'))),
            if (edit) TextButton.icon(onPressed: () => _delete(d), icon: const Icon(LucideIcons.trash2, size: 16), label: Text(tr('Delete'))),
          ]),
        ),
        for (final it in jList(d['items']).map(jMap)) ...[Divider(height: 1, color: c.line), _itemRow(it, edit)],
      ]),
    );
  }

  Widget _itemRow(Map<String, Object?> it, bool edit) {
    final c = C.of(context);
    final platform = jStr(it['platform']) ?? 'tiktok';
    final status = jStr(it['status']);
    final who = [jStr(it['author']) ?? '', if (jInt(it['duration']) != null) _clock(jInt(it['duration'])!)].where((s) => s.isNotEmpty).join(' · ');
    final title = jStr(it['title']) ?? trf('{p} video', {'p': PlatformTag.nameOf(platform)});
    final pill = switch (status) {
      'queued' => Pill(tr('Waiting'), icon: LucideIcons.clock),
      'working' => Pill(tr('Writing out…'), icon: LucideIcons.refreshCw, tone: 'blue'),
      'failed' => Pill(tr('Failed'), icon: LucideIcons.octagonAlert, tone: 'bad'),
      _ => null,
    };
    final head = Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(top: 2), child: BrandLogo(platform, size: 16)),
      const SizedBox(width: 8),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => openLink('${it['url']}'),
            child: Text(title, textDirection: dirOf(title), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: c.blueText)),
          ),
          if (who.isNotEmpty) Text(who, style: TextStyle(fontSize: 12.5, color: c.muted)),
          if (pill != null) Padding(padding: const EdgeInsets.only(top: 4), child: pill),
        ]),
      ),
    ]);
    final caption = jStr(it['caption']);
    final captionBlock = caption == null || caption.isEmpty
        ? const SizedBox.shrink()
        : Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              shape: const Border(),
              collapsedShape: const Border(),
              dense: true,
              title: Text(tr('Caption under the video'), style: TextStyle(fontSize: 12.5, color: c.muted)),
              children: [Quote(caption)],
            ),
          );
    final transcript = jStr(it['transcript']);
    final List<Widget> parts;
    if (status == 'queued' || status == 'working') {
      parts = [if (jStr(it['error']) != null) Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr(jStr(it['error'])!), style: TextStyle(fontSize: 12.5, color: c.muted)))];
    } else if (status == 'failed' || transcript == null || transcript.isEmpty) {
      final bad = status == 'failed';
      final why = tr(jStr(it['error']) ?? 'Not written out.');
      parts = [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: bad
              ? ErrorLine(why)
              : Row(children: [Icon(LucideIcons.info, size: 14, color: c.muted), const SizedBox(width: 6), Expanded(child: Text(why, style: TextStyle(fontSize: 13, color: c.muted)))]),
        ),
        if (bad && edit)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => _act(() => Api.instance.post('social/transcripts/items/${it['id']}/retry', {})),
                icon: const Icon(LucideIcons.rotateCcw, size: 16),
                label: Text(tr('Try again')),
              ),
            ),
          ),
        captionBlock,
      ];
    } else {
      final id = jInt(it['id'])!;
      final long = transcript.length > 420;
      final clamped = long && !_full.contains(id);
      final lang = jStr(it['lang']);
      final how = it['method'] == 'captions' ? tr("From the video's captions") : (it['method'] == 'groq' ? tr('Written out by Groq') : '');
      final langName = lang == null ? '' : tr(_langNames[lang] ?? lang.toUpperCase());
      final words = transcript.trim().split(RegExp(r'\s+')).length;
      final meta = [how, langName, _plural(words, '{n} word', '{n} words')].where((s) => s.isNotEmpty).join(' · ');
      final dir = dirOf(transcript, lang: lang);
      parts = [
        const SizedBox(height: 8),
        Text(
          transcript,
          textDirection: dir,
          maxLines: clamped ? 6 : null,
          overflow: clamped ? TextOverflow.fade : null,
          style: TextStyle(fontSize: dir == TextDirection.rtl ? 15.5 : 14, height: 1.55, color: c.text),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await copyText(transcript);
              if (mounted) toast(context, tr(ok ? 'Copied' : "Couldn't copy. Select the text and copy it yourself."));
            },
            icon: const Icon(LucideIcons.copy, size: 16),
            label: Text(tr('Copy')),
          ),
          if (long)
            TextButton(
              onPressed: () => setState(() => _full.contains(id) ? _full.remove(id) : _full.add(id)),
              child: Text(tr(clamped ? 'Show all' : 'Show less')),
            ),
        ]),
        Padding(padding: const EdgeInsets.only(top: 4), child: Text(meta, style: TextStyle(fontSize: 12, color: c.muted))),
        captionBlock,
      ];
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, ...parts]),
    );
  }

  Widget _cookiesCard() {
    final c = C.of(context);
    return Panel(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          title: Text(tr('Instagram sign-in (only if Instagram refuses)'), style: Theme.of(context).textTheme.titleSmall),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tr('Instagram often asks the server to sign in. Export your Instagram cookies as a cookies.txt file with a browser add-on such as "Get cookies.txt LOCALLY", and paste its contents here. They are kept sealed and only sent to Instagram. They stop working after a few weeks: paste them again then.'),
              style: TextStyle(fontSize: 12.5, color: c.text2),
            ),
            const SizedBox(height: 10),
            TextField(controller: _cookies, minLines: 4, maxLines: 8, autocorrect: false, decoration: InputDecoration(labelText: tr('Instagram cookies'), hintText: '# Netscape HTTP Cookie File', alignLabelWithHint: true)),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(onPressed: _busy == 'cookies' ? null : _saveCookies, icon: const Icon(LucideIcons.keyRound, size: 16), label: Text(tr('Save the cookies'))),
            ),
            if (_cookiesNote != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_cookiesNote!, style: TextStyle(fontSize: 13, color: c.text2))),
          ],
        ),
      ),
    );
  }
}
