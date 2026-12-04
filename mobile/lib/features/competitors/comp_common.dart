import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/sheets.dart';

/// Pieces the Competitors area shares between its screens (list, find, a competitor's page and its tabs).
/// The web keeps these in design/mockups/competitors.js (COMP.*), comp-tracking.js and comp-list.js.

/// One competitor of one site: every competitor call needs both (a competitor can belong to several sites).
@immutable
class CompRef {
  const CompRef(this.id, this.siteId);
  final int id;
  final int siteId;
  @override
  bool operator ==(Object other) => other is CompRef && other.id == id && other.siteId == siteId;
  @override
  int get hashCode => Object.hash(id, siteId);
}

/// `GET competitors/<id>/profile?site_id`: header, compare numbers, keywords, timeline, pairs (comp-list.js).
Req profileReq(CompRef c) => Req('competitors/${c.id}/profile', {'site_id': c.siteId});

/// `GET competitors/<id>/insights?site_id`: facts, rhythm, questions, sections, best pages, links, build (comp-profile-tabs.js).
Req insightsReq(CompRef c) => Req('competitors/${c.id}/insights', {'site_id': c.siteId});

/// `GET competitors/<id>/reading?site_id`: the crawl state only (comp-reading.js), polled while a read runs.
Req readingReq(CompRef c) => Req('competitors/${c.id}/reading', {'site_id': c.siteId});

/// GET competitors?site_id: the plain list (tracking, crawl, counts).
Req competitorsReq(int siteId) => Req('competitors', {'site_id': siteId});

/// Asks again for everything about one competitor (after a read, a tracking change, a new pair…).
Future<void> reloadCompetitor(WidgetRef ref, CompRef c) async {
  await Future.wait([reload(ref, profileReq(c)), reload(ref, insightsReq(c))]);
}

/// The competitor's address to show: its home-page name when the server has one, else its host.
String compName(Map<String, dynamic> c) {
  final d = (c['display'] as Object?).str;
  return (d == null || d.isEmpty) ? ((c['host'] as Object?).str ?? '') : d;
}

// ---- tracking: On / Pages only / Off (comp-tracking.js) ---------------------------------------------------------

String trackingOf(Map<String, dynamic> c) => (c['tracking'] as Object?).str ?? 'on';

const trackingChoices = [
  ('on', 'On', 'Keywords, pages and links: everything.'),
  ('pages', 'Pages only', 'No keyword numbers; pages still read and links still count.'),
  ('off', 'Off', 'Paused: no keyword numbers, no page reads. Stays in your list.'),
];

String trackingLabel(String t) => tr(trackingChoices.firstWhere((x) => x.$1 == t, orElse: () => trackingChoices.first).$2);

/// The note where keyword numbers would be, when tracking isn't On (null when it is).
String? trackingNote(String t, {bool short = false}) => switch (t) {
      'pages' => tr(short ? 'Pages only: keyword numbers hidden.' : 'Pages only: keyword numbers hidden, pages still read. Set to On to see them; nothing is lost.'),
      'off' => tr(short ? 'Tracking is off: no keyword numbers, no page reads.' : 'Tracking is off: keyword numbers hidden, pages not read. Turn it back on any time; nothing is lost.'),
      _ => null,
    };

/// The tracking sheet: three choices with their help line. PUTs the choice, says so, and returns it (null if unchanged).
Future<String?> pickTracking(BuildContext context, {required int id, required int siteId, required String current, required String name}) async {
  final c = C.of(context);
  final to = await openSheet<String>(context, title: trf('Tracking for {name}', {'name': name}), builder: (ctx) => Column(children: [
        for (final t in trackingChoices)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(t.$1 == 'on' ? LucideIcons.eye : (t.$1 == 'pages' ? LucideIcons.eyeOff : LucideIcons.pause), color: t.$1 == current ? c.blue : c.text2),
            title: Text(tr(t.$2), style: TextStyle(fontWeight: t.$1 == current ? FontWeight.w700 : FontWeight.w500)),
            subtitle: Text(tr(t.$3)),
            trailing: t.$1 == current ? Icon(LucideIcons.check, color: c.blue) : null,
            onTap: () => Navigator.pop(ctx, t.$1),
          ),
      ]));
  if (to == null || to == current || !context.mounted) return null;
  try {
    await Api.instance.put('competitors/$id/tracking', {'site_id': siteId, 'tracking': to});
    if (context.mounted) toast(context, tr({'on': 'Tracking is on.', 'pages': 'Pages only: keyword numbers are hidden.', 'off': 'Tracking is off.'}[to]!));
    return to;
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return null;
  }
}

