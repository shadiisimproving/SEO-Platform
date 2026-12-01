/// The Android app's side of push notifications (Firebase Cloud Messaging). Until the Firebase project's settings are
/// built in (--dart-define FIREBASE_*), push says "not set up yet" on Android; everything else works.
const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

Future<String> pushState() async => _projectId.isEmpty ? 'not-set-up' : 'default';

Future<Map<String, dynamic>> pushSubscribe(String serverKey) async => throw UnsupportedError('not-set-up');

Future<String> pushEndpoint() async => '';
Future<String> pushUnsubscribe() async => '';
