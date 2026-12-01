import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/common.dart';
import 'api.dart';

/// One GET request, compared by value, so the same question shares one answer.
@immutable
class Req {
  Req(this.path, [Map<String, Object?> query = const {}]) : query = Map.unmodifiable({for (final e in query.entries) if (e.value != null && e.value != '') e.key: e.value});
  final String path;
  final Map<String, Object?> query;
  String get key => '$path?${jsonEncode(Map.fromEntries(query.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))}';
  @override
  bool operator ==(Object other) => other is Req && other.key == key;
  @override
  int get hashCode => key.hashCode;
  @override
  String toString() => key;
}

/// A GET answer kept for 5 minutes after the last screen using it closes (like the web's screen-data.js), so moving between
/// tabs doesn't ask again. Pull-to-refresh or a change calls [reload].
final apiGet = FutureProvider.autoDispose.family<Object?, Req>((ref, req) async {
  final keep = ref.keepAlive();
  Timer? timer;
  ref.onCancel(() => timer = Timer(const Duration(minutes: 5), keep.close));
  ref.onResume(() => timer?.cancel());
  ref.onDispose(() => timer?.cancel());
  return Api.instance.get(req.path, query: req.query);
});

/// Asks again: the screen shows its current answer until the new one arrives.
Future<void> reload(WidgetRef ref, Req req) async {
  ref.invalidate(apiGet(req));
  try {
    await ref.read(apiGet(req).future);
  } catch (_) {/* the screen shows the error itself */}
}

/// Draws an answer: grey blocks while it loads, the server's sentence and Try again if it fails, [data] when it's in.
/// While a reload runs, the last answer stays on screen.
class Loaded extends ConsumerWidget {
  const Loaded(this.req, {super.key, required this.data, this.blocks = 3});
  final Req req;
  final Widget Function(Object? data) data;
  final int blocks;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(apiGet(req));
    return v.when(
      skipLoadingOnReload: true,
      skipLoadingOnRefresh: true,
      data: data,
      loading: () => Loading(blocks: blocks),
      error: (e, _) => Failed(e, onRetry: () => ref.invalidate(apiGet(req))),
    );
  }
}

/// Helpers for server answers (JSON of unknown shape): never throw on a missing key.
///
/// IMPORTANT: Dart extensions don't apply to `dynamic`. Keep answers typed `Object?` (apiGet, Loaded and these getters all
/// are), so `answer.map['rows'].list.first.map['name'].str` works at every step. Never declare a JSON value `dynamic`
/// or `var x = jsonValue as dynamic`: the getters below would silently not run (Map.map would be called instead).
extension Json on Object? {
  Map<String, Object?> get map => this is Map ? (this as Map).cast<String, Object?>() : const {};
  List<Object?> get list => this is List ? (this as List).cast<Object?>() : const [];
  String? get str => this == null ? null : '$this';
  num? get number => this is num ? this as num : (this is String ? num.tryParse(this as String) : null);
  int? get integer => number?.toInt();
  bool get yes => this == true;
}
