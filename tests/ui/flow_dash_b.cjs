// Track B (2026-12-04): the Keywords and Pages Dashboard tabs, the way a person uses them.
// Needs the real app on the fake internet, on a database of your own:
//   DB_NAME_TEST=test_dash_b_ui_test .venv/bin/python tests/ui/app_server.py --port 8376 --slow 0
// Run: SEOCC_REAL_DEFAULT=1 node tests/ui/flow_dash_b.cjs <screenshots folder> http://127.0.0.1:8376/
const { open, menu } = require("./pw.cjs");
const out = process.argv[2] || "reports/dash-b-2026-12-04";
const BASE = process.argv[3] || "http://127.0.0.1:8376/";
require("fs").mkdirSync(out, { recursive: true });
const fails = [];
const check = (ok, what) => { console.log(ok ? "ok  " : "FAIL", what); if (!ok) fails.push(what); };
const settle = async (page) => {
  await page.waitForSelector(".dash-page", { timeout: 15000 });
  await page.waitForFunction(() => !document.querySelector(".dash-page .dash-wait"), null, { timeout: 30000 }).catch(() => {});
  await page.waitForTimeout(600);
};
const facts = (page) => page.evaluate(() => ({
  hash: location.hash,
  tabs: [...document.querySelectorAll(".area-tabs [data-nm-route]")].map((b) => b.textContent.trim()),
  current: document.querySelector('.area-tabs [aria-current="page"]')?.textContent.trim() || "",
  sections: [...document.querySelectorAll(".dash-page .dashb-sec h2")].map((h) => h.textContent.trim()),
  kpis: document.querySelectorAll(".dash-page .cb-kpi").length,
  cards: [...document.querySelectorAll(".dash-page .cb-card h2, .dash-page .rt-card h2")].map((h) => h.textContent.trim()),
  more: [...document.querySelectorAll(".dash-page .dash-more")].map((b) => ({ words: b.textContent.trim(), route: b.dataset.nmRoute || "", comp: b.dataset.nmComp || "", go: b.dataset.dashbGo || "" })),
  fails: document.querySelectorAll(".dash-page .dash-fail").length,
  wide: document.documentElement.scrollWidth > innerWidth + 1,
  text: document.querySelector(".dash-page")?.innerText || "",
}));
const where = (page) => page.evaluate(() => ({ route: window.UI.state.route, hash: location.hash, comp: window.COMP?.tab || "", health: window.UI.state.healthTab || "" }));
// Where each "See all" must land: the route, plus the Competitors or Site health sub-tab.
const landsOn = (m, w) => (m.go ? w.hash.startsWith(`#${m.go}`) : w.route === m.route && (!m.comp || w.comp === m.comp));

async function seeAll(page, route) {
  const f = await facts(page);
  for (let i = 0; i < f.more.length; i += 1) {
    const m = f.more[i];
    await page.goto(`${BASE}#${route}`); await settle(page);
    const button = page.locator(".dash-page .dash-more").nth(i);
    await button.scrollIntoViewIfNeeded();
    await button.click();
    await page.waitForTimeout(1200);
    const w = await where(page);
    check(landsOn(m, w), `${route}: "${m.words}" opens ${m.go || `${m.route}${m.comp ? `/${m.comp}` : ""}`} (${w.hash})`);
  }
  return f.more.length;
}

