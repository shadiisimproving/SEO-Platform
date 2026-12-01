import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:path_provider/path_provider.dart';

PersistCookieJar? _jar;

/// On Android the sign-in cookie is kept in the app's private folder, so closing the app doesn't sign out (14 days, as on the web).
Future<void> attachCookies(Dio dio) async {
  final dir = await getApplicationSupportDirectory();
  _jar ??= PersistCookieJar(storage: FileStorage('${dir.path}/cookies/'));
  dio.interceptors.add(CookieManager(_jar!));
}

Future<void> clearCookies() async {
  await _jar?.deleteAll();
}
