import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'find_words.dart';

/// "Upload keywords" (comp-list.js openUpload/submitUpload): a .csv/.txt file or pasted lines, a country and a language,
/// then POST keywords/upload. Returns the run the server started, or null when nothing was sent.
Future<Map<String, dynamic>?> openUploadSheet(BuildContext context, {required int siteId, required String host}) {
  return openSheet<Map<String, dynamic>>(
    context,
    title: tr('Upload keywords'),
    tall: true,
    builder: (_) => _UploadForm(siteId: siteId, host: host),
  );
}

const _maxBytes = 10 * 1024 * 1024;

class _UploadForm extends StatefulWidget {
  const _UploadForm({required this.siteId, required this.host});
  final int siteId;
  final String host;
  @override
  State<_UploadForm> createState() => _UploadFormState();
}

class _UploadFormState extends State<_UploadForm> {
  final _paste = TextEditingController();
  String? _fileName;
  Uint8List? _bytes;
  DecodedFile? _decoded;
  String _country = '', _language = '';
  String? _fileError, _textError, _marketError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _paste.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _paste.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final files = await pickFiles(extensions: const ['csv', 'tsv', 'txt']);
    if (files.isEmpty) return;
    final f = files.first;
    setState(() => _fileError = null);
    if (!RegExp(r'\.(csv|tsv|txt)$', caseSensitive: false).hasMatch(f.name)) {
      setState(() => _fileError = tr('Choose a .csv or .txt file.'));
      return;
    }
    if (f.bytes.length > _maxBytes) {
      setState(() => _fileError = tr('File too large: 10 MB at most.'));
      return;
    }
    setState(() {
      _fileName = f.name;
      _bytes = f.bytes;
      _decoded = decodeKeywordFile(f.bytes);
    });
  }

  void _forget() => setState(() {
    _fileName = null;
    _bytes = null;
    _decoded = null;
    _fileError = null;
  });

  Future<void> _save() async {
    setState(() {
      _fileError = _textError = _marketError = null;
    });
    final hasFile = _decoded != null;
    final found = readKeywords(hasFile ? _decoded!.text : _paste.text).keywords;
    if (found.isEmpty) {
      const message = 'No keywords found. Use one per line, or a column named keyword.';
      setState(() {
        if (hasFile) {
          _fileError = tr(message);
        } else {
          _textError = tr(_paste.text.trim().isNotEmpty ? message : 'Choose a file, or paste your keywords.');
        }
      });
      return;
    }
    setState(() => _busy = true);
    try {
      final dynamic run;
      if (hasFile) {
        // What the person saw is what gets saved: UTF-16 without a mark is sent as UTF-8 text, the rest as the file itself.
        final bytes = _decoded!.reencode ? Uint8List.fromList(utf8.encode(_decoded!.text)) : _bytes!;
        run = await Api.instance.upload(
          'keywords/upload',
          FormData.fromMap({'site_id': '${widget.siteId}', 'country': _country, 'language': _language, 'file': MultipartFile.fromBytes(bytes, filename: _fileName)}),
        );
      } else {
        run = await Api.instance.post('keywords/upload', {'site_id': widget.siteId, 'text': _paste.text, 'country': _country, 'language': _language});
      }
      if (mounted) Navigator.pop(context, (run as Map).cast<String, dynamic>());
    } on ApiError catch (e) {
      setState(() {
        if (RegExp('country|language', caseSensitive: false).hasMatch(e.message)) {
          _marketError = tr(e.message);
        } else if (hasFile) {
          _fileError = tr(e.message);
        } else {
          _textError = tr(e.message);
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickCountry() async {
    final c = await openSheet<String>(
      context,
      title: tr('Country'),
      tall: true,
      builder: (ctx) => _CodePicker(
        items: [('', tr('Any country')), for (final code in countryCodes) (code, code)],
        current: _country,
        leading: (code) => code.isEmpty ? const Icon(LucideIcons.globe, size: 18) : Flag(code, size: 18),
      ),
    );
    if (c != null) setState(() => _country = c);
  }

  Future<void> _pickLanguage() async {
    final entries = languageNames.entries.map((e) => (e.key, tr(e.value))).toList()..sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
    final l = await openSheet<String>(
      context,
      title: tr('Language'),
      tall: true,
      builder: (ctx) => _CodePicker(items: [('', tr('Any language')), ...entries], current: _language),
    );
    if (l != null) setState(() => _language = l);
  }

  Widget _error(String? text) {
    if (text == null) return const SizedBox.shrink();
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.circleAlert, size: 15, color: c.down),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: TextStyle(color: c.down, fontSize: 13)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = _decoded;
    final pasted = readKeywords(_paste.text);
    final fromFile = d == null ? null : readKeywords(d.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${tr('For')} ${widget.host}', style: TextStyle(color: c.text2, fontSize: 13)),
        const SizedBox(height: 12),
        if (d == null) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
            onPressed: _busy ? null : _pick,
            icon: const Icon(LucideIcons.upload, size: 18),
            label: Text(tr('Choose a file')),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('.csv or .txt, any encoding, 10 MB max.'), style: TextStyle(color: c.muted, fontSize: 12.5)),
          ),
          _error(_fileError),
          const SizedBox(height: 16),
          TextField(
            controller: _paste,
            minLines: 5,
            maxLines: 10,
            keyboardType: TextInputType.multiline,
            decoration: InputDecoration(labelText: tr('Or paste your keywords, one per line'), alignLabelWithHint: true),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${many(pasted.keywords.length, '{n} keyword', '{n} keywords')}${pasted.repeated > 0 ? ' · ${many(pasted.repeated, '{n} repeat counted once', '{n} repeats counted once')}' : ''}',
              style: TextStyle(color: c.text2, fontSize: 12.5),
            ),
          ),
          _error(_textError),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.sunk,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(LucideIcons.fileText, size: 18, color: c.text2),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _fileName ?? '',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    TextButton(onPressed: _busy ? null : _forget, child: Text(tr('Remove file'))),
                  ],
                ),
                Text(
                  '${many(fromFile!.keywords.length, '{n} keyword found', '{n} keywords found')}${fromFile.repeated > 0 ? ' · ${many(fromFile.repeated, '{n} repeat counted once', '{n} repeats counted once')}' : ''}',
                  style: TextStyle(color: c.text2, fontSize: 12.5),
                ),
                if (fromFile.keywords.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final k in fromFile.keywords.take(3))
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
                            child: Text(k, style: const TextStyle(fontSize: 12.5)),
                          ),
                        if (fromFile.keywords.length > 3) Text(tr('and more'), style: TextStyle(color: c.muted, fontSize: 12.5)),
                      ],
                    ),
                  ),
                if (!d.unicode)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(tr('Not Unicode: read as Western European. If the words above look wrong, paste them instead.'), style: TextStyle(color: c.warn, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          _error(_fileError),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _ChoiceField(
                label: tr('Country'),
                value: _country.isEmpty ? tr('Any country') : _country,
                leading: _country.isEmpty ? null : Flag(_country, size: 16),
                onTap: _busy ? null : _pickCountry,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _ChoiceField(label: tr('Language'), value: _language.isEmpty ? tr('Any language') : tr(languageNames[_language] ?? _language), onTap: _busy ? null : _pickLanguage),
            ),
          ],
        ),
        _error(_marketError),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(LucideIcons.info, size: 15, color: c.text2),
            const SizedBox(width: 6),
            Expanded(
              child: Text(tr('Free tools only, never paid credits. If free checks run out, it pauses and resumes when they refill.'), style: TextStyle(color: c.text2, fontSize: 12.5)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.onInk)) : Text(tr('Save and check')),
        ),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'))),
      ],
    );
  }
}

