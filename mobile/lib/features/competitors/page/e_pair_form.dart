import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'compare.dart';
import 'e_pairs_common.dart';

/// What the Add / Change pair sheet did.
class PairFormResult {
  const PairFormResult(this.action, {this.detail, this.id, this.wasAutomatic = false});
  final String action; // saved | added | hidden | automatic | removed
  final J? detail;
  final int? id;
  final bool wasAutomatic;
}

/// Add a pair (pair == null) or Change pair: my page and theirs, each picked from the pages known on that site or typed.
/// The web's openAdd / openChange / savePanel / hidePair / backToAutomatic (comp-pairs.js). Errors sit by the field.
Future<PairFormResult?> openPairForm(BuildContext context, {required CompRef comp, required String competitorHost, J? pair}) {
  return openSheet<PairFormResult>(
    context,
    title: tr(pair == null ? 'Add a pair' : 'Change pair'),
    tall: true,
    builder: (ctx) => _PairForm(comp: comp, host: competitorHost, pair: pair),
  );
}

class _PairForm extends ConsumerStatefulWidget {
  const _PairForm({required this.comp, required this.host, this.pair});
  final CompRef comp;
  final String host;
  final J? pair;
  @override
  ConsumerState<_PairForm> createState() => _PairFormState();
}

class _PairFormState extends ConsumerState<_PairForm> {
  late String? _my = widget.pair?['my_url'].str;
  late String? _their = widget.pair?['their_url'].str;
  String? _myError, _theirError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.pair == null) _startOnFirstPages();
  }

  /// A picker with known pages starts on the first of them, so the form opens ready to save (as the web does).
  Future<void> _startOnFirstPages() async {
    Future<String?> first(int id) async {
      try {
        final Object? a = await Api.instance.get('sites/$id/pages');
        final l = a.o['pages'].l;
        return l.isEmpty ? null : l.first.o['url'].str;
      } on ApiError {
        return null;
      }
    }

    final both = await Future.wait([first(widget.comp.siteId), first(widget.comp.id)]);
    if (!mounted) return;
    setState(() {
      _my ??= both[0];
      _their ??= both[1];
    });
  }

  String? get _myHost => ref.read(bootProvider)?.sites.where((s) => s.id == widget.comp.siteId).map((s) => s.host).firstOrNull;

  Future<void> _save() async {
    setState(() {
      _myError = null;
      _theirError = null;
    });
    if ((_my ?? '').isEmpty) return setState(() => _myError = tr('Type an address.'));
    if ((_their ?? '').isEmpty) return setState(() => _theirError = tr('Type an address.'));
    setState(() => _busy = true);
    final id = widget.pair?['id'].integer;
    try {
      final Object? answer = id != null
          ? await Api.instance.patch('page-pairs/$id', {'my_url': _my, 'their_url': _their})
          : await Api.instance.post('page-pairs', {'site_id': widget.comp.siteId, 'competitor_id': widget.comp.id, 'my_url': _my, 'their_url': _their});
      if (mounted) Navigator.pop(context, PairFormResult(id != null ? 'saved' : 'added', detail: answer.o, id: answer.o['id'].integer));
    } on ApiError catch (e) {
      // The server's sentence goes by the field it's about: it names the host when a page is on the wrong site.
      final host = RegExp(r"isn't on (.+)\.$").firstMatch(e.message)?.group(1);
      final onMine = host == null || host == _myHost;
      final words = _serverWords(e.message);
      setState(() {
        _busy = false;
        if (onMine) {
          _myError = words;
        } else {
          _theirError = words;
        }
      });
    }
  }

  String _serverWords(String message) {
    final m = RegExp(r"^That page isn't on (.+)\.$").firstMatch(message);
    if (m != null && Words.lang == 'fr') return "Cette page n'est pas sur ${m.group(1)}.";
    return tr(message);
  }

  Future<void> _hide() async {
    final id = widget.pair!['id'].integer!;
    setState(() => _busy = true);
    try {
      await Api.instance.patch('page-pairs/$id', {'hidden': true});
      if (mounted) Navigator.pop(context, PairFormResult('hidden', id: id, wasAutomatic: widget.pair!['source'] == 'auto'));
    } on ApiError catch (e) {
      setState(() => _busy = false);
      if (mounted) toast(context, tr(e.message));
    }
  }

  Future<void> _automatic() async {
    final id = widget.pair!['id'].integer!;
    setState(() => _busy = true);
    try {
      final Object? a = await Api.instance.post('page-pairs/$id/automatic');
      if (!mounted) return;
      Navigator.pop(context, a.o['removed'].yes ? PairFormResult('removed', id: id) : PairFormResult('automatic', detail: a.o, id: id));
    } on ApiError catch (e) {
      setState(() => _busy = false);
      if (mounted) toast(context, tr(e.message));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final pair = widget.pair;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (pair == null)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(tr('Your page and theirs.'), style: TextStyle(color: c.text2)))
      else
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(widget.host, style: TextStyle(color: c.text2))),
      _Pick(
        you: true,
        label: tr('My page'),
        value: _my,
        error: _myError,
        onTap: () async {
          final v = await pickMyPage(context, siteId: widget.comp.siteId, current: _my, title: tr('My page'));
          if (v == null) return;
          setState(() {
            _my = v;
            _myError = null;
          });
        },
      ),
      const SizedBox(height: 10),
      _Pick(
        you: false,
        label: tr('Their page'),
        value: _their,
        error: _theirError,
        onTap: () async {
          final v = await pickMyPage(context, siteId: widget.comp.id, current: _their, title: tr('Their page'));
          if (v == null) return;
          setState(() {
            _their = v;
            _theirError = null;
          });
        },
      ),
      const SizedBox(height: 12),
      QuietNote(tr(pair == null ? "Rankings won't replace a pair you add." : "Once saved, rankings won't replace it."), margin: EdgeInsets.zero),
      const SizedBox(height: 14),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr(pair == null ? 'Add' : 'Save'))),
      if (pair?['source'] == 'manual')
        TextButton.icon(onPressed: _busy ? null : _automatic, icon: const Icon(LucideIcons.refreshCw, size: 16), label: Text(tr('Back to automatic'))),
      if (pair != null) TextButton.icon(onPressed: _busy ? null : _hide, icon: const Icon(LucideIcons.eyeOff, size: 16), label: Text(tr('Hide pair'))),
    ]);
  }
}

