// Search → Insights the way a person uses it, with screenshots to look at (built 2026-11-09; the three tabs Falling,
// Can win and Did it work since 2026-12-24, on the app's own default screens).
// Needs the test app with made-up Search Console days for shop-one.test and insights worked out once, which this does:
//   DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/insights_server.py --port 8231   (seeds with tests/ui/seed_insights.py)
// Run: node tests/ui/flow_insights.cjs reports/insights http://127.0.0.1:8231/
const fs = require("fs");
const { open, menu } = require("./pw.cjs"); // menu: the language
const out = process.argv[2] || "reports/insights";
const BASE = process.argv[3] || "http://127.0.0.1:8231/";
fs.mkdirSync(out, { recursive: true });
const fails = [];
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); if (!ok) fails.push(what); };
const step = async (name, fn) => { try { await fn(); } catch (e) { check(false, `${name}: ${e.message.split("\n")[0]}`); } };

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 900, url: `${BASE}?flow=${Date.now()}#insights` });
  const text = (sel) => page.locator(sel).first().innerText({ timeout: 2000 }).catch(() => "");
  const count = (sel) => page.locator(sel).count();
  const shot = (name, full = false) => page.screenshot({ path: `${out}/${name}.png`, fullPage: full });
  const tabNames = () => page.$$eval("[data-in-tab]", (els) => els.map((e) => e.dataset.inTab));
  const failed = [];
  // The harness runs without sign-in, so /api/auth/me answers 404 on every screen: not this one's doing.
  page.on("response", (r) => { if (r.status() >= 400 && !r.url().includes("/api/auth/me")) failed.push(`${r.status()} ${r.request().method()} ${r.url().replace(BASE, "/")}`); });
  await page.waitForTimeout(1500);
  await page.evaluate(() => { const s = window.SITES.find((x) => x.host === "shop-one.test"); if (s) { window.UI.state.site = s.id; window.UI.render(); } });
  await page.waitForTimeout(1500);

  await step("top of the page", async () => {
    await shot("01-insights", true);
    // The answer is the chart card on top (ocean-traffic-search.js): the clicks now, a change badge, and "vs" the period before.
    check(/^[\d,]+$/.test((await text("#cbx-hero .cb-big")).split("\n")[0].trim()) && Boolean(await page.$("#cbx-hero .cb-big .cb-d")) && /vs\s+[\d,]+/.test(await text("#cbx-hero .cbx-hero-l")), "the answer gives the clicks now, a change badge and the clicks before");
    check((await count(".in-bar-row")) >= 2, "the parts of the change are listed");
    check((await count(".in-fig")) === 3, "three numbers");
    const rows = await page.locator(".in-table tbody tr").count();
    check((await tabNames()).join(",") === "falling,win,worked", `three tabs: Falling, Can win, Did it work (${(await tabNames()).join(",")})`);
    check((await page.locator('[data-in-tab="falling"]').getAttribute("aria-selected")) === "true", "Insights opens on Falling");
    check(rows > 0 && rows <= 15, `Falling has rows (${rows})`);
    const titles = await page.locator(".in-table tbody tr .t").allTextContents();
    check(new Set(titles).size === titles.length, "each query or page shows once in Falling");
    await page.click('[data-in-tab="win"]'); await page.waitForTimeout(900);
    const stakes = (await page.locator(".in-table:not(.in-small-table) tbody tr td.in-stake-col").allTextContents()).map((x) => Number(x.replace(/[^\d]/g, "")) || 0);
    check(stakes.length > 0 && stakes.every((v, i) => i === 0 || v <= stakes[i - 1]), `Can win is ranked by clicks a month at stake (${stakes.join(", ")})`);
    check(stakes.every((v) => v >= 10), "the list keeps findings of 10 clicks a month or more");
    await page.click('[data-in-tab="falling"]'); await page.waitForTimeout(600);
  });

  await step("tabs", async () => {
    for (const [id, name] of [["falling", "02-falling"], ["worked", "03-did-it-work"], ["win", "04-can-win"]]) {
      await page.click(`[data-in-tab="${id}"]`);
      await page.waitForTimeout(900);
      await shot(name, true);
      check((await page.locator(`[data-in-tab="${id}"]`).getAttribute("aria-selected")) === "true", `${id} tab is picked`);
    }
    check((await text(".in-need")).includes("brand words"), "Can win says low click rates need brand words");
    // Findings under 10 clicks a month wait behind one button under the list, and open like any other.
    const small = page.locator("[data-in-small]");
    check(/Show \d+ smaller findings?/.test(await small.innerText()), `the smaller findings wait behind a button (${(await small.innerText()).trim()})`);
    const listed = await count(".in-table tbody tr");
    await small.click(); await page.waitForSelector(".in-small-table tbody tr", { timeout: 8000 });
    check((await count(".in-table tbody tr")) > listed && (await small.getAttribute("aria-expanded")) === "true", "Show smaller findings lists them under the tab's own");
    await shot("04b-smaller", true);
    await page.click("[data-in-small]"); await page.waitForTimeout(500);
    check((await count(".in-small-table tbody tr")) === 0, "and the button hides them again");
  });

  await step("one finding", async () => {
    await page.click('[data-in-tab="win"]');
    await page.waitForTimeout(800);
    await page.locator(".in-table tbody tr:not(:has(.in-task))").first().click();
    await page.waitForSelector("#panel .in-stake", { timeout: 4000 });
    await page.waitForTimeout(400);
    await shot("05-panel");
    check((await count("#panel .in-spark svg")) >= 1, "the panel has a chart");
    // Since 11 November the formula sits behind the (i) beside the figure (stakeBlock); .in-how only holds the AI Overview line.
    const how = await page.locator("#panel .in-stake .def-i").first().getAttribute("data-tip", { timeout: 1500 }).catch(() => "");
    check((how || "").length > 20, "the panel says how clicks at stake were worked out, behind the (i) beside the figure");
    check((await count("#panel [data-in-task]")) === 1, "Create a task is there");
    await page.keyboard.press("Escape");
    await page.waitForTimeout(500);
    check((await count("#panel")) === 0, "Esc closes the panel");
  });

  await step("not useful, then back", async () => {
    const first = await page.locator(".in-table tbody tr .t").first().innerText();
    await page.locator(".in-table tbody tr").first().click();
    await page.waitForSelector("#panel [data-in-dismiss]", { timeout: 4000 });
    await page.click("#panel [data-in-dismiss]");
    await page.waitForTimeout(700);
    const now = await page.locator(".in-table tbody tr .t").allTextContents();
    console.log("     first was:", first, "| now:", now.slice(0, 3).join(" / "));
    check(!now.includes(first), "a finding marked not useful leaves the list");
    await page.selectOption("[data-in-status]", "dismissed");
    await page.waitForTimeout(1000);
    check((await page.locator(".in-table tbody tr .t").allTextContents()).includes(first), "it shows under Not useful");
    await shot("06-not-useful");
    await page.locator(".in-table tbody tr").first().click();
    await page.waitForSelector("#panel [data-in-undismiss]", { timeout: 4000 });
    await page.click("#panel [data-in-undismiss]");
    await page.waitForTimeout(1000);
    await page.selectOption("[data-in-status]", "open");
    await page.waitForTimeout(1000);
    check((await page.locator(".in-table tbody tr .t").allTextContents()).includes(first), "Bring it back puts it in the open list again");
  });

  await step("the change breakdown", async () => {
    await page.click(".in-see[data-in-open]");
    await page.waitForSelector("#panel .ov-split", { timeout: 4000 });
    await page.waitForTimeout(400);
    await shot("07-change-panel");
    check((await count("#panel .ov-h3")) >= 1, "it lists the queries behind each part");
    await page.keyboard.press("Escape");
    await page.waitForTimeout(400);
  });

  await step("create a task", async () => {
    await page.locator(".in-table tbody tr:not(:has(.in-task))").first().click();
    await page.waitForSelector("#panel [data-in-task]", { timeout: 4000 });
    await page.click("#panel [data-in-task]");
    await page.waitForTimeout(800);
    await shot("08-task-form");
    const title = await page.locator("#task-title").inputValue().catch(() => "");
    check(title.length > 3, `the task form is filled in (${title})`);
    const save = page.locator('#task-form button[type="submit"], #panel button[form="task-form"], #panel .panel-foot .btn-main').first();
    await save.click();
    await page.waitForTimeout(1500);
    await page.goto(`${BASE}?flow=${Date.now()}b#insights`);
    await page.waitForTimeout(2500);
    await page.click('[data-in-tab="win"]'); await page.waitForTimeout(900); // the task was made from a Can win finding
    check((await count(".in-table .in-task")) >= 1, "the finding shows its open task");
  });

  await step("Today", async () => {
    await page.goto(`${BASE}?flow=${Date.now()}c#today`);
    await page.waitForTimeout(3000);
    await shot("09-today", true);
    const body = await page.locator("main").innerText();
    check(/clicks\/month at stake/.test(body), "Today lists insights with clicks at stake");
  });

  await step("French", async () => {
    await page.goto(`${BASE}?flow=${Date.now()}d#insights`);
    await page.waitForTimeout(2000);
    await menu(page, "lang");
    await page.waitForTimeout(500);
    await page.waitForTimeout(700);
    await shot("10-fr", true);
    check((await text(".topbar h1, h1")).includes("Analyses"), "the title is in French");
    check((await text("#cbx-hero")).match(/Clics/) !== null && (await page.locator("[data-in-tab]").allInnerTexts()).join(" ").includes("En baisse"), "the answer and the tabs are in French");
  });

  await step("phone width", async () => {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.waitForTimeout(800);
    await shot("11-phone", true);
    const wide = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    check(!wide, "no sideways scroll at phone width");
  });

  const real = problems.filter((p) => !p.includes("404 (NOT FOUND)"));
  check(real.length === 0, `no script errors${real.length ? `: ${real.slice(0, 3).join(" | ")}` : ""}`);
  check(failed.length === 0, `no failed requests${failed.length ? `: ${failed.slice(0, 3).join(" | ")}` : ""}`);
  await browser.close();
  console.log(fails.length ? `\n${fails.length} failed` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})();
