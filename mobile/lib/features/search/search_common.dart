import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/charts.dart';
import '../../widgets/common.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import '../common/task_sheet.dart';
import 'countries.dart';

/// Pieces shared by Traffic (Channels, Leads) and Search (Overview, Insights). Things the toolkit doesn't have yet live here:
/// the number card that switches a chart (NumCard), the notes under it (NoteLine), Export, Refresh data, Track, country names.

// ---- numbers and words -------------------------------------------------------------------------------

/// A JSON object from the server (Json.map gives one).
typedef J = Map<String, Object?>;

bool known(Object? v) => v != null;

/// The path of an address ("https://site.example/visa/" → "/visa/").
String pathOf(String? url) {
  final s = url ?? '';
  final u = Uri.tryParse(s);
  if (u == null || !u.hasScheme) return s.isEmpty ? '/' : s;
  return u.path.isEmpty ? '/' : u.path;
}

/// One decimal at most ("8.5", "8").
String dec1(num? v) {
  if (v == null) return '—';
  final r = (v * 10).round() / 10;
  return Fmt.n(r, decimals: r == r.roundToDouble() ? 0 : 1);
}

/// A rate the server sends as a percent (5.0 → "5%"), one decimal at most.
String ratePct(num? v) {
  if (v == null) return '—';
  final r = (v * 10).round() / 10;
  return Fmt.pct(r, decimals: r == r.roundToDouble() ? 0 : 1);
}

/// A rate the server sends as a share (0.0029 → "0.3%"), one decimal at most.
String sharePct(num? v) => v == null ? '—' : ratePct(v * 100);

/// "+12", "−3".
String signed(num v) => '${v > 0 ? '+' : v < 0 ? '−' : ''}${Fmt.n(v.abs().round())}';

/// A count's change in %, null when there is nothing to compare with (no percentage from nothing).
num? pctChange(num? now, num? before) {
  if (now == null || before == null || before == 0) return null;
  return ((now - before) / before * 100).round();
}

String countryName(String? code) {
  if (code == null || code.isEmpty) return tr('Unknown');
  final two = code.length == 3 ? (alpha3[code.toLowerCase()] ?? code.substring(0, 2)).toUpperCase() : code.toUpperCase();
  final n = countryNames[two];
  if (n == null) return two;
  return Words.lang == 'fr' ? n[1] : n[0];
}

String twoLetters(String? code) {
  if (code == null || code.isEmpty) return '';
  return code.length == 3 ? (alpha3[code.toLowerCase()] ?? '') : code.toUpperCase();
}

String deviceName(String? name) => tr(const {'MOBILE': 'Mobile', 'DESKTOP': 'Computer', 'TABLET': 'Tablet'}[(name ?? '').toUpperCase()] ?? (name ?? ''));

/// What the Google Analytics screens call leads (ga4-words.js): "Key events" while no site picked its lead events.
const _keyEventWords = {
  'Leads': 'Key events', 'leads': 'key events', 'Lead rate': 'Key event rate, at most', 'Pages that bring leads': 'Pages with key events',
  'From visit to lead, by channel': 'From visit to key event, by channel', "{n} visits didn't become a lead": '{n} visits had no key event',
  'No page brought a lead in this period.': 'No page had a key event in this period.', 'without a lead': 'without a key event',
  'No leads in this period': 'No key events in this period',
};
const _mixedWords = {'Lead rate': 'Lead rate, at most', 'Leads': 'Leads and key events', 'leads': 'leads and key events', 'No leads in this period': 'No leads or key events in this period'};
const _shortWords = {'Leads': 'Leads + key events'};

bool keyEvents(J d) => d['lead_kind'] == 'key_events' || d['kind'] == 'key_events';
bool mixedKinds(J d) => d['lead_kind'] == 'mixed' || d['kind'] == 'mixed';

/// GA4W.word: the English to pass to tr().
String ga4w(String english, J d) {
  if (mixedKinds(d)) return _mixedWords[english] ?? english;
  return keyEvents(d) ? (_keyEventWords[english] ?? english) : english;
}

/// GA4W.short: a number card's label (about 18 letters).
String ga4short(String english, J d) => mixedKinds(d) && _shortWords.containsKey(english) ? _shortWords[english]! : ga4w(english, d);

