import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'content_tab.dart';
import 'content_tracker.dart';
import 'page_view.dart';
import 'pages_list.dart';
import 'health_tab.dart';
import 'site_audit.dart';
import 'site_map.dart';

/// Pages: Pages, Content, Site map, Site health.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> pagesTabs = {
  'pages': () => const PagesListScreen(),
  'content': () => const ContentScreen(),
  'map': () => const SiteMapScreen(),
  'health': () => const SiteHealthScreen(),
};

final List<RouteBase> pagesRoutes = [
  // One page of my sites: `/pages/page?url=<full address>[&tab=technical]`. Other areas link here.
  GoRoute(path: '/pages/page', builder: (_, s) => PageViewScreen(url: s.uri.queryParameters['url'] ?? '', tab: s.uri.queryParameters['tab'])),
  // One piece of the content tracker: `/pages/content-piece?site=<site id>&page=<path>`.
  GoRoute(path: '/pages/content-piece', builder: (_, s) => ContentPieceScreen(siteId: int.tryParse(s.uri.queryParameters['site'] ?? '') ?? 0, page: s.uri.queryParameters['page'] ?? '')),
  // One address of a site audit: `/pages/audit-page?audit=<id>&page=<id>`.
  GoRoute(path: '/pages/audit-page', builder: (_, s) => AuditPageScreen(auditId: int.tryParse(s.uri.queryParameters['audit'] ?? '') ?? 0, pageId: int.tryParse(s.uri.queryParameters['page'] ?? '') ?? 0)),
];
