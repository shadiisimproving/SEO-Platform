// Search → Insights → the Rank and clicks filter of Falling and Can win (it was a tab of its own before the simpler
// screens), and the clearer top of the page, the way a person uses them.
// Needs: DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/insights_server.py --port 8297 --mix
// Run: node tests/ui/flow_insights_mix.cjs reports/insights-mix http://127.0.0.1:8297/
const fs = require("fs");
const { open, menu } = require("./pw.cjs");
const out = process.argv[2] || "reports/insights-mix";
const BASE = process.argv[3] || "http://127.0.0.1:8297/";
fs.mkdirSync(out, { recursive: true });
const fails = [];
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); if (!ok) fails.push(what); };
const step = async (name, fn) => { try { await fn(); } catch (e) { check(false, `${name}: ${e.message.split("\n")[0]}`); } };
const wait = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
  for (let i = 0; i < 240; i++) {
    try { const r = await fetch(`${BASE}api/insights?group=mix`); const d = await r.json(); if (d.coverage?.tracked && d.summary?.ran_at) break; } catch { /* still starting */ }
    await wait(1000);
  }
  const { browser, page, problems } = await open({ width: 1440, height: 900, url: `${BASE}?flow=${Date.now()}#insights` });
  const shot = (name, full = true) => page.screenshot({ path: `${out}/${name}.png`, fullPage: full });
  const count = (sel) => page.locator(sel).count();
  const text = (sel) => page.locator(sel).first().innerText({ timeout: 3000 }).catch(() => "");
  const failed = [];
  page.on("response", (r) => { if (r.status() >= 400 && !r.url().includes("/api/auth/me")) failed.push(`${r.status()} ${r.url().replace(BASE, "/")}`); });
  const pickSite = async () => { await page.waitForTimeout(1500); await page.evaluate(() => { const s = window.SITES.find((x) => x.host === "shop-one.test"); if (s) { window.UI.state.site = s.id; window.UI.render(); } }); await page.waitForTimeout(1500); };
  await pickSite();

  const tab = async (id) => { await page.click(`[data-in-tab="${id}"]`); await page.waitForTimeout(900); };
  const filter = async (id) => { await page.click(`[data-in-filter="${id}"]`); await page.waitForTimeout(900); };
  const kindsShown = () => page.locator(".in-mix-table .in-kind").allInnerTexts();

  await step("top of the page", async () => {
    await shot("01-top");
    // Numbers as a figure, a badge and a line, never one packed sentence (owner, 2026-11-12).
    const hero = await text("#cbx-hero");
    check(/^[\d,]+$/.test((await text("#cbx-hero .cb-big")).split("\n")[0].trim()) && (await count("#cbx-hero .cb-big .cb-d")) >= 1 && /vs\s+[\d,]+/.test(hero), `the answer on top: clicks now, a change badge, the clicks before (${hero.replace(/\s+/g, " ").slice(0, 80)})`);
    check(!/Mostly: searches google/i.test(hero) && !/Rare searches/i.test(hero), "it never blames searches Google doesn't name");
    check((await count("#cbx-hero .lv-chart, #cbx-hero svg")) >= 1, "a graph");
    check((await count(".in-bar-row")) >= 3, "bars for pages and reasons");
    check((await text(".in-figs")).includes("To recover") && (await text(".in-figs")).includes("To win"), "To recover and To win");
    check(!/\b1 d\b/.test(await text("main")), "the update time reads in words");
  });

  await step("columns", async () => {
    await tab("win");
    const heads = await page.locator(".in-table thead th").allInnerTexts();
    check(["Impressions", "Clicks", "Position", "Change"].every((h) => heads.some((x) => x.includes(h))), `real columns (${heads.join(" | ")})`);
    check(!heads.join(" ").includes("Key number"), "no Key number");
    check((await count(".in-table tbody tr .btn")) === 0, "no repeated Open button");
    const rows = await page.locator(".in-table tbody tr").evaluateAll((trs) => trs.slice(0, 40).map((tr) => { const pos = tr.querySelector("td.in-pos .pos")?.textContent.trim(); const fact = tr.querySelector(".s")?.textContent || ""; return { pos, fact }; }));
    check(rows.length > 0 && rows.every((r) => !r.pos || !new RegExp(`position ${r.pos}\\b`).test(r.fact)), "a position in its column isn't said again under the name");
    await shot("02-can-win");
  });

  await step("Rank and clicks is a filter of Falling and Can win", async () => {
    await tab("falling");
    check((await text('[data-in-filter="mix"]')).includes("Rank and clicks"), "the filter is named Rank and clicks");
    await filter("mix");
    await shot("03-mix-falling");
    const head = await text(".in-mix-answer .ov-ans-head");
    check(/Tracked keywords\s+\d+/.test(head) && /With Search Console data\s+\d+/.test(head), `totals as figures on top of the list (${head.replace(/\s+/g, " ")})`);
    check(!/Of \d+ tracked keywords|look like fresh drops|rivals lead on/i.test(await text(".in-mix-head")), "no packed sentence of numbers (owner's rule)");
    const mixRows = await page.locator(".in-mix-rows li").allInnerTexts();
    check(mixRows.some((r) => /Checked in the last \d+ days\s+\d+/.test(r)), `how much rests on real checks is a row (${mixRows.map((r) => r.replace(/\s+/g, " ")).join(" | ")})`);
    check(mixRows.some((r) => /Just dropped\s+\d+/.test(r)) && mixRows.some((r) => /Rivals ahead\s+\d+/.test(r)), "drops and rivals are rows with a bar");
    const heads = await page.locator(".in-mix-table thead").innerText();
    check(["Search Console", "Last check", "Who's above"].every((h) => heads.includes(h)), "the rank check sits beside Search Console, with who's above");
    const lost = await kindsShown();
    console.log("     falling:", lost.join(" / "));
    for (const k of ["Just dropped", "Rival passed you", "Another page shown"]) check(lost.includes(k), `${k} is listed under Falling`);
    check((await page.locator(".in-mix-table .in-season").allInnerTexts()).includes("Check it"), "a drop seen once says Check it");
    check((await text(".in-mix-table .in-pages")).includes("Shown") && (await text(".in-mix-table .in-pages")).includes("Clicked"), "another page shown names both pages");
    const names = await page.locator(".in-mix-table tbody .t").allInnerTexts();
    check(new Set(names).size === names.length, "each keyword shows once");

    await tab("win");
    await filter("mix");
    await shot("04-mix-win");
    const win = await kindsShown();
    console.log("     can win:", win.join(" / "));
    for (const k of ["Almost there, both agree", "Ranked, not clicked", "Rivals lead, people search it"]) check(win.includes(k), `${k} is listed under Can win`);
    check((await page.locator(".in-mix-table .pos-none").allInnerTexts()).some((x) => x.includes(">10")), "beyond the depth shows >10");
    check(!win.includes("Worth tracking"), "Worth tracking stays out of the main list");
    await page.click("[data-in-small]");
    await page.waitForTimeout(900);
    await shot("05-mix-smaller");
    const small = (await page.locator(".in-small-table tbody tr").allInnerTexts()).join("\n");
    check(small.includes("Worth tracking") && small.includes("Tracked, no searches"), "Worth tracking and Tracked, no searches wait under the smaller findings");
    await page.click("[data-in-small]");
    await page.waitForTimeout(600);
  });

  await step("search and sort", async () => {
    await page.fill(`[data-tp-search][data-tp-key="in"]`, "boot polish");
    await page.waitForTimeout(600);
    check((await page.locator(".in-mix-table tbody tr").count()) === 1, "search finds one keyword");
    await page.fill(`[data-tp-search][data-tp-key="in"]`, "");
    await page.waitForTimeout(600);
    await page.click("[data-in-sort]");
    await page.waitForTimeout(400);
    const v = (await page.locator(".in-mix-table td.in-stake-col").allTextContents()).map((x) => Number(x.replace(/[^\d]/g, "")) || 0);
    check(v.length > 1 && v.every((x, i) => i === 0 || x >= v[i - 1]), "the heading turns the order round");
    await page.click("[data-in-sort]");
    await page.waitForTimeout(400);
  });

  await step("one keyword", async () => {
    await tab("falling");
    await filter("mix");
    await page.locator(".in-mix-table tbody tr", { hasText: "shoe laces" }).first().click();
    await page.waitForSelector("#panel .in-serp", { timeout: 4000 });
    await page.waitForTimeout(400);
    await shot("08-panel", false);
    check((await text("#panel .in-serp")).includes("rival-one.test"), "the panel lists who ranks");
    check((await count("#panel .in-serp li.mine")) === 1, "you are marked");
    check((await count("#panel [data-in-track]")) === 0, "already tracked: no Track button");
    check((await count("#panel [data-in-task]")) === 1, "Create a task is there");
    check((await text("#panel .in-do")).length > 20, "what to do");
    await page.keyboard.press("Escape");
    await page.waitForTimeout(500);
    check((await count("#panel")) === 0, "Esc closes it");
  });

  await step("the AI answer depends on what was read", async () => {
    await tab("win");
    await filter("mix");
    await page.locator(".in-mix-table tbody tr", { hasText: "red shoes" }).first().click();
    await page.waitForSelector("#panel .in-do", { timeout: 4000 });
    check((await text("#panel .in-do")).includes("AI Overview takes these clicks"), "AI Overview named as the cause");
    await page.keyboard.press("Escape");
    await page.waitForTimeout(500);
  });

  await step("not useful, then keyboard", async () => {
    const before = await page.locator(".in-mix-table tbody .t").allInnerTexts();
    await page.locator(".in-mix-table tbody tr", { hasText: "boot polish" }).first().click();
    await page.waitForSelector("#panel [data-in-dismiss]", { timeout: 4000 });
    await page.click("#panel [data-in-dismiss]");
    await page.waitForTimeout(1000);
    const after = await page.locator(".in-mix-table tbody .t").allInnerTexts();
    check(before.includes("boot polish") && !after.includes("boot polish"), "Not useful takes it off the list");
    await page.locator(".in-mix-table tbody tr").first().focus();
    await page.keyboard.press("Enter");
    await page.waitForSelector("#panel", { timeout: 4000 });
    await page.waitForTimeout(400);
    check((await count("#panel")) === 1, "Enter opens a row");
    await page.keyboard.press("Escape");
    await page.waitForTimeout(500);
  });

  await step("French", async () => {
    await page.goto(`${BASE}?flow=${Date.now()}d#insights`);
    await pickSite();
    await menu(page, "lang");
    await page.waitForTimeout(800);
    check((await text('[data-in-filter="mix"]')).includes("Positions et clics"), "the filter is in French");
    await filter("mix");
    await shot("09-fr");
    check(/Mots-clés suivis\s+\d+/.test(await text(".in-mix-answer")) && /Vérifiés ces \d+ derniers jours/.test(await text(".in-mix-rows")), "the figures are in French");
    check(!(await text("main")).includes("Variation"), "the link beside the countries isn't turned into the column's word");
    await menu(page, "lang");
    await page.waitForTimeout(400);
  });

  for (const [width, name] of [[1000, "10-medium"], [641, "11-small"], [390, "12-phone"]]) {
    await step(`width ${width}`, async () => {
      await page.setViewportSize({ width, height: 844 });
      await page.waitForTimeout(700);
      await shot(name);
      check(!(await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1)), `no sideways scroll at ${width}`);
    });
  }

  const real = problems.filter((p) => !p.includes("404 (NOT FOUND)"));
  check(real.length === 0, `no script errors${real.length ? `: ${real.slice(0, 3).join(" | ")}` : ""}`);
  check(failed.length === 0, `no failed requests${failed.length ? `: ${failed.slice(0, 3).join(" | ")}` : ""}`);
  await browser.close();
  console.log(fails.length ? `\n${fails.length} failed` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})();
