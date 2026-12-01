import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'insights.dart';
import 'overview.dart';
import 'search_detail.dart';
import 'traffic.dart';

/// Traffic (Channels, Leads) and Search (Overview, Insights).
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> searchTabs = {
  'channels': () => const ChannelsScreen(),
  'leads': () => const LeadsScreen(),
  'overview': () => const OverviewScreen(),
  'insights': () => const InsightsScreen(),
};

final List<RouteBase> searchRoutes = [
  GoRoute(path: '/traffic/channel', builder: (_, s) => ChannelPage(name: s.uri.queryParameters['name'] ?? '')),
  GoRoute(path: '/traffic/referrer', builder: (_, s) => ReferrerPage(domain: s.uri.queryParameters['domain'] ?? '')),
  GoRoute(path: '/traffic/page', builder: (_, s) => TrafficPagePage(path: s.uri.queryParameters['path'] ?? '/', host: s.uri.queryParameters['host'])),
  GoRoute(
    path: '/search/detail',
    builder: (_, s) => SearchDetailPage(dim: s.uri.queryParameters['dim'] ?? 'query', value: s.uri.queryParameters['value'] ?? '', facts: s.uri.queryParameters),
  ),
  GoRoute(path: '/search/insight/:id', builder: (_, s) => InsightPage(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0)),
];
