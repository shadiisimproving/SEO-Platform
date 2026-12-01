import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_watch_screen.dart';
import 'check_screen.dart';
import 'detail_page.dart';
import 'positions_screen.dart';

/// Keywords: Positions, Check any keyword, AI Overview watch, keyword details.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> keywordsTabs = {
  'positions': () => const PositionsScreen(),
  'check': () => const CheckScreen(),
  'ai-watch': () => const AiWatchScreen(),
};

final List<RouteBase> keywordsRoutes = [
  // A keyword's details: /keywords/keyword/12?site_id=1&engine=google
  GoRoute(
    path: '/keywords/keyword/:id',
    builder: (_, s) => KeywordDetailPage(
      keywordId: int.tryParse(s.pathParameters['id'] ?? '') ?? 0,
      siteId: int.tryParse(s.uri.queryParameters['site_id'] ?? '') ?? 0,
      engine: s.uri.queryParameters['engine'] ?? 'google',
    ),
  ),
];
