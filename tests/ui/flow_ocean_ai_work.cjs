/* The ai-work screens: AI search, Tasks, Notes, Resources, Social, Settings each draw their layout with no page errors, at
   1440 and 390 wide. The old design is gone (2026-12-24): the address that used to ask for it (?new=0&brand=0) opens the
   same screens. AI search has no Dashboard since the menu of 2026-12-24, so its cards and weekly chart are not asked here.
   Run against tests/ui/app_server.py (demo world):
     DB_NAME_TEST=test_cb4_test .venv/bin/python tests/ui/app_server.py --port 8344 --fake-claude
     node tests/ui/flow_ocean_ai_work.cjs http://127.0.0.1:8344/ */
const assert = require("assert");
const { open } = require("./pw.cjs");
const BASE = (process.argv[2] || "http://127.0.0.1:8344/").replace(/\/?$/, "/");
const NEW = "", OLD = "?new=0&brand=0";

// Each route: what the screen must show.
const ROUTES = [
  // AI search opens on What AI says; its tabs are the area's tabs, so the screen has no tab row of its own.
  ["ai", [".ai-tabs-area", ".ai-tabs-card"]],
  ["tasks?view=kanban", ["#ow-tk-sum .cb-kpi", ".tk-board"]],
  ["tasks?view=table", ["#ow-tk-sum"]],
  ["notes", [".nv-card", "#page[data-ow=notes]"]],
  ["resources", ["#page[data-ow=resources]"]],
  ["social", [".so-stages", "#page[data-ow=social]"]],
  ["settings", ["#set-tiles .ow-set-share", ".conn-row .ow-pill"]],
];
async function seed() {
  // A few tasks in each column and a resource, so the board and the list have something to show.
  const api = async (method, path, body) => (await fetch(`${BASE}api/${path}`, { method, headers: { "Content-Type": "application/json" }, body: body ? JSON.stringify(body) : undefined })).json();
  const have = (await api("GET", "tasks")).tasks || [];
  if (have.length < 4) {
    for (const [i, status] of ["todo", "doing", "blocked", "done"].entries()) {
      const task = await api("POST", "tasks", { title: `Cobalt check task ${i + 1}`, kind: "Content", due: "2026-11-20", owner_label: "Sam" });
      if (status !== "todo") await api("PATCH", `tasks/${task.id}`, { status });
    }
  }
  if (!((await api("GET", "resources")).resources || []).length) await api("POST", "resources", { title: "Brand guide", url: "https://example.com/guide", tags: ["brief"] });
}

(async () => {
  await seed();
  let passed = 0;
  for (const width of [1440, 390]) {
    const { browser, page, problems } = await open({ width, height: 900 });
    const pageErrors = () => problems.filter((p) => p.startsWith("pageerror"));
    for (const [route, want] of ROUTES) {
      await page.goto(`${BASE}${NEW}#${route}`);
      for (const sel of want) await page.waitForSelector(sel, { timeout: 15000, state: "attached" }).catch(() => assert.fail(`${route} @${width}: ${sel} missing`));
      assert.strictEqual(await page.evaluate(() => document.documentElement.dataset.brand), "ocean");
      // No page wider than the window.
      const wide = await page.evaluate(() => document.documentElement.scrollWidth - window.innerWidth);
      assert.ok(wide <= 1, `${route} @${width}: page scrolls sideways by ${wide}px`);
      assert.deepStrictEqual(pageErrors(), [], `${route} @${width}: page errors`);
      passed++;
    }
    // Social: the Writing guide's cards are numbered steps (CSS counters), the set-up card says how many steps are done.
    if (width === 1440) {
      await page.goto(`${BASE}${NEW}#social`);
      await page.waitForSelector(".so-stages");
      if (await page.$(".so-setup")) { assert.ok(await page.$(".so-setup-prog"), "set-up progress"); passed++; }
      await page.click('[data-so-tab="guide"]');
      await page.waitForSelector("#so-niche");
      const step = await page.evaluate(() => getComputedStyle(document.querySelector("#so-body > .card > .card-head h2"), "::before").content);
      assert.ok(step && step !== "none" && step !== "normal", `guide step number: ${step}`);
      passed++;
      // Resources: Add a resource from the empty state or the head opens the same panel.
      await page.goto(`${BASE}${NEW}#resources`);
      await page.waitForSelector("#page[data-ow=resources]");
      await page.click('[data-lv-resource="new"]');
      await page.waitForSelector("#panel");
      passed++;
      assert.deepStrictEqual(pageErrors(), [], "page errors after clicks");
    }
    // The address that used to ask for the old design: the same screens, with the same parts.
    for (const [route, want] of ROUTES) {
      await page.goto("about:blank"); await page.goto(`${BASE}${OLD}#${route}`);
      for (const sel of want) await page.waitForSelector(sel, { timeout: 15000, state: "attached" }).catch(() => assert.fail(`${route} @${width} with ${OLD}: ${sel} missing`));
      assert.strictEqual(await page.evaluate(() => document.documentElement.dataset.brand), "ocean", `${route}: ${OLD} changes nothing`);
      assert.strictEqual(await page.evaluate(() => document.documentElement.dataset.newmenu), "1", `${route}: ${OLD} keeps the menu`);
      passed++;
    }
    // And a plain address after it.
    await page.goto(`${BASE}${NEW}#tasks`);
    await page.waitForSelector("#ow-tk-sum");
    assert.deepStrictEqual(pageErrors(), [], "page errors");
    passed++;
    await browser.close();
  }
  console.log(`flow_ocean_ai_work: ${passed} checks passed`);
})().catch((e) => { console.error(e); process.exit(1); });
