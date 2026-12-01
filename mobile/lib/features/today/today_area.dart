import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'notifications_screen.dart';
import 'today_screen.dart';

/// Today + Notifications (the bell's list).
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> todayTabs = {
  'today': () => const TodayScreen(),
};
final List<RouteBase> todayRoutes = [
  GoRoute(path: '/notifications', builder: (_, _) => const NotificationsScreen()),
];