/// A field that opens a choice sheet (country, language).
class _ChoiceField extends StatelessWidget {
  const _ChoiceField({required this.label, required this.value, this.leading, this.onTap});
  final String label, value;
  final Widget? leading;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: true,
      label: '$label: $value',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: Icon(LucideIcons.chevronDown, size: 18, color: c.muted),
          ),
          child: Row(
            children: [
              if (leading != null) Padding(padding: const EdgeInsets.only(right: 6), child: leading!),
              Expanded(child: Text(value, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A searchable list of codes (countries, languages) for a sheet; pops the chosen code.
class _CodePicker extends StatefulWidget {
  const _CodePicker({required this.items, required this.current, this.leading});
  final List<(String, String)> items;
  final String current;
  final Widget Function(String code)? leading;
  @override
  State<_CodePicker> createState() => _CodePickerState();
}

class _CodePickerState extends State<_CodePicker> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final q = _q.trim().toLowerCase();
    final shown = widget.items.where((it) => q.isEmpty || it.$1.toLowerCase().contains(q) || it.$2.toLowerCase().contains(q)).toList();
    return Column(
      children: [
        TextField(
          onChanged: (v) => setState(() => _q = v),
          decoration: InputDecoration(
            hintText: tr('Search'),
            prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
          ),
        ),
        const SizedBox(height: 6),
        for (final it in shown)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: widget.leading?.call(it.$1),
            title: Text(it.$2, style: TextStyle(fontWeight: it.$1 == widget.current ? FontWeight.w700 : FontWeight.w500)),
            trailing: it.$1 == widget.current ? Icon(LucideIcons.check, color: c.blue) : null,
            onTap: () => Navigator.pop(context, it.$1),
          ),
      ],
    );
  }
}