/// Visits that became a lead out of the visits of the sites that record leads ("rated"), never over 100%. Blank stays blank.
num? ratePctOf(J? r) {
  if (r == null) return null;
  final top = (r['converted'] ?? r['leads']).number;
  final base = (r['rated'] ?? r['sessions']).number;
  if (top == null || base == null || base == 0) return null;
  return (top < base ? top : base) / base * 100;
}

// ---- small parts ---------------------------------------------------------------------------------------

/// One short line with a fact or a warning (the web's .note): an icon, the words, and maybe one action.
class NoteLine extends StatelessWidget {
  const NoteLine(this.text, {super.key, this.warn = false, this.icon, this.action, this.onAction});
  final String text;
  final bool warn;
  final IconData? icon;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: warn ? c.warnPale : c.sunk, borderRadius: BorderRadius.circular(12), border: Border.all(color: warn ? c.warnPale : c.line)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon ?? (warn ? LucideIcons.triangleAlert : LucideIcons.info), size: 16, color: warn ? c.warn : c.muted)),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(text, style: TextStyle(fontSize: 13, color: warn ? c.warn : c.text2, height: 1.35)),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 36), tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                  onPressed: onAction,
                  child: Text(action!),
                ),
              ),
          ]),
        ),
      ]),
    );
  }
}

/// A change pill with an arrow: counts in %, rates in points, positions in places (up the page is better).
/// [lowerIsBetter] turns the colour, never the arrow. Nothing when there is nothing to compare with.
class ChangePill extends StatelessWidget {
  const ChangePill({super.key, required this.now, required this.before, this.unit = '%', this.lowerIsBetter = false});
  final num? now, before;
  final String unit; // % pts places n
  final bool lowerIsBetter;

  static num? diff(num? now, num? before, String unit) {
    if (now == null || before == null) return null;
    if (unit == '%') return before == 0 ? null : ((now - before) / before * 100).round();
    if (unit == 'places') return ((before - now) * 10).round() / 10;
    return ((now - before) * 10).round() / 10;
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final d = diff(now, before, unit);
    if (d == null) return const SizedBox.shrink();
    final same = d == 0;
    final good = unit == 'places' ? d > 0 : (lowerIsBetter ? d < 0 : d > 0);
    final fg = same ? c.text2 : (good ? c.up : c.down);
    final bg = same ? c.track : (good ? c.upPale : c.downPale);
    final size = unit == '%' ? Fmt.pct(d.abs()) : unit == 'pts' ? '${dec1(d.abs())} ${tr('pts')}' : dec1(d.abs());
    final words = same ? tr('No change') : '${tr(d > 0 ? 'Up' : 'Down')} $size';
    return Semantics(
      label: words,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 1, 7, 1),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(same ? LucideIcons.minus : (d > 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown), size: 12, color: fg),
          const SizedBox(width: 2),
          Text(same ? '0' : size, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg, fontFeatures: const [FontFeature.tabularFigures()])),
        ]),
      ),
    );
  }
}

/// A number card (the mockup's .num): label and change on top, the big number, a small chart of this period over the one
/// before. A card that switches the chart below is pressed when [selected].
class NumCard extends StatelessWidget {
  const NumCard({super.key, required this.label, required this.value, this.change, this.sub, this.now, this.was, this.invert = false, this.selected = false, this.onTap, this.tip});
  final String label, value;
  final Widget? change;
  final String? sub, tip;
  final List<num?>? now, was;
  final bool invert, selected;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final body = Container(
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 8),
      decoration: BoxDecoration(color: c.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: selected ? c.blue : c.line, width: selected ? 2 : 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // The label gets the card's whole width (long French and "Key event rate, at most" wrap, never cut); the change
        // sits beside the number instead.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, height: 1.25, color: c.text2, fontWeight: FontWeight.w600))),
          if (tip != null) TapTip(message: tip!, child: Padding(padding: const EdgeInsets.only(left: 4), child: Icon(LucideIcons.info, size: 13, color: c.muted))),
        ]),
        const SizedBox(height: 2),
        Row(children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -.8, height: 1.15, color: value == '—' ? c.muted : c.text, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          if (change != null) ...[const SizedBox(width: 6), change!],
        ]),
        if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted)),
        if (now != null && now!.whereType<num>().length > 1) Padding(padding: const EdgeInsets.only(top: 6), child: MiniArea(now: now!, was: was, height: 30, invert: invert)),
      ]),
    );
    final words = '$label: $value${sub == null ? '' : '. $sub'}';
    if (onTap == null) return Semantics(label: words, container: true, child: body);
    return Semantics(
      button: true,
      selected: selected,
      label: '$words. ${tr(selected ? 'Shown on the chart' : 'Press to show it on the chart')}',
      excludeSemantics: false,
      child: Material(color: Colors.transparent, child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: body)),
    );
  }
}

