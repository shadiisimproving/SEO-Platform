/* Track C dashboards (dash-market.js): Competitors, Links and AI search open on their Dashboard tab, each "See all" lands on
   the tab that holds the list, AI search's own tabs are the area's tabs (no inner tab row), no sideways scroll at 390 px,
   no page errors. Run against tests/ui/app_server.py with the app's real default (new menu, Ocean, simpler screens):
     DB_NAME_TEST=<db>_test .venv/bin/python tests/ui/app_server.py --port 8331
     SEOCC_REAL_DEFAULT=1 BASE=http://127.0.0.1:8331 node tests/ui/flow_dash_c.cjs */
const assert = require("assert");
const { open } = require("./pw.cjs");
const BASE = process.env.BASE || "http://127.0.0.1:8331";
const DASH = { competitors: "competitors-dash", links: "links-dash", ai: "ai-dash" };

(async () => {
  const { browser, page } = await open({ url: `${BASE}/#today` });
  const errs = [];
  page.on("pageerror", (e) => errs.push(e.message));
  const tabs = () => page.$$eval(".area-tabs .page-tab", (els) => els.map((e) => (e.getAttribute("aria-current") ? "*" : "") + e.textContent.trim()));
  const lit = () => page.$eval("#sidebar [aria-current=page]", (e) => e.dataset.area).catch(() => null);
  const dash = async (route) => {
    await page.goto(`${BASE}/#${route}`);
    await page.waitForSelector(".dash-page .cb-card", { timeout: 15000 });
    await page.waitForFunction(() => !document.querySelector(".dash-page .dash-wait"), null, { timeout: 15000 }).catch(() => {});
    await page.waitForTimeout(300);
  };
  const hashIs = (start) => page.waitForFunction((s) => location.hash.startsWith(s), start, { timeout: 10000 });

  // 1. Each area opens on its Dashboard (the side menu's item) and lights its area.
  for (const area of Object.keys(DASH)) {
    await page.goto(`${BASE}/#today`);
    await page.waitForSelector(`#sidebar [data-area="${area}"]`);
    await page.click(`#sidebar [data-area="${area}"]`);
    await hashIs(`#${DASH[area]}`);
    await page.waitForSelector(".dash-page .cb-card");
    assert.strictEqual((await tabs())[0], "*Dashboard", `${area} opens on Dashboard`);
    assert.strictEqual(await lit(), area);
  }
  assert.deepStrictEqual((await tabs()).slice(0, 7), ["*Dashboard", "What AI says", "Assistants", "Page types", "Landing pages", "Cited pages", "Questions to win"], "AI search's tabs are the area's tabs");

  // 2. Competitors: See all opens Competitors on the part that holds the list.
  for (const [low, panel] of [["moves", "#cs-moves"], ["keywords", "#cs-keywords"], ["links", "#cs-links"]]) {
    await dash(DASH.competitors);
    const btn = await page.$(`[data-dm-comp="${low}"]`);
    if (!btn) continue; // no competitors: the dashboard is one message
    await btn.click();
    await hashIs("#competitors/summary");
    await page.waitForSelector(`${panel}:not([hidden])`, { timeout: 10000 });
    assert.strictEqual(await lit(), "competitors");
  }
  await dash(DASH.competitors);
  if (await page.$(".dm-rival")) {
    await page.click(".dm-rival");
    await hashIs("#competitors/list/");
    await dash(DASH.competitors);
  }
  const pairs = await page.$('[data-dm-hash^="#competitors/pairs"]');
  if (pairs) { await pairs.click(); await hashIs("#competitors/pairs"); }

  // 3. Links: See all opens Backlinks (Lost, or every link) and Link gaps, which keeps Links lit.
  await dash(DASH.links);
  await page.click('[data-dm-bl="lost"]');
  await hashIs("#backlinks");
  assert.strictEqual(await lit(), "links");
  await dash(DASH.links);
  await page.click('.dm-kpis6 [data-dm-bl="all"]');
  await hashIs("#backlinks");
  await dash(DASH.links);
  const gaps = await page.$('[data-dm-hash^="#competitors/gaps"]');
  if (gaps) {
    await gaps.click();
    await hashIs("#competitors/gaps");
    await page.waitForTimeout(800);
    assert.strictEqual(await lit(), "links");
  }

  // 4. AI search: See all opens that tab; the screen shows its content, not its own tab row; the area row marks it.
  for (const [tab, word] of [["assistants", "Assistants"], ["pages", "Landing pages"], ["questions", "Questions to win"], ["brand", "What AI says"]]) {
    await dash(DASH.ai);
    const btn = await page.$(`.dash-page [data-nm-route="ai"][data-nm-comp="${tab}"]`);
    assert.ok(btn, `See all for ${tab}`);
    await btn.click();
    await hashIs("#ai");
    await page.waitForSelector(".ai-tabs-area", { timeout: 15000 });
    assert.ok((await tabs()).includes(`*${word}`), `${word} is the tab marked: ${await tabs()}`);
    assert.strictEqual(await page.$$eval(".ai-tabs-card [role=tablist]", (e) => e.length), 0, "no inner tab row");
    assert.ok((await page.$eval(".ai-tab-title", (e) => e.textContent.trim())).startsWith(word));
    if (tab !== "brand") assert.ok((await page.evaluate(() => location.hash)).includes(`tab=${tab}`), "the address names the tab");
  }
  // The area row itself moves between the AI tabs, and an address opens its tab.
  await page.click('.area-tabs [data-nm-comp="cited"]');
  await page.waitForFunction(() => document.querySelector(".area-tabs [aria-current]")?.textContent.trim() === "Cited pages");
  await page.goto(`${BASE}/#ai?tab=types`);
  await page.waitForSelector(".ai-tabs-area");
  assert.ok((await tabs()).includes("*Page types"));
  // No report uploaded here: no Google AI report tab.
  assert.ok(!(await tabs()).some((x) => x.includes("Google AI report")));

  // 5. A phone: no sideways scroll on any of the three.
  await page.setViewportSize({ width: 390, height: 844 });
  for (const route of Object.values(DASH)) {
    await dash(route);
    const over = await page.evaluate(() => { const m = document.querySelector("#main"); return Math.max(document.documentElement.scrollWidth - innerWidth, m ? m.scrollWidth - m.clientWidth : 0); });
    assert.ok(over <= 0, `${route} scrolls sideways by ${over}px at 390`);
  }

  assert.deepStrictEqual(errs, [], `page errors: ${errs.join(" | ")}`);
  await browser.close();
  console.log("flow_dash_c: ok");
})().catch((err) => { console.error(err); process.exit(1); });
