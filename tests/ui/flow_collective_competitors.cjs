// The collective competitor view (All my sites), driven by hand like a normal user, with the mistakes a hurried person makes.
// Rewritten 2026-12-24 for the real app: competitors are cards (#cs-rivals-list .cs-card), there is no tab row, the three
// lists sit in the lower card (#cs-lower, [data-cs-low]), Link gaps is a tab of Links, and there is no dark look.
// Needs the real app on a fake internet: DB_NAME_TEST=test_collective_test .venv/bin/python tests/ui/app_server.py --port 8217
// Usage: SCREENS_URL=http://127.0.0.1:8217/ node tests/ui/flow_collective_competitors.cjs [folder for screenshots]
const { open } = require("./pw.cjs");

const ROOT = process.env.SCREENS_URL || "http://127.0.0.1:8210/";
const SHOTS = process.argv[2];
const results = [];
const check = (name, ok, detail = "") => { results.push(ok); console.log(`${ok ? "ok  " : "FAIL"} ${name}${ok || !detail ? "" : `: ${JSON.stringify(detail)}`}`); };

async function session(opts = {}) {
  const s = await open({ width: 1700, height: 1000, ...opts }); // 1600 px and wider shows the competitors as whole cards; narrower folds them to logos
  s.bad = [];
  s.page.on("request", (r) => { if (/site_id=(all|NaN|null|undefined)|\/(all|NaN)\//.test(r.url())) s.bad.push(r.url()); });
  s.page.on("response", (r) => { if (r.status() >= 400 && !/api\/logos|api\/auth\/me/.test(r.url())) s.bad.push(`${r.status()} ${r.url()}`); });
  return s;
}
const fresh = async (page, hash = "competitors") => { await page.goto("about:blank"); await page.goto(`${ROOT}#${hash}`); };
// The cards have answered (or the screen is the "no competitors" message), and nothing still says Loading.
const summaryReady = (page) => page.waitForFunction(() => {
  const body = document.querySelector("#comp-body");
  if (!body || body.textContent.includes("Loading…") || body.textContent.includes("Chargement…")) return false;
  return document.querySelector("#cs-rivals-list .cs-card[data-cs-card]") ? Boolean(document.querySelector("#cs-moves-list, #cs-moves .empty, #cs-moves .rows")) : Boolean(body.querySelector(".empty"));
}, null, { timeout: 20000 });
const picked = (page) => page.$eval("#comp-site", (x) => x.options[x.selectedIndex].textContent.trim());
const menu = (page) => page.evaluate(() => window.UI.siteHostPicked());
const route = (page) => page.evaluate(() => location.hash);
const shot = async (page, name) => { if (SHOTS) await page.screenshot({ path: `${SHOTS}/${name}.png` }); };
// Each competitor's card: its name, and how many of my sites it is named for (only at All my sites).
const cards = (page) => page.$$eval("#cs-rivals-list .cs-card[data-cs-card]", (x) => x.filter((c) => c.querySelector(".cs-card-open, .cs-site")).map((c) => [c.querySelector(".cs-card-name").textContent.trim(), c.querySelectorAll(".cs-site").length]));
const low = async (page, part) => { await page.click(`[data-cs-low="${part}"]`); await page.waitForSelector(`#cs-${part}:not([hidden])`); };
const toAll = async (page) => { await page.evaluate(() => { window.UI.pickSite("all"); window.UI.render(); }); };

(async () => {
  const { browser, page, problems, bad } = await session();

  // ---- All my sites ---------------------------------------------------------------------------
  await fresh(page);
  await summaryReady(page);
  check("menu on All sites opens All my sites", (await picked(page)) === "All my sites");
  check("All my sites is the first choice", (await page.$eval("#comp-site", (x) => x.options[0].value)) === "all");
  check("no tab row, and no Back link on the cards", (await page.$$(".comp-tabs [data-comp-tab], .comp-back")).length === 0);
  check("the address says summary, with no site", (await route(page)) === "#competitors/summary", await route(page));
  check("a rival on two sites shows both", JSON.stringify(await cards(page)).includes('["Rival Two",2]'), await cards(page));
  check("Page vs page and Competitor notes work on one site, so All my sites doesn't offer them", (await page.$$(".cs-low-acts [data-comp-tab]")).length === 0);
  await shot(page, "all");

  // ---- narrowing with the dropdown --------------------------------------------------------------
  await page.selectOption("#comp-site", { label: "site-one.example" });
  await summaryReady(page);
  check("the side menu follows the dropdown", (await menu(page)) === "site-one.example");
  check("the address carries the site", (await route(page)) === "#competitors/summary?site=site-one.example", await route(page));
  // One site: every card belongs to it, and no card names "your sites", since it would repeat the same site on each one.
  const narrowed = await cards(page);
  const allOpenForOne = await page.$$eval("#cs-rivals-list .cs-card-open[data-cs-site]", (x, id) => x.length > 0 && x.every((b) => b.dataset.csSite === id), await page.$eval("#comp-site", (x) => x.value));
  check("narrowed cards are only that site's, with no site chips", narrowed.length === 3 && narrowed.every(([, chips]) => chips === 0) && allOpenForOne, narrowed);
  check("one site offers Page vs page and Competitor notes", (await page.$$eval(".cs-low-acts [data-comp-tab]", (x) => x.map((b) => b.dataset.compTab))).join() === "pairs,notes");
  await page.selectOption("#comp-site", "all");
  await summaryReady(page);
  check("back to All my sites shows every site's competitors again", JSON.stringify(await cards(page)).includes('["Rival Two",2]') && (await page.$$(".cs-low-acts [data-comp-tab]")).length === 0, await cards(page));
  check("the side menu goes back to All sites", (await menu(page)) === null);

  // ---- a site with nothing ------------------------------------------------------------------------
  await page.selectOption("#comp-site", { label: "site-three.example" });
  await summaryReady(page);
  // The line at the top says it and offers Find competitors, once; the card under it only keeps Add competitors.
  await page.waitForSelector("#comp-setup [data-cl-go-find]", { timeout: 10000 }).catch(() => {});
  const emptySite = await page.evaluate(() => ({ find: document.querySelectorAll("[data-cl-go-find]").length, inBanner: Boolean(document.querySelector("#comp-setup [data-cl-go-find]")), addInCard: Boolean(document.querySelector("#comp-body .empty #cl-add-open")) }));
  check("an empty site says so, and offers Find competitors", emptySite.find === 1 && emptySite.inBanner && emptySite.addInCard, emptySite);
  await shot(page, "empty-site");
  await page.click("#comp-setup [data-cl-go-find]");
  await page.waitForFunction(() => location.hash.startsWith("#competitors/find"));
  check("Find competitors opens for that site", (await picked(page)) === "site-three.example");
  await page.waitForSelector('.comp-back [data-comp-tab="summary"]');
  await page.click('.comp-back [data-comp-tab="summary"]');
  await page.waitForFunction(() => location.hash.startsWith("#competitors/summary"));
  check("Back to competitors returns to that site's screen", (await picked(page)) === "site-three.example", await route(page));

  // ---- the side menu drives it ----------------------------------------------------------------------
  await toAll(page);
  await summaryReady(page);
  check("All sites in the menu opens All my sites", (await picked(page)) === "All my sites" && (await route(page)) === "#competitors/summary", await route(page));
  await page.evaluate(() => { window.UI.pickSite("site-two.example"); window.UI.render(); });
  await summaryReady(page);
  check("a site in the menu narrows the same view", (await picked(page)) === "site-two.example" && (await route(page)).startsWith("#competitors/summary"), await route(page));

  // ---- addresses ---------------------------------------------------------------------------------------
  await fresh(page, "competitors/summary?site=site-two.example");
  await summaryReady(page);
  check("reload on a narrowed Summary stays narrowed", (await picked(page)) === "site-two.example" && (await menu(page)) === "site-two.example");
  // The site chosen is one choice across the app and is remembered, so an address with no site keeps it.
  await fresh(page, "competitors/summary");
  await summaryReady(page);
  check("an address with no site keeps the site chosen in the menu", (await picked(page)) === "site-two.example" && (await route(page)) === "#competitors/summary?site=site-two.example", await route(page));
  await toAll(page);
  await summaryReady(page);
  await fresh(page, "competitors/summary");
  await summaryReady(page);
  check("reload on Summary stays on All my sites", (await picked(page)) === "All my sites" && (await menu(page)) === null);
  await fresh(page, "competitors/gaps?site=site-two.example");
  await page.waitForSelector('.area-tabs [data-nm-comp="gaps"][aria-current="page"]');
  check("an address naming Link gaps and a site goes there, under Links", (await picked(page)) === "site-two.example" && (await page.$eval('#sidebar .nav-item[data-area="links"]', (x) => x.classList.contains("active") || x.getAttribute("aria-current") === "page")), await route(page));
  await toAll(page);
  await fresh(page, "competitors/list");
  await summaryReady(page);
  check("the old address of the list opens the cards", (await route(page)).startsWith("#competitors/summary") && (await page.$$("#cs-rivals-list .cs-card[data-cs-card]")).length > 0, await route(page));
  await fresh(page, "today");
  await page.click('#sidebar .nav-item[data-area="competitors"]');
  await summaryReady(page);
  await page.goBack();
  await page.waitForFunction(() => location.hash.startsWith("#today"), null, { timeout: 5000 }).catch(() => {});
  check("Back from Competitors goes straight to the screen before", (await route(page)).startsWith("#today"), await route(page));
  // Again with the screen already loaded once, coming from a site to All sites by way of another screen.
  await fresh(page, "competitors/summary?site=site-one.example");
  await summaryReady(page);
  await page.click('#sidebar .nav-item[data-area="today"]');
  await page.waitForFunction(() => location.hash.startsWith("#today"));
  await toAll(page);
  await page.click('#sidebar .nav-item[data-area="competitors"]');
  await summaryReady(page);
  check("the menu on All sites opens All my sites on a return visit", (await picked(page)) === "All my sites");
  await page.goBack();
  await page.waitForFunction(() => location.hash.startsWith("#today"), null, { timeout: 5000 }).catch(() => {});
  check("Back on a return visit doesn't skip the screen before", (await route(page)).startsWith("#today"), await route(page));

  // ---- opening a rival, from each of its sites -------------------------------------------------------------
  for (const host of ["site-one.example", "site-two.example"]) {
    await toAll(page);
    await fresh(page);
    await summaryReady(page);
    await page.click(`#cs-rivals-list .cs-card:has(.cs-card-name:text-is("Rival Two")) .cs-site:has-text("${host}")`);
    await page.waitForSelector("#cl-profile-title");
    const title = await page.$eval("#cl-profile-title", (x) => x.textContent);
    // The profile names its site in its own chip and the side menu keeps All sites.
    const scope = (await page.textContent("#comp-scope > span:last-child").catch(() => "")).trim();
    check(`the rival opens for ${host}, the side menu stays on All sites`, /rival.two/i.test(title) && scope === `For ${host}` && (await menu(page)) === null, `${title} | ${scope}`);
    await page.goBack();
    await summaryReady(page);
    check(`Back from that profile returns to All my sites (${host})`, (await picked(page)) === "All my sites" && (await menu(page)) === null, await picked(page));
  }

  // ---- every moved or folded-away tab, by its address, after leaving All my sites ------------------------------
  for (const id of ["find", "check", "pairs", "gaps", "ai", "notes"]) {
    await toAll(page);
    await fresh(page, `competitors/${id}`);
    await page.waitForFunction((tab) => location.hash.startsWith(`#competitors/${tab}`) && document.querySelector("#comp-body") && !document.querySelector("#comp-body").textContent.includes("Loading…"), id, { timeout: 15000 }).catch(() => {});
    await page.waitForTimeout(400);
    const text = await page.$eval("#comp-body", (x) => x.textContent);
    check(`${id} opens on a real site after All my sites`, (await route(page)).startsWith(`#competitors/${id}`) && (await picked(page)) !== "All my sites" && !text.includes("Not in the sample") && !text.includes("That didn't load"), await route(page));
  }

  // ---- switching quickly while things are still loading ------------------------------------------------------------
  await toAll(page);
  await fresh(page);
  await summaryReady(page);
  let slow = true;
  await page.route("**/api/collective/**", async (r) => { if (slow && !r.request().url().includes("site_id")) await new Promise((d) => setTimeout(d, 1200)); await r.continue(); });
  await page.selectOption("#comp-site", { label: "site-one.example" });
  await page.selectOption("#comp-site", "all");
  await page.selectOption("#comp-site", { label: "site-two.example" });
  await page.waitForTimeout(1700);
  slow = false;
  await summaryReady(page);
  // At one site the cards open for that site and carry no site chips, so a late All-my-sites answer would show as chips or as another site's id.
  const landed = await page.$$eval("#cs-rivals-list .cs-card[data-cs-card]", (x) => ({ sites: [...new Set(x.flatMap((c) => [...c.querySelectorAll(".cs-card-open[data-cs-site]")].map((b) => b.dataset.csSite)))], chips: x.reduce((n, c) => n + c.querySelectorAll(".cs-site").length, 0) }));
  check("a late answer never lands on the site now shown", landed.sites.length === 1 && landed.sites[0] === (await page.$eval("#comp-site", (x) => x.value)) && landed.chips === 0 && (await picked(page)) === "site-two.example", landed);
  await page.unroute("**/api/collective/**");

  // ---- adding a link for one site -------------------------------------------------------------------------------------
  await toAll(page);
  await fresh(page);
  await summaryReady(page);
  await low(page, "links");
  // Any domain that's a good gap for two sites at once: which ones those are depends on the demo data.
  const domain = await page.evaluate(async () => (await (await fetch("api/collective/links")).json()).gaps.find((g) => g.sites.filter((x) => x.quality === "good" && !x.in_consideration).length >= 2).domain);
  const domainRow = `#cs-links-table tr:has-text("${domain}")`;
  await page.waitForSelector(`${domainRow} [data-cs-add-host]`);
  const [first, second] = await page.$$eval(`${domainRow} [data-cs-add-host]`, (x) => x.map((b) => b.dataset.csAddHost));
  const secondId = await page.getAttribute(`${domainRow} [data-cs-add-host="${second}"]`, "data-cs-add-site");
  const add = `${domainRow} [data-cs-add-host="${second}"]`;
  const onServer = () => page.evaluate(async ([id, d]) => (await (await fetch(`api/prospects?site_id=${id}`)).json()).prospects.filter((p) => p.domain === d).length, [secondId, domain]);
  await page.dblclick(add);
  await page.waitForSelector(`${domainRow} li:has-text("${second}") .cp-yours`);
  check("added for the chosen site only, even on a double click", Boolean(await page.$(`${domainRow} [data-cs-add-host="${first}"]`)) && !(await page.$(add)), domain);
  check("one prospect on the server", (await onServer()) === 1, await onServer());
  await shot(page, "added");
  await page.click('.toast button:has-text("Undo")');
  await page.waitForSelector(add);
  check("Undo gives the Add button back", true);
  check("Undo removes it from the server", (await onServer()) === 0, await onServer());
  await page.click(".cs-flagged > summary");
  check("spam stays visible, with no Add button", (await page.$$("#cs-flagged-table tbody tr")).length > 0 && (await page.$$("#cs-flagged-table [data-cs-add]")).length === 0);
  await shot(page, "flagged");

  // ---- things that can go wrong -------------------------------------------------------------------------------------------
  await page.route("**/api/collective/keywords**", (r) => r.fulfill({ status: 500, contentType: "application/json", body: JSON.stringify({ error: "It fell over." }) }));
  await fresh(page);
  await page.waitForSelector("#cs-keywords [data-cs-retry]", { state: "attached" });
  await page.waitForSelector("#cs-rivals-list .cs-card[data-cs-card]");
  check("one list failing leaves the rest working", Boolean(await page.waitForSelector("#cs-links-table", { state: "attached", timeout: 10000 }).catch(() => null)) && Boolean(await page.$("#cs-moves .rows, #cs-moves table, #cs-moves-list")));
  await low(page, "keywords");
  await shot(page, "section-failed");
  await page.unroute("**/api/collective/keywords**");
  await page.click("#cs-keywords [data-cs-retry]");
  await page.waitForSelector("#cs-keywords-table");
  check("Try again brings the list back", true);
  bad.length = 0; problems.length = 0;

  const none = (extra) => (r) => r.request().url().includes("/collective/") ? extra(r) : r.continue();
  await page.route("**/api/collective/rivals**", async (r) => { const a = await (await r.fetch()).json(); a.coverage = { keywords: 5, checked: 0, tools: [], newest: null, oldest: null }; a.rivals.forEach((x) => Object.assign(x, { compared: 0, ranks_on: null, they_ahead: null, i_ahead: null, level: null, not_found: null })); await r.fulfill({ json: a }); });
  await page.route("**/api/collective/keywords**", none((r) => r.fulfill({ json: { sites: [], coverage: { keywords: 5, checked: 0, tools: [], newest: null, oldest: null }, total: 0, keywords: [] } })));
  await page.route("**/api/collective/moves**", none((r) => r.fulfill({ json: { sites: [], days: 30, total: 0, moves: [], blocked: ["cafe-monde.example"], not_started: ["new.example"] } })));
  await page.route("**/api/collective/links**", none((r) => r.fulfill({ json: { sites: [], gaps: [], flagged: [], funnel: { found: 0, good: 0, flagged: 0, checking: 0, shared: 0 }, rivals_total: 3, rivals_with_data: 0 } })));
  await fresh(page);
  await summaryReady(page);
  const numbers = await page.$$eval("#cbm-top [data-cs-jump]", (x) => x.map((c) => c.getAttribute("aria-label")).filter(Boolean));
  check("number cards say — when nothing is known, never 0", numbers.length === 4 && numbers[1].endsWith("—") && numbers[3].endsWith("—"), numbers);
  check("a real zero stays 0: nothing changed in 30 days", numbers[2].endsWith(": 0"), numbers);
  const leads = await page.$$eval("#cs-rivals-list .cs-card[data-cs-card]", (x) => x.map((c) => c.textContent.replace(/\s+/g, " ").trim()));
  check("no checks: no card claims a 0 lead", leads.length >= 3 && !leads.some((c) => /\b0 (ahead|keywords)|ahead on 0\b/i.test(c)), leads);
  await low(page, "keywords");
  const noChecks = await page.$eval("#cs-keywords", (x) => ({ title: x.querySelector(".empty h3")?.textContent.trim(), buttons: x.querySelectorAll(".empty button, .empty a").length }));
  check("no checks says so in one box, with no second instruction", noChecks.title === "No ranking check yet" && noChecks.buttons === 0, noChecks);
  await low(page, "moves");
  // 2026-12-28: the list is ranking changes. Which sites can't be read belongs with their page edits, in each profile.
  const noMoves = await page.$eval("#cs-moves", (x) => ({ title: x.querySelector(".empty h3")?.textContent.trim() || "", note: Boolean(x.querySelector(".cs-moves-note")) }));
  check("no ranking move says so in one box, with no line about sites not read", noMoves.title === "No ranking moved in this period" && !noMoves.note, noMoves);
  await shot(page, "no-data");
  await page.unrouteAll({ behavior: "ignoreErrors" });

  await page.route("**/api/links/sites", async (r) => { const a = await (await r.fetch()).json(); a.sites = a.sites.slice(0, 1); r.fulfill({ json: a }); });
  await fresh(page);
  await page.waitForSelector("#comp-site");
  await page.waitForTimeout(500);
  check("one site has no All my sites choice", !(await page.$$eval("#comp-site option", (o) => o.map((x) => x.value))).includes("all"));
  await summaryReady(page);
  check("one site still shows its competitors", (await page.$$("#cs-rivals-list .cs-card[data-cs-card]")).length > 0);
  await page.unrouteAll({ behavior: "ignoreErrors" });

  // ---- keyboard only -----------------------------------------------------------------------------------------------------------
  await page.emulateMedia({ reducedMotion: "reduce" });
  await toAll(page);
  await fresh(page);
  await summaryReady(page);
  await page.focus('#cbm-top [data-cs-jump="links"]');
  await page.keyboard.press("Enter");
  check("a number card opens its list and moves the keyboard there", (await page.evaluate(() => document.activeElement.dataset.csLow)) === "links" && (await page.isVisible("#cs-links")));
  await page.focus("#comp-site");
  await page.selectOption("#comp-site", { label: "site-one.example" });
  await summaryReady(page);
  check("the dropdown keeps focus after a change", (await page.evaluate(() => document.activeElement.id)) === "comp-site" && (await picked(page)) !== "All my sites");
  await page.emulateMedia({ reducedMotion: "no-preference" });

  // ---- both languages, every width ---------------------------------------------------------------------------------------------
  await toAll(page);
  await fresh(page);
  await summaryReady(page);
  for (const lang of ["en", "fr"]) {
    await page.evaluate((la) => { window.UI.state.lang = la; window.UI.render(); }, lang);
    await summaryReady(page);
    for (const width of [390, 640, 641, 860, 861, 1240, 1241, 1440, 1700]) {
      await page.setViewportSize({ width, height: 900 });
      await page.waitForTimeout(200);
      const fit = await page.evaluate(() => {
        const main = document.querySelector("#main") || document.documentElement;
        const cut = [...document.querySelectorAll("#comp-body td, #comp-body td *, #comp-body .cs-card, #comp-body .cbm-card")].filter((c) => {
          if (!c.getClientRects().length || !c.checkVisibility() || c.getBoundingClientRect().right <= innerWidth + 1) return false; // a closed <details> keeps its boxes but shows nothing
          // A table, and the row of cards on a phone, may scroll inside their own box. Nothing else may pass the edge.
          for (let up = c.parentElement; up && up.id !== "comp-body"; up = up.parentElement) if (/auto|scroll/.test(getComputedStyle(up).overflowX)) return false;
          return true;
        }).length;
        const small = [...document.querySelectorAll("#comp-body *")].filter((c) => c.children.length === 0 && c.textContent.trim() && c.getClientRects().length && c.checkVisibility() && parseFloat(getComputedStyle(c).fontSize) < 11 && !c.closest(".site-logo, .logo, [class*=logo-letter], svg")).length;
        return { sideways: document.documentElement.scrollWidth > innerWidth + 1 || main.scrollWidth > main.clientWidth + 1, cut, small };
      });
      check(`${lang} ${width}px fits`, !fit.sideways && !fit.cut && !fit.small, fit);
      if (width === 390 || width === 1440) await shot(page, `${lang}-${width}`);
    }
  }
  await page.setViewportSize({ width: 1700, height: 1000 });

  check("nothing ever asked the server for site_id=all, and no request failed", bad.length === 0, bad);
  check("no page errors", problems.filter((p) => !p.includes("Failed to load resource")).length === 0, problems);
  await browser.close();
  const failed = results.filter((x) => !x).length;
  console.log(`\n${results.length - failed} passed, ${failed} failed`);
  process.exit(failed ? 1 : 0);
})().catch((e) => { console.error(e.message.split("\n").slice(0, 3).join(" ")); process.exit(1); });
