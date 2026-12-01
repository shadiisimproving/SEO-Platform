import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'backlink_page.dart';
import 'backlinks_screen.dart';
import 'gaps_screen.dart';

/// Links: Backlinks, Link gaps.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
/// The add/edit form, CSV import, Filter a backlink CSV and the sheets open from these screens with Navigator, carrying
/// what they need (the links already loaded), so they have no address of their own.
final Map<String, Widget Function()> linksTabs = {
  'backlinks': () => const BacklinksScreen(),
  'gaps': () => const GapsScreen(),
};
final List<RouteBase> linksRoutes = [
  GoRoute(path: '/links/backlink/:id', builder: (_, s) => BacklinkPage(id: int.tryParse(s.pathParameters['id'] ?? '') ?? 0)),
];
