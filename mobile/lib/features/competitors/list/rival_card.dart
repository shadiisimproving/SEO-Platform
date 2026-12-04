import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api.dart';
import '../../../core/format.dart';
import '../../../core/load.dart';
import '../../../core/state.dart';
import '../../../i18n/words.dart';
import '../../../theme/theme.dart';
import '../../../widgets/common.dart';
import '../../../widgets/logos.dart';
import '../../../widgets/sheets.dart';
import '../comp_common.dart';
import 'list_data.dart';

/// One competitor's card (comp-summary.js rivalCard) and my own site's (youCard).

/// "Brand - what we do": the part before the dash is the name, the rest joins the description (cardName).
(String name, String rest) cardName(Map<String, Object?> r) {
  final title = (r['about'].m['title'].str ?? '').trim();
  if (title.isEmpty) return (nameOf(r), '');
  final cut = title.split(RegExp(r'\s+[-–—|·:]\s+'));
  if (cut.length > 1 && cut.first.length >= 2 && cut.first.length <= 40) return (cut.first, cut.skip(1).join(' – '));
  return (title, '');
}

/// A first read only sets the starting point: within a day of being added with no edit seen, 0 would claim too much.
bool firstReadOnly(Map<String, Object?> r, Map<String, Object?>? list) {
  final at = DateTime.tryParse(list?['added_at'].str ?? '');
  return (r['edits_30d'].integer ?? 0) == 0 && at != null && DateTime.now().difference(at).inHours < 24;
}

String pagesWords(Map<String, Object?> r) {
  final c = r['crawl'].m;
  if (c['status'] == 'blocked') return tr("can't read its pages");
  // Pages read and still there: the count the competitor's page shows as "theirs" (profile.crawl_states pages_now).
  final now = c['pages_now'].integer;
  final n = now != null && now > 0 ? now : c['pages_known'].integer ?? c['pages_read'].integer;
  return n != null && n > 0 ? plural(n, '{n} page', '{n} pages') : '';
}

const _blockedText = "Blocks bots, so edits can't be tracked.";
const _blockedTip = "This site doesn't allow automated visitors, so its edits can't be tracked. The app doesn't try to get past that.";

/// A small domain logo for chips.
class DomainLogoSmall extends StatelessWidget {
  const DomainLogoSmall(this.host, {super.key});
  final String host;
  @override
  Widget build(BuildContext context) => DomainLogo(host, size: 18, them: true);
}

/// What the card says about the last 30 days, or why it can't (cardCounts): paused, blocked, first read, or two counts.
class _Counts extends StatelessWidget {
  const _Counts(this.r, {this.list, this.paused = false, this.you = false});
  final Map<String, Object?> r;
  final Map<String, Object?>? list;
  final bool paused, you;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final crawl = r['crawl'].m;
    final quiet = TextStyle(fontSize: 12.5, color: c.text2);
    Widget status(IconData icon, String words, Color col, {String? tip}) {
      final row = Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: col),
        const SizedBox(width: 5),
        Flexible(child: Text(words, style: TextStyle(fontSize: 12.5, color: col == c.text2 ? c.text2 : col, fontWeight: FontWeight.w600))),
      ]);
      return tip == null ? row : TapTip(message: tip, child: row);
    }

    if (paused) return status(LucideIcons.pause, tr('Paused'), c.text2);
    if (crawl['status'] == 'blocked') {
      final own = crawl['message'].str;
      final words = own == null || own == _blockedText || own == _blockedTip ? tr(_blockedTip) : own;
      return status(LucideIcons.triangleAlert, tr('Blocked'), c.warn, tip: words);
    }
    if (!crawl['baseline_done'].yes) {
      final known = crawl['pages_known'].integer ?? 0;
      if (known > 0) {
        final tried = (crawl['pages_tried'].integer ?? 0).clamp(0, known);
        final left = crawl['days_left'].integer;
        return Semantics(
          label: trf('{tried} of {known} pages read', {'tried': Fmt.n(tried), 'known': Fmt.n(known)}),
          excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (tried / known).clamp(.02, 1), minHeight: 6)),
            const SizedBox(height: 4),
            Text('${trf('{tried} of {known} pages read', {'tried': Fmt.n(tried), 'known': Fmt.n(known)})}${left != null && left > 0 ? ' · ${plural(left, '~{n} day left', '~{n} days left')}' : ''}', style: quiet),
          ]),
        );
      }
      final running = crawl['status'] == 'running' || crawl['status'] == 'queued';
      return Text(tr(running ? 'Reading its pages now' : (you ? 'Edits show after the first read' : 'Not read yet')), style: quiet);
    }
    if (!you && firstReadOnly(r, list)) return TapTip(message: tr('First read sets the starting point; edits show from the next one.'), child: Text(tr('Edits show from the next read'), style: quiet));
    Widget pill(int n, String words, Color col, Color bg) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: n > 0 ? bg : c.track, borderRadius: BorderRadius.circular(99)),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: Fmt.n(n), style: TextStyle(fontWeight: FontWeight.w700, color: n > 0 ? col : c.text2, fontFeatures: const [FontFeature.tabularFigures()])),
            TextSpan(text: ' ${tr(words)}', style: TextStyle(color: n > 0 ? col : c.text2)),
          ]), style: const TextStyle(fontSize: 12.5)),
        );
    final edits = r['edited_30d'].integer ?? r['edits_30d'].integer ?? 0;
    return Wrap(spacing: 6, runSpacing: 6, children: [
      pill(r['added_30d'].integer ?? 0, 'added in 30 days', c.up, c.upPale),
      pill(edits, 'edited in 30 days', c.themText, c.themPale),
    ]);
  }
}

