import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/state.dart';
import '../i18n/words.dart';
import '../widgets/common.dart';
import 'areas.dart';
import 'top_bar.dart';

/// An area with several tabs (Keywords, Work, Traffic, Search, Pages, Links): the top bar, the title, then tabs you can
/// swipe. Each tab's screen comes from [tabBuilder]; tabs the person can't open are left out.
class AreaScreen extends ConsumerWidget {
  const AreaScreen({super.key, required this.area, required this.tabBuilder, this.initialTab, this.period = true, this.back = false});
  final Area area;
  final Widget Function(AreaTab tab) tabBuilder;
  final String? initialTab;
  final bool period;
  final bool back;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(accessProvider);
    final tabs = area.tabs.where((t) => access.can(t.section)).toList();
    if (tabs.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(tr(area.label))),
        body: Empty(tr("You don't have access to this."), detail: tr('Ask an admin if you need it.'), icon: LucideIcons.lock),
      );
    }
    if (tabs.length == 1) {
      return Scaffold(
        appBar: back ? AppBar(title: Text(tr(area.label))) : null,
        body: SafeArea(bottom: false, top: !back, child: tabBuilder(tabs.first)),
      );
    }
    final start = tabs.indexWhere((t) => t.id == initialTab);
    return DefaultTabController(
      key: ValueKey('${area.id}:$initialTab'), // a link to another tab (?tab=) switches to it even when the area is already open
      length: tabs.length,
      initialIndex: start < 0 ? 0 : start,
      child: Scaffold(
        appBar: back ? AppBar(title: Text(tr(area.label))) : null,
        body: SafeArea(
          bottom: false,
          top: !back,
          child: NestedScrollView(
            headerSliverBuilder: (context, _) => [
              if (!back) SliverToBoxAdapter(child: TopBar(period: period)),
              if (!back) SliverToBoxAdapter(child: PageTitle(tr(area.label))),
              SliverPersistentHeader(pinned: true, delegate: _TabsHeader(TabBar(isScrollable: true, tabs: [for (final t in tabs) Tab(text: tr(t.label))]), Theme.of(context).scaffoldBackgroundColor)),
            ],
            body: TabBarView(children: [for (final t in tabs) tabBuilder(t)]),
          ),
        ),
      ),
    );
  }
}

class _TabsHeader extends SliverPersistentHeaderDelegate {
  _TabsHeader(this.bar, this.bg);
  final TabBar bar;
  final Color bg;
  @override
  double get minExtent => bar.preferredSize.height;
  @override
  double get maxExtent => bar.preferredSize.height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => Container(color: bg, child: bar);
  @override
  bool shouldRebuild(_TabsHeader old) => old.bar != bar || old.bg != bg;
}
