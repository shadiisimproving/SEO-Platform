import 'dart:async';

import 'api.dart';

/// Follows a long job on the server (a refresh run, a crawl, an audit, a scan, an AI run, a transcript batch), the same
/// timing as the web's COMP.poll: every 2.5 s at first, slowing to every 30 s, giving up after 15 minutes.
///
///   await for (final job in poll('refresh/runs/12', done: (j) => j['status'] != 'running')) { setState(() => run = job); }
Stream<Map<String, dynamic>> poll(
  String path, {
  required bool Function(Map<String, dynamic> answer) done,
  Map<String, Object?>? query,
  Duration first = const Duration(milliseconds: 2500),
  Duration slowest = const Duration(seconds: 30),
  Duration most = const Duration(minutes: 15),
}) async* {
  final started = DateTime.now();
  var wait = first;
  while (true) {
    final answer = await Api.instance.get(path, query: query);
    final map = answer is Map ? answer.cast<String, dynamic>() : <String, dynamic>{};
    yield map;
    if (done(map)) return;
    if (DateTime.now().difference(started) > most) {
      throw ApiError('Still running after 15 minutes. It goes on in the background; look again later.');
    }
    await Future<void>.delayed(wait);
    wait = Duration(milliseconds: (wait.inMilliseconds * 1.4).clamp(first.inMilliseconds, slowest.inMilliseconds).round());
  }
}
