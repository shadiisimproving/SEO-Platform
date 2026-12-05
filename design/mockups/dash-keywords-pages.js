/* dash-keywords-pages.js: the Dashboard tab of the Keywords and Pages areas (Track B, 2026-12-04, area-dash.js frame).
   Plan: plan-seo-command-center-area-dashboards-and-table-look-2026-12-04.md, Step 2, Track B.

   Each block is the one its tab draws (the Ocean card functions, reused as they are), fed by the same address the tab asks,
   so the Dashboard and the tab share one answer. Each block loads, fails and empties on its own; a block for a tab the
   person can't open is left out. Blocks that work on one site (Check any keyword, AI Overview watch, Site health, Site map)
   use the site picked, or on All sites the one used last, said by the "For example.com" chip.

   Keywords:  Positions (4 cards, the ladder, Biggest moves, Keywords by ranking) · Check any keyword (4 cards, top 5 where a
              competitor is above you) · AI Overview watch (4 cards, Who AI Overviews cite, Over time).
   Pages:     Pages (4 cards, Where the clicks go, Gaining, Losing) · Content (4 cards, Visits by page type, Most visited,
              Pages that bring leads, Clarity) · Site health (score with its chart, Problems by type top 5, Not on Google,
              Link checker counts, Uptime) · Site map (its summary).

   A card's own buttons (Pages' filters, Check any keyword's sorts, AI Overview watch's filters, a problem type) open the tab
   that holds them, with that view where the tab can take it. Nothing here changes data. */
