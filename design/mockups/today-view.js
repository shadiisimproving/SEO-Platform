/* Draws Today from plain data. The sample (mockup.js) and the real app (today-live.js) both come here, so they can't drift apart.
   Order: how results are going, what to do first, then what moved, then what rivals changed. */
(() => {
  "use strict";
  const UI = () => window.UI;
  const t = (word) => UI().t(word);
  const esc = (text) => UI().esc(text);
  const num = (value) => UI().num(value);
  const icon = (name, cls) => UI().icon(name, cls);
  const allSites = () => UI().state.site === "all";
  const day = (iso) => new Intl.DateTimeFormat(UI().locale(), { day: "numeric", month: "short" }).format(new Date(`${iso}T00:00:00`));

  // ---- the sentence on top ------------------------------------------------------------------------
  function clause(name, change, unit, first) {
    const fr = UI().state.lang === "fr";
    const word = first ? name[0] : name[1];
    const size = `${num(Math.abs(change))}${unit ? (fr ? " %" : "%") : ""}`;
    if (fr) return `${word} ${change === 0 ? "stables" : `en ${change > 0 ? "hausse" : "baisse"} de ${size}`}`;
    return `${word} ${change === 0 ? "are steady" : `are ${change > 0 ? "up" : "down"} ${size}`}`;
  }
  function answer(r, range) {
    const fr = UI().state.lang === "fr";
    const byDays = !r.window || ["7d", "28d"].includes(r.window.range);
    const parts = [];
    const add = (figure, name, unit) => { if (parts.length < 2 && figure.value !== null && figure.change !== null) parts.push(clause(name, figure.change, unit, !parts.length)); };
    const keyEvents = r.leads?.kind === "key_events";
    add(r.leads, keyEvents ? (fr ? ["Événements clés", "événements clés"] : ["Key events", "key events"]) : ["Leads", "leads"], false);
    add(r.visits, fr ? ["Visites", "visites"] : ["Visits", "visits"], true);
    add(r.clicks, fr ? ["Clics Google", "clics Google"] : ["Google clicks", "Google clicks"], true);
    if (parts.length && !byDays) return fr ? `${parts.join(" et ")} sur cette période (${range?.label || ""}).` : `${parts.join(" and ")} over this period (${range?.label || ""}).`;
    if (parts.length) return fr ? `${parts.join(" et ")} sur les ${r.days} derniers jours.` : `${parts.join(" and ")} over the last ${r.days} days.`;
    if (r.leads.value !== null || r.visits.value !== null || r.clicks.value !== null) return t("No earlier period to compare with yet.");
    const states = [r.clicks?.source, r.visits?.source].filter(Boolean);
    if (states.includes("waiting")) return t("Google connected. First numbers after the next run.");
    if (states.includes("failing")) return t("Google stopped answering. See Settings.");
    return t("Connect Google to see leads, visits and clicks.");
  }

  // ---- three numbers ------------------------------------------------------------------------------
  const pill = (value, unit, withWord = true) => {
    if (unit === "%" && UI().state.lang === "fr") unit = " %"; // French puts a space before %: +12 %
    if (value === 0) return `<span class="sec d-pill">±0${unit}</span>`;
    const better = value > 0;
    return `<span class="${better ? "good" : "crit"} d-pill">${icon(better ? "arrow-up" : "arrow-down")}${better ? "+" : "−"}${num(Math.abs(value))}${unit}${withWord ? ` ${t(better ? "better" : "worse")}` : ""}</span>`;
  };
  /* A link to another screen keeps the site picked here; the period goes along by itself (the app's one range). */
  const withSite = (href, host = allSites() ? null : UI().siteHostPicked?.()) => (host && !href.includes("?") ? `${href}?site=${encodeURIComponent(host)}` : href);
  /* What Today says about its Google Analytics numbers (ga4-words.js): lead events to pick, a change in how GA4 counts,
     too little data before, unusual days, and a property that also records another website. */
  function ga4Notes(r) {
    if (!window.GA4W || r.leads?.state === "no_ga4") return "";
    const leftOut = r.visits.change !== null && r.visits.change !== undefined ? (r.visits.left_out || []).map((x) => x.host) : [];
    const said = window.GA4W.notes({ kind: r.leads.state === "not_set_up" ? null : r.leads.kind, key_event_hosts: r.leads.key_event_hosts, changes: r.leads.changes, note: r.visits.note, unusual: r.visits.unusual, little_hosts: leftOut, compared_count: r.visits.compared });
    const hosts = window.GA4W.hostsNote(r.other_hosts);
    return said || hosts ? `<div class="ga4-notes">${hosts}${said.replace(/^<div class="ga4-notes">|<\/div>$/g, "")}</div>` : "";
  }

  const hostTag = (host, title = "") => (host && allSites() && !title.includes(host) ? ` <span class="small muted today-host" dir="auto">${esc(host)}</span>` : "");

  // ---- my work ------------------------------------------------------------------------------------
  // With All sites picked, each task says its site: two "Error pages" tasks from two sites would look the same (2026-11-11).
  function tasksHtml() {
    const list = UI().nextTasks?.(3) || [];
    const rows = list.map((task) => `<button class="stat-row" data-today-task="${esc(String(task.id))}"><span class="today-task-name" dir="auto">${esc(task.title)}${hostTag(task.site_host, task.title)}</span>${task.late ? UI().status("crit", `${t("Late")} · ${esc(day(task.due))}`) : `<span class="small muted nowrap">${task.due ? esc(day(task.due)) : t("No date")}</span>`}</button>`).join("");
    return `${rows || `<div class="stat-row"><span class="muted">${t("No open tasks for you.")}</span></div>`}<div class="stat-row"><a class="link-btn" href="#tasks">${t("View all tasks")}</a></div>`;
  }
  /* Which site has nothing connected, said by name: "site-three.example: connect Google", or how many when it's several. */
  const hostsWord = (hosts) => (hosts.length === 1 ? hosts[0] : `${num(hosts.length)} ${t("sites")}`);
  const connectWords = (s) => (s.hosts?.length ? `${hostsWord(s.hosts)}: ${t("connect Google")}` : t("Connect Google"));
  const noSourcesWords = (s) => (s.hosts?.length ? `${hostsWord(s.hosts)}: ${t("nothing connected now.")}` : t("No data sources connected."));
  function workCard(vm) {
    const count = (word, value) => (value ? `<a class="stat-row" href="#backlinks"><span>${t(word)}</span><span class="num">${num(value)}</span></a>` : "");
    const s = vm.sources;
    const waiting = s.waiting ? ` · ${num(s.waiting)} ${t("waiting for data")}` : "";
    const line = s.total
      ? `<a class="stat-row today-sources" href="#settings"><span>${t("Data sources")}${s.note ? `<span class="small muted today-note">${esc(s.note)}</span>` : ""}</span>${UI().status(s.ok === s.total ? "good" : s.ok + (s.waiting || 0) === s.total ? "info" : "warn", `${num(s.ok)} ${t("of")} ${num(s.total)} ${t("OK")}${waiting}`)}</a>`
      : `<div class="stat-row"><span class="muted" dir="auto">${esc(noSourcesWords(s))}</span><button class="btn btn-small" ${s.connectAttr} aria-label="${esc(connectWords(s))}">${t("Connect Google")}</button></div>`;
    return `<section class="card"><div class="card-head"><h2>${t("My work")}</h2></div>
        <div id="today-tasks">${tasksHtml()}</div>${count("Backlinks to follow up", vm.followUp)}${count("Renewals in 30 days", vm.renewals)}${vm.sourcesInHead ? "" : line}</section>`;
  }

  /* The two weeks compared, said on the card: "14–20 Oct vs 7–13 Oct" (daily-monitoring F8). */
  const span = (a, b) => `${day(a)} – ${day(b)}`;
  const weeksWords = (w) => (w ? `${span(w.from, w.to)} ${t("vs")} ${span(w.before_from, w.before_to)}` : "");


  // ---- sites --------------------------------------------------------------------------------------
  function sitesCard(sites) {
    const leadWord = sites.some((s) => s.lead_kind === "leads") ? "Leads" : "Key events";
    const cell = (value, change, unit) => (value === null || value === undefined ? `<span class="muted" title="${t("No data yet")}">—</span>` : `<span class="today-cell">${num(value)}${change === null || change === undefined ? "" : pill(change, unit, false)}</span>`);
    // The date most rows share is said once in the card head; only a row whose data stops on another day keeps its own.
    const tally = {};
    sites.forEach((s) => { if (s.through) tally[s.through] = (tally[s.through] || 0) + 1; });
    const through = Object.keys(tally).sort((a, b) => tally[b] - tally[a] || b.localeCompare(a))[0] || "";
    const row = (s) => {
      const sub = [s.alerts ? `${num(s.alerts)} ${t(s.alerts === 1 ? "warning" : "warnings")}` : "", s.through && s.through !== through ? `${t("Data through")} ${esc(day(s.through))}` : ""].filter(Boolean).join(" · ");
      return `<tr style="cursor:default"><td data-label="${t("Site")}">${s.pick ? `<button class="today-link mono" data-site="${esc(s.pick)}" dir="auto">${esc(s.host)}</button>` : `<span class="mono" dir="auto">${esc(s.host)}</span>`}${sub ? `<div class="small muted">${sub}</div>` : ""}</td>
        <td class="c" data-label="${t(leadWord)}">${s.leads_state === "not_set_up" ? `<span class="muted">${t("Not set up")}</span>` : cell(s.leads, s.leads_was ? Math.round(((s.leads - s.leads_was) / s.leads_was) * 100) : null, "%")}</td><td class="c" data-label="${t("Visits")}"><span class="today-cell">${cell(s.visits, s.visits_change, "%")}${s.visits_note === "little_before" ? `<span class="small muted" title="${esc(t("Too little data before to compare visits."))}">${t("too little before")}</span>` : ""}${s.trend?.length > 1 ? UI().spark(s.trend, { w: 64, h: 22 }) : ""}</span></td><td class="c" data-label="${t("Google clicks")}">${cell(s.clicks, s.clicks_change, "%")}</td></tr>`;
    };
    return `<section class="card"><div class="card-head"><h2>${t("Sites")}</h2><span class="end small muted">${t("Last 28 days vs the 28 before")}${through ? ` · ${t("Data through")} ${esc(day(through))}` : ""}</span></div>
      <div class="table-wrap" style="box-shadow:none"><table class="data"><thead><tr><th>${t("Site")}</th><th class="c">${t(leadWord)}</th><th class="c">${t("Visits")}</th><th class="c">${t("Google clicks")}</th></tr></thead><tbody>${sites.map(row).join("")}</tbody></table></div></section>`;
  }

  // ---- the page -----------------------------------------------------------------------------------
  /* No number yet: why, and the one button that moves it on. Waiting: Refresh data (the button the waiting cards already
     use, screens-live.js); stopped: Fix; nothing connected: Connect Google (ai-reports-workflow, COMPARISON lost place 4). */
  function firstRun(r, vm) {
    const states = [r.clicks?.source, r.visits?.source].filter(Boolean);
    const refresh = window.LV?.refreshBtn ? window.LV.refreshBtn(true) : "";
    if (states.includes("waiting")) return { badge: "Waiting for first data", sev: "info", line: "Google is connected. Fetch the first numbers now, or they come with the next run.", act: refresh };
    if (states.includes("failing")) return { badge: "Data stopped", sev: "warn", line: "Google stopped answering. See Settings.", act: `<button class="btn btn-small" data-go="settings">${t("Open Settings")}</button>` };
    if (states.includes("ok")) return null; // connected and read: an empty period is answered under the numbers
    const s = vm.sources || {};
    return { badge: "Not set up yet", sev: "info", line: "Connect Google to see leads, visits and clicks.", act: s.connectAttr ? `<button class="btn btn-main btn-small" ${s.connectAttr}>${t("Connect Google")}</button>` : "" };
  }
  function page(vm) {
    const r = vm.results;
    const hasData = r.leads.value !== null || r.visits.value !== null || r.clicks.value !== null;
    // Keywords moved to the Keywords by ranking card (2026-11-20), so the pair below keeps the pages. The card itself lives on
    // the Keywords Dashboard tab since 2026-12-04 (owner: shown only on Keywords): Today keeps one line that leads to it.
    const ranks = window.RankTrends ? `<p class="today-rank-link"><button type="button" class="link-btn" data-go="keywords-dash" data-nm-route="keywords-dash">${esc(t("Keywords by ranking"))}${UI().icon("arrow-right")}</button></p>` : "";
    const pagesOnly = (mixed, pages) => (ranks ? pages || mixed.filter((m) => m.type !== "keyword") : mixed);
    const goingDown = pagesOnly(vm.goingDown, vm.pagesDown), goingUp = pagesOnly(vm.goingUp, vm.pagesUp);
    // Before any number exists: what's missing and the way on.
    const before = hasData ? null : firstRun(r, vm);
    const state = hasData || before ? "" : `<p class="today-state" dir="auto">${esc(answer(r, vm.range))}</p>`;
    // today-ocean.js draws the page: its own top half, then the cards handed to it here. The layout this file used to draw
    // went with the old design (2026-12-24).
    return window.TodayOcean.page(vm, { firstAct: `${state}${before?.act ? `<p class="today-first-act">${before.act}</p>` : ""}`, notes: ga4Notes(r), goingUp, goingDown, ranks, workHtml: workCard(vm), sitesHtml: allSites() && vm.sites.length > 1 ? sitesCard(vm.sites) : "" });
  }

  /* The simpler head's parts for Today (today-live.js hands them to UI.head): the sources as one chip that opens Settings
     (Connect when none is connected, a warning when one stopped), and the caveats that leave the page for the (i). */
  function headParts(vm) {
    const s = vm.sources, w = vm.results?.window, info = [];
    let source;
    if (!s.total) source = { word: connectWords(s), sev: "warn", open: s.connectAttr };
    else {
      const fine = s.ok === s.total || s.ok + (s.waiting || 0) === s.total;
      source = { word: `${num(s.ok)} ${t("of")} ${num(s.total)} ${t("sources OK")}${s.waiting ? ` · ${num(s.waiting)} ${t("waiting for data")}` : ""}`, sev: fine ? "" : "warn", open: 'data-go="settings"' };
    }
    if (w?.ga4 && w.ga4.to !== w.to) info.push(t("Visits and leads: {a} – {b}, where Google Analytics' data ends.").replace("{a}", day(w.ga4.from)).replace("{b}", day(w.ga4.to)));
    if (s.note) info.push(s.note);
    return { source, info };
  }

  /* The long view (seo/metrics/long_view.py): one pinned line per site whose Google clicks are far below their best 90
     days, so a fall older than the period is still said (expert test C4). The button opens Search over 16 months. */
  function longViewHtml(list, cls = "") {
    if (!list?.length) return "";
    const row = (v) => `<p class="today-long ${cls}">${icon("arrow-down")}<span dir="auto"><b>${esc(v.title)}</b>${allSites() && v.host ? ` · ${esc(v.host)}` : ""} · <span class="muted">${esc(v.detail)}</span></span>
      <button type="button" class="btn btn-small" data-today-long="${esc(v.host || "")}" data-today-range="16m">${t("See 16 months")}</button></p>`;
    return `<div class="today-longs">${list.slice(0, 3).map(row).join("")}</div>`;
  }
  /* ---- two rules for every link in the app (owner, 2026-12-24) ------------------------------------------------------
     1. A link clicked inside the app keeps the site picked. An address with no site means All sites, so Back, a pasted
        address and choosing "All sites" stay exact; a link that names no site is given the one on screen as it is clicked
        (nine of Today's links moved the app to All sites).
     2. A link may show its own dates for the one view it opens (See page: the 7 days its row speaks of; See 16 months),
        but only the period buttons save a period. The app's period is lent out (state.rngLoan, also set by an address
        that names dates, mockup.js applyUrl) and comes back as soon as another screen opens. */
  const OWN_ROUTES = ["today", "keywords", "backlinks", "health", "settings"];
  const isScreen = (route) => Boolean(route) && (OWN_ROUTES.includes(route) || Boolean(window.SCREENS?.[route]));
  function keepSite(link) {
    const host = allSites() ? null : UI().siteHostPicked?.();
    const [path, query = ""] = (link.getAttribute("href") || "").slice(1).split("?");
    if (!host || !isScreen(path.split("/")[0]) || new URLSearchParams(query).has("site")) return;
    link.setAttribute("href", `#${path}?site=${encodeURIComponent(host)}${query ? `&${query}` : ""}`);
  }
  function lendPeriod(preset, route) {
    const s = UI().state;
    if (!preset || !s.rng || s.rng.preset === preset) return;
    s.rngLoan = { route, kept: s.rngLoan?.kept || s.rng };
    s.rng = { ...s.rng, preset, from: null, to: null };
  }
  function givePeriodBack(nextRoute) {
    const s = UI().state, loan = s.rngLoan;
    if (!loan || nextRoute === loan.route) return false;
    s.rng = loan.kept; s.rngLoan = null;
    return true;
  }
  // On window, before the menu's own click rule (new-menu.js), so the next screen is drawn once, with the app's period.
  window.addEventListener("click", (e) => {
    if (!window.UI?.state) return;
    const el = e.target.closest?.('[data-nm-route], [data-go], a[href^="#"]');
    if (!el) return;
    if (el.matches('a[href^="#"]')) { keepSite(el); return; } // its address is followed by mockup.js, which gives the period back
    const next = el.dataset.nmRoute || el.dataset.go;
    if (isScreen(next) && (!window.ACCESS?.can || window.ACCESS.can(next))) givePeriodBack(next);
  }, true);
  // Any other way to another screen (the search box, a keyboard shortcut): given back there, and drawn again with it.
  window.addEventListener("seocc:entered", (e) => { if (window.UI?.state && givePeriodBack(e.detail)) UI().render(); });
  // A period picked with the period buttons is the app's from then on: nothing is owed back.
  window.addEventListener("seocc:range", () => { if (window.UI?.state) UI().state.rngLoan = null; });

  window.TodayView = { page, tasksHtml, withSite, headParts, weeksWords, longViewHtml, lendPeriod, givePeriodBack, keepSite };

  /* Compare goes through the Competitors tab, so its list behind the pair belongs to the right site. */
  document.addEventListener("click", (e) => {
    const el = e.target.closest?.("[data-today-pair]");
    if (!el) return;
    const site = Number(el.dataset.todaySite);
    window.COMP.open("pairs", { openPairId: Number(el.dataset.todayPair) }, site);
  });
  // A rival change on a page with no pair: that competitor's profile, for the right site.
  document.addEventListener("click", (e) => {
    const el = e.target.closest?.("[data-today-rival]");
    if (!el) return;
    window.COMP.open("list", { competitorId: Number(el.dataset.todayRival) }, Number(el.dataset.todaySite));
  });

  const fr = {
    "Rival changed {path} {n} days before": "Un concurrent a changé {path} {n} jours avant", "Rival changed {path} 1 day before": "Un concurrent a changé {path} 1 jour avant",
    "Rival changed {path} during the drop": "Un concurrent a changé {path} pendant la baisse",
    "Rival changed {path}, seen {n} days before": "Un concurrent a changé {path}, vu {n} jours avant", "Rival changed {path}, seen 1 day before": "Un concurrent a changé {path}, vu 1 jour avant",
    "Rival changed {path}, seen during the drop": "Un concurrent a changé {path}, vu pendant la baisse",
    "Google connected. First numbers after the next run.": "Google connecté. Premiers chiffres après le prochain passage.",
    "Google stopped answering. See Settings.": "Google ne répond plus. Voir les réglages.",
    "Connected. Waiting for data": "Connecté. En attente de données", "stopped working": "ne fonctionne plus", "not used": "non utilisé", "not connected": "non connecté",
    "No data in this period": "Pas de données sur cette période", "waiting for data": "en attente de données",
    "No earlier period stored": "Pas de période antérieure enregistrée", "No comparison": "Sans comparaison",
    "vs last year": "vs l'an dernier", "vs period before": "vs période précédente",
    "Counting changed": "Comptage changé", "too little before": "trop peu avant",
    "Visits and leads: {a} – {b}, where Google Analytics' data ends.": "Visites et leads : {a} – {b}, là où s'arrêtent les données de Google Analytics.",
    "Waiting for first data": "En attente des premières données", "Not set up yet": "Pas encore configuré", "Open Settings": "Ouvrir les réglages",
    "Google is connected. Fetch the first numbers now, or they come with the next run.": "Google est connecté. Récupérez les premiers chiffres maintenant, ou ils arrivent au prochain passage.",
    "Losing leads": "Perd des leads", "avg pos": "pos. moy.", "New": "Nouveau", "vs": "vs",
    "Nothing fell this week. Longer drops are in Do these first.": "Pas de baisse cette semaine. Les baisses plus longues sont dans À faire en premier.",
    "Nothing fell much this week.": "Pas de forte baisse cette semaine.", "Nothing rose much this week.": "Pas de forte hausse cette semaine.",
    "Do these first": "À faire en premier", "Going down": "En baisse", "Going up": "En hausse", "Nothing fell much.": "Pas de forte baisse.", "Nothing rose much.": "Pas de forte hausse.",
    "Nothing needs you today.": "Rien à traiter aujourd'hui.", "Google numbers stop at": "Les chiffres Google s'arrêtent au", "No earlier period to compare with yet.": "Pas encore de période antérieure à comparer.",
    "Connect Google to see leads, visits and clicks.": "Connectez Google pour voir les leads, les visites et les clics.",
    "Not set up": "Non configuré", "Mark forms as GA4 key events": "Marquez vos formulaires comme événements clés GA4", "GA4 not connected": "GA4 non connecté", "Search Console not connected": "Search Console non connecté",
    "No earlier period": "Pas de période antérieure", "Change on {n} of {m} sites": "Évolution sur {n} des {m} sites", "sites": "sites", "Google clicks": "Clics Google", "Search Console average": "Moyenne Search Console", "Search Console average position": "Position moyenne Search Console", "clicks": "clics", "Late": "En retard", "No date": "Sans date",
    "No open tasks for you.": "Aucune tâche ouverte pour vous.", "View all tasks": "Voir toutes les tâches", "Your page": "Votre page", "Compare": "Comparer", "Rival changes on competing pages": "Changements des concurrents sur les pages rivales",
    "No rival changes in the last 7 days.": "Aucun changement des concurrents ces 7 derniers jours.", "Last 7 days": "7 derniers jours", "Week on week": "Semaine sur semaine",
    "Last 28 days vs the 28 before": "28 derniers jours vs les 28 précédents", "No data yet": "Pas encore de données",
    "Running total": "Total cumulé", "This period": "Cette période", "Period before": "Période précédente", "See page": "Voir la page", "Title changed": "Titre modifié", "Content changed": "Contenu modifié", "Restored": "Restauré",
    "Graph: running total.": "Graphique : total cumulé.", "Connect Google": "Connecter Google", "sources OK": "sources OK", "7 days": "7 jours",
    "Urgent": "Urgent", "To do": "À traiter", "All clear": "Rien d'urgent", "Not checked yet": "Pas encore vérifié", "Mark seen": "Marquer vu", "Hide it until something changes. Undo in the message.": "Masqué jusqu'au prochain changement. Annulable dans le message.",
    "Site is offline": "Site hors ligne", "Site could go offline": "Le site peut tomber", "Losing clicks": "Perd des clics", "Lost a backlink": "Backlink perdu", "Data being lost": "Données en train de se perdre",
    "See 16 months": "Voir 16 mois", "28 days": "28 jours",
    "Data stopped": "Données arrêtées", "Needs setting up": "À configurer", "Data is old": "Données anciennes", "Site problem": "Problème sur le site", "Chance to win": "Occasion à saisir", "Good to know": "Bon à savoir", "Worth a look": "À regarder",
    "connect Google": "connecter Google", "no data sources connected.": "aucune source de données connectée.", "nothing connected now.": "rien de connecté pour l’instant.", "{n} in the period before": "{n} sur la période précédente",
    "Running total, day by day. Dashed: the period before.": "Total cumulé, jour après jour. En pointillé : la période précédente.",
    "/loyer-a-seville/: −32% Google clicks": "/loyer-a-seville/ : −32 % de clics Google", "Week on week: 85 → 58": "Semaine sur semaine : 85 → 58",
  };
  Object.keys(fr).forEach((word) => { if (window.FR[word] === undefined) window.FR[word] = fr[word]; });
})();
