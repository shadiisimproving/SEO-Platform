// Tracking per competitor: On, Pages only, Off, from a card's ⋯ menu and from the profile. Made-up sites only.
// Rewritten 2026-12-24 for the real app: competitors are cards, and the three choices moved into each card's menu.
// Run against the demo world: DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/app_server.py --port 8243
const { open } = require("./pw.cjs");
const fs = require("fs");
const path = require("path");
const BASE = process.argv[2] || "http://127.0.0.1:8243/";
const OUT = path.resolve("var/ui-competitor-tracking") + "/";
fs.mkdirSync(OUT, { recursive: true });
let bad = 0;
const check = (name, ok, extra = "") => { if (!ok) bad += 1; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${extra !== "" ? `  [${extra}]` : ""}`); };
(async () => {
  const { browser, page, problems } = await open({ width: 1700, height: 950 }); // wide enough for whole cards (under 1600 px they fold to logos)
  const call = (method, p, body) => page.evaluate(([m, u, b]) => fetch(u, { method: m, headers: { "content-type": "application/json" }, body: b ? JSON.stringify(b) : undefined }).then((r) => r.json()), [method, BASE + "api/" + p, body]);
  const settle = () => page.waitForTimeout(1200);
  await page.goto(BASE + "#today");
  const site = (await call("GET", "links/sites")).sites.find((s) => s.kind === "own" || s.kind === undefined) || {};
  const rows = (await call("GET", `competitors?site_id=${site.id}`)).competitors;
  check("the demo site has at least two competitors", rows.length >= 2, rows.length);
  const [first, second] = rows;
  for (const c of [first, second]) await call("PUT", `competitors/${c.id}/tracking`, { site_id: site.id, tracking: "on" }); // a rerun starts clean

  // The real app shows competitors as cards; the three choices live in each card's ⋯ menu ("Tracking and Remove").
  await page.goto("about:blank"); await page.goto(`${BASE}#competitors/summary?site=${site.host}`);
  await page.waitForSelector("#cs-rivals-list .cs-card[data-cs-card]"); await settle();
  const card = (id) => page.locator(`#cs-rivals-list .cs-card[data-cs-card="${id}"]`);
  // A choice redraws the cards, which can close the menu: open it again whenever it isn't open.
  const openMenu = async (id) => {
    if (await page.locator(`.cs-menu-pop [data-ct-id="${id}"]`).count()) return;
    await page.keyboard.press("Escape"); await page.waitForTimeout(150);
    await page.click(`#cs-rivals-list [data-cs-menu="${id}"]`);
    await page.waitForSelector(`.cs-menu-pop [data-ct-id="${id}"][data-ct-set="on"]`);
  };
  const pressed = async (id, what) => { await openMenu(id); return page.getAttribute(`.cs-menu-pop [data-ct-id="${id}"][data-ct-set="${what}"]`, "aria-pressed"); };
  check("no card shows the choices outside its menu", (await page.locator("#cs-rivals-list [data-ct-set]").count()) === 0);
  let menus = 0;
  for (const c of rows) { await openMenu(c.id); menus += await page.locator(`.cs-menu-pop [data-ct-id="${c.id}"][data-ct-set]`).count(); }
  check("every card's menu has the three choices", menus === rows.length * 3, menus);
  check("new competitors start On", (await pressed(first.id, "on")) === "true");
  check("the menu says how many are checked", /\d+ of \d+ checked/.test(await page.textContent(".cs-menu-pop .ct-checked")), await page.textContent(".cs-menu-pop .ct-checked"));

  await openMenu(first.id);
  await page.click(`.cs-menu-pop [data-ct-id="${first.id}"][data-ct-set="pages"]`); await settle();
  check("Pages only takes the keyword score off the card", (await card(first.id).locator(".cs-card-lead").count()) === 0, await card(first.id).textContent());
  check("Pages only keeps the reading state", !/Paused/.test(await card(first.id).textContent()));
  check("the choice is kept", (await pressed(first.id, "pages")) === "true");

  await openMenu(second.id);
  await page.click(`.cs-menu-pop [data-ct-id="${second.id}"][data-ct-set="off"]`); await settle();
  check("Off shows Paused", /Paused/.test(await card(second.id).textContent()), (await card(second.id).textContent()).replace(/\s+/g, " ").trim());
  await page.screenshot({ path: OUT + "1-list.png" });
  const saved = (await call("GET", `competitors?site_id=${site.id}`)).competitors;
  check("the server kept both", saved.find((c) => c.id === first.id)?.tracking === "pages" && saved.find((c) => c.id === second.id)?.tracking === "off");

  // A double click must not flip it twice or fail.
  await openMenu(second.id);
  await page.dblclick(`.cs-menu-pop [data-ct-id="${second.id}"][data-ct-set="pages"]`).catch(() => {}); await settle();
  check("a double click lands on one choice", (await call("GET", `competitors?site_id=${site.id}`)).competitors.find((c) => c.id === second.id)?.tracking === "pages");
  await page.keyboard.press("Escape"); await page.waitForTimeout(200);

  // The profile: the switch is in the header, and the keyword tab says why it's empty.
  await page.click(`#cs-rivals-list .cs-card[data-cs-card="${first.id}"] .cs-card-open`); await page.waitForSelector("#cl-profile-title"); await settle();
  await page.screenshot({ path: OUT + "2-profile-pages.png", fullPage: true });
  // The profile's header has one button that says the state ("Tracking: Pages only") and opens the same three choices.
  check("the profile's button says the state", /Pages only/.test(await page.textContent(`#comp-body [data-cl-track="${first.id}"]`)), await page.textContent(`#comp-body [data-cl-track="${first.id}"]`).catch(() => ""));
  await page.click(`#comp-body [data-cl-track="${first.id}"]`);
  await page.waitForSelector(`#popover [data-ct-id="${first.id}"][data-ct-set="on"]`);
  check("the profile shows the switch", (await page.locator(`#popover [data-ct-id="${first.id}"][data-ct-set]`).count()) === 3);
  check("the profile says the keywords are hidden", (await page.locator("#comp-body .ct-note").count()) >= 1);
  await page.click(`#popover [data-ct-id="${first.id}"][data-ct-set="on"]`); await settle();
  await page.keyboard.press("Escape"); await page.waitForTimeout(200);
  check("On brings the keywords back", (await page.locator("#comp-body .ct-note").count()) === 0);
  check("the button now says On", /:\s*On/.test(await page.textContent(`#comp-body [data-cl-track="${first.id}"]`)), await page.textContent(`#comp-body [data-cl-track="${first.id}"]`).catch(() => ""));

  // French and a narrow screen.
  await page.goBack(); await page.waitForSelector("#cs-rivals-list .cs-card[data-cs-card]"); await settle();
  await page.evaluate(() => { window.UI.state.lang = "fr"; window.UI.render?.(); }); await settle();
  await openMenu(second.id);
  const fr = await page.textContent(".cs-menu-pop");
  check("French words", /Pages seulement/.test(fr) && /Niveau de suivi/.test(fr), fr.replace(/\s+/g, " ").trim().slice(0, 120));
  await page.keyboard.press("Escape");
  await page.setViewportSize({ width: 390, height: 844 }); await settle();
  await page.screenshot({ path: OUT + "3-narrow-fr.png", fullPage: true });
  check("no sideways scroll at phone width", !(await page.evaluate(() => document.documentElement.scrollWidth > window.innerWidth + 1)));

  for (const c of [first, second]) await call("PUT", `competitors/${c.id}/tracking`, { site_id: site.id, tracking: "on" });
  const real = problems.filter((p) => !/status of 404/.test(p)); // /api/auth/me answers 404 without --login
  check("no page errors", real.length === 0, real.join(" | "));
  await browser.close();
  console.log(bad ? `${bad} FAILED` : "ALL PASSED");
  process.exit(bad ? 1 : 0);
})();
