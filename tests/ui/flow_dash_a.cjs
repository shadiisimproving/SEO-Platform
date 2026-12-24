/* Track A Dashboards (dash-traffic-search.js): Traffic and Search open on their Dashboard tab, each "See all" lands on the
   tab that holds the full table (Queries & pages opens on the right table), no page errors, no sideways scroll at 390 px.
   Run against tests/ui/app_server.py (made-up sites):
     DB_NAME_TEST=test_dash_a_test .venv/bin/python tests/ui/app_server.py --port 8379
     SEOCC_REAL_DEFAULT=1 BASE=http://127.0.0.1:8379 node tests/ui/flow_dash_a.cjs */
const assert = require("assert");
const { open } = require("./pw.cjs");
const BASE = process.env.BASE || "http://127.0.0.1:8379";
const settle = (page) => page.waitForFunction(() => !document.querySelector(".dash-page .dash-wait"), null, { timeout: 30000 }).catch(() => {});

(async () => {
  const { browser, page } = await open({ url: `${BASE}/?new=1&brand=ocean&simple=1#today` });
  const errs = []; page.on("pageerror", (e) => errs.push(e.message));
  await page.waitForSelector('#sidebar [data-area="traffic"]');
  const text = (sel) => page.$eval(sel, (e) => e.textContent.trim());

  // Each area opens on its Dashboard, with its tabs.
  const tabs = () => page.$$eval(".area-tabs .page-tab", (els) => els.map((e) => (e.getAttribute("aria-current") ? "*" : "") + e.textContent.trim()));
  await page.click('#sidebar [data-area="traffic"]');
  await page.waitForFunction(() => location.hash.startsWith("#traffic-dash"));
  await page.waitForSelector('.dash-page[data-dash="traffic"]');
  assert.deepStrictEqual(await tabs(), [], "Traffic is one screen since the menu of 2026-12-24: no tab row");
  await settle(page);
  await page.waitForSelector('.dash-page [data-card="visits"], .dash-page .empty', { timeout: 30000 });
  console.log("traffic blocks:", (await page.$$eval(".dash-page h2, .dash-page h3", (els) => els.map((e) => e.textContent.trim()))).join(" | "));

  await page.click('#sidebar [data-area="search"]');
  await page.waitForFunction(() => location.hash.startsWith("#search-dash"));
  await page.waitForSelector('.dash-page[data-dash="search"]');
  assert.deepStrictEqual(await tabs(), ["*Dashboard", "Queries & pages", "Insights"]);
  await settle(page);
  await page.waitForSelector('.dash-ov-page .dash-top, .dash-ov-page .cb-s', { timeout: 30000 });
  const searchTitles = await page.$$eval(".dash-page h2", (els) => els.map((e) => e.textContent.trim()));
  console.log("search blocks:", searchTitles.join(" | "));
  for (const want of ["Queries", "Pages", "Almost on page 1", "To do first"]) assert.ok(searchTitles.some((x) => x.startsWith(want)), `the ${want} block`);
  await page.waitForSelector('.dash-page [data-card="dash-clicks"]', { timeout: 30000 }); // the Clicks card

  // The chart switch: Impressions, then back.
  if (await page.$('[data-dash-metric="impressions"]')) {
    await page.click('[data-dash-metric="impressions"]'); await page.waitForTimeout(300);
    assert.strictEqual(await page.getAttribute('[data-dash-metric="impressions"]', "aria-pressed"), "true");
    await page.click('[data-dash-metric="clicks"]'); await page.waitForTimeout(200);
  }

  // "See all" lands on the tab, with the right table chosen on Queries & pages.
  const seeAll = async (sel, hash, check) => {
    await page.goto(`${BASE}/?new=1&brand=ocean&simple=1#search-dash`); await page.waitForSelector('.dash-page[data-dash="search"]'); await settle(page);
    await page.click(`${sel} .dash-more`);
    await page.waitForFunction((h) => location.hash.startsWith(h), hash);
    await page.waitForTimeout(800);
    if (check) await check();
  };
  const selectedTab = () => page.getAttribute('.ov-tabs-card [aria-selected="true"]', "data-ov-tab", { timeout: 15000 }).catch(() => null);
  await seeAll(".dash-ov-page", "#overview", async () => assert.strictEqual(await selectedTab(), "page"));
  await seeAll(".dash-ov-opportunities", "#overview", async () => assert.strictEqual(await selectedTab(), "opportunities"));
  await seeAll(".dash-ov-query", "#overview", async () => assert.strictEqual(await selectedTab(), "query"));
  assert.strictEqual(await text("#topbar h1"), "Queries & pages");
  await seeAll(".dash-in-first", "#insights");

  const trafficSeeAll = async (route) => {
    await page.goto(`${BASE}/?new=1&brand=ocean&simple=1#traffic-dash`); await page.waitForSelector('.dash-page[data-dash="traffic"]'); await settle(page);
    const b = await page.$(`.dash-page .dash-more[data-nm-route="${route}"]`);
    if (!b) { console.log(`no See all to ${route} (no GA4 data in the made-up world)`); return; }
    await b.click();
    await page.waitForFunction((r) => location.hash.startsWith(`#${r}`), route);
  };
  await trafficSeeAll("channels");
  await trafficSeeAll("conversions");

  // Phone width: nothing runs off the side.
  await page.setViewportSize({ width: 390, height: 844 });
  for (const route of ["traffic-dash", "search-dash"]) {
    await page.goto(`${BASE}/?new=1&brand=ocean&simple=1#${route}`); await page.waitForSelector(".dash-page"); await settle(page); await page.waitForTimeout(500);
    const wide = await page.evaluate(() => ({ doc: document.documentElement.scrollWidth, main: document.querySelector("#main")?.scrollWidth || 0, w: innerWidth }));
    assert.ok(wide.doc <= wide.w && wide.main <= wide.w, `${route} scrolls sideways at 390: ${JSON.stringify(wide)}`);
  }

  assert.deepStrictEqual(errs, [], `page errors: ${errs.join(" / ")}`);
  console.log("flow_dash_a: ok");
  await browser.close();
})().catch((e) => { console.error(e); process.exit(1); });
