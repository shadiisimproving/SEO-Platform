import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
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
import '../../widgets/sheets.dart';
import 'kw_common.dart';
import 'kw_places.dart';
import 'kw_refresh.dart';
import 'kw_widgets.dart';

/// Add keywords (keywords-real.js addPanel + saveKeywords): a site, the keywords one per line or a file, the country and
/// language (starting on those this site's keywords use most), and Keyword ideas at the top whose Add puts words in the list.
/// POST keywords/upload; each new keyword then gets one free check, and the list asks again until it's in.
Future<void> openAddKeywords(BuildContext context, WidgetRef ref, {String prefill = '', String? host}) async {
  final added = await openSheet<bool>(context, title: tr('Add keywords'), tall: true, builder: (ctx) => _AddForm(prefill: prefill, host: host));
  if (added == true && context.mounted) {
    toast(context, tr('Keywords added'));
    ref.read(kwChangedProvider.notifier).bump();
    await reload(ref, rankingsReq);
  }
}

class _AddForm extends ConsumerStatefulWidget {
  const _AddForm({required this.prefill, required this.host});
  final String prefill;
  final String? host;
  @override
  ConsumerState<_AddForm> createState() => _AddFormState();
}

class _AddFormState extends ConsumerState<_AddForm> {
  late final _text = TextEditingController(text: widget.prefill);
  final _ideaQ = TextEditingController();
  String _site = '', _country = '', _language = '', _why = '';
  PickedFile? _file;
  String? _error, _ideasError;
  bool _busy = false, _finding = false;
  List<String>? _ideas;
  ({String country, String language})? _asked;

