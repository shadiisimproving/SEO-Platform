# Before hand-over: what the area builders reported (step J)

## App
- [ ] Wire links once every area is in: Pages' tasks → '/work/task/<id>', Pages' keywords → '/keywords/keyword/<id>'.
- [ ] `DetailPage`: a back arrow when a detail page is opened straight from a link (no history).
- [ ] Web build without the CDN has no fallback fonts: flags (emoji), Arabic and Japanese text draw as boxes. Bundle Noto Sans Arabic (the web has it) + a flag solution, or allow Google's font CDN.
- [ ] Move the repeated helpers into the toolkit (several areas wrote `Seg`, `SubHead`, `NoteLine`, number cards, country names, `asMap`…).
- [ ] Turn on the `avoid_dynamic_calls` lint app-wide and fix what it finds.
- [ ] `SelectionBar` inside a tab sits above the bottom bar (Keywords): check that it looks right everywhere.
- [ ] Re-run tool/export_fr.cjs so every area's new French (tool/fr/*.json) is in assets/i18n/fr.json.
- [ ] Shrink the APK (split per ABI) and the web build (build_web.sh).
- [ ] Android push: Firebase (waits on the owner's project files).

- [ ] Competitors: view-only header keeps an empty gap where Refresh was; French number-card under-lines cut short.
- [x] Deep links (notification taps, shared links) were lost at start-up: the router now keeps where the person was going.
- [x] Columns chart: whole-number steps on small counts.

- [ ] `ApiError` drops the response body (notes clash re-fetches); `GrowingList` resets scroll on a new list object.
- [ ] Toolkit `Semantics(excludeSemantics)` swallows a child's tap for screen readers (Work found it): check Change/RoundButton/Pill.
- [ ] Duplicate French "Open" (verb vs "Ouvertes"): Tasks card hard-codes it; fix the dictionary.

### From the full-app check (2026-12-01, report in scratchpad/fullcheck)
- [x] New member stuck on "Choose your password" after reopening (no CSRF token) — fixed.
- [x] Bottom bar showed areas a limited member can't open; "That didn't load" instead of "no access" — fixed.
- [x] Period sheet stayed open; date-range days unreadable; chart steps 0.36/32.8; push screen dead end — fixed.
- [ ] Bought links: "Real cost 740 €" adds EUR and AED together; "Bought links 6" vs Total 5.
- [ ] Today "On page 1" 0 of 10 while Keywords Top 10 = 8; site-two "No keywords tracked"; empty Keyword positions chart.
- [ ] Keywords Up/Down chips 0/0 while rows show ↑1/↓1; By bucket says "No positions yet".
- [ ] Keyword detail: impressions 560 but chart "No Search Console impressions"; page "Searches that bring it 0" (accents? re-check after server fix 3).
- [ ] Traffic → Leads: "4,746 visits had no key event" mixes site and all-sites; "No page had a key event" with 14.
- [ ] Team → Add a person: Add enabled with empty username; error hidden behind the sticky bar; French "Done" = "Réalisés".
- [ ] English left in French: Notifications on this phone, Google update names, "You", "Boost URL", "Site:", AI Overview vs aperçu IA, "Vous cité", "sur 6 relevé".
- [ ] French labels cut off on Today cards and the competitor page; Overview update pills overflow at 390 px; site picker squeezed by a long custom period.
- [ ] Site map's website choice silently changes the whole app's site.
- [ ] Task from "Do these first" still shows "+ Task" after; Board stays on an empty column after a move.
- [ ] Numbers that disagree between screens (Pages clicks 469 vs Search 2,548; Content pages 4 vs 10; 13 vs 14 tracked; uptime 100% with 1 outage; Warning vs Urgent; Link gaps 8 vs 7; site key events ↓14 as a count).
- [ ] Layout: last Today card flush on the bottom bar; Add buttons 6 px from the edge; clipped TikTok chip; health score line 70% wide.
- [ ] 404 /api/logos for sites without a logo (should be a quiet miss); wording: "One dot per check", Social placeholder about the owner's business, "Browser on this Mac" in the phone app.

## Server (seo/)
- [ ] **PUT backlinks/budget can wipe the overall budget** (no `total` → null; empty monthly amount deletes the row). The web's form triggers it. Fix first.
- [ ] GET backlinks/<id> returns fewer fields than the list (index, anchor type, traffic) so the web loses them after Check now.
- [ ] backlinks/bought billed 0 € when nothing has a price (blank should not be 0); CSV prospect save accepts a domain already in Done.
- [ ] Today: the leads-drop detail sends English dates ('1 Nov') instead of ISO (seo/metrics/today.py _leads_drops).
- [ ] Today rival_changes rows and keyword detail competitors lack competitor_id (the app looks it up by host).
- [ ] rankings/positions doesn't strip accents (rank-trends does): "moulin a cafe" vs "moulin à café".
- [ ] site-map/page refuses an address differing only by its trailing slash.
- [ ] Every new health test raises the same certificate alert again, right after Mark as seen.
- [ ] metrics/page: chart days start mid-period (rows_from) without saying so.
- [ ] Site map card: "1 folders" plural on the web.
- [ ] search/detail for a query returns split: [] and countries: null in test data: check with real data.
- [ ] Login csrf from auth/login refused until /api/boot's (Keywords builder, scripts only): check.
- [ ] POST competitors/many splits a line with spaces into several addresses (the web too).
- [ ] POST page-pairs for an existing pair answers 201 and flips it to "Your choice" instead of saying it already exists.
- [ ] Accepting a competitor suggestion answers no display name; connections/serpapi vs /SerpApi case differs.
- [ ] Notes clash check compares expected_updated_at to the second (tasks use ms): two saves in one second slip through.
