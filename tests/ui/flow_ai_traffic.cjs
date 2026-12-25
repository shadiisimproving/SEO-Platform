// AI search → AI visits like Mickaz's (plan-seo-command-center-mickaz-missing-features-geo-keywords-2026-11-20.md, track B),
// driven by hand like a normal user on the app as people get it (the menu of 2026-12-24): What AI says is AI search's first
// tab in the area's row and opens first, AI visits is the third. There the Assistants card has a donut with shares and an
// Engaged column with its change, Page types groups the AI visits with their assistants and filters Landing pages under it,
// and Landing pages shows Google clicks beside AI visits. Then the fuller screens (?simple=0, where the three are tabs of one
// card), 390 px and French. Made-up sites only (tests/ui/seed_ai_search.py).
// Needs: DB_NAME_TEST=test_mzaitrafficui_test .venv/bin/python tests/ui/app_server.py --port 8302 --slow 0
// Usage: DB_NAME_TEST=test_mzaitrafficui_test SCREENS_URL=http://127.0.0.1:8302/ node tests/ui/flow_ai_traffic.cjs [folder for screenshots]
const path = require("path");
const { execFileSync } = require("child_process");
const { open, menu } = require("./pw.cjs");

const ROOT = (process.env.SCREENS_URL || "http://127.0.0.1:8302/").replace(/[?#].*$/, "");
const SHOTS = process.argv[2];
const REPO = path.join(__dirname, "..", "..");
const seed = (mode) => execFileSync(path.join(REPO, ".venv", "bin", "python"), [path.join(__dirname, "seed_ai_search.py"), mode], { cwd: REPO, env: process.env, stdio: "pipe" });
const fails = [];
const check = (ok, what) => { console.log(`${ok ? "ok  " : "FAIL"} ${what}`); if (!ok) fails.push(what); };
const settle = (page, ms = 1200) => page.waitForTimeout(ms);
const shot = async (page, name, sel = null) => { if (!SHOTS) return; if (sel) await page.locator(sel).first().screenshot({ path: path.join(SHOTS, name) }); else await page.screenshot({ path: path.join(SHOTS, name) }); };
const text = (page, sel) => page.locator(sel).first().innerText().catch(() => "");

// An AI search tab, in the area's row under the head: brand (What AI says), visits, questions.
const TAB = (id) => `.area-tabs [data-nm-route="ai"][data-nm-comp="${id}"]`;
const areaTab = async (page, id) => { await page.waitForSelector(TAB(id), { timeout: 8000 }); if ((await page.getAttribute(TAB(id), "aria-current")) === null) await page.click(TAB(id)); await settle(page, 900); };
// The fuller screens keep the three lists as tabs of one card.
const oldTab = async (page, id) => { await page.click(`[data-ai-tab="${id}"]`); await settle(page, 600); };

async function start({ width = 1440, height = 1000, lang = "en", simple = "" } = {}) {
  const run = await open({ width: Math.max(width, 1200), height });
  const { page } = run;
  await page.goto("about:blank"); await page.goto(`${ROOT}${simple ? `?simple=${simple}` : ""}#ai`); await settle(page, 1800);
  if (lang === "fr") { await menu(page, "lang"); await settle(page, 300); await page.keyboard.press("Escape"); }
  await page.click("#site-switch"); await settle(page, 300);
  await page.locator("[data-pick-site]", { hasText: "site-one.example" }).first().click();
  await settle(page, 2500);
  if (width < 1200) { await page.setViewportSize({ width, height }); await settle(page, 600); }
  return run;
}

(async () => {
  seed("serpback"); seed("normal");
  let run = await start();
  let { page } = run;

  // What AI says first, and opened first
  const order = await page.$$eval('.area-tabs [data-nm-route="ai"]', (els) => els.map((e) => e.dataset.nmComp));
  check(order[0] === "brand" && order.includes("visits"), `What AI says is the first tab (${order.join(", ")})`);
  check((await page.getAttribute(TAB("brand"), "aria-current")) !== null, "and it is the one open");
  check((await text(page, ".ai-tab-title")).startsWith("What AI says"), "its card is on the screen");
  await shot(page, "traffic-top.png");

  // AI visits: its own tab and address; the page still scrolls
  await areaTab(page, "visits");
  check(/tab=visits/.test(await page.evaluate(() => location.hash)) && (await page.getAttribute(TAB("visits"), "aria-current")) !== null, "AI visits opens as its own tab");
  await page.mouse.move(800, 500); await page.mouse.wheel(0, 900); await settle(page, 1200);
  check((await page.evaluate(() => document.querySelector("main.main").scrollTop)) > 200, "a real scroll still scrolls");
  await page.evaluate(() => { document.querySelector("main.main").scrollTo({ top: 0, behavior: "auto" }); }); await settle(page, 600);

  // Assistants: donut + engaged
  const A = "#ai-part-assistants";
  check(await page.locator(".ai-donut svg circle.ai-donut-arc").count() >= 2, "a donut of visits per assistant");
  const keys = await page.$$eval(".ai-donut-keys li", (els) => els.map((e) => e.innerText.replace(/\s+/g, " ").trim()));
  check(keys.length >= 2 && keys.every((k) => /\d+(\.\d)?%$/.test(k)), `each assistant with its share: ${keys.join(" | ")}`);
  check((await page.locator(".ai-donut-keys .site-logo").count()) >= 2, "logos beside the assistants' names");
  const total = await text(page, ".ai-donut-mid b");
  const tile = (await text(page, "#ai-visits .cb-v")).split("\n")[0];
  check(total && tile && total.replace(/\D/g, "") === tile.replace(/\D/g, ""), `the donut's total (${total}) is the AI visits card's (${tile})`);
  check((await page.locator(`${A} th`, { hasText: "Engaged" }).count()) === 1, "an Engaged column");
  const engaged = await page.$$eval(`${A} tbody tr`, (rows) => rows.map((r) => r.innerText.replace(/\s+/g, " ")));
  check(engaged.some((r) => /\d+% [+−±]\d+ pts/.test(r)), `engaged % with its change in points: ${engaged[0]}`);
  check(engaged.some((r) => /\d+ [+−±]\d+%/.test(r)), "visits with their change");
  await shot(page, "traffic-assistants.png", A);

  // Page types → Landing pages filtered, in the card under it
  const T = "#ai-part-types", P = "#ai-part-pages";
  const heads = await page.$$eval(`${T} th`, (els) => els.map((e) => e.innerText.trim()).filter(Boolean));
  // Until lead events are picked in Settings the columns say "Key events" (Google Analytics review 2026-11-17, W1).
  check(["Page type", "AI visits", "Share", "Assistants"].every((h) => heads.includes(h)) && (["Leads", "Lead rate"].every((h) => heads.includes(h)) || ["Key events", "Visits with a key event"].every((h) => heads.includes(h))), `page types columns: ${heads.join(", ")}`);
  const types = await page.$$eval("[data-ai-type]", (els) => els.map((e) => e.dataset.aiType));
  check(types.includes("/blog/") && types.includes("Home page"), `types from the first folder: ${types.join(", ")}`);
  check((await page.locator(`${T} .ai-by .site-logo`).count()) > 0, "which assistants, with logos");
  await shot(page, "traffic-page-types.png", T);
  const all = await page.locator(`${P} tbody tr`).count();
  await page.click('[data-ai-type="/blog/"]'); await settle(page, 1200);
  check(/tab=visits/.test(await page.evaluate(() => location.hash)), "a type keeps you on AI visits");
  const paths = await page.$$eval(`${P} tbody .lv-url`, (els) => els.map((e) => e.innerText.trim()));
  check(paths.length > 0 && paths.every((p) => p.startsWith("/blog/")), `and filters Landing pages to that type: ${paths.join(", ")}`);
  const pagesTop = await page.evaluate(() => document.querySelector("#ai-part-pages").getBoundingClientRect().top);
  check(pagesTop < await page.evaluate(() => innerHeight), `with Landing pages in view (top ${Math.round(pagesTop)})`);
  await shot(page, "traffic-pages-blog.png", P);
  await page.click("[data-ai-type-clear]"); await settle(page, 800);
  check((await page.locator(`${P} tbody tr`).count()) > paths.length && (await page.locator(`${P} tbody tr`).count()) === all, "× shows every page again");

  // Landing pages: Google clicks beside AI visits, and every page a link
  check((await page.locator(`${P} th`, { hasText: /Google\s+clicks/ }).count()) === 1, "a Google clicks column");
  const home = await page.$$eval(`${P} tbody tr`, (rows) => rows.map((r) => [...r.querySelectorAll("td")].map((td) => td.innerText.trim())));
  // Since the pages-image-title work (20 Nov) a page cell is its picture, its title, then its path on a line of its own.
  const homeRow = home.find((cells) => cells.some((c) => c.split("\n").some((line) => line.trim() === "/")));
  check(homeRow && homeRow.some((c) => /^\d[\d,]+$/.test(c)), `the home page has its Google clicks: ${homeRow && homeRow.join(" | ")}`);
  check((await page.locator(`${P} tbody a.lv-url, ${P} tbody .lv-url a, ${P} tbody a[href]`).count()) > 0, "pages are links");
  await shot(page, "traffic-pages.png", P);
  check(!run.problems.filter((p) => !p.includes("404")).length, `no page errors: ${run.problems.join(" | ")}`);
  await run.browser.close();

  // the fuller screens, 390 px, French
  for (const [opts, name] of [[{ simple: "0" }, "traffic-old-screen.png"], [{ width: 390, height: 2400 }, "traffic-390.png"], [{ lang: "fr" }, "traffic-fr.png"]]) {
    run = await start(opts); page = run.page;
    if (opts.simple === "0") await oldTab(page, "assistants"); else await areaTab(page, "visits");
    const wide = await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
    check(wide <= 1, `${name}: no sideways scroll (${wide})`);
    check(await page.locator(".ai-donut").count() === 1, `${name}: the donut is there`);
    if (opts.lang === "fr") {
      check((await text(page, TAB("visits"))).includes("Visites IA") || /IA/.test(await text(page, TAB("visits"))), `French: the tab: ${await text(page, TAB("visits"))}`);
      check((await page.locator("#ai-part-assistants th", { hasText: "Engagées" }).count()) === 1, "French: Engagées");
      check((await text(page, "#ai-part-types .ai-tab-title")).includes("Types de page"), "French: Types de page");
      check((await page.locator("[data-ai-type]", { hasText: "Page d'accueil" }).count()) === 1, "French: Page d'accueil");
      check((await page.locator("#ai-part-pages th", { hasText: /Clics\s+Google/ }).count()) === 1, "French: Clics Google");
    }
    if (SHOTS) await page.screenshot({ path: path.join(SHOTS, name), fullPage: opts.width === 390 });
    check(!run.problems.filter((p) => !p.includes("404")).length, `${name}: no page errors: ${run.problems.join(" | ")}`);
    await run.browser.close();
  }

  console.log(fails.length ? `\n${fails.length} failed` : "\nall passed");
  process.exit(fails.length ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(2); });
