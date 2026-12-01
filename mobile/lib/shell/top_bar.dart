import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/api.dart';
import '../core/format.dart';
import '../core/period.dart';
import '../core/state.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';

/// Unread notifications for the bell (the same list as the web's bell, seo/web/notifications_api.py).
final unreadProvider = FutureProvider.autoDispose<int>((ref) async {
  // The bell's news belongs to Overview, Keywords and Social (seo/notifications/service.py): without any, don't ask.
  if (!ref.watch(accessProvider).canAny(const ['overview', 'keywords', 'social'])) return 0;
  final q = siteQuery(ref);
  final data = await Api.instance.get('notifications', query: q) as Map<String, dynamic>;
  return (data['unread'] as num?)?.toInt() ?? 0;
});

/// The bar at the top of every main screen: which site, which period, and the bell.
/// [actions] replace the period chip on screens that have no dates (Keywords has Refresh and Add instead).
class TopBar extends ConsumerWidget {
  const TopBar({super.key, this.period = true, this.actions = const []});
  final bool period;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final host = ref.watch(siteHostProvider);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    final p = ref.watch(periodProvider);
    final unread = ref.watch(unreadProvider).value ?? 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
      child: Row(children: [
        Expanded(
          child: Pill(
            onTap: sites.length < 2 ? null : () => showSiteSheet(context, ref),
            semantic: trf('Site: {site}. Change site', {'site': host ?? tr('All sites')}),
            child: Row(children: [
              SiteMark(host),
              const SizedBox(width: 7),
              Flexible(child: Text(host ?? tr('All sites'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
              if (sites.length > 1) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(LucideIcons.chevronDown, size: 16)),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        if (period)
          Pill(
            onTap: () => showPeriodSheet(context, ref),
            semantic: trf('Period: {period}. Change period', {'period': p.label}),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(LucideIcons.calendar, size: 16),
              const SizedBox(width: 6),
              Text(p.short, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ...actions.map((a) => Padding(padding: const EdgeInsets.only(left: 8), child: a)),
        const SizedBox(width: 8),
        RoundButton(
          icon: LucideIcons.bell,
          tooltip: unread > 0 ? trf('Notifications, {n} unread', {'n': unread}) : tr('Notifications'),
          badge: unread,
          onTap: () => context.push('/notifications'),
        ),
      ]),
    );
  }
}

/// The first letter of a site on a blue square (the web shows its logo; a letter keeps the bar light on a phone).
class SiteMark extends StatelessWidget {
  const SiteMark(this.host, {super.key, this.size = 20});
  final String? host;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Container(
      width: size, height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: host == null ? c.ink : c.blue, borderRadius: BorderRadius.circular(size * .28)),
      child: host == null
          ? Icon(LucideIcons.layers, size: size * .6, color: c.onInk)
          : Text(host!.replaceFirst('www.', '').substring(0, 1).toUpperCase(), style: TextStyle(color: Colors.white, fontSize: size * .52, fontWeight: FontWeight.w700)),
    );
  }
}

class Pill extends StatelessWidget {
  const Pill({super.key, required this.child, this.onTap, this.semantic});
  final Widget child;
  final VoidCallback? onTap;
  final String? semantic;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Semantics(
      button: onTap != null,
      label: semantic,
      onTap: onTap, // with excludeSemantics the InkWell's own tap is hidden from screen readers
      excludeSemantics: semantic != null,
      child: Material(
        color: c.card,
        shape: StadiumBorder(side: BorderSide(color: c.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Align(alignment: Alignment.centerLeft, widthFactor: 1, child: child)),
          ),
        ),
      ),
    );
  }
}

class RoundButton extends StatelessWidget {
  const RoundButton({super.key, required this.icon, required this.tooltip, this.onTap, this.badge = 0});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final int badge;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        onTap: onTap,
        excludeSemantics: true,
        child: Stack(clipBehavior: Clip.none, children: [
          Material(
            color: c.card,
            shape: CircleBorder(side: BorderSide(color: c.line)),
            child: InkWell(customBorder: const CircleBorder(), onTap: onTap, child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 20, color: c.text))),
          ),
          if (badge > 0)
            Positioned(
              top: -2, right: -2,
              child: Container(
                constraints: const BoxConstraints(minWidth: 19),
                height: 19,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: c.sky, borderRadius: BorderRadius.circular(99), border: Border.all(color: c.bg, width: 2)),
                child: Text(badge > 99 ? '99+' : '$badge', style: const TextStyle(color: Color(0xFF06243F), fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
            ),
        ]),
      ),
    );
  }
}

