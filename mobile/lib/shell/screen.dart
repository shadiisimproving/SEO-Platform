import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import 'top_bar.dart';

/// One main screen: the top bar, the title, then the content, with pull-to-refresh.
class MainScreen extends StatelessWidget {
  const MainScreen({super.key, required this.title, required this.children, this.sub, this.subIcon, this.onRefresh, this.period = true, this.actions = const [], this.controller});
  final String title;
  final String? sub;
  final IconData? subIcon;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final bool period;
  final List<Widget> actions;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final list = ListView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        // With a period chip in the top bar, a screen's own buttons sit beside its title instead, so the site picker
        // keeps room to show the site's name (a Refresh button there squeezed it to "site-one.e…").
        TopBar(period: period, actions: period ? const [] : actions),
        if (period && actions.isNotEmpty)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: PageTitle(title, sub: sub, subIcon: subIcon)),
            Padding(padding: const EdgeInsets.only(right: 8), child: Row(mainAxisSize: MainAxisSize.min, children: actions)),
          ])
        else
          PageTitle(title, sub: sub, subIcon: subIcon),
        ...children,
      ],
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: onRefresh == null ? list : RefreshIndicator(onRefresh: onRefresh!, child: list),
      ),
    );
  }
}
