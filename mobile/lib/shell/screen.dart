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
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        TopBar(period: period, actions: actions),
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
