/* The new side menu (owner, 2026-11-24: "Yes, build it"). Twenty items become nine areas, and a screen that moved lives
   as a tab of its area: nothing is deleted. Plan: ~/.claude/plans/plan-seo-command-center-full-ui-ux-redesign-2026-11-24.md.

   Switch: on by default since 2026-11-26 (owner: "i like it deploy all places"). ?new=0 or the account menu's "Use the old design"
   turns it off in this browser (localStorage seocc-newmenu = "0"), ?new=1 back on. Off, the app is exactly as before.
   On, html[data-newmenu] is set, the side menu lists the areas, and a row of area tabs sits under the screen's head.

   A tab is a route (a screen of window.SCREENS or the shell's own) or a Competitors tab (comp): Keyword check and AI Overview
   watch moved to Keywords, Link gaps to Links. The Competitors screen hides those three from its own tab row (competitors.js).
   Addresses don't change, so old links, bookmarks, bell notifications and task links still open the same screen. */
(() => {
  const KEY = "seocc-newmenu";
  try {
    const q = new URLSearchParams(location.search).get("new");
    if (q === "1") localStorage.setItem(KEY, "1");
    if (q === "0") localStorage.setItem(KEY, "0");
  } catch (err) { /* private mode: the switch only lasts for this page */ }
  // Looks: ?brand=ocean (look-ocean.css, the pick) or navy|midnight|graphite|ink (brand-looks.css, compared earlier), ?brand=0 back to Clear.
  try {
    const b = new URLSearchParams(location.search).get("brand");
    if (["navy", "midnight", "graphite", "ink", "ocean"].includes(b)) localStorage.setItem("seocc-brand", b);
    if (b === "0") localStorage.setItem("seocc-brand", "0");
    // Ocean (look-ocean.css, picked 2026-11-26) comes with the new menu unless ?brand=0 asked for Clear.
    const kept = localStorage.getItem("seocc-brand");
    const menuOn = localStorage.getItem(KEY) !== "0";
    const look = kept && kept !== "0" ? kept : (menuOn && kept !== "0" ? "ocean" : null);
    if (look) document.documentElement.dataset.brand = look;
  } catch (err) { /* private mode */ }
  const on = () => { try { return new URLSearchParams(location.search).get("new") === "1" || localStorage.getItem(KEY) !== "0"; } catch { return true; } };
  if (on()) document.documentElement.dataset.newmenu = "1";

  /* label, route, and for a tab that is a part of another screen its id there (a Competitors tab, or an AI search tab).
     The owner's menu of 2026-12-24: 32 tabs became 19 screens. An area that is one screen has one tab, so no tab row.
     `inside` lists screens that still have their own address but live inside the area's first screen: Notes and Resources
     are views of Tasks (the switch drawn by decorate), Check any keyword opens from a button on Positions. */
  const AREAS = [
    { id: "today", label: "Today", icon: "layout-dashboard", tabs: [["Today", "today"]] },
    { group: "Results" },
    { id: "traffic", label: "Traffic", icon: "activity", tabs: [["Traffic and leads", "traffic-dash"]] },
    { id: "search", label: "Search", icon: "search", tabs: [["Dashboard", "search-dash"], ["Queries & pages", "overview"], ["Insights", "insights"]] },
    { id: "keywords", label: "Keywords", icon: "key-round", tabs: [["Positions", "keywords"]], inside: [["Check any keyword", "competitors", "check"]] },
    { id: "pages", label: "Pages", icon: "layers", tabs: [["Dashboard", "pages-dash"], ["Pages", "pages"], ["Content tracker", "content"], ["Site map", "map"], ["Site health", "health"]] },
    { group: "Market" },
    { id: "competitors", label: "Competitors", icon: "crosshair", tabs: [["Competitors", "competitors"]] },
    { id: "links", label: "Links", icon: "link-2", tabs: [["Dashboard", "links-dash"], ["Backlinks", "backlinks"], ["Link gaps", "competitors", "gaps"]] },
    // AI search: AI Overviews is the Competitors tab "ai"; the others are the AI search screen's own tabs (ai-search-view.js A.tab).
    // AI visits shows once Google Analytics is connected, Questions to win once a Clarity file is uploaded, Google AI report once uploaded.
    { id: "ai", label: "AI search", icon: "sparkles", tabs: [["What AI says", "ai", "brand"], ["AI Overviews", "competitors", "ai"], ["AI visits", "ai", "visits"], ["Questions to win", "ai", "questions"], ["Google AI report", "ai", "report"]] },
    { group: "Team" },
    { id: "work", label: "Work", icon: "square-check", tabs: [["Tasks", "tasks"], ["Social", "social"]], inside: [["Notes", "notes"], ["Resources", "resources"]] },
  ];
  /* Addresses of screens that became part of another one: with the new menu on, each opens the screen that holds it now,
     so old links, bookmarks, bell notifications and task links still open something sensible. */
  const LAND = { channels: "traffic-dash", conversions: "traffic-dash", "keywords-dash": "keywords", "competitors-dash": "competitors", "ai-dash": "ai" };
  const AI_PART = { assistants: "visits", types: "visits", pages: "visits", cited: "questions" }; // AI search tabs that became part of another
  const WORK_VIEWS = [["Tasks", "tasks"], ["Notes", "notes"], ["Resources", "resources"]];
  const MOVED = new Set(["check", "ai", "gaps"]); // Competitors tabs that now live in another area

  // The side menu is drawn before Competitors takes the picked site, so a moved tab with a site picked counts at once.
  const compTab = () => {
    try {
      if (MOVED.has(window.COMP?.tab) && window.UI?.siteHostPicked?.()) return COMP.tab;
      return window.COMP?.currentTab?.()?.id || window.COMP?.tab || null;
    } catch { return null; }
  };
  const tabOf = (route, comp) => {
    if (LAND[route]) route = LAND[route];
    for (const a of AREAS) {
      if (!a.tabs) continue;
      const i = a.tabs.findIndex(([, r, c]) => r === route && (c ? c === comp : !(route === "competitors" && MOVED.has(comp))));
      if (i >= 0) return { area: a, index: i };
    }
    // A screen inside the area's first one: that tab stays lit.
    for (const a of AREAS) if ((a.inside || []).some(([, r, c]) => r === route && (c || "") === ((r === "competitors" && comp) || ""))) return { area: a, index: 0, inside: true };
    return null;
  };
  const aiTab = () => { const id = window.AISearch?.tab && window.AISearch.tabIds?.has(window.AISearch.tab) ? window.AISearch.tab : "brand"; return AI_PART[id] || id; };
  const subOf = (route) => (route === "competitors" ? compTab() : route === "ai" ? aiTab() : null);
  const areaOf = (route) => tabOf(route, subOf(route))?.area || null;
  const mayRoute = (route, built) => built.has(route) && (!window.ACCESS || window.ACCESS.can(route));
  // Google's AI report is a tab once one is uploaded (google-ai-report.js); AI visits once Google Analytics is connected and
  // Questions to win once a Clarity file is uploaded (ai-search-view.js AISearch.have).
  const shown = ([, r, c]) => {
    if (r !== "ai") return true;
    if (c === "report") return Boolean(window.GoogleAIReport?.has?.());
    if (c === "visits" || c === "questions") return Boolean(window.AISearch?.have?.(c));
    return true;
  };
  const tabsFor = (a, built) => a.tabs.filter((tab) => mayRoute(tab[1], built) && shown(tab));

  /* Open a tab: a Competitors tab is chosen first, then the screen opens as the side menu always did (go keeps the site). */
  /* A Competitors tab opens through its address (#competitors/gaps?site=…), exactly as the app's own links to it always did:
     on All sites that address takes a site, where setting the tab directly fell back to the All-my-sites summary. */
  function open(route, comp) {
    const UI = window.UI;
    // An AI search tab: the screen opens on it, on the site (or All sites) already picked.
    if (route === "ai" && comp) {
      if (window.AISearch) window.AISearch.tab = comp;
      if (UI.state.route === "ai") UI.render(); else UI.go("ai");
      return;
    }
    let host = UI.siteHostPicked?.();
    // These tabs work on one site. On All sites, the site last used (or the oldest) is picked, and said out loud, as
    // Competitors already does when one of its tabs moves the app to one site.
    if (comp && !host) {
      const sites = window.SITES || [];
      const last = UI.store?.get?.("lastSite");
      host = (sites.find((s) => s.host === last) || sites[0])?.host || null;
      if (host) UI.toast(UI.t("Now showing {site} across the app").replace("{site}", host), { kind: "info" });
    }
    const site = host ? `?site=${encodeURIComponent(host)}` : "";
    if (comp) { location.hash = `#competitors/${comp}${site}`; return; }
    if (route === "competitors" && window.COMP && MOVED.has(COMP.tab)) { location.hash = `#competitors/summary${site}`; return; }
    UI.go(route);
  }

  /* The side menu's items, drawn by renderSidebar in mockup.js with its own button markup. */
  function sideItems(built) {
    const out = [];
    AREAS.forEach((a) => {
      if (a.group) { out.push({ group: a.group }); return; }
      const tabs = tabsFor(a, built);
      if (tabs.length) out.push({ id: a.id, label: a.label, icon: a.icon, route: tabs[0][1], comp: tabs[0][2] || "" });
    });
    for (let i = out.length - 1; i >= 0; i -= 1) if (out[i].group && (!out[i + 1] || out[i + 1].group)) out.splice(i, 1);
    return out;
  }

  /* Tasks holds Notes and Resources (owner's menu, 2026-12-24): one switch on top of each of the three, Tasks · Notes ·
     Resources. Each view is the screen it always was, at its own address, so a reload or an old link opens the same view. */
  function workSwitch(page, route, built) {
    if (!WORK_VIEWS.some(([, r]) => r === route)) return;
    const views = WORK_VIEWS.filter(([, r]) => mayRoute(r, built));
    if (views.length < 2) return;
    const { t } = window.UI;
    const row = document.createElement("div");
    row.className = "work-views";
    row.setAttribute("role", "group");
    row.setAttribute("aria-label", t("Tasks, notes and resources"));
    views.forEach(([label, r]) => {
      const b = document.createElement("button");
      b.type = "button";
      b.dataset.nmRoute = r;
      b.setAttribute("aria-pressed", String(r === route));
      b.textContent = t(label);
      row.append(b);
    });
    const content = page.querySelector(".content");
    if (content) content.prepend(row); else page.append(row);
  }

  /* An address that moved (LAND): the address bar is put right before the shell reads it, so Back never lands on it again. */
  let jumpTo = null;
  function landed() {
    if (!on()) return;
    const m = /^#([a-z-]+)([/?].*)?$/.exec(location.hash || "");
    if (!m) return;
    // #competitors with no tab named is the Competitors screen itself, never the tab of it last opened from Keywords, Links or AI search.
    if ((m[1] === "competitors" && !(m[2] || "").startsWith("/")) || m[1] === "competitors-dash") {
      const q = (m[2] || "").includes("?") ? m[2].slice(m[2].indexOf("?")) : "";
      try { history.replaceState(null, "", `${location.pathname}${location.search}#competitors/summary${q}`); } catch { /* as it was */ }
      return;
    }
    if (!LAND[m[1]]) return;
    if (m[1] === "conversions") jumpTo = "tl-leads";
    const rest = m[2] || "", q = rest.includes("?") ? rest.slice(rest.indexOf("?")) : "";
    try { history.replaceState(null, "", `${location.pathname}${location.search}#${LAND[m[1]]}${q}`); } catch { /* the screen's own page still lands it */ }
  }
  landed();
  window.addEventListener("popstate", landed);
  window.addEventListener("hashchange", landed);
  /* The part of the page an old address meant (#conversions: the leads, on Traffic and leads), once it is drawn. */
  function jump() {
    if (!jumpTo) return;
    const id = jumpTo, until = Date.now() + 5000;
    jumpTo = null;
    const look = () => {
      const el = document.getElementById(id);
      if (el) { el.scrollIntoView({ block: "start" }); return; }
      if (Date.now() < until) setTimeout(look, 150);
    };
    setTimeout(look, 0);
  }
  /* The same for a link or button inside the app that still names the old screen (data-go, ⌘K, a "See all"): its page
     function opens the screen that holds it now. With the menu off, the old screen draws as it always did. */
  Object.entries(LAND).forEach(([from, to]) => {
    const screen = window.SCREENS?.[from];
    if (!screen?.page) return;
    const own = screen.page;
    screen.page = function landedPage(...args) {
      if (!on()) return own.apply(this, args);
      const UI = window.UI;
      UI.state.route = to;
      if (from === "conversions") jumpTo = "tl-leads";
      if (from === "ai-dash" && window.AISearch) window.AISearch.tab = "brand";
      if (from === "competitors-dash" && window.COMP && MOVED.has(window.COMP.tab)) window.COMP.tab = "summary";
      const target = window.SCREENS?.[to];
      if (target?.page) return target.page();
      setTimeout(() => UI.go(to), 0); // the shell's own screen (Keywords): it draws it
      return "";
    };
  });

  /* The area's tabs, under the screen's head. One tab only: no row. */
  function decorate(page, route, built) {
    if (!on() || !page) return;
    jump();
    const found = tabOf(route, subOf(route));
    if (!found) return;
    const { t } = window.UI;
    workSwitch(page, route, built);
    const tabs = tabsFor(found.area, built);
    if (tabs.length < 2) return;
    const current = found.area.tabs[found.index];
    const row = document.createElement("nav");
    row.className = "page-tabs area-tabs";
    row.setAttribute("aria-label", t(found.area.label));
    tabs.forEach(([label, r, c]) => {
      const b = document.createElement("button");
      b.type = "button";
      b.className = "page-tab";
      b.dataset.nmRoute = r;
      if (c) b.dataset.nmComp = c;
      if (current[1] === r && (current[2] || "") === (c || "")) b.setAttribute("aria-current", "page");
      b.textContent = t(label);
      row.append(b);
    });
    const head = page.querySelector("#topbar");
    // The simpler head has a bar for them, beside the dates (mockup.js drawHead); any other head keeps them under it.
    const bar = head?.querySelector(".head-bar");
    if (bar) bar.prepend(row); else if (head) head.after(row); else page.prepend(row);
    // A row that scrolls sideways (mockup.css) shows its open tab.
    const open = row.querySelector("[aria-current]");
    if (open && row.scrollWidth > row.clientWidth) row.scrollLeft = Math.max(0, open.offsetLeft - row.offsetLeft - 24);
  }

  document.addEventListener("click", (e) => {
    const b = e.target.closest?.("[data-nm-route]");
    if (!b || !on()) return;
    e.preventDefault();
    e.stopPropagation();
    // simplify T1: the red count on Pages counts Site health problems, so a click on the count opens Site health.
    const count = e.target.closest?.("[data-nm-count-route]");
    if (count && b.contains(count)) { open(count.dataset.nmCountRoute, null); return; }
    open(b.dataset.nmRoute, b.dataset.nmComp || null);
  }, true);

  // Words for the areas and tabs that the app didn't have yet.
  window.FR = window.FR || {};
  Object.entries({ Dashboard: "Tableau de bord", Results: "Résultats", Market: "Marché", Team: "Équipe", Traffic: "Trafic", Search: "Recherche", Links: "Liens", Work: "Travail", Leads: "Demandes", "Check any keyword": "Vérifier un mot-clé", "{n} to fix in Site health": "{n} à corriger dans Santé du site", "Open Site health": "Ouvrir Santé du site", "What AI says": "Ce que dit l'IA", "Assistants": "Assistants", "Page types": "Types de pages", "Landing pages": "Pages d'arrivée", "Cited pages": "Pages citées", "Questions to win": "Questions à gagner", "Google AI report": "Rapport IA de Google", "Queries & pages": "Requêtes et pages", "Traffic and leads": "Trafic et demandes", "Content tracker": "Suivi des contenus", "AI Overviews": "Aperçus IA", "AI visits": "Visites IA", "Tasks, notes and resources": "Tâches, notes et ressources", "Back to positions": "Retour aux positions", Positions: "Positions", Tasks: "Tâches", Notes: "Notes", Resources: "Ressources" })
    .forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });

  /* The way back (owner, 2026-11-26: "we will have option to return to the old design"): one item in the account menu
     switches the new menu and the new look together, kept in this browser, and the page draws again. */
  const designOn = () => on() && document.documentElement.dataset.brand === "ocean";
  document.addEventListener("click", (e) => {
    const b = e.target.closest?.("[data-design]");
    if (!b) return;
    try {
      if (b.dataset.design === "old") { localStorage.setItem(KEY, "0"); localStorage.setItem("seocc-brand", "0"); }
      else { localStorage.setItem(KEY, "1"); localStorage.setItem("seocc-brand", "ocean"); }
    } catch { /* private mode: nothing to keep */ }
    const url = new URL(location.href);
    url.searchParams.delete("new"); url.searchParams.delete("brand");
    // Same address: only the hash would move, so the page wouldn't load again by itself.
    if (url.toString() === location.href) location.reload(); else location.replace(url.toString());
  });
  Object.entries({ "Use the old design": "Revenir à l'ancien design", "Use the new design": "Passer au nouveau design" }).forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });

  /* A reload keeps the Settings tab (#settings?tab=team). Settings keeps its tab to itself (settings-live.js), so the tab is
     read from the screen and opened the way the app's own "Open Settings" links do: a click that names it. */
  const settings = window.SCREENS?.settings;
  if (settings && !settings.address) {
    settings.address = () => { const id = document.querySelector('#page [data-lv-tab][aria-selected="true"]')?.dataset.lvTab; return id && id !== "connections" ? { tab: id } : {}; };
    settings.fromAddress = (q) => {
      const id = q.get("tab");
      if (!["sites", "team", "domains"].includes(id)) return;
      const b = document.createElement("button");
      b.type = "button"; b.hidden = true; b.dataset.settingsTab = id;
      document.body.append(b); b.click(); b.remove();
    };
  }

  /* Every tab this person may open, for ⌘K: { area, label, route, comp }. */
  const tabList = (built) => AREAS.flatMap((a) => (a.tabs ? [...tabsFor(a, built), ...(a.inside || []).filter((tab) => mayRoute(tab[1], built))].map(([label, route, comp]) => ({ area: a.label, label, route, comp: comp || null })) : []));
  /* The name a screen goes by in the new menu: its tab's name ("Leads", "Queries & pages"), for the browser title and ⌘K
     (expert test 2026-12-05: tab "Leads" but title "Conversions"). Null when the menu is off or the route is no plain tab. */
  const tabName = (route) => {
    if (!on()) return null;
    for (const a of AREAS) for (const [label, r, c] of [...(a.tabs || []), ...(a.inside || [])]) if (r === route && !c && label !== "Dashboard") return label;
    return null;
  };

  window.NEWMENU = { on, designOn, AREAS, MOVED, LAND, areaOf, sideItems, decorate, open, tabList, tabName, isMoved: (id) => MOVED.has(id) };
})();
