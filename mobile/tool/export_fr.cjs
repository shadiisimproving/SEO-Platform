// Exports the web app's French words (window.FR, filled by design/mockups/*.js as they load) to assets/i18n/fr.json, so the
// phone app says exactly what the web says. Also takes login.js's own small list.
// Run against a signed-in test server:
//   DB_NAME_TEST=test_newmenu_test .venv/bin/python tests/ui/app_server.py --port 8291 --login
//   node mobile/tool/export_fr.cjs http://127.0.0.1:8291
const fs = require("fs"), path = require("path"), os = require("os");
function findPlaywright() {
  try { return require("playwright"); } catch { /* look in npx's cache */ }
  const cache = path.join(os.homedir(), ".npm", "_npx");
  for (const e of fs.existsSync(cache) ? fs.readdirSync(cache) : []) { const f = path.join(cache, e, "node_modules", "playwright"); if (fs.existsSync(f)) return require(f); }
  throw new Error("Playwright isn't installed.");
}
(async () => {
  const BASE = (process.argv[2] || "http://127.0.0.1:8291").replace(/\/$/, "");
  const { chromium } = findPlaywright();
  const browser = await chromium.launch({ channel: "chrome" });
  const page = await browser.newPage();
  await page.goto(BASE + "/login");
  await page.fill("#email", "admin@example.com");
  await page.fill("#password", "demo-password-1");
  await page.keyboard.press("Enter");
  await page.waitForURL((u) => !String(u).includes("login"), { timeout: 20000 });
  await page.waitForTimeout(2500);
  const fr = await page.evaluate(() => window.FR || {});
  // login.js: "English", "French" pairs in its own list
  const login = fs.readFileSync(path.join(__dirname, "../../design/mockups/login.js"), "utf8");
  const pairs = [...login.matchAll(/"((?:[^"\\]|\\.)+)"\s*:\s*"((?:[^"\\]|\\.)+)"/g)];
  for (const [, en, f] of pairs) if (!fr[en]) fr[JSON.parse(`"${en}"`)] = JSON.parse(`"${f}"`);
  const extra = JSON.parse(fs.readFileSync(path.join(__dirname, "fr_app_only.json"), "utf8"));
  // Each area's own phone-only words (tool/fr/<area>.json), written by whoever builds that area.
  for (const f of fs.readdirSync(path.join(__dirname, "fr")).filter((n) => n.endsWith(".json"))) Object.assign(extra, JSON.parse(fs.readFileSync(path.join(__dirname, "fr", f), "utf8")), { ...extra });
  for (const [en, f] of Object.entries(extra)) if (!fr[en]) fr[en] = f; // words only the phone app has (its own sheets and buttons)
  const out = path.join(__dirname, "../assets/i18n/fr.json");
  fs.writeFileSync(out, JSON.stringify(fr, Object.keys(fr).sort(), 0));
  console.log(`${Object.keys(fr).length} French words → ${out}`);
  await browser.close();
})().catch((e) => { console.error(e); process.exit(1); });