/// Number cards two by two.
class NumGrid extends StatelessWidget {
  const NumGrid({super.key, required this.cards});
  final List<Widget> cards;
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final c in cards) SizedBox(width: w, child: c)]);
      }),
    );
  }
}

/// "This period" (solid) and "Period before" (dashed) under a chart.
class Legend extends StatelessWidget {
  const Legend({super.key, this.before = true, this.nowLabel = 'This period', this.beforeLabel = 'Period before', this.extra = const []});
  final bool before;
  final String nowLabel, beforeLabel;
  final List<Widget> extra;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    Widget key(Widget mark, String label) => Row(mainAxisSize: MainAxisSize.min, children: [mark, const SizedBox(width: 6), Text(tr(label), style: TextStyle(fontSize: 12, color: c.text2))]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
      child: Wrap(spacing: 14, runSpacing: 6, children: [
        key(Container(width: 14, height: 3, decoration: BoxDecoration(color: c.blue, borderRadius: BorderRadius.circular(2))), nowLabel),
        if (before) key(SizedBox(width: 14, height: 3, child: Row(children: [Container(width: 5, height: 2, color: c.prev), const SizedBox(width: 4), Container(width: 5, height: 2, color: c.prev)])), beforeLabel),
        ...extra,
      ]),
    );
  }
}

/// A small choice of two or three (Visits | Leads, Clicks | Position) inside a card.
class Seg extends StatelessWidget {
  const Seg({super.key, required this.items, required this.selected, required this.onSelect});
  final List<(String id, String label)> items;
  final String selected;
  final ValueChanged<String> onSelect;
  @override
  Widget build(BuildContext context) {
    if (items.length < 2) return const SizedBox.shrink();
    return ChipRow(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      items: [for (final i in items) ChipItem(i.$1, i.$2)],
      selected: selected,
      onSelect: onSelect,
    );
  }
}

/// A small heading inside a detail page or card ("Sources", "Countries").
class SubHead extends StatelessWidget {
  const SubHead(this.title, {super.key, this.count, this.trailing});
  final String title;
  final num? count;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
      child: Row(children: [
        Flexible(child: Semantics(header: true, child: Text(title, style: Theme.of(context).textTheme.titleMedium))),
        if (count != null)
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(color: c.track, borderRadius: BorderRadius.circular(99)),
            child: Text(Fmt.n(count), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.text2)),
          ),
        const Spacer(),
        ?trailing,
      ]),
    );
  }
}

/// A thin bar of a share (0..1) under a row.
class ShareBar extends StatelessWidget {
  const ShareBar(this.share, {super.key, this.second});
  final double share;
  final double? second; // a second, darker part (leads inside visits)
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Stack(children: [
        Container(height: 6, color: c.track),
        FractionallySizedBox(widthFactor: share.clamp(0, 1), child: Container(height: 6, color: second == null ? c.blue : c.soft)),
        if (second != null) FractionallySizedBox(widthFactor: second!.clamp(0, 1), child: Container(height: 6, color: c.blue)),
      ]),
    );
  }
}

/// A list of label · value rows inside a card (detail pages).
class FactList extends StatelessWidget {
  const FactList(this.rows, {super.key});
  final List<(String label, String value)> rows;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    return Panel(
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: c.line),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Text(rows[i].$1, style: TextStyle(color: c.text2, fontSize: 13.5))),
              const SizedBox(width: 10),
              Flexible(child: Text(rows[i].$2, textAlign: TextAlign.right, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()]))),
            ]),
          ),
        ],
      ]),
    );
  }
}

