import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/models.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/sheets.dart';
import 'social_common.dart';

/// Social → Writing guide: what you post about, the rules taught in plain words, Claude's weekly suggestions, the guide
/// itself (typed or uploaded as a skill), the websites and newsletters read each morning, and (admins) the mailbox and
/// the helpers' token. GET social/settings; PUT social/guide; POST social/skill, rules, rules/remove, proposals,
/// sources, sources/remove, token; PUT social/mailbox.
class SocialGuide extends ConsumerStatefulWidget {
  const SocialGuide({super.key, required this.site, required this.head});
  final Site site;
  final Widget head;
  @override
  ConsumerState<SocialGuide> createState() => _SocialGuideState();
}

class _SocialGuideState extends ConsumerState<SocialGuide> {
  Map<String, Object?>? _s;
  Object? _error;
  final _niche = TextEditingController();
  final _guide = TextEditingController();
  final _rule = TextEditingController();
  final _rss = TextEditingController();
  final _mail = TextEditingController();
  final _mailHost = TextEditingController();
  final _mailUser = TextEditingController();
  final _mailPass = TextEditingController();
  String? _sourceError;
  String? _token; // shown once, right after it's made
  String _busy = '';

  // Words typed but not saved: a fresh answer never puts the boxes back to the saved text.
  bool _nicheTouched = false, _guideTouched = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_niche, _guide, _rule, _rss, _mail, _mailHost, _mailUser, _mailPass]) {
      c.dispose();
    }
    super.dispose();
  }

  void _take(Map<String, Object?> s) {
    _s = s;
    if (!_nicheTouched) _niche.text = jStr(s['niche']) ?? '';
    if (!_guideTouched) _guide.text = jStr(s['guide']) ?? '';
    final mail = jMap(s['mail']);
    if (_mailHost.text.isEmpty) _mailHost.text = jStr(mail['host']) ?? '';
    if (_mailUser.text.isEmpty) _mailUser.text = jStr(mail['user']) ?? '';
  }

  Future<void> _load() async {
    try {
      final s = jMap(await Api.instance.get('social/settings', query: {'site_id': widget.site.id}));
      if (mounted) {
        setState(() {
          _take(s);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// One settings call; the answer is the whole settings view again.
  Future<bool> _call(String method, String path, Map<String, Object?> body, {String? done, String busy = ''}) async {
    setState(() => _busy = busy);
    try {
      final s = jMap(await Api.instance.send(method, path, body: {'site_id': widget.site.id, ...body}));
      if (!mounted) return true;
      setState(() => _take(s));
      if (done != null) toast(context, tr(done));
      return true;
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
      return false;
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _saveNiche() async {
    final sent = _niche.text;
    if (await _call('PUT', 'social/guide', {'niche': sent}, done: 'Saved', busy: 'niche') && _niche.text == sent) {
      _nicheTouched = false;
    }
  }

  Future<void> _saveGuide() async {
    final before = jInt(_s?['guide_version']) ?? 0;
    final sent = _guide.text;
    final ok = await _call('PUT', 'social/guide', {'guide': sent}, busy: 'guide');
    if (!ok || !mounted) return;
    if (_guide.text == sent) _guideTouched = false;
    final after = jInt(_s?['guide_version']) ?? 0;
    toast(context, tr(after > before ? 'Guide saved. The next drafts follow it.' : 'Nothing changed in the guide.'));
  }

  Future<void> _teach() async {
    if (_rule.text.trim().isEmpty) return;
    if (await _call('POST', 'social/rules', {'text': _rule.text}, done: 'Rule added: followed from the next draft', busy: 'rule')) _rule.clear();
  }

  Future<void> _uploadSkill() async {
    final files = await pickFiles(extensions: const ['md', 'markdown', 'txt', 'zip', 'skill']);
    if (files.isEmpty || !mounted) return;
    final f = files.first;
    if (f.bytes.length > 2 * 1024 * 1024) {
      toast(context, tr('The file is over 2 MB. A writing skill is text: remove images or other large files.'));
      return;
    }
    if (_guide.text.trim().isNotEmpty) {
      final yes = await confirmAction(context, title: tr('Replace the guide with this skill?'), detail: tr('The guide below is replaced. Your rules stay.'), confirm: tr('Replace the guide'), danger: true);
      if (!yes || !mounted) return;
    }
    setState(() => _busy = 'skill');
    try {
      final view = jMap(await Api.instance.upload('social/skill', FormData.fromMap({'file': f.part, 'site_id': '${widget.site.id}'})));
      if (!mounted) return;
      _guideTouched = false;
      setState(() => _take(view));
      toast(context, trf('Skill “{name}” loaded. The next drafts follow it.', {'name': jStr(view['skill']) ?? f.name}));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _addSource(String kind) async {
    final box = kind == 'rss' ? _rss : _mail;
    setState(() {
      _sourceError = null;
      _busy = 'src-$kind';
    });
    try {
      final s = jMap(await Api.instance.post('social/sources', {'site_id': widget.site.id, 'kind': kind, 'address': box.text.trim()}));
      if (!mounted) return;
      box.clear();
      setState(() => _take(s));
      toast(context, tr(kind == 'rss' ? 'Website added: read each morning' : 'Sender added: subscribe with your newsletter mailbox'));
    } on ApiError catch (e) {
      if (mounted) setState(() => _sourceError = e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _removeSource(int id) async {
    final ok = await confirmAction(context, title: tr('Remove this source?'), detail: tr('Its articles stop coming in. Ideas already read stay.'), confirm: tr('Remove'), danger: true);
    if (ok) await _call('POST', 'social/sources/remove', {'id': id}, done: 'Removed');
  }

  Future<void> _newToken() async {
    final set = jYes(jMap(_s?['token'])['set']);
    if (set) {
      final ok = await confirmAction(context, title: tr('Make a new token?'), detail: tr('The old one stops at once: update the writing helper with the new one.'), confirm: tr('Make a new token'), danger: true);
      if (!ok) return;
    }
    setState(() => _busy = 'token');
    try {
      final made = jMap(await Api.instance.post('social/token', {'site_id': widget.site.id}));
      if (!mounted) return;
      setState(() {
        _token = jStr(made['token']);
        _s?['token'] = {'set': true, 'last4': made['last4']};
      });
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _saveMailbox() async {
    setState(() => _busy = 'mailbox');
    try {
      await Api.instance.put('social/mailbox', {'site_id': widget.site.id, 'host': _mailHost.text, 'user': _mailUser.text, 'password': _mailPass.text});
      _mailPass.clear();
      if (mounted) toast(context, tr('Mailbox saved'));
      await _load();
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final children = <Widget>[widget.head];
    if (s == null) {
      children.add(_error == null ? const Loading(blocks: 4) : Failed(_error!, onRetry: _load));
    } else {
      children.addAll(_content(s));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: children),
    );
  }

  Widget _row(List<Widget> children) => Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 14), child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children));

  List<Widget> _content(Map<String, Object?> s) {
    final c = C.of(context);
    final access = ref.watch(accessProvider);
    final edit = access.canEdit('social');
    final admin = access.canAdmin();
    final rules = jList(s['rules']);
    final proposals = jList(s['proposals']);
    final sources = [for (final x in jList(s['sources'])) jMap(x)];
    final fromSkill = RegExp(r'^# Skill: (.+)$', multiLine: true).firstMatch(jStr(s['guide']) ?? '')?.group(1) ?? '';
    final token = jMap(s['token']);
    final mail = jMap(s['mail']);
    Widget field(TextEditingController ctl, {String? label, String? hint, int lines = 1, bool rtlAware = true, ValueChanged<String>? onChanged, TextInputType? keyboard, bool obscure = false}) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: ValueListenableBuilder(
          valueListenable: ctl,
          builder: (_, v, _) => TextField(
            controller: ctl,
            readOnly: !edit,
            obscureText: obscure,
            minLines: lines,
            maxLines: obscure ? 1 : (lines == 1 ? 1 : lines + 8),
            keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : TextInputType.text),
            textDirection: rtlAware ? dirOf(v.text) : null,
            onChanged: onChanged,
            decoration: InputDecoration(labelText: label, hintText: hint, alignLabelWithHint: true),
          ),
        ),
      );
    }

    Widget busyIcon(String key, IconData icon) => _busy == key ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(icon, size: 16);

    Widget sourceList(String kind) {
      final mine = sources.where((x) => x['kind'] == kind).toList();
      if (mine.isEmpty) return Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 8), child: Text(tr('None yet.'), style: TextStyle(color: c.muted, fontSize: 13)));
      return Column(children: [
        for (final x in mine)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 2, 4, 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: x['last_error'] != null
                    ? Icon(LucideIcons.triangleAlert, size: 16, color: c.down)
                    : (x['last_ok_at'] != null ? Icon(LucideIcons.circleCheck, size: 16, color: c.up) : Icon(LucideIcons.circle, size: 16, color: c.muted)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(jStr(x['label']) ?? jStr(x['address']) ?? '', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.text)),
                  if (jStr(x['label']) != null) Text(jStr(x['address']) ?? '', style: TextStyle(fontSize: 12.5, color: c.muted)),
                  if (jStr(x['last_error']) != null) Text(jStr(x['last_error'])!, style: TextStyle(fontSize: 12.5, color: c.down)),
                ]),
              ),
              if (edit)
                IconButton(
                  tooltip: tr('Remove'),
                  onPressed: () => _removeSource(jInt(x['id'])!),
                  icon: Icon(LucideIcons.trash2, size: 18, color: c.text2),
                ),
            ]),
          ),
      ]);
    }

    return [
      // What you post about
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('What you post about')),
          field(_niche, hint: tr('For example: company setup in Dubai, visas, tax for entrepreneurs'), lines: 2, onChanged: (_) => _nicheTouched = true),
          _row([
            if (edit) OutlinedButton(onPressed: _busy == 'niche' ? null : _saveNiche, child: Text(tr('Save'))),
            Text(tr('Grok searches X for this each morning.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
          ]),
        ]),
      ),
      // Rules
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('Rules'), sub: tr('Followed from the next draft on')),
          if (rules.isEmpty)
            Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: Text(tr("No rules yet. Write one the way you'd tell a person."), style: TextStyle(fontSize: 13, color: c.muted)))
          else
            for (final r in rules)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 4, 0),
                child: Row(children: [
                  Icon(LucideIcons.dot, size: 18, color: c.muted),
                  Expanded(child: Text(jStr(jMap(r)['text']) ?? '', textDirection: dirOf(jStr(jMap(r)['text'])), style: TextStyle(fontSize: 14, color: c.text))),
                  if (edit)
                    IconButton(
                      tooltip: tr('Remove this rule'),
                      onPressed: () => _call('POST', 'social/rules/remove', {'id': '${jMap(r)['id']}'}, done: 'Rule removed'),
                      icon: Icon(LucideIcons.trash2, size: 18, color: c.text2),
                    ),
                ]),
              ),
          if (edit) ...[
            const SizedBox(height: 6),
            field(_rule, label: tr('Teach a rule'), hint: tr('Teach a rule, like: never start with a question')),
            _row([
              FilledButton.icon(onPressed: _busy == 'rule' ? null : _teach, icon: busyIcon('rule', LucideIcons.plus), label: Text(tr('Teach'))),
            ]),
          ],
        ]),
      ),
      // Claude's suggestions
      if (proposals.isNotEmpty)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardHead(tr('Suggested by Claude this week'), sub: tr('From what you changed. Nothing is added without your yes.')),
            for (final p in proposals.map(jMap))
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(jStr(p['text']) ?? '', textDirection: dirOf(jStr(p['text'])), style: TextStyle(fontSize: 14, color: c.text)),
                  if ((jStr(p['why']) ?? '').isNotEmpty) Text(jStr(p['why'])!, textDirection: dirOf(jStr(p['why'])), style: TextStyle(fontSize: 12.5, color: c.muted)),
                  if (edit)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(spacing: 8, children: [
                        OutlinedButton.icon(
                          onPressed: () => _call('POST', 'social/proposals', {'id': '${p['id']}', 'accept': true}, done: 'Added to the guide'),
                          icon: const Icon(LucideIcons.check, size: 16),
                          label: Text(tr('Add to the guide')),
                        ),
                        TextButton(onPressed: () => _call('POST', 'social/proposals', {'id': '${p['id']}', 'accept': false}), child: Text(tr('No'))),
                      ]),
                    ),
                ]),
              ),
          ]),
        ),
      // The guide itself
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('Writing guide'), trailing: Padding(
            padding: const EdgeInsets.only(top: 2, right: 4),
            child: Text(trf('Version {n}', {'n': jInt(s['guide_version']) ?? 1}), style: TextStyle(fontSize: 12.5, color: c.muted, fontFeatures: const [FontFeature.tabularFigures()])),
          )),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Text(
              tr("Your voice in full: tone, dialect, how posts open, length, emojis and hashtags, with examples you like and don't like. We write the first version together."),
              style: TextStyle(fontSize: 12.5, color: c.text2),
            ),
          ),
          field(_guide, label: tr('Writing guide'), lines: 10, onChanged: (_) => _guideTouched = true),
          if (edit)
            _row([
              FilledButton(onPressed: _busy == 'guide' ? null : _saveGuide, child: Text(tr('Save the guide'))),
              OutlinedButton.icon(
                onPressed: _busy == 'skill' ? null : _uploadSkill,
                icon: busyIcon('skill', LucideIcons.upload),
                label: Text(tr(fromSkill.isNotEmpty ? 'Upload a new version' : 'Upload a skill')),
              ),
            ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Text(
              fromSkill.isNotEmpty ? trf('From your skill “{name}”.', {'name': fromSkill}) : tr('SKILL.md, or a .zip or .skill file. It replaces the guide.'),
              style: TextStyle(fontSize: 12.5, color: c.muted),
            ),
          ),
        ]),
      ),
      // Sources
      Panel(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CardHead(tr('Where ideas come from')),
          _subHead(LucideIcons.rss, tr('Websites')),
          sourceList('rss'),
          if (edit) ...[
            field(_rss, label: tr('Website feed address'), hint: 'https://example.com/feed', keyboard: TextInputType.url, rtlAware: false),
            _row([OutlinedButton.icon(onPressed: _busy == 'src-rss' ? null : () => _addSource('rss'), icon: busyIcon('src-rss', LucideIcons.plus), label: Text(tr('Add')))]),
          ],
          _subHead(LucideIcons.mail, tr('Newsletters')),
          sourceList('mail'),
          if (edit) ...[
            field(_mail, label: tr('Newsletter sender address'), hint: 'news@example.com', keyboard: TextInputType.emailAddress, rtlAware: false),
            _row([OutlinedButton.icon(onPressed: _busy == 'src-mail' ? null : () => _addSource('mail'), icon: busyIcon('src-mail', LucideIcons.plus), label: Text(tr('Add')))]),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Text(tr('Only mail from these senders is read. Everything else in the mailbox is left alone.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
          ),
          if (_sourceError != null) Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 10), child: ErrorLine(_sourceError!)),
          if (admin)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(tr(jYes(mail['set']) ? 'Newsletter mailbox: connected' : 'Newsletter mailbox: not connected'), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.text)),
                childrenPadding: const EdgeInsets.only(bottom: 4),
                children: [
                  field(_mailHost, label: tr('Mail server (IMAP)'), hint: 'mail.example.com', rtlAware: false),
                  field(_mailUser, label: tr('Mailbox address'), hint: 'newsletters@example.com', keyboard: TextInputType.emailAddress, rtlAware: false),
                  field(_mailPass, label: tr('Password'), hint: jYes(mail['set']) ? tr('Kept. Type to change it.') : null, obscure: true, rtlAware: false),
                  _row([OutlinedButton(onPressed: _busy == 'mailbox' ? null : _saveMailbox, child: Text(tr('Save the mailbox')))]),
                ],
              ),
            ),
        ]),
      ),
      // Helpers' token (admins)
      if (admin)
        Panel(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CardHead(tr('Helpers')),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text(
                jYes(token['set'])
                    ? trf('The writing helper and Grok sign in with a token ending in {last4}.', {'last4': jStr(token['last4']) ?? ''})
                    : tr('No helper token yet. The writing helper needs one to read the brief and send drafts.'),
                style: TextStyle(fontSize: 13.5, color: c.text),
              ),
            ),
            if (_token != null)
              Container(
                margin: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: c.warnPale, borderRadius: BorderRadius.circular(10)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr("Copy it now: it's shown only once."), style: TextStyle(fontWeight: FontWeight.w700, color: c.warn)),
                  const SizedBox(height: 6),
                  SelectableText(_token!, style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: c.text)),
                  const SizedBox(height: 6),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final ok = await copyText(_token!);
                        if (mounted) toast(context, tr(ok ? 'Copied' : "Couldn't copy: select it and copy it."));
                      },
                      icon: const Icon(LucideIcons.copy, size: 16),
                      label: Text(tr('Copy')),
                    ),
                  ),
                ]),
              ),
            _row([
              OutlinedButton.icon(
                onPressed: _busy == 'token' ? null : _newToken,
                icon: busyIcon('token', LucideIcons.keyRound),
                label: Text(tr(jYes(token['set']) ? 'Make a new token' : 'Make a token')),
              ),
              if (jYes(token['set'])) Text(tr('A new token stops the old one at once.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
            ]),
          ]),
        ),
    ];
  }

  Widget _subHead(IconData icon, String words) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
      child: Row(children: [
        Icon(icon, size: 16, color: c.text2),
        const SizedBox(width: 6),
        Text(words, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text)),
      ]),
    );
  }
}
