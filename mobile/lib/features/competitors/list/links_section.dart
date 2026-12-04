import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/files.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/lists.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'list_data.dart';

/// Shared links (comp-summary.js linksHtml): domains linking to two or more competitors, most competitors first. Good ones
/// can be added to In consideration for a site (POST link-gaps/add); spam is flagged, never removed, and sits in its own chip.
class LinksSection extends StatefulWidget {
  const LinksSection({super.key, required this.value, required this.allOff, required this.canEdit, required this.onRetry, required this.onChanged});
  final AsyncValue<dynamic> value;
  final bool allOff, canEdit;
  final VoidCallback onRetry;
  final Future<void> Function() onChanged;
  @override
  State<LinksSection> createState() => _LinksSectionState();
}

const _lnSorts = [SortOption('count', 'How many'), SortOption('authority', 'Authority'), SortOption('domain', 'Domain', descending: false)];

class _LinksSectionState extends State<LinksSection> {
  String _q = '';
  String _which = 'good'; // good | flagged
  bool _old = false;
  SortState _sort = const SortState('count', true);

  List<Map<String, Object?>> _sorted(List<Map<String, Object?>> rows) {
    final up = _sort.descending ? -1 : 1;
    return [...rows]..sort((a, b) {
        switch (_sort.id) {
          case 'domain':
            return compNameOf(a).compareTo(compNameOf(b)) * up;
          case 'authority':
            final x = a['authority'].number, y = b['authority'].number;
            if (x == null || y == null) return (x == null ? 1 : 0) - (y == null ? 1 : 0);
            final s = (a['scale_rank'].integer ?? 0).compareTo(b['scale_rank'].integer ?? 0); // the leading tool's scale first
            return s != 0 ? s : x.compareTo(y) * up;
          default:
            return (a['rival_count'].integer ?? 0).compareTo(b['rival_count'].integer ?? 0) * up;
        }
      });
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final v = widget.value;
    final d = v.value == null ? null : asMap(v.value);
    if (d == null) {
      if (v.hasError) return Failed(v.error!, onRetry: widget.onRetry);
      return const Loading(blocks: 3);
    }
    final f = d['funnel'].m;
    void openGaps() => context.go('/more/links?tab=gaps');
    final gapsButton = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
        onPressed: openGaps,
        icon: const Icon(LucideIcons.link2Off, size: 16),
        label: Text(tr('Open Link gaps')),
      ),
    );
    if ((f['found'].integer ?? 0) == 0) {
      return Column(children: [
        Empty(widget.allOff ? tr('All paused') : tr('No link data yet'), detail: tr("Upload a competitor's link file in Link gaps."), icon: LucideIcons.link2),
        gapsButton,
      ]);
    }
    final q = _q.toLowerCase();
    bool find(Map<String, Object?> g) => q.isEmpty || '${g['domain']} ${g['display'] ?? ''} ${g['title'] ?? ''}'.toLowerCase().contains(q);
    final gaps = d['gaps'].l.map((x) => x.m).toList();
    final flagged = d['flagged'].l.map((x) => x.m).toList();
    final old = d['old'].l.map((x) => x.m).toList();
    final good = _sorted([...gaps, if (_old) ...old].where(find).toList());
    final spam = _sorted(flagged.where(find).toList());
    final rows = _which == 'flagged' ? spam : good;
    final facts = [
      trf('{with} of {total} competitors have link data', {'with': Fmt.n(d['rivals_with_data'].number), 'total': Fmt.n(d['rivals_total'].number)}),
      if ((f['old'].integer ?? 0) > 0) '${Fmt.n(f['old'].number)} ${tr(_old ? 'Old links, included' : 'Old links, left out').toLowerCase()}',
      if ((f['checking'].integer ?? 0) > 0) plural(f['checking'].integer!, '{n} domain still being checked', '{n} domains still being checked'),
    ].join(' · ');
    String? capped(int sent, int total) => total > sent ? trf('{sent} of {total}, most competitors first', {'sent': Fmt.n(sent), 'total': Fmt.n(total)}) : null;
    final cap = _which == 'flagged' ? capped(flagged.length, f['flagged'].integer ?? 0) : capped(gaps.length + (_old ? old.length : 0), (f['good'].integer ?? 0) + (_old ? f['old'].integer ?? 0 : 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        child: Text('${tr('Most competitors first.')} $facts.', style: TextStyle(fontSize: 12.5, color: c.text2)),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: Row(children: [
          Expanded(child: SearchField(hint: tr('Search domains'), onChanged: (s) => setState(() => _q = s.trim()))),
          const SizedBox(width: 8),
          SortButton(
            options: _lnSorts,
            value: _sort,
            onChanged: (s) => setState(() => _sort = s),
            extra: (f['old'].integer ?? 0) > 0
                ? (ctx, setSheet) => SwitchListTile(
                      title: Text(tr('Include old links')),
                      subtitle: Text(tr('Domains whose links were last seen more than 6 months before their file. Probably gone.')),
                      value: _old,
                      onChanged: (on) {
                        setState(() => _old = on);
                        setSheet(() {});
                      },
                    )
                : null,
          ),
        ]),
      ),
      ChipRow(
        selected: _which,
        onSelect: (id) => setState(() => _which = id),
        items: [
          ChipItem('good', tr('Good ones'), count: good.length),
          if (flagged.isNotEmpty) ChipItem('flagged', tr('Flagged as spam'), count: spam.length, leading: Icon(LucideIcons.ban, size: 15, color: c.down)),
        ],
      ),
      if (rows.isEmpty)
        q.isNotEmpty
            ? Empty(trf('No domain matches “{text}”.', {'text': _q}), icon: LucideIcons.searchX)
            : Empty(tr('No good domains yet'), detail: tr('No domain has passed the spam check yet.'), icon: LucideIcons.link2)
      else
        GrowingList<Map<String, Object?>>(items: rows, row: (ctx, g, _) => _LinkRow(g, canEdit: widget.canEdit, onChanged: widget.onChanged)),
      if (cap != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(cap, style: TextStyle(fontSize: 12.5, color: c.text2))),
      gapsButton,
    ]);
  }
}

