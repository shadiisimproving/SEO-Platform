import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/format.dart';
import '../../core/load.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/lists.dart';
import '../../widgets/logos.dart';
import '../../widgets/sheets.dart';
import 'done_section.dart';
import 'link_actions.dart';
import 'link_widgets.dart';
import 'links_data.dart';

/// Bought links (design/mockups/bought-links.js): GET backlinks/bought for the site on show.

String money(num? value, String? currency) {
  if (value == null) return '—';
  final n = Fmt.n(value.round());
  if (currency == null || currency.isEmpty) return n;
  return switch (currency) { 'USD' => '\$$n', 'GBP' => '£$n', 'EUR' => '$n €', _ => '$n $currency' };
}

/// One amount per currency, never added across currencies (bought.py by_currency): ['240 €', '500 AED'], or [] when
/// no link has that price.
List<String> perCurrency(Object? groups, String field) => [
      for (final g in groups.list)
        if (g.map[field].number != null) money(g.map[field].number, g.map['currency'].str),
    ];

/// The amounts on one line: "240 € + 500 AED" would read as a sum, so a middle dot; a blank is "—", never 0.
String moneyLine(Object? groups, String field) {
  final parts = perCurrency(groups, field);
  return parts.isEmpty ? '—' : parts.join(' · ');
}

/// A keyword's Search Console position before → after, with the move (bought-links.js effectCell).
class EffectText extends StatelessWidget {
  const EffectText(this.e, {super.key});
  final Map<String, Object?> e;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final st = e['state'].str;
    if (st == null || ['no_keyword', 'no_date', 'no_data'].contains(st)) return Text('—', style: TextStyle(color: c.muted));
    if (st == 'waiting') return Text(trf('Ready on {d}', {'d': Fmt.dayShort(e['ready_on'].str!)}), style: TextStyle(fontSize: 12, color: c.muted));
    if (st == 'few') return Text(tr('Not enough data'), style: TextStyle(fontSize: 12, color: c.muted));
    int r(num? v) => (v ?? 0).round() < 1 ? 1 : (v ?? 0).round();
    final before = r(e['before'].number), after = r(e['after'].number), moved = before - after;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Text('$before → $after', style: TextStyle(fontWeight: FontWeight.w600, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
      const SizedBox(width: 6),
      if (moved != 0) Pill('${moved > 0 ? '+' : '−'}${moved.abs()}', tone: moved > 0 ? Tone.good : Tone.bad, icon: moved > 0 ? LucideIcons.arrowUp : LucideIcons.arrowDown) else Pill('=', tip: tr('No change')),
    ]);
  }
}

class BoughtSection extends ConsumerStatefulWidget {
  const BoughtSection({super.key, required this.data, required this.edit});
  final LinksData data;
  final bool edit;
  @override
  ConsumerState<BoughtSection> createState() => _BoughtSectionState();
}