/// Remove, after a yes, with the web's words and its Undo (comp-list.js confirmRemove/removeNow): DELETE
/// `competitors/<id>?site_id`; Undo adds it back the way it came (a suggestion is accepted again, else added by address).
/// [siteHost] names my site in the question; [onChanged] runs after the removal and after an Undo. True when it's gone.
Future<bool> removeCompetitor(BuildContext context, {required int id, required int siteId, required String name, required String host, String? source, String siteHost = '', Future<void> Function()? onChanged}) async {
  final ok = await confirmAction(
    context,
    title: trf('Remove {host}?', {'host': name}),
    detail: '${trf('No longer compared with {site}. Its data is kept.', {'site': siteHost})}\n\n${tr('Its page pairs here are removed; automatic ones return if re-added.')}',
    confirm: tr('Remove'),
    danger: true,
  );
  if (!ok || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  try {
    await Api.instance.delete('competitors/$id', query: {'site_id': siteId});
  } on ApiError catch (e) {
    if (context.mounted) toast(context, tr(e.message));
    return false;
  }
  await onChanged?.call();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), 
      content: Text(tr('Removed. Data kept.')),
      action: SnackBarAction(
        label: tr('Undo'),
        onPressed: () async {
          try {
            if (source == 'suggested') {
              await Api.instance.post('competitors/suggestions/accept', {'site_id': siteId, 'domain': host});
            } else {
              await Api.instance.post('competitors', {'site_id': siteId, 'address': host});
            }
            await onChanged?.call();
          } on ApiError catch (e) {
            messenger.showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr(e.message))));
          }
        },
      ),
    ));
  return true;
}

// ---- small drawing pieces -------------------------------------------------------------------------------------

/// A number card of the 2×2 grid (the mockup's .num): label, big value, a quiet line under it. Tapping it can pick a tab.
class NumCard extends StatelessWidget {
  const NumCard({super.key, required this.label, required this.value, this.under, this.onTap, this.selected = false});
  final String label;
  final String value;
  final Widget? under;
  final VoidCallback? onTap;
  final bool selected;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final box = Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: selected ? c.blue : c.line, width: selected ? 2 : 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        Text(value, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: -.7, height: 1.15, color: value == '—' ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
        if (under != null) Padding(padding: const EdgeInsets.only(top: 3), child: DefaultTextStyle.merge(style: TextStyle(fontSize: 12, color: c.text2), child: under!)),
      ]),
    );
    return Semantics(
      button: onTap != null,
      selected: selected,
      child: onTap == null
          ? box
          : Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: box)),
    );
  }
}

/// Number cards two by two.
class NumGrid extends StatelessWidget {
  const NumGrid(this.cards, {super.key});
  final List<Widget> cards;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += 2) {
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: cards[i]),
            const SizedBox(width: 8),
            Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
          ]),
        ),
      ));
    }
    return Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 4), child: Column(children: rows));
  }
}

/// The kind of a change ("New page" in green, everything else in their purple), as in the mockup's .kind.
class KindBadge extends StatelessWidget {
  const KindBadge(this.label, {super.key, this.isNew = false, this.gone = false});
  final String label;
  final bool isNew, gone;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final bg = isNew ? c.upPale : (gone ? c.downPale : c.themPale);
    final fg = isNew ? c.up : (gone ? c.down : c.themText);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// A day heading over a group of rows ("Yesterday", "25 Nov").
class DayHead extends StatelessWidget {
  const DayHead(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
        child: Semantics(header: true, child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.of(context).muted))),
      );
}

/// "Yesterday", "Today" or the short date of a 'YYYY-MM-DD' (or timestamp) day.
String dayWords(String? stamp) {
  if (stamp == null || stamp.length < 10) return '';
  final day = stamp.substring(0, 10);
  if (!Day.valid(day)) return stamp;
  final today = Day.iso(DateTime.now());
  if (day == today) return tr('Today');
  if (day == Day.add(today, -1)) return tr('Yesterday');
  return day.substring(0, 4) == today.substring(0, 4) ? Fmt.dayShort(day) : Fmt.day(day);
}

/// A small outlined button for row actions (Compare with my page, Task), 40 px high.
class RowButton extends StatelessWidget {
  const RowButton(this.label, {super.key, this.icon, required this.onPressed});
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40), padding: const EdgeInsets.symmetric(horizontal: 12), tapTargetSize: MaterialTapTargetSize.padded),
        onPressed: onPressed,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 6), child: Icon(icon, size: 15)),
          Text(label),
        ]),
      );
}

/// A quiet note with an icon (tracking off, nothing read yet…), inside a tab.
class QuietNote extends StatelessWidget {
  const QuietNote(this.text, {super.key, this.icon = LucideIcons.info, this.margin = const EdgeInsets.fromLTRB(12, 0, 12, 12)});
  final String text;
  final IconData icon;
  final EdgeInsets margin;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: c.sunk, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 16, color: c.text2),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: c.text2, height: 1.4))),
      ]),
    );
  }
}