/// Who leads on shared keywords: Them / You / Absent, three short counts (cardLead).
class LeadStrip extends StatelessWidget {
  const LeadStrip(this.r, {super.key});
  final Map<String, Object?> r;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget side(String label, int n, Color dot, Color text) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: text)),
          const SizedBox(width: 4),
          Text(Fmt.n(n), style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
        ]);
    final absent = r['not_found'].integer ?? 0;
    return Semantics(
      label: [
        tr('Who leads'),
        '${tr('Them')} ${Fmt.n(r['they_ahead'].integer ?? 0)}',
        '${tr('You')} ${Fmt.n(r['i_ahead'].integer ?? 0)}',
        if (absent > 0) plural(absent, "you're absent on {n}", "you're absent on {n}"),
      ].join(', '),
      excludeSemantics: true,
      child: Wrap(spacing: 14, runSpacing: 6, children: [
        side(tr('Them'), r['they_ahead'].integer ?? 0, c.them, c.themText),
        side(tr('You'), r['i_ahead'].integer ?? 0, c.blue, c.blueText),
        if (absent > 0) side(tr('Absent'), absent, c.prev, c.text2),
      ]),
    );
  }
}

class RivalCard extends ConsumerWidget {
  const RivalCard(this.r, {super.key, this.list, required this.allSites, required this.canEdit, required this.picked, required this.onPick, required this.onChanged});
  final Map<String, Object?> r;
  final Map<String, Object?>? list; // its row in GET competitors (tracking, source, added_at): one site only
  final bool allSites, canEdit, picked;
  final VoidCallback onPick;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final tracking = list?['tracking'].str ?? 'on';
    final paused = tracking == 'off';
    final (name, rest) = cardName(r);
    final about = [rest, r['about'].m['description'].str ?? ''].where((s) => s.isNotEmpty).join('. ');
    final sites = r['sites'].l.map((x) => x.m).toList();
    final site = sites.isEmpty ? null : sites.first;
    final trackedOn = tracking == 'on';
    final showLead = trackedOn && r['ranks_on'] != null;
    final pages = pagesWords(r);
    final host = r['host'].str ?? '';
    void open([int? siteId]) {
      final s = siteId ?? site?['id'].integer;
      if (s != null) context.push('/competitors/${r['id']}?site=$s');
    }

