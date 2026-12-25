// Link gaps lists each domain's links inside its row (2026-11-10): anchor text, Page Authority, the linking page → the
// competitor page. A Ubersuggest file is uploaded the way the owner does it, then the column is sorted, filtered and searched.
//   DB_NAME_TEST=test_reflinks_test .venv/bin/python tests/ui/app_server.py --port 8247
//   node tests/ui/flow_link_gap_links.cjs http://127.0.0.1:8247/
const { open } = require("./pw.cjs");
const fs = require("fs");
const path = require("path");
const BASE = process.argv[2] || "http://127.0.0.1:8247/";
const OUT = path.resolve("var/ui-link-gap-links") + "/";
fs.mkdirSync(OUT, { recursive: true });
let bad = 0;
const check = (name, ok, extra = "") => { if (!ok) bad += 1; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${extra !== "" ? `  [${extra}]` : ""}`); };

// Domains that are gaps in the demo, with the same Domain Authority, so only the link details are new. barista-mag and foodblog
// already link to site-one, so they are rightly not gaps.
const FILE = path.join(OUT, "backlink-report.csv");
const line = (n, title, from, to, da, pa, spam, anchor) => `${n},"${title}","${from}","${to}",${da},${pa},${spam},"${anchor}","2025-05-13","2026-11-04"`;
fs.writeFileSync(FILE, "﻿" + [
  "No,Source Page Title,Source URL,Target URL,Domain Authority,Page Authority,Spam Score,Anchor Text,First Seen,Last Seen",
  line(1, "Best subscriptions", "https://coffee-review.example/best-subscriptions", "https://rival-one.example/subscribe", 62, 44, 3, "best coffee subscription"),
  line(2, "Beans of the month", "https://coffee-review.example/beans-of-the-month", "https://rival-one.example/", 62, 31, 3, "rival-one.example"),
  line(3, "Roasters list", "https://coffee-review.example/roasters", "https://rival-one.example/about", 62, 25, 3, "a roaster in Dubai"),
  line(4, "Gift ideas", "https://coffee-review.example/gifts", "https://rival-one.example/gifts", 62, 19, 3, "coffee gift box"),
  line(5, "Kitchen gear", "https://home-kitchen.example/gear", "https://rival-one.example/beans", 47, 15, 6, "single origin beans"),
  line(7, "Story", "https://local-news.example/story", "https://rival-one.example/", 54, 36, 2, "local roastery"),
].join("\n"));

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 950 });
  await page.goto(BASE + "#competitors/gaps"); await page.waitForSelector("#cg-table", { timeout: 20000 }); await page.waitForTimeout(600);

  // Upload, as the owner does: the Upload links button beside Add a domain. The Sources bar is gone.
  check("the Sources bar is gone", (await page.locator("#cg-sources-fold").count()) === 0);
  check("Upload links sits beside Add a domain", (await page.locator("#cg-upload-head").count()) === 1 && (await page.locator("#cg-add-domain-head").count()) === 1); // in the head bar in the new design
  await page.click("#cg-upload-head");
  await page.waitForSelector("#cg-up-file");
  check("the upload window says which competitors have a file", (await page.locator("#cg-up-who option").allTextContents()).every((o) => / · /.test(o)));
  const who = await page.locator("#cg-up-who option").evaluateAll((opts) => opts.find((o) => o.textContent.trim().startsWith("rival-one.example "))?.value);
  await page.selectOption("#cg-up-who", who);
  await page.setInputFiles("#cg-up-file", FILE);
  await page.click("#cg-up-send");
  await page.waitForTimeout(2500);
  await page.keyboard.press("Escape").catch(() => {});
  await page.goto(BASE + "#competitors"); await page.goto(BASE + "#competitors/gaps");
  await page.waitForSelector("#cg-table", { timeout: 20000 }); await page.waitForTimeout(800);
  await page.screenshot({ path: OUT + "1-after-upload.png", fullPage: false });

  const heads = (await page.locator("#cg-table > thead th").allTextContents()).map((h) => h.trim());
  // 2026-11-12 (UI critique): Authority, Page Authority and Spam score share one Strength cell; the anchor text is in the "N links" disclosure.
  check("Strength and Links columns, no separate Page Authority or Anchor text", heads.includes("Strength") && heads.includes("Links") && !heads.includes("Page Authority") && !heads.includes("Anchor text"), heads.join(" | "));
  const idle = await page.locator("#cg-table > thead .th-btn").evaluateAll((bs) => bs.map((b) => ({ icon: !!b.querySelector("svg path"), cursor: getComputedStyle(b).cursor })));
  check("every heading shows a sort mark and a hand cursor before any click", idle.length === 5 && idle.every((b) => b.icon && b.cursor === "pointer"), JSON.stringify(idle));
  const row = (domain) => page.locator(`#cg-table tr[data-cg-row="${domain}"]`);
  const cr = row("coffee-review.example");
  const cell = (n) => cr.locator(`> td:nth-child(${n})`);
  check("the Strength cell holds the strongest page's Page Authority", /Page\s*44/.test(await cell(4).textContent()), await cell(4).textContent());
  check("the row no longer carries an anchor line", (await cr.locator(".cg-anchor").count()) === 0);
  check("the row says how many links it has", /^6 links$/.test((await cr.locator("[data-cg-links]").textContent()).trim()), await cr.locator("[data-cg-links]").textContent());
  check("no links are listed until the row is opened", (await page.locator(".cg-links-row").count()) === 0);
  check("Links to shows logos, not addresses", (await cr.locator("td:nth-child(3) .site-logo").count()) >= 1 && !/rival-one/.test(await cell(3).textContent()), await cell(3).textContent());
  check("a logo still names its site", /\.example$/.test(await cr.locator("td:nth-child(3) .cg-logo").first().getAttribute("aria-label")));

  await cr.locator("[data-cg-links]").click(); await page.waitForTimeout(300);
  // 4 links from this file, 1 from each of the demo's files (no anchor text there).
  const panel = page.locator(".cg-links-row");
  const linkRows = panel.locator(".cg-links-table tbody tr");
  const focused = await page.evaluate(() => document.activeElement?.dataset?.cgLinks);
  check("the button opens all the links under the row, focus stays on it", (await linkRows.count()) === 6 && focused === "coffee-review.example", `${await linkRows.count()} ${focused}`);
  const subHeads = (await panel.locator("thead th:not(.tt-pick)").allTextContents()).map((h) => h.trim());
  check("the links table has one column each", subHeads.join() === "Anchor text,Page authority,Linking page,Points to", subHeads.join(" | "));
  const first = linkRows.first();
  check("each link gives its own anchor, PA, page and target", /best coffee subscription/.test(await first.textContent()) && (await first.locator("td:nth-child(3)").textContent()).trim() === "44" && /best-subscriptions/.test(await first.locator("td:nth-child(4)").textContent()) && /subscribe/.test(await first.locator("td:nth-child(5)").textContent()));
  check("the linking page opens in a new tab", (await first.locator("td:nth-child(4) a").getAttribute("target")) === "_blank");
  check("the route didn't change: no other page opened", (await page.evaluate(() => location.hash)) === "#competitors/gaps");
  await page.screenshot({ path: OUT + "2-row-open.png" });
  const pas = async () => (await linkRows.locator("td:nth-child(3)").allTextContents()).map((x) => parseInt(x, 10)).filter((n) => !Number.isNaN(n));
  await page.click('[data-cg-link-sort="pa"]'); await page.waitForTimeout(300);
  const paDown = await pas();
  check("the links sort by Page Authority, biggest first", paDown.length >= 4 && paDown.every((n, i) => !i || n <= paDown[i - 1]), paDown.join());
  await page.click('[data-cg-link-sort="pa"]'); await page.waitForTimeout(300);
  const paUp = await pas();
  check("a second click sorts them smallest first", paUp.every((n, i) => !i || n >= paUp[i - 1]), paUp.join());
  await page.click('[data-cg-link-sort="anchor"]'); await page.waitForTimeout(300);
  check("the links sort by anchor text, A to Z", /a roaster in Dubai/.test(await linkRows.first().textContent()), await linkRows.first().textContent());
  await row("local-news.example").locator("[data-cg-links]").click(); await page.waitForTimeout(300);
  check("opening another domain closes the first", (await page.locator(".cg-links-row").count()) === 1 && (await cr.locator("[data-cg-links]").getAttribute("aria-expanded")) === "false");
  await row("local-news.example").locator("[data-cg-links]").click(); await page.waitForTimeout(300);
  check("the button folds it back", (await page.locator(".cg-links-row").count()) === 0);

  // Sorting by Strength: one tool's scores against each other (SEO review 2026-11-17, #7). The leading tool's scores come
  // first, biggest first, then smallest first; another tool's always come after, on their own scale.
  const order = async () => (await page.locator("#cg-table > tbody > tr").evaluateAll((rows) => rows.map((r) => r.dataset.cgRow)));
  const auths = async () => page.locator("#cg-table > tbody > tr[data-cg-row] .cg-auth").evaluateAll((cells) => cells.map((c) => ({
    n: parseInt(c.querySelector(".tabular").textContent.replace(/\D/g, ""), 10), tool: (c.querySelector("img")?.alt || c.querySelector(".tag")?.textContent || "").replace(/^.*\(([^)]+)\).*$/, "$1").toLowerCase(),
  })));
  const ordered = (list, dir) => {
    const tools = list.map((x) => x.tool).filter((tool, i, all) => all.indexOf(tool) === i);
    const grouped = tools.every((tool) => { const at = list.map((x, i) => (x.tool === tool ? i : -1)).filter((i) => i >= 0); return at[at.length - 1] - at[0] === at.length - 1; });
    return grouped && tools.every((tool) => { const n = list.filter((x) => x.tool === tool).map((x) => x.n); return n.every((v, i) => !i || (dir === "down" ? v <= n[i - 1] : v >= n[i - 1])); });
  };
  await page.click('[data-cg-sort="authority"]'); await page.waitForTimeout(400);
  const down = await auths();
  check("sorting by Strength puts each tool's highest first, one tool after the other", down.length > 2 && ordered(down, "down"), JSON.stringify(down));
  check("the heading says it's sorted", (await page.locator('th:has([data-cg-sort="authority"])').getAttribute("aria-sort")) === "descending");
  await page.click('[data-cg-sort="authority"]'); await page.waitForTimeout(400);
  const up = await auths();
  check("a second click sorts smallest first, the leading tool still first", ordered(up, "up") && up[0].tool === down[0].tool, JSON.stringify(up));
  await page.click('[data-cg-sort="authority"]'); await page.waitForTimeout(300);

  // Filtering by Page Authority.
  await page.click("#cg-filters"); await page.waitForSelector("#cg-pa", { timeout: 8000 }); // the filters sit in the Filter box in the new design
  await page.selectOption("#cg-pa", "40"); await page.waitForTimeout(400);
  const strong = await order();
  check("Page Authority 40 or more keeps only domains with such a link", strong.join() === "coffee-review.example", strong.join(", "));
  await page.selectOption("#cg-pa", "30"); await page.waitForTimeout(400);
  check("30 or more adds local-news (PA 36)", (await order()).sort().join() === "coffee-review.example,local-news.example", (await order()).join(", "));
  check("focus stays on the filter", (await page.evaluate(() => document.activeElement?.id)) === "cg-pa");
  await page.screenshot({ path: OUT + "3-pa-40.png" });
  await page.selectOption("#cg-pa", ""); await page.waitForTimeout(300);

  // Search finds anchor text, and the matching link comes first in its row.
  await page.fill("[data-tp-search]", "gift box"); await page.waitForTimeout(700);
  const found = await order();
  check("searching anchor text finds the domain", found.length === 1 && found[0] === "coffee-review.example", found.join(", "));
  check("the row's Strength shows the matching link's own Page Authority", /Page\s*19/.test(await cell(4).textContent()), await cell(4).textContent());
  await page.screenshot({ path: OUT + "4-search-anchor.png" });
  await page.click("[data-tp-clear]"); await page.waitForTimeout(400);

  // One competitor chosen: only its links show.
  await page.click("#cg-filter"); await page.waitForTimeout(300);
  await page.locator(".cg-pick-menu [data-cg-choose]", { hasText: "rival-two.example" }).click(); await page.waitForTimeout(400);
  // The demo's rival-two file gives coffee-review one link, with no anchor text in that file.
  const onlyTwo = await cell(5).textContent();
  await cr.locator("[data-cg-links]").click(); await page.waitForTimeout(300);
  const twoPanel = await page.locator(".cg-links-row").textContent();
  check("with rival-two chosen, coffee-review shows only rival-two's link", /^1 link$/.test(onlyTwo.trim()) && /No anchor text/.test(twoPanel) && !/best coffee subscription/.test(twoPanel), `${onlyTwo.trim()} | ${twoPanel.replace(/\s+/g, " ").trim().slice(0, 80)}`);
  await cr.locator("[data-cg-links]").click(); await page.waitForTimeout(300);
  await page.click("#cg-filter"); await page.click('[data-cg-choose=""]'); await page.waitForTimeout(300);

  // French.
  await page.evaluate(() => { UI.state.lang = "fr"; UI.render(); }); await page.waitForTimeout(500);
  const frHeads = await page.locator("#cg-table > thead th").allTextContents();
  check("the heading is in French", frHeads.some((h) => /Force/.test(h)) && frHeads.some((h) => /Liens/.test(h)), frHeads.join(" | "));
  check("the links button is in French", /6 liens/.test(await cr.locator("[data-cg-links]").textContent()));
  await page.evaluate(() => { UI.state.lang = "en"; UI.render(); }); await page.waitForTimeout(400);

  // Phone width: no sideways scroll on the page.
  await page.setViewportSize({ width: 390, height: 860 }); await page.waitForTimeout(600);
  const wide = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  check("no sideways scroll on a phone", wide <= 1, wide);
  await cr.locator("[data-cg-links]").click(); await page.waitForTimeout(400);
  const wideOpen = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  check("no sideways scroll with a domain open on a phone", wideOpen <= 1, wideOpen);
  await page.locator('tr[data-cg-row="coffee-review.example"]').scrollIntoViewIfNeeded();
  await page.screenshot({ path: OUT + "5-phone.png" });

  const real = problems.filter((p) => !/Failed to load resource/.test(p)); // the sign-in probe answers 404 with accounts off, as in every flow
  check("no console errors", real.length === 0, real.slice(0, 3).join(" / "));
  await browser.close();
  console.log(bad ? `${bad} FAILED` : "ALL PASSED");
  process.exit(bad ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(1); });
