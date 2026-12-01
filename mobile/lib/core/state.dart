import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/words.dart';
import 'access.dart';
import 'api.dart';
import 'format.dart';
import 'models.dart';
import 'period.dart';

/// Overridden in main() with the loaded instance.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

enum SessionStatus { loading, signedOut, mustChange, signedIn }

class SessionState {
  const SessionState(this.status, {this.boot, this.note});
  final SessionStatus status;
  final Boot? boot;

  /// Why the sign-in screen is showing, when it isn't the first visit ("Please sign in." after a session ended).
  final String? note;
}

/// Who is signed in, and what the app needs to draw (/api/boot). Any "signed out" answer from any screen lands here.
class Session extends Notifier<SessionState> {
  @override
  SessionState build() {
    final api = Api.instance;
    api.onSignedOut = (e) {
      if (state.status == SessionStatus.signedIn) state = SessionState(SessionStatus.signedOut, note: e.message);
    };
    api.onMustChange = () => state = SessionState(SessionStatus.mustChange, boot: state.boot);
    Future.microtask(load);
    return const SessionState(SessionStatus.loading);
  }

  Future<void> load() async {
    try {
      final data = await Api.instance.get('boot') as Map<String, dynamic>;
      Api.instance.csrf = data['csrf'] as String?;
      state = SessionState(SessionStatus.signedIn, boot: Boot(data));
    } on ApiError catch (e) {
      if (e.mustChange) {
        // /api/boot is refused until the temporary password is changed, so the change token comes from auth/me, which
        // stays open (without it, Save and Sign out were refused: "Page out of date", full-app check 2026-12-01).
        try {
          final me = await Api.instance.get('auth/me') as Map<String, dynamic>;
          Api.instance.csrf = me['csrf'] as String?;
        } catch (_) {/* the screen still offers Sign out */}
        state = const SessionState(SessionStatus.mustChange);
      } else if (e.signedOut || e.status == 401) {
        state = const SessionState(SessionStatus.signedOut);
      } else {
        state = SessionState(SessionStatus.signedOut, note: e.message);
      }
    }
  }

  Future<void> signIn(String email, String password) async {
    final data = await Api.instance.post('auth/login', {'email': email, 'password': password}) as Map<String, dynamic>;
    Api.instance.csrf = data['csrf'] as String?;
    final user = User((data['user'] ?? const {}) as Map<String, dynamic>);
    if (user.mustChangePassword) {
      state = const SessionState(SessionStatus.mustChange);
      return;
    }
    await load();
  }

  Future<void> changePassword(String current, String next) async {
    final data = await Api.instance.post('auth/password', {'current': current, 'new': next}) as Map<String, dynamic>;
    Api.instance.csrf = data['csrf'] as String?;
    await load();
  }

  /// "Sign out everywhere", as on the web: the server ends every session this person has.
  Future<void> signOut() async {
    try {
      await Api.instance.post('auth/logout', {});
    } catch (_) {/* signed out already, or offline: forget it here either way */}
    await Api.instance.forget();
    state = const SessionState(SessionStatus.signedOut);
  }

  Future<void> refreshBoot() => load();
}

final sessionProvider = NotifierProvider<Session, SessionState>(Session.new);

final bootProvider = Provider<Boot?>((ref) => ref.watch(sessionProvider).boot);
final accessProvider = Provider<Access>((ref) => Access(ref.watch(bootProvider)));

/// The chosen site: a site id, or null for All sites. Kept on the phone, and reset when it's no longer one of theirs.
class SiteChoice extends Notifier<int?> {
  static const _key = 'site';
  @override
  int? build() {
    final boot = ref.watch(bootProvider);
    final saved = ref.read(prefsProvider).getInt(_key);
    final sites = boot?.sites ?? const <Site>[];
    if (saved != null && sites.any((s) => s.id == saved)) return saved;
    return sites.length == 1 ? sites.first.id : null;
  }

  void set(int? id) {
    state = id;
    final p = ref.read(prefsProvider);
    id == null ? p.remove(_key) : p.setInt(_key, id);
  }
}

final siteProvider = NotifierProvider<SiteChoice, int?>(SiteChoice.new);

final siteHostProvider = Provider<String?>((ref) {
  final id = ref.watch(siteProvider);
  final sites = ref.watch(bootProvider)?.sites ?? const <Site>[];
  for (final s in sites) {
    if (s.id == id) return s.host;
  }
  return null;
});

class PeriodChoice extends Notifier<Period> {
  static const _key = 'range';
  @override
  Period build() => Period.fromJson(ref.read(prefsProvider).getString(_key));
  void set(Period p) {
    state = p;
    ref.read(prefsProvider).setString(_key, p.toJson());
  }
}

final periodProvider = NotifierProvider<PeriodChoice, Period>(PeriodChoice.new);

/// The last day with data for the chosen site (Search Console's last final day), so every screen ends its period on the same day.
final lastDayProvider = Provider<String>((ref) {
  final boot = ref.watch(bootProvider);
  final site = ref.watch(siteProvider);
  final ends = boot?.searchThrough ?? const {};
  final day = ends[site == null ? 'all' : '$site'] as String?;
  return Day.valid(day) ? day! : Day.yesterday();
});

class ThemeChoice extends Notifier<ThemeMode> {
  static const _key = 'theme';
  @override
  ThemeMode build() => switch (ref.read(prefsProvider).getString(_key)) { 'light' => ThemeMode.light, 'dark' => ThemeMode.dark, _ => ThemeMode.system };
  void set(ThemeMode m) {
    state = m;
    ref.read(prefsProvider).setString(_key, m.name);
  }
}

final themeProvider = NotifierProvider<ThemeChoice, ThemeMode>(ThemeChoice.new);

/// English or French, kept on the phone like the web keeps it in the browser (seocc2-lang).
class LangChoice extends Notifier<String> {
  static const _key = 'lang';
  @override
  String build() {
    final l = ref.read(prefsProvider).getString(_key) ?? 'en';
    Words.lang = l;
    return l;
  }

  void set(String l) {
    Words.lang = l;
    state = l;
    ref.read(prefsProvider).setString(_key, l);
  }
}

final langProvider = NotifierProvider<LangChoice, String>(LangChoice.new);

/// Query parts every site-scoped call adds: site_id when one site is picked.
Map<String, Object?> siteQuery(Ref ref) {
  final id = ref.watch(siteProvider);
  return {if (id != null) 'site_id': id};
}

/// The app's one choice of ranking (the web's rank-trends.js RankSource, kept in seocc2-kwb-source): Search Console's
/// average position ('gsc', the default) or our own checks ('checks'). Today and Keywords both read and change it.
class RankSourceChoice extends Notifier<String> {
  static const _key = 'rankSource';
  @override
  String build() => ref.read(prefsProvider).getString(_key) == 'checks' ? 'checks' : 'gsc';
  void set(String v) {
    state = v;
    ref.read(prefsProvider).setString(_key, v);
  }
}

final rankSourceProvider = NotifierProvider<RankSourceChoice, String>(RankSourceChoice.new);
