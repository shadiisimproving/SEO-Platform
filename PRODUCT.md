# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

## Users
- **The owner** runs a Dubai company-formation business and its French- and English-language websites (creer-societe-dubai.fr, comptabilite-dubai.com, business-setup-dubai.com). Main job, confirmed 2026-11-24: **a daily check, then act**. Open the app each morning, see what changed and what is going wrong, then do or hand out the work.
- **Team members** sign in with limited access (chosen sites and sections, view or edit). They mostly work in their own areas: tasks, backlinks, social.
- An admin creates the accounts (email or username + password). There is no Google or Microsoft sign-in and no two-step login.

## Product Purpose
One place for SEO work that was scattered across Search Console, Google Analytics, Clarity, rank checkers, backlink sheets and an agency dashboard (Mickaz). It answers "how are my sites doing, who is beating me, and what do I do next", and it runs at $0.

## Positioning
It covers any site added inside the app. It checks rankings with free tools first (each ranking names the tool that checked it). It reads competitors' pages to catch edits. Its numbers match Search Console exactly. And every finding can become a task linked to the page, keyword, backlink or competitor it is about.

## Operating Context
- Used on a Mac (desktop first), sometimes on a phone. Light and dark mode. French and English.
- Data sources: Search Console, GA4, Clarity, Bing and Yandex webmaster tools, scraped rankings (Semscraper main, then Bright Data, SerpApi, HasData, Searlo, DuckDuckGo), Moz, Cloudflare Radar, Firecrawl, uploaded CSVs (Ubersuggest, link sellers).
- Live at seo.my-emails.pro on o2switch shared hosting. A rate limit there (Tiger Protect) punishes pages that make many requests.
- Several Claude sessions build the app at once and deploy from main.

## Capabilities and Constraints
- Areas built today: Today, Channels, Conversions, Content, Overview, Pages, Site map, Insights, Keywords, Competitors (with Find, Keyword check, Page vs page, Link gaps, AI Overview watch), AI search, Tasks, Notes, Social, Backlinks, Resources, Site health. Settings sits in the account menu. Google Ads is "Soon".
- Stack: Flask + MariaDB server, and plain JS screen files in `design/mockups/` (no framework). Every string goes through `t()` with a French version.
- Rankings from different tools, locations or depths are never compared. A blank is never shown as 0. A position past the checked depth shows as `>10`.
- Only Refresh spends paid search credits. Credits are shown before they're spent.

## Brand Commitments
- No link to the owner's company branding (no logo or fonts from it). The brand for AI checks is "Créer Société Dubaï", by Always Improving.
- A third-party brand's real logo sits beside its name.
- Purple means "them" (a competitor) and blue means "you". This marker is used across the app.
- Plain words, sentence case. "Click rate", not CTR.

## Evidence on Hand
- Live data for 3 own sites: 156 tracked keywords on site 1, about 23 competitors, Ubersuggest backlink exports.
- The Mickaz agency dashboard is the owner's reference for "easy": screenshots and text in `~/Documents/Claude & VS/mickaz-vs-seo-command-center-2026-11-20/`.
- Earlier critiques: 26/40 → 28/40 (reports/critique-2026-11-12/).

## Product Principles
1. **Answer first.** Each screen leads with its result, has about four columns by default, and keeps the rest behind one tab or button.
2. **Results before the app's own health.** How the sites are doing comes before setup or source warnings.
3. **Every finding is actionable.** It can become a task or a note in one click.
4. **Trust over cleverness.** Show where each number comes from and how fresh it is, never fake precision.
5. **No repetition.** One table rather than two that repeat rows; never a sentence that repeats the cards.

## Accessibility & Inclusion
WCAG 2.2 AA: text contrast at least 4.5:1, nothing below 12 px, keyboard reachable, reduced motion respected, right-to-left text from other sites shown correctly (`dir="auto"`).
