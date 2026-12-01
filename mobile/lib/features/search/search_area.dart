import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Traffic (Channels, Leads) and Search (Overview, Insights).
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> searchTabs = {};
final List<RouteBase> searchRoutes = [];
