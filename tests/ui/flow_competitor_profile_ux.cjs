// The Competitors screens the owner found hard on 2026-11-09: open a competitor from its card (Open, or the rail's arrow when the cards are folded),
// a chart that keeps its size, honest "You" values, questions with Show more and a Task, and links added from the profile.
// Run against the demo world: DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/app_server.py --port 8263
const { open } = require("./pw.cjs");
const { openProfileTab } = require("./profile_tabs.cjs"); // four profile tabs since 2026-12-24: old tab names open where they went
const fs = require("fs");
const path = require("path");
const BASE = process.argv[2] || "http://127.0.0.1:8263/";
const OUT = path.resolve("var/ui-competitor-profile-ux") + "/";
fs.mkdirSync(OUT, { recursive: true });
let bad = 0;
const fakeQuestions = (host, about) => { const groups = Array.from({ length: 25 }, (_, i) => ({ url: `https://${host}/guide/p-${i + 1}`, title: `Page ${i + 1} about ${i < 15 ? about : "the weather"}`, questions: Array.from({ length: i % 3 ? 2 : 5 }, (_, k) => `Question ${i + 1}.${k + 1} about ${i < 15 ? about : "the weather"}?`), other: [], related: i < 15, score: i < 15 ? 1 : 0 })); return { judged: true, dropped: 4, groups, related: groups.filter((g) => g.related).reduce((n, g) => n + g.questions.length, 0), total: groups.reduce((n, g) => n + g.questions.length, 0) }; };
const check = (name, ok, extra = "") => { if (!ok) bad += 1; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${extra !== "" ? `  [${extra}]` : ""}`); };
(async () => {
  const { browser, page, problems } = await open({ width: 1600, height: 1000 });
  const missing = [];
  page.on("response", (r) => { if (r.status() === 404 && !r.url().endsWith("/api/auth/me")) missing.push(r.url()); }); // the demo world has no sign-in
  const settle = (ms = 1200) => page.waitForTimeout(ms);
  const tab = async (id) => { await openProfileTab(page, id); await settle(500); };
  const onProfile = () => page.evaluate(() => Boolean(document.querySelector("[data-pt-tab]")));
  const count = (sel) => page.evaluate((s) => document.querySelectorAll(s).length, sel);

  // The real default (2026-12-24): Competitors lists its competitors as cards, each with its own Open; folded to a rail of
  // logos, each logo has a small arrow that opens it. (The table of the fuller screens, #cs-rivals-table, is not drawn.)
  const toList = async () => { await page.goto("about:blank"); await page.goto(BASE + "#competitors/summary?site=site-one.example"); await page.waitForSelector("#cs-rivals-list .cs-card[data-cs-card]", { timeout: 15000 }); await settle(); };
  const unfold = async () => { if (await page.$('[data-cs-slim][aria-pressed="true"]')) { await page.click("[data-cs-slim]"); await settle(300); } };
  const openFirst = async () => { await toList(); await unfold(); await page.click("#cs-rivals-list .cs-card[data-cs-card] .cs-card-open"); await settle(1800); };
  await toList(); await unfold();
  await page.locator("#cs-rivals-list").screenshot({ path: OUT + "1-summary-rivals.png" });
  const first = await page.evaluate(() => document.querySelector("#cs-rivals-list .cs-card[data-cs-card] .cs-card-name")?.textContent.trim());
  check("the competitor's card carries its name and an Open button", Boolean(first) && (await count("#cs-rivals-list .cs-card[data-cs-card] .cs-card-open")) > 0, first);

  await page.click("#cs-rivals-list .cs-card[data-cs-card] .cs-card-open");
  await settle(1800);
  check("Open on the card opens the competitor", await onProfile());

  await toList();
  if (!(await page.$('[data-cs-slim][aria-pressed="true"]'))) { await page.click("[data-cs-slim]"); await settle(300); }
  await page.hover("#cs-rivals-list .cs-card[data-cs-card]");
  await page.click("#cs-rivals-list .cs-card[data-cs-card] .cs-rail-open");
  await settle(1800);
  check("folded to logos, the arrow beside a logo opens it", await onProfile());

  // Activity: one key, a chart of fixed height, labels at their real size.
  await tab("activity");
  const chart = await page.evaluate(() => {
    const plot = document.querySelector(".pt-plot"), tick = document.querySelector(".pt-tick span");
    return plot && { h: plot.getBoundingClientRect().height, font: tick ? getComputedStyle(tick).fontSize : "", legends: document.querySelectorAll(".pt-legend").length, you: document.querySelectorAll(".pt-bar-you").length, note: Boolean(document.querySelector(".pt-panel .pt-note")) };
  });
  // Since 2026-11-10 the chart only draws with pages in 3 or more months (F14 of the Fable review); fewer months are said in one sentence.
  const fewMonths = await page.evaluate(() => document.querySelector(".pt-few-months")?.textContent || "");
  if (fewMonths) {
    const publishPlot = await page.evaluate(() => Boolean(document.querySelector('.pt-chart-wrap[data-pt-series="months"] .pt-plot')));
    const fewTable = await page.evaluate(() => Boolean(document.querySelector(".pt-few-months table.pt-side-table tr.pt-row-them")));
    check("too few months: the figures are a small You/Them table, no empty 12-month axis", fewTable && /\d{4}/.test(fewMonths) && !publishPlot, fewMonths.replace(/\s+/g, " ").slice(0, 80));
    // The chart's own rules still have to hold when it is drawn: made-up months on the real answer (the demo competitor has too few), then the same checks.
    const INSIGHTS = "**/api/competitors/*/insights**";
    await page.route(INSIGHTS, async (r) => { const a = await (await r.fetch()).json(); (a.rhythm?.months || []).forEach((m, i) => { m.theirs = (i % 4) + 1; }); await r.fulfill({ json: a }).catch(() => {}); });
    await openFirst();
    await tab("activity");
    await page.mouse.move(2, 2);
    const made = await page.evaluate(() => {
      const plot = document.querySelector(".pt-plot"), tick = document.querySelector(".pt-tick span"), tip = document.querySelector("#pt-tip");
      return plot && { h: plot.getBoundingClientRect().height, font: tick ? getComputedStyle(tick).fontSize : "", legends: document.querySelectorAll(".pt-legend").length, you: document.querySelectorAll(".pt-bar-you").length, note: Boolean(document.querySelector(".pt-panel .pt-note")), months: document.querySelectorAll(".pt-month").length, tipShown: Boolean(tip) && getComputedStyle(tip).display !== "none" };
    });
    check("with months to draw, the chart is 200px tall at 1600px wide", made && Math.round(made.h) === 200, made?.h);
    check("axis numbers are 12px, the floor", made?.font === "12px", made?.font);
    check("no second legend", made?.legends === 0, made?.legends);
    check("'You' bars only when my pages are read, else a note says why", (made?.you > 0) !== made?.note, `you bars ${made?.you}, note ${made?.note}`);
    check("the empty hover label stays hidden until a month is hovered (it showed as a hollow circle)", made && made.tipShown === false, JSON.stringify(made));
    await page.unroute(INSIGHTS);
  } else {
    check("the chart is 200px tall at 1600px wide", chart && Math.round(chart.h) === 200, chart?.h);
    check("axis numbers are 12px, the floor", chart?.font === "12px", chart?.font);
    check("no second legend", chart?.legends === 0, chart?.legends);
    check("'You' bars only when my pages are read, else a note says why", (chart?.you > 0) !== chart?.note, `you bars ${chart?.you}, note ${chart?.note}`);
  }
  if ((await count(".pt-month")) > 5) {
    await page.locator(".pt-month").nth(5).hover();
    await settle(300);
    const tip = await page.evaluate(() => {
      const m = document.querySelectorAll(".pt-month")[5], t = m?.closest(".pt-chart-wrap")?.querySelector(".pt-tip");
      if (!t || t.hidden) return null;
      const a = t.getBoundingClientRect(), b = m.getBoundingClientRect();
      return { dx: Math.round(Math.abs((a.left + a.width / 2) - (b.left + b.width / 2))), text: t.textContent };
    });
    check("hovering a month shows its label above that month", tip && tip.dx < 3, JSON.stringify(tip));
  }
  await page.locator(".pt-panel section.card").first().screenshot({ path: OUT + "2-activity-chart.png" });

  // Pages: the sections table with no sentence over it (2026-11-12); questions on their own tab, a Task each.
  await tab("pages");
  const sectionsLead = await page.evaluate(() => document.querySelector(".pt-panel .pt-lead")?.textContent || "");
  const oldDot = await page.evaluate(() => [...document.querySelectorAll(".pt-panel td")].some((td) => /\d+\s·\s\d+/.test(td.textContent)));
  await tab("questions");
  const pages = await page.evaluate(() => ({
    qRows: document.querySelectorAll("#pt-questions > li").length,
    qTasks: document.querySelectorAll("#pt-questions > li .pt-act button").length,
    more: Boolean(document.querySelector("[data-pt-q-more]")),
    foot: document.querySelector('[data-tp-foot="pt-q"] .tp-range')?.textContent || "",
  }));
  check("sections: no packed sentence over the table", !/Most of their pages are in/.test(sectionsLead), sectionsLead);
  check("no more '157 · 0' cells", !oldDot);
  check("each page of questions has one Task button", pages.qRows > 0 && pages.qTasks === pages.qRows, `${pages.qTasks}/${pages.qRows}`);
  // Since 2026-11-10 long lists have pages (table-pages.js) instead of Show more: the footer gives the real total.
  check("questions come in pages with the total, no Show more", !pages.more && new RegExp(`^1–${pages.qRows} of \\d+ pages?$`).test(pages.foot.trim()), pages.foot);
  await page.screenshot({ path: OUT + "3-pages-tab.png", fullPage: true });

  // Their site: no wall of dashes; links can be added from here.
  await tab("site");
  const site = await page.evaluate(() => ({
    missing: document.querySelectorAll(".pt-missing li").length,
    upload: Boolean(document.querySelector("[data-pt-links-upload]")),
    add: Boolean(document.querySelector("[data-pt-links-add]")),
    allDashRows: [...document.querySelectorAll(".pt-vs tbody tr")].filter((tr) => [...tr.querySelectorAll("td")].every((td) => td.textContent.trim() === "—")).length,
  }));
  check("no row is only dashes", site.allDashRows === 0, site.allDashRows);
  check("links can be uploaded and added from the profile", site.upload && site.add, JSON.stringify(site));
  await page.screenshot({ path: OUT + "4-their-site.png", fullPage: true });
  if (site.add) {
    await page.click("[data-pt-links-add]");
    await settle(600);
    check("Add a linking site opens the add panel", await page.evaluate(() => Boolean(document.querySelector("#cg-edit-domain"))));
    await page.screenshot({ path: OUT + "5-add-linking-site.png" });
  }

  // The owner's live case: their own pages aren't read, 79 questions, no Moz yet. Same server answer, reshaped.
  await page.route("**/api/competitors/*/insights*", async (route) => {
    const reply = await route.fetch();
    const body = await reply.json();
    body.facts = { ...body.facts, my_pages: 0, my_reading: null, da: null, my_da: null, popularity: null, my_popularity: null, moz_links: null, my_moz_links: null };
    body.rhythm = { ...body.rhythm, months: (body.rhythm?.months || []).map((m, i) => ({ ...m, theirs: [1, 0, 0, 15, 45, 5, 33, 28, 20, 20, 20, 1][i] ?? 0, mine: 0 })) };
    body.sections = [["/new-article/", 157, 53], ["/fr/", 48, 0], ["/", 26, 0], ["/services/", 17, 0]].map(([path, pages, n]) => ({ path, pages, my_pages: 0, new_90d: n, last_change: null }));
    body.questions = fakeQuestions("rival-one.example", "accounting in Dubai");
    await route.fulfill({ response: reply, json: body });
  });
  await openFirst();
  await page.waitForSelector("[data-pt-tab]", { timeout: 15000 });
  await settle();
  await tab("activity");
  const lone = await page.evaluate(() => ({ you: document.querySelectorAll(".pt-bar-you").length, note: document.querySelector(".pt-panel .pt-note")?.textContent || "", youWord: /You\b/.test(document.querySelector(".pt-facts-row")?.textContent || "") }));
  check("not read: no 'You' bars or figures, and the note says why", lone.you === 0 && !lone.youWord && /yours are read tonight for the first time/.test(lone.note), JSON.stringify(lone));
  await page.locator(".pt-panel .pt-rhythm section.card").first().screenshot({ path: OUT + "6-activity-not-read.png" });
  await tab("questions");
  // 25 pages of questions, 15 on my topics: all 15 on the first page (pages of 25), one Task each, the 10 off-topic pages folded.
  const q = { rows: await count("#pt-questions > li"), tasks: await count("#pt-questions > li .pt-act button"), lead: await page.locator(".pt-panel section.card:has(#pt-questions) .pt-lead").first().innerText(), badge: await page.locator(".pt-panel .pt-count-tag").innerText().catch(() => "") };
  check("questions: the 15 pages on my topics first, one Task each", q.rows === 15 && q.tasks === 15, JSON.stringify(q));
  check("questions: a badge counts the ones on my topics; the lead says my pages aren't read", /^\d+ on your topics$/.test(q.badge.trim()) && /15 pages of theirs/.test(q.lead) && /Your pages aren't read yet/.test(q.lead), JSON.stringify(q));
  check("questions: a page shows 3 questions, then +n more", (await page.locator("#pt-questions > li").first().locator(".pt-qlist li").count()) === 3 && /\+2 more/.test(await page.locator("#pt-questions > li").first().innerText()));
  check("the pages footer counts the 15 pages on my topics", /1–15 of 15 pages/.test(await page.locator('[data-tp-foot="pt-q"] .tp-range').innerText()));
  check("off-topic pages are folded behind one button", (await count(".pt-qpages-other > li")) === 0 && /Show \d+ questions on other topics/.test(await page.locator("[data-pt-q-others]").innerText()));
  await page.click("[data-pt-q-others]");
  await settle(300);
  check("that button shows the 10 off-topic pages", (await count(".pt-qpages-other > li")) === 10);
  await page.locator(".pt-panel section.card:has(#pt-questions)").screenshot({ path: OUT + "8-questions.png" });
  await tab("pages");
  const sec = await page.evaluate(() => ({ lead: document.querySelector(".pt-panel .pt-lead")?.textContent || "", first: document.querySelector(".pt-panel section.card:last-of-type tbody tr")?.textContent || "", heads: [...document.querySelectorAll(".pt-panel section.card:last-of-type thead th")].map((th) => th.textContent) }));
  check("sections: biggest folder first, no sentence, no 'Your pages' or empty 'Last change' column", !sec.lead && /new-article/.test(sec.first) && !sec.heads.includes("Your pages") && !sec.heads.includes("Last change"), JSON.stringify(sec));
  await page.locator(".pt-panel section.card").last().screenshot({ path: OUT + "7-sections-not-read.png" });
  await tab("questions");
  const firstTask = page.locator("#pt-questions > li .pt-act button").first();
  await firstTask.click();
  await settle(700);
  const taskTitle = await page.evaluate(() => document.querySelector("#panel input, .panel input")?.value || "");
  check("a page's Task opens a task already named", /Answer 5 questions from .*p-1 on your site/.test(taskTitle), taskTitle);
  await page.keyboard.press("Escape");
  await settle(400);
  await tab("site");
  await page.locator(".pt-panel section.card").first().screenshot({ path: OUT + "9-strength-nothing.png" });
  await page.unroute("**/api/competitors/*/insights*");

  const real = problems.filter((p) => !/Failed to load resource: .*404/.test(p));
  check("no browser errors", real.length === 0, real.slice(0, 3).join(" | "));
  check("no missing routes", missing.length === 0, missing.slice(0, 3).join(" | "));
  await browser.close();
  console.log(bad ? `${bad} FAILED` : "all passed");
  process.exit(bad ? 1 : 0);
})();
