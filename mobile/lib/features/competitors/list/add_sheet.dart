import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import 'competitors_screen.dart' show collectiveReq;
import 'list_data.dart';

/// Add competitors (comp-list.js openAdd/submitAdd): paste one or many addresses → POST competitors/many
/// {site_id, addresses}; what was added gets an Undo, what was refused stays in the box with its reason.

const addAtMost = 200;

/// One per line, or commas, semicolons, tabs; a line with spaces splits only when every piece looks like an address.
/// One site counts once (splitAddresses).
List<String> splitAddresses(String text) {
  final seen = <String>{};
  final pieces = text.split(RegExp(r'[\n\r,;\t]+')).expand((line) {
    final words = line.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    return words.length > 1 && words.every((w) => RegExp(r'\.[a-z]{2,}', caseSensitive: false).hasMatch(w)) ? words : [line.trim()];
  });
  final outList = <String>[];
  for (var a in pieces) {
    a = a.trim().replaceAll(RegExp(r'''^["'<]+|["'>]+$'''), '');
    final key = a.toLowerCase().split('://').last.split('/').first.replaceFirst(RegExp(r'^www\.'), '');
    if (a.isEmpty || seen.contains(key)) continue;
    seen.add(key);
    outList.add(a);
  }
  return outList;
}

/// Reloads what a new or removed competitor changes on the Competitors screen.
Future<void> reloadCompetitorsScreen(WidgetRef ref, int? site) => reloadCompetitorsIn(ProviderScope.containerOf(ref.context, listen: false), site);

/// The same, from the app's container: still works from an Undo after the screen that asked has closed.
Future<void> reloadCompetitorsIn(ProviderContainer box, int? site) async {
  Future<void> again(Req req) async {
    box.invalidate(apiGet(req));
    try {
      await box.read(apiGet(req).future);
    } catch (_) {/* the screen shows the error itself */}
  }

  for (final d in benchDays) {
    box.invalidate(apiGet(collectiveReq('moves', site, days: d.$1)));
  }
  await Future.wait([
    for (final p in ['rivals', 'keywords', 'links']) again(collectiveReq(p, site)),
    if (site != null) again(competitorsReq(site)),
    if (site != null) again(collectiveReq('rivals', null)),
  ]);
}

Future<void> openAddCompetitors(BuildContext context, WidgetRef ref, {int? site}) async {
  final boot = ref.read(bootProvider);
  final sites = boot?.sites ?? const [];
  final screenSite = site;
  final result = await openSheet<_Added>(context, title: tr('Add competitors'), tall: true, builder: (ctx) => _AddForm(site: site, sites: [for (final s in sites) (s.id, s.host)]));
  if (result == null || !context.mounted) return;
  await reloadCompetitorsScreen(ref, screenSite);
  if (!context.mounted) return;
  final added = result.added, siteId = result.siteId;
  final messenger = ScaffoldMessenger.of(context);
  final router = GoRouter.of(context);
  final words = added.length == 1 && result.already == 0
      ? trf('{host} added.', {'host': nameOf(added.first)})
      : '${plural(added.length, '{n} competitor added.', '{n} competitors added.')}${result.already > 0 ? ' ${plural(result.already, '{n} was already there.', '{n} were already there.')}' : ''}';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, 
      content: Row(children: [
        Expanded(child: Text(words)),
        if (added.length == 1)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: C.of(context).sky),
            onPressed: () {
              messenger.hideCurrentSnackBar();
              router.push('/competitors/${added.first['id']}?site=$siteId');
            },
            child: Text(tr('Open')),
          ),
      ]),
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: tr('Undo'),
        onPressed: () async {
          try {
            for (final made in added) {
              await Api.instance.delete('competitors/${made['id']}', query: {'site_id': siteId});
            }
            messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
              content: Text(added.length == 1 ? trf('{host} removed.', {'host': nameOf(added.first)}) : plural(added.length, '{n} competitor removed.', '{n} competitors removed.')),
            ));
          } on ApiError catch (e) {
            messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
          }
          await reloadCompetitorsScreen(ref, screenSite);
        },
      ),
    ));
}

class _Added {
  _Added(this.added, this.already, this.siteId);
  final List<Map<String, Object?>> added;
  final int already;
  final int siteId;
}

class _AddForm extends StatefulWidget {
  const _AddForm({required this.site, required this.sites});
  final int? site;
  final List<(int, String)> sites;
  @override
  State<_AddForm> createState() => _AddFormState();
}

class _AddFormState extends State<_AddForm> {
  final _box = TextEditingController();
  late int? _site = widget.site ?? (widget.sites.isEmpty ? null : widget.sites.first.$1);
  bool _busy = false;
  String? _error;
  String? _head;
  List<(String address, String reason)> _left = const [];
  bool _crit = false;
  String? _alreadyNote;

  int get _count => splitAddresses(_box.text).length;

