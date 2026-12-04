import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'e_pairs_common.dart';

/// "Compare with my page" for one of their pages.
/// A pair already on that page of theirs opens at once. Otherwise it asks which page of mine (pickMyPage) and saves the
/// pair as the web's Questions → Change does (POST page-pairs/pick: rankings won't replace it), then opens the comparison
/// at `/competitors/<id>/pairs/<pair>?site=`.
Future<void> compareWithMyPage(BuildContext context, WidgetRef ref, CompRef comp, {required String theirUrl, String? myUrl}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  void say(String words) => messenger?.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(words)));
  try {
    final Object? answer = await Api.instance.get('page-pairs', query: {'site_id': comp.siteId, 'competitor_id': comp.id});
    final key = shortUrl(theirUrl).toLowerCase();
    final found = [
      for (final p in answer.o['pairs'].l)
        if (shortUrl(p.o['their_url'].str).toLowerCase() == key && (myUrl == null || shortUrl(p.o['my_url'].str).toLowerCase() == shortUrl(myUrl).toLowerCase())) p.o,
    ];
    if (found.isNotEmpty) {
      if (context.mounted) context.push('/competitors/${comp.id}/pairs/${found.first['id']}?site=${comp.siteId}');
      return;
    }
  } on ApiError catch (e) {
    say(e.message);
    return;
  }
  if (!context.mounted) return;
  final mine = await pickMyPage(context, siteId: comp.siteId, current: myUrl, title: tr('Your page to compare'));
  if (mine == null || !context.mounted) return;
  try {
    final Object? made = await Api.instance.post('page-pairs/pick', {'site_id': comp.siteId, 'competitor_id': comp.id, 'my_url': mine, 'their_url': theirUrl});
    ref.invalidate(apiGet(pairsReq(comp)));
    ref.invalidate(apiGet(insightsReq(comp)));
    say(tr("Saved. Rankings won't replace it."));
    final id = made.o['id'].integer;
    if (id != null && context.mounted) context.push('/competitors/${comp.id}/pairs/$id?site=${comp.siteId}');
  } on ApiError catch (e) {
    say(tr(e.message));
  }
}

/// A sheet listing a site's pages (`GET sites/<id>/pages`: read by the crawler or seen in search results), with a box that
/// searches them by title or address and also takes any typed address. Returns the chosen address, or null.
/// Works for a competitor too: its id is its site id.
Future<String?> pickMyPage(BuildContext context, {required int siteId, String? current, String? title}) {
  return openSheet<String>(context, title: title ?? tr('Your page'), tall: true, builder: (ctx) => _PagePicker(siteId: siteId, current: current));
}

class _PagePicker extends StatefulWidget {
  const _PagePicker({required this.siteId, this.current});
  final int siteId;
  final String? current;
  @override
  State<_PagePicker> createState() => _PagePickerState();
}

class _PagePickerState extends State<_PagePicker> {
  late final _box = TextEditingController(text: widget.current ?? '');
  late final Future<List<J>> _pages = _load();
  String _q = '';

  Future<List<J>> _load() async {
    try {
      final Object? a = await Api.instance.get('sites/${widget.siteId}/pages');
      return [for (final p in a.o['pages'].l) p.o];
    } on ApiError {
      return const []; // typing an address still works
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        controller: _box,
        autofocus: widget.current == null,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.done,
        onChanged: (v) => setState(() => _q = v.trim()),
        onSubmitted: (v) {
          if (v.trim().isNotEmpty) Navigator.pop(context, v.trim());
        },
        decoration: InputDecoration(
          hintText: tr('Search, or type an address'),
          prefixIcon: Icon(LucideIcons.search, size: 18, color: c.muted),
          prefixIconConstraints: const BoxConstraints(minWidth: 40),
        ),
      ),
      const SizedBox(height: 8),
      if (_box.text.trim().isNotEmpty)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(LucideIcons.cornerDownLeft, color: c.blue),
          title: Text(tr('Use this address'), style: TextStyle(color: c.blueText, fontWeight: FontWeight.w600)),
          subtitle: Text(_box.text.trim(), maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.pop(context, _box.text.trim()),
        ),
      FutureBuilder<List<J>>(
        future: _pages,
        builder: (context, snap) {
          if (!snap.hasData) return const Padding(padding: EdgeInsets.all(20), child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))));
          final q = _q.toLowerCase();
          final rows = snap.data!.where((p) => q.isEmpty || '${p['url']} ${p['title']}'.toLowerCase().contains(q)).take(200).toList();
          if (snap.data!.isEmpty) {
            return Padding(padding: const EdgeInsets.all(12), child: Text(tr('No pages known yet: type the address.'), style: TextStyle(color: c.muted)));
          }
          if (rows.isEmpty) return Padding(padding: const EdgeInsets.all(12), child: Text(tr('No page matches.'), style: TextStyle(color: c.muted)));
          return Column(children: [
            for (final p in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text((p['title'].str ?? '').isEmpty ? pathOf(p['url'].str) : p['title'].str!, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(pathOf(p['url'].str), maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: c.text2, fontSize: 12.5)),
                trailing: p['url'] == widget.current ? Icon(LucideIcons.check, color: c.blue) : null,
                onTap: () => Navigator.pop(context, p['url'].str),
              ),
          ]);
        },
      ),
    ]);
  }
}

/// Shows a toast through [messenger] even after the screen that asked has closed.
void toastVia(ScaffoldMessengerState? messenger, String words, {String? action, VoidCallback? onAction}) {
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(words), action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {})));
}

/// Unused here, kept so callers can show the same empty state.
Widget noPairsYet(VoidCallback? onAdd) => Empty(tr('No pairs yet'), detail: tr('Add one by hand.'), action: onAdd == null ? null : tr('Add a pair'), onAction: onAdd);