(() => {
  "use strict";
  if (!window.AreaDash) return;
  const ocean = () => document.documentElement.dataset.brand === "ocean";

  /* ---- shared bits ---- */
  // A section of the dashboard: its title, the one-site chip, and its "See all".
  // note: one line under the title saying where its numbers come from, so two counts of "pages" never clash unexplained.
  function section(D, title, { chip = "", more = null, note = "" } = {}) {
    return `<div class="dash-section-title dashb-sec"><h2>${D.esc(D.t(title))}</h2>${chip ? `<span class="dashb-chip">${chip}</span>` : ""}${more ? D.more(more) : ""}</div>${note ? `<p class="dashb-note">${D.esc(D.t(note))}</p>` : ""}`;
  }
  const empty = (D, words, act = "") => `<p class="cb-s dashb-empty">${D.esc(D.t(words))}${act}</p>`;
  // Opens a tab by its address, keeping the site and the dates of the address shown now (#health/links?site=…).
  function goTo(path, extra = {}) {
    const now = new URLSearchParams(location.hash.split("?")[1] || "");
    const q = new URLSearchParams();
    ["site", "range", "from", "to", "cmp", "cfrom"].forEach((k) => { if (now.get(k)) q.set(k, now.get(k)); });
    Object.entries(extra).forEach(([k, v]) => q.set(k, v));
    const qs = q.toString();
    location.hash = `#${path}${qs ? `?${qs}` : ""}`;
  }
  // A "See all" that opens a Site health sub-tab: area-dash's own button carries data-nm-route, so this one is its own.
  const healthMore = (D, sub, label = "See all") => `<button type="button" class="cb-more dash-more" data-dashb-go="health/${sub}">${D.esc(D.t(label))}${D.icon("chevron-right")}</button>`;
  // One small card around a block that has a body of its own (number cards stay outside any card).
  const pathOf = (url) => { try { const u = new URL(url); return decodeURI(u.pathname + u.search) || "/"; } catch { return String(url || ""); } };

  /* =============================== Keywords =============================== */
  let kwRedrawQueued = false;
  const kwRedraw = () => {
    if (kwRedrawQueued) return;
    kwRedrawQueued = true;
    setTimeout(() => { kwRedrawQueued = false; const UI = window.UI; if (UI?.state?.route === "keywords-dash" && !UI.$("#panel")) UI.render({ keepScroll: true }); }, 30);
  };

  function positions(D) {
    const e = D.get("rankings");
    const head = section(D, "Positions", { more: { route: "keywords", label: "All keywords" } });
    const waiting = D.wait(e, { what: "Keywords" });
    if (waiting) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`;
    const c = window.KW?.dashArgs?.(e.data, "google");
    if (!c || !c.all.length) {
      return `${head}${D.card({ title: "Keywords", body: empty(D, "No keywords yet. Add the keywords to follow on Positions."), more: { route: "keywords", label: "Open Positions" } })}`;
    }
    const parts = ocean() && window.OceanKP?.keywordsDash ? window.OceanKP.keywordsDash(c, kwRedraw) : null;
    const ranks = window.RankTrends ? window.RankTrends.card("keywords-dash") : "";
    if (!parts) return `${head}${ranks}`;
    return `${head}${parts.kpis}<div class="cb-grid cb-row2 dashb-row">${parts.ladder}${parts.moves}</div>${ranks}`;
  }

  function checkAny(D) {
    const s = D.site();
    const more = { route: "competitors", comp: "check" };
    const head = section(D, "Check any keyword", { chip: D.siteChip(s), more });
    if (!s.id) return `${head}${D.card({ title: "Check any keyword", body: empty(D, "Add a site first.") })}`;
    const e = D.get(`keyword-check?site_id=${s.id}`);
    const waiting = D.wait(e, { what: "Check any keyword" });
    if (waiting) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`;
    const d = e.data || {};
    const list = d.keywords || [];
    const top = ocean() && window.OceanMarket?.probeTop ? window.OceanMarket.probeTop(d) : "";
    if (!list.length) return `${head}${D.card({ title: "No keyword checked yet", body: top || empty(D, "Add keywords on Check any keyword."), more: { ...more, label: "Add keywords" } })}`;
    // A competitor above you: the same rule as the "A competitor is above you" card (ocean-market.js probeTop).
    const best = (k) => Math.min(99, ...(k.competitors || []).map((x) => x.position));
    const behind = list.filter((k) => k.checked && (k.competitors || []).length && (!k.me || best(k) < k.me.position))
      .sort((a, b) => (a.me ? 0 : 1) - (b.me ? 0 : 1) || (b.competitors.length - a.competitors.length) || a.keyword.localeCompare(b.keyword));
    const rows = behind.map((k) => {
      const lead = [...k.competitors].sort((a, b) => a.position - b.position)[0];
      const UI = D.UI;
      return {
        label: `<span dir="auto">${D.esc(k.keyword)}</span>`,
        sub: `<span class="dashb-them">${UI.siteLogo ? UI.siteLogo(lead.host, 14) : ""}<span dir="auto">${D.esc(lead.display || lead.host)}</span> #${D.num(lead.position)}${k.competitors.length > 1 ? ` · +${D.num(k.competitors.length - 1)}` : ""}</span>`,
        value: k.me ? `<span class="dashb-you">${D.t("You")} #${D.num(k.me.position)}</span>` : `<span class="dashb-none">${D.t("You: not there")}</span>`,
      };
    });
    const card = D.card({ title: "A competitor is above you", meta: behind.length ? `${D.num(behind.length)} ${D.t(behind.length === 1 ? "keyword" : "keywords")}` : "", more, body: D.top({ rows, empty: "You lead on every keyword checked." }) });
    return `${head}${top}<div class="cb-grid dashb-one">${card}</div>`;
  }

  function aiWatch(D) {
    const s = D.site();
    const more = { route: "competitors", comp: "ai" };
    const head = section(D, "AI Overview watch", { chip: D.siteChip(s), more });
    if (!s.id) return `${head}${D.card({ title: "AI Overview watch", body: empty(D, "Add a site first.") })}`;
    const e = D.get(`ai-watch?site_id=${s.id}`);
    const waiting = D.wait(e, { what: "AI Overview watch" });
    if (waiting) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`;
    const d = e.data || {};
    if (!d.summary?.tracked) return `${head}${D.card({ title: "AI Overview watch", body: empty(D, "No keyword checked yet. Add your keywords, then check them."), more: { ...more, label: "Open AI Overview watch" } })}`;
    const top = ocean() && window.OceanMarket?.aiTop ? window.OceanMarket.aiTop(d.summary, d.keywords, s.host) : "";
    const trend = window.CompAI ? window.CompAI.trendBlock(d.trend || []).replace('id="ca-chart"', 'id="dashb-ca-chart"') : "";
    dashChart.trend = d.trend || [];
    const over = D.card({ title: "Over time", meta: D.esc(D.t("Share of keywords checked each day.")), body: trend, cls: "dashb-ai-over" });
    return `${head}${top}<div class="cb-grid dashb-one">${over}</div>`;
  }
  // The Over time chart is drawn at the width it has, once the page is on screen (as comp-ai.js does on its tab).
  const dashChart = { trend: [] };
  function drawAiChart() {
    const box = document.getElementById("dashb-ca-chart");
    if (!box || !window.CompAI || dashChart.trend.length < (window.CompAI.TREND_DAYS || 7)) return;
    window.UI.setHTML(box, window.CompAI.chartSvg(dashChart.trend, Math.max(260, Math.floor(box.clientWidth))));
  }

  window.AreaDash.define("keywords", (D) => {
    const blocks = [];
    if (D.can("keywords")) blocks.push(positions(D));
    if (D.can("competitors")) blocks.push(checkAny(D), aiWatch(D));
    requestAnimationFrame(drawAiChart);
    return blocks.length ? blocks.join("") : `<section class="card"><div class="empty"><p>${D.esc(D.t("You don't have access to this section"))}</p></div></section>`;
  });

  /* =============================== Pages =============================== */
  function pagesBlock(D) {
    const head = section(D, "Pages", { more: { route: "pages", label: "All pages" }, note: "Every page we know of: from Search Console, Google Analytics and our page reader." });
    const e = D.get(`site-pages?${D.q("pages")}`);
    const waiting = D.wait(e, { what: "Pages" });
    if (waiting) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`;
    const d = e.data;
    if (!d?.pages?.length) return `${head}${D.card({ title: "Pages", body: empty(D, "Pages show here once Search Console or Google Analytics sends data, or once the page reader has read your site.") })}`;
    const s = d.summary || {};
    const losing = (r) => r.change !== null && r.change !== undefined && r.change < 0;
    const counts = { "": s.pages, clicks: s.with_clicks, losing: s.losing ?? d.pages.filter(losing).length, noclicks: s.pages - s.with_clicks, noindex: s.not_indexed, tasks: s.open_tasks, links: d.pages.filter((r) => r.backlinks > 0).length };
    return `${head}${window.OceanKP?.pages ? window.OceanKP.pages(d, counts, null) : ""}`;
  }

  function contentBlock(D) {
    const head = section(D, "Content", { more: { route: "content", label: "All content" }, note: "Only pages Google Analytics saw in this period, so it counts fewer pages than above." });
    // The address Content asks (screens-live.js INCLUDE["metrics/content"]), so both share one answer.
    const e = D.get(`metrics/content?${D.q("content")}&include=clarity,speed,clarity_reports`);
    const waiting = D.wait(e, { what: "Content" });
    if (waiting) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`;
    const d = e.data || {};
    const top = d.pages?.length && window.OceanKP?.contentTop ? window.OceanKP.contentTop(d) : "";
    const heat = d.clarity;
    const UI = D.UI;
    const clarity = heat?.has_data && UI.card ? `<section class="tiles lv-cards dashb-clarity" aria-label="Microsoft Clarity">
        ${UI.card({ id: "dashb-clarity-sessions", label: "Clarity sessions", value: heat.sessions, sub: heat.through ? `${D.esc(D.t("Data through"))} ${D.esc(UI.fmtDateOnly ? UI.fmtDateOnly(heat.through) : heat.through)}` : "" })}
        ${UI.card({ id: "dashb-clarity-scroll", label: "Scroll depth", value: heat.scroll_depth, format: "pct" })}
        ${UI.card({ id: "dashb-clarity-rage", label: "Rage clicks", value: heat.rage_clicks })}
        ${UI.card({ id: "dashb-clarity-dead", label: "Dead clicks", value: heat.dead_clicks })}
      </section>` : "";
    if (!top && !clarity) return `${head}${D.card({ title: "Content", body: empty(D, "No data in this period.") })}`;
    return `${head}${top}${clarity ? `<h3 class="dashb-sub">Microsoft Clarity</h3>${clarity}` : ""}`;
  }

  /* ---- Site health: four sources, each a block of its own, for one site ---- */
  const active = (x) => x.status === "queued" || x.status === "running";
  function healthBlock(D, s) {
    const sites = D.get("health/sites");
    const waiting = D.wait(sites, { what: "Site health" });
    if (waiting) return { kpis: `<section class="card cb-card dash-card"><div class="cb-body">${waiting}</div></section>`, problems: "", index: "" };
    const hs = (sites.data?.sites || []).find((x) => x.host === s.host);
    if (!hs) return { kpis: D.card({ title: "Health score", body: empty(D, "This site has no health test yet.") }), problems: "", index: "" };
    const list = D.get(`health/sites/${hs.id}/audits`);
    const indexing = D.get(`health/sites/${hs.id}/indexing`);
    const ix = indexing.data;
    const notOnGoogle = ix && ix.on ? ix.not_indexed_count || 0 : null;
    const index = notOnGoogleCard(D, indexing);
    const w = D.wait(list, { what: "Health test" });
    if (w) return { kpis: `<section class="card cb-card dash-card"><div class="cb-body">${w}</div></section>`, problems: "", index };
    const audits = list.data?.audits || [];
    const done = audits.find((a) => !active(a));
    const opened = done ? D.get(`health/audits/${done.id}`) : null;
    const w2 = opened ? D.wait(opened, { what: "Health test" }) : "";
    if (w2) return { kpis: `<section class="card cb-card dash-card"><div class="cb-body">${w2}</div></section>`, problems: "", index };
    const d = opened?.data || null, a = d?.audit || null;
    const graded = audits.filter((x) => x.status === "complete" && x.score !== null).map((x) => x.score).reverse();
    let change = null, sub = "";
    if (a && a.score !== null && a.score !== undefined) {
      if (a.status !== "complete") sub = D.t("Partial test");
      else if (d.previous_score !== null && d.previous_score !== undefined) { change = a.score - d.previous_score; sub = `${D.t("since last test")}${d.previous_audit ? `, ${D.esc(D.UI.fmtDateOnly(d.previous_audit.created_at))}` : ""}`; }
      else sub = D.t("First test: nothing to compare yet.");
    } else sub = D.t(audits.some(active) && !a ? "First test running." : "No score yet. Press Refresh.");
    const checks = d?.checks || [];
    const x = { audit: a, score: a?.score ?? null, change, sub, graded, checks, siteProblems: (d?.site_problems || []).length, notOnGoogle };
    const all = window.OceanKP.healthTop(x);
    // Problems by type, the five that matter most (the same order: severity, then how many pages).
    const SEV = { crit: 0, warn: 1 };
    const five = checks.filter((c) => c.count > 0).sort((p, q) => (SEV[p.severity] ?? 2) - (SEV[q.severity] ?? 2) || q.count - p.count).slice(0, 5);
    const found = checks.filter((c) => c.count > 0).length;
    // healthTop's card head is <h2>, its meta, then </div>: "5 of n" and the "See all" go at the head's end.
    const extra = `${found > 5 ? `<span class="cb-meta dashb-of">${D.num(5)} ${D.t("of")} ${D.num(found)}</span>` : ""}${healthMore(D, "test")}`;
    const problems = window.OceanKP.healthTop({ ...x, checks: five }).problems.replace('</div><div class="cb-body">', `${extra}</div><div class="cb-body">`);
    return { kpis: all.kpis, problems, index };
  }

  function notOnGoogleCard(D, e) {
    const w = D.wait(e, { what: "Not on Google" });
    const more = healthMore(D, "test");
    const wrap = (body, meta = "") => `<section class="card cb-card dash-card dashb-index"><div class="cb-ch"><h2>${D.esc(D.t("Not on Google"))}</h2>${meta ? `<span class="cb-meta">${meta}</span>` : ""}${more}</div><div class="cb-body">${body}</div></section>`;
    if (w) return wrap(w);
    const ix = e.data || {};
    if (!ix.on) return wrap(empty(D, "Connect Search Console to see this."));
    if (!ix.pages) return wrap(empty(D, "No pages read yet."));
    const rows = (ix.not_indexed || []).map((p) => ({ label: `<a href="${D.esc(p.url)}" target="_blank" rel="noopener noreferrer" dir="auto">${D.esc(pathOf(p.url))}</a>`, sub: `<span dir="auto">${D.esc(p.coverage || D.t(p.state === "unknown" ? "Unknown to Google" : "Not indexed"))}</span>` }));
    const badges = `<div class="dashb-badges"><span class="dashb-badge${ix.not_indexed_count ? " warn" : ""}"><b>${D.num(ix.not_indexed_count || 0)}</b> ${D.esc(D.t("not on Google"))}</span><span class="dashb-badge"><b>${D.num(ix.indexed || 0)}</b> ${D.esc(D.t("on Google"))}</span>${ix.unchecked ? `<span class="dashb-badge"><b>${D.num(ix.unchecked)}</b> ${D.esc(D.t("still to check"))}</span>` : ""}</div>`;
    return wrap(`${badges}${D.top({ rows, empty: "Every page checked is on Google." })}`, ix.checked ? `${D.num(ix.checked)} ${D.esc(D.t("checked on Google"))}` : "");
  }

  const LC = [["broken", "Broken", "var(--cb-down)"], ["unverified", "Couldn't verify", "var(--cb-4)"], ["redirect", "Redirect chains", "var(--cb-3)"], ["slow", "Slow", "var(--cb-warn)"]];
  function linksBlock(D, s) {
    const more = healthMore(D, "links");
    const wrap = (body, meta = "") => `<section class="card cb-card dash-card dashb-lc"><div class="cb-ch"><h2>${D.esc(D.t("Link checker"))}</h2>${meta ? `<span class="cb-meta">${meta}</span>` : ""}${more}</div><div class="cb-body">${body}</div></section>`;
    const sites = D.get("links/sites");
    let w = D.wait(sites, { what: "Link checker" });
    if (w) return wrap(w);
    const ls = (sites.data?.sites || []).find((x) => x.host === s.host);
    if (!ls) return wrap(empty(D, "No link check yet."));
    const scans = D.get(`links/sites/${ls.id}/scans`);
    w = D.wait(scans, { what: "Link checker" });
    if (w) return wrap(w);
    const last = (scans.data?.scans || []).find((x) => !active(x));
    if (!last) return wrap(empty(D, (scans.data?.scans || []).length ? "The first check is running." : "No link check yet."));
    const scan = D.get(`links/scans/${last.id}`);
    w = D.wait(scan, { what: "Link checker" });
    if (w) return wrap(w);
    const counts = scan.data?.counts || {}, sc = scan.data?.scan || last;
    const total = LC.reduce((n, [id]) => n + (counts[id] || 0), 0);
    const bar = total ? `<div class="cb-stack dashb-lc-bar" aria-hidden="true">${LC.filter(([id]) => counts[id]).map(([id, , c]) => `<i style="flex:${counts[id]};background:${c}"></i>`).join("")}</div>` : "";
    const rows = `<ul class="cb-rows dashb-lc-rows">${LC.map(([id, word, c]) => `<li><i style="background:${c}"></i><span>${D.esc(D.t(word))}</span><b class="${id === "broken" && counts[id] ? "dashb-crit" : ""}">${D.num(counts[id] || 0)}</b></li>`).join("")}</ul>`;
    const meta = `${D.esc(D.UI.fmtDateOnly ? D.UI.fmtDateOnly(sc.created_at) : "")}${sc.links_checked !== undefined ? ` · ${D.num(sc.links_checked)} ${D.esc(D.t("links checked"))}` : ""}`;
    return wrap(`${total ? "" : `<p class="cb-s">${D.esc(D.t("No problem found in the last check."))}</p>`}${bar}${rows}`, meta);
  }

  function uptimeBlock(D) {
    const e = D.get("uptime/sites");
    const w = D.wait(e, { what: "Uptime" });
    if (w) return `<section class="card cb-card dash-card"><div class="cb-body">${w}</div></section>`;
    const picked = D.UI.siteHostPicked?.();
    const all = e.data?.sites || [];
    const shown = picked ? all.filter((x) => x.host === picked) : all;
    if (!shown.length) return D.card({ title: "Uptime", body: empty(D, "Uptime watches your own sites only.") });
    return window.OceanKP?.uptimeTop ? window.OceanKP.uptimeTop(shown) : "";
  }

  function siteHealth(D) {
    const s = D.site();
    const head = section(D, "Site health", { chip: D.siteChip(s), more: { route: "health", label: "Open Site health" } });
    if (!s.id) return `${head}${D.card({ title: "Site health", body: empty(D, "Add a site first.") })}`;
    const h = healthBlock(D, s);
    return `${head}${h.kpis}
      <div class="cb-grid cb-row2 dashb-row">${h.problems || ""}${h.index}</div>
      <div class="dashb-sub-row"><h3 class="dashb-sub">${D.esc(D.t("Uptime"))}</h3>${healthMore(D, "uptime")}</div>
      ${uptimeBlock(D)}
      <div class="cb-grid dashb-one">${linksBlock(D, s)}</div>`;
  }

  function siteMapBlock(D) {
    const s = D.site();
    // The map shows one site: on All sites its "Open the map" opens it on the site this block shows (as Competitors' tabs do).
    const open = s.picked || !s.host ? D.more({ route: "map", label: "Open the map" }) : `<button type="button" class="cb-more dash-more" data-dashb-go="map" data-dashb-site="${D.esc(s.host)}">${D.esc(D.t("Open the map"))}${D.icon("chevron-right")}</button>`;
    const head = section(D, "Site map", { chip: D.siteChip(s) }).replace(/<\/div>$/, `${open}</div>`);
    if (!s.id) return `${head}${D.card({ title: "Site map", body: empty(D, "Add a site first.") })}`;
    const e = D.get(`site-map?site_id=${s.id}&view=folders`);
    const w = D.wait(e, { what: "Site map" });
    if (w) return `${head}<section class="card cb-card dash-card"><div class="cb-body">${w}</div></section>`;
    const top = window.OceanKP?.siteMap ? window.OceanKP.siteMap(e.data) : "";
    return `${head}${top || D.card({ title: "Site map", body: empty(D, "No pages read yet.") })}`;
  }

  window.AreaDash.define("pages", (D) => {
    const blocks = [];
    if (D.can("pages")) blocks.push(pagesBlock(D));
    if (D.can("content")) blocks.push(contentBlock(D));
    if (D.can("health")) blocks.push(siteHealth(D));
    if (D.can("map")) blocks.push(siteMapBlock(D));
    return blocks.length ? blocks.join("") : `<section class="card"><div class="empty"><p>${D.esc(D.t("You don't have access to this section"))}</p></div></section>`;
  });

  /* ---- clicks: a card's own button opens the tab that holds it ---- */
  document.addEventListener("click", (e) => {
    const page = e.target instanceof Element ? e.target.closest(".dash-page") : null;
    if (!page) return;
    const hit = (sel) => e.target.closest(sel);
    let el;
    if ((el = hit("[data-dashb-go]"))) { e.preventDefault(); e.stopPropagation(); goTo(el.dataset.dashbGo, el.dataset.dashbSite ? { site: el.dataset.dashbSite } : {}); return; }
    // Pages' number cards and its "All n losing": the Pages tab with that filter (pages-view.js reads ?show=).
    if ((el = hit("[data-pg-filter]"))) { e.preventDefault(); e.stopPropagation(); goTo("pages", el.dataset.pgFilter ? { show: el.dataset.pgFilter } : {}); return; }
    if (hit("[data-okp-check], #ht-score-index-go")) { e.preventDefault(); e.stopPropagation(); goTo("health/test"); return; }
    // A keyword of Biggest moves: its panel on Positions.
    if ((el = hit("[data-kwr-open]"))) {
      e.preventDefault(); e.stopPropagation();
      const rows = window.SCREEN_DATA?.peek?.("rankings")?.rows || window.AreaDash.D.get("rankings").data?.rows || [];
      const row = rows.find((r) => String(r.id) === el.dataset.kwrOpen);
      if (row && window.KW?.open) window.KW.open({ keywordId: row.keyword_id, keyword: row.keyword, host: row.site });
      else window.UI.go("keywords");
      return;
    }
    // Check any keyword's and AI Overview watch's cards: their tab (the tab's own listener keeps the sort or filter chosen).
    const site = () => { const s = window.AreaDash.D.site(); return s.host && !s.picked ? s.host : null; };
    if (hit("[data-kc-sort]")) { goTo("competitors/check", site() ? { site: site() } : {}); return; }
    if (hit("[data-ca-filter]")) { goTo("competitors/ai", site() ? { site: site() } : {}); }
  }, true);
  window.addEventListener("resize", () => requestAnimationFrame(drawAiChart));

  /* ---- words ---- */
  window.FR = window.FR || {};
  Object.entries({
    Positions: "Positions", "All keywords": "Tous les mots-clés", "Open Positions": "Ouvrir Positions",
    "No keywords yet. Add the keywords to follow on Positions.": "Pas encore de mots-clés. Ajoutez ceux à suivre dans Positions.",
    "Check any keyword": "Vérifier un mot-clé", "AI Overview watch": "Suivi des aperçus IA", "Add a site first.": "Ajoutez d'abord un site.",
    "No keyword checked yet": "Aucun mot-clé vérifié pour l'instant", "Add keywords on Check any keyword.": "Ajoutez des mots-clés dans Vérifier un mot-clé.", "Add keywords": "Ajouter des mots-clés",
    "A competitor is above you": "Un concurrent est devant vous", "You lead on every keyword checked.": "Vous êtes devant sur chaque mot-clé vérifié.",
    You: "Vous", "You: not there": "Vous : absent", keyword: "mot-clé", keywords: "mots-clés",
    "No keyword checked yet. Add your keywords, then check them.": "Aucun mot-clé vérifié. Ajoutez vos mots-clés, puis vérifiez-les.",
    "Open AI Overview watch": "Ouvrir le suivi des aperçus IA", "Over time": "Dans le temps", "Share of keywords checked each day.": "Part des mots-clés vérifiés chaque jour.",
    Keywords: "Mots-clés", Pages: "Pages", "All pages": "Toutes les pages", Content: "Contenu", "All content": "Tout le contenu", "Every page we know of: from Search Console, Google Analytics and our page reader.": "Toutes les pages connues : Search Console, Google Analytics et notre lecteur de pages.", "Only pages Google Analytics saw in this period, so it counts fewer pages than above.": "Seulement les pages vues par Google Analytics sur la période, donc moins de pages qu'au-dessus.",
    "Pages show here once Search Console or Google Analytics sends data, or once the page reader has read your site.": "Les pages s'affichent ici dès que Search Console ou Google Analytics envoie des données, ou dès que le lecteur de pages a lu votre site.",
    "No data in this period.": "Aucune donnée sur cette période.", "Data through": "Données jusqu'au",
    "Site health": "Santé du site", "Open Site health": "Ouvrir Santé du site", "Health score": "Score de santé", "This site has no health test yet.": "Ce site n'a pas encore de test de santé.",
    "Health test": "Test de santé", "Partial test": "Test partiel", "since last test": "depuis le dernier test", "First test: nothing to compare yet.": "Premier test : rien à comparer.",
    "First test running.": "Premier test en cours.", "No score yet. Press Refresh.": "Pas encore de score. Appuyez sur Actualiser.", of: "sur",
    "Not on Google": "Absentes de Google", "not on Google": "absentes de Google", "on Google": "sur Google", "still to check": "à vérifier", checked: "vérifiées",
    "Connect Search Console to see this.": "Connectez Search Console pour voir ceci.", "No pages read yet.": "Aucune page lue pour l'instant.", "checked on Google": "vérifiées sur Google",
    "Every page checked is on Google.": "Chaque page vérifiée est sur Google.", "Unknown to Google": "Inconnue de Google", "Not indexed": "Non indexée",
    "Link checker": "Vérificateur de liens", "No link check yet.": "Pas encore de vérification des liens.", "The first check is running.": "La première vérification est en cours.",
    Broken: "Cassés", "Couldn't verify": "Non vérifiables", "Redirect chains": "Chaînes de redirections", Slow: "Lents", "links checked": "liens vérifiés",
    "No problem found in the last check.": "Aucun problème trouvé lors de la dernière vérification.",
    Uptime: "Disponibilité", "Uptime watches your own sites only.": "La disponibilité ne surveille que vos propres sites.",
    "Site map": "Plan du site", "Open the map": "Ouvrir le plan", "Keywords by ranking": "Mots-clés par position",
    "You don't have access to this section": "Vous n'avez pas accès à cette section", "That didn't load": "Échec du chargement",
  }).forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });
})();
