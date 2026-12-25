// Search → Insights, the rest of the catalogue (built 2026-11-09; three tabs since the simpler screens): Falling, Can win
// and Did it work, the Technical and Leads filters, the smaller findings, and each kind's rows and panels, driven the way
// a person uses them, with screenshots to look at.
// Needs the test app with made-up shop-one.test data that sets off every kind, worked out once, which this does:
//   DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/insights_server.py --port 8233 --catalogue   (tests/ui/seed_insights.py)
// Run: node tests/ui/flow_insights_catalogue.cjs reports/insights-catalogue http://127.0.0.1:8233/
const fs = require("fs");
const { open, menu } = require("./pw.cjs");
const out = process.argv[2] || "reports/insights-catalogue";
const BASE = process.argv[3] || "http://127.0.0.1:8233/";
fs.mkdirSync(out, { recursive: true });
const fails = [];
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); if (!ok) fails.push(what); };
const step = async (name, fn) => { try { await fn(); } catch (e) { check(false, `${name}: ${e.message.split("\n")[0]}`); } };

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 900, url: `${BASE}?flow=${Date.now()}#insights` });
  const text = (sel) => page.locator(sel).first().innerText({ timeout: 2000 }).catch(() => "");
  const count = (sel) => page.locator(sel).count();
  const shot = (name, full = false) => page.screenshot({ path: `${out}/${name}.png`, fullPage: full });
  const failed = [];
  page.on("response", (r) => { if (r.status() >= 400 && !r.url().includes("/api/auth/me")) failed.push(`${r.status()} ${r.request().method()} ${r.url().replace(BASE, "/")}`); });
  await page.waitForTimeout(1500);
  await page.evaluate(() => { const s = window.SITES.find((x) => x.host === "shop-one.test"); if (s) { window.UI.state.site = s.id; window.UI.render(); } });
  await page.waitForTimeout(1500);
  const tab = async (id) => { await page.click(`[data-in-tab="${id}"]`); await page.waitForTimeout(900); };
  const rowsText = async () => (await page.locator(".in-table tbody tr").allInnerTexts()).join("\n");
  const openRow = async (kindName) => {
    await page.locator(".in-table tbody tr", { hasText: kindName }).first().click();
    await page.waitForSelector("#panel .rows, #panel .in-how, #panel .in-stake, #panel p", { timeout: 4000 });
    await page.waitForTimeout(500);
  };
  const closePanel = async () => { await page.keyboard.press("Escape"); await page.waitForTimeout(450); };

  await step("three tabs", async () => {
    const tabs = await page.locator("[data-in-tab]").evaluateAll((els) => els.map((x) => x.dataset.inTab));
    check(tabs.join(",") === "falling,win,worked", `three tabs: Falling, Can win, Did it work (${tabs.join(", ")})`);
  });

  await step("Falling", async () => {
    await tab("falling");
    await shot("01-falling", true);
    const body = await rowsText();
    // Pages, then Searches; a search whose page is listed is inside that page's panel, not said twice.
    check(body.includes("/blue/") && body.includes("Ranking"), "the page losing clicks, with its cause");
    check(/more searches? (is|are) inside/.test(await text(".in-wc")), "its searches are said to be inside the page");
    check(body.includes("Brand hides a loss"), "brand hiding a non-brand loss");
    check(body.includes("sliding hats"), "the slow slide is listed with the rest (it had its own tab before)");
    check(body.includes("Shown but broken"), "a broken page Google still shows is a loss too");
    // A search whose page is listed sits inside that page: opened through the screen's own opener.
    const qid = await page.evaluate(async () => (await window.COMP.api("GET", `insights?group=falling&status=open&site_id=${window.UI.siteIdPicked()}`)).rows.find((r) => r.kind === "query_down")?.id);
    await page.evaluate((id) => { const b = document.createElement("button"); b.dataset.inOpen = id; document.querySelector(".in-wc").append(b); b.click(); b.remove(); }, qid);
    await page.waitForSelector("#panel .in-stake", { timeout: 5000 });
    await page.waitForTimeout(500);
    await shot("02-query-down-panel");
    // The formula sits behind the (i) beside the figure (stakeBlock).
    const how = await page.locator("#panel .in-stake .def-i").first().getAttribute("data-tip", { timeout: 1500 }).catch(() => "");
    check((how || "").includes("old position"), "the panel says how its clicks at stake were worked out, behind the (i) beside the figure");
    check((await count("#panel [data-in-track]")) === 1, "it can be tracked as a keyword");
    await closePanel();
    check((await count('[data-in-filter="technical"]')) === 1, "Technical is a filter of the tab, shown because it has a row");
    await page.click('[data-in-filter="technical"]');
    await page.waitForTimeout(900);
    const tech = await rowsText();
    check(tech.includes("Shown but broken") && !tech.includes("/blue/"), "the filter keeps the technical rows only");
  });

  await step("Can win", async () => {
    await tab("win");
    await shot("04-win", true);
    const body = await rowsText();
    for (const name of ["No page of its own", "Near page 1 on many searches", "Topic without a strong page"]) check(body.includes(name), `${name} is listed`);
    check(body.includes("Unstable ranking"), "an unstable ranking is something to win");
    check(body.includes("Searches with “umbrella”"), "the topic is named by its word");
    check(!body.includes("Worth tracking") && !body.includes("Question searches"), "information rows stay out of the main list");
    const titles = await page.locator(".in-table:not(.in-small-table) tbody tr .t").allTextContents();
    check(titles.length > 0 && new Set(titles).size === titles.length, `each subject once (${titles.length} rows)`);
    await openRow("Topic without a strong page");
    await shot("05-topic-panel");
    check((await text("#panel")).includes("Its biggest searches"), "the topic lists its biggest searches");
    await closePanel();
    await page.click("[data-in-small]");
    await page.waitForTimeout(900);
    await page.selectOption("#in-smaller [data-tp-per]", "100").catch(() => {});
    await page.waitForTimeout(500);
    await shot("05b-smaller", true);
    const small = (await page.locator(".in-small-table tbody tr").allInnerTexts()).join("\n");
    check(small.includes("Question searches") && small.includes("Worth tracking"), "questions and worth tracking wait under the smaller findings");
    await page.click("[data-in-small]");
    await page.waitForTimeout(600);
  });

  await step("Leads", async () => {
    await tab("win");
    await page.click('[data-in-filter="leads"]');
    await page.waitForTimeout(900);
    await shot("06-leads", true);
    // Since 2026-12-05 lead findings wait until the lead events are picked (Settings → Sites); this seed picks none.
    check((await text("main")).includes("Lead findings wait until you pick which key events are leads"), "Leads says what it waits for, with the way to Settings");
  });

  await step("Technical", async () => {
    await tab("win");
    await page.click('[data-in-filter="technical"]');
    await page.waitForTimeout(900);
    await shot("08-technical", true);
    const body = await rowsText();
    for (const name of ["One page, several addresses", "Data gaps"]) check(body.includes(name), `${name} is listed`);
    check(!body.includes("Close to the top 3"), "the filter keeps the technical rows only");
    await openRow("One page, several addresses");
    await shot("09-duplicate-panel");
    check((await count("#panel .rows li")) >= 2 && (await text("#panel")).includes("redirect or a canonical"), "the addresses are listed with the fix");
    await closePanel();
  });

  await step("Did it work", async () => {
    await tab("worked");
    await shot("10-worked", true);
    const body = await rowsText();
    check(body.includes("Rewrote the ski page title"), "the done task is listed by its title");
    check(/Result on /.test(body), "a recent task says when its result is ready");
    check(body.includes("Moved to a faster host"), "the dated note is listed");
    check((await count("[data-in-filter]")) === 0, "no filters on Did it work");
    await openRow("Rewrote the ski page title");
    await shot("11-task-panel");
    check((await text("#panel")).includes("28 days before"), "the panel shows before and after");
    await closePanel();
  });

  await step("French", async () => {
    await menu(page, "lang");
    await page.waitForTimeout(800);
    await tab("win");
    await shot("13-fr-win", true);
    const body = await rowsText();
    check(body.includes("Pas de page à elle") && body.includes("Recherches avec « umbrella »"), "the rows are in French");
    await tab("worked");
    check((await page.locator("[data-in-tab=worked]").innerText()).includes("Ça a marché"), "the tab is in French");
    await menu(page, "lang");
    await page.waitForTimeout(500);
  });

  await step("phone width", async () => {
    await page.setViewportSize({ width: 390, height: 844 });
    await tab("win");
    await page.click('[data-in-filter="technical"]');
    await page.waitForTimeout(600);
    await shot("14-phone", true);
    const wide = await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1);
    check(!wide, "no sideways scroll at phone width");
  });

  const errors = problems.filter((x) => !/status of 404/.test(x)); // the harness's /api/auth/me, counted under failed requests
  check(errors.length === 0, `no script errors${errors.length ? `: ${errors.slice(0, 3).join(" | ")}` : ""}`);
  check(failed.length === 0, `no failed requests${failed.length ? `: ${failed.slice(0, 3).join(" | ")}` : ""}`);
  await browser.close();
  console.log(fails.length ? `\n${fails.length} failed` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})();
