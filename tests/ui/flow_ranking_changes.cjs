// Competitors → Ranking changes (2026-12-28, the owner: page edits "are not the important stuff I want to see with the
// competitors", "with last update on the ranking", "if I made any edit on my site that makes any change in the ranking I
// need to see"). One row per keyword whose ranking moved: me, the competitors that moved, when it was last checked, and
// my own edits before the move. A competitor's page edits are in its profile (flow_competitor_changes_in_profile.cjs).
// node tests/ui/flow_ranking_changes.cjs <demo address> [folder for screenshots]
// Needs the demo world: DB_NAME_TEST=test_x_test .venv/bin/python tests/ui/app_server.py --port 8452
// The demo world has no edit of mine between two checks, so the answer is given one on its first "you moved" row.
const { open } = require("./pw.cjs");
const BASE = (process.argv[2] || "http://localhost:8452").replace(/\/+$/, "");
const OUT = (process.argv[3] || ".") + "/ranking-changes-";
let bad = 0;
const check = (name, ok, extra = "") => { if (!ok) bad += 1; console.log(`${ok ? "PASS" : "FAIL"}  ${name}${extra !== "" ? `  [${extra}]` : ""}`); };
const text = (el) => el?.innerText.replace(/\s+/g, " ").trim() || "";

const read = (page) => page.evaluate(() => {
  const clean = (el) => el?.innerText.replace(/\s+/g, " ").trim() || "";
  return {
    tab: clean(document.querySelector("#cs-low-tabs [aria-selected=true]")),
    heads: [...document.querySelectorAll("#cs-moves-list thead th")].map(clean).filter(Boolean),
    rows: [...document.querySelectorAll("#cs-moves-list tbody tr.cs-line")].map((tr) => ({
      keyword: clean(tr.querySelector(".cs-rk-word")), me: clean(tr.querySelector(".cs-rk-me")), rivals: clean(tr.querySelector(".cs-rk-rivals")),
      when: clean(tr.querySelector(".cs-rk-date")), edit: clean(tr.querySelector(".cs-rk-edit")), editHref: tr.querySelector(".cs-rk-edit")?.getAttribute("href") || "",
    })),
    fresh: clean(document.querySelector("#cs-moves .cs-rk-fresh")), kinds: [...document.querySelectorAll("#cs-moves [data-cs-mv-kind]")].map(clean),
    foot: clean(document.querySelector('[data-tp-foot="cs-moves"]')), card: clean(document.querySelector("#cbm-top")),
  };
});

