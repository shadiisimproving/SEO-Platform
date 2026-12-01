#!/bin/sh
# Builds the phone app for the web (the iPhone's home-screen app) into design/mockups/app/, served by the site at /app/.
#
# Then it keeps only what a phone loads: the JavaScript build uses canvaskit/canvaskit.wasm (Safari) or
# canvaskit/chromium/ (Chrome on Android), never the skwasm, wimp or webparagraph engines, and never the .symbols files
# (debug names). Big files also get a .gz twin, so the server sends them packed without squeezing 3-7 MB on every visit
# (seo/web/__init__.py phone_app_file).
set -eu
cd "$(dirname "$0")/.."
OUT=../design/mockups/app
flutter build web --release --base-href /app/ --no-web-resources-cdn -o "$OUT"
cd "$OUT"
find canvaskit -name '*.symbols' -delete
rm -f canvaskit/skwasm* canvaskit/wimp*
rm -rf canvaskit/webparagraph
rm -f flutter.js.map
for f in main.dart.js flutter.js flutter_bootstrap.js canvaskit/canvaskit.js canvaskit/canvaskit.wasm canvaskit/chromium/canvaskit.js canvaskit/chromium/canvaskit.wasm assets/NOTICES assets/FontManifest.json assets/AssetManifest.bin.json assets/assets/i18n/fr.json; do
  [ -f "$f" ] && gzip -9 -k -f "$f"
done
find assets/fonts assets/packages assets/assets/fonts -name '*.ttf' -o -name '*.otf' 2>/dev/null | while read -r f; do gzip -9 -k -f "$f"; done
du -sh .