/// The line under a tab's title: where the numbers come from, the days, and the tab's own buttons (Refresh, Export).
class SourceLine extends StatelessWidget {
  const SourceLine({super.key, required this.text, this.logo, this.actions = const [], this.onTap, this.warn = false});
  final String text;
  final String? logo;
  final List<Widget> actions;
  final VoidCallback? onTap;
  final bool warn;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final line = Row(children: [
      if (logo != null) Padding(padding: const EdgeInsets.only(right: 7), child: BrandLogo(logo!, size: 15)),
      Flexible(child: Text(text, style: TextStyle(fontSize: 12.5, color: warn ? c.warn : c.text2, fontWeight: onTap == null ? FontWeight.w400 : FontWeight.w600))),
      if (onTap != null) Padding(padding: const EdgeInsets.only(left: 3), child: Icon(LucideIcons.chevronRight, size: 14, color: c.muted)),
    ]);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 6),
      child: Row(children: [
        Expanded(
          child: onTap == null
              ? line
              : Semantics(button: true, child: InkWell(borderRadius: BorderRadius.circular(8), onTap: onTap, child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Align(alignment: Alignment.centerLeft, child: line)))),
        ),
        ...actions,
      ]),
    );
  }
}

/// Days and comparison in words: "1 Nov – 28 Nov 2026 vs 4 Oct – 31 Oct 2026".
String periodWords(J? p) {
  if (p == null || p['from'] == null || p['to'] == null) return '';
  final now = Fmt.range('${p['from']}', '${p['to']}');
  final cf = p['compare_from'], ct = p['compare_to'];
  return cf != null && ct != null ? '$now ${tr('vs')} ${Fmt.range('$cf', '$ct')}' : now;
}

// ---- Google Analytics: a source that isn't there, and the notes under the cards ------------------------

/// The web's stateCard: a source that isn't connected, not used, failing or waiting. Numbers saved before stay on screen
/// with a note instead. Returns null when there is something to draw.
Widget? ga4Blocked(BuildContext context, J d, {String source = 'Google Analytics'}) {
  final state = d['state'];
  final saved = d['channels'].list.isNotEmpty || known(d['sessions']) && d['sessions'] != 0 || d['totals'] != null || d['pages'].list.isNotEmpty || d['rows'].list.isNotEmpty || (d['total'] is Map);
  if (saved && const ['not_connected', 'not_used', 'failing'].contains(state)) return null;
  void settings() => context.go('/more/settings');
  final name = tr(source);
  switch (state) {
    case 'no_sites':
      return Empty(tr('No site yet'), detail: tr('Add a site to see its data.'), action: tr('Open Settings'), onAction: settings, icon: LucideIcons.globe);
    case 'not_connected':
      return Empty('$name: ${tr('not connected')}', detail: tr("Connect it in Settings and pick this site's property."), action: tr('Open Settings'), onAction: settings, icon: LucideIcons.plugZap);
    case 'not_used':
      return Empty('$name: ${tr('not used')}', detail: tr("This site doesn't use it, as you said. Change that in Settings."), action: tr('Open Settings'), onAction: settings, icon: LucideIcons.plugZap);
    case 'failing':
      return Empty('$name: ${tr('stopped working')}', detail: d['error'].str, action: tr('Open Settings'), onAction: settings, icon: LucideIcons.triangleAlert);
    case 'waiting':
      return Empty(tr('Connected. Waiting for data'), detail: tr('Arrives after the next run. Refresh data starts one now.'), icon: LucideIcons.clock);
  }
  return null;
}

/// "Google Analytics: not connected now. These are the numbers saved before." over saved numbers.
Widget? savedNote(BuildContext context, J d, {String source = 'Google Analytics'}) {
  final state = d['state'];
  if (!const ['not_connected', 'not_used', 'failing'].contains(state)) return null;
  final why = state == 'failing' ? '${tr(source)}: ${tr('stopped working')}' : '${tr(source)}: ${tr('not connected now')}';
  return NoteLine('$why. ${tr('These are the numbers saved before.')}', warn: true, icon: LucideIcons.clock, action: tr(state == 'failing' ? 'Fix' : 'Connect'), onAction: () => context.go('/more/settings'));
}

