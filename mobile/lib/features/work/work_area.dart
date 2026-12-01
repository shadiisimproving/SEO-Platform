import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'notes/notes_screen.dart';
import 'resources/resources_screen.dart';
import 'social/social_screen.dart';
import 'tasks/tasks_screen.dart';

/// Work: Tasks, Notes, Resources, Social.
/// Tab id → its screen (ids from lib/shell/areas.dart), and this area's own full pages (details, sub-pages).
final Map<String, Widget Function()> workTabs = {
  'tasks': () => const TasksScreen(),
  'notes': () => const NotesScreen(),
  'resources': () => const ResourcesScreen(),
  'social': () => const SocialScreen(),
};

final List<RouteBase> workRoutes = [...tasksRoutes, ...notesRoutes, ...resourcesRoutes, ...socialRoutes];