  @override
  void dispose() {
    _box.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final addresses = splitAddresses(_box.text);
    setState(() {
      _error = null;
      _head = null;
      _left = const [];
    });
    if (addresses.isEmpty) {
      setState(() => _error = tr("Enter the competitor's address."));
      return;
    }
    if (addresses.length > addAtMost) {
      setState(() => _error = trf('Add up to {max} at a time. This list has {n}.', {'max': addAtMost, 'n': addresses.length}));
      return;
    }
    final site = _site;
    if (site == null) return;
    setState(() => _busy = true);
    try {
      final answer = asMap(await Api.instance.post('competitors/many', {'site_id': site, 'addresses': addresses.join('\n')}));
      final added = answer['added'].l.map((x) => x.m).toList();
      final already = answer['already'].l.map((x) => x.m).toList();
      final refused = answer['refused'].l.map((x) => x.m).toList();
      if (added.isNotEmpty && refused.isEmpty) {
        if (mounted) Navigator.pop(context, _Added(added, already.length, site));
        return;
      }
      // What's left in the box is only what still needs fixing, each with its reason.
      final left = refused.isNotEmpty ? refused : already;
      _box.text = left.map((r) => r['address'].str ?? '').join('\n');
      setState(() {
        _crit = refused.isNotEmpty;
        _head = refused.isNotEmpty
            ? (added.isNotEmpty ? plural(added.length, "{n} added. These weren't:", "{n} added. These weren't:") : tr('None added:'))
            : tr('Already your competitors:');
        _left = [for (final r in left) (r['address'].str ?? '', tr(r['reason'].str ?? ''))];
        _alreadyNote = refused.isNotEmpty && already.isNotEmpty ? plural(already.length, '{n} was already there.', '{n} were already there.') : null;
      });
      if (added.isNotEmpty && mounted) {
        // Some went in: the screen still learns about them, with Undo, once the sheet closes.
        _pendingAdded = _Added(added, already.length, site);
      }
    } on ApiError catch (e) {
      setState(() => _error = tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  _Added? _pendingAdded;

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final n = _count;
    final siteHost = widget.sites.where((s) => s.$1 == _site).firstOrNull?.$2 ?? '';
    return PopScope(
      canPop: _pendingAdded == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _pendingAdded != null) Navigator.pop(context, _pendingAdded);
      },
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (widget.site == null && widget.sites.length > 1) ...[
          DropdownButtonFormField<int>(
            initialValue: _site,
            decoration: InputDecoration(labelText: tr('Competitor of which site?')),
            items: [for (final s in widget.sites) DropdownMenuItem(value: s.$1, child: Text(s.$2))],
            onChanged: (v) => setState(() => _site = v),
          ),
          const SizedBox(height: 12),
        ] else
          Padding(padding: const EdgeInsets.only(bottom: 10), child: Text('${tr('For')} $siteHost', style: TextStyle(color: c.text2, fontSize: 13))),
        TextField(
          controller: _box,
          autofocus: true,
          minLines: 5,
          maxLines: 9,
          keyboardType: TextInputType.multiline,
          autocorrect: false,
          enableSuggestions: false,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: tr('Website addresses'),
            hintText: 'https://rival-one.example\nrival-two.example',
            alignLabelWithHint: true,
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 6),
        Text('${trf('One per line, or a spreadsheet column. Up to {n}.', {'n': addAtMost})}${n > 1 ? '  ${plural(n, '{n} website', '{n} websites')}' : ''}', style: TextStyle(fontSize: 12.5, color: c.text2)),
        if (_head != null)
          Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: _crit ? c.downPale : c.sunk, borderRadius: BorderRadius.circular(12)),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(_crit ? LucideIcons.octagonAlert : LucideIcons.info, size: 17, color: _crit ? c.down : c.text2),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(_head!, style: TextStyle(fontWeight: FontWeight.w600, color: c.text)),
                    for (final l in _left)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          l.$2.toLowerCase().contains(l.$1.toLowerCase().split('://').last.split('/').first.replaceFirst(RegExp(r'^www\.'), '')) ? l.$2 : '${l.$1} ${l.$2}',
                          style: TextStyle(fontSize: 13, color: c.text2),
                        ),
                      ),
                    if (_alreadyNote != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_alreadyNote!, style: TextStyle(fontSize: 12.5, color: c.text2))),
                  ]),
                ),
              ]),
            ),
          ),
        const SizedBox(height: 10),
        TapTip(
          message: tr("The app reads public pages slowly and follows each site's rules for automated visitors. If a site says no, it says so here and doesn't try to get past it."),
          child: Row(children: [
            Icon(LucideIcons.shieldCheck, size: 15, color: c.muted),
            const SizedBox(width: 6),
            Expanded(child: Text(tr("Respects each site's rules for bots."), style: TextStyle(fontSize: 12.5, color: c.text2))),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _busy || _site == null ? null : _submit,
          child: Text(n > 1 ? plural(n, 'Add {n} competitor', 'Add {n} competitors') : tr('Add')),
        ),
        if (_pendingAdded != null) TextButton(onPressed: () => Navigator.pop(context, _pendingAdded), child: Text(doneWord())),
      ]),
    );
  }
}
