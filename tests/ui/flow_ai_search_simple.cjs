// AI search as people get it (the menu of 2026-12-24), driven by hand like a normal user. The screen has no tab row of its
// own: the area's tabs under the head are What AI says, AI Overviews, AI visits and Questions to win.
//   What AI says: the head's sources chip and its Sources panel (per-source refresh, Check now, Google's AI report upload),
//     next actions with Task on hover, one AI Overviews line, Make a task then Open task.
//   AI visits: the period, four number cards, the weekly chart with its small print behind an (i), then Assistants, Page
//     types and Landing pages, each a card with Filter in its head (Edit the AI list on the first) and rows that open a panel.
//   Questions to win: Cited pages and Questions to win; rows of 1 become a sentence.
// Google's AI report is a tab once uploaded. Google Analytics failing then fixed by Refresh data, an old Clarity download,
// no AI Overview checks, 390 px and French. Then the fuller screens (?simple=0) still draw. Made-up sites only
// (tests/ui/seed_ai_search.py).
// Needs: DB_NAME_TEST=test_t7_p2_ai_test .venv/bin/python tests/ui/app_server.py --port 8461 --slow 0
// Usage: DB_NAME_TEST=test_t7_p2_ai_test SCREENS_URL=http://127.0.0.1:8461/ node tests/ui/flow_ai_search_simple.cjs [folder for screenshots]
const path = require("path");
const { execFileSync } = require("child_process");
const { open, menu } = require("./pw.cjs");

const ROOT = (process.env.SCREENS_URL || "http://127.0.0.1:8461/").replace(/[?#].*$/, "");
const SHOTS = process.argv[2];
const REPO = path.join(__dirname, "..", "..");
const seed = (mode) => execFileSync(path.join(REPO, ".venv", "bin", "python"), [path.join(__dirname, "seed_ai_search.py"), mode], { cwd: REPO, env: process.env, stdio: "pipe" });
const fails = [];
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) fails.push(what); };
const settle = (page, ms = 1200) => page.waitForTimeout(ms);
// An AI search tab, in the area's row under the head: brand (What AI says), visits, questions, report.
const TAB = (id) => `.area-tabs [data-nm-route="ai"][data-nm-comp="${id}"]`;
async function tab(page, id) {
  await page.waitForSelector(TAB(id), { timeout: 8000 });
  if ((await page.getAttribute(TAB(id), "aria-current")) === null) await page.click(TAB(id));
  await settle(page, 900);
}
const areaTabs = (page) => page.$$eval(".area-tabs .page-tab", (els) => els.map((e) => (e.getAttribute("aria-current") ? "*" : "") + e.textContent.trim()));

async function start({ width = 1440, height = 1000, lang = "en", host = "site-one.example", simple = "", before = null, at = "brand" } = {}) {
  const run = await open({ width: Math.max(width, 1200), height });
  const { page } = run;
  if (before) await before(page);
  await page.goto("about:blank"); await page.goto(`${ROOT}${simple ? `?simple=${simple}` : ""}#ai`); await settle(page, 1800);
  if (lang === "fr") { await menu(page, "lang"); await settle(page, 300); await page.keyboard.press("Escape"); }
  if (host) {
    await page.click("#site-switch"); await settle(page, 300);
    await page.locator("[data-pick-site]", { hasText: host }).first().click();
  }
  await settle(page, 2500);
  if (at !== "brand" && simple !== "0") await tab(page, at);
  if (width < 1200) { await page.setViewportSize({ width, height }); await settle(page, 600); }
  return run;
}
const shot = async (page, name, full = true) => {
  if (!SHOTS) return;
  if (full) { // #main scrolls inside the window: grow the window to the screen's height first
    const size = page.viewportSize();
    const h = await page.evaluate(() => document.querySelector("#main")?.scrollHeight || 0);
    if (h > size.height) { await page.setViewportSize({ width: size.width, height: Math.min(h + 40, 6000) }); await settle(page, 600); }
    await page.screenshot({ path: path.join(SHOTS, name), fullPage: true });
    await page.setViewportSize(size); await settle(page, 300);
  } else await page.screenshot({ path: path.join(SHOTS, name) });
};
const text = (page, sel) => page.locator(sel).first().innerText().catch(() => "");
const tip = (page, sel) => page.locator(sel).first().getAttribute("data-tip").then((v) => v || "").catch(() => "");
const visible = (page, sel) => page.locator(sel).first().isVisible().catch(() => false);
// A Google AI report, made up, answered instead of the server's.
const REPORT = (days) => ({ sites: [{ host: "site-one.example", period_start: days(-60), period_end: days(-3), period_known: true, impressions: 4321, pages_count: 3, uploaded_at: new Date().toISOString(), before: null,
  countries: [{ key: "FR", impressions: 3000 }], pages: [1, 2, 3].map((i) => ({ key: `https://site-one.example/made-up-page-${i}/`, impressions: 900 - i * 100 })) }] });
