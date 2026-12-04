// Track D (2026-12-04): calm tables, airy rows like Linear (look-ocean-tables.css), on the app's real default (new menu,
// Ocean look, simpler screens). Every table it finds on a screen: grey sentence-case titles, rows of 48 px or more, no
// lines between columns, numbers on the right, changes as coloured text (no filled chip), its tools still working, and
// no sideways page scroll on a 390 px phone.
//   DB_NAME_TEST=test_dash_d_ui_test .venv/bin/python tests/ui/app_server.py --port 8375
//   SEOCC_REAL_DEFAULT=1 node tests/ui/flow_dash_d.cjs http://127.0.0.1:8375/ [folder for screenshots]
const base = (process.argv[2] || "http://127.0.0.1:8375/").replace(/\/?$/, "/");
const shots = process.argv[3] || "";
process.env.SEOCC_REAL_DEFAULT = "1";
const { open } = require("./pw.cjs");
let failed = 0;
const check = (ok, words) => { console.log(`${ok ? "ok  " : "FAIL"} ${words}`); if (!ok) failed += 1; };

const ROUTES = ["keywords", "pages", "overview", "insights", "health", "backlinks", "competitors", "channels"];

const look = () => [...document.querySelectorAll("table.data, table.mini")].filter((t) => t.offsetParent && t.tBodies[0]?.rows.length).map((t) => {
  const cs = (e) => getComputedStyle(e);
  const ths = [...t.querySelectorAll(":scope > thead > tr > th")];
  const rows = [...t.tBodies[0].rows].filter((r) => !r.matches(".lc-sub, .ht-group, .rd-group, .cs-detail-row") && r.offsetParent).slice(0, 10);
  const cells = rows.flatMap((r) => [...r.cells]);
  const pills = [...t.querySelectorAll("tbody :is(.d-pill, .cb-d, .chg, .ov-d)")].slice(0, 10);
  return {
    name: t.id || t.className.split(" ").slice(0, 2).join("."),
    mini: t.matches(".mini:not(.data)"),
    caps: ths.filter((h) => cs(h).textTransform !== "none" || parseFloat(cs(h).letterSpacing) > 0.2).length,
    headSize: ths[0] ? parseFloat(cs(ths[0]).fontSize) : 12.5,
    short: rows.filter((r) => r.getBoundingClientRect().height < (t.matches(".mini:not(.data)") ? 44 : 47.5)).length,
    vlines: cells.filter((c) => parseFloat(cs(c).borderLeftWidth) > 0 || parseFloat(cs(c).borderRightWidth) > 0).length,
    numsOff: cells.filter((c) => c.matches(".c, .r") && !["right", "end"].includes(cs(c).textAlign)).length,
    filled: pills.filter((p) => cs(p).backgroundColor !== "rgba(0, 0, 0, 0)" && cs(p).backgroundColor !== "transparent").length,
  };
});

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 1000 });
  await page.goto(`${base}#today`);
  await page.waitForTimeout(2500);
  check(await page.evaluate(() => document.documentElement.dataset.brand === "ocean"), "the real default is the new design");
  const site = await page.evaluate(() => (window.SITES || []).find((s) => s.realId)?.host || "");
  check(Boolean(site), `a made-up site to look at (${site})`);
  const go = async (route) => { await page.evaluate((h) => { location.hash = h; }, `#${route}?site=${encodeURIComponent(site)}`); await page.waitForTimeout(2500); };

  let seen = 0;
  for (const route of ROUTES) {
    await go(route);
    const tables = await page.evaluate(look);
    seen += tables.length;
    for (const x of tables) {
      check(x.caps === 0 && x.headSize >= 12 && x.headSize <= 12.5, `${route} ${x.name}: column titles in sentence case, ${x.headSize}px`);
      check(x.short === 0, `${route} ${x.name}: airy rows (${x.short} too short)`);
      check(x.vlines === 0, `${route} ${x.name}: no lines between columns`);
      check(x.numsOff === 0, `${route} ${x.name}: numbers on the right`);
      check(x.filled === 0, `${route} ${x.name}: changes are coloured text, not filled chips`);
    }
    if (shots) await page.screenshot({ path: `${shots}/dash-d-${route.replace(/\W+/g, "-")}.png` });
  }
  check(seen >= 5, `tables found on the screens (${seen})`);

  // The tools still work on the Pages list: sort, tick, Filter, the pager.
  await go("pages");
  const table = page.locator(".pg-table").first();
  if (await table.count()) {
    await table.locator("thead th button:not(.icon-btn)").last().click();
    await page.waitForTimeout(700);
    check(await page.evaluate(() => [...document.querySelectorAll(".pg-table thead th")].some((h) => /ascending|descending/.test(h.getAttribute("aria-sort") || ""))), "pages: a heading still sorts");
    const box = table.locator("tbody tr input[type=checkbox]").first();
    await box.check({ force: true });
    await page.waitForTimeout(400);
    check(await page.evaluate(() => Boolean(document.querySelector("#tt-bar:not(:empty), .selbar:not(:empty)"))), "pages: ticking a row shows the bar");
    await box.uncheck({ force: true });
    const filter = page.locator(".tt-filter:visible").first();
    if (await filter.count()) { await filter.click(); await page.waitForTimeout(400); check(await page.evaluate(() => Boolean(document.querySelector(".tt-pop"))), "pages: Filter opens"); await page.keyboard.press("Escape"); }
    // A row's buttons are quiet until the row is pointed at.
    const act = await page.evaluate(() => { const b = document.querySelector(".pg-table tbody tr td:last-child:not(:first-child) :is(.btn:not(.btn-main), .icon-btn)"); return b ? getComputedStyle(b).backgroundColor : null; });
    if (act !== null) check(act === "rgba(0, 0, 0, 0)", "pages: a row's buttons are quiet at rest");
  }

  // A phone: no sideways page scroll on any of these screens.
  await page.setViewportSize({ width: 390, height: 844 });
  for (const route of ROUTES) {
    await go(route);
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - innerWidth);
    check(wide <= 1, `390 px ${route}: no sideways scroll (${wide}px)`);
  }
  if (shots) await page.screenshot({ path: `${shots}/dash-d-phone-channels.png` });

  const errors = problems.filter((p) => p.startsWith("pageerror"));
  check(!errors.length, `no page errors ${errors.slice(0, 2).join(" | ")}`);
  await browser.close();
  console.log(failed ? `${failed} failed` : "all passed");
  process.exit(failed ? 1 : 0);
})();
