// Today (today-ocean.js, the only Today since the old design went on 2026-12-24), sample and real app, the way a person
// uses it, with screenshots to look at. It replaces the two flows written for the old layout (the old flow_today.cjs and
// flow_today_simple.cjs) and keeps every check of theirs that still means something: the head (date line, period buttons,
// the sources chip), the setup line, the number cards and where they lead, the figures against the server's, the menu
// badge with Mark seen and Undo, All N, one call per visit kept 5 minutes, a slow or failing answer, French, 1024 and
// 390 px, the keyboard, reduced motion. flow_today_ocean_fixes.cjs checks the to-do rows' own rules.
// Needs the real app on a port of your own; the sample is the screens opened as a plain file:
//   DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/app_server.py --port 8230 --slow 0
// Run: node tests/ui/flow_today.cjs <screenshots folder> http://127.0.0.1:8230/ [sample address, default the file]
const { open, menu, nav } = require("./pw.cjs");
const out = process.argv[2] || "var/ui-today";
const SAMPLE = process.argv[4] || `file://${require("path").resolve(__dirname, "../../design/mockups/index.html")}`, REAL = (process.argv[3] || "http://127.0.0.1:8230/").replace(/\/?$/, "/");
require("fs").mkdirSync(out, { recursive: true });
const SITE = "site-one.example";
const fails = [];
let passed = 0;
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); if (ok) passed += 1; else fails.push(what); };
const settle = (page, ms = 700) => page.waitForTimeout(ms);
const shot = (page, name, full = true) => page.screenshot({ path: `${out}/${name}.png`, fullPage: full });
const overflow = (page) => page.evaluate(() => document.documentElement.scrollWidth > innerWidth + 1);
const digits = (s) => { const d = String(s || "").replace(/[^\d]/g, ""); return d ? Number(d) : null; };
const real = (extra = "", site = SITE) => `${REAL}?flow=${Date.now()}${extra}#today${site ? `?site=${site}` : ""}`;
const facts = (page) => page.evaluate(() => ({
  badge: Number(document.querySelector('#sidebar .nav-item[data-area="today"] .count')?.textContent || 0),
  cards: [...document.querySelectorAll(".cb-kpis .cb-kpi")].map((a) => ({ label: a.querySelector(".cb-l")?.textContent.trim(), href: a.getAttribute("href"), fig: a.querySelector(".cb-v b")?.textContent.trim(), sub: a.querySelector(".cb-s")?.textContent.trim() })),
  rows: [...document.querySelectorAll("#cb-todo .cb-todo-list [data-row]")].map((li) => ({ id: li.dataset.row, title: li.querySelector(".cb-t")?.textContent.trim(), sev: li.className })),
  old: document.querySelectorAll(".today-nums, .today-num, .today-verdict, .today-moves, .hero, #hero-plot").length,
  h2: document.querySelector("#cb-hero h2")?.textContent || "",
  pressed: [...document.querySelectorAll("#cb-hero [data-cb-metric]")].filter((b) => b.getAttribute("aria-pressed") === "true").map((b) => b.dataset.cbMetric).join(),
}));
const ready = async (page, ms = 1200) => { await page.waitForSelector(".cb-kpis .cb-kpi", { timeout: 20000 }); await settle(page, ms); };