    return Panel(
      onTap: site == null ? null : open,
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Opacity(
        opacity: paused ? .72 : 1,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DomainLogo(host, size: 36, them: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text, height: 1.25)),
                const SizedBox(height: 2),
                Row(children: [
                  Flexible(child: Text(nameOf(r), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.text2))),
                  if (!allSites && list != null && list!['source'] != 'suggested')
                    Padding(padding: const EdgeInsets.only(left: 6), child: TapTip(message: tr('Added by hand'), child: Semantics(label: tr('Added by hand'), child: Icon(LucideIcons.user, size: 13, color: c.muted)))),
                  if (tracking == 'pages')
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(6)),
                        child: Text(tr('Pages only'), style: TextStyle(fontSize: 12, color: c.text2, fontWeight: FontWeight.w600)),
                      ),
                    ),
                ]),
              ]),
            ),
            if (!allSites && list != null && canEdit) _Menu(r: r, list: list!, name: name, siteId: site?['id'].integer ?? 0, picked: picked, onPick: onPick, onChanged: onChanged)
            else IconButton(
              tooltip: picked ? trf('Showing only {rival}: show all competitors', {'rival': name}) : trf('Show only {rival}', {'rival': name}),
              onPressed: onPick,
              icon: Icon(picked ? LucideIcons.filterX : LucideIcons.filter, size: 18, color: picked ? c.blue : c.text2),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (about.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(about, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4))),
              const SizedBox(height: 10),
              Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                _Counts(r, list: list, paused: paused),
                if (pages.isNotEmpty) Text(pages, style: TextStyle(fontSize: 12.5, color: c.muted)),
              ]),
              if (allSites && sites.length > 1) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final s in sites)
                    ActionChip(
                      avatar: DomainLogo(s['host'].str ?? '', size: 16, them: false),
                      label: Text(s['host'].str ?? ''),
                      tooltip: trf('Open {rival} for {site}', {'rival': name, 'site': s['host'].str ?? ''}),
                      onPressed: () => open(s['id'].integer),
                    ),
                ]),
              ] else if (allSites && site != null) ...[
                const SizedBox(height: 6),
                Text('${tr('Your site')}: ${site['host']}', style: TextStyle(fontSize: 12.5, color: c.blueText)),
              ],
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: showLead ? LeadStrip(r) : (trackedOn ? const SizedBox() : Text(tr('Not tracked for keywords.'), style: TextStyle(fontSize: 12.5, color: c.muted)))),
                if (site != null)
                  TextButton(
                    onPressed: () => open(),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [Text(tr('Open')), const SizedBox(width: 4), const Icon(LucideIcons.arrowRight, size: 15)]),
                  ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The card's ⋯: Show only its changes, Tracking and Remove (openRowMenu).
class _Menu extends ConsumerWidget {
  const _Menu({required this.r, required this.list, required this.name, required this.siteId, required this.picked, required this.onPick, required this.onChanged});
  final Map<String, Object?> r, list;
  final String name;
  final int siteId;
  final bool picked;
  final VoidCallback onPick;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = r['id'].integer ?? 0;
    return IconButton(
      tooltip: trf('More for {rival}', {'rival': name}),
      icon: const Icon(LucideIcons.ellipsis),
      onPressed: () async {
        final tracking = list['tracking'].str ?? 'on';
        final what = await openSheet<String>(context, title: name, builder: (ctx) {
          final c = C.of(ctx);
          return Column(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(picked ? LucideIcons.filterX : LucideIcons.filter),
              title: Text(picked ? trf('Showing only {rival}: show all competitors', {'rival': name}) : trf('Show only {rival}', {'rival': name})),
              onTap: () => Navigator.pop(ctx, 'pick'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.slidersHorizontal),
              title: Text(tr('Tracking')),
              subtitle: Text('${trackingLabel(tracking)} · ${tr(trackingChoices.firstWhere((t) => t.$1 == tracking, orElse: () => trackingChoices.first).$3)}'),
              onTap: () => Navigator.pop(ctx, 'tracking'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(LucideIcons.trash2, color: c.down),
              title: Text(tr('Remove'), style: TextStyle(color: c.down)),
              onTap: () => Navigator.pop(ctx, 'remove'),
            ),
          ]);
        });
        if (!context.mounted || what == null) return;
        if (what == 'pick') onPick();
        if (what == 'tracking') {
          final to = await pickTracking(context, id: id, siteId: siteId, current: tracking, name: name);
          if (to != null) {
            await onChanged();
            ref.invalidate(apiGet(profileReq(CompRef(id, siteId))));
          }
        }
        if (what == 'remove' && context.mounted) await removeWithUndo(context, ref, row: r, list: list, siteId: siteId, onChanged: onChanged);
      },
    );
  }
}

/// Remove with the web's words and its Undo (comp-list.js confirmRemove/removeNow): Undo adds it back the way it came.
Future<void> removeWithUndo(BuildContext context, WidgetRef ref, {required Map<String, Object?> row, required Map<String, Object?> list, required int siteId, required Future<void> Function() onChanged}) async {
  final name = nameOf(row);
  final siteHost = ref.read(bootProvider)?.sites.where((s) => s.id == siteId).firstOrNull?.host ?? '';
  final ok = await confirmAction(
    context,
    title: trf('Remove {host}?', {'host': name}),
    detail: '${trf('No longer compared with {site}. Its data is kept.', {'site': siteHost})}\n\n${tr('Its page pairs here are removed; automatic ones return if re-added.')}',
    confirm: tr('Remove'),
    danger: true,
  );
  if (!ok || !context.mounted) return;
  final id = row['id'].integer;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Api.instance.delete('competitors/$id', query: {'site_id': siteId});
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return;
  }
  await onChanged();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
      content: Text(tr('Removed. Data kept.')),
      action: SnackBarAction(
        label: tr('Undo'),
        onPressed: () async {
          try {
            if (list['source'] == 'suggested') {
              await Api.instance.post('competitors/suggestions/accept', {'site_id': siteId, 'domain': row['host']});
            } else {
              await Api.instance.post('competitors', {'site_id': siteId, 'address': row['host']});
            }
            await onChanged();
          } on ApiError catch (e) {
            messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
          }
        },
      ),
    ));
}

