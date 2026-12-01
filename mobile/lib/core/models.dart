/// The signed-in person, as /api/boot and /api/auth/* answer it (seo/accounts/service.py).
class User {
  User(this.raw);
  final Map<String, dynamic> raw;
  int get id => raw['id'] as int;
  String get email => (raw['email'] ?? '') as String;
  String get name => (raw['name'] ?? email) as String;
  bool get isAdmin => raw['role'] == 'admin';
  bool get mustChangePassword => raw['must_change_password'] == true;

  /// null = sees everything (admins, older members); otherwise {sites, sections: {key: view|edit}, spend}.
  Map<String, dynamic>? get access => raw['access'] as Map<String, dynamic>?;
}

class Site {
  Site(this.id, this.host);
  final int id;
  final String host;
}

/// /api/boot: what every screen needs before it draws.
class Boot {
  Boot(this.raw);
  final Map<String, dynamic> raw;
  User get user => User((raw['user'] ?? const {}) as Map<String, dynamic>);
  List<Site> get sites => [for (final s in (raw['sites'] as List? ?? const [])) if (s is Map) Site(s['id'] as int, s['host'] as String)];
  String get today => raw['today'] as String;
  Map<String, Object?> get searchThrough => (raw['search_through'] as Map?)?.cast<String, Object?>() ?? const {};
  List<String> get team => [for (final n in (raw['team'] as List? ?? const [])) '$n'];
  Map<String, Object?> get assignees => (raw['assignees'] as Map?)?.cast<String, Object?>() ?? const {};
  bool get everySite => raw['every_site'] != false;
  bool get summariesOn => raw['summaries_on'] == true;
}
