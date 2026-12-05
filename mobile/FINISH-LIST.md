# Phone app: finish list (step J)

Updated 2026-12-05. The app is live (iPhone home-screen web app at /app/, second release `dd10f5f`, 4 Dec 2026).
For now only the iPhone matters: Android work is on hold.

## Still open
- [ ] Android push: Firebase (waits on the owner's project files). **On hold: iPhone only for now.**
- [ ] `SelectionBar` inside a tab sits above the bottom bar (Keywords): check that it looks right everywhere.
- [ ] Server: CSV prospect save accepts a domain already in Done.
- [ ] Server: accepting a competitor suggestion answers no display name; connections/serpapi vs /SerpApi case differs.
- [ ] Server: search/detail for a query returns split: [] and countries: null in test data: check with real data.

## Not a bug
- POST competitors/many splits a line with spaces into several addresses: on purpose, a pasted list may be separated
  by spaces (seo/competitors/suggest.py split_addresses), and an address never holds a space.
- Login csrf from auth/login: login answers the session's token (seo/web/auth.py), the same one /api/boot gives.

## Done
### App
- [x] Links: Pages' tasks → '/work/task/<id>', Pages' keywords → '/keywords/keyword/<id>' (ff39e39).
- [x] `DetailPage`: back arrow when a detail page is opened straight from a link (ff39e39).
- [x] Web fallback fonts: flags, Arabic and Japanese text (ff39e39).
- [x] `avoid_dynamic_calls` lint on app-wide, nothing left (ff39e39).
- [x] `ApiError` keeps the response body; `GrowingList` keeps its place on refresh (ff39e39).
- [x] Toolkit `Semantics(excludeSemantics)` swallowing taps for screen readers (ff39e39, cc02462).
- [x] French re-exported from tool/fr/*.json (2cb4468, 6,961 words).
- [x] APK split per ABI (arm64 + older phones) and the web build trimmed (tool/build_web.sh).
- [x] Competitors: view-only header has no gap where Refresh was; number-card labels not cut (876df22).
- [x] Duplicate French "Open": the Tasks card uses its own "Open tasks" key (876df22).
- [x] Deep links kept at start-up; whole-number chart steps on small counts.
- [x] Repeated helpers moved into the toolkit (2026-12-05):
  - `core/text.dart`: `asMap`/`asList`/`asNum`/`asStr`, `dec1`, `shortUrl`, `wordsOf`, `readable`, `engineName`,
    `textItems` (was the Competitors `asList`).
  - `widgets/common.dart`: `SubHead` (with `count`, `trailing`, `padding`, `compact`) and `NumGrid`.
  - Each area's own spacing stays as a constant (`kwHeadPad`, `compHeadPad`, `searchHeadPad`, `pagesHeadPad`),
    so no screen moved (checked by screenshot, before vs after, 22 views). Search's wrapping grid is `NumWrap`.
  - Left in their areas on purpose, because they look different: the number cards (`NumCard`, Today's `_NumCard`),
    `Tag`/`Pill`, `NoteLine`, `pathOf` (each area shows a different part of the address), `countryName` (two
    lists), `signed`. Merging them would change what screens show.

### From the full-app check (2026-12-01)
- [x] New member stuck on "Choose your password"; bottom bar by access; period sheet, date range, chart steps,
  push screen dead end.
- [x] Bought links: one total per currency, pending links counted, blank Billed is a dash (e6ceb12).
- [x] Today "On page 1", Keyword positions, site without Search Console rows (e6ceb12).
- [x] Keywords Up/Down chips and By bucket follow the chosen ranking (e6ceb12).
- [x] Keyword detail impressions and "Searches that bring it": accent-free matching (e6ceb12, 85389b6).
- [x] Traffic → Leads counts and "no page rows" wording (e6ceb12).
- [x] Team → Add a person: Add stays off until valid, errors visible, "Terminé" (876df22).
- [x] English left in French; French labels cut off; Overview pills; site picker (876df22).
- [x] Site map's website choice says it switches the whole app (876df22).
- [x] "+ Task" becomes "Open task"; Board follows a moved card (876df22).
- [x] Numbers that disagreed between screens (e6ceb12).
- [x] Layout: bottom space, Add buttons 16 px from the edge, chips wrap, health line full width (876df22).
- [x] No 404 for /api/logos; wording fixes (876df22).

### Server (seo/)
- [x] PUT backlinks/budget no longer wipes the overall budget (a6ae2dd).
- [x] GET backlinks/<id> returns the full row (85389b6).
- [x] Bought links: blank price is not 0 € (85389b6, e6ceb12).
- [x] Today leads-drop ISO days; competitor_id on rival rows; accent-free rankings/positions; site-map page with or
  without the trailing slash; no repeat certificate alert; rows_from on metrics/page; "1 folder"; page-pairs
  says it exists; notes clash to the millisecond (85389b6).
