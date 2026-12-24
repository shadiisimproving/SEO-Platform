/* The new design (Cobalt, owner 2026-11-26) for the Keywords and Pages areas: Keywords (Positions), Pages, Content, Site map,
   Site health (Health test, Links checker, Uptime). Only acts when document.documentElement.dataset.brand === "ocean";
   with the old design every function here returns "" and every wrapper hands back the screen's own drawing untouched.

   What it draws is the answer first, in the spirit of Today (today-ocean.js, look-ocean.css's cb-* parts): a row of
   number cards, then one or two visual cards (a now-vs-before ladder, biggest moves, a split bar, bars per problem), then
   the screen's own table, restyled compact in look-ocean-keywords-pages.css. Every button, filter, link and table of
   the screens stays where it was; nothing here changes data. It reuses answers the screens already ask for, and asks
   one more only for the Keywords ladder (Search Console's positions now and four weeks before, the same call as Today).

   Called from the screens' own files (keywords-real.js, pages-view.js, site-map.js, health.js, uptime.js), each call
   gated there too; Content (screens-live.js) and the Links checker (mockup.js) are decorated from here. */
(() => {
  "use strict";
  const on = () => document.documentElement.dataset.brand === "ocean";
  const UI = () => window.UI;
  const t = (w) => UI().t(w);
  const esc = (s) => UI().esc(s);
  const num = (n) => UI().num(n);
  const dec = (n) => (UI().dec ? UI().dec(n) : String(n));
  const icon = (name, cls) => UI().icon(name, cls);
  const fr = () => UI().state.lang === "fr";
  const pctOf = (part, whole) => (whole ? Math.round((part / whole) * 100) : 0);
  const pct = (v) => `${num(Math.abs(v))}${fr() ? " %" : "%"}`;
  const day = (iso) => new Intl.DateTimeFormat(UI().locale(), { day: "numeric", month: "short" }).format(new Date(`${iso}T00:00:00`));
  const shift = (iso, by) => { const d = new Date(`${iso}T00:00:00Z`); d.setUTCDate(d.getUTCDate() + by); return d.toISOString().slice(0, 10); };
  const known = (v) => v !== null && v !== undefined;

  /* ---- small shared parts ---- */
  // A change pill: green up, red down, always with its arrow. unit "%" prints a percentage, "pos" a position (one decimal).
  function pill(value, unit = "") {
    if (!known(value)) return "";
    if (value === 0) return `<span class="cb-d cb-flat">±0</span>`;
    const up = value > 0, size = Math.abs(value);
    const shown = unit === "%" ? pct(value) : unit === "pos" ? dec(Math.round(size * 10) / 10) : num(size);
    return `<span class="cb-d ${up ? "cb-up" : "cb-down"}"><span class="sr">${t(up ? "Up" : "Down")} </span>${icon(up ? "arrow-up" : "arrow-down")}${shown}</span>`;
  }
  const share = (now, was = null) => `<span class="cb-share" aria-hidden="true"><i class="now" style="width:${Math.min(100, now)}%"></i>${was === null ? "" : `<i class="was" style="width:${Math.min(100, was)}%"></i>`}</span>`;
  // A number card. tag "button" with attrs turns it into one click (Pages' filters); value "—" for a blank, never 0.
  function kpi({ label, value, change = "", sub = "", extra = "", id = "", tag = "div", attrs = "", cls = "" }) {
    const type = tag === "button" ? ' type="button"' : "";
    return `<${tag}${type} class="card cb-kpi okp-kpi ${cls}"${id ? ` id="${id}"` : ""} ${attrs}><span class="cb-l">${label}</span><span class="cb-v"><b>${value}</b>${change}</span>${sub ? `<span class="cb-s">${sub}</span>` : ""}${extra}</${tag}>`;
  }
  const card = (id, title, body, more = "", meta = "") => `<section class="card cb-card okp-card"${id ? ` id="${id}"` : ""}><div class="cb-ch"><h2>${title}</h2>${meta ? `<span class="cb-meta">${meta}</span>` : ""}${more}</div><div class="cb-body">${body}</div></section>`;
  const SWATCH = ["var(--cb-1)", "var(--cb-2)", "var(--cb-3)", "var(--cb-4)", "var(--cb-5)", "var(--cb-6)"];
  // A split bar with its rows: [[label html, value]], the biggest first, the rest folded into "Other".
  function split(list, total, { unit = "", max = 5 } = {}) {
    const top = list.slice(0, max), rest = list.slice(max).reduce((s, [, v]) => s + v, 0);
    const rows = rest ? top.concat([[esc(t("Other")), rest]]) : top;
    return `<div class="cb-stack" aria-hidden="true">${rows.map(([, v], i) => `<i style="flex:${v};background:${SWATCH[i % SWATCH.length]}"></i>`).join("")}</div>
      <ul class="cb-rows">${rows.map(([name, v], i) => `<li><i style="background:${SWATCH[i % SWATCH.length]}"></i><span>${name}</span><b>${num(v)}${unit}</b><em>${pctOf(v, total)}%</em></li>`).join("")}</ul>`;
  }
  // Bars with the value at the end: [[label html, value, before|null, cls]]. Before draws as the pale hatched bar under it.
  function bars(list, { tip = null } = {}) {
    const max = Math.max(1, ...list.flatMap(([, v, b]) => [v || 0, b || 0]));
    return list.map(([name, v, before, cls = ""]) => `<div class="cb-prog okp-prog ${cls}"${tip ? ` title="${esc(tip(v, before))}"` : ""}><span>${name}</span><b>${known(v) ? num(v) : "—"}</b><span class="cb-bar"><i style="width:${pctOf(v || 0, max)}%"></i></span>${known(before) ? `<span class="cb-bar okp-was"><i style="width:${pctOf(before, max)}%"></i></span>` : ""}</div>`).join("");
  }
  const legend = (nowWord, wasWord) => `<div class="cb-legend cb-legend-under"><span><i></i>${esc(nowWord)}</span><span><i class="was"></i>${esc(wasWord)}</span></div>`;

  /* ================= Keywords ================= */
  const held = new Map(); // Search Console positions, per address, asked once
  function ask(path, redraw) {
    // Each screen that asked is told when the answer lands (Keywords, and the Keywords Dashboard tab since 2026-12-04).
    if (held.has(path)) { const known = held.get(path); if (known.data === undefined && !known.error) known.told.add(redraw); return known; }
    const entry = { data: undefined, error: null, told: new Set([redraw]) };
    held.set(path, entry);
    const tell = () => entry.told.forEach((f) => { try { f(); } catch (err) { console.error(err); } });
    window.COMP.api("GET", path).then((d) => { entry.data = d; tell(); }).catch((e) => { entry.error = e.message; tell(); });
    return entry;
  }
  ["seocc:sources-changed", "seocc:site-added", "keywords:changed"].forEach((name) => window.addEventListener(name, () => held.clear()));
  document.addEventListener("keywords:changed", () => held.clear());

  const RUNGS_GSC = [["Top 3", 0, 3.5], ["4 – 10", 3.5, 10.5], ["11 – 20", 10.5, 20.5], ["Lower", 20.5, Infinity]];
  const RUNGS_OURS = [["Top 3", 0, 3], ["4 – 10", 3, 10], ["11 – 20", 10, 20], ["Lower or not found", 20, Infinity]];
  let kwLast = null;

  /* Where the positions come from: Search Console on the Google tab when the ranking chosen is Search Console (the same
     rule as the Up / Down chips), our own checks otherwise. Each answer: [{ row, now, was }] with now/was a position,
     Infinity for "checked, not found", null for no reading. */
  function readings(c, redraw = kwFill) {
    if (c.gsc) {
      const through = String(c.through || "").slice(0, 10);
      if (!/^\d{4}-\d{2}-\d{2}$/.test(through)) return { state: "none" };
      const site = UI().siteIdPicked?.();
      const path = `rankings/positions?${site ? `site_id=${site}&` : ""}then=${shift(through, -28)}&to=${through}`;
      const e = ask(path, redraw);
      if (e.error) return { state: "error", error: e.error };
      if (!e.data) return { state: "loading" };
      const rows = e.data.rows || {};
      const list = c.all.map((row) => { const r = rows[`${row.site_id}:${row.keyword_id}`]; return { row, now: r ? r.now ?? null : null, was: r ? r.then ?? null : null }; });
      const span = Object.values(e.data.through || {})[0];
      return { state: "ok", list, nowWord: t("Week to {day}").replace("{day}", day(span?.now || through)), wasWord: t("Week to {day}").replace("{day}", day(span?.then || shift(through, -28))), source: "Search Console" };
    }
    const list = c.all.map((row) => {
      const v = row.engines[c.e] || {}, m = v.main;
      // Same rule as the Top 10 card: a position we aren't sure of (tools disagree, old check) sits on its own rung, not in Top 3.
      const unsure = m?.status === "ok" && Boolean(m.p) && "trust" in v && !v.trust;
      const now = unsure ? null : m?.status === "ok" ? (m.p || Infinity) : null;
      const was = known(v.was) ? v.was : v.move === "new" || v.move === "out" ? Infinity : null;
      return { row, now, was: v.move ? was : null, unsure };
    });
    return { state: "ok", list, nowWord: t("Last check"), wasWord: t("Check before"), source: "ours" };
  }

  function ladderCard(c, r) {
    let body;
    if (r.state === "loading") body = `<p class="cb-s">${t("Loading…")}</p>`;
    else if (r.state === "error") body = `<p class="cb-s">${esc(r.error)}</p>`;
    else if (r.state === "none") body = `<p class="cb-s">${t("No Search Console data yet.")}</p>`;
    else {
      const rungs = r.source === "ours" ? RUNGS_OURS : RUNGS_GSC;
      const count = (field, lo, hi) => r.list.filter((x) => known(x[field]) && x[field] > lo && x[field] <= hi).length;
      const counts = rungs.map(([label, lo, hi]) => [label, count("now", lo, hi), count("was", lo, hi)]);
      const unsure = r.list.filter((x) => x.unsure).length;
      if (unsure) counts.push(["Not sure", unsure, 0]);
      const max = Math.max(1, ...counts.flatMap(([, a, b]) => [a, b]));
      const compared = r.list.filter((x) => known(x.was)).length;
      body = !counts.some(([, a, b]) => a || b) ? `<p class="cb-s">${t("No positions yet. Press Refresh to check them.")}</p>`
        : `<div class="cb-ladder">${counts.map(([label, now, then]) => `<div class="cb-rung" role="img" aria-label="${esc(`${t(label)}: ${num(now)}, ${t("was")} ${compared ? num(then) : "—"}`)}"><span>${t(label)}</span><span class="cb-pair"><i class="now" style="width:${pctOf(now, max)}%"></i>${compared ? `<i class="was" style="width:${pctOf(then, max)}%"></i>` : ""}</span><b>${num(now)}<small>${compared ? `${t("was")} ${num(then)}` : "—"}</small></b></div>`).join("")}</div>
        ${legend(r.nowWord, r.wasWord)}`;
    }
    // The title names its source: on All sites the ladder counts our checks, on one site Search Console's average (expert test
    // 2026-12-05, M7: one title, two sources).
    const title = `${t("Keyword positions")} <span class="okp-l-sub">· ${esc(t(r.source === "Search Console" ? "Search Console" : "our checks"))}</span>`;
    return card("okp-ladder", title, body);
  }

  const MIN_IMPRESSIONS = 20; // a Search Console move on fewer impressions in 28 days is noise, not news
  function movesCard(c, r) {
    let body;
    if (r.state === "loading") body = `<p class="cb-s">${t("Loading…")}</p>`;
    else if (r.state !== "ok") body = `<p class="cb-s">${r.error ? esc(r.error) : t("No Search Console data yet.")}</p>`;
    else {
      const place = (p) => (p === Infinity ? `&gt;${num(10)}` : r.source === "ours" ? num(p) : dec(Math.round(p * 10) / 10));
      const moved = r.list.filter((x) => known(x.now) && known(x.was) && !(x.now === Infinity && x.was === Infinity))
        .map((x) => ({ ...x, by: (x.was === Infinity ? 101 : x.was) - (x.now === Infinity ? 101 : x.now) }))
        .filter((x) => Math.abs(x.by) >= (r.source === "ours" ? 1 : 0.5))
        // Search Console's average position jumps around on a keyword seen a few times (23 → 1 on 4 impressions): only keywords
        // seen at least MIN_IMPRESSIONS times in 28 days can lead Biggest moves (SEO-expert test 2026-12-05).
        .filter((x) => r.source === "ours" || (x.row.impressions ?? 0) >= MIN_IMPRESSIONS);
      const ups = moved.filter((x) => x.by > 0).sort((a, b) => b.by - a.by).slice(0, 4);
      const downs = moved.filter((x) => x.by < 0).sort((a, b) => a.by - b.by).slice(0, 3);
      const row = (x) => {
        const p = x.now === Infinity || x.was === Infinity ? `<span class="cb-d ${x.by > 0 ? "cb-up" : "cb-down"}">${icon(x.by > 0 ? "arrow-up" : "arrow-down")}${t(x.by > 0 ? "New" : "Lost")}</span>` : pill(x.by, r.source === "ours" ? "" : "pos");
        const host = UI().state.site === "all" ? `<span class="okp-host" dir="auto">${esc(x.row.site)}</span>` : "";
        const seen = r.source !== "ours" && known(x.row.impressions) ? `<span class="okp-host" data-tip="${esc(t("Search Console impressions, last 28 days. Exact volume isn't available for free."))}">${num(x.row.impressions)} ${t("impr.")}</span>` : "";
        return `<li><span class="cb-pg"><button type="button" class="kw okp-kw" data-kwr-open="${esc(x.row.id)}" dir="auto">${esc(x.row.keyword)}</button>${host}${seen}</span><span class="cb-pp">${place(x.was)} → <b>${place(x.now)}</b></span>${p}</li>`;
      };
      const list = (xs) => `<ul class="cb-pages okp-moves">${xs.map(row).join("")}</ul>`;
      body = !ups.length && !downs.length ? `<p class="cb-s">${t("No keyword moved since the period before.")}</p>`
        : `${ups.length ? list(ups) : `<p class="cb-s">${t("Nothing went up.")}</p>`}${downs.length ? `<h3 class="cb-sub">${t("Going down")}</h3>${list(downs)}` : ""}`;
    }
    return card("okp-moves", t("Biggest moves"), body);
  }

  /* The four number cards, as the Keywords Dashboard tab shows them (dash-keywords-pages.js).
     c = { all, e, engine, good, moved, gsc, through, engineName, brand } from keywords-real.js. */
  function kwCards(c) {
    const n = c.all.length, ranked = c.all.filter((r) => c.good(r)).length, cited = c.all.filter((r) => r.ai?.state === "cited").length;
    // Top 10 counts only positions the app is sure of (rankings.trust_of): the main tool's fresh check, two tools agreeing,
    // or Search Console roughly agreeing. The rest are said beside it, never hidden (SEO-expert test C2, 2026-12-05).
    const sure = c.sure || c.good, top10 = c.all.filter((r) => sure(r) && sure(r) <= 10).length;
    const unsure = c.all.filter((r) => c.good(r) && c.good(r) <= 10).length - top10;
    const rule = c.sure ? `<span class="okp-rule" data-tip="${esc(t("Counted only when sure: the main tool's check is under 14 days old, two tools agree, or Search Console's average is within 5 places."))}">${t("only when sure")}${unsure > 0 ? ` · ${esc(t("{n} not sure").replace("{n}", num(unsure)))}` : ""}</span>` : "";
    // How old the numbers are, on the cards themselves, not only in the table (Fable expert test C2).
    const fresh = c.checkedAgo ? `<span class="okp-age${c.checkedOld ? " okp-age-old" : ""}">${esc(c.checkedAgo)}</span>` : "";
    const google = c.engine === "google" || c.engine === "all";
    return `<section class="cb-grid cb-kpis okp-kpis" id="kw-tiles">
      ${kpi({ id: "kw-tracked", label: t("Tracked"), value: num(n), sub: UI().siteHostPicked?.() ? `${t("keywords on")} ${esc(UI().siteHostPicked())}` : `${t("keywords on")} ${num(new Set(c.all.map((r) => r.site)).size)} ${t("sites")}` })}
      ${kpi({ id: "kw-ranked", label: t("Ranked"), value: num(ranked), sub: `${t("of")} ${num(n)} · ${c.brand(c.engineName)}${fresh ? ` · ${fresh}` : ""}`, extra: share(pctOf(ranked, n)) })}
      ${kpi({ id: "kw-top10", label: `${t("Top 10")} <span class="okp-l-sub">· ${t(c.engine === "all" ? "Google only" : "our checks")}</span>`, value: num(top10), change: c.moved.compared && c.moved.change ? pill(c.moved.change) : "", sub: [c.moved.compared ? `${num(c.moved.compared)} ${t("compared")}` : `${t("of")} ${num(n)}`, rule].filter(Boolean).join(" · "), extra: share(pctOf(top10, n)) })}
      ${google ? kpi({ id: "kw-cited", label: `${t("Cited by AI")}${c.engine === "all" ? ` <span class="okp-l-sub">· ${t("Google only")}</span>` : ""}`, value: num(cited), sub: `${t("of")} ${num(n)}`, extra: share(pctOf(cited, n)) }) : ""}
    </section>`;
  }

  /* The Keywords screen's top (2026-12-24): one line, then the table. The line says only what the chips under it don't
     (they count All, Top 3, Top 10, Cited by AI): how many are ranked and how fresh, how Top 10 moved, and which positions
     Top 3 / Top 10 count. The ladder, the biggest moves and Keywords by ranking open with its button, one click away, and
     the choice is kept in this browser. c.chips false (Queries has no chips): the line says those counts itself.
     c.more: the Keywords by ranking card, drawn by rank-trends.js. */
  const MORE_KEY = "seocc-kw-charts";
  // Today's "Keywords by ranking" line leads to that card: it arrives with the charts open, whatever was kept.
  let moreAsked = false;
  document.addEventListener("click", (e) => { if (e.target instanceof Element && e.target.closest('[data-go="keywords-dash"], a[href^="#keywords-dash"]')) moreAsked = true; }, true);
  const moreOpen = () => { if (moreAsked) return true; try { return localStorage.getItem(MORE_KEY) === "1"; } catch { return false; } };
  const moreWord = (open) => t(open ? "Hide charts and moves" : "Charts and moves");
  function keywords(c) {
    if (!on()) return "";
    kwLast = c;
    const n = c.all.length, ranked = c.all.filter((r) => c.good(r)).length;
    const sure = c.sure || c.good, top10 = c.all.filter((r) => sure(r) && sure(r) <= 10).length;
    const unsure = c.all.filter((r) => c.good(r) && c.good(r) <= 10).length - top10;
    const google = c.engine === "google" || c.engine === "all";
    const fresh = c.checkedAgo ? `<span class="okp-age${c.checkedOld ? " okp-age-old" : ""}">${esc(c.checkedAgo)}</span>` : "";
    const stat = (id, body) => `<span class="okp-stat" id="${id}">${body}</span>`;
    const [before, after = ""] = t("{n} ranked on {engine}").split("{engine}");
    const parts = [];
    if (!c.chips) parts.push(stat("kw-tracked", `<b>${num(n)}</b> ${t("tracked")}`));
    parts.push(stat("kw-ranked", `${esc(before).replace("{n}", `<b>${num(ranked)}</b>`)}${c.brand(c.engineName)}${esc(after)}${fresh ? ` · ${fresh}` : ""}`));
    if (!c.chips || c.moved.compared) parts.push(stat("kw-top10", `${t("Top 10")}${c.chips ? "" : ` <b>${num(top10)}</b>`}${c.moved.compared ? ` ${pill(c.moved.change)} <span class="okp-stat-s">${num(c.moved.compared)} ${t("compared")}</span>` : ""}`));
    if (!c.chips && google) parts.push(stat("kw-cited", `${t("Cited by AI")} <b>${num(c.all.filter((r) => r.ai?.state === "cited").length)}</b>`));
    // Which positions Top 3 and Top 10 count, said once for the chips: our own checks, never Search Console's average
    // (Today's Keywords on page 1), so nobody reads the two as one number.
    const ruleTip = `${t("Counted only when sure: the main tool's check is under 14 days old, two tools agree, or Search Console's average is within 5 places.")} ${t("Today's Keywords on page 1 is another measure: Search Console's average position over 28 days.")}`;
    if (c.sure) parts.push(`<span class="okp-stat okp-rule" id="kw-rule" tabindex="0" data-tip="${esc(ruleTip)}">${t("Top 3 and Top 10:")} ${t(c.engine === "all" ? "Google only" : "our checks")}, ${t("only when sure")}${unsure > 0 ? ` · ${esc(t("{n} not sure").replace("{n}", num(unsure)))}` : ""}${icon("info")}</span>`);
    const open = moreOpen();
    const button = `<button type="button" class="btn btn-small okp-more-btn" id="okp-more-btn" aria-expanded="${open}" aria-controls="okp-more">${icon("trending-up")}<span>${moreWord(open)}</span>${icon("chevron-down", "okp-chev")}</button>`;
    const r = readings(c);
    return `<section class="card okp-strip" id="kw-tiles" aria-label="${esc(t("Summary"))}"><div class="okp-stats"><div class="okp-stats-in">${parts.join("")}</div></div>${button}</section>
      <div class="okp-more" id="okp-more"${open ? "" : " hidden"}><div class="cb-grid okp-row2" id="okp-kw-row">${ladderCard(c, r)}${movesCard(c, r)}</div>${c.more || ""}</div>`;
  }
  /* The Keywords Dashboard tab (dash-keywords-pages.js): the four cards, ladder and biggest moves, each on its own. */
  function keywordsDash(c, redraw) {
    if (!on()) return null;
    const r = readings(c, redraw);
    return { kpis: kwCards(c), ladder: ladderCard(c, r), moves: movesCard(c, r) };
  }
  function kwFill() {
    if (!kwLast || !on() || UI().state.route !== "keywords") return;
    const box = document.getElementById("okp-kw-row");
    if (!box) return;
    const r = readings(kwLast);
    box.replaceChildren(UI().fragment(`${ladderCard(kwLast, r)}${movesCard(kwLast, r)}`));
  }

  /* ================= Pages ================= */
  const thumb = (url, image) => (window.PageThumb ? window.PageThumb.html(url, { image: image || null, size: 32 }) : "");
  const pageLine = (r) => `<span class="cb-pg okp-pg">${thumb(r.url, r.image)}<span class="okp-pg-t">${window.PageLink ? window.PageLink.html(r.url, { text: r.title || r.path, cls: "okp-pg-link" }) : esc(r.title || r.path)}<span class="okp-path" dir="auto">${esc(UI().siteIdPicked?.() ? r.path : `${r.host}${r.path}`)}</span></span></span>`;
  /* No comparison: say why, and open the comparison picker from here (owner, 2026-11-26). */
  const noCompare = () => {
    const off = UI().range?.get?.().compare === "none";
    return `<div class="okp-nocmp"><p class="cb-s">${t(off ? "No comparison chosen." : "No page data stored for the period before.")}</p><button type="button" class="btn btn-small" data-open-compare>${icon("calendar-days")}${t("Choose a period to compare")}</button></div>`;
  };
  /* The tip on Your pages: what it counts, then every other count of pages the app shows, so 178, 172, 177, 171 and 522
     read side by side instead of looking like one number gone wrong (expert test 2026-12-05, M7). */
  function pagesTip(src) {
    const parts = [t("Every page found by Search Console, Google Analytics or our page reader, one row per address.")];
    const line = (n, words) => (known(n) ? t(words).replace("{n}", num(n)) : "");
    if (src) {
      parts.push(...[line(src.reader, "Our page reader read {n}."), line(src.health, "The last health test read {n}."), line(src.sitemap, "Your sitemap lists {n}."),
        line(src.on_google, "{n} were checked on Google."), line(src.gsc, "Search Console showed {n} addresses (each spelling apart).")].filter(Boolean));
    }
    return UI().tip(parts.join(" "));
  }
  /* d = the /api/site-pages answer, counts = the filters' counts, filter = the one on. */
  function pages(d, counts, filter) {
    if (!on() || !d?.pages?.length) return "";
    const rows = d.pages, compare = Boolean(d.compared);
    const clicks = rows.reduce((s, r) => s + (r.clicks || 0), 0);
    const before = compare ? rows.reduce((s, r) => s + (known(r.clicks_before) ? r.clicks_before : 0), 0) : null;
    const change = compare && before ? Math.round(((clicks - before) / before) * 100) : null;
    // Search Console's per-page rows can start after the period does: this total then counts fewer days than Search's
    // whole-site clicks, so the card says from when (phone app check, 2026-12-04).
    const pageFrom = d.gsc_window?.rows_from?.page, late = pageFrom && d.gsc_window?.from && pageFrom > d.gsc_window.from ? pageFrom : null;
    const go = (id) => `data-pg-filter="${id}" aria-pressed="${filter === id}"`;
    const kpis = `<div class="cb-grid cb-kpis okp-kpis okp-pg-kpis">
      ${kpi({ tag: "button", attrs: go(""), label: `${t("Your pages")}${pagesTip(d.summary?.sources)}`, value: num(counts[""]), sub: `<b>${num(counts.clicks)}</b> ${t("get clicks")}`, extra: share(pctOf(counts.clicks, counts[""])) })}
      ${kpi({ label: t("Google clicks"), value: num(clicks), change: pill(change, "%"), sub: compare && before !== null ? `${t("was")} <b>${num(before)}</b>` : late ? esc(t("Since {day}").replace("{day}", UI().fmtDay ? UI().fmtDay(late, { day: "numeric", month: "short" }) : late)) : t("No earlier period") })}
      ${compare ? kpi({ tag: "button", attrs: go("losing"), cls: counts.losing ? "okp-warn" : "", label: t("Losing clicks"), value: num(counts.losing), sub: `${t("of")} ${num(counts.clicks)} ${t("with clicks")}` }) : kpi({ tag: "button", attrs: go("noclicks"), label: t("No clicks"), value: num(counts.noclicks), sub: `${t("of")} ${num(counts[""])}` })}
      ${kpi({ tag: "button", attrs: go("noindex"), cls: counts.noindex ? "okp-warn" : "", label: t("Not indexed"), value: num(counts.noindex), sub: `${num(counts.tasks)} ${t(counts.tasks === 1 ? "open task" : "open tasks")} · ${num(counts.links)} ${t("with backlinks")}` })}
    </div>`;
    const top = [...rows].filter((r) => r.clicks).sort((a, b) => b.clicks - a.clicks).slice(0, 6);
    const topCard = card("", t("Where the clicks go"), top.length ? `${bars(top.map((r) => [pageLine(r), r.clicks, compare ? r.clicks_before ?? null : null]), { tip: (v, b) => (known(b) ? `${num(b)} → ${num(v)}` : num(v)) })}${compare ? legend(t("This period"), t("Period before")) : ""}` : `<p class="cb-s">${t("No clicks in this period.")}</p>`, "", t("Google clicks"));
    const moving = rows.filter((r) => known(r.change) && r.change !== 0);
    const row = (r) => `<li>${pageLine(r)}<span class="cb-pp">${num(r.clicks_before)} → <b>${num(r.clicks || 0)}</b></span>${pill(r.change)}</li>`;
    const ups = moving.filter((r) => r.change > 0).sort((a, b) => b.change - a.change).slice(0, 5);
    const downs = moving.filter((r) => r.change < 0).sort((a, b) => a.change - b.change).slice(0, 5);
    const upCard = card("", t("Gaining clicks"), ups.length ? `<ul class="cb-pages">${ups.map(row).join("")}</ul>` : (compare ? `<p class="cb-s">${t("No page gained clicks.")}</p>` : noCompare()));
    const downCard = card("", t("Losing clicks"), downs.length ? `<ul class="cb-pages">${downs.map(row).join("")}</ul>` : (compare ? `<p class="cb-s">${t("No page lost clicks.")}</p>` : noCompare()), compare && counts.losing > 5 ? `<button type="button" class="cb-more" data-pg-filter="losing">${t("All")} ${num(counts.losing)}${icon("chevron-right")}</button>` : "");
    return `${kpis}<div class="cb-grid cb-row3 okp-row3">${topCard}${upCard}${downCard}</div>`;
  }

  /* ================= Content (drawn by screens-live.js: decorated here) ================= */
  function contentTop(d) {
    const rows = (d.pages || []).filter((r) => !r.unknown);
    if (!rows.length) return "";
    const sum = (k) => rows.reduce((s, r) => s + (r[k] || 0), 0);
    const has = (k) => rows.some((r) => known(r[k]));
    const leadsWord = window.GA4W?.word?.("Leads", d) || "Leads";
    const v = (k) => (has(k) ? num(Math.round(sum(k))) : "—");
    const visits = sum("sessions");
    const kpis = `<div class="cb-grid cb-kpis okp-kpis">
      ${kpi({ label: `${t("Pages in Analytics")}${UI().tip("Pages Google Analytics saw in this period. Pages it didn't see aren't counted, so there are fewer here than in Your pages.")}`, value: num(d.total_pages || rows.length), sub: rows.some((r) => r.sessions !== null && r.sessions !== undefined) ? `${t("in this period")} · <b>${num(rows.filter((r) => r.sessions).length)}</b> ${t("with visits")}` : t("in this period"), extra: share(pctOf(rows.filter((r) => r.sessions).length, d.total_pages || rows.length)) })}
      ${kpi({ label: t("Visits"), value: v("sessions"), sub: esc(t("Google Analytics")) })}
      ${kpi({ label: esc(t(leadsWord)), value: v("leads"), sub: has("leads") && visits ? `${dec(Math.round((sum("leads") / visits) * 1000) / 10)}${fr() ? " %" : "%"} ${t("of visits")}` : "" })}
      ${kpi({ label: t("Google clicks"), value: v("clicks"), sub: esc(t("Search Console")) })}
    </div>`;
    const types = new Map();
    rows.forEach((r) => { const k = t(r.category || "Other"); types.set(k, (types.get(k) || 0) + (r.sessions || 0)); });
    const typeList = [...types.entries()].filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]).map(([k, n]) => [esc(k), n]);
    const typeCard = card("", t("Visits by page type"), typeList.length ? `<div class="cb-big cb-big-sm"><b>${num(visits)}</b><span>${t("visits")}</span></div>${split(typeList, visits)}` : `<p class="cb-s">${t("No visits in this period.")}</p>`);
    const host = (r) => r.host || UI().siteHostPicked?.() || "";
    const line = (r) => `<span class="cb-pg okp-pg">${thumb(`https://${host(r)}${r.path}`)}<span class="okp-pg-t">${window.PageLink ? window.PageLink.html(r.path, { host: host(r), cls: "okp-pg-link" }) : esc(r.path)}</span></span>`;
    const topVisits = [...rows].filter((r) => r.sessions).sort((a, b) => b.sessions - a.sessions).slice(0, 6);
    const topCard = card("", t("Most visited pages"), topVisits.length ? bars(topVisits.map((r) => [line(r), r.sessions])) : `<p class="cb-s">${t("No visits in this period.")}</p>`, "", t("visits"));
    const topLeads = [...rows].filter((r) => r.leads).sort((a, b) => b.leads - a.leads).slice(0, 6);
    const leadCard = card("", t("Pages that bring {leads}").replace("{leads}", t(leadsWord).toLowerCase()), topLeads.length ? bars(topLeads.map((r) => [line(r), Math.round(r.leads)])) : `<p class="cb-s">${t("None in this period.")}</p>`);
    return `<div class="okp-content-top">${kpis}<div class="cb-grid cb-row3 okp-row3">${typeCard}${topCard}${leadCard}</div></div>`;
  }
  function wrapContent() {
    const screen = window.SCREENS?.content;
    if (!screen || screen.okpWrapped) return;
    const draw = screen.page;
    screen.okpWrapped = true;
    screen.page = function page() {
      const html = draw.apply(this, arguments);
      if (!on()) return html;
      try {
        const simple = Boolean(UI().simple?.());
        const entry = window.LV?.load?.("metrics/content", simple ? "&include=clarity,speed,clarity_reports" : "");
        if (!entry?.data?.pages?.length) return html;
        const box = document.createElement("div");
        box.append(UI().fragment(html));
        const content = box.querySelector(".content");
        if (!content) return html;
        const tabs = content.querySelector(":scope > .page-tabs");
        if (tabs && !tabs.querySelector('[data-lv-ptab="content:pages"][aria-selected="true"]')) return html; // only on All pages
        const top = UI().fragment(contentTop(entry.data));
        if (tabs) tabs.after(top); else content.prepend(top);
        content.classList.add("okp-content");
        return box.innerHTML;
      } catch (err) { console.error(err); return html; }
    };
  }

  /* ================= Site map ================= */
  // d = the folders answer of the map on show. Pages, where they sit (a split bar by top folder), comments, links read.
  function siteMap(d) {
    if (!on() || !d?.boxes?.length) return "";
    const kids = d.boxes.filter((b) => b.parent === 0 && b.kind !== "page");
    const loose = d.boxes.filter((b) => b.parent === 0 && b.kind === "page").length;
    const list = kids.map((b) => [esc(t(b.kind === "group" ? "Pages with no folder" : b.label)), b.pages || 0]).concat(loose ? [[esc(t("Pages with no folder")), loose]] : []).filter(([, n]) => n > 0).sort((a, b) => b[1] - a[1]);
    // The map's top box (the home page) is one of the Pages counted: its own row, so the rows add up to Pages.
    const rest = (d.pages || 0) - list.reduce((s, [, n]) => s + n, 0);
    if (rest > 0) list.push([esc(t(rest === 1 && d.boxes.some((b) => b.kind === "home") ? "Home page" : "Other pages")), rest]);
    const notes = d.boxes.reduce((s, b) => s + (b.notes || 0), 0);
    const total = list.reduce((s, [, n]) => s + n, 0);
    const read = d.links || { read: 0, of: 0 };
    const kpis = `<div class="cb-grid okp-sm-row">
      ${kpi({ label: `${t("Pages in the map")}${UI().tip("Pages our page reader has read on this site. The health test reads the site at another time, so its count can differ by a few pages.")}`, value: num(d.pages), sub: ((n) => `${num(n)} ${t(n === 1 || (fr() && n === 0) ? "folder" : "folders")}`)(kids.filter((b) => b.kind === "folder").length) })}
      ${kpi({ label: t("Links read"), value: `${num(read.read)}<small class="okp-of"> / ${num(read.of)}</small>`, sub: t(read.read >= read.of ? "Every page read" : "The rest fill in as the reader passes"), extra: share(pctOf(read.read, read.of)) })}
      ${kpi({ label: t("Comments"), value: notes ? num(notes) : "—", sub: t("on pages and folders") })}
      <section class="card cb-card okp-card okp-sm-split"><div class="cb-ch"><h2>${t("Where the pages sit")}</h2></div><div class="cb-body">${total ? split(list, total, { max: 4 }) : `<p class="cb-s">—</p>`}</div></section>
    </div>`;
    return kpis;
  }

  /* ================= Site health: Health test ================= */
  const SEV_ORDER = { crit: 0, warn: 1, info: 2 };
  const SEV_WORD = { crit: "Critical", warn: "Warning", info: "Info" };
  /* x = { audit, score, change, graded, checks, problems, notOnGoogle, indexHtml } from health.js. */
  function healthTop(x) {
    if (!on()) return "";
    const a = x.audit;
    // The score over the last tests, in the one chart look (cb-chart.js): a smooth line, no bars.
    const mini = x.graded.length >= 2 && window.CBChart ? `<span class="cb-mini-area">${window.CBChart.mini(x.graded, [], { fit: true })}</span>` : "";
    const score = kpi({ label: t("Health score"), value: known(x.score) ? `<span id="ht-score">${num(x.score)}</span><small class="okp-of"> /100</small>` : "—", change: known(x.change) ? pill(x.change) : "", sub: x.sub || "", extra: mini, cls: "okp-score" });
    const found = (x.checks || []).filter((c) => c.count > 0);
    const crit = found.filter((c) => c.severity === "crit").length, warn = found.filter((c) => c.severity === "warn").length;
    const kpis = `<div class="cb-grid cb-kpis okp-kpis">
      ${score}
      ${kpi({ label: t("Pages tested"), value: a ? num(a.pages_read || 0) : "—", sub: a ? `${esc(UI().fmtDateOnly(a.finished_at || a.created_at))}${known(a.pages_seen) ? ` · ${num(a.pages_seen)} ${t("checked")}` : ""}${UI().tip ? UI().tip("Every address the test opened on your site, redirects and error pages included. Checked: the distinct pages it judged, each once. Not on Google comes from Search Console, which counts the pages it knows, so the numbers can differ.") : ""}` : "" })}
      ${kpi({ label: t("Problems"), value: num(found.length + (x.siteProblems || 0)), sub: found.length || x.siteProblems ? [x.siteProblems ? `<b class="okp-crit">${num(x.siteProblems)} ${t("whole-site")}</b>` : "", crit ? `<b class="okp-crit">${num(crit)} ${fr() && crit > 1 ? "critiques" : t("critical")}</b>` : "", warn ? `<b class="okp-warn-t">${num(warn)} ${t(warn === 1 ? "warning" : "warnings")}</b>` : ""].filter(Boolean).join(" · ") || `${num(found.length)} ${t("to look at")}` : t("None found") })}
      ${kpi({ label: t("Not on Google"), value: known(x.notOnGoogle) ? num(x.notOnGoogle) : "—", sub: x.notOnGoogle ? `<button type="button" class="link-btn" id="ht-score-index-go">${t("See them")}</button>` : known(x.notOnGoogle) ? t("Every page checked is on Google") : t("Not checked"), cls: x.notOnGoogle ? "okp-warn" : "" })}
    </div>`;
    const sorted = [...found].sort((p, q) => SEV_ORDER[p.severity === "crit" ? "crit" : p.severity === "warn" ? "warn" : "info"] - SEV_ORDER[q.severity === "crit" ? "crit" : q.severity === "warn" ? "warn" : "info"] || q.count - p.count);
    const max = Math.max(1, ...sorted.map((c) => c.count));
    const rows = sorted.map((c) => {
      const sev = c.severity === "crit" ? "crit" : c.severity === "warn" ? "warn" : "info";
      return `<button type="button" class="okp-pb okp-sev-${sev}" data-okp-check="${esc(c.code)}"><span class="okp-pb-t">${esc(t(c.meaning))}</span><span class="okp-pb-sev">${icon(sev === "crit" ? "octagon-alert" : sev === "warn" ? "triangle-alert" : "info")}${t(SEV_WORD[sev])}</span><b>${num(c.count)}</b><span class="cb-bar"><i style="width:${pctOf(c.count, max)}%"></i></span></button>`;
    }).join("");
    const problems = card("okp-ht-bars", t("Problems by type"), rows || `<p class="cb-s">${t("No problems found.")}</p>`, "", found.length ? `${t("pages with each problem")}` : "");
    return { kpis, problems };
  }

  /* ================= Site health: Uptime ================= */
  function uptimeTop(sites) {
    if (!on() || !sites?.length) return "";
    const upN = sites.filter((s) => s.state === "up").length, downN = sites.filter((s) => s.state === "down").length;
    const outages = sites.reduce((s, x) => s + (x.incidents?.length || 0), 0);
    // Every check of every site counted once, and never rounded up to 100% when a check failed ("100% · 1 outage").
    let ups = 0, downs = 0;
    sites.filter((s) => known(s.uptime_percent)).forEach((s) => (s.days || []).forEach((d) => { ups += d.up || 0; downs += d.down || 0; }));
    let avg = ups + downs ? Math.round((ups * 1000) / (ups + downs)) / 10 : null;
    if (avg !== null && downs > 0 && avg >= 100) avg = Math.min(99.99, Math.floor((ups * 10000) / (ups + downs)) / 100);
    const soonest = (key) => sites.map((s) => s[key]).filter((e) => e?.expires).sort((a, b) => a.expires.localeCompare(b.expires))[0];
    const cert = soonest("certificate"), dom = soonest("domain");
    const daysTo = (iso) => Math.round((new Date(`${iso.slice(0, 10)}T00:00:00Z`) - Date.now()) / 86400000);
    const expiry = (e) => (e ? `${t("in")} ${num(daysTo(e.expires))} ${t("days")}` : t("Unknown"));
    const sevCls = (e) => (e?.state === "expired" ? "okp-crit-card" : e?.state === "expiring" ? "okp-warn" : "");
    const days = sites.length === 1 ? sites[0].days || [] : [];
    const strip = days.length ? `<span class="okp-up-mini" aria-hidden="true">${days.map((d) => `<i class="${d.state === "up" ? "up" : d.state === "down" ? "down" : ""}"></i>`).join("")}</span>` : "";
    return `<div class="cb-grid cb-kpis okp-kpis okp-up-kpis">
      ${kpi({ label: t(sites.length === 1 ? "Status" : "Sites online"), value: sites.length === 1 ? `<span class="okp-word">${t(upN ? "Online" : downN ? "Offline" : "Unknown")}</span>` : `${num(upN)}<small class="okp-of"> / ${num(sites.length)}</small>`, sub: sites.length === 1 ? (sites[0].last_checked_at ? `${t("Last check")} ${esc(UI().fmtStamp(sites[0].last_checked_at))}` : t("Not checked")) : downN ? `<b class="okp-crit">${num(downN)} ${t("offline")}</b>` : sites.length - upN ? `${num(sites.length - upN)} ${t("unknown")}` : t("All answering"), cls: downN ? "okp-crit-card" : "" })}
      ${kpi({ label: t("Online, last 30 days"), value: known(avg) ? `${dec(avg)}${fr() ? " %" : "%"}` : "—", sub: `${num(outages)} ${t(outages === 1 ? "outage" : "outages")}`, extra: strip })}
      ${kpi({ label: t("Security certificate"), value: cert ? `<span class="okp-word">${esc(UI().fmtDateOnly(cert.expires))}</span>` : "—", sub: expiry(cert), cls: sevCls(cert) })}
      ${kpi({ label: t("Domain name"), value: dom ? `<span class="okp-word">${esc(UI().fmtDateOnly(dom.expires))}</span>` : "—", sub: expiry(dom), cls: sevCls(dom) })}
    </div>`;
  }

  /* ================= Site health: Links checker (drawn by mockup.js: decorated here) ================= */
  // Its four counts become number cards; one split bar under them says how the problems divide.
  function decorateLinks() {
    if (!on() || UI()?.state?.route !== "health") return;
    const tiles = document.querySelector("#page .lc-tiles");
    if (!tiles || tiles.dataset.okp) return;
    tiles.dataset.okp = "1";
    const items = [...tiles.querySelectorAll(".lc-jump")].map((a) => [a.querySelector(".lab")?.textContent || "", Number((a.querySelector(".fig")?.textContent || "0").replace(/[^\d]/g, "")) || 0, a.dataset.lcJump]);
    const total = items.reduce((s, [, n]) => s + n, 0);
    const COLORS = { broken: "var(--cb-down)", unverified: "var(--cb-4)", redirect: "var(--cb-3)", slow: "var(--cb-warn)" };
    const bar = total ? `<div class="okp-lc-split" aria-hidden="true"><div class="cb-stack">${items.filter(([, n]) => n).map(([, n, id]) => `<i style="flex:${n};background:${COLORS[id] || "var(--cb-5)"}"></i>`).join("")}</div></div>` : "";
    tiles.querySelectorAll(".lc-jump").forEach((a) => { const sw = document.createElement("i"); sw.className = "okp-lc-sw"; sw.style.background = COLORS[a.dataset.lcJump] || "var(--cb-5)"; a.querySelector(".lab")?.prepend(sw); });
    if (bar) tiles.after(UI().fragment(bar));
  }

  /* ---- clicks ---- */
  document.addEventListener("click", (e) => {
    if (!on() || !(e.target instanceof Element)) return;
    const more = e.target.closest("#okp-more-btn");
    if (more) {
      const box = document.getElementById("okp-more");
      if (!box) return;
      const open = box.hidden;
      moreAsked = false;
      box.hidden = !open;
      more.setAttribute("aria-expanded", String(open));
      const word = more.querySelector("span");
      if (word) word.textContent = moreWord(open);
      try { localStorage.setItem(MORE_KEY, open ? "1" : "0"); } catch { /* no storage: open for this visit only */ }
      return;
    }
    const check = e.target.closest("[data-okp-check]");
    if (check) {
      const box = document.querySelector(`details.ht-check[data-ht-check="${CSS.escape(check.dataset.okpCheck)}"]`);
      if (!box) return;
      box.open = true;
      box.scrollIntoView({ behavior: matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth", block: "start" });
      box.querySelector("summary")?.focus({ preventScroll: true });
    }
  });

  /* ---- start ---- */
  function start() {
    wrapContent();
    let waiting = false;
    new MutationObserver(() => { if (waiting) return; waiting = true; requestAnimationFrame(() => { waiting = false; decorateLinks(); }); })
      .observe(document.getElementById("page") || document.body, { childList: true, subtree: true });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
  wrapContent();

  window.OceanKP = { on, keywords, pages, siteMap, healthTop, uptimeTop };
  Object.assign(window.OceanKP, { keywordsDash, contentTop }); // the Keywords and Pages Dashboard tabs (2026-12-04)

  const words = {
    "{n} ranked on {engine}": "{n} classés sur {engine}", "tracked": "suivis", "Top 3 and Top 10:": "Top 3 et Top 10 :", "Summary": "Synthèse",
    "Charts and moves": "Graphiques et mouvements", "Hide charts and moves": "Masquer graphiques et mouvements",
    "Today's Keywords on page 1 is another measure: Search Console's average position over 28 days.": "« Mots-clés en page 1 » sur Aujourd'hui est une autre mesure : la position moyenne Search Console sur 28 jours.",
    "only when sure": "seulement si sûr", "{n} not sure": "{n} pas sûrs",
    "Counted only when sure: the main tool's check is under 14 days old, two tools agree, or Search Console's average is within 5 places.": "Compté seulement si sûr : le contrôle de l'outil principal a moins de 14 jours, deux outils sont d'accord, ou la moyenne Search Console est à 5 places près.",
    "Keyword positions": "Positions des mots-clés", "Biggest moves": "Plus gros mouvements", "Going down": "En baisse", "Lower": "Plus bas", "Lower or not found": "Plus bas ou absent", "Not sure": "Pas sûr",
    "Week to {day}": "Semaine au {day}", "Last check": "Dernier contrôle", "Check before": "Contrôle précédent", "Our checks": "Nos contrôles", "was": "avant",
    "No Search Console data yet.": "Pas encore de données Search Console.", "No positions yet. Press Refresh to check them.": "Pas encore de positions. Appuyez sur Actualiser pour les contrôler.",
    "No keyword moved since the period before.": "Aucun mot-clé n'a bougé depuis la période précédente.", "Nothing went up.": "Rien n'est monté.", "New": "Nouveau", "Lost": "Perdu",
    "keywords on": "mots-clés sur", "sites": "sites", "All sites": "Tous les sites", "Up": "Hausse", "Down": "Baisse",
    "get clicks": "reçoivent des clics", "with clicks": "avec des clics", "with backlinks": "avec backlinks", "No earlier period": "Pas de période précédente",
    "Where the clicks go": "Où vont les clics", "This period": "Cette période", "Period before": "Période précédente", "No clicks in this period.": "Aucun clic sur cette période.",
    "Gaining clicks": "Gagnent des clics", "No comparison chosen.": "Aucune comparaison choisie.", "No page data stored for the period before.": "Pas de données de pages pour la période d'avant.", "Choose a period to compare": "Choisir la période à comparer", "No page gained clicks.": "Aucune page n'a gagné de clics.", "No page lost clicks.": "Aucune page n'a perdu de clics.", "All": "Tout",
    "with visits": "avec des visites", "of visits": "des visites", "Visits by page type": "Visites par type de page", "visits": "visites", "No visits in this period.": "Aucune visite sur cette période.",
    "Most visited pages": "Pages les plus visitées", "Pages that bring {leads}": "Pages qui apportent des {leads}", "None in this period.": "Aucun sur cette période.", "Other": "Autre",
    "folder": "dossier", "folders": "dossiers", "Links read": "Liens lus", "Every page read": "Toutes les pages lues", "The rest fill in as the reader passes": "Le reste se remplit au passage du lecteur",
    "Comments": "Commentaires", "on pages and folders": "sur pages et dossiers", "Where the pages sit": "Où sont les pages", "Pages with no folder": "Pages sans dossier",
    "Pages read": "Pages lues", "Your pages": "Vos pages", "Pages in Analytics": "Pages dans Analytics", "Pages in the map": "Pages du plan", "Pages tested": "Pages testées",
    "Every page found by Search Console, Google Analytics or our page reader, one row per address.": "Chaque page trouvée par Search Console, Google Analytics ou notre lecteur de pages, une ligne par adresse.",
    "Our page reader read {n}.": "Notre lecteur de pages en a lu {n}.", "The last health test read {n}.": "Le dernier test de santé en a lu {n}.", "Your sitemap lists {n}.": "Votre sitemap en liste {n}.",
    "{n} were checked on Google.": "{n} ont été vérifiées sur Google.", "Search Console showed {n} addresses (each spelling apart).": "Search Console a montré {n} adresses (chaque écriture à part).",
    "Pages Google Analytics saw in this period. Pages it didn't see aren't counted, so there are fewer here than in Your pages.": "Les pages vues par Google Analytics sur la période. Celles qu'il n'a pas vues ne comptent pas : il y en a donc moins ici que dans Vos pages.",
    "Pages our page reader has read on this site. The health test reads the site at another time, so its count can differ by a few pages.": "Les pages que notre lecteur a lues sur ce site. Le test de santé lit le site à un autre moment : son nombre peut différer de quelques pages.",
    "Pages the last health test read. The site map counts the pages our page reader read, at another time, so the two can differ by a few pages.": "Les pages lues par le dernier test de santé. Le plan du site compte les pages lues par notre lecteur, à un autre moment : les deux peuvent différer de quelques pages.", "Problems": "Problèmes", "whole-site": "site entier", "critical": "critique", "warning": "avertissement", "warnings": "avertissements",
    "checked": "vérifiées", "Every address the test opened on your site, redirects and error pages included. Checked: the distinct pages it judged, each once. Not on Google comes from Search Console, which counts the pages it knows, so the numbers can differ.": "Chaque adresse ouverte par le test sur votre site, redirections et pages en erreur comprises. Vérifiées : les pages distinctes jugées, chacune une fois. Absentes de Google vient de Search Console, qui compte les pages qu'il connaît : les nombres peuvent différer.", "Problems": "Problèmes", "whole-site": "site entier", "critical": "critique", "warning": "avertissement", "warnings": "avertissements",
    "to look at": "à regarder", "None found": "Aucun trouvé", "Not on Google": "Absentes de Google", "See them": "Les voir", "Every page checked is on Google": "Chaque page vérifiée est sur Google",
    "Problems by type": "Problèmes par type", "pages with each problem": "pages par problème", "No problems found.": "Aucun problème trouvé.", "Critical": "Critique", "Warning": "Attention", "Info": "Info",
    "Status": "État", "Sites online": "Sites en ligne", "offline": "hors ligne", "unknown": "inconnus", "All answering": "Tous répondent", "Online": "En ligne", "Offline": "Hors ligne", "Unknown": "Inconnu",
    "Online, last 30 days": "En ligne, 30 derniers jours", "outage": "panne", "outages": "pannes", "Security certificate": "Certificat de sécurité", "Domain name": "Nom de domaine", "in": "dans", "days": "jours",
  };
  window.FR = window.FR || {};
  Object.entries(words).forEach(([k, v]) => { if (window.FR[k] === undefined) window.FR[k] = v; });
})();
