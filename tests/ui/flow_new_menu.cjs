/* The side menu (new-menu.js): nine areas, area tabs, the three Competitors tabs that moved, old addresses, and the old
   design gone for good (2026-12-24): ?new=0, ?brand=0 or another look, and what a browser kept from them change nothing.
   Run against tests/ui/app_server.py: BASE=http://127.0.0.1:8331 node tests/ui/flow_new_menu.cjs */
const assert = require("assert");
const { open } = require("./pw.cjs");
const BASE = process.env.BASE || "http://127.0.0.1:8210";
(async () => {
  const { browser, page } = await open({ url: `${BASE}/` });
  const errs = []; page.on("pageerror", (e) => errs.push(e.message));
  await page.waitForSelector('#sidebar [data-area="today"]');
  const lit = () => page.$eval("#sidebar [aria-current=page]", (e) => e.dataset.area).catch(() => null);
  const tabs = () => page.$$eval(".area-tabs .page-tab", (els) => els.map((e) => (e.getAttribute("aria-current") ? "*" : "") + e.textContent.trim()));
  const areas = await page.$$eval("#sidebar .nav-item[data-area]", (els) => els.map((e) => e.dataset.area));
  assert.deepStrictEqual(areas, ["today", "traffic", "search", "keywords", "pages", "competitors", "links", "ai", "work"]);
  // The owner's menu of 2026-12-24: 19 screens. An area that is one screen has no tab row; Traffic, Keywords and Competitors are one.
  // (AI visits and Questions to win join AI search once Google Analytics is connected and a Clarity file is uploaded.)
  const want = { traffic: [], search: ["*Dashboard", "Queries & pages", "Insights"], keywords: [], pages: ["*Dashboard", "Pages", "Content tracker", "Site map", "Site health"], links: ["*Dashboard", "Backlinks", "Link gaps"], work: ["*Tasks", "Social"], competitors: [] };
  for (const [a, t] of Object.entries(want)) {
    await page.click(`#sidebar [data-area="${a}"]`);
    await page.waitForFunction((x) => document.querySelector("#sidebar [aria-current=page]")?.dataset.area === x, a);
    await page.waitForTimeout(400);
    assert.deepStrictEqual(await tabs(), t, `tabs of ${a}`);
  }
  await page.click('#sidebar [data-area="ai"]'); await page.waitForTimeout(1500);
  assert.deepStrictEqual((await tabs()).slice(0, 2), ["*What AI says", "AI Overviews"], "AI search opens on What AI says, then AI Overviews");
  assert.ok(!(await tabs()).some((x) => /Dashboard|Assistants|Page types|Landing pages|Cited pages/.test(x)), "the old AI tabs are gone");
  // Traffic is one screen, Traffic and leads; the old addresses land on it.
  await page.click('#sidebar [data-area="traffic"]'); await page.waitForTimeout(1500);
  assert.strictEqual(await page.$eval("#topbar h1", (e) => e.textContent.trim()), "Traffic and leads");
  for (const old of ["channels", "conversions"]) {
    await page.goto(`${BASE}/#${old}`); await page.waitForTimeout(1500);
    assert.ok((await page.evaluate(() => location.hash)).startsWith("#traffic-dash"), `#${old} lands on Traffic and leads`);
    assert.strictEqual(await lit(), "traffic");
  }
  // Check any keyword is a button on Positions: Keywords stays lit, with a way back.
  await page.goto(`${BASE}/#keywords-dash`); await page.waitForTimeout(2500);
  assert.ok((await page.evaluate(() => location.hash)).startsWith("#keywords"), "#keywords-dash lands on Positions");
  await page.click("#kw-check-any");
  await page.waitForFunction(() => location.hash.startsWith("#competitors/check"));
  await page.waitForTimeout(1200);
  assert.strictEqual(await lit(), "keywords");
  assert.strictEqual(await page.$eval("#topbar h1", (e) => e.textContent.trim()), "Keywords");
  assert.strictEqual(await page.$$eval(".comp-tabs", (e) => e.length), 0);
  await page.click(".comp-back [data-nm-route]"); await page.waitForTimeout(1200);
  assert.ok((await page.evaluate(() => location.hash)).startsWith("#keywords"), "Back to positions");
  // AI Overview watch is AI search's tab AI Overviews.
  await page.click('#sidebar [data-area="ai"]'); await page.waitForTimeout(800);
  await page.click('.area-tabs [data-nm-comp="ai"]');
  await page.waitForFunction(() => location.hash.startsWith("#competitors/ai"));
  await page.waitForTimeout(1200);
  assert.strictEqual(await lit(), "ai");
  await page.click('#sidebar [data-area="links"]');
  await page.click('.area-tabs [data-nm-comp="gaps"]');
  await page.waitForFunction(() => location.hash.startsWith("#competitors/gaps"));
  await page.waitForTimeout(1200);
  assert.strictEqual(await lit(), "links");
  // Competitors is one screen with no tab row of its own; its old Dashboard address lands on it.
  await page.click('#sidebar [data-area="competitors"]');
  await page.waitForFunction(() => location.hash.startsWith("#competitors/summary"));
  await page.waitForTimeout(1200);
  assert.strictEqual(await page.$$eval(".comp-tabs .page-tab, .comp-tabs .tab", (els) => els.length), 0, "no Competitors tab row");
  await page.goto(`${BASE}/#competitors-dash`); await page.waitForTimeout(1500);
  assert.ok((await page.evaluate(() => location.hash)).startsWith("#competitors/summary"), "#competitors-dash lands on Competitors");
  await page.goto(`${BASE}/#ai-dash`); await page.waitForTimeout(1500);
  assert.ok((await page.evaluate(() => location.hash)).startsWith("#ai"), "#ai-dash lands on What AI says");
  // Tasks holds Notes and Resources: one switch, each view at its own address, Tasks stays the lit tab.
  for (const [view, word] of [["notes", "Notes"], ["resources", "Resources"], ["tasks", "Tasks"]]) {
    await page.goto(`${BASE}/#${view}`); await page.waitForTimeout(1500);
    assert.deepStrictEqual(await tabs(), ["*Tasks", "Social"], `tabs on ${view}`);
    assert.strictEqual(await page.$eval('.work-views [aria-pressed="true"]', (e) => e.textContent.trim()), word);
  }
  await page.click('.work-views [data-nm-route="notes"]'); await page.waitForTimeout(1200);
  assert.ok((await page.evaluate(() => location.hash)).startsWith("#notes"), "the switch opens Notes");
  // An old address opens in its new area.
  await page.goto(`${BASE}/#health/links`); await page.waitForTimeout(2000);
  assert.strictEqual(await lit(), "pages");
  // The look (Cobalt, data-brand ocean) is the only one: Today's number cards pick the big chart, and Do these first sits beside it.
  const design = () => page.evaluate(() => ({ menu: document.documentElement.dataset.newmenu || "", brand: document.documentElement.dataset.brand || "", areas: document.querySelectorAll("#sidebar .nav-item[data-area]").length, oldItems: document.querySelectorAll("#sidebar .nav-item[data-go]").length, cards: document.querySelectorAll(".cb-kpi").length, kept: [localStorage.getItem("seocc-newmenu"), localStorage.getItem("seocc-brand")] }));
  const isNew = async (why) => {
    const d = await design();
    assert.strictEqual(d.menu, "1", `${why}: the menu`); assert.strictEqual(d.brand, "ocean", `${why}: the look`);
    assert.strictEqual(d.areas, 9, `${why}: nine areas`); assert.strictEqual(d.oldItems, 0, `${why}: no old menu item`);
    assert.ok(d.cards >= 3, `${why}: Today's number cards`); assert.deepStrictEqual(d.kept, [null, null], `${why}: nothing kept in the browser`);
  };
  await page.goto(`${BASE}/#today`); await page.waitForSelector(".cb-kpi"); await page.waitForTimeout(1500);
  await isNew("the default");
  assert.ok(await page.$("#cb-hero .cb-plot svg rect"), "the big chart has bars");
  assert.ok(await page.$("#cb-todo"), "Do these first is drawn");
  await page.click('[data-cb-metric="visits"]'); await page.waitForTimeout(300);
  assert.match(await page.$eval("#cb-hero h2", (e) => e.textContent), /Visits/);
  assert.strictEqual(await page.$eval('[data-cb-metric="visits"]', (e) => e.getAttribute("aria-pressed")), "true");
  // The old switches are dead: each address that used to turn the old design or another look on opens the same app.
  for (const q of ["new=0", "brand=0", "new=0&brand=0", "brand=navy", "brand=midnight", "brand=graphite", "brand=ink", "new=1&brand=ocean"]) {
    await page.goto("about:blank"); await page.goto(`${BASE}/?${q}#today`); await page.waitForSelector(".cb-kpi"); await page.waitForTimeout(600);
    await isNew(`?${q}`);
  }
  // What a browser kept from the old switch is forgotten on the next load, and changes nothing.
  await page.evaluate(() => { localStorage.setItem("seocc-newmenu", "0"); localStorage.setItem("seocc-brand", "0"); });
  await page.reload(); await page.waitForSelector(".cb-kpi"); await page.waitForTimeout(600);
  await isNew("seocc-newmenu = 0 and seocc-brand = 0 kept");
  await page.evaluate(() => { localStorage.setItem("seocc-brand", "navy"); });
  await page.reload(); await page.waitForSelector(".cb-kpi"); await page.waitForTimeout(600);
  await isNew("seocc-brand = navy kept");
  // The account menu has no way back and no dark mode: Settings, the language, and nothing about the design.
  await page.click("#acct-btn"); await page.waitForSelector("#popover.acct-menu");
  assert.strictEqual(await page.$$eval("#popover [data-design], #popover [data-mock=theme]", (e) => e.length), 0, "no design or theme item in the account menu");
  assert.ok(await page.$('#popover [data-go="settings"]'), "Settings is in the account menu");
  assert.ok(await page.$('#popover [data-mock="lang"]'), "the language is in the account menu");
  assert.doesNotMatch(await page.$eval("#popover", (e) => e.textContent), /old design|new design|Dark|Light/i);
  await page.keyboard.press("Escape");
  // The old looks' stylesheet is gone with them.
  assert.strictEqual(await page.$$eval('link[href*="brand-looks"]', (e) => e.length), 0, "brand-looks.css is not loaded");
  // Competitors keeps no tab row of its own, whatever the address asks.
  await page.goto(`${BASE}/?new=0#competitors/summary?site=site-one.example`); await page.waitForTimeout(2500);
  assert.strictEqual(await page.$$eval("#sidebar .nav-item[data-area]", (e) => e.length), 9);
  assert.strictEqual((await page.$$eval(".comp-tabs .page-tab, .comp-tabs .tab", (els) => els.length)), 0);
  assert.deepStrictEqual(errs, []);
  console.log("flow_new_menu: all checks passed");
  await browser.close();
})().catch((e) => { console.error(e); process.exit(1); });
