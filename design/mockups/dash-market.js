/* dash-market.js: the Dashboard tabs of Competitors, Links and AI search (track C, 2026-12-04; frame in area-dash.js).
   Each draws the area's number cards and charts with the Ocean parts its tabs already use (ocean-market.js, ocean-ai-work.js,
   backlinks-seo.js, ai-search-view.js, ai-brand.js), from the same addresses the tabs ask, plus a top 5 of each list whose
   "See all" opens the tab holding the whole table. Every block loads, fails and empties on its own (D.wait).

   Competitors: summary cards, You vs them, Competitors moved (collective/*), Page vs page for one site (page-pairs), then
     top 5s: Changes by competitor, They beat you on, Competitors as small cards, Shared links.
   Links: What needs you, Where your links stand, all six number cards (Total and Lost back), Link gaps for one site
     (link-gaps), then top 5s: Backlinks by visits, Lost links, Good gap domains.
   AI search: the answer and four cards, AI visits per week with Which assistants, Next actions, You vs them, What AI says
     (one site, ai-brand), the assistants donut, then top 5s: Landing pages, Questions to win.
   The buttons inside the reused cards carry the data-* their own screens answer; on a dashboard those screens aren't drawn,
   so the clicks are caught here and open the tab they belong to. */
(() => {
  "use strict";
  const MINE = new Set(["competitors-dash", "links-dash", "ai-dash"]);
  const A = () => window.AreaDash;
  let D = null;
  const UI = () => window.UI;
  const t = (s) => UI().t(s);
  const esc = (s) => UI().esc(s);
  const num = (n) => UI().num(n);
  const icon = (n, c) => UI().icon(n, c);
  const fill = (words, values) => t(words).replace(/\{(\w+)\}/g, (all, k) => (k in values ? values[k] : all));
  const logo = (host, size = 16) => (host && UI().siteLogo ? UI().siteLogo(host, size) : "");
  const who = (host, name) => `<span class="dm-who">${logo(host, 16)}<span dir="auto">${esc(name || host || "")}</span></span>`;
  const plural = (n, one, many) => fill(n === 1 ? one : many, { n: num(n) });
  const pathOf = (url) => { try { const u = new URL(url); return u.pathname + (u.search || ""); } catch { return String(url || ""); } };
  const hostOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ""); } catch { return String(url || "").replace(/^https?:\/\/(www\.)?/, "").split("/")[0]; } };
  const empty = (words, action = "") => `<div class="dm-empty"><p class="cb-s">${esc(t(words))}</p>${action}</div>`;
  const row = (cls, html) => `<div class="cb-grid ${cls}">${html}</div>`;
  // A card's head with "For site" and its See all, on a card another file draws whole (ocean-market.js pairsTop).
  const intoHead = (html, extra) => html.replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${extra}$2`);

  /* ===================================== Competitors ===================================== */
  const KIND = { new_page: "added", page_gone: "removed", title: "changed the title of", search_title: "changed the title of", meta: "changed the description of", h1: "changed headings on", headings: "changed headings on", content: "changed content on", schema: "changed structured data on", links: "changed links on", redirect: "redirected" };
  const isMove = (e) => e.kind.startsWith("rank_") || e.kind.startsWith("ai_");
  // See all on this dashboard: the Competitors tab (#competitors/summary), opened on the part of its lower card that holds the list.
  const compMore = (low, label = "See all") => `<button type="button" class="cb-more dash-more" data-dm-comp="${low}">${esc(t(label))}${icon("chevron-right")}</button>`;

  function competitors(Dx) {
    D = Dx;
    if (!D.can("competitors")) return `<section class="card cb-card dash-card">${empty("You don't have access to this section")}</section>`;
    const picked = UI().siteIdPicked?.();
    const q = picked ? `?site_id=${picked}` : "";
    const e = { rivals: D.get(`collective/rivals${q}`), keywords: D.get(`collective/keywords${q}`), moves: D.get(`collective/moves${q}`), links: D.get(`collective/links${q}`) };
    const list = picked ? D.get(`competitors?site_id=${picked}`) : null;
    if (e.rivals.error) return `<section class="card cb-card dash-card">${D.wait(e.rivals, { what: "Competitors" })}</section>`;
    const rivals = e.rivals.data ? e.rivals.data.rivals : null;
    if (rivals && !rivals.length) {
      return `<section class="card cb-card dash-card dm-first"><div class="cb-body">${empty("No competitors yet. Find who ranks against you, or add them by hand.",
        `<button type="button" class="btn btn-main" data-nm-route="competitors">${icon("target")}${esc(t("Find competitors"))}</button>`)}</div></section>`;
    }
    const data = {};
    Object.keys(e).forEach((k) => { if (e[k].data !== undefined) data[k] = e[k].data; });
    const tracked = list?.data?.competitors || null;
    const st = {
      data, rivals, site: picked || "all", low: "moves",
      moveDays: data.moves?.days || 30,
      line: window.COMP?.movesLine ? window.COMP.movesLine(data.moves) : null,
      noneOn: Boolean(tracked && tracked.length && !tracked.some((c) => (c.tracking || "on") === "on")),
    };
    const failed = ["keywords", "moves", "links"].filter((k) => e[k].error).map((k) => D.wait(e[k], { what: { keywords: "They beat you on", moves: "Changes", links: "Shared links" }[k] })).join("");
    const top = window.OceanMarket ? window.OceanMarket.summaryTop(st) : "";
    return `${failed ? `<div class="dm-fails">${failed}</div>` : ""}${top}
      ${row("dm-one", pairsCard())}
      ${row("dm-one", rivalCards(st))}
      ${row("dm-row3", `${changesTop(e.moves)}${beatTop(e.keywords)}${sharedTop(e.links)}`)}`;
  }

  /* The competitors as small cards: logo, pages added and edited in 30 days, and who leads on shared keywords. */
  function rivalCards(st) {
    const rivals = st.rivals;
    let body;
    if (!rivals) body = D.wait({ loading: true });
    else {
      const sorted = rivals.slice().sort((a, b) => (b.they_ahead || 0) - (a.they_ahead || 0) || (b.edited_30d || 0) - (a.edited_30d || 0) || String(a.host).localeCompare(b.host)).slice(0, 5);
      const side = (w, word, n) => (window.COMP?.who ? `<span class="dm-lead-side">${window.COMP.who(w, null, t(word))}<b class="tabular">${num(n || 0)}</b></span>` : "");
      body = `<ul class="dm-rivals">${sorted.map((r) => {
        const site = r.sites?.[0]?.id;
        const added = r.added_30d ?? 0, edited = r.edited_30d ?? r.edits_30d ?? 0;
        const read = r.crawl?.baseline_done;
        const lead = r.ranks_on !== null && r.ranks_on !== undefined && (r.compared || r.they_ahead || r.i_ahead) ? `<span class="dm-lead">${side("them", "Them", r.they_ahead)}${side("you", "You", r.i_ahead)}</span>` : "";
        return `<li><button type="button" class="dm-rival" data-cs-open="${esc(String(r.id))}"${site ? ` data-cs-site="${esc(String(site))}"` : ""} aria-label="${esc(fill("Open {rival}", { rival: r.display || r.host }))}">
          <span class="dm-rival-top">${logo(r.host, 24)}<span class="dm-rival-name" dir="auto">${esc(r.display || r.host)}</span></span>
          <span class="dm-rival-n">${read ? `<span class="dm-chip${added ? "" : " zero"}"><b class="tabular">${num(added)}</b> ${esc(t("pages added"))}</span><span class="dm-chip${edited ? "" : " zero"}"><b class="tabular">${num(edited)}</b> ${esc(t("edited"))}</span>` : `<span class="cb-s">${esc(t("Pages not read yet"))}</span>`}</span>
          ${lead}</button></li>`;
      }).join("")}</ul>`;
    }
    return D.card({ title: "Competitors", meta: rivals ? esc(fill(rivals.length === 1 ? "{n} followed" : "{n} followed", { n: num(rivals.length) })) + ` · ${esc(t("30 days"))}` : "", body, cls: "dm-rivals-card" }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${compMore("rivals")}$2`);
  }

  /* Page vs page for one site: who's ahead on each pair of pages, the split bar Page vs page draws itself. */
  function pairsCard() {
    const s = D.site();
    const head = (body) => D.card({ title: "Your pages vs theirs", chip: D.siteChip(s), body, cls: "dm-pairs dm-chiphead" }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${pairsMore(s)}$2`);
    if (!s.id) return head(empty("Add a site to compare its pages."));
    const e = D.get(`page-pairs?site_id=${s.id}`);
    if (D.wait(e)) return head(D.wait(e, { what: "Page vs page" }));
    const pairs = (e.data.pairs || []).filter((p) => !p.hidden);
    if (!pairs.length) return head(empty("No pairs yet. They appear once a competitor ranks for the same keywords as you."));
    const counts = { behind: 0, ahead: 0, level: 0, none: 0 };
    pairs.forEach((p) => { const k = window.COMP?.pairVerdict ? window.COMP.pairVerdict(p).kind : "none"; counts[k] = (counts[k] || 0) + 1; });
    // Page vs page's own bar and buttons (ocean-market.js pairsTop), in a dashboard card with For-site and See all.
    const inner = (window.OceanMarket.pairsTop(counts, pairs.length, null).match(/<div class="cb-body">([\s\S]*)<\/div><\/section>\s*$/) || [])[1] || "";
    return D.card({ title: "Your pages vs theirs", meta: `${num(pairs.length)} ${esc(t("pairs"))}`, chip: D.siteChip(s), body: inner, cls: "dm-pairs dm-chiphead" }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${pairsMore(s)}$2`);
  }
  const pairsMore = (s) => (s.host ? `<button type="button" class="cb-more dash-more" data-dm-hash="#competitors/pairs?site=${encodeURIComponent(s.host)}">${esc(t("See all"))}${icon("chevron-right")}</button>` : "");

  /* Changes, by competitor: who changed most in the period, with page edits and ranking moves apart. */
  function changesTop(entry) {
    const body = D.wait(entry, { what: "Changes" }) || (() => {
      const by = new Map();
      entry.data.moves.forEach((m) => {
        const r = m.rival || {};
        const x = by.get(r.id) || { r, edits: 0, up: 0, down: 0, n: 0 };
        if (!isMove(m)) x.edits += 1; else if (m.kind === "rank_up" || m.kind === "rank_new") x.up += 1; else if (m.kind === "rank_down" || m.kind === "rank_lost") x.down += 1;
        // The count is what Changes counts (comp-summary.js inChanges): ranking moves from a stale or non-Google check show
        // as their arrows only (expert test 2026-12-05, M5).
        x.n += !window.COMP?.inChanges || window.COMP.inChanges(m) ? 1 : 0; by.set(r.id, x);
      });
      const rows = [...by.values()].sort((a, b) => b.n - a.n || (b.up + b.down) - (a.up + a.down)).map((x) => ({
        label: `<button type="button" class="dm-link" data-cs-open="${esc(String(x.r.id))}"${x.r.sites?.[0]?.id ? ` data-cs-site="${esc(String(x.r.sites[0].id))}"` : ""}>${who(x.r.host, x.r.display || x.r.host)}</button>`,
        sub: [x.edits ? `<span class="dm-mini">${icon("pencil")}${num(x.edits)} ${esc(t(x.edits === 1 ? "edit" : "edits"))}</span>` : "", x.up ? `<span class="dm-mini cb-up">${icon("arrow-up")}${num(x.up)}</span>` : "", x.down ? `<span class="dm-mini cb-down">${icon("arrow-down")}${num(x.down)}</span>` : ""].join(""),
        value: num(x.n),
      }));
      return D.top({ rows, empty: "No changes in this period." });
    })();
    const meta = entry.data ? esc(fill("last {n} days", { n: num(entry.data.days || 30) })) : "";
    return D.card({ title: "Changes", meta, body }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${compMore("moves")}$2`);
  }

  /* They beat you on: in the server's order (collective.keywords): the most searched first, by search volume, else by your
     Search Console impressions, each row saying which (expert test 2026-12-05, M10). */
  function beatTop(entry) {
    const body = D.wait(entry, { what: "They beat you on" }) || (() => {
      const list = (entry.data.keywords || []).slice();
      const rows = list.map((k) => {
        const ahead = (k.rivals_ahead || []).slice().sort((a, b) => a.position - b.position);
        const best = ahead[0];
        const mine = k.my_best?.position;
        return {
          label: window.KeywordLink ? window.KeywordLink.html(k.keyword, { id: k.keyword_id, host: k.my_best?.host || k.my_sites?.[0] }) : esc(k.keyword),
          sub: `${esc(t("You"))} ${mine ? `#${num(mine)}` : esc(fill("not in the top {n}", { n: num(k.depth || 10) }))} · ${esc(plural(ahead.length, "{n} competitor above", "{n} competitors above"))}${k.demand && window.COMP?.demandText ? ` · ${esc(window.COMP.demandText(k))}` : ""}`,
          value: best ? `<span class="dm-best" title="${esc(best.host)}">${logo(best.host, 14)}#${num(best.position)}</span>` : "",
        };
      });
      return D.top({ rows, empty: "No keyword where a competitor is above you." });
    })();
    const meta = entry.data ? `${num(entry.data.total || 0)} ${esc(t("keywords"))}` : "";
    return D.card({ title: "They beat you on", meta, body }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${compMore("keywords")}$2`);
  }

  /* Shared links: the best-matching domains that link to competitors, not to you. Automatic SEO-tool sites never make the top 5
     (they link to everyone: SEO-expert test 2026-12-05); the server's order (gap_relevance tiers) comes first. */
  function sharedTop(entry) {
    const body = D.wait(entry, { what: "Shared links" }) || (() => {
      // A domain any check flagged never shows under "good" (C3, expert test 2026-12-05): spam for one of the sites, or the
      // app's own flag (gofreebacklinks.com: the file kept it, the app flagged it). The Link gaps tab still lists it, flagged.
      const flagged = (g) => g.quality === "spam" || g.app_flag || (g.sites || []).some((x) => x.quality === "spam");
      const list = (entry.data.gaps || []).filter((g) => !flagged(g) && !g.old_link && !g.auto_site).slice().sort((a, b) => (a.tier ?? 1) - (b.tier ?? 1) || (b.rival_count || 0) - (a.rival_count || 0) || (b.authority || 0) - (a.authority || 0));
      const rows = list.map((g) => ({
        label: who(g.domain, g.display || g.domain),
        sub: `${esc(plural(g.rival_count || 0, "links to {n} competitor", "links to {n} competitors"))}${g.authority !== null && g.authority !== undefined ? ` · <span title="${esc(g.authority_label || "")}">${esc(t("Authority"))} ${num(g.authority)}</span>` : ""}`,
        value: `<span class="dm-logos" aria-hidden="true">${(g.rivals || []).slice(0, 3).map((r) => logo(r.host, 14)).join("")}</span>`,
      }));
      return D.top({ rows, empty: entry.data.rivals_with_data ? "No shared links yet." : "No competitor's links uploaded yet." });
    })();
    const f = entry.data?.funnel;
    const meta = f ? `${num(Math.max(0, (f.good || 0) - (f.app_flagged || 0)))} ${esc(t("good domains"))}` : "";
    return D.card({ title: "Shared links", meta, body }).replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${compMore("links")}$2`);
  }

  /* ======================================== Links ======================================== */
  let blAsked = false;
  function backlinksData() {
    const st = UI().backlinksState?.() || { ready: true, error: "", asked: true };
    // The Backlinks screen reads each site's links when it opens; the dashboard asks the same reader once, then both share them.
    if (!st.asked && !blAsked && UI().reloadBacklinks) {
      blAsked = true;
      Promise.resolve(UI().reloadBacklinks()).finally(() => { if (MINE.has(UI().state.route) && !UI().$("#panel")) UI().render({ keepScroll: true }); });
      return { loading: true };
    }
    if (!st.ready) return { loading: true };
    if (st.error) return { error: st.error };
    return { links: (window.LinkTodo?.links?.() || []).filter((b) => b.status !== "planned") };
  }
  const blGo = (where, label = "See all") => `<button type="button" class="cb-more dash-more" data-dm-bl="${where}">${esc(t(label))}${icon("chevron-right")}</button>`;
  const inHead = (html, extra) => html.replace(/(<div class="cb-ch">[\s\S]*?)(<\/div>\s*<div class="cb-body">)/, `$1${extra}$2`);

  function links(Dx) {
    D = Dx;
    const bl = D.can("backlinks"), gaps = D.can("competitors");
    if (!bl && !gaps) return `<section class="card cb-card dash-card">${empty("You don't have access to this section")}</section>`;
    let top = "", cards = "", lists = [];
    if (bl) {
      const b = backlinksData();
      const wait = b.error ? D.wait({ error: b.error }, { what: "Backlinks" }) : b.loading ? D.wait({ loading: true }) : "";
      if (wait) {
        top = row("dm-row-even", `<section class="card cb-card dash-card"><div class="cb-ch"><h2>${esc(t("What needs you"))}</h2></div><div class="cb-body">${wait}</div></section><section class="card cb-card dash-card"><div class="cb-ch"><h2>${esc(t("Where your links stand"))}</h2></div><div class="cb-body">${wait}</div></section>`);
        lists.push(D.card({ title: "Backlinks by visits", body: wait }), D.card({ title: "Lost links", body: wait }));
      } else {
        const all = b.links;
        // Backlinks' own answer (backlinks-seo.js answerHtml), its verdict and one row per thing to do, in a dashboard card.
        const answer = window.BacklinkSeo?.answerHtml ? (window.BacklinkSeo.answerHtml(all).match(/^<section[^>]*>([\s\S]*)<\/section>$/) || [])[1] || "" : "";
        top = row("dm-row-even", `${D.card({ title: "What needs you", body: answer, cls: "bl-answer dm-answer" })}${linkPipe(all)}`);
        cards = linkKpis(all);
        lists.push(linkingTop(), visitsTop(all), lostTop(all));
      }
    }
    let gapBlock = "";
    if (gaps) {
      const g = gapsBlock();
      gapBlock = g.html;
      lists.push(g.top);
    }
    const first = lists.length > 3 ? row("dm-one", lists.shift()) : ""; // Sites linking to you gets the whole width above the top 5s
    return `${top}${cards}${gapBlock}${first}${lists.length ? row(lists.length === 3 ? "dm-row3" : "dm-row-even", lists.join("")) : ""}`;
  }

  function linkPipe(all) {
    if (!window.OceanMarket?.pipe) return "";
    const host = UI().siteHostPicked?.();
    const cons = (window.PROSPECTS || []).filter((p) => !host || p.site === host).length;
    const lost = all.filter((b) => b.status === "lost").length;
    let html = window.OceanMarket.pipe({ cons, todo: window.LinkTodo?.count?.() || 0, live: all.length - lost, lost }).replace('class="card cb-card cbm-card cbm-pipe-card"', 'class="card cb-card cbm-card cbm-pipe-card dash-card"');
    // While every link is one typed in by hand, this isn't the site's backlink profile: the title says so (M6, 2026-12-05).
    if (!all.some((b) => b.foundBy)) html = html.replace(`>${t("Where your links stand")}<`, `>${esc(t("Links you track"))}<`);
    return html;
  }

  /* Sites linking to you: Search Console's Top linking sites export, plus the domains of logged and found links. */
  function linkingTop() {
    const s = D.site();
    const go = `<button type="button" class="cb-more dash-more" data-dm-bl="gsc">${esc(t("Import from Search Console"))}${icon("chevron-right")}</button>`;
    const card = (body, meta = "") => inHead(D.card({ title: "Sites linking to you", chip: D.siteChip(s), meta, body, cls: "dm-chiphead" }), go);
    if (!s.id) return card(empty("Add a site to see who links to it."));
    const e = D.get(`backlinks/linking-sites?site_id=${s.id}`);
    const wait = D.wait(e, { what: "Sites linking to you" });
    if (wait) return card(wait);
    const d = e.data;
    const rows = (d.domains || []).map((x) => ({
      label: who(x.domain, x.domain),
      sub: esc((x.sources || []).map((w) => t(w)).join(" · ")),
      value: x.linking_pages ? `<span title="${esc(t("Linking pages, from Search Console"))}">${num(x.linking_pages)}</span>` : x.links_logged ? num(x.links_logged) : "",
    }));
    const none = "Only your own logged links so far. In Search Console, open Links, then Top linking sites, export it as CSV and import it here.";
    const note = d.from_search_console ? "" : `<p class="cb-s dm-note">${esc(t(none))}</p>`;
    return card(`${D.top({ rows, empty: "No linking site known yet." })}${rows.length ? note : ""}`, `${num(d.total || 0)} ${esc(t(d.total === 1 ? "domain" : "domains"))}`);
  }

  /* The Backlinks screen's six number cards, counted the same way (mockup.js backlinksPage): Total, Live, Lost, New, Visits, Leads. */
  function linkKpis(all) {
    const K = window.OceanMarket.kpi;
    const lost = all.filter((b) => b.status === "lost");
    const live = all.length - lost.length;
    const week = lost.filter((b) => b.check?.lost_at && Date.now() - new Date(b.check.lost_at) < 7 * 864e5).length;
    const w = UI().periodWindow ? UI().periodWindow() : null;
    const today = new Date().toISOString().slice(0, 10);
    const isNew = (b) => {
      if (!w) return false;
      const day = /^\d{4}-\d{2}-\d{2}/.test(b.placed || "") ? b.placed.slice(0, 10) : (b.createdAt || "").slice(0, 10);
      return b.status !== "lost" && Boolean(day) && day >= w.from && day <= (UI().state.rng?.preset === "custom" ? w.to : today);
    };
    const fresh = all.filter(isNew).length;
    const sum = window.BacklinkSeo.trafficTotals(all);
    const year = sum.known ? esc(t("Last 12 months")) : esc(t("GA4 not connected"));
    return `<div class="cb-grid cb-kpis dm-kpis6">
      ${K({ label: "Total", value: all.length, sub: `${esc(t("Live"))} + ${esc(t("Lost"))}`, attrs: 'data-dm-bl="all"' })}
      ${K({ label: "Live", value: live, sub: window.BacklinkSeo.liveNote ? window.BacklinkSeo.liveNote(all).replace(/<\/?span[^>]*>/g, "") : "", attrs: 'data-dm-bl="all"' })}
      ${K({ label: "Lost", value: lost.length, sub: week ? esc(plural(week, "{n} lost this week", "{n} lost this week")) : esc(t("None this week")), attrs: 'data-dm-bl="lost"', tone: lost.length ? "dm-bad" : "" })}
      ${K({ label: "New", value: fresh, sub: esc(UI().range?.label?.() || t("This period")), attrs: 'data-dm-bl="all"' })}
      ${K({ label: "Visits", value: sum.known ? sum.visits : undefined, sub: year, attrs: 'data-dm-bl="visits"' })}
      ${K({ label: "Leads", value: sum.known ? sum.leads : undefined, sub: year, attrs: 'data-dm-bl="visits"' })}
    </div>`;
  }

  function visitsTop(all) {
    const list = all.filter((b) => b.status !== "lost" && b.visits > 0).sort((a, b) => b.visits - a.visits);
    const known = all.some((b) => b.visits !== null && b.visits !== undefined);
    const rows = list.map((b) => ({
      label: who(hostOf(b.src), hostOf(b.src)),
      sub: `${b.target ? `<span class="mono">${esc(pathOf(b.target))}</span>` : ""}${b.leads ? ` · ${esc(plural(b.leads, "{n} lead", "{n} leads"))}` : ""}`,
      value: num(b.visits),
    }));
    return inHead(D.card({ title: "Backlinks by visits", meta: esc(t("Last 12 months")), body: D.top({ rows, empty: known ? "No link has sent a visit yet." : "Connect Google Analytics to see the visits each link sends." }) }), blGo("visits"));
  }
  function lostTop(all) {
    const list = all.filter((b) => b.status === "lost").sort((a, b) => String(b.check?.lost_at || "").localeCompare(String(a.check?.lost_at || "")));
    const ago = (iso) => (iso && window.COMP?.ago ? window.COMP.ago(iso) : "");
    const rows = list.map((b) => ({
      label: who(hostOf(b.src), hostOf(b.src)),
      sub: `${b.target ? `<span class="mono">${esc(pathOf(b.target))}</span>` : ""}${b.site && !UI().siteHostPicked?.() ? ` · ${esc(b.site)}` : ""}`,
      value: esc(ago(b.check?.lost_at)),
    }));
    return inHead(D.card({ title: "Lost links", meta: list.length ? `${num(list.length)} ${esc(t("lost"))}` : "", body: D.top({ rows, empty: "No lost links." }) }), blGo("lost"));
  }

  /* Link gaps for one site: the cards Link gaps draws itself, and the best domains to ask. */
  function gapsBlock() {
    const s = D.site();
    const more = s.host ? `<button type="button" class="cb-more dash-more" data-dm-hash="#competitors/gaps?site=${encodeURIComponent(s.host)}">${esc(t("See all"))}${icon("chevron-right")}</button>` : "";
    const title = `<h2 class="dash-section-title dm-sec"><span>${esc(t("Link gaps"))}</span><span class="dm-sec-meta">${esc(t("sites linking to competitors, not to you"))}</span>${D.siteChip(s)}${more}</h2>`;
    const topCard = (body) => inHead(D.card({ title: "Good gap domains", chip: D.siteChip(s), body, cls: "dm-chiphead" }), more);
    if (!s.id) return { html: "", top: topCard(empty("Add a site to find its link gaps.")) };
    const e = D.get(`link-gaps?site_id=${s.id}`);
    const wait = D.wait(e, { what: "Link gaps" });
    if (wait) return { html: `${title}<section class="card cb-card dash-card"><div class="cb-body">${wait}</div></section>`, top: topCard(wait) };
    const d = e.data, f = d.funnel || {};
    const rowsAll = [...(d.gaps || []), ...(d.filtered || [])];
    const good = rowsAll.filter((g) => g.quality !== "spam" && !g.old_link && !g.app_flag); // the app's own flag keeps it out of a "good" list (C3)
    let cards;
    if (!f.found) cards = `<section class="card cb-card dash-card"><div class="cb-body">${empty(d.competitors?.length ? "No competitor's links uploaded yet. Upload their backlink files in Link gaps." : "Add a competitor first.")}</div></section>`;
    else {
      const per = (d.competitors || []).map((c) => ({ id: c.id, host: c.host, n: good.filter((g) => (g.competitors || g.rivals || []).some((r) => r.id === c.id)).length })).filter((c) => c.n).sort((a, b) => b.n - a.n);
      const appFlagged = f.app_flagged_current ?? f.app_flagged ?? 0;
      cards = window.OceanMarket.gapsTop({ found: f.found, spam: f.filtered, good: Math.max(0, (f.good || 0) - (f.old || 0)), old: f.old || 0, oldIncluded: false, appFlagged, per, extra: "" });
    }
    // The best to ask first: no automatic SEO-tool sites, on-topic ones first (gap_relevance tiers, expert test 2026-12-05).
    const pick = good.filter((g) => !g.in_consideration && !g.in_todo && !g.auto_site).sort((a, b) => (a.tier ?? 1) - (b.tier ?? 1) || (b.competitor_count || 0) - (a.competitor_count || 0) || (b.authority || 0) - (a.authority || 0));
    const rows = pick.map((g) => ({
      label: who(g.domain, g.display || g.domain),
      sub: `${esc(plural(g.competitor_count || 0, "links to {n} competitor", "links to {n} competitors"))}${g.authority !== null && g.authority !== undefined ? ` · <span title="${esc(g.authority_label || "")}">${esc(t("Authority"))} ${num(g.authority)}</span>` : ""}`,
      value: `<span class="dm-logos" aria-hidden="true">${(g.competitors || []).slice(0, 3).map((r) => logo(r.host, 14)).join("")}</span>`,
    }));
    return { html: `${title}<div class="dm-gaps">${cards}</div>`, top: topCard(D.top({ rows, empty: f.found ? "Every good domain is already added." : "Nothing found yet." })) };
  }

  /* ====================================== AI search ====================================== */
  const aiMore = (tab, label = "See all") => `<button type="button" class="cb-more dash-more" data-nm-route="ai" data-nm-comp="${tab}">${esc(t(label))}${icon("chevron-right")}</button>`;
  let aiData = null;

  function ai(Dx) {
    D = Dx;
    if (!D.can("ai")) return `<section class="card cb-card dash-card">${empty("You don't have access to this section")}</section>`;
    const P = window.AISearch?.parts, W = window.OceanAIWork;
    const e = D.get(`metrics/ai?${D.q("ai")}`);
    reportSeed();
    const wait = D.wait(e, { what: "AI search" });
    if (wait) return `<section class="card cb-card dash-card dm-first"><div class="cb-body">${wait}</div></section>${row("dm-row-even", brandCard())}`;
    const d = e.data;
    aiData = d;
    if (d.state === "no_sites") return `<section class="card cb-card dash-card dm-first"><div class="cb-body">${empty("Add a site to see its AI visits.")}</div></section>`;
    if (d.through) UI().range.end("ai", d.through, "Google Analytics");
    if (!P || !W?.aiKpis) return "";
    return `<div class="ow-ai dm-ai">${P.answer(d)}${W.aiKpis(d, P)}
      ${row("cb-row2 ow-row2", `${W.aiHero(d, P)}${P.actionsCard(d)}`)}
      ${row("dm-row-even", `${W.vsCard(d)}${brandCard()}`)}
      ${row("dm-row3", `${donutCard(d, P)}${pagesTop(d)}${questionsTop(d)}`)}</div>`;
  }

  /* Google's AI report: asked at the same address its tab uses, so the area's tab shows once one is uploaded. */
  function reportSeed() {
    const id = UI().siteIdPicked?.() || null;
    const e = D.get(`search/ai-report${id ? `?site_id=${id}` : ""}`);
    if (e.data && window.GoogleAIReport?.seed) window.GoogleAIReport.seed(id, e.data);
  }

  /* What AI says, for one site: the verdict What AI says leads with (ai-brand.js). */
  function brandCard() {
    const s = D.site();
    const card = (body) => D.card({ title: "What AI says", chip: D.siteChip(s), body, more: { route: "ai", comp: "brand" }, cls: "dm-brand dm-chiphead" });
    if (!s.id) return card(empty("Add a site to see what AI says about it."));
    const e = D.get(`ai-brand?site_id=${s.id}`);
    const wait = D.wait(e, { what: "What AI says" });
    if (wait) return card(wait);
    const d = e.data;
    if (!d.last) return card(empty(d.running ? "The AIs are answering now." : "No answers yet. Ask the AIs in What AI says: the price shows first."));
    const run = d.last;
    const ordinary = run.picture?.answers || run.picture?.engines?.some((r) => r.asked);
    const verdict = ordinary && window.AIBrand?.verdict ? window.AIBrand.verdict(run) : "";
    const named = (run.picture?.rivals || []).slice(0, 3);
    return card(`${verdict || empty("Only head-to-head questions were asked.")}${named.length ? `<p class="cb-s dm-named">${esc(t("Competitors named"))} ${named.map((r) => logo(r.host || r.domain, 14)).join("")}</p>` : ""}`);
  }

  function donutCard(d, P) {
    const ring = P.donut ? P.donut(d) : "";
    const src = (d.sources || []).filter((x) => x.sessions > 0);
    const off = P.NOT_ON.includes(P.stateOf(d, "ga4").state);
    const body = ring || (src.length === 1 ? D.top({ rows: [{ label: P.mark(src[0].source), value: num(src[0].sessions) }] }) : empty(off ? "Connect Google Analytics to see which assistants send visits." : "No AI visits in this period."));
    return D.card({ title: "Assistants", meta: src.length ? esc(t("visits per assistant")) : "", body, more: { route: "ai", comp: "assistants" }, cls: "dm-donut" });
  }

  function pagesTop(d) {
    const rows = (d.pages || []).slice().sort((a, b) => b.sessions - a.sessions).map((p) => ({
      label: window.PageLink ? window.PageLink.html(`https://${p.host}${p.path}`, { text: p.path, host: p.host, cls: "mono" }) : `<span class="mono">${esc(p.path)}</span>`,
      sub: [UI().siteIdPicked?.() ? "" : esc(p.host), p.google !== null && p.google !== undefined ? esc(plural(p.google, "{n} Google click", "{n} Google clicks")) : ""].filter(Boolean).join(" · "),
      value: num(p.sessions),
    }));
    const off = window.AISearch.parts.NOT_ON.includes(window.AISearch.parts.stateOf(d, "ga4").state);
    return D.card({ title: "Landing pages", meta: esc(t("AI visits")), body: D.top({ rows, empty: off ? "Connect Google Analytics to see AI landing pages." : "No AI landing pages in this period." }), more: { route: "ai", comp: "pages" } });
  }

  function questionsTop(d) {
    const c = d.copilot || { sites: [] }, below = d.limits?.faq_share_below ?? 50;
    const all = c.sites.filter((s) => s.queries).flatMap((s) => s.queries.map((q) => ({ ...q, host: s.host })));
    const list = all.filter((q) => q.share !== null && q.share < below).sort((a, b) => (a.share ?? 100) - (b.share ?? 100) || (b.citations || 0) - (a.citations || 0));
    const pct = (v) => `${UI().dec ? UI().dec(Math.round(v * 10) / 10) : Math.round(v)}${UI().state.lang === "fr" ? " %" : "%"}`;
    const rows = list.map((q) => ({
      label: window.KeywordLink ? window.KeywordLink.html(q.query, { host: q.host }) : esc(q.query),
      sub: q.page ? `<span class="mono">${esc(q.page.path)}</span>` : esc(t("No page yet")),
      value: `<span class="warn">${pct(q.share)}</span>`,
    }));
    const none = !c.sites.length ? "Upload Clarity's AI download to see the Copilot questions others win." : !all.length ? "No questions in this download." : "No question where others win most answers.";
    return D.card({ title: "Questions to win", meta: list.length ? esc(fill("{n} under {s} share", { n: num(list.length), s: pct(below) })) : "", body: D.top({ rows, empty: none }), more: { route: "ai", comp: "questions" } });
  }

  /* ============================ clicks inside the reused cards ============================ */
  function openComp(low) {
    const COMP = window.COMP;
    if (!COMP) return;
    if (low && low !== "rivals") COMP.summaryLow?.(low);
    COMP.open("summary");
  }
  function openBacklinks(where) {
    const BS = window.BacklinkSeo, s = UI().state;
    if (where === "gsc") { // the Search Console import dialog, opened from the Backlinks list where it lives
      Object.assign(s, { blSection: "done", blTab: "all", blFilter: "all" });
      UI().go("backlinks");
      setTimeout(() => document.getElementById("gsc-open")?.click(), 0);
      return;
    }
    if (BS?.goTo && where && where !== "all") BS.goTo(where === "visits" ? "all" : where);
    if (where === "visits") s.blFilter = "visits";
    if (where === "all") Object.assign(s, { blSection: "done", blTab: "all", blFilter: "all" });
    UI().go("backlinks");
  }
  const openAi = (tab) => window.NEWMENU?.open ? window.NEWMENU.open("ai", tab) : UI().go("ai");

  document.addEventListener("click", (e) => {
    if (!window.UI?.state || !MINE.has(UI().state.route)) return;
    const hit = (sel) => e.target.closest?.(sel);
    if (!hit("#page") || hit("#panel, #popover")) return;
    let el;
    const stop = () => { e.preventDefault(); e.stopPropagation(); };
    if ((el = hit("[data-dm-comp]"))) { stop(); openComp(el.dataset.dmComp); return; }
    if ((el = hit("[data-dm-hash]"))) { stop(); location.hash = el.dataset.dmHash; return; }
    if ((el = hit("[data-cs-open]"))) { stop(); window.COMP?.open("list", { competitorId: Number(el.dataset.csOpen) }, el.dataset.csSite ? Number(el.dataset.csSite) : undefined); return; }
    if ((el = hit("[data-cs-jump]"))) { stop(); openComp(el.dataset.csJump); return; }
    if ((el = hit("[data-cp-verdict]"))) { stop(); const s = D?.site(); if (s?.host) location.hash = `#competitors/pairs?site=${encodeURIComponent(s.host)}`; return; }
    if ((el = hit("[data-cg-quality], [data-cg-choose]"))) { stop(); const s = D?.site(); if (s?.host) location.hash = `#competitors/gaps?site=${encodeURIComponent(s.host)}`; return; }
    if ((el = hit("[data-dm-bl]"))) { stop(); openBacklinks(el.dataset.dmBl); return; }
    if ((el = hit("[data-bl-go]"))) { stop(); openBacklinks(el.dataset.blGo); return; }
    if ((el = hit("[data-bl-section]"))) { stop(); UI().state.blSection = el.dataset.blSection; UI().go("backlinks"); return; }
    if ((el = hit("[data-bl-needs-more]"))) { stop(); el.closest(".bl-needs")?.classList.add("open"); el.setAttribute("aria-expanded", "true"); return; }
    if ((el = hit("[data-ai-jump], [data-ai-tab]"))) { stop(); openAi(el.dataset.aiJump || el.dataset.aiTab); return; }
    if ((el = hit("[data-ai-watch]"))) { stop(); window.COMP?.open("ai", {}, Number(el.dataset.aiWatch) || undefined); return; }
    if ((el = hit("[data-ai-sources]"))) { stop(); window.AISearch?.parts?.sourcesPanel?.(el, aiData); }
  }, true);

  function install() {
    if (!window.AreaDash) { setTimeout(install, 50); return; }
    window.AreaDash.define("competitors", competitors);
    window.AreaDash.define("links", links);
    window.AreaDash.define("ai", ai);
  }
  install();

  window.FR = window.FR || {};
  Object.entries({
    "You don't have access to this section": "Vous n'avez pas accès à cette section", "Find competitors": "Trouver des concurrents",
    "No competitors yet. Find who ranks against you, or add them by hand.": "Aucun concurrent pour l'instant. Trouvez qui se classe contre vous, ou ajoutez-les à la main.",
    "{n} followed": "{n} suivis", "30 days": "30 jours", "pages added": "pages ajoutées", edited: "modifiées", "Pages not read yet": "Pages pas encore lues", Them: "Eux",
    "Your pages vs theirs": "Vos pages contre les leurs", "Add a site to compare its pages.": "Ajoutez un site pour comparer ses pages.", "Page vs page": "Page contre page",
    "No pairs yet. They appear once a competitor ranks for the same keywords as you.": "Aucune paire pour l'instant. Elles apparaissent dès qu'un concurrent se classe sur les mêmes mots-clés que vous.",
    edit: "modification", edits: "modifications", "No changes in this period.": "Aucun changement sur cette période.",
    "not in the top {n}": "hors du top {n}", "{n} competitor above": "{n} concurrent devant", "{n} competitors above": "{n} concurrents devant",
    "No keyword where a competitor is above you.": "Aucun mot-clé où un concurrent est devant vous.",
    "links to {n} competitor": "lié à {n} concurrent", "links to {n} competitors": "lié à {n} concurrents", Authority: "Autorité",
    "No shared links yet.": "Pas encore de liens partagés.", "No competitor's links uploaded yet.": "Aucun lien de concurrent importé pour l'instant.",
    "What needs you": "Ce qui demande votre attention", "Where your links stand": "Où en sont vos liens", "Backlinks by visits": "Backlinks par visites", "Lost links": "Liens perdus",
    Total: "Total", "{n} lost this week": "{n} perdus cette semaine", "None this week": "Aucun cette semaine", "This period": "Cette période",
    "Last 12 months": "12 derniers mois", "GA4 not connected": "GA4 non connecté", "{n} lead": "{n} lead", "{n} leads": "{n} leads",
    "No link has sent a visit yet.": "Aucun lien n'a encore envoyé de visite.", "Connect Google Analytics to see the visits each link sends.": "Connectez Google Analytics pour voir les visites envoyées par chaque lien.",
    "No lost links.": "Aucun lien perdu.", "Link gaps": "Liens manquants", "sites linking to competitors, not to you": "sites liés à vos concurrents, pas à vous",
    "Good gap domains": "Bons domaines à démarcher", "Links you track": "Liens que vous suivez", "Sites linking to you": "Sites qui font des liens vers vous",
    "Import from Search Console": "Importer depuis Search Console", "Add a site to see who links to it.": "Ajoutez un site pour voir qui fait des liens vers lui.",
    "Linking pages, from Search Console": "Pages qui font des liens, d'après Search Console", "domain": "domaine", "domains": "domaines",
    "No linking site known yet.": "Aucun site qui fait des liens n'est encore connu.", "Logged by you": "Saisi par vous", "Search Console": "Search Console", "Bing Webmaster": "Bing Webmaster",
    "Only your own logged links so far. In Search Console, open Links, then Top linking sites, export it as CSV and import it here.": "Seulement vos liens saisis pour l'instant. Dans Search Console, ouvrez Liens, puis Principaux sites de liens, exportez en CSV et importez-le ici.", "Add a site to find its link gaps.": "Ajoutez un site pour trouver ses liens manquants.",
    "No competitor's links uploaded yet. Upload their backlink files in Link gaps.": "Aucun lien de concurrent importé. Importez leurs fichiers de backlinks dans Liens manquants.",
    "Add a competitor first.": "Ajoutez d'abord un concurrent.", "Every good domain is already added.": "Tous les bons domaines sont déjà ajoutés.", "Nothing found yet.": "Rien de trouvé pour l'instant.",
    "Add a site to see its AI visits.": "Ajoutez un site pour voir ses visites IA.", "What AI says": "Ce que dit l'IA", "Add a site to see what AI says about it.": "Ajoutez un site pour voir ce que l'IA en dit.",
    "The AIs are answering now.": "Les IA répondent en ce moment.", "No answers yet. Ask the AIs in What AI says: the price shows first.": "Pas encore de réponses. Interrogez les IA dans Ce que dit l'IA : le prix s'affiche d'abord.",
    "Only head-to-head questions were asked.": "Seules des questions face à face ont été posées.", "Competitors named": "Concurrents cités",
    Assistants: "Assistants", "visits per assistant": "visites par assistant", "No AI visits in this period.": "Aucune visite IA sur cette période.",
    "Landing pages": "Pages d'arrivée", "AI visits": "Visites IA", "{n} Google click": "{n} clic Google", "{n} Google clicks": "{n} clics Google",
    "No AI landing pages in this period.": "Aucune page d'arrivée IA sur cette période.", "Questions to win": "Questions à gagner", "No page yet": "Pas encore de page",
    "{n} under {s} share": "{n} sous {s} de part", "Upload Clarity's AI download to see the Copilot questions others win.": "Importez l'export IA de Clarity pour voir les questions Copilot que d'autres gagnent.",
    "No questions in this download.": "Aucune question dans cet export.", "No question where others win most answers.": "Aucune question où d'autres gagnent la plupart des réponses.",
    "AI search": "Recherche IA", Competitors: "Concurrents", Changes: "Changements", "They beat you on": "Ils vous battent sur", "Shared links": "Liens partagés", Backlinks: "Backlinks",
  }).forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });
})();
