/* dash-traffic-search.js: the Traffic and Search Dashboards (area-dash.js frame, track A, 2026-12-04).
   Plan: plan-seo-command-center-area-dashboards-and-table-look-2026-12-04.md, step 2, track A.

   Each Dashboard holds every number card and chart of its area, then a top 5 of each list with "See all" to the tab that
   has the full table. It asks the server with the very keys its tabs ask, so the tab opens on the same answer:
     Traffic  metrics/channels?…&include=logos,social (Channels)   metrics/conversions?… (Leads)
     Search   search/overview, search/breakdown (Queries, Pages), search/opportunities, the Google updates card (Overview,
              now "Queries & pages")   insights?group=first&status=open (Insights)
   The parts are the tabs' own (screens-live.js LV.channelsCards, ocean-traffic-search.js OceanTS.*, overview-view.js OV.*,
   insights-view.js INSIGHTS.parts), so a dashboard shows the same numbers drawn the same way.
   Each block draws its own loading, empty and failed state; a block for a tab the person can't open is left out. */
(() => {
  "use strict";
  const UI = () => window.UI;
  const fr = () => UI().state.lang === "fr";
  const known = (v) => v !== null && v !== undefined && !Number.isNaN(v);
  const hostOf = (url) => { try { return new URL(url).hostname.replace(/^www\./, ""); } catch { return ""; } };
  const pathOf = (url) => { try { return new URL(url).pathname || "/"; } catch { return url || "/"; } };
  const pctOf = (v, digits = 1) => (known(v) ? `${new Intl.NumberFormat(UI().locale(), { maximumFractionDigits: digits }).format(v)}${fr() ? " %" : "%"}` : "—");
  const dec1 = (v) => (known(v) ? UI().dec(Math.round(v * 10) / 10) : "—");
  const W = (english, d) => (window.GA4W ? window.GA4W.word(english, d) : english);
  const change = (now, before) => (known(now) && known(before) && before ? ((now - before) / before) * 100 : null);

  /* A source that isn't there (GA4 not connected, failing, waiting, no site): the tab's own card, with its connect button.
     Numbers saved before a disconnect stay, with the tab's note on top. */
  function sourceState(D, entry, source) {
    const LV = window.LV;
    if (!LV?.stateCard || !entry || D.wait(entry)) return { card: "", note: "" };
    const card = LV.stateCard(entry, source);
    const note = LV.savedNote || "";
    LV.savedNote = "";
    return { card, note };
  }

  /* ================= Traffic ================= */
  function traffic(D) {
    const { t, esc, num } = D;
    const canCh = D.can("channels"), canLeads = D.can("conversions");
    const LV = window.LV;
    const chKey = `metrics/channels?${D.q("channels")}${LV?.INCLUDE?.["metrics/channels"] ?? "&include=logos,social"}`;
    const ch = canCh ? D.get(chKey) : null;
    const cv = canLeads ? D.get(`metrics/conversions?${D.q("conversions")}`) : null;
    const d = ch?.data, c = cv?.data;
    // GA4's last day: the period's dates follow it, here and on the tabs (as the warm-up does, screen-data.js learn).
    const through = d?.through || c?.through || (c?.period?.trimmed ? c.period.to : null);
    if (through) { UI().range.end(UI().state.route, through); if (d?.through) UI().range.end("channels", d.through); }
    if (Array.isArray(d?.logos) && window.LOGOS_KNOWN?.add) d.logos.forEach((name) => window.LOGOS_KNOWN.add(name));

    const out = [];
    // One source missing: its card once, at the top, with the button that connects it. Nothing else of it is drawn.
    // Numbers saved before it went: shown, under the tab's note.
    const chState = sourceState(D, ch, "ga4"), cvState = sourceState(D, cv, "ga4");
    const chBlocked = chState.card, cvBlocked = !chBlocked && cvState.card;
    if (chBlocked) out.push(chBlocked);
    else if (cvBlocked) out.push(cvBlocked);
    const note = chState.note || cvState.note;
    if (note && !chBlocked) out.push(note);
    const chOk = ch && !D.wait(ch) && !chBlocked && d?.channels;
    const cvOk = cv && !D.wait(cv) && !cvBlocked && !chBlocked && c?.funnel;

    /* Row 1: the four number cards (Channels' own: Visits, Leads, Lead rate, Channels). */
    if (canCh) {
      if (!chOk && !chBlocked) out.push(`<section class="tiles lv-cards dash-kpi-wait">${[1, 2, 3, 4].map(() => `<div class="card dash-card"><div class="cb-body">${D.wait(ch) || `<p class="cb-s">${esc(t("No data in this period."))}</p>`}</div></div>`).join("")}</section>`);
      else if (chOk) out.push(LV.channelsCards(d));
    }

    /* Row 2: visits (or leads) each day, with where visits came from beside it: the top 5 channels. */
    if (chOk) {
      const leadsOk = d.days?.some((r) => known(r.leads));
      const left = d.days?.length ? window.OceanTS.trafficLeft("channels", { d, leadWord: W("Leads", d), leadsOk })
        : `<div class="cb-hero-l"><div class="cb-ch"><h2>${esc(t("Visits"))} ${esc(t("each day"))}</h2></div><p class="cb-s">${esc(t("No data in this period."))}</p></div>`;
      const right = window.OceanTS.channelsRight(d).replace(/<\/div>\s*$/, `<p class="cb-more-under">${D.more({ route: "channels", label: "See all channels" })}</p></div>`);
      out.push(`<section class="card cb-hero cbx-hero dash-hero" id="dash-traffic-hero">${left}${right}</section>`);
    } else if (canCh && !chBlocked) {
      out.push(D.card({ title: "Visits each day", body: D.wait(ch) || `<p class="cb-s">${esc(t("No data in this period."))}</p>`, wide: true }));
    }

    /* Row 3: visits by channel over the days, and from visit to lead by channel. */
    const row = [];
    if (canCh && !chBlocked) {
      let body = D.wait(ch);
      if (!body && chOk) {
        const days = (d.series || []).map((r) => r.day);
        const series = (d.series_names || []).map((name) => ({ name, color: LV.colourOf(name), values: Object.fromEntries(d.series.map((r) => [r.day, r.values[name] ?? 0])) }));
        body = days.length > 1 && series.length ? `<div class="lv-chart-sm">${LV.lineChart("dash-channels", days, series)}</div>` : `<p class="cb-s">${esc(t("No data in this period."))}</p>`;
      }
      row.push(D.card({ title: "Visits by channel", body, more: { route: "channels" } }));
    }
    if (canLeads && !cvBlocked && !chBlocked) {
      let body = D.wait(cv), title = "From visit to lead, by channel";
      if (!body && cvOk) {
        title = W(title, c);
        body = !c.key_events_set_up && c.lead_kind !== "leads" ? notSetUp(D)
          : window.OceanTS.conversionsRight({ d: { funnel: c.funnel.slice(0, 5) }, funnelTitle: "", leadsWord: W("leads", c), lostWord: (r) => t(W("{n} visits didn't become a lead", c)).replace("{n}", num(r.lost)) }).replace(/<h3>.*?<\/h3>/, "");
      }
      row.push(D.card({ title, body, more: { route: "conversions" }, cls: "dash-funnel" }));
    }
    if (row.length) out.push(`<div class="cb-grid dash-pair">${row.join("")}</div>`);

    /* Row 4: pages that bring leads, and referring sites. */
    const row2 = [];
    if (canLeads && !cvBlocked && !chBlocked) {
      let body = D.wait(cv), title = "Pages that bring leads";
      if (!body && cvOk) {
        title = W(title, c);
        const many = !UI().siteHostPicked();
        body = !c.key_events_set_up && c.lead_kind !== "leads" ? notSetUp(D) : D.top({
          rows: (c.pages || []).filter((r) => !r.unknown && r.leads > 0).map((r) => ({
            label: window.PageLink ? window.PageLink.html(r.path, { host: r.host, cls: "mono" }) : esc(r.path),
            sub: `${many && r.host ? `${esc(r.host)} · ` : ""}${num(r.sessions)} ${esc(t("visits"))} · ${pctOf(r.rate * 100)}`,
            value: `${num(r.leads)}`,
          })),
          empty: W("No page brought a lead in this period.", c),
        });
      }
      row2.push(D.card({ title, meta: cvOk ? esc(t(W("Leads", c))) : "", body, more: { route: "conversions" } }));
    }
    if (canCh && !chBlocked) {
      const body = D.wait(ch) || (chOk ? D.top({
        rows: (d.referrers || []).map((r) => ({
          label: `<span class="with-logo">${UI().siteLogo(r.domain, 16)}<span class="logo-text mono" dir="auto">${esc(r.domain)}</span></span>`,
          sub: known(r.leads) && r.leads ? `${num(r.leads)} ${esc(t(W("leads", d)))}` : "",
          value: num(r.sessions),
        })),
        empty: "No referring sites in this period.",
      }) : "");
      row2.push(D.card({ title: "Referring sites", meta: esc(t("Visits")), body, more: { route: "channels" } }));
    }
    if (row2.length) out.push(`<div class="cb-grid dash-pair">${row2.join("")}</div>`);

    /* Row 5: visits from social networks, when the answer has any. */
    if (chOk && Array.isArray(d.social) && d.social.length) {
      const total = d.social.reduce((s, r) => s + (r.sessions || 0), 0) || 1;
      const body = D.top({
        rows: d.social.map((r) => ({
          label: `<span class="with-logo">${r.domain ? UI().siteLogo(r.domain, 16) : ""}<span class="logo-text" dir="auto">${esc(t(r.source))}</span></span>`,
          sub: `${Math.round((r.sessions / total) * 100)}% ${esc(t("of social visits"))}`,
          value: num(r.sessions),
        })),
      });
      out.push(`<div class="cb-grid dash-pair">${D.card({ title: "Social networks", meta: esc(t("Visits")), body, more: { route: "channels" } })}</div>`);
    }
    return `<div class="cbx cbx-channels dash-traffic">${out.join("")}</div>`;
  }
  // Key events not marked in GA4: no leads to count. Said once per block, with what to do.
  const notSetUp = (D) => `<p class="cb-s dash-setup">${D.icon("triangle-alert")}${D.esc(D.t("No key events. Mark your forms as key events in GA4."))}</p>`;

  /* ================= Search ================= */
  // The pages whose clicks moved most, gains and losses together, in Overview's own answer rows (.ov-ans-list).
  function pageMovers(D, entry) {
    const rows = (entry?.data?.rows || []).filter((r) => known(r.clicks_before) && r.clicks !== r.clicks_before)
      .map((r) => ({ ...r, change: r.clicks - r.clicks_before })).sort((a, b) => Math.abs(b.change) - Math.abs(a.change)).slice(0, 5);
    if (!rows.length) return "";
    const top = Math.max(1, ...rows.map((r) => Math.abs(r.change)));
    const name = (r) => (window.PageLink ? window.PageLink.html(r.name, { text: pathOf(r.name) }) : D.esc(pathOf(r.name)));
    return `<div class="ov-answer dash-movers" dir="auto"><span class="ov-ans-label">${D.esc(D.t("Pages that moved most"))}</span><ul class="ov-ans-list">${rows.map((r) => `<li><span class="ov-ans-name">${name(r)}</span><span class="ov-ans-bar" aria-hidden="true"><i class="${r.change < 0 ? "down" : "up"}" style="width:${Math.max(4, Math.round((Math.abs(r.change) / top) * 100))}%"></i></span><b class="${r.change < 0 ? "down" : "up"}">${r.change > 0 ? "+" : "−"}${D.num(Math.abs(r.change))}</b></li>`).join("")}</ul></div>`;
  }
  const S = { metric: "clicks" };
  const METRICS = [
    { id: "clicks", name: "Clicks", fmt: "num", unit: "%" },
    { id: "impressions", name: "Impressions", fmt: "num", unit: "%" },
    { id: "click_rate", name: "Click rate", fmt: (v) => pctOf(v), unit: "pts" },
    { id: "position", name: "Average position", fmt: (v) => dec1(v), unit: "places", invert: true },
  ];

  /* One of the long view's sentences: the English key put into the reader's language, then its values filled in. */
  function longSay([key, values], { t, num }) {
    const month = (iso) => new Intl.DateTimeFormat(UI().locale(), { month: "short", year: "numeric" }).format(new Date(`${iso}T00:00:00`));
    return Object.entries(values || {}).reduce((out, [k, v]) => out.split(`{${k}}`).join(k.endsWith("_month") ? month(v) : typeof v === "number" ? num(v) : String(v)), t(key));
  }
  function search(D) {
    const { t, esc, num } = D;
    const OV = window.OV, IN = window.INSIGHTS;
    const canOv = D.can("overview") && OV?.query, canIn = D.can("insights");
    const ov = canOv ? D.get(`search/overview?${OV.query({})}`) : null;
    const d = ov?.data;
    if (d?.from) { UI().range.end(UI().state.route, d.final_through || d.to, "Search Console"); UI().range.served?.(UI().state.route, d); }
    const out = [];
    const ovBlocked = d && !d.totals ? (sourceState(D, ov, "gsc").card || `<section class="card"><div class="empty"><h3>${esc(t("No data in this period."))}</h3><p>${esc(t("Pick a longer or earlier period."))}</p></div></section>`) : "";
    if (ovBlocked) out.push(ovBlocked);
    const ovOk = ov && !D.wait(ov) && d?.totals && d.series;
    // Google not reached: these are saved numbers. Said once; Queries & pages has the why and the fix.
    // Google clicks far below their best 90 days (seo/metrics/long_view.py): pinned first, as on Today (expert test C4).
    if (canIn && window.TodayView?.longViewHtml) {
      const site = UI().siteIdPicked();
      const views = D.get(`insights?group=first&status=open${site ? `&site_id=${encodeURIComponent(site)}` : ""}`).data?.summary?.long_view || [];
      if (views.length) out.push(window.TodayView.longViewHtml(views.map((v) => ({ host: v.host, title: longSay(v.words.title, D), detail: longSay(v.words.detail, D) })), "dash-long"));
    }
    if (ovOk && d.origin !== "live" && d.live_error) out.push(`<p class="note warn lv-note dash-saved">${D.icon("triangle-alert")}<span>${esc(t("These are the last saved numbers."))}</span>${D.more({ route: "overview", label: "See why" })}</p>`);

    /* Row 1: the four Search Console numbers; each opens Queries & pages. */
    if (canOv && !ovBlocked) {
      const was = d?.compare_series || [];
      out.push(`<section class="tiles lv-cards dash-search-cards">${METRICS.map((m) => {
        if (!ovOk) return `<div class="card dash-card"><div class="cb-body"><p class="cb-s">${esc(t(m.name))}</p>${D.wait(ov) || `<p class="cb-s">${esc(t("No data in this period."))}</p>`}</div></div>`;
        const now = d.totals[m.id], before = d.before?.[m.id];
        return UI().card({
          id: `dash-${m.id}`, label: m.name, value: known(now) ? now : null, format: m.fmt, href: "#overview",
          change: known(now) && known(before) ? { now, before, unit: m.unit } : null,
          spark: { now: d.series.map((p) => p[m.id]), before: was.length ? d.series.map((_, i) => was[i]?.[m.id] ?? null) : [], days: d.series.map((p) => p.day), invert: m.invert },
        });
      }).join("")}</section>`);
    }

    /* Row 2: clicks (or impressions) over the period, the period before dashed, and what moved beside it. */
    if (ovOk) {
      const field = S.metric, name = field === "clicks" ? "Clicks" : "Impressions";
      const points = d.series.map((p, i) => ({ day: p.day.slice(0, 10), now: p[field] ?? null, was: d.compare_series?.[i]?.[field] ?? null }));
      const now = d.totals[field], before = d.before?.[field];
      const seg = `<div class="cb-seg" role="group" aria-label="${esc(t("Chart"))}">${[["clicks", "Clicks"], ["impressions", "Impressions"]].map(([id, w]) => `<button type="button" data-dash-metric="${id}" aria-pressed="${id === field}">${esc(t(w))}</button>`).join("")}</div>`;
      const step = { hour: "Hour by hour", week: "Week by week", day: "Day by day" }[d.granularity] || "Day by day";
      const chart = points.length > 1 ? window.OceanTS.chart(`dash-search-${field}`, points, { label: name }) : `<p class="cb-empty">${esc(t("No data in this period."))}</p>`;
      const left = `<div class="cb-hero-l cbx-hero-l"><div class="cb-ch"><h2>${esc(t(name))}</h2><span class="cb-meta">${esc(t(step))}</span>${seg}</div>
        <div class="cb-big"><b>${known(now) ? num(now) : "—"}</b>${window.OceanTS.pill(now, before)}<span>${known(before) ? `${esc(t("vs"))} ${num(before)}` : ""}</span></div>${chart}</div>`;
      const said = OV.sentence(d.answer);
      const steady = d.answer?.kind === "steady" ? `<p class="dash-steady"><span class="cb-d cb-flat">${esc(t("Steady"))}</span><span>${esc(t("Clicks"))} <b>${num(d.answer.before)} → ${num(d.answer.clicks)}</b></span></p>` : "";
      // Steady overall: the pages whose clicks moved most still say where things shifted (from the Pages answer below).
      const movers = !said && d.compare !== "none" && d.compare_from ? pageMovers(D, D.get(`search/breakdown?${OV.query({ dim: "page", show: "all", brand: "all" })}`)) : "";
      const right = `<div class="cb-hero-r dash-moved"><h3>${esc(t("What moved"))}</h3>${said ? `<div class="ov-answer" dir="auto">${said}</div>` : `${steady}${movers}` || `<p class="cb-s">${esc(t("Nothing stands out in this period."))}</p>`}
        <p class="cb-more-under">${D.more({ route: "overview", label: "Open Queries & pages" })}</p></div>`;
      out.push(`<section class="card cb-hero cbx-hero dash-hero" id="dash-search-hero">${left}${right}</section>`);
    }

    /* Row 3: the three Insights numbers. */
    let ins = null;
    if (canIn) {
      const site = UI().siteIdPicked();
      ins = D.get(`insights?group=first&status=open${site ? `&site_id=${encodeURIComponent(site)}` : ""}`);
      const s = ins.data?.summary;
      const head = `<h2 class="dash-section-title">${esc(t("Insights"))}${D.more({ route: "insights" })}</h2>`;
      let body;
      if (D.wait(ins)) body = `<div class="card dash-card"><div class="cb-body">${D.wait(ins)}</div></div>`;
      else if (!s) body = `<div class="card dash-card"><div class="cb-body"><p class="cb-s">${esc(t("Add a site and connect Search Console to get insights."))}</p></div></div>`;
      else if (!s.ran_at) body = `<div class="card dash-card"><div class="cb-body"><p class="cb-s">${esc(t("Nothing worked out yet"))}. ${esc(t("They run daily on their own. Run them now to see the first ones."))}</p></div></div>`;
      else {
        const card = (id, label, value, sub, info) => UI().card({ id, label: esc(t(label)), value: value ?? null, sub: esc(t(sub)), def: false, info, href: "#insights", cls: "in-fig" });
        body = `<section class="tiles lv-cards in-cards dash-in-cards">
          ${card("dash-to-recover", "To recover", s.to_recover, "clicks a month, all tabs", "Clicks a month at stake on the open findings that lost clicks, in every tab. Drops that could be chance are left out.")}
          ${card("dash-to-win", "To win", s.to_win, "clicks a month, all tabs", "Clicks a month at stake on the open chances to win, in every tab, not counting a query or page already counted as a loss.")}
          ${card("dash-fixed", "Done by you", s.done ?? s.fixed, window.INSIGHTS?.wentAwayWords ? window.INSIGHTS.wentAwayWords(s) : "findings, all tabs", "Findings you marked done, or that went away after a task you finished, in the last 30 days. Good news that ended isn't counted.")}
        </section>`;
      }
      out.push(`${head}${body}`);
    }

    /* Row 4: the top 5s. */
    const tops = [];
    if (canOv && !ovBlocked) {
      const compare = d && d.compare !== "none" && Boolean(d.compare_from);
      const bq = D.get(`search/breakdown?${OV.query({ dim: "query", show: "all", brand: "all" })}`);
      const host = UI().siteHostPicked?.() || null;
      tops.push(D.card({
        title: "Queries", meta: esc(t("Clicks")), more: { route: "overview" }, cls: "dash-ov-query",
        body: D.wait(bq) || D.top({
          rows: (bq.data?.rows || []).map((r) => ({
            label: window.KeywordLink ? window.KeywordLink.html(r.name, { host }) : `<span dir="auto">${esc(r.name)}</span>`,
            sub: `${esc(t("Position"))} ${dec1(r.position)} · ${num(r.impressions)} ${esc(t("impressions"))}`,
            value: num(r.clicks), pill: compare ? D.pill(change(r.clicks, r.clicks_before)) : "",
          })),
          empty: "No data in this period.",
        }),
      }));
      const bp = D.get(`search/breakdown?${OV.query({ dim: "page", show: "all", brand: "all" })}`);
      tops.push(D.card({
        title: "Pages", meta: esc(t("Clicks")), more: { route: "overview" }, cls: "dash-ov-page",
        body: D.wait(bp) || D.top({
          rows: (bp.data?.rows || []).map((r) => ({
            label: window.PageLink ? window.PageLink.html(r.name, { text: pathOf(r.name), cls: "mono" }) : esc(pathOf(r.name)),
            sub: `${!host ? `${esc(hostOf(r.name))} · ` : ""}${esc(t("Position"))} ${dec1(r.position)} · ${num(r.impressions)} ${esc(t("impressions"))}`,
            value: num(r.clicks), pill: compare ? D.pill(change(r.clicks, r.clicks_before)) : "",
          })),
          empty: "No data in this period.",
        }),
      }));
      const op = D.get(`search/opportunities?${OV.query({ kind: "almost" })}`);
      const o = op.data;
      tops.push(D.card({
        title: "Almost on page 1", meta: esc(t("Position")), more: { route: "overview", label: "See all opportunities" }, cls: "dash-ov-opportunities",
        body: D.wait(op) || (o?.needs === "more_data" ? `<p class="cb-s">${esc(t("Not enough queries yet."))}</p>` : D.top({
          rows: (o?.rows || []).map((r) => ({
            label: window.KeywordLink ? window.KeywordLink.html(r.name, { host }) : `<span dir="auto">${esc(r.name)}</span>`,
            sub: `${num(r.impressions)} ${esc(t("impressions"))} · ${num(r.clicks)} ${esc(t("clicks"))}`,
            value: dec1(r.position),
          })),
          empty: "Nothing for this choice.",
        })),
      }));
    }
    if (canIn && ins) {
      const rows = ins.data?.rows || [];
      const P = window.INSIGHTS?.parts;
      tops.push(D.card({
        title: "To do first", meta: esc(t("clicks a month")), more: { route: "insights" }, cls: "dash-in-first",
        body: D.wait(ins) || (P ? D.top({
          rows: rows.map((f) => ({
            label: `<span class="dash-in-subject">${P.subjectOf(f)}</span>`,
            sub: `<span class="in-kind-dot fam-${esc(P.kindFamily(f))}" aria-hidden="true"></span>${esc(P.kindName(f))}${!UI().siteHostPicked() && f.host ? ` · ${esc(f.host)}` : ""}`,
            value: known(f.at_stake) ? num(Math.round(f.at_stake)) : "—",
          })),
          empty: "Nothing to do first right now.",
        }) : ""),
      }));
    }
    for (let i = 0; i < tops.length; i += 2) out.push(`<div class="cb-grid dash-pair">${tops.slice(i, i + 2).join("")}</div>`);

    /* Row 5: Google updates, the Overview card itself (it lists every site on All sites, so it gets the full width). */
    // The four newest show here; Queries & pages has the whole list.
    if (canOv && !ovBlocked && OV.updatesCard) {
      const card = OV.updatesCard(), many = (card.match(/class="gu-row/g) || []).length > 4;
      out.push(`<div class="dash-updates${many ? " dash-updates-cut" : ""}">${many ? card.replace(/<\/section>\s*$/, `<p class="dash-updates-more">${D.more({ route: "overview", label: "See all updates" })}</p></section>`) : card}</div>`);
    }
    return `<div class="cbx dash-search">${out.join("")}</div>`;
  }

  /* ---- clicks ---- */
  // Window, capture: before new-menu.js opens the tab, the tab is told which table to show.
  window.addEventListener("click", (e) => {
    const route = UI()?.state?.route;
    if (route !== "search-dash" && route !== "traffic-dash") return;
    const more = e.target.closest?.(".dash-more[data-nm-route]");
    if (more && route === "search-dash") {
      const card = more.closest(".dash-card");
      const OV = window.OV, IN = window.INSIGHTS;
      const tab = card?.classList.contains("dash-ov-page") ? "page" : card?.classList.contains("dash-ov-opportunities") ? "opportunities" : card?.classList.contains("dash-ov-query") ? "query" : null;
      if (OV && tab) { OV.tab = tab; OV.show = "all"; OV.page = 0; OV.sort = null; if (tab === "opportunities") OV.opp = "almost"; }
      if (IN && more.dataset.nmRoute === "insights" && card?.classList.contains("dash-in-first")) { IN.tab = "first"; IN.status = "open"; }
    }
  }, true);
  document.addEventListener("click", (e) => {
    const route = UI()?.state?.route;
    if (route !== "search-dash") return;
    const sw = e.target.closest?.("[data-dash-metric]");
    if (sw) { S.metric = sw.dataset.dashMetric; UI().render({ keepScroll: true }); document.querySelector(`[data-dash-metric="${S.metric}"]`)?.focus({ preventScroll: true }); return; }
    // The Google updates card's "What moved" (overview-view.js listens on Overview only).
    const gu = e.target.closest?.("[data-gu-open]");
    if (gu && window.OV?.gu) {
      const id = gu.dataset.guOpen;
      window.OV.gu.open = window.OV.gu.open === id ? null : id;
      UI().render({ keepScroll: true });
      document.querySelector(`[data-gu-open="${CSS.escape(id)}"]`)?.focus({ preventScroll: true });
    }
  });

  window.AreaDash?.define("traffic", traffic);
  window.AreaDash?.define("search", search);

  window.FR = window.FR || {};
  Object.entries({
    "Visits each day": "Visites par jour", "Visits by channel": "Visites par canal", "See all channels": "Voir tous les canaux",
    "From visit to lead, by channel": "De la visite à la demande, par canal", "Pages that bring leads": "Pages qui apportent des demandes",
    "Referring sites": "Sites référents", "Social networks": "Réseaux sociaux", "of social visits": "des visites des réseaux sociaux",
    "No referring sites in this period.": "Aucun site référent sur cette période.", "No page brought a lead in this period.": "Aucune page n'a apporté de demande sur cette période.",
    "No key events. Mark your forms as key events in GA4.": "Aucun événement clé. Marquez vos formulaires comme événements clés dans GA4.",
    "Nothing stands out in this period.": "Rien ne ressort sur cette période.", "Open Queries & pages": "Ouvrir Requêtes et pages", "Queries & pages": "Requêtes et pages",
    "Almost on page 1": "Presque en page 1", "See all opportunities": "Voir toutes les opportunités", "To do first": "À faire d'abord",
    "Nothing to do first right now.": "Rien à faire en priorité pour l'instant.", "Not enough queries yet.": "Pas encore assez de requêtes.",
    "impressions": "impressions", "clicks": "clics", "visits": "visites", "Position": "Position", "Day by day": "Jour par jour", "Week by week": "Semaine par semaine", "Hour by hour": "Heure par heure",
    "Nothing worked out yet": "Rien de calculé pour l'instant", "Pages that moved most": "Pages qui ont le plus bougé", "See all updates": "Voir toutes les mises à jour", "See why": "Voir pourquoi",
  }).forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });
})();
