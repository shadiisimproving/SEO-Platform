import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../features/ai/ai_area.dart';
import '../features/competitors/competitors_area.dart';
import '../features/keywords/keywords_area.dart';
import '../features/links/links_area.dart';
import '../features/pages/pages_area.dart';
import '../features/search/search_area.dart';
import '../features/today/today_area.dart';
import '../features/work/work_area.dart';
import '../i18n/words.dart';
import '../widgets/common.dart';
import 'areas.dart';

/// Which screen draws each tab: every area registers its own in lib/features/<area>/<area>_area.dart.
/// The app is only handed over once no tab falls back to [_NotBuilt] (owner's choice 2026-12-01).
final Map<String, Widget Function()> tabScreens = {
  ...todayTabs, ...keywordsTabs, ...workTabs, ...competitorsTabs, ...linksTabs, ...searchTabs, ...pagesTabs, ...aiTabs,
};

Widget screenFor(AreaTab tab) => (tabScreens[tab.id] ?? () => _NotBuilt(tab))();

class _NotBuilt extends StatelessWidget {
  const _NotBuilt(this.tab);
  final AreaTab tab;
  @override
  Widget build(BuildContext context) => Empty(trf('{screen} is being built.', {'screen': tr(tab.label)}), icon: LucideIcons.hammer);
}