/// GA4W.notes: one fact per line under the number cards.
List<Widget> ga4Notes(BuildContext context, WidgetRef ref, J d, {bool leads = true, bool visits = true}) {
  final out = <Widget>[];
  final limited = ref.read(accessProvider).limited;
  String settingsWords() => tr(limited ? 'An admin picks which are leads in Settings → Sites.' : 'Pick which are leads in Settings → Sites.');
  if (leads && keyEvents(d)) out.add(NoteLine('${tr('Counting every Google Analytics key event, not only enquiries.')} ${settingsWords()}'));
  if (leads && mixedKinds(d)) {
    final hosts = d['key_event_hosts'].list.take(3).join(', ');
    out.add(NoteLine('${tr('Sites without lead events picked count every key event')}${hosts.isEmpty ? '' : ' ($hosts)'}. ${settingsWords()}'));
  }
  final changes = (d['lead_check'].map['changes'] ?? d['changes']).list;
  if (leads && changes.isNotEmpty) {
    const words = {
      'stopped': 'Google Analytics recorded no key event from {day}{host}.',
      'started': 'Google Analytics started counting about one key event per visit on {day}{host}.',
      'rose': 'Google Analytics started counting many more key events per visit on {day}{host}.',
      'fell': 'Google Analytics stopped counting a key event on most visits on {day}{host}.',
    };
    final many = changes.map((x) => x.map['host']).toSet().length > 1;
    for (final x in changes.take(3)) {
      final m = x.map;
      out.add(NoteLine('${trf(words[m['kind']] ?? words['rose']!, {'day': Day.valid(m['day'].str) ? Fmt.day(m['day'].str!) : '', 'host': many && m['host'] != null ? ' (${m['host']})' : ''})} ${tr('So no change is shown.')}', warn: true));
    }
  }
  if (visits && (d['little_before'] == true || d['note'] == 'little_before')) out.add(NoteLine(tr('Too little data before to compare visits.')));
  final left = d['little_hosts'].list.whereType<String>().toList();
  final kept = d['compared_count'].integer ?? d['compared_sites'].list.length;
  if (visits && left.isNotEmpty && d['little_before'] != true && kept > 0) {
    out.add(NoteLine('${trf('Visits change on {n} of {m} sites: too little data before on', {'n': Fmt.n(kept), 'm': Fmt.n(kept + left.length)})} ${left.take(3).join(', ')}.'));
  }
  final silent = d['no_lead_hosts'].list.whereType<String>().toList();
  if (leads && silent.isNotEmpty) {
    out.add(NoteLine('${tr(keyEvents(d) ? 'Left out of the rate, no key events recorded:' : 'Left out of the rate, no leads or key events recorded:')} ${silent.take(3).join(', ')}.'));
  }
  final unusual = d['unusual'].map;
  if (visits && unusual.isNotEmpty) {
    for (final r in [...unusual['runs'].list, ...unusual['runs_before'].list].take(2)) {
      final m = r.map;
      out.add(NoteLine(trf('Unusual days {a} – {b}: {n} visits, about {u} a day usually.', {
        'a': Day.valid(m['from'].str) ? Fmt.day(m['from'].str!) : '', 'b': Day.valid(m['to'].str) ? Fmt.day(m['to'].str!) : '', 'n': Fmt.n(m['visits'].number), 'u': Fmt.n(m['usual'].number),
      }), warn: true));
    }
    final ch = unusual['change'].number;
    if (ch != null) out.add(NoteLine(trf('Visits change without those days: {c}.', {'c': '${ch > 0 ? '+' : ch < 0 ? '−' : ''}${Fmt.n(ch.abs())}%'})));
  }
  final reread = d['reread_days'].integer ?? 0;
  if (leads && reread > 0) out.add(NoteLine(trf('Google Analytics history is being read again with key events by name: {n} days left.', {'n': Fmt.n(reread)})));
  return out;
}

// ---- Refresh data: start the reads, follow them, say how it went -----------------------------------------

const _sourceNames = {'gsc': 'Search Console', 'ga4': 'Google Analytics', 'bing': 'Bing Webmaster', 'yandex': 'Yandex Webmaster', 'clarity': 'Microsoft Clarity', 'pagespeed': 'PageSpeed Insights'};

/// Is a Refresh data running (one at a time on the phone, like the web's LV.reading)?
final readingProvider = NotifierProvider<_Reading, String?>(_Reading.new);

class _Reading extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? words) => state = words;
}

