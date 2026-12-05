# Building a screen of the phone app

The phone app is SEO Command Center on Android (an APK) and iPhone (the same Flutter code built for the web, at `/app/`).
It talks to the same server and API as the web app (`design/mockups/*.js` + `seo/web/*_api.py`). Every web screen gets a
real phone screen: **no web pages inside the app**.

Plan: `~/.claude/plans/plan-seo-command-center-flutter-mobile-app-2026-12-01.md`. Approved look:
`~/Documents/seo-cc-mobile-mockup-2026-12-01/phone-mockup.html` (open it; match it).

## Rules
- **Same data, same words as the web.** Read the web screen's JS first (which API calls, which fields, which sentences),
  and copy its rules: what a blank means, which numbers are compared, when a button shows. Never invent numbers or
  features. A blank is never shown as 0. Positions past the checked depth show as `>10` (or the depth).
- **Phone layout, not a squeezed web page:**
  - Wide tables become rows in a card (`GrowingList` + `RowTile`): 3–4 key facts per row, tap opens a detail page (`DetailPage`).
  - Column headers become the **Sort** sheet (`SortButton`); filter rows become chips (`ChipRow`) or the sheet's `extra`.
  - Side panels become detail pages or sheets (`openSheet`). Hover tips become tap tips (`TapTip`).
  - Multi-select is long-press, with `SelectionBar` at the bottom.
- **Words:** every string through `tr('English')` / `trf('… {n} …', {'n': 3})`. The web's French is already in
  `assets/i18n/fr.json` (6,782 phrases). If your English phrase is new (not on the web), add its French to
  `tool/fr/<your-area>.json` (and only there).
- **Colours:** only `C.of(context)` tokens (light and dark both work). Blue = you, purple = them. Green/amber/red only
  for status, always with an arrow, icon or word. No new colours, no shadows, no gradients except the charts' soft fill.
- **Access:** hide what the person can't open or change: `ref.watch(accessProvider)` → `can(section)`,
  `canEdit(section)`, `canSpend()`, `everySite()`, `canAdmin()`. The server is the real guard.
- **Site and period:** `ref.watch(siteProvider)` (null = All sites), `siteQuery(ref)` for `site_id`;
  `ref.watch(periodProvider)` → `.search()` for Search Console screens, `.days(ref.watch(lastDayProvider))` for
  day-based (Google Analytics) screens, exactly as the web's `UI.range.search()` / `UI.range.days()`.
- **States:** every screen has loading (`Loaded` shows grey blocks), empty (`Empty` with the next step), error
  (`Failed`), and View-only (no edit buttons).
- **Touch:** targets at least 44 px; text never below 12 px; numbers use tabular figures.

## The toolkit (use it; don't rebuild it)
- `core/load.dart`: `Req(path, query)`, `apiGet(req)` (cached 5 min), `Loaded(req, data: …)`, `reload(ref, req)`,
  and the `Json` extension (`x.map`, `x.list`, `x.str`, `x.number`, `x.integer`, `x.yes`) to read answers safely.
- `core/api.dart`: `Api.instance.get/post/put/patch/delete/upload/bytes`; errors are `ApiError` (`.message` is
  already a sentence for people).
- `core/poll.dart`: `poll(path, done: …)` for long jobs (refresh runs, crawls, audits, AI runs, batches).
- `core/files.dart`: `pickFiles()`, `downloadFile()`, `openLink()`, `shareText()`.
- `core/format.dart`: `Fmt.n`, `Fmt.pct`, `Fmt.pos`, `Fmt.compact`, `Fmt.day`, `Fmt.dayShort`, `Fmt.range`, `Fmt.ago`; `Day`.
- `core/text.dart`: `asMap`/`asList`/`asNum`/`asStr`, `dec1`, `shortUrl`, `wordsOf`, `readable`, `engineName`, `textItems`.
- `widgets/common.dart`: `Panel`, `PanelHead`, `PageTitle`, `Change`, `Who`, `ChipRow`/`ChipItem`, `Loading`, `Empty`,
  `Failed`, `toast`, `TapTip`, `SubHead` (section heading: `count`, `trailing`, `padding`, `compact`), `NumGrid` (cards two by two).
- `widgets/lists.dart`: `SearchField`, `SortButton`/`SortOption`/`SortState`, `GrowingList`, `SelectionBar`, `RowTile`,
  `BigNumber`, `Facts`.
- `widgets/sheets.dart`: `openSheet`, `confirmSpend` (always before paid credits), `confirmAction`, `askText`, `pickOne`,
  `DetailPage`, `FactRow`.
- `widgets/charts.dart`: `LineArea` (this period vs before), `MiniArea`, `Spark`, `BarRows`, `PairedBars`, `Donut`, `Columns`.
- `widgets/logos.dart`: `BrandLogo('google')`, `DomainLogo(host, them: true)`, `Flag('fr')`.
- `features/common/task_sheet.dart`: `showNewTask(context, ref, title:, siteId:, about: TaskAbout(...))`: the Task
  button everywhere. `features/common/note_sheet.dart`: `showAddNote(context, ref, NoteAbout(scope, …))`.
- `shell/screen.dart`: `MainScreen` (top bar + title + content + pull-to-refresh) for one-tab areas; areas with tabs
  are drawn by `shell/area_screen.dart` and each tab is a plain scrollable widget (no top bar of its own).

## Where your code goes
- Only in `lib/features/<area>/` and `tool/fr/<area>.json`. Register tabs and pages in `lib/features/<area>/<area>_area.dart`:
  `<area>Tabs['<tab id>'] = () => const MyScreen();` (tab ids are in `lib/shell/areas.dart`) and
  `<area>Routes.add(GoRoute(path: '/<area>/…', builder: …))` for full pages (detail pages, sub-pages).
- Don't edit shared files (`core/`, `widgets/`, `shell/`, `theme/`, other areas). If the toolkit lacks something,
  write it inside your folder, and say so in your report so it can be moved to the toolkit.

## Checking your work
- `flutter analyze` must show no errors or warnings in your files.
- Run a test server with made-up sites (never real data):
  `DB_NAME_TEST=<your db> DB_POOL_SIZE=2 .venv/bin/python tests/ui/app_server.py --port <your port> --login`
  (sign in as admin@example.com / demo-password-1; 5 wrong tries lock the address for 15 minutes; restarting the
  server resets everything).
- Build the web version into your own folder (not `design/mockups/app`):
  `cd mobile && flutter build web --release --base-href /app/ --no-web-resources-cdn -o ../design/mockups/app`
  then open `http://127.0.0.1:<port>/app/` in Playwright at 390×844, light and dark (`colorScheme`), sign in, and
  drive every screen and action you built. Turn on Flutter's accessibility tree first
  (`document.querySelector('flt-semantics-placeholder').click()`), then click by `aria-label` / text. Type slowly
  (`{ delay: 40 }`). Look at every screenshot and fix what's wrong, then look again.
