// Today in the new design, the eight fixes of 2026-12-24, driven by hand like a normal user: Task and Mark seen on every
// to-do row, Urgent rows first and never behind "All N", other sites' Urgent rows, See why and Open finding open the
// finding's panel, no link saves a period, links keep the site, Today draws after a site is added, "Not checked yet".
//   DB_NAME_TEST=test_build_b_test .venv/bin/python tests/ui/app_server.py --port 8372 &
//   DB_NAME_TEST=test_build_b_test .venv/bin/python tests/ui/seed_today_ocean_fixes.py
// Run: BASE=http://127.0.0.1:8372 SEOCC_REAL_DEFAULT=1 node tests/ui/flow_today_ocean_fixes.cjs [folder for screenshots]
// It adds a site (new-site-<number>.example) and two tasks, and marks one row as seen then undoes it: start from a fresh harness.
const fs = require("fs");
const { open, menu } = require("./pw.cjs");

const BASE = (process.env.BASE || "http://127.0.0.1:8372").replace(/\/$/, "");
const OUT = process.argv[2] || "";
if (OUT) fs.mkdirSync(OUT, { recursive: true });
const fails = [];
const check = (ok, what, extra = "") => { console.log(`${ok ? "ok  " : "FAIL"} ${what}${extra !== "" ? `  [${String(extra).slice(0, 260)}]` : ""}`); if (!ok) fails.push(what); };
const settle = (page, ms = 1200) => page.waitForTimeout(ms);
async function shot(page, name, sel = "") {
  if (!OUT) return;
  if (sel && (await page.locator(sel).count())) { await page.locator(sel).first().screenshot({ path: `${OUT}/${name}.png` }); return; }
  await page.screenshot({ path: `${OUT}/${name}.png` });
}
const has = async (page, sel) => (await page.locator(sel).count()) > 0;
const words = async (page, sel) => ((await page.locator(sel).first().textContent()) || "").replace(/\s+/g, " ").trim();
const where = (page) => page.evaluate(() => ({ hash: location.hash, site: window.UI.siteHostPicked(), route: window.UI.state.route, period: window.UI.state.rng.preset, saved: localStorage.getItem("seocc2-range"), panel: document.querySelector("#panel")?.textContent.replace(/\s+/g, " ").trim().slice(0, 120) || "" }));
const today = async (page, site = "site-one.example") => { await page.goto(`${BASE}/#today${site ? `?site=${site}` : ""}`); await settle(page, 300); await page.reload(); await page.waitForSelector("#cb-todo"); await settle(page, 1500); };
const showAll = async (page) => { await page.evaluate(() => { if (!window.UI.state.attentionAll) document.querySelector("#show-all")?.click(); }); await settle(page, 400); };
const rows = (page) => page.locator("#cb-todo .cb-todo-list > li").evaluateAll((list) => list.map((li) => {
  const box = (el) => el?.getBoundingClientRect(), t = li.querySelector(".cb-t"), w = li.querySelector(".cb-w"), acts = li.querySelector(".cb-acts");
  const seen = (el) => { if (!el) return false; const s = getComputedStyle(el), b = box(el); return s.visibility !== "hidden" && Number(s.opacity) > 0.9 && b.width > 20 && b.height > 20; };
  return {
    title: t.textContent.trim(), urgent: li.classList.contains("cb-sev-crit"), buttons: [...acts.children].map((b) => b.textContent.trim()),
    task: seen(acts.querySelector("[data-task-find]")), markSeen: seen(acts.querySelector("[data-lv-seen], [data-lv-drop]")),
    under: box(acts).top >= box(w).bottom - 1, titleWide: box(t).width >= box(li).width - 70, inside: box(acts).right <= box(li).right + 1,
  };
}));

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 1000 });
  const missing = [];
  page.on("response", (r) => { if (r.status() === 404) missing.push(r.url().replace(BASE, "")); });

  // ---- 1 and 2: the to-do rows -----------------------------------------------------------------------------------
  await today(page);
  check((await page.evaluate(() => document.documentElement.dataset.brand)) === "ocean", "the new design is on");
  let list = await rows(page);
  const urgentTotal = await page.evaluate(() => fetch("/api/today?site_id=1").then((r) => r.json()).then((d) => d.todo.filter((x) => x.severity === "crit").length));
  check(urgentTotal > 5, "the seed gives more than five Urgent rows", urgentTotal);
  check(list.filter((r) => r.urgent).length === urgentTotal, "2: every Urgent row shows before All N", `${list.filter((r) => r.urgent).length} of ${urgentTotal}`);
  check(list.every((r) => r.urgent), "2: nothing else is shown among them before All N", list.map((r) => r.urgent));
  check(/health fell/.test(list.map((r) => r.title).join("|")), "2: the Urgent health row is not behind All N");
  check(await has(page, "#show-all"), "All N is still there for the rest");
  await showAll(page);
  list = await rows(page);
  const firstOther = list.findIndex((r) => !r.urgent);
  check(firstOther === urgentTotal && list.slice(firstOther).every((r) => !r.urgent), "2: Urgent rows come first, whatever their kind", list.map((r) => (r.urgent ? "U" : "w")).join(""));
  check(list.every((r) => r.task && r.markSeen), "1: every row has Task and Mark seen, in view without hovering", list.filter((r) => !(r.task && r.markSeen)).map((r) => `${r.title}: ${r.buttons}`).join(" / "));
  check(list.every((r) => r.under && r.titleWide), "1: the buttons sit on their own line under the reason, the title keeps the width", list.filter((r) => !(r.under && r.titleWide)).map((r) => r.title).join(" / "));
  await shot(page, "1-todo-1440", "#cb-todo");

  // Task: the form opens with the row's title; saved, the button says Open task.
  const target = list.find((r) => /health fell/.test(r.title)).title;
  const rowOf = (title) => `xpath=//li[.//span[contains(@class,"cb-t") and normalize-space()="${title}"]]`;
  await page.click(`${rowOf(target)}//button[@data-task-find]`); await page.waitForSelector("#task-form"); await settle(page, 400);
  const formTitles = await page.locator("#task-form input").evaluateAll((list) => list.map((i) => i.value).join("|"));
  check(formTitles.includes("health fell"), "1: Task opens the task form with the row's title", formTitles);
  await shot(page, "1-task-form");
  await page.click("#task-save"); await settle(page, 1800);
  await page.keyboard.press("Escape"); await settle(page, 600);
  await today(page); await showAll(page);
  const taskWord = await words(page, `${rowOf(target)}//button[@data-task-find]`);
  check(taskWord === "Open task", "1: a row that has a task says Open task", taskWord);
  await shot(page, "1-open-task", "#cb-todo");

  // Mark seen: the row goes, the message offers Undo, Undo brings it back.
  const gone = list.find((r) => /is down/.test(r.title)).title;
  await page.click(`${rowOf(gone)}//button[@data-lv-seen or @data-lv-drop]`); await settle(page, 2200);
  check(!(await rows(page)).some((r) => r.title === gone), "1: Mark seen takes the row off the list");
  check((await words(page, "#toasts")).includes("Marked as seen"), "1: and says so, with Undo");
  await page.click(".toast [data-undo]"); await settle(page, 2500);
  await showAll(page);
  check((await rows(page)).some((r) => r.title === gone), "1: Undo brings it back");

  // ---- 3: other sites' Urgent rows ------------------------------------------------------------------------------------
  const others = await page.locator("#cb-todo .cb-other li .cb-ot").evaluateAll((l) => l.map((x) => x.textContent.replace(/\s+/g, " ").trim()));
  check(others.some((x) => /site-two\.example: the domain name expires/.test(x)) && others.some((x) => /site-three\.example: the security certificate expires/.test(x)), "3: other sites' Urgent rows show, each naming its site", others.join(" / "));
  check(!others.some((x) => /site-one\.example/.test(x)), "3: this site's own rows are not repeated there");
  await shot(page, "3-other-sites", "#cb-todo .cb-other");
  await page.click('#cb-todo .cb-other li:has-text("site-three.example") a.btn'); await settle(page, 2000);
  let at = await where(page);
  check(at.site === "site-three.example" && at.route === "health", "3: its button opens it on that site", JSON.stringify(at));
  await page.goBack(); await settle(page, 1800);
  at = await where(page);
  check(at.route === "today" && at.site === "site-one.example", "3: Back returns to Today on the first site", JSON.stringify(at));
  await today(page, ""); // All sites: one list, no second block
  check(!(await has(page, "#cb-todo .cb-other")), "3: on All sites there is no separate block");

  // ---- 4: See why, and Open finding from a task ------------------------------------------------------------------------
  await today(page); await showAll(page);
  const whyRow = '#cb-todo li:has(a[href^="#insights/"])';
  const whyTitle = await words(page, `${whyRow} .cb-t`);
  const query = (whyTitle.match(/“(.+?)”/) || [])[1] || "";
  await page.locator(`${whyRow} a[href^="#insights/"]`).first().click(); await settle(page, 2500);
  at = await where(page);
  check(at.route === "insights" && at.site === "site-one.example" && Boolean(at.panel) && at.panel.includes(query), "4: See why opens the finding's panel on Insights", JSON.stringify(at));
  await shot(page, "4-see-why");
  await page.goBack(); await settle(page, 1800);
  at = await where(page);
  check(at.route === "today" && !at.panel, "4: Back from the finding returns to Today", JSON.stringify(at));
  // The same address opened cold (a pasted link, a reload): the panel opens too.
  const findingId = await page.locator(`${whyRow} a[href^="#insights/"]`).first().evaluate((a) => a.getAttribute("href").match(/#insights\/(\d+)/)[1]);
  await page.goto("about:blank"); await page.goto(`${BASE}/#insights/${findingId}?site=site-one.example`); await settle(page, 3500);
  at = await where(page);
  check(at.route === "insights" && at.panel.includes(query), "4: the finding's address opened cold opens its panel", JSON.stringify(at));
  await today(page);
  // A task made from the same row, then its Open finding.
  await showAll(page);
  await page.locator(`${whyRow} [data-task-find]`).first().click(); await page.waitForSelector("#task-form"); await settle(page, 300);
  await page.click("#task-save"); await settle(page, 1800);
  if (!(await has(page, "[data-task-go]"))) { await page.keyboard.press("Escape"); await settle(page, 500); await showAll(page); await page.locator(`${whyRow} [data-task-find]`).first().click(); await settle(page, 1200); }
  check(await has(page, "[data-task-go]"), "the task shows Open finding");
  await page.locator("[data-task-go]").first().click(); await settle(page, 2800);
  at = await where(page);
  check(at.route === "insights" && at.panel.includes(query) && /Insight/.test(at.panel), "4: Open finding from the task opens the finding's panel", JSON.stringify(at));
  await shot(page, "4-open-finding-from-task");

  // ---- 5: no link saves a period -----------------------------------------------------------------------------------
  await today(page); await showAll(page);
  const before = await where(page);
  await page.locator("#cb-todo [data-today-page]").first().click(); await settle(page, 3000);
  at = await where(page);
  check(at.route === "overview" && at.period === "7d", "5: See page shows its own 7 days", JSON.stringify(at));
  check(at.saved === before.saved, "5: and saves nothing", `${before.saved} → ${at.saved}`);
  await shot(page, "5-see-page-7-days");
  const toToday = '#sidebar [data-nm-route="today"], #sidebar [data-go="today"]';
  await page.locator(toToday).first().click(); await settle(page, 2200);
  at = await where(page);
  check(at.route === "today" && at.period === "28d" && (await words(page, '.head-period [aria-pressed="true"]')) === "28 days", "5: back on Today the app is still on 28 days", JSON.stringify(at));
  await page.reload(); await page.waitForSelector("#cb-todo"); await settle(page, 1200);
  check((await where(page)).period === "28d", "5: and after a reload");
  // An address that names dates shows them, and saves nothing either.
  await page.goto(`${BASE}/#overview?site=site-one.example&range=7d`); await settle(page, 300); await page.reload(); await settle(page, 2500);
  at = await where(page);
  check(at.period === "7d" && at.saved === before.saved, "5: an address with dates shows them without saving them", JSON.stringify(at));
  await page.locator(toToday).first().click(); await settle(page, 2200);
  check((await where(page)).period === "28d", "5: leaving that view gives the app's period back");
  // The period buttons do save.
  await page.click('.head-period [data-preset="7d"]'); await settle(page, 2200);
  at = await where(page);
  check(at.period === "7d" && /"7d"/.test(at.saved || ""), "5: a period button saves the period", JSON.stringify(at));
  await page.click('.head-period [data-preset="28d"]'); await settle(page, 2200);
  // A keyword row leaves the period alone.
  if (await has(page, "[data-today-keyword]")) { await page.locator("[data-today-keyword]").first().click(); await settle(page, 2200); at = await where(page); check(at.period === "28d", "5: a keyword link leaves the period alone", JSON.stringify(at)); }
  else console.log("note no keyword row on Today in the new design (they live on Keywords → Dashboard)");

  // ---- 6: links keep the site --------------------------------------------------------------------------------------
  const links = [["Keywords on page 1 card", "#cb-p1"], ["Keywords", "#cb-pos a.cb-more"], ["Pages", '.cb-row3 a.cb-more[href^="#pages"]'], ["Competitors", ".cb-rivals .cb-ch a.cb-more"],
    ["other edits", ".cb-rivals a.cb-more-under"], ["View all tasks", 'a[href^="#tasks"]'], ["Backlinks to follow up", 'a.stat-row[href^="#backlinks"]'],
    ["Pick lead events", '#cb-todo a[data-settings-tab="sites"]'], ["Pick which are leads", ".ga4-notes a"]];
  for (const [name, sel] of links) {
    await today(page); await showAll(page);
    if (!(await has(page, sel))) { console.log(`note "${name}" is not on Today with this data (${sel})`); continue; }
    await page.locator(sel).first().click(); await settle(page, 1800);
    at = await where(page);
    check(at.site === "site-one.example" && at.route !== "today", `6: "${name}" keeps the site`, JSON.stringify(at));
    await page.goBack(); await settle(page, 1500);
    at = await where(page);
    check(at.route === "today" && at.site === "site-one.example", `6: Back from "${name}" returns to Today on the site`, JSON.stringify(at));
  }
  // Choosing All sites still works, and a link then stays on All sites.
  await today(page);
  await page.click("#site-switch"); await settle(page, 400);
  await page.click('#popover [data-pick-site="all"]'); await settle(page, 2200);
  check((await where(page)).site === null, "6: All sites can still be chosen");
  await page.click("#cb-p1"); await settle(page, 1800);
  check((await where(page)).site === null, "6: and a link from All sites stays on All sites");

  // ---- 1 on a phone ------------------------------------------------------------------------------------------------
  await page.setViewportSize({ width: 390, height: 844 });
  await today(page); await showAll(page);
  list = await rows(page);
  check(list.length > 0 && list.every((r) => r.task && r.markSeen && r.under && r.inside), "1: on a phone every row keeps Task and Mark seen in view, inside the row", list.filter((r) => !(r.task && r.markSeen && r.under && r.inside)).map((r) => r.title).join(" / "));
  check(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), "1: no sideways scroll on a phone");
  await page.evaluate(() => document.querySelector("#cb-todo").scrollIntoView()); await settle(page, 300);
  await shot(page, "1-todo-390");
  await shot(page, "1-todo-390-card", "#cb-todo");
  await page.setViewportSize({ width: 1440, height: 1000 });

  // ---- French --------------------------------------------------------------------------------------------------------
  await today(page);
  await menu(page, "lang"); await settle(page, 1800); await page.keyboard.press("Escape");
  const fr = await words(page, "#cb-todo");
  check(/Urgent sur vos autres sites/.test(fr) && /Marquer vu/.test(fr) && /Tâche/.test(fr), "the new words are in French", fr.slice(0, 160));
  await shot(page, "fr-todo", "#cb-todo");
  await menu(page, "lang"); await settle(page, 1500); await page.keyboard.press("Escape");

  // ---- 7 and 8: a site is added --------------------------------------------------------------------------------------
  await today(page);
  await page.click("#site-switch"); await settle(page, 400);
  await page.click("#popover [data-add-site]"); await page.waitForSelector("#site-form");
  const added = `new-site-${Date.now() % 100000}.example`; // a new name each run, so the flow can run twice on one harness
  await page.fill("#site-address", `https://${added}/`);
  await page.click("#site-save"); await settle(page, 3500);
  const behind = await page.evaluate(() => ({ panel: Boolean(document.querySelector("#panel")), drawn: Boolean(document.querySelector("#cb-todo")), busy: Boolean(document.querySelector('#page [aria-busy="true"]')) }));
  check(behind.panel && behind.drawn && !behind.busy, "7: Today is drawn behind the new site's setup panel, not left on grey boxes", JSON.stringify(behind));
  await shot(page, "7-after-adding-a-site");
  if (behind.panel) { await page.keyboard.press("Escape"); await settle(page, 1500); }
  at = await where(page);
  const drawn = await page.evaluate(() => ({ todo: Boolean(document.querySelector("#cb-todo")), busy: Boolean(document.querySelector('#page [aria-busy="true"]')) }));
  check(at.site === added && drawn.todo && !drawn.busy, "7: Today is drawn for the new site without a reload", JSON.stringify({ ...at, ...drawn }));
  await shot(page, "7-today-drawn");
  const todoWords = await words(page, "#cb-todo"), rivalWords = await words(page, ".cb-rivals"), pageWords = await words(page, "#page");
  check(/Not checked yet/.test(todoWords) && !/Nothing needs you today/.test(todoWords), "8: nothing read yet: Do these first says Not checked yet", todoWords.slice(0, 200));
  check(/Not checked yet/.test(rivalWords) && !/No rival changes/.test(rivalWords), "8: competitors never read: Not checked yet", rivalWords.slice(0, 160));
  check(!/All clear|Nothing rose much|Nothing fell/.test(pageWords), "8: no all-clear words about things never checked", (pageWords.match(/All clear|Nothing rose much|Nothing fell[^.]*/) || [""])[0]);
  check(/Urgent on your other sites/.test(todoWords), "3: the new site still sees the other sites' Urgent rows");
  await page.evaluate(() => document.querySelector("#cb-todo").scrollIntoView({ block: "center" })); await settle(page, 300);
  await shot(page, "8-not-checked-yet");

  const real = problems.filter((p) => !/404/.test(p));
  check(!real.length, "no errors in the browser", real.join(" | "));
  if (missing.length) console.log(`note 404s: ${[...new Set(missing)].join(", ")}`);
  await browser.close();
  console.log(fails.length ? `\n${fails.length} FAILED:\n- ${fails.join("\n- ")}` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(1); });