/// Refresh data, as the web's button: POST sites/{id}/collect for the site picked (or every site), then follows the reads
/// (GET collect-jobs) until they finish, and says what was read. [after] runs when it's over, to ask the screen again.
Future<void> refreshData(BuildContext context, WidgetRef ref, {required Future<void> Function() after}) async {
  final site = ref.read(siteProvider);
  final ids = site != null ? [site] : (ref.read(bootProvider)?.sites ?? const []).map((s) => s.id).toList();
  if (ids.isEmpty || ref.read(readingProvider) != null) return;
  final reading = ref.read(readingProvider.notifier);
  reading.set(tr('Reading…'));
  void say(String words) {
    if (context.mounted) toast(context, words);
  }

  try {
    final answers = [for (final id in ids) ((await Api.instance.post('sites/$id/collect', {})) as Object?).map];
    final entries = answers.expand((a) => a['jobs'].list).map((e) => e.map).toList();
    final jobIds = entries.map((e) => e['job_id'].integer).whereType<int>().toSet().toList();
    var later = '';
    if (entries.any((e) => e['skipped'] == 'clarity_daily')) later += ' ${tr('Clarity already read today. Next read after midnight UTC.')}';
    if (answers.any((a) => a['pages'] == true)) later += ' ${tr('Your pages are being read too, 3 seconds apart.')}';
    if (answers.any((a) => a['rankings'] == true)) later += ' ${tr('DuckDuckGo positions are being checked too, on free searches. They show on Keywords when it finishes.')}';
    if (jobIds.isEmpty) {
      say(later.isNotEmpty ? later.trim() : tr("Nothing to read: connect a data source, or it's already running."));
      return;
    }
    say('${tr('Reading the latest data…')}$later');
    final began = DateTime.now();
    var states = <J>[];
    var done = 0;
    while (DateTime.now().difference(began) < const Duration(minutes: 3)) {
      await Future<void>.delayed(const Duration(seconds: 3));
      try {
        states = ((await Api.instance.get('collect-jobs', query: {'ids': jobIds.join(',')})) as Object?).map['jobs'].list.map((e) => e.map).toList();
      } catch (_) {
        continue;
      }
      done = jobIds.length - states.where((s) => !const {'done', 'dead', 'waiting'}.contains(s['status'])).length;
      reading.set(trf('Reading {done} of {total}…', {'done': done, 'total': jobIds.length}));
      if (done >= jobIds.length) break;
    }
    await after();
    if (done < jobIds.length) {
      say('${tr('Still reading in the background. Press Refresh data again in a few minutes.')}$later');
      return;
    }
    final failed = states.where((s) => s['error'] != null).toList();
    if (failed.isNotEmpty) {
      final why = failed.map((s) => '${tr(_sourceNames[s['source']] ?? '${s['source']}')}: ${s['error']}').toSet().join(' ');
      say('${trf('{ok} of {total} read.', {'ok': jobIds.length - failed.length, 'total': jobIds.length})} $why$later');
      return;
    }
    final read = entries.where((e) => e['job_id'] != null).map((e) => tr(_sourceNames[e['source']] ?? '${e['source']}')).toSet();
    say('${read.isEmpty ? tr('Up to date.') : trf('Updated: {names}.', {'names': read.join(', ')})}$later');
  } on ApiError catch (e) {
    say(e.message);
  } finally {
    reading.set(null);
  }
}

/// The Refresh data button of a tab's head (an icon; the words while it reads).
class RefreshButton extends ConsumerWidget {
  const RefreshButton({super.key, required this.after});
  final Future<void> Function() after;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reading = ref.watch(readingProvider);
    if (reading != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: C.of(context).blue)),
          const SizedBox(width: 6),
          Text(reading, style: TextStyle(fontSize: 12, color: C.of(context).text2)),
        ]),
      );
    }
    return IconButton(tooltip: tr('Refresh data'), icon: const Icon(LucideIcons.refreshCw, size: 19), onPressed: () => refreshData(context, ref, after: after));
  }
}

// ---- Export: PDF, Excel, CSV of what's on screen (seo/web/exports_api.py) -------------------------------

class ExportButton extends ConsumerWidget {
  const ExportButton({super.key, required this.view, required this.params, this.table});
  final String view;
  final Map<String, Object?> Function() params;
  final String? table;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: tr('Export'),
      icon: const Icon(LucideIcons.download, size: 19),
      onPressed: () => showExport(context, ref, view: view, params: params(), table: table),
    );
  }
}

