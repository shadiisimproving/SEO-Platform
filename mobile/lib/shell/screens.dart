import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../i18n/words.dart';
import '../widgets/common.dart';
import 'areas.dart';

/// Which screen draws each tab. Each build step replaces a [_NotBuilt] line with the real screen; the app is only handed
/// over once none is left (owner's choice 2026-12-01: every screen built before anyone installs it).
final Map<String, Widget Function()> tabScreens = {};

Widget screenFor(AreaTab tab) => (tabScreens[tab.id] ?? () => _NotBuilt(tab))();

class _NotBuilt extends StatelessWidget {
  const _NotBuilt(this.tab);
  final AreaTab tab;
  @override
  Widget build(BuildContext context) => Empty(trf('{screen} is being built.', {'screen': tr(tab.label)}), icon: LucideIcons.hammer);
}