/// One picker field: tap opens the page list; shows the chosen page's path and the field's error under it.
class _Pick extends StatelessWidget {
  const _Pick({required this.you, required this.label, required this.value, required this.error, required this.onTap});
  final bool you;
  final String label;
  final String? value, error;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.only(bottom: 6), child: Who(label, you: you)),
      Semantics(
        button: true,
        label: '$label: ${value == null ? tr('Pick a page') : shortUrl(value)}',
        excludeSemantics: true,
        child: Material(
          color: c.card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: error != null ? c.down : c.line2)),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Text(value == null ? tr('Pick a page') : shortUrl(value), maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: value == null ? c.muted : c.text, fontSize: 14)),
                ),
                Icon(LucideIcons.chevronDown, size: 18, color: c.muted),
              ]),
            ),
          ),
        ),
      ),
      if (error != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(LucideIcons.octagonAlert, size: 15, color: c.down),
            const SizedBox(width: 6),
            Expanded(child: Semantics(liveRegion: true, child: Text(error!, style: TextStyle(color: c.down, fontSize: 13)))),
          ]),
        ),
    ]);
  }
}

/// After a pair was hidden: says so with Undo, which brings it back as it was (automatic again, or shown again).
void hiddenToast(ScaffoldMessengerState? messenger, ProviderContainer box, CompRef comp, int id, bool wasAutomatic) {
  toastVia(messenger, tr('Pair hidden'), action: tr('Undo'), onAction: () async {
    try {
      if (wasAutomatic) {
        await Api.instance.post('page-pairs/$id/automatic');
      } else {
        await Api.instance.patch('page-pairs/$id', {'hidden': false});
      }
      box.invalidate(apiGet(pairsReq(comp)));
    } on ApiError catch (e) {
      toastVia(messenger, tr(e.message));
    }
  });
}