Future<void> showExport(BuildContext context, WidgetRef ref, {required String view, required Map<String, Object?> params, String? table}) async {
  List<String> formats = const ['pdf', 'xlsx', 'csv'];
  try {
    final v = await ref.read(apiGet(Req('export/views')).future);
    final f = v.map['formats'].list.whereType<String>().toList();
    if (f.isNotEmpty) formats = f;
  } catch (_) {/* offer all three; the server says if one isn't there */}
  if (!context.mounted) return;
  const names = {'pdf': ('PDF report', 'To send or print', LucideIcons.fileText), 'xlsx': ('Excel workbook', 'One sheet per table', LucideIcons.sheet), 'csv': ('CSV file', 'Rows on screen; a .zip for several tables', LucideIcons.fileSpreadsheet)};
  final fmt = await openSheet<String>(context, title: tr('Export this screen'), builder: (ctx) => Column(children: [
        for (final f in formats)
          if (names[f] != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(names[f]!.$3),
              title: Text(tr(names[f]!.$1), style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(tr(names[f]!.$2)),
              onTap: () => Navigator.pop(ctx, f),
            ),
      ]));
  if (fmt == null || !context.mounted) return;
  toast(context, tr('Preparing the file…'));
  final q = {...params, 'lang': Words.lang, if (table != null && fmt == 'csv') 'table': table};
  try {
    await downloadFile('export/$view.$fmt', query: q, filename: '$view.${fmt == 'csv' && table == null ? 'zip' : fmt}');
    if (context.mounted) toast(context, tr('Downloaded'));
  } on ApiError catch (e) {
    if (context.mounted) toast(context, e.message);
  } catch (_) {
    if (context.mounted) toast(context, tr('Export failed. Try again.'));
  }
}

// ---- Track: add searches to Keywords (POST keywords/upload), the web's Add keywords panel -------------------

/// Opens the Add keywords sheet filled in with [words]. Returns true when they were added.
Future<bool> showTrack(BuildContext context, WidgetRef ref, List<String> words, {String? host, J? market}) async {
  final boot = ref.read(bootProvider);
  final sites = boot?.sites ?? const [];
  if (sites.isEmpty) {
    toast(context, tr('Add a site first'));
    return false;
  }
  final pickedHost = host ?? ref.read(siteHostProvider) ?? sites.first.host;
  final ok = await openSheet<bool>(context, title: tr('Add keywords'), tall: true, builder: (ctx) => _TrackForm(words: words, sites: [for (final s in sites) (s.id, s.host)], host: pickedHost, market: market ?? const <String, Object?>{}));
  if (ok == true) {
    if (context.mounted) toast(context, tr('Keywords added'));
    return true;
  }
  return false;
}

class _TrackForm extends StatefulWidget {
  const _TrackForm({required this.words, required this.sites, required this.host, required this.market});
  final List<String> words;
  final List<(int, String)> sites;
  final String host;
  final J market;
  @override
  State<_TrackForm> createState() => _TrackFormState();
}

class _TrackFormState extends State<_TrackForm> {
  late final _text = TextEditingController(text: widget.words.join('\n'));
  late final _country = TextEditingController(text: '${widget.market['country'] ?? ''}'.toUpperCase());
  late final _language = TextEditingController(text: '${widget.market['language'] ?? ''}'.toLowerCase());
  late String _host = widget.sites.any((s) => s.$2 == widget.host) ? widget.host : widget.sites.first.$2;
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_text.text.trim().isEmpty) {
      setState(() => _error = tr('Add a keyword or choose a file.'));
      return;
    }
    final site = widget.sites.firstWhere((s) => s.$2 == _host);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.post('keywords/upload', {'site_id': site.$1, 'text': _text.text, 'country': _country.text.trim().toUpperCase(), 'language': _language.text.trim().toLowerCase()});
      if (mounted) Navigator.pop(context, true);
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('One free check each; then DuckDuckGo daily, the rest on Refresh.'), style: TextStyle(color: c.text2, fontSize: 13)),
      const SizedBox(height: 12),
      if (widget.sites.length > 1) ...[
        DropdownButtonFormField<String>(
          initialValue: _host,
          decoration: InputDecoration(labelText: tr('Site')),
          items: [for (final s in widget.sites) DropdownMenuItem(value: s.$2, child: Text(s.$2, overflow: TextOverflow.ellipsis))],
          onChanged: (v) => setState(() => _host = v ?? _host),
        ),
        const SizedBox(height: 12),
      ],
      TextField(controller: _text, minLines: 3, maxLines: 8, decoration: InputDecoration(labelText: tr('Keywords, one per line'), alignLabelWithHint: true)),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _country, maxLength: 2, textCapitalization: TextCapitalization.characters, decoration: InputDecoration(labelText: tr('Country'), hintText: 'FR', counterText: ''))),
        const SizedBox(width: 10),
        Expanded(child: TextField(controller: _language, maxLength: 5, decoration: InputDecoration(labelText: tr('Language'), hintText: 'fr', counterText: ''))),
      ]),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: c.down))),
      const SizedBox(height: 16),
      FilledButton(onPressed: _busy ? null : _save, child: Text(tr('Add keywords'))),
    ]);
  }
}

