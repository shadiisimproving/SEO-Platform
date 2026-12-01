import 'models.dart';

/// Chosen access on the screens, the same rules as the web's design/mockups/access.js.
/// The server (seo/accounts/access.py) is the real guard; hiding things only keeps the screens honest.
class Access {
  Access(this.boot);
  final Boot? boot;

  static const order = [
    'today', 'channels', 'conversions', 'content', 'overview', 'pages', 'map', 'insights', 'keywords', 'competitors', 'ai',
    'ads', 'tasks', 'notes', 'social', 'backlinks', 'resources', 'health',
  ];

  User? get _user => boot?.user;
  Map<String, dynamic>? get _chosen => (_user != null && !_user!.isAdmin) ? _user!.access : null;
  String? _level(String section) {
    final c = _chosen;
    if (c == null) return 'edit';
    return (c['sections'] as Map?)?[section] as String?;
  }

  bool get limited => _chosen != null;
  bool can(String section) => _chosen == null || section == 'settings' || _level(section) != null;
  bool canEdit(String section) => _chosen == null || _level(section) == 'edit';
  bool canSpend() => _chosen == null || _chosen!['spend'] == true;
  bool everySite() => _chosen == null || (boot?.everySite ?? false);
  bool canAdmin() => _user == null || _user!.isAdmin;
  bool canAny(Iterable<String> sections) => sections.any(can);
  String first() => order.firstWhere(can, orElse: () => 'settings');
}