(async () => {
  const { browser, page, problems } = await open({ url: `${BASE}#keywords-dash` });

  // ---- Keywords ----------------------------------------------------------------------------------
  await settle(page);
  let f = await facts(page);
  check(f.tabs.join("|") === "Dashboard|Positions|Check any keyword|AI Overview watch" && f.current === "Dashboard", `Keywords: opens on Dashboard, then its three tabs (${f.tabs.join(", ")})`);
  check(["Positions", "Check any keyword", "AI Overview watch"].every((s) => f.sections.includes(s)), `Keywords: the three sections (${f.sections.join(", ")})`);
  check(f.kpis >= 4, `Keywords: the number cards are there (${f.kpis})`);
  check(f.cards.includes("Keyword positions") && f.cards.includes("Biggest moves") && f.cards.includes("Keywords by ranking"), `Keywords: the ladder, Biggest moves and Keywords by ranking (${f.cards.join(", ")})`);
  check(!f.fails, "Keywords: no block failed to load");
  await page.screenshot({ path: `${out}/keywords-dash.png`, fullPage: true });
  const kwMore = await seeAll(page, "keywords-dash");
  check(kwMore >= 3, `Keywords: a "See all" per section (${kwMore})`);

  // A keyword of Biggest moves opens its panel on Positions.
  await page.goto(`${BASE}#keywords-dash`); await settle(page);
  const kw = page.locator(".dash-page [data-kwr-open]").first();
  if (await kw.count()) {
    await kw.click(); await page.waitForTimeout(1500);
    const w = await where(page);
    check(w.route === "keywords", `a keyword of Biggest moves opens Positions (${w.hash})`);
  }

  // ---- Pages -------------------------------------------------------------------------------------
  await page.goto(`${BASE}#pages-dash`); await settle(page);
  f = await facts(page);
  check(f.tabs.join("|") === "Dashboard|Pages|Content|Site map|Site health" && f.current === "Dashboard", `Pages: opens on Dashboard, then its four tabs (${f.tabs.join(", ")})`);
  check(["Pages", "Content", "Site health", "Site map"].every((s) => f.sections.includes(s)), `Pages: the four sections (${f.sections.join(", ")})`);
  check(f.cards.includes("Problems by type") && f.cards.includes("Not on Google") && f.cards.includes("Link checker"), `Pages: Site health's blocks (${f.cards.join(", ")})`);
  check(/Health score/.test(f.text) && /Pages read/.test(f.text), "Pages: the health score cards");
  check(!f.fails, "Pages: no block failed to load");
  await page.screenshot({ path: `${out}/pages-dash.png`, fullPage: true });
  const pgMore = await seeAll(page, "pages-dash");
  check(pgMore >= 6, `Pages: a "See all" per section and Site health block (${pgMore})`);

  // A Pages number card opens the Pages tab with its filter.
  await page.goto(`${BASE}#pages-dash`); await settle(page);
  const filter = page.locator('.dash-page [data-pg-filter="noindex"]').first();
  if (await filter.count()) {
    await filter.click(); await page.waitForTimeout(1500);
    const w = await where(page);
    const pressed = await page.getAttribute('[data-pg-filter="noindex"][aria-pressed="true"]', "data-pg-filter").catch(() => null);
    check(w.route === "pages" && /show=noindex/.test(w.hash) && pressed === "noindex", `Not indexed opens Pages filtered (${w.hash})`);
  }

  // ---- one site, French, a phone -------------------------------------------------------------------
  const host = await page.evaluate(() => (window.SITES || [])[0]?.host);
  await page.goto(`${BASE}#pages-dash?site=${host}`); await settle(page);
  f = await facts(page);
  check(!f.fails && f.sections.length === 4 && !(await page.$(".dash-page .dash-site")), `one site (${host}): every section, no "For" chip`);
  await page.goto(`${BASE}#pages-dash`); await settle(page);
  check(Boolean(await page.$(".dash-page .dash-site")), "All sites: the one-site blocks say which site");
  await menu(page, "lang"); await page.waitForTimeout(800);
  f = await facts(page);
  check(f.sections.includes("Santé du site") && f.sections.includes("Plan du site"), `French: the section titles (${f.sections.join(", ")})`);
  await menu(page, "lang"); await page.waitForTimeout(500);
  await page.setViewportSize({ width: 390, height: 844 });
  for (const route of ["keywords-dash", "pages-dash"]) {
    await page.goto(`${BASE}#${route}`); await settle(page);
    f = await facts(page);
    check(!f.wide, `phone, ${route}: nothing wider than the screen`);
    await page.screenshot({ path: `${out}/${route}-phone.png`, fullPage: true });
  }

  // ---- the tabs keep what they had ----------------------------------------------------------------
  await page.setViewportSize({ width: 1440, height: 900 });
  await page.goto(`${BASE}#keywords`); await page.waitForSelector("#kw-tiles", { timeout: 15000 });
  check(Boolean(await page.$("#okp-ladder")) && Boolean(await page.$("[data-rank-trends]")), "Positions still has its cards, ladder and Keywords by ranking");
  await page.goto(`${BASE}#competitors/ai`); await page.waitForTimeout(2500);
  check(Boolean(await page.$("#ca-chart")) || /AI Overview/.test(await page.innerText("#page")), "AI Overview watch still draws its own page");

  const real = problems.filter((p) => !p.includes("api/auth/me") && !p.includes("404"));
  check(!real.length, `no page errors ${JSON.stringify(real)}`);
  await browser.close();
  console.log(fails.length ? `\n${fails.length} FAILED` : "\nALL OK");
  process.exit(fails.length ? 1 : 0);
})().catch((error) => { console.error(error); process.exit(2); });
