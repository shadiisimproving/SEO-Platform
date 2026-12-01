import 'dart:convert';
import 'dart:js_interop';

/// The web app's side of push notifications: calls web/push.js (window.seoccPush).
@JS('seoccPush.state')
external JSString _state();
@JS('seoccPush.subscribe')
external JSPromise<JSString> _subscribe(JSString key);
@JS('seoccPush.current')
external JSPromise<JSString> _current();
@JS('seoccPush.unsubscribe')
external JSPromise<JSString> _unsubscribe();

/// unsupported | needs-home-screen | default | granted | denied | not-set-up
Future<String> pushState() async {
  try {
    return _state().toDart;
  } catch (_) {
    return 'unsupported';
  }
}

/// Asks the phone, then returns what the server needs to keep: {kind: web, endpoint, keys: {p256dh, auth}}.
Future<Map<String, dynamic>> pushSubscribe(String serverKey) async {
  final raw = (await _subscribe(serverKey.toJS).toDart).toDart;
  final sub = jsonDecode(raw) as Map<String, dynamic>;
  return {'kind': 'web', 'endpoint': sub['endpoint'], 'keys': sub['keys']};
}

Future<String> pushEndpoint() async => (await _current().toDart).toDart;
Future<String> pushUnsubscribe() async => (await _unsubscribe().toDart).toDart;
