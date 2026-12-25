// Headless browser for driving the screens by hand from a script. Each script gets its own browser,
// so several can run at once without sharing a page. Usage: const { open } = require("./pw.cjs");
// Playwright as installed normally, or else the copy npx keeps, wherever that is on this computer. PLAYWRIGHT_MODULE overrides both.
function findPlaywright() {
  if (process.env.PLAYWRIGHT_MODULE) return require(process.env.PLAYWRIGHT_MODULE);
  try { return require("playwright"); } catch { /* not installed in this project: look in npx's cache */ }
  const fs = require("fs"), os = require("os"), path = require("path");
  const cache = path.join(os.homedir(), ".npm", "_npx");
  for (const entry of fs.existsSync(cache) ? fs.readdirSync(cache) : []) {
    const found = path.join(cache, entry, "node_modules", "playwright");
    if (fs.existsSync(found)) return require(found);
  }
  throw new Error("Playwright isn't installed. Run: npx playwright install chrome, or set PLAYWRIGHT_MODULE.");
}
const { chromium } = findPlaywright();
async function open({ width = 1440, height = 900, url, full = false } = {}) {
  const browser = await chromium.launch({ channel: "chrome", headless: true });
  const context = await browser.newContext({ viewport: { width, height }, acceptDownloads: true });
  // Every flow gets the app's real default: the new menu, the ocean look and the simpler screens. The old design is gone
  // (2026-12-24), so nothing is set in the browser before the page loads. A flow that wants the fuller screens asks with
  // ?simple=0 in its own address, or with open({ full: true }), which sets it before the first page loads (a sign-in page
  // does not read the address). SEOCC_REAL_DEFAULT=1 used to ask for this; it is still accepted and changes nothing.
  if (full) await context.addInitScript(() => { try { if (localStorage.getItem("seocc2-simple") === null) localStorage.setItem("seocc2-simple", "0"); } catch { /* no storage on about:blank */ } });
  const page = await context.newPage();
  const problems = [];
  page.on("pageerror", (e) => problems.push(`pageerror: ${e.message}`));
  page.on("console", (m) => { if (m.type() === "error") problems.push(`console: ${m.text()}`); });
  if (url) await page.goto(url);
  return { browser, context, page, problems };
}
/* Language, Settings and sign out sit in the account menu at the foot of the side menu (since 2026-11-06). Dark mode was
   removed on 2026-12-24, so there is no theme item. menu(page, "lang" | "settings" | "signout") opens it and presses that item. */
async function menu(page, item) {
  const target = { lang: '#popover [data-mock="lang"]', settings: '#popover [data-go="settings"]', signout: "#popover [data-lv-signout]" }[item];
  if (!target) throw new Error(`menu(): no "${item}" in the account menu (lang, settings or signout)`);
  if (!(await page.$("#popover.acct-menu"))) await page.click("#acct-btn");
  await page.click(target);
}
/* Open a screen the way a person does (the menu of 2026-12-24): its area in the side menu, then its tab under the head, or
   for a screen that lives inside another its own switch (Notes and Resources inside Tasks, Check any keyword on Positions).
   nav(page, "insights"), nav(page, "competitors", "gaps"), nav(page, "ai", "visits"), nav(page, "notes").
   A screen with no place in the menu (settings, an old address) is opened by its address. */
async function nav(page, route, part = null) {
  await page.waitForSelector("#sidebar .nav-item[data-area]");
  const where = await page.evaluate(([r, c]) => {
    const hit = (list) => (list || []).some(([, tr, tc]) => tr === r && (tc || null) === (c || null));
    for (const a of window.NEWMENU.AREAS) {
      if (hit(a.tabs)) return { area: a.id, inside: false, alone: a.tabs.length === 1 };
      if (hit(a.inside)) return { area: a.id, inside: true };
    }
    return null;
  }, [route, part]);
  if (!where) { await page.evaluate(([r, c]) => { location.hash = `#${r}${c ? `/${c}` : ""}`; }, [route, part]); await page.waitForTimeout(300); return; }
  const item = `#sidebar .nav-item[data-area="${where.area}"]`;
  if (!(await page.isVisible(item)) && (await page.isVisible("#menu-btn"))) await page.click("#menu-btn"); // a phone: the menu is behind its button
  await page.click(item);
  await page.waitForFunction((id) => document.querySelector("#sidebar [aria-current=page]")?.dataset.area === id, where.area);
  const tab = `[data-nm-route="${route}"]${part ? `[data-nm-comp="${part}"]` : ":not([data-nm-comp])"}`;
  if (where.inside) {
    if (route === "competitors" && part === "check") { await page.waitForSelector("#kw-check-any"); await page.click("#kw-check-any"); } else { await page.waitForSelector(`.work-views ${tab}`); await page.click(`.work-views ${tab}`); }
  } else if (!where.alone && (await page.$(`.area-tabs ${tab}`))) {
    if ((await page.getAttribute(`.area-tabs ${tab}`, "aria-current")) === null) await page.click(`.area-tabs ${tab}`);
  }
  await page.waitForTimeout(300);
}
module.exports = { open, menu, nav };
