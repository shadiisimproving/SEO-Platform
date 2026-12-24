// A competitor's profile has exactly four tabs since 2026-12-24 (the owner): Changes, Keywords, Pages, Links.
// The flows written for the ten tabs it had still name the old ones; openProfileTab() opens where each went:
//   activity  -> Changes (how fast they publish and edit sit under the timeline; the site's age moved to Pages, Their site)
//   questions -> Keywords, the Questions choice        ai   -> Keywords, the AI Overviews choice
//   site      -> Pages, Their site                     map  -> Pages, Site map
//   gaps      -> Links (this competitor's Link gaps)
//   pairs     -> no tab: the Page vs page button in the profile's head opens the Page vs page view on this competitor
// keywords and pages open on their first part (the keyword list, Their pages), whatever part was left open.
const PLACE = {
  changes: ["changes"], activity: ["changes"],
  keywords: ["keywords", "list"], questions: ["keywords", "questions"], ai: ["keywords", "ai"],
  pages: ["pages", "pages"], site: ["pages", "site"], map: ["pages", "map"],
  links: ["links"], gaps: ["links"],
};
async function openProfileTab(page, id) {
  const [tab, part] = PLACE[id] || [id];
  await page.click(`[data-pt-tab="${tab}"]`);
  if (tab === "keywords" && part === "list") {
    // Back on the list when AI Overviews or Questions was left open: any keyword choice goes there.
    if (await page.$('#pt-panel [data-pt-kwview][aria-pressed="true"]')) await page.click("#pt-panel [data-cl-kw]");
  } else if (tab === "keywords") await page.click(`#pt-panel [data-pt-kwview="${part}"]`);
  else if (tab === "pages") await page.click(`#pt-panel [data-pt-pgview="${part}"]`);
}
module.exports = { openProfileTab, PLACE };
