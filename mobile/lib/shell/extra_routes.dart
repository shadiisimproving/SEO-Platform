import 'package:go_router/go_router.dart';

import '../features/common/push_screen.dart';

import '../features/ai/ai_area.dart';
import '../features/competitors/competitors_area.dart';
import '../features/keywords/keywords_area.dart';
import '../features/links/links_area.dart';
import '../features/pages/pages_area.dart';
import '../features/search/search_area.dart';
import '../features/today/today_area.dart';
import '../features/work/work_area.dart';

/// Full-screen pages outside the bottom bar (notifications, a keyword's details, a competitor's page…), from each area.
final List<RouteBase> extraRoutes = [
  GoRoute(path: '/settings/notifications', builder: (_, _) => const PushScreen()),
  ...todayRoutes, ...keywordsRoutes, ...workRoutes, ...competitorsRoutes, ...linksRoutes, ...searchRoutes, ...pagesRoutes, ...aiRoutes,
];