class _BoughtSectionState extends ConsumerState<BoughtSection> {
  final _open = <String>{};
  @override
  Widget build(BuildContext context) {
    final site = ref.watch(siteProvider);
    if (site == null) return sectionEmpty(tr('Bought links'), tr('Pick a site to see its bought links.'), icon: LucideIcons.link2);
    final req = Req('backlinks/bought', {'site_id': site});
    return Loaded(req, blocks: 3, data: (raw) {
      final d = raw.map;
      final cards = d['cards'].list;
      if (cards.isEmpty) return sectionEmpty(tr('No bought links yet'), tr('Links you log in Done, with a keyword, show here with what they cost and what they did.'), icon: LucideIcons.link2);
      final c = C.of(context);
      final cur = d['currency'].str;
      final budget = d['budget'].map;
      final total = budget['total'].number;
      final t = d['totals'].map;
      final by = t['by_currency'].list;
      // The budget bar compares only what was billed in the budget's own currency.
      final billed = by.map((g) => g.map).where((g) => g['currency'].str == cur).map((g) => g['billed'].number).whereType<num>().fold<num>(0, (a, b) => a + b);
      final pending = t['pending'].integer ?? 0;
      Widget figure(String label, List<String> lines, {String? note}) => Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: TextStyle(fontSize: 12.5, color: c.text2, fontWeight: FontWeight.w600)),
              if (lines.isEmpty) Text('—', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: c.muted)),
              for (final l in lines) Text(l, style: TextStyle(fontSize: lines.length > 1 ? 17 : 22, fontWeight: FontWeight.w700, fontFeatures: const [FontFeature.tabularFigures()])),
              if (note != null) Text(note, style: TextStyle(fontSize: 12.5, color: c.muted)),
            ]),
          );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Panel(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              figure(tr('Billed'), perCurrency(by, 'billed'), note: total != null ? trf('of {total}', {'total': money(total, cur)}) : null),
              figure(tr('Real cost'), perCurrency(by, 'cost')),
              // Pending links (not placed yet) count here but not in Backlinks' Total, which counts placed links only.
              figure(tr('Bought links'), [Fmt.n(t['links'].number)], note: pending > 0 ? trf('{n} pending', {'n': Fmt.n(pending)}) : null),
            ]),
            if (total != null && total > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Semantics(
                  label: '${money(billed, cur)} ${trf('of {total}', {'total': money(total, cur)})}',
                  child: ClipRRect(borderRadius: BorderRadius.circular(99), child: LinearProgressIndicator(value: (billed / total).clamp(0, 1).toDouble(), minHeight: 8)),
                ),
              ),
            if (widget.edit)
              TextButton(onPressed: () => _budget(context, site, d), child: Text(total != null ? tr('Change') : tr('Set an overall budget'))),
          ]),
        ),
        if (by.isEmpty)
          Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 8), child: Note(tr('No prices yet: Edit a link to add what you were billed and what it really cost.'))),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Text(tr('Position: Search Console, 28 days before each link against 28 days after. Correlation, not proof.'), style: TextStyle(fontSize: 12.5, color: c.muted)),
        ),
        for (final card in cards) _card(context, card.map, cur, d),
      ]);
    });
  }

  Widget _card(BuildContext context, Map<String, Object?> card, String? cur, Map<String, Object?> d) {
    final c = C.of(context);
    final kw = card['keyword'].str ?? '';
    final open = _open.contains(kw);
    final n = card['count'].integer ?? 0;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            onTap: () => setState(() => open ? _open.remove(kw) : _open.add(kw)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
              child: Row(children: [
                Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 18, color: c.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(kw.isEmpty ? tr('No keyword') : kw, style: TextStyle(fontWeight: FontWeight.w700, color: kw.isEmpty ? c.muted : c.text)),
                    Text('${n == 1 ? tr('1 link') : trf('{n} links', {'n': Fmt.n(n)})} · ${card['by_currency'].list.isEmpty ? '—' : '${moneyLine(card['by_currency'], 'billed')} / ${moneyLine(card['by_currency'], 'cost')}'}',
                        style: TextStyle(fontSize: 12.5, color: c.text2)),
                  ]),
                ),
                Tooltip(message: tr('first link → now'), child: EffectText(card['effect'].map)),
              ]),
            ),
          ),
        ),
        if (open) ...[
          if (card['keyword_id'] != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(LucideIcons.trendingUp, size: 16),
                  label: Text(tr('See the chart')),
                  onPressed: () => context.push('/keywords/keyword/${d['site_id']}:${card['keyword_id']}'),
                ),
              ),
            ),
          for (final x in card['links'].list) ...[
            Divider(height: 1, color: c.line),
            _linkRow(context, x.map, cur),
          ],
        ],
      ]),
    );
  }

  Widget _linkRow(BuildContext context, Map<String, Object?> x, String? cur) {
    final c = C.of(context);
    final st = x['status'].str ?? 'live';
    return RowTile(
      leading: DomainLogo(x['domain'].str ?? '', size: 26),
      title: Text(x['domain'].str ?? ''),
      sub: Text([
        x['placed_day'].str != null ? Fmt.dayShort(x['placed_day'].str!) : tr('No date'),
        if (x['anchor'].str != null) '“${x['anchor']}”',
      ].join(' · ')),
      trailing: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Text(x['billed'] != null || x['cost'] != null ? '${money(x['billed'].number, x['currency'].str ?? cur)} / ${money(x['cost'].number, x['currency'].str ?? cur)}' : '—',
            style: TextStyle(fontWeight: FontWeight.w600, color: c.text, fontFeatures: const [FontFeature.tabularFigures()])),
        const SizedBox(height: 4),
        EffectText(x['effect'].map),
      ]),
      below: st == 'planned' ? Pill(tr('Pending'), icon: LucideIcons.clock) : linkStatusPill(st),
      onTap: () => _linkSheet(context, x),
    );
  }

  void _linkSheet(BuildContext context, Map<String, Object?> x) {
    final b = widget.data.byId(x['id'] as int);
    openSheet<void>(context, title: x['domain'].str ?? '', builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SourceLink(x['source_url'].str ?? '', text: x['source_url'].str),
          const SizedBox(height: 8),
          if (b != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.panelRightOpen),
              title: Text(tr('Open details')),
              onTap: () {
                Navigator.pop(ctx);
                context.push('/links/backlink/${b.id}');
              },
            ),
          if (widget.edit && b != null) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.pencil),
              title: Text(tr('Edit')),
              onTap: () {
                Navigator.pop(ctx);
                openBacklinkForm(context, ref, data: widget.data, edit: b);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.copy),
              title: Text(tr('Duplicate')),
              onTap: () {
                Navigator.pop(ctx);
                openBacklinkForm(context, ref, data: widget.data, copy: b, site: b.site);
              },
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(LucideIcons.trash2),
              title: Text(tr('Delete')),
              onTap: () {
                Navigator.pop(ctx);
                deleteBacklink(context, ref, b);
              },
            ),
          ],
        ]));
  }

  /// The overall budget: Bought links' bar. The monthly amount (Mediators) stays as it was.
  Future<void> _budget(BuildContext context, int site, Map<String, Object?> d) async {
    final ctl = TextEditingController(text: d['budget'].map['total']?.toString() ?? '');
    var cur = d['budget'].map['currency'].str ?? d['currency'].str ?? 'EUR';
    final ok = await openSheet<bool>(context, title: tr('Overall budget'), builder: (ctx) {
      String? error;
      return StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(child: TextField(controller: ctl, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: tr('Overall budget')))),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: currencies.contains(cur) ? cur : 'EUR',
                  decoration: InputDecoration(labelText: tr('Currency')),
                  items: [for (final c in ['EUR', 'USD', 'AED', 'GBP']) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => cur = v ?? cur,
                ),
              ),
            ]),
            FormError(error),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () async {
                final raw = ctl.text.replaceAll(RegExp(r'\s'), '').replaceAll(',', '.');
                try {
                  final Object? old = await Api.instance.get('backlinks/budget', query: {'site_id': site});
                  await Api.instance.put('backlinks/budget', {'site_id': site, 'amount': old.map['budget'].map['amount'] ?? 0, 'currency': cur, 'total': raw.isEmpty ? null : num.tryParse(raw) ?? raw});
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiError catch (e) {
                  set(() => error = tr(e.message));
                }
              },
              child: Text(tr('Save')),
            ),
          ]));
    });
    if (ok == true) {
      ref.invalidate(apiGet(Req('backlinks/bought', {'site_id': site})));
      ref.invalidate(apiGet(Req('backlinks/budget', {'site_id': site})));
      if (context.mounted) toast(context, tr('Saved'));
    }
  }
}
