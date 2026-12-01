import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'ai_brand.dart';
import 'ai_search_screen.dart';
import 'ai_tabs.dart';
import 'settings_connection.dart';
import 'settings_screen.dart';
import 'settings_sites.dart';
import 'settings_team.dart';

/// AI search and Settings.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> aiTabs = {
  'ai': () => const AiSearchScreen(),
  'settings': () => const SettingsScreen(),
};

int _site(GoRouterState s) => int.tryParse(s.uri.queryParameters['site'] ?? '') ?? 0;

final List<RouteBase> aiRoutes = [
  // AI search
  GoRoute(path: '/ai/list', builder: (_, _) => const AiListPage()),
  GoRoute(path: '/ai/assistant', builder: (_, s) => AssistantPage(source: s.uri.queryParameters['source'] ?? '')),
  GoRoute(path: '/ai/page', builder: (_, s) => AiLandingPage(path: s.uri.queryParameters['path'] ?? '/', host: s.uri.queryParameters['host'])),
  GoRoute(path: '/ai/brand/questions', builder: (_, s) => BrandQuestionsPage(siteId: _site(s), suggestFirst: s.uri.queryParameters['suggest'] == '1')),
  GoRoute(
    path: '/ai/brand/answers/:engine',
    builder: (_, s) => BrandAnswersPage(
      siteId: _site(s),
      engine: s.pathParameters['engine']!,
      focus: [for (final x in (s.uri.queryParameters['focus'] ?? '').split(',')) ?int.tryParse(x)],
    ),
  ),
  GoRoute(path: '/ai/brand/vs/:rival', builder: (_, s) => BrandVsPage(siteId: _site(s), rivalId: int.tryParse(s.pathParameters['rival']!) ?? 0, onlyAi: s.uri.queryParameters['ai'] ?? '')),
  // Settings
  GoRoute(path: '/settings/connection/:id', builder: (_, s) => ConnectionPage(id: s.pathParameters['id']!)),
  GoRoute(path: '/settings/rank-tools', builder: (_, _) => const RankToolsPage()),
  GoRoute(path: '/settings/add-site', builder: (_, _) => const AddSitePage()),
  GoRoute(path: '/settings/site/:id/setup', builder: (_, s) => SiteSetupPage(siteId: int.tryParse(s.pathParameters['id']!) ?? 0)),
  GoRoute(path: '/settings/team/new', builder: (_, _) => const PersonPage()),
  GoRoute(path: '/settings/team/:id', builder: (_, s) => PersonPage(userId: int.tryParse(s.pathParameters['id']!))),
];
