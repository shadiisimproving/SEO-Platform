import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../core/state.dart';
import '../features/auth/change_password_screen.dart';
import '../features/auth/sign_in_screen.dart';
import '../i18n/words.dart';
import '../theme/theme.dart';
import 'area_screen.dart';
import 'areas.dart';
import 'extra_routes.dart';
import 'more_screen.dart';
import 'screens.dart';

/// Tells the router to look again when the session changes (signed in, signed out, must change password).
class _SessionListen extends ChangeNotifier {
  _SessionListen(Ref ref) {
    ref.listen(sessionProvider, (_, _) => notifyListeners());
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final listen = _SessionListen(ref);
  String? wanted; // where the person was going before signing in or start-up (a notification, a shared link)
  const gates = {'/starting', '/sign-in', '/change-password'};
  return GoRouter(
    initialLocation: '/today',
    refreshListenable: listen,
    redirect: (context, state) {
      final s = ref.read(sessionProvider).status;
      final at = state.matchedLocation;
      if (s != SessionStatus.signedIn && !gates.contains(at)) wanted = state.uri.toString();
      if (s == SessionStatus.loading) return at == '/starting' ? null : '/starting';
      if (s == SessionStatus.signedOut) return at == '/sign-in' ? null : '/sign-in';
      if (s == SessionStatus.mustChange) return at == '/change-password' ? null : '/change-password';
      if (gates.contains(at)) {
        final go = wanted ?? '/today';
        wanted = null;
        return go;
      }
      return null;
    },
    routes: [
      GoRoute(path: '/starting', builder: (_, _) => const _Starting()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/change-password', builder: (_, _) => const ChangePasswordScreen()),
      ...extraRoutes,
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => _Shell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/today', builder: (_, _) => screenFor(areaById('today').tabs.first))]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/keywords', builder: (_, s) => AreaScreen(area: areaById('keywords'), tabBuilder: screenFor, initialTab: s.uri.queryParameters['tab'], period: false)),
          ]),
          StatefulShellBranch(routes: [GoRoute(path: '/competitors', builder: (_, _) => screenFor(areaById('competitors').tabs.first))]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/work', builder: (_, s) => AreaScreen(area: areaById('work'), tabBuilder: screenFor, initialTab: s.uri.queryParameters['tab'], period: false)),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/more', builder: (_, _) => const MoreScreen(), routes: [
              GoRoute(path: 'settings', builder: (_, _) => screenFor(const AreaTab('settings', 'Settings', 'settings'))),
              GoRoute(
                path: ':area',
                builder: (_, s) => AreaScreen(area: areaById(s.pathParameters['area']!), tabBuilder: screenFor, initialTab: s.uri.queryParameters['tab']),
              ),
            ]),
          ]),
        ],
      ),
    ],
  );
});

class _Starting extends StatelessWidget {
  const _Starting();
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5, color: C.of(context).blue))));
}

/// The bottom bar: Today · Keywords · Competitors · Work · More (the approved mockup).
class _Shell extends ConsumerWidget {
  const _Shell({required this.shell});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = C.of(context);
    final items = [
      (LucideIcons.layoutDashboard, 'Today'),
      (LucideIcons.keyRound, 'Keywords'),
      (LucideIcons.crosshair, 'Competitors'),
      (LucideIcons.squareCheckBig, 'Work'),
      (LucideIcons.menu, 'More'),
    ];
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          onDestinationSelected: (i) => shell.goBranch(i, initialLocation: i == shell.currentIndex),
          destinations: [for (final it in items) NavigationDestination(icon: Icon(it.$1), label: tr(it.$2))],
        ),
      ),
    );
  }
}
