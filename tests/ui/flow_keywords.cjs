// Keywords and Refresh on the real app, the way a person uses them, with screenshots to look at.
// Needs a fresh one (it signs in as the admin): DB_NAME_TEST=seo_cc_refresh_test .venv/bin/python tests/ui/keywords_server.py --port 8222 --login
// The server's rank tools are fakes of the three the app has: Semscraper (paid on every search, so unused until its paid use
// is on), SerpApi (250 free searches) and the browser on this Mac (searches from AE), on Google and Bing.
// Run: node tests/ui/flow_keywords.cjs <folder for screenshots> http://127.0.0.1:8222/
const { open } = require("./pw.cjs");
const out = process.argv[2] || "/tmp";
const BASE = process.argv[3] || "http://127.0.0.1:8222/";
const note = (...a) => console.log(...a);
const fails = [];
const check = (ok, what) => { note(ok ? "ok  " : "FAIL", what); if (!ok) fails.push(what); };
const shot = (page, name) => page.screenshot({ path: `${out}/${name}.png`, fullPage: false });
const settle = (page, ms = 500) => page.waitForTimeout(ms);
(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 900 });
  page.on("response", (r) => { if (r.status() >= 400 && !r.url().endsWith("/api/auth/me")) note(`   ${r.status()} ${r.request().method()} ${r.url().replace(BASE, "")}`); });
  await page.goto(`${BASE}login`); await page.fill("#email", "admin@example.com"); await page.fill("#password", "demo-password-1"); await page.click("#go");
  // Leaving the login page before its sign-in answers lands on the login page again: wait for it to move on, however long a busy Mac takes.
  await page.waitForURL((u) => !u.pathname.endsWith("/login"), { timeout: 20000 });
  await page.goto(`${BASE}#keywords`); await page.waitForSelector("#kw-table", { timeout: 15000 }); await settle(page);
  await shot(page, "01-list");
  const bodyText = await page.textContent("#page");
  check(!/coût de la vie|visa séville|titre de séjour/.test(bodyText), "no sample keyword on the real screen");
  check((await page.$$("#kw-table tbody tr")).length >= 10, "real rows show");
  check(/our checks/.test(bodyText), "the Top 10 tile says its source");
  check(await page.$("#period") === null, "no period picker that wouldn't do anything");

  // Each engine tab, and the views
  // An engine nothing was checked on has no tab and no name on the screen (owner, 2026-11-24); with Google alone, no tabs at all.
  const tabsNow = await page.$$eval("[data-engine]", (els) => els.map((el) => el.dataset.engine));
  note("   engine tabs:", tabsNow.join(",") || "none");
  check(!tabsNow.includes("bing"), "Bing, never checked here, has no tab");
  check(!/\bBing\b/.test(await page.locator("#page").innerText()), "and isn't named anywhere on the screen");
  check(tabsNow.length === 0 || tabsNow.includes("all"), "All engines only shows with a second engine");
  for (const id of tabsNow) { await page.click(`[data-engine="${id}"]`); await settle(page, 200); if (id === "all") await shot(page, `02-engine-${id}`); }
  if (tabsNow.includes("google")) { await page.click('[data-engine="google"]'); await settle(page, 200); }
  await page.click('[data-view="bucket"]'); await settle(page, 200); await shot(page, "03-bucket");
  await page.click('[data-view="queries"]'); await settle(page, 300); await shot(page, "04-queries");
  { const stored = await page.evaluate(async () => (await (await fetch("api/rankings/queries?engine=google")).json()).rows || []);
    const words = await page.textContent("#page");
    check(stored.length ? stored.every((row) => words.includes(row.query)) : /No Search Console data yet/.test(words), "Queries shows exactly what's stored, or says why it's empty"); }
  await page.click('[data-view="positions"]'); await settle(page, 200);
  for (const f of ["top3", "top10", "up", "down", "none", "cited", "two", "all"]) { await page.click(`[data-filter="${f}"]`); await settle(page, 80); }
  await page.click('[data-sort="pos"]'); await settle(page, 80); await page.click('[data-sort="chg"]'); await settle(page, 80); await page.click('[data-sort="k"]'); await settle(page, 80);
  // Compact rows sits inside Filter.
  await page.click("#kw-filter"); await settle(page, 200);
  await page.click("#density"); await settle(page, 80); await page.click("#density"); await settle(page, 80);
  await page.click("#kw-filter-close"); await settle(page, 200);

  // The panel, with Esc
  await page.click("[data-kwr-open]"); await page.waitForSelector("#tool-table", { timeout: 8000 }); await settle(page, 400);
  await shot(page, "05-panel");
  await page.evaluate(() => { document.querySelector("#panel .panel-body").scrollTop = 99999; }); await settle(page, 200); await shot(page, "06-panel-end");
  await page.keyboard.press("Escape"); await settle(page, 300);
  check(await page.$("#panel") === null, "Esc closes the panel");

  // Refresh: dialog, change options, cancel, open again, double click on Confirm
  await page.click("#kwr-refresh"); await page.waitForSelector("#kwr-summary p", { timeout: 8000 }); await settle(page, 400);
  await shot(page, "07-dialog");
  const leftOut = await page.textContent("#kwr-summary");
  note("   summary:", leftOut.replace(/\s+/g, " ").slice(0, 200));
  await page.selectOption("#kwr-depth", "20"); await settle(page, 400); await shot(page, "08-dialog-depth20");
  await page.click('[data-kwr-mode="pick"]'); await settle(page, 300); await shot(page, "09-dialog-pick");
  const ticked = await page.evaluate(() => [...document.querySelectorAll("[data-kwr-tool]:checked")].map((x) => x.dataset.kwrTool));
  check(ticked.length > 0, `Choose tools opens with Automatic's tools ticked (${ticked.join(", ")})`);
  const autoLabel = await page.textContent("#kwr-confirm");
  for (const name of ticked) await page.click(`[data-kwr-tool="${name}"]`);
  await settle(page, 300); await shot(page, "09b-dialog-pick-none");
  check(await page.evaluate(() => document.querySelector("#kwr-confirm").disabled), "Choose tools with nothing ticked can't be confirmed");
  const noneLabel = (await page.textContent("#kwr-confirm")).trim();
  check(!/\d/.test(noneLabel), `with nothing ticked the button names no count (was "${autoLabel.trim()}", now "${noneLabel}")`);
  await page.click('[data-kwr-mode="auto"]'); await settle(page, 300);
  await page.keyboard.press("Escape"); await settle(page, 200);
  check(!(await page.$eval("#dlg", (d) => d.open)), "Esc closes the dialog");
  const toolsNow = () => page.evaluate(async () => { const list = (await (await fetch("api/tools")).json()).tools; const of = (n) => list.find((t) => t.name === n) || {}; return { serp: of("SerpApi").left, sem: of("Semscraper").free_serps_left, semPaid: of("Semscraper").paid_on }; });
  const before = await toolsNow();
  await page.click("#kwr-refresh"); await page.waitForSelector("#kwr-recent", { timeout: 8000 }); await page.check("#kwr-recent"); await page.waitForFunction(() => { const b = document.querySelector("#kwr-confirm"); return b && !b.disabled; }, null, { timeout: 8000 });
  check(await page.evaluate(() => document.activeElement?.id === "kwr-recent"), "ticking Check them again keeps the keyboard there");
  await page.dblclick("#kwr-confirm"); await page.waitForSelector("#tray", { timeout: 8000 }); await settle(page, 700);
  await shot(page, "10-tray-running");
  check(!(await page.isDisabled("#kwr-refresh")), "Refresh can be pressed again while one runs (another keyword, Check deeper)");
  const runs = await page.evaluate(async () => (await (await fetch("api/refresh/runs")).json()).runs.length);
  check(runs === 1, `a double click makes one run (saw ${runs})`);
  await page.waitForFunction(() => /saved|enregistr/.test(document.querySelector("#tray .top")?.textContent || ""), null, { timeout: 60000 });
  await settle(page, 800); await shot(page, "11-tray-finished");
  note("   tray:", (await page.textContent("#tray")).replace(/\s+/g, " "));
  const after = await toolsNow();
  note("   SerpApi left:", before.serp, "->", after.serp, " Semscraper free left:", before.sem, "->", after.sem);
  // Semscraper is first in Google's order, but it is paid on every search: with its paid use off it isn't touched, and
  // SerpApi, the next tool, does the run on its free searches.
  check(before.semPaid === false && after.sem === before.sem, `with its paid use off, Semscraper isn't used (${before.sem} -> ${after.sem})`);
  check(after.serp < before.serp, `SerpApi does the run on its free searches (${before.serp} -> ${after.serp})`);
  await settle(page, 600); await shot(page, "12-after-refresh");

  // The order moving on: with Semscraper's paid use switched on, it leads on Google. A row now read by another tool says
  // "tool changed".
  await page.evaluate(() => window.COMP.api("PUT", "tools/Semscraper/paid", { on: true }));
  await page.goto(`${BASE}?p=1#keywords`); await page.waitForSelector("#kw-table", { timeout: 15000 }); await settle(page, 600); // the screen reads the tools again
  await page.click("#kwr-refresh"); await page.waitForSelector("#kwr-recent", { timeout: 8000 }); await page.check("#kwr-recent"); await page.waitForFunction(() => { const b = document.querySelector("#kwr-confirm"); return b && !b.disabled; }, null, { timeout: 8000 });
  // Paid use is allowed twice: once for the tool in Settings (above), once for this Refresh, here.
  if (!(await page.isChecked("#kwr-paid"))) { await page.check("#kwr-paid"); await settle(page, 600); }
  await page.waitForFunction(() => { const b = document.querySelector("#kwr-confirm"); return b && !b.disabled; }, null, { timeout: 8000 });
  check(/Semscraper/.test(await page.textContent("#dlg")) && /€/.test(await page.textContent("#kwr-confirm")), `the dialog names Semscraper, with its price in euros on the button, before anything is searched (${(await page.textContent("#kwr-confirm")).trim()})`);
  await shot(page, "12a-dialog-semscraper");
  await page.click("#kwr-confirm"); await page.waitForSelector("#tray", { timeout: 8000 }); await settle(page, 700);
  await page.waitForFunction(async () => !(await (await fetch("api/refresh/runs")).json()).runs.length, null, { timeout: 90000, polling: 1000 }); // this run, not the last one's tray
  await page.waitForFunction(() => /saved|enregistr/.test(document.querySelector("#tray .top")?.textContent || ""), null, { timeout: 30000 });
  await settle(page, 800); await shot(page, "12b-after-order-moved");
  note("   tray:", (await page.textContent("#tray")).replace(/\s+/g, " "));
  const spent = await toolsNow();
  note("   Semscraper free left:", after.sem, "->", spent.sem, " SerpApi left:", after.serp, "->", spent.serp);
  check(spent.sem < after.sem && spent.serp === after.serp, `with its paid use on, Semscraper leads and SerpApi rests (Semscraper ${after.sem} -> ${spent.sem}, SerpApi ${after.serp} -> ${spent.serp})`);
  const changed = await page.$$eval("#kw-table .second", (els) => els.map((e) => e.textContent).filter((x) => x.includes("tool changed")).length);
  check(changed > 0, `a tool switch shows "tool changed" (${changed} rows)`);
  await page.evaluate(() => window.COMP.api("PUT", "tools/Semscraper/paid", { on: false }));
  await page.goto(`${BASE}?p=2#keywords`); await page.waitForSelector("#kw-table", { timeout: 15000 }); await settle(page, 600);

  // Recheck with another tool from the panel
  await page.click("[data-kwr-open]"); await page.waitForSelector("#tool-table [data-kwr-check]", { timeout: 8000 }); await settle(page, 300);
  const tools = await page.$$eval("#tool-table [data-kwr-check]", (b) => b.map((x) => x.dataset.kwrCheck));
  note("   panel tools:", tools.join(", "));
  await page.click('#tool-table [data-kwr-check="Browser on this Mac"]'); await settle(page, 300);
  await page.waitForFunction(() => /saved|enregistr/.test(document.querySelector("#tray .top")?.textContent || ""), null, { timeout: 30000 }); await settle(page, 900);
  await shot(page, "13-panel-after-browser");
  check(/AE|Emirats|Emirates/.test(await page.textContent("#panel")), "the browser's result stays on its own line, by location");
  const browserRow = await page.$$eval("#tool-table tr", (rows) => rows.map((r) => r.textContent).find((x) => x.includes("Browser")));
  check(/Another location/.test(browserRow) && !/never/.test(browserRow), "the tool row doesn't say never for a tool that just checked from elsewhere");
  // Semscraper, its paid use off again: its button says why nothing was searched, and spends nothing.
  const semBefore = (await toolsNow()).sem;
  await page.click('#tool-table [data-kwr-check="Semscraper"]'); await settle(page, 700);
  check(/costs money on every search/.test(await page.textContent("#toasts")) && (await toolsNow()).sem === semBefore, "Semscraper with its paid use off says why it didn't search, and spends nothing");
  await page.keyboard.press("Escape"); await settle(page, 300);
  check(await page.$("#kw-table tr.open") === null || (await page.$$eval("#kw-table tr.open", (r) => r.length)) === 0, "no row stays highlighted once the panel closes");
  await page.goto(`${BASE}?z=1#keywords`); await page.waitForSelector("#kw-table", { timeout: 15000 }); await settle(page, 400);
  check(!/No Refresh yet/.test(await page.textContent("#topbar")), "the last Refresh shows");

  // Selection, and Add keywords with a hurried mistake
  await page.click("[data-kwr-select]"); await settle(page, 200); await shot(page, "14-selection");
  await page.click("#kwr-sel-clear"); await settle(page, 150);
  await page.click("#kwr-add"); await settle(page, 300);
  await page.click("#kwr-add-save"); await settle(page, 200); await shot(page, "15-add-empty-error");
  check(/Add a keyword or choose a file/.test(await page.textContent("#panel")), "an empty Add says what's missing");
  await page.fill("#kwr-add-text", "coffee from the fake tool\nnew keyword two"); await page.keyboard.press("Escape"); await settle(page, 300);
  check(/Draft kept|Reopen/.test(await page.textContent("#toasts")), "Esc in the form keeps a draft");
  await page.click("#kwr-add"); await settle(page, 300);
  check((await page.inputValue("#kwr-add-text")).includes("new keyword two"), "the draft comes back");
  await page.click("#kwr-add-save"); await settle(page, 1200); await shot(page, "16-added");

  // Settings
  await page.goto(`${BASE}?x=1#settings`); await page.waitForSelector(".conn-row", { timeout: 15000 }); await settle(page, 800);
  await page.evaluate(() => document.querySelector('[data-kwr-order]')?.scrollIntoView({ block: "center" })); await settle(page, 200); await shot(page, "17-settings");
  const orderBefore = await page.$$eval("[data-tool-move]", (b) => [...new Set(b.map((x) => x.dataset.tool))]);
  await page.click('[data-kwr-order="bing"]'); await settle(page, 200);
  const list = await page.$$eval("[data-tool-move]", (b) => [...new Set(b.map((x) => x.dataset.tool))]);
  note("   order for Bing:", list.join(", "));
  check(orderBefore.join() !== list.join(), "each engine has its own order");
  await page.click("#conn-semscraper-serp [data-conn]"); await settle(page, 300); await shot(page, "18-conn-panel");
  check(!/Not built yet/.test(await page.textContent("#panel")), "a tool's panel doesn't say Not built");
  await page.click("#conn-save"); await settle(page, 500);
  check(/Nothing changed/.test(await page.textContent("#toasts")), "Save with nothing typed doesn't claim it saved");
  await page.click('[data-conn="serpapi"]'); await settle(page, 300);
  await page.click("#conn-test"); await settle(page, 500);
  note("   test on a tool:", (await page.textContent("#conn-test-result")).trim().slice(0, 120));
  check(!/Allow paid use/.test(await page.textContent("#panel")), "SerpApi has no pay-as-you-go switch");
  await page.keyboard.press("Escape"); await settle(page, 300);

  // French, narrow
  await page.goto(`${BASE}?y=1#keywords`); await page.waitForSelector("#kw-table", { timeout: 15000 });
  await page.evaluate(() => { window.UI.state.lang = "fr"; window.UI.render(); }); await settle(page, 500);
  await shot(page, "19-fr");
  await page.click("#kwr-refresh"); await page.waitForSelector("#kwr-summary p", { timeout: 8000 }); await settle(page, 400); await shot(page, "20-fr-dialog");
  await page.keyboard.press("Escape"); await settle(page, 200);
  await page.click("[data-kwr-open]"); await page.waitForSelector("#tool-table", { timeout: 8000 }); await settle(page, 400); await shot(page, "21-fr-panel");
  await page.keyboard.press("Escape"); await settle(page, 300);
  await page.evaluate(() => { window.UI.state.lang = "en"; window.UI.render(); });
  await page.setViewportSize({ width: 390, height: 800 }); await settle(page, 500); await shot(page, "22-narrow");
  check(await page.locator("#kwr-add-phone").evaluate((b) => b.offsetParent !== null), "Add keywords can be reached at phone width");
  const sideways = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  check(sideways <= 1, `no sideways scroll at 390 px (${sideways})`);
  await page.setViewportSize({ width: 1024, height: 800 }); await settle(page, 400); await shot(page, "23-1024");
  note("problems:", JSON.stringify(problems.slice(0, 12)));
  check(!problems.length, "no console errors");
  await browser.close();
  note(fails.length ? `FAILED ${fails.length}` : "ALL OK");
  process.exit(fails.length ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(2); });