// ---- a chart card: title, big number, the chart and its legend ----------------------------------------------

/// "Visits each day": the big number, its change, what it was and the best day, then the chart.
class HeroChart extends StatelessWidget {
  const HeroChart({super.key, required this.title, required this.days, required this.now, this.was, this.total, this.before, this.switcher, this.invert = false, this.fmt, this.unit = '%', this.extraWords});
  final String title;
  final List<String> days;
  final List<num?> now;
  final List<num?>? was;
  final num? total, before;
  final Widget? switcher;
  final bool invert;
  final String Function(num v)? fmt;
  final String unit;
  final String? extraWords;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    String f(num v) => fmt?.call(v) ?? Fmt.n(v);
    var best = -1;
    for (var i = 0; i < now.length; i++) {
      final v = now[i];
      if (v != null && (best < 0 || v > (now[best] ?? -1))) best = i;
    }
    final words = [
      if (before != null) '${tr('vs')} ${f(before!)}',
      if (!invert && best >= 0 && (now[best] ?? 0) > 0 && best < days.length && Day.valid(days[best])) '${tr('best day')} ${f(now[best]!)} ${Words.lang == 'fr' ? 'le' : tr('on')} ${Fmt.dayShort(days[best])}',
      ?extraWords,
    ].join(' · ');
    final hasWas = was != null && was!.whereType<num>().isNotEmpty;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        PanelHead(title),
        ?switcher,
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 4, children: [
            Text(total == null ? '—' : f(total!), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.8, fontFeatures: [FontFeature.tabularFigures()])),
            ChangePill(now: total, before: before, unit: unit),
            if (words.isNotEmpty) Text(words, style: TextStyle(fontSize: 12.5, color: c.text2)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 14, 0),
          child: LineArea(now: now, was: hasWas ? was : null, labels: days, invert: invert, valueLabel: fmt, semantic: '$title: ${total == null ? '—' : f(total!)}'),
        ),
        Legend(before: hasWas),
      ]),
    );
  }
}

/// Opens a site's page (or any address) in the browser.
Future<void> openAddress(String? url) async {
  if (url == null || url.isEmpty) return;
  await openLink(url);
}

/// Runs [action] and shows the server's sentence if it fails. Returns true when it worked.
Future<bool> attempt(BuildContext context, Future<void> Function() action, {String? done}) async {
  try {
    await action();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } on ApiError catch (e) {
    if (context.mounted) toast(context, e.message);
    return false;
  }
}

/// Keeps a tab's state (filters, the chart's line) while the person swipes to the other tab.
mixin KeepTab<T extends StatefulWidget> on AutomaticKeepAliveClientMixin<T> {
  @override
  bool get wantKeepAlive => true;
}

/// A host's logo and name in one line (All sites rows name their site).
class HostTag extends StatelessWidget {
  const HostTag(this.host, {super.key});
  final String? host;
  @override
  Widget build(BuildContext context) {
    if (host == null || host!.isEmpty) return const SizedBox.shrink();
    final c = C.of(context);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      DomainLogo(host!, size: 13, them: false),
      const SizedBox(width: 4),
      Flexible(child: Text(host!, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: c.muted))),
    ]);
  }
}

/// A short timer helper: waits [ms] after the last call before running (typing in a filter box).
class Debounce {
  Timer? _t;
  void call(int ms, VoidCallback run) {
    _t?.cancel();
    _t = Timer(Duration(milliseconds: ms), run);
  }

  void dispose() => _t?.cancel();
}

/// The Task sheet about pages and keywords, with the finding it came from.
Future<bool> showNewTaskSimple(BuildContext context, WidgetRef ref, {required String title, List<String> pages = const [], List<String> keywords = const [], Map<String, Object?>? source, String description = '', int? siteId}) {
  return showNewTask(context, ref,
      title: title,
      siteId: siteId,
      description: description,
      about: TaskAbout(pages: pages, keywords: keywords, main: keywords.isNotEmpty ? 'keyword' : (pages.isNotEmpty ? 'page' : 'general'), source: source));
}