String compNameOf(Map<String, Object?> g) => g['display'].str ?? g['domain'].str ?? '';

/// One site's state for a domain (siteState): In consideration, Add (good), Spam with its reason, or Being checked.
(String words, String tone) siteStateOf(Map<String, Object?> s) {
  if (s['in_consideration'].yes) return (tr('In consideration'), 'you');
  if (s['quality'] == 'good') return (tr('Good'), 'good');
  if (s['quality'] == 'spam') {
    final why = tr(s['reason_words'].str ?? 'Flagged as spam');
    return ('${tr('Spam')}: ${s['flagged_by'] == 'system' ? '${tr('Flagged by the system')}: $why' : why}', 'spam');
  }
  return (tr('Being checked'), '');
}

String authorityWords(Map<String, Object?> g) {
  final a = g['authority'].number;
  if (a == null) return '—';
  final label = g['authority_label'].str ?? '';
  return '${Fmt.n(a)}${label.isEmpty ? '' : ' · $label'}';
}

class _LinkRow extends StatelessWidget {
  const _LinkRow(this.g, {required this.canEdit, required this.onChanged});
  final Map<String, Object?> g;
  final bool canEdit;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = g['sites'].l.map((x) => x.m).toList();
    return RowTile(
      leading: DomainLogo(g['domain'].str ?? '', size: 22, them: true),
      title: Text(compNameOf(g)),
      sub: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (g['title'].str != null && g['title'].str!.isNotEmpty) Text(g['title'].str!, maxLines: 1, overflow: TextOverflow.ellipsis),
        Text('${tr('Authority')}: ${authorityWords(g)}'),
      ]),
      trailing: Semantics(
        label: '${tr('How many')}: ${Fmt.n(g['rival_count'].number)}',
        excludeSemantics: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          BigNumber(Fmt.n(g['rival_count'].number)),
          Text(tr('competitors'), style: TextStyle(fontSize: 12, color: c.muted)),
        ]),
      ),
      below: Wrap(spacing: 6, runSpacing: 6, children: [
        if (g['is_competitor'].yes) KindBadgeLite(tr('Competitor')),
        for (final s in sites)
          () {
            final st = siteStateOf(s);
            final col = switch (st.$2) { 'good' => c.up, 'spam' => c.down, 'you' => c.blueText, _ => c.text2 };
            return Text('${sites.length > 1 ? '${s['host']}: ' : ''}${st.$1}${s['lost_link'].yes ? ' · ${tr('Lost link')}' : ''}', style: TextStyle(fontSize: 12.5, color: col, fontWeight: FontWeight.w600));
          }(),
      ]),
      onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LinkDetail(g, canEdit: canEdit, onChanged: onChanged))),
    );
  }
}

class KindBadgeLite extends StatelessWidget {
  const KindBadgeLite(this.label, {super.key});
  final String label;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: c.themPale, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.themText)),
    );
  }
}

/// One shared domain: which competitors it links to, its authority and sources, and per site of mine its state with Add.
class LinkDetail extends ConsumerStatefulWidget {
  const LinkDetail(this.g, {super.key, required this.canEdit, required this.onChanged});
  final Map<String, Object?> g;
  final bool canEdit;
  final Future<void> Function() onChanged;
  @override
  ConsumerState<LinkDetail> createState() => _LinkDetailState();
}

class _LinkDetailState extends ConsumerState<LinkDetail> {
  final _added = <int>{};
  int? _busy;

