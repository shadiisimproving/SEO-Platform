{{flutter_js}}
{{flutter_build_config}}

// No Flutter service worker: the app's one worker is push-sw.js (push notifications and opening the right screen),
// registered by push.js. Two workers on /app/ would replace each other.
// Fonts the app doesn't carry (flags, Arabic, Japanese… in keywords and notes) come from Google's font server when a
// screen needs them; the engine itself stays on our own server (--no-web-resources-cdn).
_flutter.loader.load({ config: { fontFallbackBaseUrl: "https://fonts.gstatic.com/s/" } });
