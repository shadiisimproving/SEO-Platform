/* Today on real data. Only used when served by the app: as a plain file, the sample Today stays. */
(() => {
  "use strict";
  if (!window.BOOT) return;
  let UI, t, esc;
  // at: when the last answer landed (not when it was asked), so a slow server isn't asked again the moment it answers (F5).
  // busy: one load at a time. failed: the query that failed, so it isn't asked again until Try again or something changes.
  const T = { key: null, data: null, error: "", summary: {}, at: 0, busy: false, failed: null };
  const KINDS = { new_page: "New page", page_gone: "Page removed", title: "Title changed", search_title: "Search title changed", meta: "Meta description changed", h1: "Main heading changed", headings: "Headings changed", content: "Content changed", canonical: "Canonical changed", schema: "Structured data changed", links: "Links changed", redirect: "Moved to another address", status: "Status changed", robots: "Indexing changed" };

  const words = (title) => {
    if (UI.state.lang !== "fr") return title;
    let m;
    if ((m = title.match(/^Clarity data lost in (\d+) h$/))) return `Données Clarity perdues dans ${m[1]} h`;
    if ((m = title.match(/^(.+): the security certificate expires on (.+)$/))) return `${m[1]} : le certificat de sécurité expire le ${m[2]}`;
    if ((m = title.match(/^(.+): the security certificate has expired$/))) return `${m[1]} : le certificat de sécurité a expiré`;
    if ((m = title.match(/^(.+): the domain name expires on (.+)$/))) return `${m[1]} : le nom de domaine expire le ${m[2]}`;
    if ((m = title.match(/^(.+): the domain name has expired$/))) return `${m[1]} : le nom de domaine a expiré`;
    if ((m = title.match(/^(.+) is down$/))) return `${m[1]} est hors ligne`;
    if ((m = title.match(/^(.+) was down for (\d+) min and is back up$/))) return `${m[1]} a été hors ligne ${m[2]} min et fonctionne à nouveau`;
    if ((m = title.match(/^(.+): health fell from (\d+) to (\d+)$/))) return `${m[1]} : la santé est passée de ${m[2]} à ${m[3]}`;
    if ((m = title.match(/^(.+) stopped working on (\d+) sites$/))) return `${m[1]} ne fonctionne plus sur ${m[2]} sites`;
    if ((m = title.match(/^(.+) stopped working$/))) return `${m[1]} ne fonctionne plus`;
    // A big drop, as alerts store it: the wording since 2026-11-11, and the old one rows saved before still carry.
    if ((m = title.match(/^(.+): −(\d+)% Google clicks$/) || title.match(/^(.+) lost (\d+)% of its Google clicks$/))) return `${m[1]} : −${m[2]} % de clics Google`;
    if ((m = title.match(/^(?:Week on week|Last 7 days against the 7 before): (.+)$/))) return `Semaine sur semaine : ${m[1]}`;
    if ((m = title.match(/^(?:~(\d+) clicks\/month|About (\d+) clicks a month) at stake(?:\. See Search → Insights\.)?$/))) return `~${m[1] || m[2]} clics/mois en jeu`;
    if ((m = title.match(/^A background job stopped: (.+)$/))) return `Une tâche de fond s'est arrêtée : ${m[1]}`;
    return t(title);
  };
  const ago = (minutes) => {
    if (minutes === null || minutes === undefined) return "";
    if (minutes < 1) return t("just now");
    const word = minutes < 60 ? `${minutes} min` : minutes < 2880 ? `${Math.round(minutes / 60)} h` : `${Math.round(minutes / 1440)} ${t("d")}`;
    return UI.state.lang === "fr" ? `il y a ${word}` : `${word} ago`;
  };
  const when = (iso) => { if (!iso) return ""; const m = Math.round((Date.now() - new Date(iso)) / 60000); return ago(Math.max(m, 0)); };

  /* The site and the app's one date range, as Today asks for them. Search Console's end is worked out on the server
     (seo.metrics.search.resolve), the very rule Overview uses, so Google clicks here are Overview's for the same range. */
  const askFor = () => {
    const site = UI.siteIdPicked(), parts = [];
    if (site) parts.push(`site_id=${site}`);
    if (UI.range?.search) parts.push(UI.range.search());
    return parts.length ? `?${parts.join("&")}` : "";
  };
  /* ---- the simpler screens (UI.simple() and SCREEN_DATA on): one call, kept 5 minutes ---------------------------------------
     /api/today?…&include=backlinks carries the backlinks numbers (and the setup line's facts, once mockup.js takes them
     through UI.setupFacts), so Today asks once instead of five times. SCREEN_DATA keeps the answer: coming back within
     5 minutes asks nothing (no more 10-second re-ask), an older answer shows at once and is replaced quietly, and a mark
     as seen, a source or a site changed makes it old. Off, everything below runs as before. */
  const quick = () => Boolean(window.SCREEN_DATA?.on?.());
  const pathFor = (query = askFor()) => `today${query}${query ? "&" : "?"}include=${UI.setupFacts ? "setup," : ""}backlinks`;
  let held = null, applied = null; // the SCREEN_DATA entry Today last drew from, and the answer last taken in
  // The period the answer really used: the picker's last day and the head's dates. Also told by the warm-up (SCREEN_DATA.learn),
  // so a first visit after it draws once instead of drawing again when it learns them.
  function learnRange(data) {
    if (data?.results?.window?.to) UI.range?.end?.("today", data.results.window.to, "Search Console");
    if (data?.results?.window) UI.range?.served?.("today", data.results.window); // the head prints the period really compared
  }
  function takeIn(data, query) {
    if (applied === data) return;
    applied = data;
    T.key = query; T.data = data; T.summary = data.backlinks || {}; T.error = ""; T.failed = null; T.at = Date.now();
    window.ATTENTION = data.todo.map((a) => ({ id: a.id, sev: a.severity, title: say(a, "title"), detail: a.detail, host: a.host, act: "Open", key: a.kind }));
    if (Array.isArray(data.setup)) UI.setupFacts?.(data.setup);
    learnRange(data);
    T.badgeLate = true; // taken in while the page draws, after the side menu: after() draws it again with the new count
  }
  // What Today shows now: the held answer for the site and period picked, asked for when there's none (one ask at a time).
  function quickEntry() {
    const query = askFor();
    held = window.SCREEN_DATA.entry(pathFor(query), { route: "today" });
    if (held.data !== undefined) takeIn(held.data, query);
    return held;
  }
  // After a change on Today itself (Mark as seen, Undo): the new answer now, not on the next visit.
  async function reload() {
    if (!quick()) return load();
    const query = askFor();
    try { takeIn(await window.SCREEN_DATA.get(pathFor(query), { fresh: true }), query); } catch (err) { UI.toast(err.message, { kind: "crit" }); }
    if (UI.state.route === "today" && !UI.$("#panel")) UI.render();
  }

  async function load() {
    if (quick()) { quickEntry(); return; }
    if (T.busy) return;
    const query = askFor();
    T.key = query; T.busy = true;
    const site = UI.siteIdPicked();
    try {
      const [data, summary] = await Promise.all([
        window.COMP.api("GET", `today${query}`),
        window.COMP.api("GET", `backlinks/summary${site ? `?site_id=${site}` : ""}`).catch(() => null),
      ]);
      if (T.key === query) { // not when another site or range was picked, or a source changed, while this was on its way
        T.data = data; T.summary = summary || {}; T.error = ""; T.failed = null;
        window.ATTENTION = data.todo.map((a) => ({ id: a.id, sev: a.severity, title: say(a, "title"), detail: a.detail, host: a.host, act: "Open", key: a.kind }));
        if (data.results?.window?.to) UI.range?.end?.("today", data.results.window.to, "Search Console");
      }
    } catch (err) {
      if (T.key === query) { T.error = err.message; T.failed = query; }
    } finally {
      T.busy = false;
      T.at = Date.now();
    }
    if (T.key !== query || query !== askFor()) { if (UI.state.route === "today") load(); return; } // ask again for what's wanted now
    if (UI.state.route === "today" && !UI.$("#panel")) UI.render();
  }

  /* A sentence the server sends as an English key and its values: put into the reader's language, then filled in. */
  const DEVICE_WORDS = { MOBILE: "Mobile", DESKTOP: "Desktop", TABLET: "Tablet" };
  function say(a, part) {
    const pair = a.words?.[part];
    if (!pair) return part === "title" ? words(a.title) : a.detail ? words(a.detail) : "";
    const [key, values] = pair;
    return Object.entries(values || {}).reduce((out, [k, v]) => out.split(`{${k}}`).join(shownValue(a, k, v)), t(key));
  }
  function shownValue(a, k, v) {
    let shown = typeof v === "number" ? UI.num(v) : String(v ?? "");
    if (k === "segment" && a.words.segment_dim === "device") shown = t(DEVICE_WORDS[String(v).toUpperCase()] || shown);
    if (["a", "b", "was", "now"].includes(k) && typeof v === "number" && !Number.isInteger(v) && UI.dec) shown = UI.dec(v); // avg pos 4,2 in French
    if (k === "day" && /^\d{4}-\d{2}-\d{2}$/.test(shown)) shown = new Intl.DateTimeFormat(UI.locale(), { day: "numeric", month: "long" }).format(new Date(`${shown}T00:00:00`));
    // A period's two ends ("{from} – {to}"), sent as ISO days: the short date in the reader's language ("1 Nov", "1 nov.").
    if ((k === "from" || k === "to") && /^\d{4}-\d{2}-\d{2}$/.test(shown)) shown = new Intl.DateTimeFormat(UI.locale(), { day: "numeric", month: "short" }).format(new Date(`${shown}T00:00:00`));
    // A month named by one of its days ("{best_from_month}" of the long view): "Jul 2025", "juil. 2025".
    if (k.endsWith("_month") && /^\d{4}-\d{2}-\d{2}$/.test(shown)) shown = new Intl.DateTimeFormat(UI.locale(), { month: "short", year: "numeric" }).format(new Date(`${shown}T00:00:00`));
    return shown;
  }
  /* The same title as HTML, the searched words in it a link to that keyword (keyword-links.js). The sentence and every
     value are escaped here; only the link is markup. */
  const KEYWORD_SLOTS = new Set(["query", "keyword"]);
  function sayHtml(a, part) {
    const pair = a.words?.[part];
    if (!pair || !window.KeywordLink) return esc(say(a, part));
    const [key, values] = pair;
    const slots = Object.entries(values || {}), marks = []; // each value is marked in the sentence first, so a value holding "{x}" can't be filled again
    const out = esc(slots.reduce((text, [k], i) => text.split(`{${k}}`).join(`\u0000${i}\u0000`), t(key)));
    slots.forEach(([k, v], i) => {
      const shown = shownValue(a, k, v);
      marks[i] = KEYWORD_SLOTS.has(k) && shown.trim() ? window.KeywordLink.html(shown, { id: a.keyword_id || null, host: a.host || null }) : esc(shown);
    });
    return out.replace(/\u0000(\d+)\u0000/g, (_, i) => marks[Number(i)]);
  }
  const MAIN_WORD = {
    leads_drop: "See leads", source_failing: "Fix", backlink_lost: "Review", backlink_changed: "Review", page_drop: "See page", search_finding: "See why", ai_overview: "See it",
    // Expert test 2026-12-05: setup, the long view and site problems that now compete in Do these first.
    pick_leads: "Pick lead events", long_drop: "See 16 months", not_indexed: "See pages", broken_links: "See links", sitemap_missing: "See pages",
    slow_pages: "See speed", dead_clicks: "See pages", stale_ranks: "Check positions",
  };
  const mainButton = (a) => {
    if (a.kind === "page_drop" && a.open?.page) return `<button class="btn btn-small" data-today-page="${esc(a.open.page)}" data-today-host="${esc(a.host || "")}" data-today-range="${esc(a.open.range || "")}">${t("See page")}</button>`;
    // The long drop opens Search over the 16 months Google keeps, where the fall shows.
    if (a.kind === "long_drop") return `<button class="btn btn-small" data-today-long="${esc(a.host || "")}" data-today-range="${esc(a.open?.range || "16m")}">${t(MAIN_WORD.long_drop)}</button>`;
    // Lead events are picked in Settings → Sites (settings-live.js opens that tab from data-settings-tab).
    if (a.kind === "pick_leads") return window.ACCESS?.limited ? "" : `<a class="btn btn-small" href="#settings" data-settings-tab="sites">${t(MAIN_WORD.pick_leads)}</a>`;
    const link = a.host && a.link && !a.link.includes("?") ? `${a.link}?site=${encodeURIComponent(a.host)}` : a.link;
    return `<a class="btn btn-small" href="${esc(link || "#today")}">${t(MAIN_WORD[a.kind] || "Open")}</a>`;
  };
  const todoItem = (a) => {
    const title = say(a, "title"), detail = say(a, "detail");
    return {
      id: a.id, severity: a.severity, kind: a.kind, reason: a.reason, title, titleHtml: sayHtml(a, "title"), detail, host: a.host, hosts: a.hosts || null,
      // One short line of likely cause on a drop, and what the same search did this week (seo/metrics/today.py).
      cause: a.words?.cause ? say(a, "cause") : "", week: a.words?.week ? say(a, "week") : "",
      period: a.words?.period ? say(a, "period") : "", // the days a finding speaks of ("Last 28 days"), said on the row (M9)
      rival: a.rival || null, rivalWords: a.words?.rival || null, // the rival change behind a drop: its line is drawn with its link
      seenAttr: a.alert_ids ? `data-lv-seen="${esc(a.alert_ids.join(","))}"` : a.seen_key ? `data-lv-drop="${esc(a.seen_key)}"` : "",
      mainHtml: mainButton(a),
      find: a.kind === "search_finding" ? { title, host: a.host || null, priority: "medium", pages: a.page ? [a.page] : [], keywords: a.query ? [a.query] : [], source: { type: "search", key: a.seen_key, label: title, host: a.host || undefined, facts: detail ? [detail] : [], link: a.link } } : { title, host: a.host || null, priority: a.severity === "crit" ? "high" : "medium", ...(a.page ? { pages: [a.page] } : {}), ...(a.query ? { keywords: [a.query] } : {}), source: { type: "alert", label: title, host: a.host || undefined, facts: detail ? [detail] : [], link: a.link, key: a.seen_key ? `drop|${a.seen_key}` : `alert|${a.kind}|${a.host || ""}|${a.title}` } },
    };
  };
  const pathOf = (url) => { try { return new URL(url).pathname || "/"; } catch { return url; } };
  const siteToPick = (host) => window.SITES.find((s) => s.host === host)?.id;

  const view = (d, setupHtml = "") => window.TodayView.page({ ...vmOf(d), setupHtml });
  /* The sites shown that have neither Search Console nor Google Analytics, so "Connect Google" can say which site it's for. */
  function withoutGoogle(d) {
    const picked = UI.siteHostPicked?.() || null;
    const hosts = picked ? [picked] : (d.sites || []).map((s) => s.host);
    return hosts.filter((host) => !d.sources.some((s) => s.host === host && (s.source === "gsc" || s.source === "ga4")));
  }
  function vmOf(d) {
    const stale = d.lanes.filter((l) => l.stale);
    return {
      results: d.results, googleStopped: d.google_stopped, todo: d.todo.map(todoItem), goingDown: d.going_down, goingUp: d.going_up, pagesDown: d.pages_down, pagesUp: d.pages_up, otherEdits: d.other_edits,
      movesWindow: d.moves_window || null, todoDrops: d.todo_drops || 0,
      // Other sites' Urgent rows while one site is open, and what was ever checked (seo/metrics/today.py).
      otherUrgent: (d.other_urgent || []).map(todoItem), checked: d.checked || null,
      // Google clicks far below their best 90 days (seo/metrics/long_view.py), pinned above the list (expert test C4).
      longView: (d.results?.long_view || []).map((v) => ({ host: v.host, title: say(v, "title"), detail: say(v, "detail") })),
      rivals: d.rival_changes.map((c) => ({ ...c, label: t(KINDS[c.kind] || c.kind), path: pathOf(c.url), my_path: pathOf(c.my_url), when: when(c.when) })),
      followUp: T.summary.follow_up, renewals: T.summary.renewals_30d,
      sources: { ok: d.sources.filter((s) => s.ok).length, waiting: d.sources.filter((s) => s.waiting).length, total: d.sources.length, hosts: withoutGoogle(d), connectAttr: `data-today-connect="${esc(withoutGoogle(d)[0] || "")}"`, note: stale.length ? `${t("Background work")}: ${t("Last ran")} ${ago(stale[0].minutes) || t("never")}` : "" },
      sites: d.sites.map((s) => ({ ...s, pick: siteToPick(s.host) })),
      range: UI.range?.get ? UI.range.get({ end: d.results?.window?.to, hours: false }) : null,
    };
  }

  // The simpler head: the day in words, then the dates, the comparison and one sources chip; caveats behind the (i).
  function quickHead(d) {
    const line = esc(new Intl.DateTimeFormat(UI.locale(), { weekday: "long", day: "numeric", month: "long" }).format(new Date()));
    const parts = d ? window.TodayView.headParts(vmOf(d)) : { source: null, info: [] };
    return UI.head({ title: t("Today"), period: true, line, source: parts.source, info: parts.info });
  }
  function quickPage() {
    const setup = UI.setupCard();
    if (!window.SITES.length) return `${quickHead(null)}<div class="content page-enter">${setup}</div>`;
    const e = quickEntry();
    if (e.data === undefined && e.error) {
      const head = quickHead(null);
      return `${head}<div class="content page-enter">${setup}${UI.failCard(e.error, { retry: "data-today-retry" })}</div>`;
    }
    if (e.data === undefined) return `${quickHead(null)}<div class="content page-enter">${setup}${UI.skeleton("page", { tiles: 3, chart: true })}</div>`;
    return `${quickHead(e.data)}<div class="content page-enter">${window.TodayView.page({ ...vmOf(e.data), sourcesInHead: true, setupHtml: setup })}</div>`;
  }

  function page() {
    if (quick() && UI.head) return quickPage();
    const query = askFor();
    const head = UI.topbar(t("Today"), esc(new Intl.DateTimeFormat(UI.locale(), { weekday: "long", day: "numeric", month: "long" }).format(new Date())), "", true);
    const setup = UI.setupCard();
    if (!window.SITES.length) return `${head}<div class="content page-enter">${setup}</div>`; // nothing to ask yet: the sites come first
    // Coming back to Today shows what's true now; a failed load waits for Try again or a new choice.
    if (!T.busy && (T.key !== query ? T.failed !== query : !T.error && Date.now() - T.at > 10000)) load();
    if (T.error && (!T.data || T.key !== query)) {
      const failed = UI.failCard ? UI.failCard(T.error, { retry: "data-today-retry" }) : `<section class="card"><div class="empty"><h3>${t("That didn't load")}</h3><p>${esc(T.error)}</p><div style="margin-top:12px"><button class="btn" data-today-retry>${t("Try again")}</button></div></div></section>`;
      return `${head}<div class="content page-enter">${setup}${failed}</div>`;
    }
    if (!T.data) return `${head}<div class="content page-enter">${setup}${UI.skeleton ? UI.skeleton("page", { tiles: 3, chart: true }) : `<section class="card" aria-busy="true"><div class="empty"><p>${t("Loading…")}</p></div></section>`}</div>`;
    return `${head}<div class="content page-enter">${view(T.data, setup)}</div>`; // the setup line sits under the answer, not above it
  }

  /* The side menu's Today badge on another screen: the to-do list only, asked for the site picked (or every site), once per
     page load and again when another site is picked. The list for every site keeps only the biggest findings of all the
     sites, so filtering it down to one site counted short (6 on other screens against 9 on Today, test walk 2026-11-23).
     Today's own load replaces it with its full list. */
  const B = { asked: false, for: null };
  async function badge() {
    if (!window.SITES.length) return; // only when there's a site to ask about
    const siteId = UI.siteIdPicked?.() || null, key = String(siteId || "all");
    if (B.for === key) return;
    B.asked = true; B.for = key;
    try {
      const { todo } = await window.COMP.api("GET", `today/attention${siteId ? `?site_id=${siteId}` : ""}`);
      if (UI.state.route === "today" || B.for !== key) return; // Today's own list is fuller; or another site was picked meanwhile
      window.ATTENTION = todo.map((a) => ({ id: a.id, sev: a.severity, title: say(a, "title"), detail: a.detail, host: a.host, act: "Open", key: a.kind }));
      const host = UI.siteHostPicked?.() || null, item = UI.$('.nav-item[data-go="today"]');
      const urgent = window.ATTENTION.filter((a) => !UI.state.seen?.has(a.id) && (a.sev === "crit" || a.sev === "warn") && (!host || !a.host || a.host === host)).length;
      if (!item || UI.state.firstRun) return;
      item.querySelector(".count")?.remove();
      if (urgent) item.append(UI.fragment(`<span class="count" aria-label="${urgent} ${esc(t("Needs attention"))}">${urgent}</span>`));
    } catch { /* the badge stays as it was; Today itself says what failed */ }
  }

  /* "See page": that page in Search → Overview → Pages, over the days the row speaks of. Overview owns its own state:
     OV.openPage when it has one, otherwise the same steps OV.openQuery takes for a search. */
  function openPage(page, host, range) {
    window.TodayView.lendPeriod(range, "overview"); // the row's own days, for this view only: never saved as the app's period
    if (window.OV?.openPage) { window.OV.openPage({ host, page }); return; }
    const OV = window.OV;
    if (!OV) { UI.go("overview"); return; }
    if (host) UI.pickSite(host);
    Object.assign(OV, { tab: "page", show: "all", page: 0, sort: null, moreFilters: false, toTable: true });
    OV.selected?.clear?.();
    OV.filters = OV.filters || {};
    OV.filters.page = { q: page, q_mode: "exact", min_clicks: "", min_impressions: "", pos_from: "", pos_to: "" };
    UI.go("overview");
  }
  /* A keyword in Going up / Going down opens like every keyword link (keyword-links.js): its Keywords panel when tracked,
     Overview → Queries filtered to it when not. The app's period stays as it is: only the period buttons change it. */
  function openKeyword(query, host, keywordId) {
    if (window.KeywordLink) { window.KeywordLink.open({ id: keywordId || null, keyword: query, host: host || null }); return; }
    if (window.OV?.openQuery) { window.OV.openQuery({ host, query }); return; }
    UI.go(keywordId ? "keywords" : "overview");
  }

  window.SCREENS = window.SCREENS || {};
  window.SCREENS.today = {
    init(helpers) {
      UI = helpers; ({ t, esc } = helpers);
      document.addEventListener("click", async (e) => {
        const el = e.target.closest?.("[data-lv-seen], [data-lv-drop]");
        if (!el) return;
        const { lvSeen, lvDrop } = el.dataset;
        // A source failing on several sites is one row, so its mark covers them all.
        const send = (seen) => (lvDrop ? window.COMP.api("POST", "today/seen", { key: lvDrop, seen }) : Promise.all(lvSeen.split(",").map((id) => window.COMP.api("POST", `alerts/${id}/seen`, { seen }))));
        el.disabled = true;
        try {
          await send(true);
          await reload();
          UI.toast(t("Marked as seen"), { undo: async () => { await send(false); await reload(); UI.toast(t("Restored"), { kind: "info" }); } });
        } catch (err) { el.disabled = false; UI.toast(err.message, { kind: "crit" }); }
      });
      document.addEventListener("click", (e) => {
        const connect = e.target.closest?.("[data-today-connect]");
        if (connect) { UI.state.connHost = connect.dataset.todayConnect || null; UI.openConnection("google"); return; } // the site it names is the one picked in the panel
        if (e.target.closest?.("[data-today-retry]")) {
          if (quick()) { window.SCREEN_DATA.forget(pathFor()); held = null; UI.render(); return; } // forgotten, so the draw asks again
          T.error = ""; T.failed = null; T.key = null; load(); UI.render(); return;
        }
        const long = e.target.closest?.("[data-today-long]");
        if (long) {
          window.TodayView.lendPeriod(long.dataset.todayRange, "overview"); // 16 months for this view, not saved
          if (long.dataset.todayLong) UI.pickSite?.(long.dataset.todayLong);
          UI.go("overview"); return;
        }
        const el = e.target.closest?.("[data-today-page]");
        if (el) openPage(el.dataset.todayPage, el.dataset.todayHost, el.dataset.todayRange);
        const kw = e.target.closest?.("[data-today-keyword]");
        if (kw && (e.metaKey || e.ctrlKey || e.shiftKey || e.button !== 0)) return; // a new tab follows the link
        if (kw) { e.preventDefault(); openKeyword(kw.dataset.todayKeyword, kw.dataset.todayHost, kw.dataset.todayKeywordId); }
      });
      window.addEventListener("seocc:site-added", () => { T.key = null; T.failed = null; });
      window.addEventListener("seocc:sources-changed", () => { T.key = null; T.failed = null; });
      // Health fires this each time it syncs its alerts, at start-up too: an answer already on its way is as fresh as that.
      window.addEventListener("seocc:alerts-changed", () => {
        // With the switch on: forget Today's answer, unless it is on its way (it is as fresh as that), so the next draw asks.
        if (quick()) { if (!held?.loading) window.SCREEN_DATA.forget("today"); return; }
        if (T.busy) return; T.key = null; T.failed = null;
      });
      // Today's first-view answer, for SCREEN_DATA's warm-up and the menu hover (read when they run: the site and period then).
      window.SCREEN_DATA?.screen?.("today", () => (window.SITES.length ? [pathFor()] : []));
      window.SCREEN_DATA?.learn?.("today", (path, data) => { if (path === pathFor()) learnRange(data); });
      UI.range?.on?.(() => { T.failed = null; });
      // Today loads its own data when it's drawn. Any other screen only needs the side menu's Today badge: one light call.
      setTimeout(() => { if (UI.state.route !== "today" && !T.data && !T.busy) badge(); }, 0);
      window.addEventListener("seocc:site-added", () => { if (UI.state.route !== "today") { B.for = null; badge(); } });
      // Another site picked on another screen: that site's own count (the side menu calls this on each draw).
      UI.todayBadge = () => { if (UI.state.route !== "today") badge(); };
    },
    page,
    // The side menu is drawn before the page, so a to-do list taken in during the draw redraws the menu for its badge.
    after() { if (!T.badgeLate) return; T.badgeLate = false; UI.renderSidebar?.(); },
  };
  const fr = {
    "just now": "à l'instant", "See page": "Voir la page", "See why": "Voir pourquoi", "See it": "Voir", "Try again": "Réessayer",
    "Clarity data lost in {n} h": "Données Clarity perdues dans {n} h", "Clarity data is being lost": "Des données Clarity sont en train d'être perdues",
    "Clarity keeps only 3 days of data.": "Clarity ne garde que 3 jours de données.",
    "{path}: −{percent}% Google clicks": "{path} : −{percent} % de clics Google", "Week on week: {was} → {now}": "Semaine sur semaine : {was} → {now}",
    "~{n} clicks/month at stake": "~{n} clics/mois en jeu", "{from} – {to} vs the 28 days before": "{from} – {to} vs les 28 jours précédents", "The test stopped on an error. Open Site health and press Refresh.": "Le test s'est arrêté sur une erreur. Ouvrez Santé du site et appuyez sur Actualiser.", "See leads": "Voir les leads",
    "Leads fell {percent}%: {was} → {now}": "Les leads ont baissé de {percent} % : {was} → {now}", "Key events fell {percent}%: {was} → {now}": "Les événements clés ont baissé de {percent} % : {was} → {now}", "Last 28 days vs the 28 before": "28 derniers jours vs les 28 précédents",
    "Likely cause: lost places, avg pos {a} → {b}": "Cause probable : places perdues, pos. moy. {a} → {b}",
    "Likely cause: fewer searches, {a} → {b} impressions": "Cause probable : moins de recherches, {a} → {b} impressions",
    "Likely cause: lower click rate at the same place": "Cause probable : taux de clic plus bas à la même place",
    "This week: avg pos {was} → {now}": "Cette semaine : pos. moy. {was} → {now}",
    "{path} dropped out of Google": "{path} est sortie de Google", "{path} is slowly losing clicks": "{path} perd lentement des clics",
    "“{query}” is almost on page 1": "« {query} » est presque en page 1", "“{query}” is close to the top 3": "« {query} » est proche du top 3",
    "“{query}” is clicked less than usual": "« {query} » est moins cliquée que d'habitude", "“{query}” is seen but never clicked": "« {query} » est vue mais jamais cliquée",
    "Two of your pages compete for “{query}”": "Deux de vos pages se disputent « {query} »", "Google clicks fell on {day}": "Les clics Google ont baissé le {day}",
    "“{query}” lost places on Google": "« {query} » a perdu des places sur Google", "{segment} carries most of the drop in clicks": "{segment} porte l'essentiel de la baisse des clics",
    "Google keeps moving “{query}” up and down": "Google fait monter et descendre « {query} » sans arrêt", "Non-brand clicks fell {percent}%, hidden by brand searches": "Les clics hors marque ont baissé de {percent} %, masqués par les recherches de marque",
    "“{query}” is slowly losing places": "« {query} » perd lentement des places", "{path} is close to page 1 on many searches": "{path} est proche de la page 1 sur beaucoup de recherches",
    "“{query}” has no page of its own": "« {query} » n'a pas de page à elle", "Searches with “{word}” have no strong page": "Les recherches avec « {word} » n'ont pas de page forte",
    "{path} brings leads and is losing clicks": "{path} apporte des leads et perd des clics", "{path} brings leads but ranks at {pos}": "{path} apporte des leads mais est en position {pos}", "Two of your pages split {n} searches": "Deux de vos pages se partagent {n} recherches", "Shown on Google, but it's broken": "Affichée sur Google, mais cassée", "Google shows {path}, but it's broken": "Google affiche {path}, mais elle est cassée",
    "“{keyword}”: Google's AI Overview no longer cites you": "« {keyword} » : l'aperçu IA de Google ne vous cite plus", "“{keyword}”: an AI Overview now shows, without you": "« {keyword} » : un aperçu IA s'affiche désormais, sans vous",
    "“{keyword}”: Google's AI Overview now cites you": "« {keyword} » : l'aperçu IA de Google vous cite désormais", "“{keyword}”: a new AI Overview cites you": "« {keyword} » : un nouvel aperçu IA vous cite",
    "“{keyword}”: the AI Overview has gone": "« {keyword} » : l'aperçu IA a disparu", "Last two AI Overview checks": "Deux derniers relevés de l'aperçu IA",
    "Mobile": "Mobile", "Desktop": "Ordinateur", "Tablet": "Tablette",
    // Expert test 2026-12-05 (seo/metrics/today.py, long_view.py): setup, Clarity grouped, long view, site problems, whole-sentence titles.
    "Pick lead events": "Choisir les événements de lead", "See 16 months": "Voir 16 mois", "See pages": "Voir les pages", "See links": "Voir les liens", "See speed": "Voir la vitesse", "Check positions": "Vérifier les positions",
    "Pick your lead events": "Choisissez vos événements de lead", "Pick your lead events on {n} sites": "Choisissez vos événements de lead sur {n} sites",
    "Key events fell {percent}% ({was} → {now}), but they count more than enquiries": "Les événements clés ont baissé de {percent} % ({was} → {now}), mais ils comptent plus que les demandes",
    "Today counts every key event, not only enquiries": "Aujourd'hui compte chaque événement clé, pas seulement les demandes",
    "“{event}” stopped being sent on {day}": "« {event} » n'est plus envoyé depuis le {day}", "“{event}” started being sent on {day}": "« {event} » est envoyé depuis le {day}",
    "“{event}” jumped on {day}": "« {event} » a bondi le {day}", "“{event}” fell away on {day}": "« {event} » a chuté le {day}",
    "Clarity data lost in {n} h on {count} sites": "Données Clarity perdues dans {n} h sur {count} sites", "Clarity data is being lost on {count} sites": "Des données Clarity sont en train d'être perdues sur {count} sites",
    "Clarity keeps only 3 days of data: {hosts}": "Clarity ne garde que 3 jours de données : {hosts}",
    "Google clicks are {pct}% below {best_from_month} – {best_to_month}": "Les clics Google sont {pct} % sous {best_from_month} – {best_to_month}",
    "Last 90 days: {now} clicks, {year} the same days a year before, {best} at best": "90 derniers jours : {now} clics, {year} les mêmes jours un an avant, {best} au mieux",
    "Last 90 days: {now} clicks, {best} at best": "90 derniers jours : {now} clics, {best} au mieux",
    "{n} of your pages aren't on Google": "{n} de vos pages ne sont pas sur Google", "{path} isn't on Google": "{path} n'est pas sur Google",
    "Search Console's inspection says so: {paths}": "L'inspection de la Search Console le dit : {paths}",
    "{n} broken links on your pages": "{n} liens cassés sur vos pages", "A broken link on your pages": "Un lien cassé sur vos pages", "On {paths}": "Sur {paths}",
    "{n} important pages aren't in your sitemap": "{n} pages importantes ne sont pas dans votre sitemap", "{path} isn't in your sitemap": "{path} n'est pas dans votre sitemap",
    "Google finds pages faster from the sitemap: {paths}": "Google trouve les pages plus vite par le sitemap : {paths}",
    "Google positions were last checked {n} days ago": "Les positions Google ont été vérifiées il y a {n} jours", "Keywords shows positions from {day}. Check them again.": "Mots-clés affiche les positions du {day}. Vérifiez-les à nouveau.",
    "Real visitors wait {s} s for your pages to show": "Les vrais visiteurs attendent {s} s que vos pages s'affichent", "Your pages answer a tap in {ms} ms, slow for real visitors": "Vos pages répondent à un appui en {ms} ms, lent pour les vrais visiteurs",
    "{source}, {from} – {to}: under 2.5 s and 200 ms is good": "{source}, {from} – {to} : moins de 2,5 s et 200 ms, c'est bien",
    "{n} dead clicks in {v} visits: visitors click on things that do nothing": "{n} clics morts en {v} visites : les visiteurs cliquent sur des éléments qui ne font rien",
    "Clarity, last 28 days. Most on {paths}": "Clarity, 28 derniers jours. Surtout sur {paths}", "Clarity, last 28 days. Watch a few recordings to see where.": "Clarity, 28 derniers jours. Regardez quelques enregistrements pour voir où.",
    "{path} gained {percent}% Google clicks": "{path} a gagné {percent} % de clics Google", "“{query}” gets fewer clicks at the same position": "« {query} » reçoit moins de clics à la même position",
    "{path} shows for {n} question searches": "{path} s'affiche sur {n} recherches en question", "“{query}” is worth tracking": "« {query} » mérite d'être suivie",
    "{path} gets clicks but no leads": "{path} reçoit des clics mais aucun lead", "{path} is reached at {n} addresses": "{path} est accessible à {n} adresses",
    "Search Console data has gaps": "Les données de la Search Console ont des trous", "Result of “{title}”": "Résultat de « {title} »",
    "“{query}” just dropped in your rank checks": "« {query} » vient de baisser dans vos relevés de position", "“{query}” just climbed in your rank checks": "« {query} » vient de monter dans vos relevés de position",
    "A rival passed you on “{query}”": "Un concurrent vous a dépassé sur « {query} »", "Rivals lead on “{query}”, and people search it": "Les concurrents mènent sur « {query} », et on la recherche",
    "“{query}” is almost on page 1, both sources agree": "« {query} » est presque en page 1, les deux sources sont d'accord", "“{query}” ranks but isn't clicked": "« {query} » est classée mais pas cliquée",
    "Google shows another page for “{query}”": "Google affiche une autre page pour « {query} »", "Nobody searches “{query}” in Search Console": "Personne ne recherche « {query} » dans la Search Console",
    "{path} gets fewer clicks at the same position": "{path} reçoit moins de clics à la même position", "{path} is clicked less than usual": "{path} est moins cliquée que d'habitude",
    "{path} is seen but never clicked": "{path} est vue mais jamais cliquée", "{path} is almost on page 1": "{path} est presque en page 1", "{path} is close to the top 3": "{path} est proche du top 3",
    "{path} lost places on Google": "{path} a perdu des places sur Google", "“{query}”: worth a look": "« {query} » : à regarder", "{path}: worth a look": "{path} : à regarder",
    "Last 28 days": "28 derniers jours",
    "Background work": "Tâches de fond", "Last ran": "Dernier passage", "never": "jamais", "Marked as seen": "Marqué comme vu",
    "New page": "Nouvelle page", "Page removed": "Page retirée", "Moved to another address": "Déplacée vers une autre adresse", "Title changed": "Titre modifié", "Search title changed": "Titre dans les résultats modifié", "Meta description changed": "Méta description modifiée", "Main heading changed": "Titre principal modifié", "Headings changed": "Titres modifiés", "Content changed": "Contenu modifié", "Canonical changed": "Canonique modifiée", "Structured data changed": "Données structurées modifiées", "Links changed": "Liens modifiés", "Redirect changed": "Redirection modifiée", "Status changed": "Statut modifié", "Indexing changed": "Indexation modifiée",
  };
  Object.keys(fr).forEach((word) => { if (window.FR[word] === undefined) window.FR[word] = fr[word]; });
})();
