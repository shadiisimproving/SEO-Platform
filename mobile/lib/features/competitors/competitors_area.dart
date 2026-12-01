import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'find/find_screen.dart';
import 'list/competitors_screen.dart';
import 'page/competitor_page.dart';
import 'page/pair_detail.dart';

/// Competitors: cards, add/find, a competitor's page with its tabs.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> competitorsTabs = {
  'competitors': () => const CompetitorsScreen(),
};

int? _int(String? s) => s == null ? null : int.tryParse(s);

final List<RouteBase> competitorsRoutes = [
  // Before '/competitors/:id', so "find" isn't read as an id.
  GoRoute(path: '/competitors/find', builder: (_, s) => FindCompetitorsScreen(siteId: _int(s.uri.queryParameters['site']))),
  GoRoute(
    path: '/competitors/:id',
    builder: (_, s) => CompetitorPage(id: _int(s.pathParameters['id']) ?? 0, siteId: _int(s.uri.queryParameters['site']), tab: s.uri.queryParameters['tab']),
  ),
  // One page-vs-page comparison (comp-pairs.js detail): /competitors/<id>/pairs/<pair id>?site=
  GoRoute(
    path: '/competitors/:id/pairs/:pair',
    builder: (_, s) => PairDetailPage(pairId: _int(s.pathParameters['pair']) ?? 0, competitorId: _int(s.pathParameters['id']) ?? 0, siteId: _int(s.uri.queryParameters['site'])),
  ),
];
