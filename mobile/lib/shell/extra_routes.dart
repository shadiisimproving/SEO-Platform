import 'package:go_router/go_router.dart';

import '../widgets/common.dart';

/// Full-screen pages outside the bottom bar (notifications, a keyword's details, a competitor's page…).
/// Each build step adds its own here.
final List<RouteBase> extraRoutes = [
  GoRoute(path: '/notifications', builder: (_, _) => const Empty('Notifications')),
];