  Future<void> _add(Map<String, Object?> s) async {
    final siteId = s['id'].integer!;
    final domain = widget.g['domain'].str!;
    setState(() => _busy = siteId);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final answer = asMap(await Api.instance.post('link-gaps/add', {'site_id': siteId, 'domains': [domain]}));
      final added = answer['added'].l.map((x) => '$x').toSet();
      final skipped = answer['skipped'].l;
      setState(() => _added.add(siteId));
      await widget.onChanged();
      final n = added.length;
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
          content: Text('${Fmt.n(n)} ${tr(n == 1 ? 'domain added to In consideration' : 'domains added to In consideration')}${skipped.isNotEmpty ? '. ${Fmt.n(skipped.length)} ${tr('skipped')}' : ''}'),
          action: n == 0
              ? null
              : SnackBarAction(
                  label: tr('Undo'),
                  onPressed: () async {
                    try {
                      final list = asMap(await Api.instance.get('prospects', query: {'site_id': siteId}))['prospects'].l.map((x) => x.m);
                      for (final p in list.where((p) => added.contains(p['domain'].str))) {
                        await Api.instance.delete('prospects/${p['id']}');
                      }
                      if (mounted) setState(() => _added.remove(siteId));
                      await widget.onChanged();
                    } on ApiError catch (e) {
                      messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
                    }
                  },
                ),
        ));
    } on ApiError catch (e) {
      if (mounted) toast(context, tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final g = widget.g;
    final sites = g['sites'].l.map((x) => x.m).toList();
    final rivals = g['rivals'].l.map((x) => x.m).toList();
    final domain = g['domain'].str ?? '';
    return DetailPage(
      title: compNameOf(g),
      sub: g['title'].str == null ? null : Text(g['title'].str!),
      bottom: Row(children: [
        if (g['sample_url'].str != null) ...[
          Expanded(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
              onPressed: () => openLink(g['sample_url'].str!),
              icon: const Icon(LucideIcons.externalLink, size: 16),
              label: Text(tr('Open')),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
            icon: const Icon(LucideIcons.link2Off, size: 16),
            label: Text(tr('Open Link gaps')),
            onPressed: () => context.go('/more/links?tab=gaps'),
          ),
        ),
      ]),
      children: [
        NumGrid([
          NumCard(label: tr('How many'), value: Fmt.n(g['rival_count'].number), under: Text(tr('competitors'))),
          NumCard(label: tr('Authority'), value: g['authority'].number == null ? '—' : Fmt.n(g['authority'].number), under: g['authority_label'].str == null ? null : Text(g['authority_label'].str!)),
        ]),
        Panel(
          child: Column(children: [
            FactRow(tr('Domain'), Text(domain)),
            FactRow(
              tr('Links to'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final r in rivals)
                  Row(mainAxisSize: MainAxisSize.min, children: [DomainLogo(r['host'].str ?? '', size: 16, them: true), const SizedBox(width: 5), Text(r['host'].str ?? '')]),
              ]),
            ),
            if (g['sources'].l.isNotEmpty) FactRow(tr('Sources'), Text(g['sources'].l.join(', '))),
            if (g['sample_url'].str != null) FactRow(tr('Sample page'), Text(shortUrl(g['sample_url'].str), style: TextStyle(color: c.blueText))),
            if (g['authority_by_hand'].yes) FactRow(tr('Authority'), Text(tr('Typed by hand'))),
          ]),
        ),
        Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: Semantics(header: true, child: Text(tr('Your sites'), style: Theme.of(context).textTheme.titleMedium))),
        Panel(
          child: Column(children: [
            for (var i = 0; i < sites.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              () {
                final s = sites[i];
                final st = siteStateOf(s);
                final added = _added.contains(s['id'].integer);
                final canAdd = widget.canEdit && s['quality'] == 'good' && !s['in_consideration'].yes && !added;
                final old = s['old_link'].m;
                return RowTile(
                  leading: DomainLogo(s['host'].str ?? '', size: 20, them: false),
                  title: Text(s['host'].str ?? ''),
                  sub: Text([
                    added ? tr('In consideration') : st.$1,
                    if (s['lost_link'].yes) tr('Lost link'),
                    if (s['quality'] == 'good' && old.isNotEmpty) trf('Old link (last seen {day})', {'day': dateOnly(old['last_seen'].str)}),
                  ].join(' · '), style: TextStyle(color: added || st.$2 == 'you' ? c.blueText : (st.$2 == 'spam' ? c.down : (st.$2 == 'good' ? c.up : c.text2)))),
                  trailing: canAdd
                      ? OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: _busy != null ? null : () => _add(s),
                          icon: const Icon(LucideIcons.plus, size: 15),
                          label: Text(tr('Add')),
                        )
                      : null,
                );
              }(),
            ],
          ]),
        ),
      ],
    );
  }
}
