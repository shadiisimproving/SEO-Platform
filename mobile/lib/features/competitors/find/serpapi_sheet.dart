import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import 'find_words.dart';

/// The SerpApi key, as the web's connection panel does it for the one search tool Find competitors uses
/// (comp-list.js openSettings/sendKeyToServer → GET/PUT/DELETE connections/SerpApi). Admins only: the server refuses others.
/// Returns true when the key changed (saved or removed), so waiting lists can be looked at again.
Future<bool> openSerpApiSheet(BuildContext context) async {
  final changed = await openSheet<bool>(context, title: 'SerpApi', builder: (_) => const _SerpApiForm());
  return changed == true;
}

/// The state line for a card: "Connected · •••• 1a2b" or "Not connected".
Future<Map<String, dynamic>> serpApiState() async => ((await Api.instance.get('connections/SerpApi')) as Map).cast<String, dynamic>();

class _SerpApiForm extends StatefulWidget {
  const _SerpApiForm();
  @override
  State<_SerpApiForm> createState() => _SerpApiFormState();
}

class _SerpApiFormState extends State<_SerpApiForm> {
  final _key = TextEditingController();
  Map<String, dynamic>? _state;
  Object? _loadError;
  bool _show = false, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await serpApiState();
      if (mounted) setState(() => _state = s);
    } catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<void> _save() async {
    final key = _key.text.trim();
    if (key.isEmpty) {
      setState(() => _error = tr('Paste the key'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.put('connections/SerpApi', {'key': key});
      if (mounted) {
        toast(context, tr('Saved'));
        Navigator.pop(context, true);
      }
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disconnect() async {
    final ok = await confirmAction(context, title: '${tr('Disconnect')} SerpApi?', confirm: tr('Disconnect'), danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await Api.instance.delete('connections/SerpApi');
      if (mounted) {
        toast(context, tr('Disconnected'));
        Navigator.pop(context, true);
      }
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    if (_loadError != null) {
      return Failed(
        _loadError!,
        onRetry: () {
          setState(() => _loadError = null);
          _load();
        },
      );
    }
    final s = _state;
    if (s == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    }
    final on = J(s['connected']).yes;
    final last4 = J(s['last4']).str ?? '';
    final lastError = J(s['last_error']).str;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const BrandLogo('serpapi', size: 26),
            const SizedBox(width: 10),
            Icon(on ? LucideIcons.circleCheck : LucideIcons.circleDashed, size: 16, color: on ? c.up : c.muted),
            const SizedBox(width: 5),
            Text(
              tr(on ? 'Connected' : 'Not connected'),
              style: TextStyle(fontWeight: FontWeight.w600, color: on ? c.up : c.text2),
            ),
            if (on && last4.isNotEmpty)
              Text(
                '  •••• $last4',
                style: TextStyle(color: c.text2, fontFeatures: const [FontFeature.tabularFigures()]),
              ),
          ],
        ),
        if (lastError != null && lastError.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(LucideIcons.triangleAlert, size: 15, color: c.warn),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(tr(lastError), style: TextStyle(color: c.warn, fontSize: 13)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 14),
        TextField(
          controller: _key,
          obscureText: !_show,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: tr('API key'),
            hintText: on && last4.isNotEmpty ? '•••• •••• $last4' : tr('Paste the key'),
            suffixIcon: IconButton(tooltip: tr(_show ? 'Hide' : 'Show key'), icon: Icon(_show ? LucideIcons.eyeOff : LucideIcons.eye, size: 18), onPressed: () => setState(() => _show = !_show)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(tr('Stored encrypted; only the last 4 characters show.'), style: TextStyle(color: c.muted, fontSize: 12.5)),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: c.down)),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Save'))),
        if (on)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.down),
            onPressed: _busy ? null : _disconnect,
            child: Text(tr('Disconnect')),
          ),
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text(tr('Cancel'))),
      ],
    );
  }
}