Future<void> showSiteSheet(BuildContext context, WidgetRef ref) async {
  final sites = ref.read(bootProvider)?.sites ?? const [];
  final current = ref.read(siteProvider);
  final picked = await showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) {
      final c = C.of(ctx);
      Widget row(int? id, String label) => ListTile(
            leading: SiteMark(id == null ? null : label, size: 26),
            title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
            trailing: current == id ? Icon(LucideIcons.check, color: c.blue) : null,
            selected: current == id,
            onTap: () => Navigator.pop(ctx, id ?? -1),
          );
      return SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(tr('Site'), style: Theme.of(ctx).textTheme.titleMedium)),
          row(null, tr('All sites')),
          for (final s in sites) row(s.id, s.host),
          const SizedBox(height: 8),
        ]),
      );
    },
  );
  if (picked != null) ref.read(siteProvider.notifier).set(picked == -1 ? null : picked);
}

Future<void> showPeriodSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(context: context, useRootNavigator: true, isScrollControlled: true, builder: (ctx) => const _PeriodSheet());
}

class _PeriodSheet extends ConsumerWidget {
  const _PeriodSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final p = ref.watch(periodProvider);
    final last = ref.watch(lastDayProvider);
    final w = p.window(last);
    void set(Period next) {
      ref.read(periodProvider.notifier).set(next);
      if (Navigator.of(context).canPop()) Navigator.of(context).pop(); // the choice is made: back to the screen
    }

    Future<void> customDates() async {
      final r = await showDateRangePicker(
        context: context,
        firstDate: DateTime.parse(Day.monthsBack(last, 16)),
        lastDate: DateTime.parse(last),
        initialDateRange: DateTimeRange(start: DateTime.parse(w.from), end: DateTime.parse(w.to)),
      );
      if (r != null) set(Period(preset: 'custom', from: Day.iso(r.start), to: Day.iso(r.end), compare: p.compare == 'custom' ? 'prev' : p.compare));
    }

    Future<void> customCompare() async {
      final d = await showDatePicker(
        context: context,
        helpText: trf('Same length as your period: {n} days.', {'n': w.days}),
        firstDate: DateTime.parse(Day.monthsBack(last, 16)),
        lastDate: DateTime.parse(Day.add(w.from, -w.days)),
        initialDate: DateTime.parse(w.compareFrom != null && Day.parse(w.compareFrom!).isBefore(Day.parse(Day.add(w.from, -w.days))) ? w.compareFrom! : Day.add(w.from, -w.days)),
      );
      if (d != null) set(p.copyWith(compare: 'custom', cfrom: Day.iso(d)));
    }

    Widget option(String label, bool on, VoidCallback tap) => ListTile(
          dense: true,
          minTileHeight: 46,
          title: Text(label, style: TextStyle(fontSize: 15, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
          trailing: on ? Icon(LucideIcons.check, color: c.blue, size: 20) : null,
          onTap: tap,
        );

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: .72,
        maxChildSize: .92,
        builder: (ctx, scroll) => ListView(controller: scroll, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(tr('Period'), style: Theme.of(context).textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('${Fmt.range(w.from, w.to)} · ${w.compareLabel}', style: TextStyle(color: c.text2, fontSize: 13)),
          ),
          for (final pr in Period.presets) option(tr(pr[1]), p.preset == pr[0], () => set(Period(preset: pr[0], compare: p.compare, cfrom: p.cfrom))),
          option(tr('Pick any dates'), p.preset == 'custom', customDates),
          const Divider(height: 24),
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4), child: Text(tr('Compare with'), style: Theme.of(context).textTheme.titleMedium)),
          for (final cp in Period.compares)
            option(cp[0] == 'custom' && p.compare == 'custom' && w.compareFrom != null ? '${tr('vs')} ${Fmt.range(w.compareFrom!, w.compareTo!)}' : tr(cp[1]), p.compare == cp[0],
                cp[0] == 'custom' ? customCompare : () => set(Period(preset: p.preset, from: p.from, to: p.to, compare: cp[0]))),
          const SizedBox(height: 16),
        ]),
      ),
    );
  }
}
