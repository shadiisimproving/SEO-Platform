/* The market areas after the menu of 2026-12-24 (dash-market.js): Links keeps its Dashboard, whose "See all" buttons land on
   the tab that holds the list. Competitors and AI search have no Dashboard any more: their old addresses open Competitors
   and What AI says, and AI search's own tabs are the area's tabs (no inner tab row). No sideways scroll at 390 px, no page
   errors. Run against tests/ui/app_server.py:
     DB_NAME_TEST=<db>_test .venv/bin/python tests/ui/app_server.py --port 8331
     BASE=http://127.0.0.1:8331 node tests/ui/flow_dash_c.cjs */
const assert = require("assert");
const { open } = require("./pw.cjs");
const BASE = process.env.BASE || "http://127.0.0.1:8331";

(async () => {
  const { browser, page } = await open({ url: `${BASE}/#today` });
  const errs = [];
  page.on("pageerror", (e) => errs.push(e.message));
  const tabs = () => page.$$eval(".area-tabs .page-tab", (els) => els.map((e) => (e.getAttribute("aria-current") ? "*" : "") + e.textContent.trim()));
  const lit = () => page.$eval("#sidebar [aria-current=page]", (e) => e.dataset.area).catch(() => null);
  const dash = async () => {
    await page.goto("about:blank"); await page.goto(`${BASE}/#links-dash?site=site-one.example`);
    await page.waitForSelector(".dash-page .cb-card", { timeout: 15000 });
    await page.waitForFunction(() => !document.querySelector(".dash-page .dash-wait"), null, { timeout: 15000 }).catch(() => {});
    await page.waitForTimeout(300);
  };
  const hashIs = (start) => page.waitForFunction((s) => location.hash.startsWith(s), start, { timeout: 10000 });

  // 1. Links opens on its Dashboard and lights its area; Competitors and AI search open on their one screen, no Dashboard tab.
  await page.waitForSelector('#sidebar [data-area="links"]');
  await page.click('#sidebar [data-area="links"]');
  await hashIs("#links-dash");
  await page.waitForSelector(".dash-page .cb-card");
  assert.deepStrictEqual(await tabs(), ["*Dashboard", "Backlinks", "Link gaps"]);
  assert.strictEqual(await lit(), "links");
  await page.click('#sidebar [data-area="competitors"]');
  await hashIs("#competitors/summary");
  assert.deepStrictEqual(await tabs(), [], "Competitors is one screen: no tab row");
  assert.strictEqual(await lit(), "competitors");
  await page.click('#sidebar [data-area="ai"]');
  await hashIs("#ai");
  await page.waitForSelector(".ai-tabs-area", { timeout: 15000 });
  assert.deepStrictEqual((await tabs()).slice(0, 2), ["*What AI says", "AI Overviews"], "AI search's tabs are the area's tabs");
  assert.ok(!(await tabs()).some((x) => /Dashboard|Assistants|Page types|Landing pages|Cited pages/.test(x)), "no Dashboard and none of the old AI tabs");
  assert.strictEqual(await page.$$eval(".ai-tabs-card [role=tablist]", (e) => e.length), 0, "no inner tab row");
  assert.strictEqual(await lit(), "ai");

  // 2. The old Dashboard addresses open the screen that took them in.
  for (const [old, start, area] of [["competitors-dash", "#competitors/summary", "competitors"], ["ai-dash", "#ai", "ai"]]) {
    await page.goto("about:blank"); await page.goto(`${BASE}/#${old}`);
    await hashIs(start);
    await page.waitForTimeout(800);
    assert.strictEqual(await page.$$eval(".dash-page", (e) => e.length), 0, `#${old} draws no dashboard`);
    assert.strictEqual(await lit(), area);
  }

  // 3. Links: See all opens Backlinks (Lost, or every link) and Link gaps, which keeps Links lit.
  await dash();
  await page.click('[data-dm-bl="lost"]');
  await hashIs("#backlinks");
  assert.strictEqual(await lit(), "links");
  await dash();
  await page.click('.dm-kpis6 [data-dm-bl="all"]');
  await hashIs("#backlinks");
  await dash();
  const gaps = await page.$('[data-dm-hash^="#competitors/gaps"]');
  if (gaps) {
    await gaps.click();
    await hashIs("#competitors/gaps");
    await page.waitForTimeout(800);
    assert.strictEqual(await lit(), "links");
    assert.ok((await tabs()).includes("*Link gaps"), `Link gaps is the tab marked: ${await tabs()}`);
  }

  // 4. The area row moves to AI Overviews (a Competitors screen that lives in AI search) and back.
  await page.click('#sidebar [data-area="ai"]');
  await page.waitForSelector('.area-tabs [data-nm-comp="ai"]');
  await page.click('.area-tabs [data-nm-comp="ai"]');
  await hashIs("#competitors/ai");
  await page.waitForTimeout(800);
  assert.strictEqual(await lit(), "ai");
  assert.ok((await tabs()).includes("*AI Overviews"));
  // No report uploaded here: no Google AI report tab.
  assert.ok(!(await tabs()).some((x) => x.includes("Google AI report")));

  // 5. A phone: no sideways scroll on the Links dashboard.
  await page.setViewportSize({ width: 390, height: 844 });
  await dash();
  const over = await page.evaluate(() => { const m = document.querySelector("#main"); return Math.max(document.documentElement.scrollWidth - innerWidth, m ? m.scrollWidth - m.clientWidth : 0); });
  assert.ok(over <= 0, `links-dash scrolls sideways by ${over}px at 390`);

  assert.deepStrictEqual(errs, [], `page errors: ${errs.join(" | ")}`);
  await browser.close();
  console.log("flow_dash_c: ok");
})().catch((err) => { console.error(err); process.exit(1); });
