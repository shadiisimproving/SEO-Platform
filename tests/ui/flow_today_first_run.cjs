// The first run, before and after the first read (SEO review fixes, 2026-11-17): no "All clear" with nothing connected
// (dashes and Connect Google), "Connected. Waiting for data" with Refresh data, no "real zero" on AI search, the Search Console property pre-picked for a
// www address. Needs an empty app:
//   DB_NAME_TEST=test_fix_ui_today_test .venv/bin/python tests/ui/app_server.py --port 8292 --empty --slow 0
// Run: BASE=http://127.0.0.1:8292 node tests/ui/flow_today_first_run.cjs [folder for screenshots]
const fs = require("fs");
const { open, menu } = require("./pw.cjs");

const BASE = (process.env.BASE || "http://127.0.0.1:8292").replace(/\/$/, "");
const OUT = process.argv[2] || "";
if (OUT) fs.mkdirSync(OUT, { recursive: true });
const fails = [];
const check = (ok, what, extra = "") => { console.log(`${ok ? "ok  " : "FAIL"} ${what}${extra !== "" ? `  [${String(extra).slice(0, 240)}]` : ""}`); if (!ok) fails.push(what); };
const settle = (page, ms = 1200) => page.waitForTimeout(ms);
const shot = (page, name) => (OUT ? page.screenshot({ path: `${OUT}/${name}.png`, fullPage: true }) : null);
const text = (page) => page.textContent("#page");

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 1000 });
  await page.goto(`${BASE}/#today`); await settle(page, 1500);
  await page.click("#site-switch"); await settle(page, 300);
  await page.click("#popover [data-add-site]"); await page.waitForSelector("#site-form");
  await page.fill("#site-address", "https://www.mine-one.test/");
  await page.click("#site-save"); await settle(page, 2500);
  await page.keyboard.press("Escape"); await settle(page, 400);
  await page.goto(`${BASE}/#today`); await settle(page, 2500);
  let body = await text(page);
  check(!/All clear/.test(body), "nothing connected: no All clear", body.slice(0, 200));
  // The "Not set up yet" badge went with the old layout: the cards show a dash, and the one button is Connect Google.
  const cards = await page.$$eval(".cb-kpi .cb-v b", (e) => e.map((x) => x.textContent.trim()));
  check(cards.length >= 3 && cards.slice(0, 3).every((c) => c === "—"), "the three cards show a dash, not a zero", cards.join(" "));
  check(/Connect Google/.test((await page.textContent(".today-first-act [data-today-connect]").catch(() => "")) || ""), "with Connect Google above the cards");
  check(/GA4: not connected/.test(body) && /Search Console: not connected/.test(body), "and each card says its source is not connected");
  await shot(page, "first-1-today-nothing");

  await page.click(".today-first-act [data-today-connect]"); await page.waitForSelector("#conn-form");
  await page.check('input[name="google-type"][value="robot"]');
  await page.fill("#conn-json", JSON.stringify({ client_email: "robot@team.iam.gserviceaccount.com", private_key: "-----BEGIN KEY-----x", private_key_id: "abcd9999" }));
  await page.click("#conn-test"); await page.waitForFunction(() => /works/.test(document.getElementById("conn-test-result")?.textContent || ""));
  await settle(page, 400);
  const sc = await page.$eval('[data-prop="sc"]', (e) => e.value);
  const ga = await page.$eval('[data-prop="ga4"]', (e) => e.value);
  check(sc === "sc-domain:mine-one.test", "a www address gets its domain property pre-picked", sc);
  check(ga === "111222333", "and its GA4 property by name", ga);
  check(!(await page.$("[data-prop-missing]")), "no red warning when the property is found");
  await shot(page, "first-2-tested");
  await page.click("#conn-save"); await settle(page, 1500);
  check((await page.$$eval(".toast", (t) => t.map((x) => x.textContent))).some((x) => /Fetch my first numbers/.test(x)), "Save offers Fetch my first numbers");
  await page.$$eval(".toast [data-dismiss]", (b) => b.forEach((x) => x.click()));

  for (const lang of ["en", "fr"]) {
    if (lang === "fr") { await menu(page, "lang"); await settle(page, 800); await page.keyboard.press("Escape"); }
    await page.goto(`${BASE}/#today`); await settle(page, 2500);
    body = await text(page);
    check(!/All clear|Rien d'urgent/.test(body), `${lang}: waiting: no All clear`);
    check(lang === "en" ? /Connected\. Waiting for data/.test(body) : /Connecté\. En attente de données/.test(body), `${lang}: the cards say Connected, waiting for data`);
    check(Boolean(await page.$(".today-first-act [data-lv-collect]")), `${lang}: with Refresh data right there`);
    await shot(page, `first-3-today-waiting-${lang}`);
    await page.goto(`${BASE}/#ai`); await settle(page, 2500);
    body = await page.textContent("body");
    check(!/real zero|vrai zéro/.test(body), `${lang}: AI search says no "real zero" before the first read`);
    check(!/Source up to date|sources up to date|Source à jour/.test(body), `${lang}: nor "up to date"`);
    check(lang === "en" ? /Waiting for data|waiting for data/.test(body) : /attente/.test(body), `${lang}: it says waiting`);
    await shot(page, `first-4-ai-waiting-${lang}`);
    await page.setViewportSize({ width: 390, height: 900 }); await settle(page, 800);
    check(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), `${lang}: AI search phone: no sideways scroll`);
    await shot(page, `first-4-ai-waiting-phone-${lang}`);
    await page.goto(`${BASE}/#today`); await settle(page, 2000);
    check(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), `${lang}: Today phone: no sideways scroll`);
    await shot(page, `first-3-today-waiting-phone-${lang}`);
    await page.setViewportSize({ width: 1440, height: 1000 }); await settle(page, 500);
  }
  await page.goto(`${BASE}/#today`); await settle(page, 2000);
  await page.click(".today-first-act [data-lv-collect]");
  await page.waitForFunction(() => !/En attente de données/.test(document.querySelector(".cb-kpis")?.textContent || "x En attente de données"), null, { timeout: 120000 }).catch(() => {});
  await settle(page, 3000);
  body = await text(page);
  const after = await page.$$eval(".cb-kpi .cb-v b", (e) => e.map((x) => x.textContent.trim()));
  check(!/En attente de données/.test(body) && after.slice(0, 3).some((c) => /\d/.test(c)), "after Refresh data the first numbers arrive", after.join(" "));
  await shot(page, "first-5-today-after-read-fr");
  check(!problems.filter((p) => !/Failed to load resource/.test(p)).length, "no page errors", problems.join(" | "));
  await browser.close();
  console.log(fails.length ? `\n${fails.length} failed` : "\nall ok");
  process.exit(fails.length ? 1 : 0);
})();