(async () => {
  const { browser, page, problems } = await open({ width: 1440, height: 1000 });
  let edited = null;
  await page.route(/\/api\/collective\/moves/, async (route) => {
    const answer = await route.fetch(), body = await answer.json();
    const row = (body.rankings || []).find((r) => r.mine.url && r.mine.from !== r.mine.to);
    if (row) { edited = row.keyword; row.my_edits = [{ id: 1, kind: "content", at: row.checked_at, changed_words: 240, url: row.mine.url }, { id: 2, kind: "title", at: row.since, changed_words: null, url: row.mine.url }]; }
    await route.fulfill({ response: answer, json: body });
  });
  await page.goto(`${BASE}/#competitors`);
  await page.waitForSelector("#cs-moves-list tbody tr.cs-line"); await page.waitForTimeout(500);
  let v = await read(page);
  await page.screenshot({ path: OUT + "1-default.png", fullPage: true });
  check("the tab open first is Ranking changes", v.tab === "Ranking changes", v.tab);
  check("four headings: Keyword, You, Competitors, Last checked", ["Keyword", "You", "Competitors", "Last checked"].every((h) => v.heads.some((x) => x.startsWith(h))) && v.heads.filter((h) => h !== "Details").length === 4, v.heads.join(" | "));
  check("every row names its keyword and the day its ranking was last checked", v.rows.length > 0 && v.rows.every((r) => r.keyword && /\d{4}/.test(r.when)), JSON.stringify(v.rows[0]));
  check("a row says where I went and where a competitor went", v.rows.some((r) => /#\d+ #\d+/.test(r.me.replace("→", "")) || /#\d+\s*#\d+/.test(r.me)) && v.rows.some((r) => /\.example/.test(r.rivals) && /#\d+/.test(r.rivals)), `${v.rows[0].me} / ${v.rows[0].rivals}`);
  check("no row is about a page edit of theirs", !v.rows.some((r) => /rewritten|New page|Page removed/.test(JSON.stringify(r))));
  check("the ranking's last update is said once by the title", /^Rankings last checked /.test(v.fresh), v.fresh);
  check("the number card and the feed above speak of ranking changes too", /Ranking changes/.test(v.card) && /All ranking changes/.test(v.card) && !/Page edits/.test(v.card));
  check("the footer counts keywords", /keywords/.test(v.foot), v.foot);

  // ---- my own edit before a move ---------------------------------------------------------------------------------------
  const mine = v.rows.find((r) => r.keyword === edited);
  check("a keyword whose page I edited before the move says so under its name", Boolean(mine) && /^You edited your page 2 times/.test(mine.edit), mine?.edit);
  check("that line opens my page in the app's Pages screen", /^#pages\?page=/.test(mine?.editHref || ""), mine?.editHref);
  check("After your edit is offered as a filter", v.kinds.some((k) => k.startsWith("After your edit")), v.kinds.join(" | "));
  await page.click('[data-cs-mv-kind="edited"]'); await page.waitForTimeout(300);
  v = await read(page);
  check("After your edit shows only those keywords", v.rows.length > 0 && v.rows.every((r) => r.edit) && v.rows.some((r) => r.keyword === edited), v.rows.map((r) => r.keyword).join(", "));
  await page.click("#cs-moves-list tbody tr.cs-line [data-cs-detail]"); await page.waitForTimeout(300);
  const box = await page.evaluate(() => { const b = document.querySelector("#cs-moves-list .cs-rk-box"); return { text: b?.innerText.replace(/\s+/g, " ").trim() || "", open: document.querySelector("#cs-moves-list [data-cs-detail]")?.getAttribute("aria-expanded"), focus: document.activeElement?.matches("[data-cs-detail]"), profile: Boolean(b?.querySelector("[data-cs-open]")) }; });
  check("Details lists me and each competitor with their pages, then my edits with their dates", /You/.test(box.text) && /\.example/.test(box.text) && /Your edits before this move/.test(box.text) && /240 words changed/.test(box.text) && /Title/.test(box.text), box.text.slice(0, 200));
  check("it says the two checks compared and the tool", /From .* to the last check/.test(box.text), box.text.slice(-90));
  check("the Details button says it is open and keeps the focus", box.open === "true" && box.focus);
  check("a competitor's name there opens its profile", box.profile);
  await page.screenshot({ path: OUT + "2-my-edit.png" });
  await page.click('[data-cs-mv-kind="mine"]'); await page.waitForTimeout(300);
  v = await read(page);
  check("You moved shows only keywords where my position changed", v.rows.length > 0 && v.rows.every((r) => /→|#\d+.*#\d+/.test(r.me)), v.rows.map((r) => r.me).join(", "));
  await page.click('[data-cs-mv-kind="all"]'); await page.waitForTimeout(300);

  // ---- French, then a phone ----------------------------------------------------------------------------------------------
  await page.evaluate(() => { document.querySelector("#acct-btn")?.click(); }); await page.waitForTimeout(300);
  await page.click('#popover [data-mock="lang"]'); await page.waitForTimeout(900);
  const fr = await page.evaluate(() => ({ tab: document.querySelector("#cs-low-tabs [aria-selected=true]")?.textContent.trim(), heads: [...document.querySelectorAll("#cs-moves-list thead th")].map((th) => th.textContent.trim()).join(" | "), edit: document.querySelector(".cs-rk-edit")?.textContent.trim() || "" }));
  check("in French the tab, the headings and my edit's line are in French", fr.tab === "Changements de classement" && /Mot-clé/.test(fr.heads) && /Dernière vérification/.test(fr.heads) && /^Vous avez modifié/.test(fr.edit), JSON.stringify(fr));
  await page.evaluate(() => { document.querySelector("#acct-btn")?.click(); }); await page.waitForTimeout(300);
  await page.click('#popover [data-mock="lang"]'); await page.waitForTimeout(900);
  await page.setViewportSize({ width: 390, height: 844 }); await page.waitForTimeout(500);
  const phone = await page.evaluate(() => ({ wide: document.documentElement.scrollWidth - document.documentElement.clientWidth, when: getComputedStyle(document.querySelector("#cs-moves-list .cs-rk-when"), "::before").content }));
  check("on a phone nothing scrolls sideways and the date keeps its label", phone.wide <= 1 && /Last checked/.test(phone.when), JSON.stringify(phone));
  await page.screenshot({ path: OUT + "3-phone.png" });
  const errors = problems.filter((p) => !/404/.test(p));
  check("no page errors", errors.length === 0, errors.join(" ; "));
  await browser.close();
  console.log(bad ? `\n${bad} FAILED` : "\nALL PASS");
  process.exit(bad ? 1 : 0);
})();
