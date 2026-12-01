import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Work: Tasks, Notes, Resources, Social.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> workTabs = {};
final List<RouteBase> workRoutes = [];
