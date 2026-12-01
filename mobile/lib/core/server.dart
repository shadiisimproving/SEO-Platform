import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the app's server is.
///
/// On the web (the iPhone home-screen app) the app is served by the site itself at /app/, so the server is the page's
/// own origin. On Android the owner's live site is the default; the sign-in screen lets someone point it elsewhere
/// (a test server), and the choice is kept.
class Server {
  static const live = 'https://seo.my-emails.pro';
  static const _key = 'server';
  static const _fromBuild = String.fromEnvironment('SERVER');

  static String _base = live;
  static String get base => _base;

  static Future<void> load(SharedPreferences prefs) async {
    if (kIsWeb) {
      _base = Uri.base.origin;
    } else {
      // An address saved in the app wins; the build's own (--dart-define SERVER) is only the default.
      _base = prefs.getString(_key) ?? (_fromBuild.isNotEmpty ? _fromBuild : live);
    }
  }

  static Future<void> set(SharedPreferences prefs, String address) async {
    var a = address.trim();
    if (a.endsWith('/')) a = a.substring(0, a.length - 1);
    if (!a.startsWith('http://') && !a.startsWith('https://')) a = 'https://$a';
    _base = a;
    await prefs.setString(_key, a);
  }

  /// Whether the address can be changed in this build (never on the web: the page decides).
  static bool get canChange => !kIsWeb;

  static String get host => Uri.parse(_base).host;
}
