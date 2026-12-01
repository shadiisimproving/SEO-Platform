// Site health → Site audit, driven the way a person would: run an audit of my own site, open a problem group, Show pages,
// open a row, add a column, then paste an address that isn't in the app. Screenshots go to the folder named second.
// Needs: DB_NAME_TEST=<idle test database> .venv/bin/python tests/ui/app_server.py --port 8291
const path = require("path");
const { open } = require("./pw.cjs");
const ROOT = process.argv[2] || "http://127.0.0.1:8291/";
const SHOTS = process.argv[3] || "/tmp";
const results = [];
const check = (name, ok, detail = "") => { results.push(ok); console.log(`${ok ? "ok  " : "FAIL"} ${name}${ok || !detail ? "" : `: ${JSON.stringify(detail)}`}`); };
const shot = (page, name) => page.screenshot({ path: path.join(SHOTS, `${name}.png`), fullPage: true });
const texts = (page, selector) => page.locator(selector).allTextContents();

async function waitDone(page, ms = 90000) {
  await page.waitForFunction(() => !document.querySelector(".sa-progress") && document.querySelector(".sa-head"), null, { timeout: ms });
  await page.waitForTimeout(600);
}

(async () => {
  const { browser, page } = await open({ width: 1440, height: 1000 });
  const errors = [];
  page.on("pageerror", (err) => errors.push(err.message));
  // A refused address answers 400 and the harness has no login (auth/me 404): those are answers, not script errors.
  page.on("console", (msg) => { if (msg.type() === "error" && !msg.text().startsWith("Failed to load resource")) errors.push(msg.text()); });
  await page.goto(`${ROOT}#health/audit`);
  await page.waitForSelector("#sa-form", { timeout: 20000 });
  check("the Site audit tab opens on its own address", (await page.getAttribute('[data-health-tab="audit"]', "aria-selected")) === "true");
  await shot(page, "sa-1-start");

  const sites = (await texts(page, "#sa-pick option")).map((s) => s.trim());
  check("the site list has my sites and Another address", sites.length >= 2 && sites.includes("Another address…"), sites);
  await page.click("#sa-run");
  await page.waitForSelector(".sa-progress", { timeout: 10000 }).catch(() => {});
  await shot(page, "sa-2-running");
  await waitDone(page);
  await shot(page, "sa-3-done");
  const facts = (await texts(page, ".sa-fact dt")).map((s) => s.trim());
  check("the answer comes first: pages with problems", facts[0] === "With problems", facts);
  const groups = await page.locator(".sa-area").count();
  check("all seven groups are listed", groups === 7, groups);

  await page.locator(".sa-area summary").first().click();
  await page.waitForTimeout(200);
  const show = page.locator(".sa-area[open] [data-sa-show]").first();
  if (await show.count()) {
    const code = await show.getAttribute("data-sa-show");
    await show.click();
    await page.waitForTimeout(1200);
    const chip = await page.locator(".sa-filter-chip").textContent().catch(() => "");
    check("Show pages filters the table and says so", Boolean(chip), code);
    const rows = await page.locator(".sa-row").count();
    check("the filtered table has rows", rows > 0, rows);
    await shot(page, "sa-4-filtered");
    await page.locator(".sa-row").first().click();
    await page.waitForSelector(".sa-detail-grid", { timeout: 8000 });
    await page.waitForTimeout(300);
    const detail = await page.locator(".sa-detail").textContent();
    check("a row opens its details under it", detail.includes("Problems") && detail.includes("Facts"));
    await shot(page, "sa-5-row");
    await page.click("#sa-clear");
    await page.waitForTimeout(1000);
  } else check("a group has a Show pages button", false);

  await page.click(".sa-cols > summary");
  await page.check('[data-sa-col="meta_len"]');
  await page.check('[data-sa-col="links_in"]');
  await page.waitForTimeout(400);
  const heads = (await texts(page, ".sa-table thead th")).map((s) => s.trim());
  check("Columns adds columns", heads.includes("Meta length") && heads.includes("Links in"), heads);
  await page.click(".sa-cols > summary");
  await page.click('[data-sa-sort="words"]');
  await page.waitForTimeout(900);
  check("a column sorts", (await page.getAttribute('th:has([data-sa-sort="words"])', "aria-sort")) !== "none");
  const href = await page.getAttribute("#sa-export", "href");
  const csv = await (await page.request.get(new URL(href, ROOT).toString())).text();
  check("Export CSV gives every row with its problems", csv.includes("Address,Answer") && csv.split("\n").length > 2, csv.slice(0, 120));
  await shot(page, "sa-6-columns");

  await page.selectOption("#sa-pick", "url");
  await page.waitForSelector("#sa-url");
  await page.click("#sa-run");
  await page.waitForSelector("#sa-start-err");
  check("an empty address says what to do", (await page.locator("#sa-start-err").textContent()).includes("Enter the address"));
  await page.fill("#sa-url", "localhost");
  await page.click("#sa-run");
  await page.waitForTimeout(800);
  check("a private address is refused in plain words", ((await page.locator("#sa-start-err").textContent().catch(() => "")) || "").length > 0);
  await shot(page, "sa-7-pasted-error");

  await page.setViewportSize({ width: 390, height: 900 });
  await page.goto(`${ROOT}#health/audit`);
  await page.waitForSelector(".sa-head", { timeout: 20000 });
  await page.waitForTimeout(800);
  const wide = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
  check("the phone screen doesn't scroll sideways", wide <= 1, wide);
  await shot(page, "sa-8-phone");

  check("no script errors", errors.length === 0, errors.slice(0, 5));
  await browser.close();
  const failed = results.filter((ok) => !ok).length;
  console.log(failed ? `${failed} FAILED` : "all passed");
  process.exit(failed ? 1 : 0);
})().catch((err) => { console.error(err); process.exit(1); });
