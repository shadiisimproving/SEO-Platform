/* The Dashboard tab of each area (owner, 2026-12-04): "for each section a first tab that is a dashboard with the full
   analytics, then tabs with the in-depth data for each thing". Plan: plan-seo-command-center-area-dashboards-and-table-look-2026-12-04.md

   This file is the frame. It registers the seven routes before mockup.js reads window.SCREENS (so they are "built"),
   draws each one's head and body, and gives the area files (dash-*.js) the parts they share:

     AreaDash.define(area, draw)        draw(D) → the body's HTML; called on every render, so it reads what get() holds now
     D.get(path, { site, route })       an answer, shaped { loading, data, error }; the page draws again when it lands.
                                        Through SCREEN_DATA when it is on, so a dashboard and its tab share one answer.
     D.q(route, { site, period })       "from=…&to=…&site_id=…" the way that tab asks, so the key matches the tab's own
     D.site()                           { id, host, picked } the site picked, or on All sites the last one used (or oldest)
     D.siteChip(site)                   "For example.com" on All sites, for a block that works on one site
     D.card({ title, meta, more, body, id, wide, cls })   a dashboard card; more = { route, comp, label } is its "See all"
     D.top({ rows, cols, empty })       a short list (5 rows) of { label, value, sub, pill } cells
     D.wait(entry)                      the loading / failed line for a block, or "" when the data is there
     D.can(route)                       the person may open that tab (access.js); a block for a tab they can't open is left out
     D.pill(value, unit)                ▲ 12% / ▼ 4%, the dashboards' one way to show a change

   A "See all" opens the tab through new-menu.js (data-nm-route / data-nm-comp), as the tab row does. */