  @override
  void initState() {
    super.initState();
    final sites = ref.read(bootProvider)?.sites ?? const [];
    _site = widget.host ?? ref.read(siteHostProvider) ?? (sites.isEmpty ? '' : sites.first.host);
    // Country and language start on the ones this site's keywords use most.
    final rows = rowsOf(ref.read(apiGet(rankingsReq)).value, _site.isEmpty ? null : _site);
    final counts = <String, int>{};
    for (final r in rows) {
      counts.update('${r.country}|${r.language}', (n) => n + 1, ifAbsent: () => 1);
    }
    if (counts.isNotEmpty) {
      final top = (counts.entries.toList()..sort((a, b) => b.value - a.value)).first.key.split('|');
      _country = top[0].toUpperCase();
      _language = top[1];
      if (_country.isNotEmpty || _language.isNotEmpty) _why = tr("Most used by this site's keywords.");
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _ideaQ.dispose();
    super.dispose();
  }

  Set<String> get _tracked => {for (final r in rowsOf(ref.read(apiGet(rankingsReq)).value, _site.isEmpty ? null : _site)) r.keyword.toLowerCase()};
  Set<String> get _inList => {for (final w in _text.text.split('\n')) if (w.trim().isNotEmpty) w.trim().toLowerCase()};

  void _addWords(List<String> words) {
    final have = _inList;
    final fresh = words.where((w) => !have.contains(w.trim().toLowerCase())).toList();
    final base = _text.text.trimRight();
    setState(() {
      _text.text = [if (base.isNotEmpty) base, ...fresh].join('\n');
      if (_asked != null) {
        _country = _asked!.country.toUpperCase();
        _language = _asked!.language;
        _why = tr('The country and language of these ideas.');
      }
    });
    toast(context, '${Fmt.n(fresh.length)} ${tr(fresh.length == 1 ? 'keyword' : 'keywords')} · ${tr('In the list')}');
  }

  Future<void> _find() async {
    if (_ideaQ.text.trim().isEmpty) return;
    setState(() {
      _finding = true;
      _ideasError = null;
    });
    try {
      final Object? a = await Api.instance.get('keyword-ideas', query: {'q': _ideaQ.text.trim(), 'country': _country, 'language': _language});
      setState(() {
        _ideas = [for (final w in a.map['ideas'].list) '$w'];
        _asked = (country: _country, language: _language);
      });
    } on ApiError catch (e) {
      setState(() {
        _ideas = null;
        _ideasError = tr(e.message);
      });
    } finally {
      if (mounted) setState(() => _finding = false);
    }
  }

  Future<void> _save() async {
    if (_text.text.trim().isEmpty && _file == null) {
      setState(() => _error = tr('Add a keyword or choose a file.'));
      return;
    }
    final sites = ref.read(bootProvider)?.sites ?? const [];
    final site = sites.where((s) => s.host == _site).firstOrNull;
    if (site == null) {
      setState(() => _error = tr('Add a site first'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_file != null) {
        await Api.instance.upload('keywords/upload', FormData.fromMap({'file': _file!.part, 'site_id': '${site.id}', 'country': _country, 'language': _language}));
      } else {
        await Api.instance.post('keywords/upload', {'site_id': site.id, 'text': _text.text, 'country': _country, 'language': _language});
      }
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      setState(() {
        _error = tr(e.message);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    final tracked = _tracked, inList = _inList;
    final fresh = (_ideas ?? const <String>[]).where((w) => !tracked.contains(w.toLowerCase()) && !inList.contains(w.toLowerCase())).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TapTip(
        message: tr('Each new keyword gets one check with a free tool, to see who really ranks. After that, DuckDuckGo is checked by itself every day, and the other engines when you press Refresh.'),
        child: Text(tr('One free check each; then DuckDuckGo daily, the rest on Refresh.'), style: TextStyle(color: c.text2, fontSize: 13)),
      ),
      const SizedBox(height: 12),
      // Keyword ideas, at the top as on the web's simpler screens.
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(tr('Keyword ideas'), style: Theme.of(context).textTheme.titleSmall)),
            TapTip(message: tr('Free and unofficial, so it can stop working.'), child: Text(tr("From Google's suggestions"), style: TextStyle(fontSize: 12, color: c.muted))),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _ideaQ, textInputAction: TextInputAction.search, onSubmitted: (_) => _find(), decoration: InputDecoration(hintText: tr('A word or two')))),
            const SizedBox(width: 8),
            OutlinedButton(style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)), onPressed: _finding ? null : _find, child: Text(tr('Find ideas'))),
          ]),
          if (_ideasError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_ideasError!, style: TextStyle(color: c.down, fontSize: 13))),
          if (_ideas != null && _ideas!.isEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(tr('No suggestions.'), style: TextStyle(color: c.muted))),
          if (_ideas != null && _ideas!.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                Expanded(child: Text('${Fmt.n(_ideas!.length)} ${tr('ideas')} · ${[_asked?.country.isNotEmpty == true ? countryName(_asked!.country) : tr('Any country'), if (_asked?.language.isNotEmpty == true) languageName(_asked!.language)].join(' · ')}', style: TextStyle(fontSize: 12, color: c.muted))),
                if (fresh.length > 1) TextButton.icon(onPressed: () => _addWords(fresh), icon: const Icon(LucideIcons.plus, size: 15), label: Text('${tr('Add all')} (${Fmt.n(fresh.length)})')),
              ]),
            ),
            for (final w in _ideas!)
              Row(children: [
                Expanded(child: Text(w, style: const TextStyle(fontSize: 14))),
                if (tracked.contains(w.toLowerCase()))
                  Text('✓ ${tr('Already tracked')}', style: TextStyle(fontSize: 12, color: c.muted))
                else if (inList.contains(w.toLowerCase()))
                  Text('✓ ${tr('In the list')}', style: TextStyle(fontSize: 12, color: c.up))
                else
                  TextButton.icon(onPressed: () => _addWords([w]), icon: const Icon(LucideIcons.plus, size: 15), label: Text(tr('Add'))),
              ]),
          ],
        ]),
      ),
      const SizedBox(height: 14),
      if (sites.length > 1) ...[
        PickField(label: tr('Site'), value: _site, choices: [for (final s in sites) (s.host, s.host)], onChanged: (v) => setState(() => _site = v)),
        const SizedBox(height: 12),
      ],
      TextField(
        controller: _text,
        minLines: 5,
        maxLines: 10,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(labelText: tr('Keywords, one per line'), alignLabelWithHint: true, errorText: _error),
      ),
      const SizedBox(height: 10),
      Row(children: [
        OutlinedButton.icon(
          icon: const Icon(LucideIcons.paperclip, size: 16),
          onPressed: () async {
            final f = await pickFiles(extensions: const ['csv', 'txt', 'tsv']);
            if (f.isNotEmpty) setState(() => _file = f.first);
          },
          label: Text(tr('Or upload a file')),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(_file?.name ?? tr('No file chosen'), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.text2))),
        if (_file != null) IconButton(tooltip: tr('Remove'), onPressed: () => setState(() => _file = null), icon: const Icon(LucideIcons.x, size: 18)),
      ]),
      const SizedBox(height: 12),
      CountryField(value: _country, onChanged: (v) => setState(() {
            _country = v;
            _why = '';
          })),
      const SizedBox(height: 12),
      LanguageField(value: _language, onChanged: (v) => setState(() {
            _language = v;
            _why = '';
          })),
      if (_why.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(_why, style: TextStyle(fontSize: 12, color: c.muted))),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Add keywords'))),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Cancel'))),
    ]);
  }
}