const dayFrom = (n) => new Date(Date.now() + n * 864e5).toISOString().slice(0, 10);

(async () => {
  seed("serpback"); seed("normal");

  // ---- What AI says, the first tab, as a person reads it ----
  let run = await start({ height: 1700 });
  let { page } = run;
  const calls = [];
  page.on("request", (r) => { if (r.url().includes("/api/")) calls.push(r.url()); });
  check(JSON.stringify(await areaTabs(page)) === JSON.stringify(["*What AI says", "AI Overviews", "AI visits", "Questions to win"]), `the area's tabs, What AI says first: ${await areaTabs(page)}`);
  check(!(await page.locator("#page [role=tab][data-ai-tab]").count()), "the screen has no tab row of its own");
  check(await page.locator("#topbar.head").count() === 1, "the simpler head");
  const chip = await text(page, "#topbar [data-ai-sources]");
  check(/\d sources up to date/.test(chip), `the head's sources chip: ${chip}`);
  check(!(await visible(page, ".ai-sources-line")), "no sources line on the page");
  check((await tip(page, "#topbar .head-line .info-i")).includes("Do AI assistants send you leads"), "the screen's sentence is behind the head's (i)");
  check(!(await page.locator("#topbar .head-period").count()), "What AI says has no period: its answers are of the day they were asked");
  check((await text(page, ".ai-tab-title")).startsWith("What AI says"), "the card is named after its tab");
  check((await page.locator(".ai-actions .rows > li").count()) <= 3 && (await page.locator(".ai-actions .rows > li").count()) > 0, "at most three next actions");
  check(!(await page.locator(".ai-actions .rows .d").count()), "no grey second line in next actions");
  const taskOpacity = await page.locator(".ai-actions .row-act").first().evaluate((el) => getComputedStyle(el).opacity);
  check(taskOpacity === "0", `Task waits for hover (${taskOpacity})`);
  await page.locator(".ai-actions .rows > li").first().hover(); await settle(page, 400);
  check(await page.locator(".ai-actions .row-act").first().evaluate((el) => getComputedStyle(el).opacity) === "1", "Task shows on hover");
  check(!(await page.locator("[data-ai-menu]").count()) && await page.locator(".ai-split > [data-lv-collect]").count() === 1, "Refresh data is one button");
  check(!(await page.locator(".gai-upload").count()), "Google's AI report upload is not on the screen");
  check(!(await page.locator(".ai-limits").count()), "no closing note on the screen");
  const aio = await text(page, ".ai-aio");
  check(/AI Overviews on \d+ of \d+ keywords checked/.test(aio) && !(await page.locator(".ai-aio [data-ai-aio-check], .ai-aio .ai-chip").count()), `one AI Overviews line: ${aio.replace(/\s+/g, " ")}`);
  check(!calls.some((u) => /refresh\/preview/.test(u)), "the check's price isn't asked until Check now");
  await shot(page, "simple.png");

  // ---- AI visits: the period, four numbers, the weekly chart, three lists ----
  await tab(page, "visits");
  check((await areaTabs(page)).includes("*AI visits") && /tab=visits/.test(await page.evaluate(() => location.hash)), "AI visits is its own tab, with its own address");
  check(await page.locator("#topbar .head-period").count() === 1, "AI visits has the period");
  check(await page.locator(".ai-tiles .cb-kpi").count() === 4, "four number cards");
  check((await text(page, "#ai-rate")).includes("organic search"), "the rate is said beside organic search's");
  check(await page.locator("#ai-visits .cb-mini-area svg").count() === 1, "AI visits has its small graph");
  check(await page.locator(".ow-ai-hero svg").count() >= 1 && (await text(page, ".ow-ai-hero h2")).includes("AI visits per week"), "the weekly chart is drawn");
  check(await page.locator(".ow-ai-hero [data-ow-ai-chart]").count() === 2 && (await page.getAttribute('[data-ow-ai-chart="ga4"]', "aria-pressed")) === "true", "one chart, Google Analytics or Clarity live");
  check(/Second opinion|No Clarity live reads/.test(await tip(page, ".ow-ai-hero .cb-ch .info-i")), "the second opinion is behind the chart's (i)");
  await page.click('[data-ow-ai-chart="clarity"]'); await settle(page, 600);
  check((await page.getAttribute('[data-ow-ai-chart="clarity"]', "aria-pressed")) === "true" && await page.locator(".ow-ai-hero svg, .ow-ai-hero .ow-half-state").count() >= 1, "Clarity live draws its own weeks");
  await page.click('[data-ow-ai-chart="ga4"]'); await settle(page, 600);
  check(!(await page.locator(".ai-chart-foot, .ai-half-foot .ai-second").count()), "no small print under the chart");
  const parts = await page.$$eval(".ai-tabs-card.ai-tabs-area", (els) => els.map((e) => e.id));
  check(JSON.stringify(parts) === JSON.stringify(["ai-part-assistants", "ai-part-types", "ai-part-pages"]), `three lists under them: ${parts}`);
  check((await tip(page, "#ai-part-assistants .ai-tabs-head .info-i")).includes("AI apps often send no referrer"), "the AI list's caveat is behind the Assistants card's (i)");
  check(await page.locator(".ai-tabs-head [data-ai-list]").count() === 1 && await page.locator("#ai-part-assistants .ai-tabs-head [data-ai-list]").count() === 1, "Edit the AI list sits in the Assistants card's head");
  check(await page.locator(".ai-tabs-head .tt-in-head").count() === 3, "Filter sits in each card's head");
  check(!(await page.locator("#ai-part-assistants .ai-tab-lead").count()), "no line above the Assistants table");
  check(!(await visible(page, "#ai-part-assistants .tp-foot")), "no 1–5 of 5 under one page of rows");
  check(/\d/.test(await text(page, "#ai-part-assistants .ai-tab-title .n-badge")), "a card's title carries its count");
  for (const [part, most] of [["assistants", 5], ["types", 6], ["pages", 5]]) {
    const n = await page.locator(`#ai-part-${part} th:not(.tt-pick)`).count();
    check(n > 0 && n <= most, `${part}: ${most} columns at most (${n})`);
  }
  check((await page.locator("#ai-part-pages a.lv-url, #ai-part-pages .lv-url a").count()) > 0, "page paths are links");
  await shot(page, "simple-visits.png");

  // a row opens its panel: an assistant, then a landing page; Escape gives the row its focus back
  await page.locator('#ai-part-assistants tr[data-rp-open="assistant"] td:nth-child(3)').first().click(); await settle(page, 2000);
  check(await page.locator('#panel[data-rp="assistant"], #panel [data-rp="assistant"]').count() > 0 && (await text(page, "#panel")).includes("chatgpt.com"), "an assistant's row opens its panel");
  await shot(page, "simple-assistant-panel.png", false);
  await page.keyboard.press("Escape"); await settle(page, 500);
  check(!(await page.locator("#panel").count()) || !(await visible(page, "#panel")), "Escape closes it");
  check(await page.evaluate(() => document.activeElement?.matches?.('tr[data-rp-open="assistant"]')), "focus goes back to the row");
  await page.locator('#ai-part-pages tr[data-rp-open="page"] td:nth-child(3)').first().click(); await settle(page, 2000);
  // Since the pages-image-title work (20 Nov) a page with a title is headed by its title, a link to the page, not its path.
  const pageKey = await page.locator('#ai-part-pages tr[data-rp-open="page"]').first().getAttribute("data-rp-key");
  check((await text(page, "#panel")).includes(pageKey) || (await page.locator(`#panel a[href$="${pageKey}"]`).count()) > 0, `a landing page's row opens its panel: ${pageKey}`);
  await page.keyboard.press("Escape"); await settle(page, 500);

  // the AI list, from the Assistants card's head: add one, take it off again
  await page.click(".ai-tabs-head [data-ai-list]"); await settle(page, 600);
  await page.fill('#panel [name="f_pattern"]', "assistant-one.example"); await page.keyboard.press("Enter"); await settle(page, 1500);
  check((await text(page, "#ai-list-body")).includes("assistant-one.example"), "a site added to the AI list shows");
  await page.click('#panel [aria-label="Take assistant-one.example off the list"]'); await settle(page, 1500);
  check(!(await text(page, "#ai-list-body")).includes("assistant-one.example"), "and goes again");
  await page.click("#panel [data-close-panel]"); await settle(page, 600);

  // ---- Questions to win: Cited pages, then the questions ----
  await tab(page, "questions");
  const qParts = await page.$$eval(".ai-tabs-card.ai-tabs-area", (els) => els.map((e) => e.id));
  check(JSON.stringify(qParts) === JSON.stringify(["ai-part-cited", "ai-part-questions"]), `Questions to win holds Cited pages too: ${qParts}`);
  check(!(await page.locator("#topbar .head-period").count()), "no period on Questions to win");
  for (const part of ["cited", "questions"]) {
    const n = await page.locator(`#ai-part-${part} th:not(.tt-pick)`).count();
    check(n > 0 && n <= 4, `${part}: 4 columns at most (${n})`);
  }
  if (SHOTS) await shot(page, "simple-questions.png");

  // ---- the sources panel, from the head's chip: each source, its own refresh, and Google's AI report upload ----
  await tab(page, "brand");
  await page.click("#topbar [data-ai-sources]"); await settle(page, 1200);
  check((await page.locator("#panel .ai-src").count()) === 5, "sources panel: one row per source, and Google's AI report");
  check(await page.locator('#panel [data-lv-collect-sources="ga4,gsc"]').count() === 1, "Google Analytics can be read again from Sources");
  check(await page.locator('#panel [data-lv-collect-sources="clarity"]').isDisabled(), "Clarity live is off until 00:00 UTC once read today");
  check((await text(page, "#gai-src")).includes("Generative AI"), "how to export Google's AI report is in Sources");
  check(await page.locator("#gai-src [data-gai-file]").count() === 1, "and its upload");
  await shot(page, "simple-sources-panel.png", false);
  // Check now: the line asks before spending
  await page.click("#panel [data-ai-aio-focus]"); await settle(page, 3500);
  const asked = await text(page, ".ai-aio");
  check(calls.some((u) => /refresh\/preview/.test(u)), "Check now asks the price");
  check(/Check now · |All checked in the last/.test(asked) || await page.locator("[data-ai-aio-go]").count() === 1, `the AI Overviews line shows the check with its price: ${asked.replace(/\s+/g, " ")}`);
  if (await page.locator("[data-ai-aio-cancel]").count()) { await page.click("[data-ai-aio-cancel]"); await settle(page, 400); }
  if (await visible(page, "#panel [data-close-panel]")) { await page.click("#panel [data-close-panel]"); await settle(page, 600); }

  // Make a task, then Open task
  await page.locator(".ai-actions .rows > li").first().hover();
  const first = page.locator(".ai-actions [data-task-find]").first();
  const before = await first.innerText();
  await first.click(); await settle(page, 700);
  check(await page.locator("#task-form").isVisible(), `"${before}" opens a filled task`);
  await page.click("#task-save"); await settle(page, 1500);
  const after = await page.locator(".ai-actions [data-task-find]").first().innerText();
  check(after === "Open task", `then the button says ${after}`);
  check(!run.problems.filter((p) => !p.includes("404")).length, `no page errors: ${run.problems.join(" | ")}`);
  await run.browser.close();

  // ---- Google's AI report, once uploaded: one more tab ----
  run = await start({ height: 1300, before: (p) => p.route(/\/api\/search\/ai-report(\?.*)?$/, (route) => (route.request().method() !== "GET" ? route.fulfill({ json: { period_start: dayFrom(-60), period_end: dayFrom(-3), replaced: false } }) : route.fulfill({ json: REPORT(dayFrom) }))) });
  page = run.page;
  await page.waitForSelector(TAB("report"), { timeout: 8000 }).catch(() => {});
  check(await page.locator(TAB("report")).count() === 1 && (await areaTabs(page)).at(-1) === "Google AI report", "an uploaded report is one more tab, the last");
  await tab(page, "report");
  check((await text(page, ".ai-tabs-card")).includes("4,321"), "the tab shows the report");
  if (SHOTS) await page.locator(".ai-tabs-card").screenshot({ path: path.join(SHOTS, "simple-tab-report.png") }).catch(() => {});
  await page.click("#topbar [data-ai-sources]"); await settle(page, 1200);
  check((await text(page, "#gai-src")).includes("4,321"), "Sources says what is in");
  await page.setInputFiles("#gai-src [data-gai-file]", { name: "report.zip", mimeType: "application/zip", buffer: Buffer.from("made up") }); await settle(page, 1500);
  check(await visible(page, "#panel") && (await text(page, "#gai-src")).length > 0, "an upload keeps the panel open");
  check(!run.problems.filter((p) => !p.includes("404")).length, `no page errors: ${run.problems.join(" | ")}`);
  await run.browser.close();

  // ---- narrow, French ----
  for (const [opts, name] of [[{ width: 390, height: 2600 }, "simple-390.png"], [{ width: 390, height: 2600, at: "visits" }, "simple-390-visits.png"], [{ lang: "fr", height: 1700, at: "visits" }, "simple-fr.png"], [{ width: 390, height: 2600, lang: "fr", at: "visits" }, "simple-390-fr.png"]]) {
    run = await start(opts); page = run.page;
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    check(wide <= 1, `${name}: no sideways scroll (${wide})`);
    if (opts.width === 390) {
      check((await areaTabs(page)).length === 4 && await visible(page, TAB(opts.at || "brand")), `${name}: the area's tabs stay, the open one in view`);
    }
    if (opts.width === 390 && opts.at === "visits") check(await page.locator(".ai-tiles .cb-kpi").count() === 4, `${name}: the four numbers`);
    if (opts.lang === "fr") {
      check((await areaTabs(page)).join("|").includes("Ce que dit l'IA") && (await areaTabs(page)).join("|").includes("Questions à gagner"), `${name}: French tabs: ${await areaTabs(page)}`);
      if (opts.width !== 390) check((await text(page, "#topbar [data-ai-sources]")).includes("sources à jour"), `${name}: French sources chip`);
      check((await text(page, ".ai-tabs-head [data-ai-list]")).includes("Modifier la liste IA"), `${name}: French Edit the AI list`);
    }
    await shot(page, name);
    await run.browser.close();
  }

  // ---- Google Analytics failing, then Refresh fixes it without a reload ----
  seed("ga4fail");
  run = await start({ height: 1500, at: "visits" }); page = run.page;
  const bad = await text(page, "#topbar [data-ai-sources]");
  check(await page.locator("#topbar .head-status.crit[data-ai-sources]").count() === 1 && bad.includes("stopped working"), `failing: a red chip in the head: ${bad}`);
  check((await page.locator(".ai-tiles .cb-kpi").count()) === 4 && /\d/.test(await text(page, ".ai-tiles .cb-kpi .cb-v")), "the cards keep their last good numbers");
  await shot(page, "simple-ga4-failing.png");
  await page.click(".ai-split > [data-lv-collect]");
  await page.waitForFunction(() => window.LV.reading, null, { timeout: 15000, polling: 100 }).catch(() => {});
  check(/Reading \d of \d/.test(await text(page, ".ai-split [data-lv-collect-word]")), "Refresh says Reading N of M");
  await page.waitForFunction(() => !window.LV.reading, null, { timeout: 180000, polling: 1000 }).catch(() => {});
  await settle(page, 3500);
  check(!(await page.locator("#topbar .head-status.crit, .ai-chip.crit").count()), "after Refresh the red chip is gone, with no reload");
  await shot(page, "simple-ga4-fixed.png", false);
  await run.browser.close();

  // ---- an old Clarity download, and Clarity live read 55 h ago ----
  seed("normal"); seed("oldclarity");
  run = await start({ height: 1500 }); page = run.page;
  const old = await text(page, "#topbar [data-ai-sources]");
  check(await page.locator("#topbar .head-status.warn[data-ai-sources]").count() === 1 && old.includes("2 sources need you"), `old download and old live read: an amber chip: ${old}`);
  await page.click("#topbar [data-ai-sources]"); await settle(page, 1000);
  check((await text(page, "#panel")).includes("data lost in"), "Sources says when Clarity live's data is lost");
  await shot(page, "simple-old-clarity.png", false);
  await run.browser.close();

  // ---- every cited page cited once ----
  seed("ones");
  run = await start({ height: 1300, at: "questions" }); page = run.page;
  const sentence = await text(page, "#ai-part-cited .ai-fold-all");
  check(/Copilot cited \d+ pages once each; none stands out yet/.test(sentence), `rows of 1 become a sentence: ${sentence}`);
  await page.click("#ai-part-cited .ai-fold-all [data-ai-fold]"); await settle(page, 400);
  check((await page.locator("#ai-part-cited tbody tr").count()) > 0, "Show them shows the rows");
  await run.browser.close();

  // ---- no AI Overview checks ----
  seed("normal"); seed("noserp");
  run = await start({ height: 1300 }); page = run.page;
  const none = await text(page, ".ai-aio");
  check(none.includes("No keywords tracked, so no AI Overview checks yet"), `no checks: ${none.replace(/\s+/g, " ")}`);
  if (SHOTS) await page.locator(".ai-aio").screenshot({ path: path.join(SHOTS, "simple-no-serpapi.png") }).catch(() => {});
  await run.browser.close();
  seed("serpback");

  // ---- the fuller screens, asked for in the address: the screen as it was before the simpler ones ----
  run = await start({ height: 1300, simple: "0" }); page = run.page;
  const back = await page.evaluate(() => [".ai-sources-line", "[data-ai-menu]", ".ai-limits"].map((sel) => document.querySelectorAll(sel).length));
  check(back.every((n) => n === 1), `?simple=0: the sources line, the split Refresh and the closing note are there (${back})`);
  check(!(await page.locator(".ncard, tr[data-rp-open]").count()), "?simple=0: no number cards or row panels");
  await run.browser.close();

  console.log(fails.length ? `\n${fails.length} failed` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(2); });
