{{flutter_js}}
{{flutter_build_config}}

// No Flutter service worker: the app's one worker is push-sw.js (push notifications and opening the right screen),
// registered by push.js. Two workers on /app/ would replace each other.
_flutter.loader.load();