/// My own site, first, with the same counts so they compare; its edits open on their own page (youCard).
class YouCard extends StatelessWidget {
  const YouCard(this.m, {super.key});
  final Map<String, Object?> m;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final (name, rest) = cardName(m);
    final about = [rest, m['about'].m['description'].str ?? ''].where((s) => s.isNotEmpty).join('. ');
    final pages = pagesWords(m);
    final edits = m['recent_edits'].l;
    final crawl = m['crawl'].m;
    final readingSince = DateTime.tryParse(m['reading_since'].str ?? '');
    Widget counts;
    if (crawl['status'] == 'blocked') {
      counts = TapTip(message: tr("Edits can't be tracked on this site."), child: Text(tr('Edits not tracked'), style: TextStyle(fontSize: 12.5, color: c.text2)));
    } else if (!crawl['baseline_done'].yes) {
      counts = _Counts(m, you: true);
    } else if ((m['edits_30d'].integer ?? 0) == 0 && readingSince != null && DateTime.now().difference(readingSince).inHours < 24) {
      counts = TapTip(message: tr('First read sets the starting point; edits show from the next one.'), child: Text(tr('Edits show from the next read'), style: TextStyle(fontSize: 12.5, color: c.text2)));
    } else {
      counts = _Counts(m, you: true);
    }
    return Panel(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          DomainLogo(m['host'].str ?? '', size: 36, them: false),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: c.text, height: 1.25)),
              const SizedBox(height: 3),
              Row(children: [
                Who(tr('Your site'), you: true),
                const SizedBox(width: 6),
                Flexible(child: Text(nameOf(m), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.text2))),
              ]),
            ]),
          ),
        ]),
        if (about.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(about, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4))),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          counts,
          if (pages.isNotEmpty) Text(pages, style: TextStyle(fontSize: 12.5, color: c.muted)),
        ]),
        if (edits.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => _YourEdits(m))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Text(tr('See your edits')), const SizedBox(width: 4), const Icon(LucideIcons.arrowRight, size: 15)]),
            ),
          ),
      ]),
    );
  }
}

/// "See your edits": my site's edits in the 30 days, newest first (openYourEdits).
class _YourEdits extends StatelessWidget {
  const _YourEdits(this.m);
  final Map<String, Object?> m;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final rows = m['recent_edits'].l.map((x) => x.m).toList();
    final n = m['edits_30d'].integer ?? rows.length;
    final pagesChanged = rows.map((e) => e['url'].str).toSet().length;
    return DetailPage(
      title: trf('Your edits on {site}', {'site': nameOf(m)}),
      sub: Text(plural(n, '{n} edit in 30 days', '{n} edits in 30 days')),
      children: [
        NumGrid([
          NumCard(label: tr('Edits in 30 days'), value: Fmt.n(n)),
          NumCard(label: tr('Pages changed'), value: Fmt.n(pagesChanged)),
        ]),
        Panel(
          child: Column(children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) Divider(height: 1, color: c.line),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(kindWord(rows[i]['kind'].str ?? ''), style: TextStyle(fontWeight: FontWeight.w600, color: c.text))),
                    Text(agoShort(rows[i]['at'].str), style: TextStyle(fontSize: 12.5, color: c.muted)),
                  ]),
                  const SizedBox(height: 3),
                  Text(pathOf(rows[i]['url'].str), style: TextStyle(fontSize: 13, color: c.blueText)),
                  const SizedBox(height: 3),
                  Text(shortChange(rows[i]), style: TextStyle(fontSize: 12.5, color: c.text2)),
                ]),
              ),
            ],
          ]),
        ),
        if (n > rows.length) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text(trf('The newest {n} shown.', {'n': Fmt.n(rows.length)}), style: TextStyle(fontSize: 12.5, color: c.text2))),
      ],
    );
  }
}
