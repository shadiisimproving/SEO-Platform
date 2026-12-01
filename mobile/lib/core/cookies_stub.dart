import 'package:dio/dio.dart';

/// On the web the browser keeps the sign-in cookie itself (same site), so there is nothing to add.
Future<void> attachCookies(Dio dio) async {}

Future<void> clearCookies() async {}