(() => {
  "use strict";
  const AREAS = {
    traffic: { label: "Traffic", title: "Traffic and leads", tabs: ["channels", "conversions"] },
    search: { label: "Search", tabs: ["overview", "insights"] },
    keywords: { label: "Keywords", tabs: ["keywords", "competitors"] },
    pages: { label: "Pages", tabs: ["pages", "content", "map", "health"] },
    competitors: { label: "Competitors", tabs: ["competitors"] },
    links: { label: "Links", tabs: ["backlinks", "competitors"] },
    ai: { label: "AI search", tabs: ["ai"] },
  };
  const routeOf = (area) => `${area}-dash`;
  const areaOfRoute = (route) => (/-dash$/.test(route || "") && AREAS[route.slice(0, -5)] ? route.slice(0, -5) : null);
  const defs = {}, heads = {};
  let UI = null, t = (s) => s, esc = (s) => String(s ?? ""), num = (n) => String(n), icon = () => "";

  /* ---- answers ---- */
  const held = new Map();
  let redrawQueued = false;
  function redraw() {
    if (redrawQueued) return;
    redrawQueued = true;
    setTimeout(() => {
      redrawQueued = false;
      if (!areaOfRoute(UI?.state?.route)) return;
      if (UI.$?.("#panel")) afterPanel(); else UI.render();
    }, 30);
  }
  /* An answer that landed under an open panel is drawn when the panel has closed, never dropped: after a channel rule was
     added on Traffic and leads, the Leads card stayed on its grey boxes until another screen was opened (2026-12-24). */
  let panelWatch = null;
  function afterPanel() {
    const root = document.getElementById("panel-root");
    if (panelWatch || !root || typeof MutationObserver !== "function") return;
    panelWatch = new MutationObserver(() => {
      if (UI.$?.("#panel")) return;
      panelWatch.disconnect(); panelWatch = null;
      if (areaOfRoute(UI?.state?.route)) UI.render();
    });
    panelWatch.observe(root, { childList: true });
  }
  function get(path, { route } = {}) {
    const here = UI.state.route;
    if (window.SCREEN_DATA?.on?.()) return window.SCREEN_DATA.entry(path, { route: here, redraw });
    let e = held.get(path);
    if (e && (e.loading || Date.now() - e.at < 5 * 60 * 1000)) return e;
    e = { loading: true, data: undefined, error: "", at: 0 };
    held.set(path, e);
    window.COMP.api("GET", path).then((d) => { e.data = d; }).catch((err) => { e.error = err.message || String(err); })
      .finally(() => { e.loading = false; e.at = Date.now(); redraw(); });
    return e;
  }
  window.addEventListener("seocc:site-added", () => held.clear());

  // The site a one-site block works on: the one picked, or on All sites the one used last (else the oldest).
  function site() {
    const pickedId = UI.siteIdPicked?.(), pickedHost = UI.siteHostPicked?.();
    if (pickedId) return { id: pickedId, host: pickedHost, picked: true };
    const sites = window.SITES || [];
    const last = UI.store?.get?.("lastSite");
    const s = sites.find((x) => x.host === last) || [...sites].sort((a, b) => (Number(a.realId) || 0) - (Number(b.realId) || 0))[0];
    return s ? { id: s.realId ?? s.id, host: s.host, picked: false } : { id: null, host: null, picked: false };
  }
  function q(route, { site: s = null, period = true } = {}) {
    const parts = [];
    if (period) parts.push(UI.range.days(route ? { route } : undefined));
    const id = s ? s.id : UI.siteIdPicked?.();
    if (id) parts.push(`site_id=${id}`);
    return parts.filter(Boolean).join("&");
  }

  /* ---- parts ---- */
  const can = (route) => !window.ACCESS || window.ACCESS.can(route);
  function pill(value, unit = "%") {
    if (value === null || value === undefined || Number.isNaN(value)) return "";
    if (value === 0) return `<span class="cb-d cb-flat">±0</span>`;
    const up = value > 0, n = Math.abs(value);
    return `<span class="cb-d ${up ? "cb-up" : "cb-down"}">${icon(up ? "arrow-up" : "arrow-down")}${num(Math.round(n * 10) / 10)}${unit === "%" ? "%" : unit ? ` ${esc(unit)}` : ""}</span>`;
  }
  function more(m) {
    if (!m) return "";
    const label = m.label || "See all";
    return `<button type="button" class="cb-more dash-more" data-nm-route="${esc(m.route)}"${m.comp ? ` data-nm-comp="${esc(m.comp)}"` : ""}>${esc(t(label))}${icon("chevron-right")}</button>`;
  }
  function siteChip(s) {
    if (!s?.host || s.picked) return "";
    return `<a class="dash-site" href="#${esc(UI.state.route)}?site=${encodeURIComponent(s.host)}" title="${esc(t("Show this site across the app"))}">${UI.siteLogo ? UI.siteLogo(s.host, 14) : ""}<span>${esc(t("For"))} ${esc(s.host)}</span></a>`;
  }
  function card({ title, meta = "", more: m = null, body = "", id = "", wide = false, cls = "", chip = "" }) {
    return `<section class="card cb-card dash-card${wide ? " dash-wide" : ""}${cls ? ` ${cls}` : ""}"${id ? ` id="${esc(id)}"` : ""}>
      <div class="cb-ch"><h2>${esc(t(title))}</h2>${meta ? `<span class="cb-meta">${meta}</span>` : ""}${chip}${more(m)}</div>
      <div class="cb-body">${body}</div></section>`;
  }
  // rows: [{ label (html), sub (html), value (html), pill (html) }]; max 5 shown.
  function top({ rows = [], empty = "Nothing here yet.", max = 5 } = {}) {
    if (!rows.length) return `<p class="cb-s">${esc(t(empty))}</p>`;
    return `<ol class="dash-top">${rows.slice(0, max).map((r) => `<li>
      <span class="dash-top-l">${r.label}${r.sub ? `<small>${r.sub}</small>` : ""}</span>
      ${r.value !== undefined && r.value !== "" ? `<b class="dash-top-v">${r.value}</b>` : ""}${r.pill || ""}</li>`).join("")}</ol>`;
  }
  function wait(entry, { what = "" } = {}) {
    if (!entry) return "";
    if (entry.error) {
      if (window.ACCESS?.noAccess?.({ message: entry.error })) return `<p class="cb-s">${esc(t("You don't have access to this section"))}</p>`;
      return `<p class="cb-s dash-fail">${icon("alert-triangle")}${esc(t("That didn't load"))}${what ? ` · ${esc(t(what))}` : ""}</p>`;
    }
    if (entry.loading && entry.data === undefined) return `<div class="dash-wait" aria-busy="true"><i></i><i></i><i></i></div>`;
    if (entry.data === undefined) return `<div class="dash-wait" aria-busy="true"><i></i><i></i><i></i></div>`;
    return "";
  }
  const D = { get, q, site, siteChip, card, top, wait, can, pill, more, get UI() { return UI; }, t: (s) => t(s), esc: (s) => esc(s), num: (n) => num(n), icon: (n) => icon(n) };

  /* ---- the screens ---- */
  function page(area) {
    const a = AREAS[area];
    let body;
    try {
      body = defs[area] ? defs[area](D) : `<section class="card"><div class="empty"><h3>${esc(t("Dashboard"))}</h3><p>${esc(t("Coming next."))}</p></div></section>`;
    } catch (err) {
      console.error(err);
      body = UI.failCard ? UI.failCard(err.message) : esc(err.message);
    }
    // After the body, so an area that is one whole screen (Traffic and leads) can name its source, its last day and its button.
    let extra = {};
    try { extra = heads[area]?.(D) || {}; } catch (err) { console.error(err); }
    const head = UI.head({ title: t(a.title || a.label), period: true, ...extra });
    return `${head}<div class="content page-enter lv-page dash-page" data-dash="${area}">${body}</div>`;
  }
  window.SCREENS = window.SCREENS || {};
  Object.keys(AREAS).forEach((area, i) => {
    window.SCREENS[routeOf(area)] = {
      ...(i === 0 ? { init(helpers) { UI = helpers; ({ t, esc, num, icon } = helpers); } } : {}),
      page: () => page(area),
    };
  });

  window.AreaDash = {
    AREAS, routeOf, areaOfRoute, D,
    head(area, make) { heads[area] = make; },
    define(area, draw) { defs[area] = draw; if (UI && UI.state?.route === routeOf(area)) redraw(); },
    // access.js: a dashboard opens for someone who may open any tab of its area
    tabsOf: (route) => AREAS[areaOfRoute(route)]?.tabs || [],
  };

  window.FR = window.FR || {};
  Object.entries({
    Dashboard: "Tableau de bord", "See all": "Tout voir", For: "Pour", "Show this site across the app": "Afficher ce site dans toute l'application",
    "Coming next.": "Bientôt.", "Nothing here yet.": "Rien pour l'instant.",
  }).forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });
})();
