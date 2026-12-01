import 'dart:async';

import 'package:dio/dio.dart';

import 'cookies_stub.dart' if (dart.library.io) 'cookies_io.dart' as cookies;
import 'server.dart';

/// A refusal or failure from the server, in the server's own words (already a sentence a person can read).
class ApiError implements Exception {
  ApiError(this.message, {this.status = 0, this.signedOut = false, this.mustChange = false, this.noAccess = false, this.data = const {}});
  final String message;

  /// The whole refusal as the server sent it (e.g. a clash's current values), beside its sentence.
  final Map<String, Object?> data;
  final int status;
  final bool signedOut;
  final bool mustChange;
  final bool noAccess;
  bool get offline => status == 0;
  @override
  String toString() => message;
}

/// Every call to the server goes through here, as on the web (COMP.api in design/mockups/competitors.js):
/// - the sign-in cookie rides along (browser on the web, a private cookie file on Android);
/// - every change (POST, PUT, PATCH, DELETE) carries the X-CSRF-Token the server handed out at sign-in;
/// - "signed out" and "change your password first" answers reach the session, which shows the right screen;
/// - a 429 from the host's rate limiter is waited out once.
class Api {
  Api._();
  static final Api instance = Api._();

  late Dio _dio;
  String? csrf;
  void Function(ApiError error)? onSignedOut;
  void Function()? onMustChange;
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    _dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 90),
      validateStatus: (_) => true,
      headers: {'Accept': 'application/json'},
    ));
    await cookies.attachCookies(_dio);
    _ready = true;
  }

  String _url(String path) => '${Server.base}/api/${path.startsWith('/') ? path.substring(1) : path}';

  Future<dynamic> get(String path, {Map<String, Object?>? query}) => send('GET', path, query: query);
  Future<dynamic> post(String path, [Object? body]) => send('POST', path, body: body);
  Future<dynamic> put(String path, [Object? body]) => send('PUT', path, body: body);
  Future<dynamic> patch(String path, [Object? body]) => send('PATCH', path, body: body);
  Future<dynamic> delete(String path, {Map<String, Object?>? query}) => send('DELETE', path, query: query);

  /// A file upload (multipart), like the web's FormData calls.
  Future<dynamic> upload(String path, FormData form) => send('POST', path, body: form);

  Future<dynamic> send(String method, String path, {Object? body, Map<String, Object?>? query, bool retried = false}) async {
    await init();
    final q = <String, Object?>{};
    query?.forEach((k, v) {
      if (v != null && v != '') q[k] = v;
    });
    final headers = <String, Object>{};
    if (method != 'GET' && csrf != null) headers['X-CSRF-Token'] = csrf!;
    if (body != null && body is! FormData) headers['Content-Type'] = 'application/json';
    Response<dynamic> reply;
    try {
      reply = await _dio.request(_url(path), data: body, queryParameters: q, options: Options(method: method, headers: headers));
    } on DioException catch (e) {
      throw ApiError(
        e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout
            ? "The server took too long to answer. Try again."
            : "No connection. Check the internet and try again.",
      );
    }
    final status = reply.statusCode ?? 0;
    final data = reply.data;
    final map = data is Map ? data : const {};
    if (status == 429 && !retried) {
      await Future<void>.delayed(const Duration(seconds: 3));
      return send(method, path, body: body, query: query, retried: true);
    }
    if (status >= 200 && status < 300) return data;
    final words = (map['error'] as String?) ?? 'That didn\'t work. Try again.';
    final error = ApiError(words,
        status: status,
        signedOut: map['signed_out'] == true,
        mustChange: map['must_change'] == true,
        noAccess: map['no_access'] == true,
        data: map.cast<String, Object?>());
    if (error.signedOut) onSignedOut?.call(error);
    if (error.mustChange) onMustChange?.call();
    throw error;
  }

  /// A file's bytes (a logo, an export, an attachment), with the same cookie.
  Future<List<int>> bytes(String path, {Map<String, Object?>? query, String method = 'GET', Object? body}) async {
    await init();
    final headers = <String, Object>{};
    if (method != 'GET' && csrf != null) headers['X-CSRF-Token'] = csrf!;
    if (body != null) headers['Content-Type'] = 'application/json';
    final reply = await _dio.request<List<int>>(_url(path), data: body, queryParameters: query, options: Options(method: method, headers: headers, responseType: ResponseType.bytes));
    final status = reply.statusCode ?? 0;
    if (status >= 200 && status < 300) return reply.data ?? const [];
    throw ApiError(status == 401 ? 'Please sign in.' : 'That file didn\'t download.', status: status, signedOut: status == 401);
  }

  /// The full address of an API path (for opening an export in the browser on the web, where the cookie rides along).
  String address(String path, [Map<String, Object?>? query]) {
    final q = query == null || query.isEmpty ? '' : '?${Uri(queryParameters: query.map((k, v) => MapEntry(k, '$v'))).query}';
    return '${_url(path)}$q';
  }

  Future<void> forget() async {
    csrf = null;
    await cookies.clearCookies();
  }
}