/* What the sample and the real app share: the number cards, the big chart and its three numbers, Do these first. */
async function shared(page, label) {
  const f = await facts(page);
  check(f.cards.length >= 3 && f.cards.slice(0, 3).map((c) => c.href.split("?")[0]).join() === "#conversions,#channels,#overview", `${label}: number cards for leads, visits and Google clicks, each opening its screen: ${f.cards.map((c) => `${c.label} ${c.fig}`).join(" // ")}`);
  check(f.old === 0, `${label}: nothing of the old Today layout is drawn`);
  check(Boolean(await page.$("#cb-hero .cb-plot svg")) && Boolean(await page.$("#cb-todo")), `${label}: the big chart and Do these first are drawn`);
  for (const [metric, word] of [["visits", /Visit/], ["clicks", /clic/i], ["leads", /Lead|Key event|Demande|clés/]]) {
    await page.click(`#cb-hero [data-cb-metric="${metric}"]`); await settle(page, 250);
    const now = await facts(page);
    check(word.test(now.h2) && now.pressed === metric, `${label}: the chart shows ${metric} when picked: ${now.h2}`);
  }
  check(!(await overflow(page)), `${label}: no sideways scroll at 1440`);
  const order = await page.evaluate(() => { const y = (s) => document.querySelector(s)?.getBoundingClientRect().top ?? -1; return { cards: y(".cb-kpis"), hero: y("#cb-hero"), todo: y("#cb-todo"), rivals: y(".cb-rivals") }; });
  check(order.cards >= 0 && order.cards < order.hero && order.cards < order.todo && (order.rivals < 0 || order.todo < order.rivals), `${label}: order is numbers, then the chart beside the to-do, then the rest`);
}

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 1000 });
  // A server without login answers 404 to who's signed in. That one is expected; any other 404 from the app isn't.
  const missing = [], asked = [];
  page.on("response", (r) => { if (r.status() === 404 && r.url().startsWith(REAL) && !r.url().includes("/api/auth/me")) missing.push(r.url()); });
  page.on("request", (r) => { const m = r.url().match(/\/api\/([^#]*)/); if (m) asked.push(m[1]); });
  const api = (p) => page.evaluate((u) => fetch(u).then((r) => r.json()), `${REAL}api/${p}`);
  const rowOf = (el) => el.evaluate((b) => b.closest("[data-row]").dataset.row);
  const words = (sel) => page.locator(sel).first().innerText();

  // ---- sample
  await page.goto(`${SAMPLE}#today`); await ready(page, 700);
  await shared(page, "sample");
  await shot(page, "sample-1440");
  let f = await facts(page);
  check(f.rows.length > 0, `sample: Do these first has rows: ${f.rows.length}`);
  if (await page.$("#show-all")) {
    await page.click("#show-all"); await settle(page, 300);
    check((await facts(page)).rows.length > f.rows.length, "sample: All N shows every row");
    await page.click("#show-all"); await settle(page, 200);
  }
  for (const [word, route] of [["Leads", "conversions"], ["Visits", "channels"], ["Google clicks", "overview"]]) {
    await page.click(`.cb-kpis a.cb-kpi[href^="#${route}"]`); await settle(page, 500);
    // Channels and Leads became one screen, Traffic and leads: their old addresses land on it (new-menu.js LAND).
    const want = route === "overview" ? "#overview" : "#traffic-dash";
    check(page.url().includes(want), `sample: ${word} opens ${want}: ${page.url().split("#")[1]}`);
    await page.goto("about:blank"); await page.goto(`${SAMPLE}#today`); await ready(page, 300);
  }
  await page.goto("about:blank"); await page.goto(`${SAMPLE}?data=first#today`); await page.waitForSelector(".cb-kpis .cb-kpi"); await settle(page);
  f = await facts(page);
  const firstWords = await words(".content");
  check(f.cards.slice(0, 3).every((c) => c.fig === "—" && /not connected/.test(c.sub)) && /Connect\s+Google/.test(firstWords) && !(await page.$("#cb-hero")), `sample: first run says what to connect and shows no false zero: ${f.cards.map((c) => `${c.fig} ${c.sub}`).join(" // ")}`);
  await shot(page, "sample-first-run");
  for (const [w, h] of [[1024, 800], [390, 844]]) {
    await page.setViewportSize({ width: w, height: h });
    await page.goto("about:blank"); await page.goto(`${SAMPLE}#today`); await ready(page, 700);
    check(!(await overflow(page)), `sample: no sideways scroll at ${w}`);
    await shot(page, `sample-${w}`);
  }
  await page.setViewportSize({ width: 1440, height: 1000 });

  // ---- real app. As a plain file the screens ask for an API that isn't there, so only errors from here on count.
  problems.length = 0; asked.length = 0;
  await page.goto("about:blank"); await page.goto(real()); await ready(page, 1500);
  check(await page.evaluate(() => window.UI.simple() && document.documentElement.dataset.brand === "ocean" && document.documentElement.dataset.newmenu === "1"), "real: the app's own default (new menu, ocean look, simpler screens)");
  await shared(page, "real");
  await page.mouse.move(5, 5); await shot(page, "real-1440");

  // the head: one date line, the period buttons, the sources as one chip
  const head = await page.evaluate(() => ({
    title: document.querySelector("#topbar h1")?.textContent.trim(), line: document.querySelector("#topbar .head-text")?.textContent.trim(),
    dates: document.querySelector("#topbar .head-dates")?.textContent.trim(), cmp: document.querySelector("#topbar #compare")?.textContent.trim(),
    presets: [...document.querySelectorAll("#topbar .head-period [data-preset]")].map((b) => `${b.dataset.preset}:${b.getAttribute("aria-pressed")}`),
    chip: document.querySelector('#topbar .head-line [data-go="settings"], #topbar .head-line [data-lv-connect], #topbar .head-line [data-today-connect]')?.textContent.trim(),
  }));
  check(head.title === "Today", "real: the head says Today");
  check(/^(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday) \d+ \w+/.test(head.line || "") && /–/.test(head.dates || "") && /vs /.test(head.cmp || ""), `real: the day, the dates and the comparison are in the head: ${head.line} | ${head.dates} | ${head.cmp}`);
  check(head.presets.join() === "7d:false,28d:true,3m:false,12m:false", `real: four period buttons, 28 days pressed: ${head.presets}`);
  check(/sources OK|connect\s+Google/i.test(head.chip || ""), `real: the sources are one chip in the date line: ${head.chip}`);
  const setup = await page.$(".setup-line");
  if (setup) {
    check((await setup.boundingBox()).height <= 60, "real: the setup card is one line");
    await page.click(".setup-line .setup-open"); await page.waitForSelector("#panel .setup-list", { timeout: 8000 });
    check(true, "real: the setup line opens the checklist");
    await page.keyboard.press("Escape"); await settle(page, 400);
  } else console.log("     every setup step is done in this world: no setup line");

  // the numbers are the server's, and each card keeps the site
  f = await facts(page);
  const answer = await api("today?site_id=1&range=28d&compare=prev");
  check(f.cards.slice(0, 3).every((c) => c.href.includes(`site=${SITE}`)), "real: each card keeps the site in its link");
  check(digits(f.cards[1].fig) === answer.results.visits.value && digits(f.cards[2].fig) === answer.results.clicks.value, `real: the figures are the server's: visits ${f.cards[1].fig} / ${answer.results.visits.value}, Google clicks ${f.cards[2].fig} / ${answer.results.clicks.value}`);
  check(f.cards.slice(1, 3).every((c) => c.fig === "—" || /was/.test(c.sub || "")), `real: the period before is under Visits and Google clicks: ${f.cards.slice(1, 3).map((c) => c.sub).join(" // ")}`);

  // the menu badge counts the rows that need someone; Mark seen lowers it, Undo brings it back
  console.log("     real to-do:", f.rows.map((r) => r.title));
  const need = f.rows.filter((r) => /cb-sev-(crit|warn)/.test(r.sev));
  check(f.badge > 0 && f.badge >= need.length, `real: the menu badge counts what needs someone: ${f.badge} (${need.length} such rows shown before All N)`);
  const SEEN = "#cb-todo .cb-todo-list :is(.cb-sev-crit, .cb-sev-warn) .cb-seen";
  const seenBtn = await page.$(SEEN);
  check(Boolean(seenBtn), "real: a row that needs someone has Mark seen");
  if (seenBtn) {
    const gone = await rowOf(seenBtn);
    asked.length = 0;
    await seenBtn.click(); await settle(page, 1500);
    let after = await facts(page);
    check(after.badge === f.badge - 1 && !after.rows.some((r) => r.id === gone), `real: Mark seen takes the row away and lowers the badge: ${f.badge} → ${after.badge}`);
    check(asked.filter((p) => p.startsWith("today?")).length <= 1, `real: and asks for Today once at most: ${asked.filter((p) => p.startsWith("today")).join(", ")}`);
    await page.reload(); await ready(page, 1500);
    after = await facts(page);
    check(after.badge === f.badge - 1 && !after.rows.some((r) => r.id === gone), "real: it stays gone after a reload");
    // Mark seen on the next row, then Undo in the message: the row and the badge come back.
    const other = await page.$(SEEN);
    if (other) {
      const id = await rowOf(other);
      await other.click(); await settle(page, 1200);
      await page.click("#toasts .toast button"); await settle(page, 1500);
      const back = await facts(page);
      check(back.badge === after.badge && back.rows.some((r) => r.id === id), `real: Undo brings the row and the badge back: ${back.badge}`);
    }
  }
  if (await page.$("#show-all")) {
    const before = (await facts(page)).rows.length;
    await page.click("#show-all"); await settle(page, 300);
    check((await facts(page)).rows.length > before, "real: All N shows every row");
    await page.click("#show-all"); await settle(page, 200);
  }

  // one call per visit, kept: coming back within 5 minutes asks nothing
  await page.goto("about:blank"); asked.length = 0;
  await page.goto(real()); await ready(page, 1500);
  const own = asked.filter((p) => /^today\?/.test(p));
  check(own.length === 1, `real: Today opens with one call for its answer: ${own.join(", ")}`);
  await settle(page, 11000); // longer than the old 10-second re-ask
  asked.length = 0;
  await nav(page, "tasks"); await settle(page, 600);
  await nav(page, "today"); await ready(page, 600);
  check(!asked.some((p) => p.startsWith("today?")), `real: coming back within 5 minutes asks nothing: ${asked.filter((p) => p.startsWith("today")).join(", ") || "no call"}`);
  check((await facts(page)).cards.length >= 3, "real: and shows the numbers at once");

  // the period buttons
  await page.click('#topbar .head-period [data-preset="7d"]'); await settle(page, 2000);
  const seven = await api("today?site_id=1&range=7d&compare=prev");
  const fig7 = digits((await facts(page)).cards[2].fig);
  check(fig7 === seven.results.clicks.value, `real: 7 days in the head: Google clicks ${fig7}, the server's ${seven.results.clicks.value}`);
  check((await page.getAttribute('#topbar [data-preset="7d"]', "aria-pressed")) === "true", "real: and 7 days is pressed");
  await page.click('#topbar .head-period [data-preset="28d"]'); await settle(page, 1500);

  // the cards land where they say, on the same site
  for (const [route, want] of [["channels", "#traffic-dash"], ["overview", "#overview"]]) {
    await page.click(`.cb-kpis a.cb-kpi[href^="#${route}"]`); await settle(page, 1800);
    check(page.url().includes(want) && page.url().includes(`site=${SITE}`), `real: the ${route} number opens ${want} on the same site: ${page.url().split("#")[1]}`);
    await page.goto("about:blank"); await page.goto(real()); await ready(page, 800);
  }
  const compare = await page.$("[data-today-pair]");
  if (compare) { await compare.click(); await page.waitForSelector("#cp-back", { timeout: 8000 }); check(true, "real: a competitor's change opens its pair in Page vs page"); }
  else console.log("     no rival edit on a paired page in the demo data");
  await page.goto("about:blank"); await page.goto(real()); await ready(page, 1000);
  const chip = await page.$('#topbar .head-line [data-go="settings"]');
  if (chip) { await chip.click(); await settle(page, 800); check((await page.evaluate(() => window.UI.state.route)) === "settings", "real: the sources chip opens Settings"); }

  // French
  await page.goto("about:blank"); await page.goto(real()); await ready(page, 1000);
  await menu(page, "lang"); await ready(page, 1500);
  const fr = await page.evaluate(() => ({ title: document.querySelector("#topbar h1").textContent.trim(), seven: document.querySelector('#topbar [data-preset="7d"]').textContent.trim(), label: document.querySelectorAll(".cb-kpis .cb-l")[1].textContent.trim(), todo: document.querySelector("#cb-todo h2").textContent.trim(), rows: [...document.querySelectorAll("#cb-todo [data-row] .cb-t, #cb-todo [data-row] .cb-ot")].map((x) => x.textContent.trim()) }));
  check(fr.title === "Aujourd'hui" && fr.seven === "7 jours" && fr.label === "Visites" && fr.todo !== "Do these first", `real: French: ${JSON.stringify({ ...fr, rows: undefined })}`);
  check(!fr.rows.some((r) => /\b(expires on|health fell|no longer|lost)\b/i.test(r)), `real: the to-do rows are in French: ${fr.rows.join(" / ")}`);
  await page.mouse.move(5, 5); await shot(page, "real-french");
  await menu(page, "lang"); await ready(page, 800);
  for (const lang of ["en", "fr"]) {
    await page.setViewportSize({ width: 390, height: 844 });
    await page.goto("about:blank"); await page.goto(real(`&lang=${lang}`)); await ready(page, 1200);
    check(!(await overflow(page)), `real: no sideways scroll at 390 (${lang})`);
    await shot(page, `real-390-${lang}`);
  }
  await page.setViewportSize({ width: 1440, height: 1000 });
  await page.goto("about:blank"); await page.goto(real("&lang=en")); await ready(page, 900);

  // keyboard, reduced motion
  await page.focus(".cb-kpis a.cb-kpi");
  const tabbed = [];
  for (let i = 0; i < 12; i++) { tabbed.push(await page.evaluate(() => { const el = document.activeElement; return el.getAttribute("href") || el.dataset.cbMetric || el.textContent.trim().slice(0, 16); })); await page.keyboard.press("Tab"); }
  console.log("     tab order:", tabbed.join(" > "));
  check(tabbed.slice(0, 3).map((x) => x.split("?")[0]).join() === "#conversions,#channels,#overview" && tabbed.includes("visits"), "real: Tab goes through the number cards, then the chart's three numbers");
  await page.focus('#cb-hero [data-cb-metric="clicks"]'); await page.keyboard.press("Enter"); await settle(page, 300);
  check(/clicks/i.test((await facts(page)).h2), "real: Enter on a chart number picks it");
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.reload(); await ready(page, 600);
  check(Boolean(await page.$("#cb-hero .cb-plot svg")) && (await facts(page)).cards.length >= 3, "real: the chart and cards still draw with reduced motion");
  await page.emulateMedia({ reducedMotion: "no-preference" });

  // accessibility, once the page has settled. AXE_PATH points at axe.min.js when it's available.
  if (process.env.AXE_PATH) {
    for (const [label, address] of [["sample", `${SAMPLE}#today`], ["real", real()]]) {
      await page.goto("about:blank"); await page.goto(address); await ready(page, 1500);
      await page.addScriptTag({ path: process.env.AXE_PATH });
      const found = await page.evaluate(async () => (await window.axe.run("#page", { resultTypes: ["violations"] })).violations.map((v) => `${v.id} (${v.impact}): ${v.nodes.slice(0, 3).map((n) => n.target.join(" ")).join(" ; ")}`));
      check(!found.length, `${label}: accessibility scan ${found.length ? found.join(" || ") : "clean"}`);
    }
  }
  check(!missing.length, `no missing requests: ${missing.slice(0, 5).join(", ")}`);
  const seenProblems = problems.filter((x) => !/favicon|status of 404/.test(String(x)));
  check(!seenProblems.length, `no page errors: ${JSON.stringify(seenProblems).slice(0, 500)}`);

  // ---- a slow answer: one ask at a time
  let hits = 0;
  await page.route(/\/api\/today\?/, async (route) => { hits += 1; await new Promise((r) => setTimeout(r, 12000)); await route.continue().catch(() => {}); });
  await page.goto("about:blank"); await page.goto(real()); await settle(page, 20000);
  check(hits <= 2, `a 12-second answer is asked for twice at most in 20 s: ${hits}`);
  await page.unroute(/\/api\/today\?/);
  // ---- a failing answer: not asked again by itself, Try again brings it back
  hits = 0;
  await page.route(/\/api\/today\?/, (route) => { hits += 1; route.fulfill({ status: 500, contentType: "application/json", body: JSON.stringify({ error: "Server down for the test" }) }); });
  await page.goto("about:blank"); await page.goto(real()); await settle(page, 6000);
  const atStart = hits;
  await settle(page, 15000);
  check(hits === atStart && atStart <= 3, `a failure is not asked again by itself: ${atStart} at the start, ${hits - atStart} after`);
  check(Boolean(await page.$("[data-today-retry]")), "and offers Try again");
  await shot(page, "real-failed", false);
  await page.unroute(/\/api\/today\?/);
  if (await page.$("[data-today-retry]")) { await page.click("[data-today-retry]"); await ready(page, 300); check(true, "Try again brings Today back"); }

  await browser.close();
  console.log(fails.length ? `\n${passed} passed, ${fails.length} FAILED:\n- ${fails.join("\n- ")}` : `\nall ${passed} passed`);
  process.exit(fails.length ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(2); });
