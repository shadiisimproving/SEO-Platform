import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Keywords: Positions, Check any keyword, AI Overview watch, keyword details.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> keywordsTabs = {};
final List<RouteBase> keywordsRoutes = [];
