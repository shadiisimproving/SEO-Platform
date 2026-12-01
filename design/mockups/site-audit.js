/* Site health's Site audit tab: a whole-site crawl in the manner of Screaming Frog, of any site in the app or any address
   pasted in. Plugged in through window.SiteAudit (see healthPage and render in mockup.js). Talks through COMP.api.

   Answer first: what was read and how many pages have problems, then the problems by group, then every page in one table
   (a few columns, the rest behind Columns), which a problem's "Show pages" filters. The server judges everything
   (seo/siteaudit/checks.py); this screen only shows it. No AI anywhere here. */
(() => {
  "use strict";
  const COMP = window.COMP;
  let UI = null;
  const KEY = "sa-pages"; // the All pages table's pages and search (table-pages.js)
  const POLL_MS = 2000;
  const ANOTHER = "url";

  const sa = {
    started: false, ready: false, failed: "", audits: [], targets: [], areas: [], checks: {}, choices: [100, 500, 2000, 10000], otherPages: 500,
    pick: null, url: "", pages: "default", starting: false, startError: "", openId: null, rows: [], total: 0, rowsFor: "", rowsLoading: false,
    rowsFailed: "", filter: { issue: "", area: "", answer: "" }, sort: { by: "issues", dir: "desc" }, openRow: null, rowDetail: new Map(),
    openAreas: new Set(), timer: null, stopping: false, cols: new Set(),
  };
  /* Columns beyond the first few, chosen by the person and kept in this browser. */
  const EXTRA = [
    ["indexable", "Indexable"], ["title_len", "Title length"], ["meta", "Meta description"], ["meta_len", "Meta length"], ["h1", "H1"],
    ["canonical", "Canonical"], ["lang", "Language"], ["links_in", "Links in"], ["links_out", "Links out"], ["schema_types", "Structured data"],
    ["seconds", "Seconds"], ["bytes", "Size"], ["redirect_to", "Redirects to"],
  ];
  const NUMERIC = new Set(["links_in", "links_out", "seconds", "bytes", "title_len", "meta_len"]);
  const SORTABLE = new Set(["url", "status", "title", "words", "depth", "links_in", "issues", "seconds", "bytes", "title_len", "meta_len"]);
  try { (JSON.parse(localStorage.getItem("sa-cols") || "[]") || []).forEach((c) => sa.cols.add(c)); } catch { /* private window */ }
  const saveCols = () => { try { localStorage.setItem("sa-cols", JSON.stringify([...sa.cols])); } catch { /* private window */ } };

  const SEV = { crit: "Critical", warn: "Warning", info: "Info" };
  const ANSWER_WORDS = {
    redirect: "Redirect", left_scope: "Redirects away", too_many_redirects: "Too many redirects", robots: "Blocked by robots.txt", blocked: "Refused",
    not_html: "Not a page", too_large: "Too large", network_error: "No answer", rate_limited: "Asked to slow down",
  };
  const PHASE_WORDS = { crawl: "Reading pages", sitemap: "Reading the sitemap", images: "Checking image sizes", done: "Judging" };
  const isActive = (a) => Boolean(a) && (a.status === "queued" || a.status === "running");
  const openAudit = () => sa.audits.find((a) => String(a.id) === String(sa.openId)) || null;
  const label = (code) => UI.t(sa.checks[code]?.label || code);
  const sevOf = (code) => sa.checks[code]?.severity || "info";
  const worstOf = (codes) => (codes.some((c) => sevOf(c) === "crit") ? "crit" : codes.some((c) => sevOf(c) === "warn") ? "warn" : codes.length ? "info" : "good");

  // ---- loading ---------------------------------------------------------------------------------------------------
  async function load() {
    try {
      const answer = await COMP.api("GET", "site-audits", null, { fresh: true });
      sa.audits = answer.audits || []; sa.targets = answer.targets || []; sa.areas = answer.areas || []; sa.checks = answer.checks || {};
      sa.choices = answer.page_choices || sa.choices; sa.otherPages = answer.other_sites_pages || sa.otherPages;
      if (sa.pick === null) {
        const siteHost = UI.siteHostPicked?.();
        const here = sa.targets.find((x) => x.host === siteHost) || sa.targets.find((x) => x.kind === "own") || sa.targets[0];
        sa.pick = here ? String(here.id) : ANOTHER;
      }
      if (!openAudit()) sa.openId = sa.audits[0]?.id ?? null;
      sa.failed = "";
    } catch (err) { sa.failed = err.message; }
    sa.ready = true;
    paint();
    follow();
    if (openAudit() && !isActive(openAudit())) loadRows();
  }

  function follow() {
    clearTimeout(sa.timer);
    const a = openAudit();
    if (!isActive(a)) return;
    sa.timer = setTimeout(async () => {
      if (!UI.$("#sa-body")) return;
      try {
        const { audit } = await COMP.api("GET", `site-audits/${a.id}`, null, { fresh: true });
        sa.audits = sa.audits.map((x) => (x.id === audit.id ? audit : x));
        if (!isActive(audit)) { sa.stopping = false; sa.rowsFor = ""; paint(); loadRows(); return; }
        paintProgress();
      } catch { /* the next tick asks again */ }
      follow();
    }, POLL_MS);
  }

  const rowsQuery = () => {
    const s = TP.state(KEY), f = sa.filter;
    const q = new URLSearchParams({ page: String(s.page + 1), size: String(s.per), sort: sa.sort.by, dir: sa.sort.dir });
    if (s.q) q.set("q", s.q);
    if (f.issue) q.set("issue", f.issue);
    if (f.area) q.set("area", f.area);
    if (f.answer) q.set("answer", f.answer);
    return q;
  };

  async function loadRows() {
    const a = openAudit();
    if (!a || isActive(a) || a.status === "failed") return;
    const query = rowsQuery().toString(), want = `${a.id}?${query}`;
    if (sa.rowsFor === want) return;
    sa.rowsFor = want; sa.rowsLoading = true; paintTable();
    try {
      const answer = await COMP.api("GET", `site-audits/${a.id}/pages?${query}`, null, { fresh: true });
      if (sa.rowsFor !== want) return; // a newer filter was asked for meanwhile
      sa.rows = answer.rows || []; sa.total = answer.total || 0; sa.rowsFailed = "";
    } catch (err) { if (sa.rowsFor === want) { sa.rowsFailed = err.message; sa.rowsFor = ""; } }
    sa.rowsLoading = false;
    paintTable();
  }

  // ---- drawing ---------------------------------------------------------------------------------------------------
  function startCard() {
    const { t, esc, icon, num } = UI;
    const own = sa.targets.filter((x) => x.kind === "own"), rivals = sa.targets.filter((x) => x.kind !== "own");
    const option = (x) => `<option value="${x.id}" ${String(x.id) === sa.pick ? "selected" : ""}>${esc(x.host)}</option>`;
    const picked = sa.targets.find((x) => String(x.id) === sa.pick);
    const defaultWords = picked?.kind === "own" ? t("Whole site") : `${t("Up to")} ${num(sa.otherPages)}`;
    const running = picked ? sa.audits.find((a) => isActive(a) && a.host === picked.host) : null;
    return `<section class="card sa-start" aria-labelledby="sa-start-h">
      <div class="card-head"><h2 id="sa-start-h">${t("Audit a website")}</h2></div>
      <div class="sa-in">
      <form class="lc-form sa-form" id="sa-form" novalidate>
        <label class="field sa-field-site"><span class="lbl">${t("Website")}</span>
          <select class="select" id="sa-pick">
            ${own.length ? `<optgroup label="${t("Your sites")}">${own.map(option).join("")}</optgroup>` : ""}
            ${rivals.length ? `<optgroup label="${t("Competitors")}">${rivals.map(option).join("")}</optgroup>` : ""}
            <option value="${ANOTHER}" ${sa.pick === ANOTHER ? "selected" : ""}>${t("Another address…")}</option>
          </select></label>
        ${sa.pick === ANOTHER ? `<label class="field sa-field-url"><span class="lbl">${t("Address")}</span>
          <input class="input ${sa.startError ? "invalid" : ""}" id="sa-url" type="url" placeholder="https://example.com/" value="${esc(sa.url)}" autocomplete="off" spellcheck="false" ${sa.startError ? `aria-invalid="true" aria-describedby="sa-start-err"` : ""}></label>` : ""}
        <label class="field sa-field-pages"><span class="lbl">${t("Pages")}</span>
          <select class="select" id="sa-pages">
            <option value="default" ${sa.pages === "default" ? "selected" : ""}>${esc(defaultWords)}</option>
            ${sa.choices.map((n) => `<option value="${n}" ${String(sa.pages) === String(n) ? "selected" : ""}>${t("Up to")} ${num(n)}</option>`).join("")}
            ${picked?.kind === "own" ? "" : `<option value="all" ${sa.pages === "all" ? "selected" : ""}>${t("Whole site")}</option>`}
          </select></label>
        <button class="btn btn-main" type="submit" id="sa-run" ${sa.starting || running ? "disabled" : ""}>${icon("scan-search")}${t(sa.starting ? "Starting…" : running ? "Running…" : "Run audit")}</button>
      </form>
      ${sa.startError ? `<p class="sa-err" id="sa-start-err" role="alert">${icon("circle-alert")}<span>${esc(t(sa.startError))}</span></p>` : ""}
      <p class="help">${t("Reads every page the links reach, then the sitemap. Follows robots.txt. JavaScript isn't run.")}</p>
      </div>
    </section>`;
  }

  const barShare = (a) => (a.phase === "crawl" ? a.pages_read / Math.max(1, a.pages_read + a.pages_not_read) : a.phase === "images" ? 0.95 : 0.9);
  function progressWords(a) {
    const { t, num, esc } = UI;
    if (a.paused_until) return `${esc(a.host)}: ${t("today's reading budget is used up. It carries on tomorrow.")}`;
    return `${esc(a.host)}: ${t(PHASE_WORDS[a.phase] || "Reading pages")}… ${num(a.pages_read)} ${t(a.pages_read === 1 ? "page read" : "pages read")}${a.phase === "crawl" && a.pages_not_read ? `, ${num(a.pages_not_read)} ${t("waiting")}` : ""}`;
  }
  function progressCard(a) {
    const { t, icon } = UI, stopping = sa.stopping || a.stop_requested;
    return `<section class="card lc-progress sa-progress" role="status" aria-live="polite"><div class="top"><span class="spin-wrap">${icon("refresh-cw", "spin")}</span>
      <div class="lc-progress-words"><b id="sa-progress-text">${progressWords(a)}</b><span class="small sec">${t("Keeps going if you leave.")}</span></div>
      <button class="btn" id="sa-stop" ${stopping ? "disabled" : ""}>${t(stopping ? "Stopping…" : "Stop")}</button></div>
      <div class="tray-bar"><i id="sa-bar" style="--p:${barShare(a)}"></i></div></section>`;
  }
  function paintProgress() {
    const a = openAudit(), text = UI.$("#sa-progress-text");
    if (!a) return;
    if (!text) { paint(); return; }
    UI.setHTML(text, progressWords(a));
    UI.$("#sa-bar")?.style.setProperty("--p", barShare(a));
  }

  function historyPicker() {
    const { t, esc, num } = UI;
    if (sa.audits.length < 2) return "";
    const word = (a) => (a.status === "stopped" ? t("stopped") : a.status === "failed" ? t("failed") : isActive(a) ? t("running") : `${num(a.pages_read)} ${t("pages")}`);
    return `<label class="sa-history"><span class="sr">${t("Earlier audits")}</span><select class="select" id="sa-open">${sa.audits.map((a) => `<option value="${a.id}" ${String(a.id) === String(sa.openId) ? "selected" : ""}>${esc(a.host)} · ${esc(UI.fmtDateOnly(a.finished_at || a.created_at))} · ${esc(word(a))}</option>`).join("")}</select></label>`;
  }

  function factsCard(a) {
    const { t, num, esc, icon, status } = UI, s = a.summary || {};
    const problems = s.pages_with_problems ?? 0;
    const fact = (name, value, sub = "") => `<div class="sa-fact"><dt>${t(name)}</dt><dd class="sa-fact-v tabular">${value}</dd>${sub ? `<dd class="small muted">${sub}</dd>` : ""}</div>`;
    const state = a.status === "stopped" ? status("warn", t("Stopped: what was read")) : a.status === "failed" ? status("crit", t("Failed")) : a.stopped_at_limit ? status("info", t("Page limit reached")) : "";
    const limit = a.max_pages ? `${t("Up to")} ${num(a.max_pages)} ${t("pages")}` : t("Whole site");
    return `<section class="card sa-head" aria-labelledby="sa-head-h">
      <div class="card-head"><h2 id="sa-head-h"><a href="${esc(a.start_url)}" target="_blank" rel="noopener">${esc(a.host)}</a></h2>
        <span class="end sa-head-tools">${state}${historyPicker()}<button class="btn btn-small" id="sa-delete" aria-label="${t("Delete this audit")}" title="${t("Delete this audit")}">${icon("trash-2")}</button></span></div>
      <div class="sa-in">
      <p class="small muted sa-when">${esc(UI.fmtStamp(a.finished_at || a.created_at))} · ${esc(limit)}${a.skipped_robots ? ` · ${num(a.skipped_robots)} ${t("blocked by robots.txt")}` : ""}</p>
      ${a.status === "failed" ? `<p class="sa-err">${icon("circle-alert")}<span>${esc(t(a.error || "No page could be read."))}</span></p>` : `<dl class="sa-facts">
        ${fact("With problems", `<span class="${problems ? "sa-bad" : "sa-good"}">${num(problems)}</span>`, t("pages with a critical or warning problem"))}
        ${fact("Addresses", num(s.pages ?? a.pages_read), `${num(s.html_pages ?? 0)} ${t("pages")} · ${num(s.indexable ?? 0)} ${t("indexable")}`)}
        ${fact("Deepest page", num(s.deepest ?? 0), t("clicks from the start"))}
        ${fact("In the sitemap", num(s.in_sitemap ?? 0), s.images_checked ? `${num(s.images_checked)} ${t("images checked")}` : "")}
      </dl>`}
      </div>
    </section>`;
  }

  function problemsCard(a) {
    const { t, num, esc, icon, status } = UI, counts = a.summary?.counts || {};
    const areaRow = (area) => {
      const found = area.checks.filter((code) => counts[code]), clean = area.checks.filter((code) => !counts[code]);
      const worst = worstOf(found);
      const types = area.key === "schema" ? Object.entries(a.summary?.schema_types || {}) : [];
      const rows = found.map((code) => `<li class="sa-check"><span class="sa-check-what">${esc(label(code))}</span><span class="sa-check-sev">${status(sevOf(code), t(SEV[sevOf(code)]))}</span>
          <span class="tabular sa-check-n">${num(counts[code])} ${t(counts[code] === 1 ? "page" : "pages")}</span>
          <button class="btn btn-small" data-sa-show="${esc(code)}" aria-pressed="${sa.filter.issue === code}">${t("Show pages")}</button></li>`).join("");
      return `<details class="ht-check sa-area" data-sa-area="${esc(area.key)}" ${sa.openAreas.has(area.key) ? "open" : ""}>
        <summary><span class="ht-check-what">${icon("chevron-right", "ht-chev")}<span>${esc(t(area.label))}</span></span>
          <span class="ht-check-sev">${worst === "good" ? status("good", t("None found")) : status(worst, t(SEV[worst]))}</span>
          <span class="ht-check-count tabular">${found.length ? `${num(found.length)} ${t(found.length === 1 ? "problem" : "problems")}` : ""}</span></summary>
        ${types.length ? `<p class="sa-types small"><span class="muted">${t("Found")}:</span> ${types.map(([k, n]) => `<span class="chip sa-type">${esc(k)}<b>${num(n)}</b></span>`).join("")}</p>` : ""}
        ${rows ? `<ul class="sa-checks">${rows}</ul>` : ""}
        ${clean.length ? `<p class="small muted sa-clean">${icon("check")}<span>${t("No problem")}: ${clean.map((c) => esc(label(c))).join(" · ")}</span></p>` : ""}
      </details>`;
    };
    // The groups with the worst problems first, so the answer is at the top.
    const rank = { crit: 0, warn: 1, info: 2, good: 3 };
    const areas = [...sa.areas].sort((x, y) => rank[worstOf(x.checks.filter((c) => counts[c]))] - rank[worstOf(y.checks.filter((c) => counts[c]))]);
    return `<section class="card ht-checks sa-problems" aria-labelledby="sa-problems-h">
      <div class="card-head"><h2 id="sa-problems-h">${t("Problems")}</h2><span class="end small muted">${t("Open a group, then Show pages")}</span></div>
      ${areas.map(areaRow).join("")}
    </section>`;
  }

  const fmtBytes = (n) => (n == null ? "—" : n >= 1e6 ? `${UI.dec(n / 1e6, 1)} MB` : `${UI.num(Math.max(1, Math.round(n / 1000)))} KB`);
  function statusCell(r) {
    const { t, esc } = UI;
    if (r.answer === "ok") return `<span class="sa-code sa-code-ok tabular">${esc(r.status_code || 200)}</span>`;
    const bad = ["gone", "http_error", "server_error"].includes(r.answer);
    if (bad && r.status_code) return `<span class="sa-code sa-code-bad tabular">${esc(r.status_code)}</span>`;
    return `<span class="sa-code ${bad ? "sa-code-bad" : "sa-code-other"}">${esc(t(ANSWER_WORDS[r.answer] || (bad ? "Error" : r.answer)))}</span>`;
  }
  const clip = (value, addr = false) => (value ? `<span class="sa-clip${addr ? " sa-addr" : ""}" title="${UI.esc(value)}">${UI.esc(value)}</span>` : `<span class="muted">—</span>`);
  function cell(r, col) {
    const { t, num, esc, dec } = UI;
    switch (col) {
      case "indexable": return r.indexable ? t("Yes") : `<span class="muted">${t("No")}</span>`;
      case "title_len": return r.title ? num([...r.title].length) : "—";
      case "meta": return clip(r.meta);
      case "meta_len": return r.meta ? num([...r.meta].length) : "—";
      case "h1": return r.h1 ? `${clip(r.h1)}${r.h1_count > 1 ? ` <span class="small muted">+${num(r.h1_count - 1)}</span>` : ""}` : `<span class="muted">—</span>`;
      case "canonical": return clip(r.canonical, true);
      case "lang": return esc(r.lang || "—");
      case "links_in": return num(r.links_in);
      case "links_out": return num(r.links_out);
      case "schema_types": return clip(r.schema_types);
      case "seconds": return r.seconds == null ? "—" : dec(r.seconds, 1);
      case "bytes": return fmtBytes(r.bytes);
      case "redirect_to": return clip(r.redirect_to, true);
      default: return "";
    }
  }
  const sortHead = (id, text, cls = "") => {
    const { t, icon } = UI, on = sa.sort.by === id;
    if (!SORTABLE.has(id)) return `<th scope="col" class="${cls}">${t(text)}</th>`;
    return `<th scope="col" class="${cls}" aria-sort="${on ? (sa.sort.dir === "asc" ? "ascending" : "descending") : "none"}"><button type="button" class="th-btn" data-sa-sort="${id}">${t(text)}${on ? icon(sa.sort.dir === "asc" ? "arrow-up" : "arrow-down") : ""}</button></th>`;
  };

  function tableInner() {
    const { t, num, esc, status } = UI;
    if (sa.rowsFailed) return UI.failCard ? UI.failCard(sa.rowsFailed, { onRetry: () => { sa.rowsFailed = ""; loadRows(); } }) : `<p class="sa-err">${esc(sa.rowsFailed)}</p>`;
    if (sa.rowsLoading && !sa.rows.length) return UI.skeleton ? UI.skeleton("rows", { rows: 6 }) : `<p class="muted">${t("Loading…")}</p>`;
    if (!sa.total) return `<div class="empty sa-empty"><h3>${t("No page matches")}</h3><p>${t("Change the filter or the search.")}</p></div>`;
    const extras = EXTRA.filter(([id]) => sa.cols.has(id));
    const width = 6 + extras.length;
    const body = sa.rows.map((r) => {
      const open = sa.openRow === r.id, worst = worstOf(r.issues);
      return `<tr class="sa-row ${open ? "is-open" : ""}" data-sa-row="${r.id}" tabindex="0" aria-expanded="${open}">
        <td class="sa-url"><span class="sa-addr" title="${esc(r.url)}">${esc(r.url.replace(/^https?:\/\/(www\.)?/, ""))}</span></td>
        <td>${statusCell(r)}</td>
        <td class="sa-title">${r.title ? clip(r.title) : r.answer === "ok" ? `<span class="sa-bad">${t("No title")}</span>` : ""}</td>
        <td class="r tabular">${r.words == null ? "—" : num(r.words)}</td>
        <td class="r tabular">${r.depth == null ? "—" : num(r.depth)}</td>
        ${extras.map(([id]) => `<td class="${NUMERIC.has(id) ? "r tabular" : ""}">${cell(r, id)}</td>`).join("")}
        <td class="r" aria-label="${num(r.issues.length)} ${t(r.issues.length === 1 ? "problem" : "problems")}">${r.issues.length ? status(worst, num(r.issues.length)) : `<span class="muted tabular">0</span>`}</td>
      </tr>${open ? `<tr class="sa-detail-row"><td colspan="${width}">${detailInner(r)}</td></tr>` : ""}`;
    }).join("");
    const s = TP.state(KEY), pages = Math.max(1, Math.ceil(sa.total / s.per));
    const view = { rows: sa.rows, from: s.page * s.per, at: s.page, pages, total: sa.total };
    return `<div class="table-wrap sa-table-wrap ${sa.rowsLoading ? "is-loading" : ""}"><table class="data sa-table" data-tt-off>
      <thead><tr>${sortHead("url", "Address")}${sortHead("status", "Status")}${sortHead("title", "Title")}${sortHead("words", "Words", "r")}${sortHead("depth", "Clicks", "r")}${extras.map(([id, text]) => sortHead(id, text, NUMERIC.has(id) ? "r" : "")).join("")}${sortHead("issues", "Problems", "r")}</tr></thead>
      <tbody>${body}</tbody></table></div>${TP.footer(KEY, view, { noun: t(sa.total === 1 ? "address" : "addresses") })}`;
  }

  function detailInner(r) {
    const { t, esc, num, icon, status } = UI, d = sa.rowDetail.get(r.id);
    if (!d) return `<div class="sa-detail"><p class="muted small">${t("Loading…")}</p></div>`;
    if (d.failed) return `<div class="sa-detail"><p class="sa-err">${esc(d.failed)}</p></div>`;
    const list = (items) => `<ul class="sa-list">${items.join("")}</ul>`;
    const link = (u) => `<a href="${esc(u)}" target="_blank" rel="noopener" class="sa-addr">${esc(u)}</a>`;
    const problems = d.issues.length
      ? list(d.issues.map((c) => `<li>${status(sevOf(c), t(SEV[sevOf(c)]))} <span>${esc(label(c))}</span>${(d.same_as || {})[c] ? `<div class="small muted sa-same">${t("Same as")}: ${d.same_as[c].map(link).join(", ")}</div>` : ""}</li>`))
      : `<p class="small muted">${t("No problem found on this address.")}</p>`;
    const schema = d.schema.length || d.schema_invalid || d.microdata.length ? list([
      ...d.schema.map((s) => `<li><b>${esc(s.type)}</b> ${s.missing.length ? `<span class="sa-bad">${t("missing")}: ${esc(s.missing.join(", "))}</span>` : `<span class="muted">${t(s.checked ? "all required fields" : "no rule for this type")}</span>`}</li>`),
      ...(d.schema_invalid ? [`<li class="sa-bad">${num(d.schema_invalid)} ${t(d.schema_invalid === 1 ? "JSON-LD block can't be read" : "JSON-LD blocks can't be read")}</li>`] : []),
      ...(d.microdata.length ? [`<li><span class="muted">${t("Microdata")}:</span> ${esc(d.microdata.join(", "))}</li>`] : []),
    ]) : `<p class="small muted">${t("None on this page.")}</p>`;
    const hreflang = d.hreflang.length ? list(d.hreflang.map((h) => `<li><b class="tabular">${esc(h.code)}</b> ${h.url ? link(h.url) : ""}${h.problem ? ` <span class="sa-bad">${esc(t(h.problem))}</span>` : ""}</li>`)) : "";
    const facts = [
      ["Canonical", d.canonical ? link(d.canonical) : `<span class="muted">${t("None")}</span>`],
      ["Language", esc(d.lang || "—")], ["Links in", num(d.links_in)], ["Links out", num(d.links_out)],
      ["Images", `${num(d.images.length)}${d.images_no_alt ? ` · ${num(d.images_no_alt)} ${t("without alt")}` : ""}`],
      ["Seconds", d.seconds == null ? "—" : UI.dec(d.seconds, 2)], ["Size", fmtBytes(d.bytes)],
      ...(d.redirect_to ? [["Redirects to", esc(d.redirect_to)]] : []),
      ...(d.http_links || d.http_files ? [["http:// on https", `${num(d.http_links)} ${t("links")} · ${num(d.http_files)} ${t("files")}`]] : []),
    ].map(([k, v]) => `<div><dt>${t(k)}</dt><dd>${v}</dd></div>`).join("");
    return `<div class="sa-detail">
      <div class="sa-detail-head">${link(d.url)}<a class="btn btn-small" href="${esc(d.url)}" target="_blank" rel="noopener">${t("Open page")}${icon("external-link")}</a></div>
      <div class="sa-detail-grid">
        <div><h3 class="ht-sub">${t("Problems")}</h3>${problems}</div>
        <div><h3 class="ht-sub">${t("Structured data")}</h3>${schema}${hreflang ? `<h3 class="ht-sub">hreflang</h3>${hreflang}` : ""}</div>
        <div><h3 class="ht-sub">${t("Facts")}</h3><dl class="sa-dl">${facts}</dl>
          ${d.linked_from.length ? `<h3 class="ht-sub">${t("Linked from")}</h3>${list(d.linked_from.slice(0, 8).map((u) => `<li>${link(u)}</li>`))}${d.linked_from.length > 8 ? `<p class="small muted">${t("and")} ${num(d.linked_from.length - 8)} ${t("more")}</p>` : ""}` : ""}</div>
      </div></div>`;
  }

  function tableCard(a) {
    const { t, esc, icon } = UI, f = sa.filter;
    const answerOpts = [["", "All addresses"], ["indexable", "Indexable pages"], ["ok", "Pages that answered"], ["redirect", "Redirects"], ["error", "Errors"], ["other", "Not read"]];
    const chipFor = f.issue ? label(f.issue) : f.area ? t(sa.areas.find((x) => x.key === f.area)?.label || f.area) : "";
    const params = rowsQuery(); ["page", "size", "sort", "dir"].forEach((k) => params.delete(k));
    return `<section class="card sa-pages" id="sa-all-pages" aria-labelledby="sa-pages-h">
      <div class="card-head"><h2 id="sa-pages-h">${t("All pages")}</h2>
        <span class="end sa-tools">
          <details class="sa-cols"><summary class="btn btn-small">${icon("columns-3")}${t("Columns")}</summary>
            <div class="sa-cols-menu" role="group" aria-label="${t("Columns")}">${EXTRA.map(([id, text]) => `<label class="opt"><input type="checkbox" class="chk" data-sa-col="${id}" ${sa.cols.has(id) ? "checked" : ""}>${t(text)}</label>`).join("")}</div></details>
          <a class="btn btn-small" id="sa-export" href="/api/site-audits/${a.id}/export?${esc(params.toString())}" download>${icon("download")}${t("Export CSV")}</a>
        </span></div>
      <div class="sa-filters sa-in">
        ${TP.search(KEY, t("Search addresses, titles, H1"))}
        <label class="sa-answer"><span class="sr">${t("Show")}</span><select class="select" id="sa-answer">${answerOpts.map(([v, w]) => `<option value="${v}" ${f.answer === v ? "selected" : ""}>${t(w)}</option>`).join("")}</select></label>
        ${chipFor ? `<span class="chip sa-filter-chip" aria-pressed="true">${esc(chipFor)}<button type="button" class="sa-chip-x" id="sa-clear" aria-label="${t("Clear the problem filter")}">${icon("x")}</button></span>` : ""}
      </div>
      <div id="sa-table">${tableInner()}</div>
    </section>`;
  }

  function view() {
    const { t, esc } = UI;
    if (!sa.ready) return UI.skeleton ? UI.skeleton("rows", { rows: 4 }) : `<p class="muted">${t("Loading…")}</p>`;
    if (sa.failed) return UI.failCard ? UI.failCard(sa.failed, { onRetry: () => { sa.failed = ""; sa.ready = false; paint(); load(); } }) : `<p class="sa-err">${esc(sa.failed)}</p>`;
    const a = openAudit();
    const html = startCard();
    if (!a) return html + `<div class="table-wrap"><div class="empty"><h3>${t("No audit yet")}</h3><p>${t("Pick a website above and press Run audit.")}</p></div></div>`;
    if (isActive(a)) return html + progressCard(a) + (sa.audits.length > 1 ? `<section class="card sa-head"><div class="card-head"><h2>${t("Earlier audits")}</h2><span class="end">${historyPicker()}</span></div></section>` : "");
    if (a.status === "failed") return html + factsCard(a);
    return html + factsCard(a) + problemsCard(a) + tableCard(a);
  }

  function paint() {
    const box = UI?.$("#sa-body");
    if (!box) return;
    const focused = document.activeElement?.id;
    UI.setHTML(box, view());
    const again = focused ? box.querySelector(`#${CSS.escape(focused)}`) : null;
    if (again) again.focus();
  }
  function paintTable() {
    const box = UI?.$("#sa-table");
    if (box) UI.setHTML(box, tableInner());
  }

  // ---- actions ---------------------------------------------------------------------------------------------------
  async function startAudit() {
    sa.startError = "";
    const body = {};
    if (sa.pick === ANOTHER) {
      const url = (UI.$("#sa-url")?.value || "").trim();
      sa.url = url;
      if (!url) { sa.startError = "Enter the address."; paint(); UI.$("#sa-url")?.focus(); return; }
      body.url = url;
    } else body.site_id = Number(sa.pick);
    if (sa.pages !== "default") body.max_pages = sa.pages === "all" ? null : Number(sa.pages);
    sa.starting = true; paint();
    try {
      const { audit_id: id } = await COMP.api("POST", "site-audits", body);
      sa.openId = id; sa.rows = []; sa.total = 0; sa.rowsFor = ""; sa.openRow = null;
      sa.filter = { issue: "", area: "", answer: "" }; TP.state(KEY).q = ""; TP.reset(KEY);
      UI.toast?.(UI.t("Audit started"));
      sa.starting = false;
      await load();
    } catch (err) {
      sa.starting = false; sa.startError = err.message; paint();
    }
  }

  async function openRowDetail(id) {
    const a = openAudit();
    sa.openRow = sa.openRow === id ? null : id;
    paintTable();
    if (sa.openRow === null || sa.rowDetail.has(id)) return;
    try { sa.rowDetail.set(id, await COMP.api("GET", `site-audits/${a.id}/pages/${id}`)); } catch (err) { sa.rowDetail.set(id, { failed: err.message }); }
    paintTable();
    UI.$(`[data-sa-row="${id}"]`)?.focus({ preventScroll: true });
  }

  const showFilter = () => { sa.openRow = null; TP.reset(KEY); paint(); loadRows(); };

  function bind() {
    TP.on(KEY, () => { sa.openRow = null; loadRows(); });
    document.addEventListener("submit", (event) => {
      if (event.target.id !== "sa-form") return;
      event.preventDefault();
      startAudit();
    });
    document.addEventListener("change", (event) => {
      const el = event.target;
      if (!el.closest?.("#sa-body")) return;
      if (el.id === "sa-pick") { sa.pick = el.value; sa.pages = "default"; sa.startError = ""; paint(); if (sa.pick === ANOTHER) UI.$("#sa-url")?.focus(); }
      else if (el.id === "sa-pages") sa.pages = el.value;
      else if (el.id === "sa-open") { sa.openId = Number(el.value); sa.rowsFor = ""; sa.rows = []; sa.total = 0; sa.rowDetail.clear(); sa.filter = { issue: "", area: "", answer: "" }; showFilter(); follow(); }
      else if (el.id === "sa-answer") { sa.filter.answer = el.value; sa.openRow = null; TP.reset(KEY); loadRows(); }
      else if (el.dataset.saCol) { if (el.checked) sa.cols.add(el.dataset.saCol); else sa.cols.delete(el.dataset.saCol); saveCols(); paintTable(); }
    });
    document.addEventListener("input", (event) => {
      if (event.target.id !== "sa-url") return;
      sa.url = event.target.value;
      if (sa.startError) { sa.startError = ""; event.target.classList.remove("invalid"); event.target.removeAttribute("aria-invalid"); UI.$("#sa-start-err")?.remove(); }
    });
    document.addEventListener("toggle", (event) => {
      const area = event.target.dataset?.saArea;
      if (!area) return;
      if (event.target.open) sa.openAreas.add(area); else sa.openAreas.delete(area);
    }, true);
    document.addEventListener("click", async (event) => {
      if (!event.target.closest?.("#sa-body")) return;
      const show = event.target.closest("[data-sa-show]");
      if (show) {
        const code = show.dataset.saShow;
        sa.filter.issue = sa.filter.issue === code ? "" : code; sa.filter.area = "";
        showFilter();
        UI.$("#sa-all-pages")?.scrollIntoView({ block: "start", behavior: UI.reduceMotion() ? "auto" : "smooth" });
        return;
      }
      if (event.target.closest("#sa-clear")) { sa.filter.issue = ""; sa.filter.area = ""; showFilter(); UI.$("#sa-answer")?.focus(); return; }
      const sort = event.target.closest("[data-sa-sort]");
      if (sort) {
        const by = sort.dataset.saSort;
        sa.sort = sa.sort.by === by ? { by, dir: sa.sort.dir === "desc" ? "asc" : "desc" } : { by, dir: ["url", "title", "status"].includes(by) ? "asc" : "desc" };
        sa.openRow = null; TP.reset(KEY); loadRows();
        return;
      }
      const row = event.target.closest("[data-sa-row]");
      if (row && !event.target.closest("a, button")) { openRowDetail(Number(row.dataset.saRow)); return; }
      if (event.target.closest("#sa-stop")) {
        const a = openAudit();
        sa.stopping = true;
        const button = UI.$("#sa-stop");
        if (button) { button.disabled = true; button.textContent = UI.t("Stopping…"); }
        try { await COMP.api("POST", `site-audits/${a.id}/stop`); } catch (err) { sa.stopping = false; UI.toast?.(err.message); paint(); }
        return;
      }
      if (event.target.closest("#sa-delete")) {
        const a = openAudit();
        const ok = UI.confirmDanger
          ? await UI.confirmDanger({ title: UI.t("Delete this audit?"), body: `${a.host} · ${UI.fmtDateOnly(a.finished_at || a.created_at)}`, confirm: UI.t("Delete") })
          : window.confirm(UI.t("Delete this audit?"));
        if (!ok) return;
        try { await COMP.api("DELETE", `site-audits/${a.id}`); sa.openId = null; sa.rowsFor = ""; sa.rowDetail.clear(); await load(); } catch (err) { UI.toast?.(err.message); }
      }
    });
    // The Columns menu closes like any menu: a click outside it, or Escape.
    document.addEventListener("pointerdown", (event) => {
      const menu = document.querySelector(".sa-cols[open]");
      if (menu && !menu.contains(event.target)) menu.open = false;
    });
    document.addEventListener("keydown", (event) => {
      if (event.key === "Escape") {
        const menu = document.querySelector(".sa-cols[open]");
        if (menu) { menu.open = false; menu.querySelector("summary")?.focus(); return; }
      }
      const row = event.target.closest?.("[data-sa-row]");
      if (row && event.target === row && (event.key === "Enter" || event.key === " ")) { event.preventDefault(); openRowDetail(Number(row.dataset.saRow)); }
    });
  }

  window.SiteAudit = {
    init(helpers) { UI = helpers; bind(); },
    body: () => `<div id="sa-body">${view()}</div>`,
    after() { if (!sa.started) { sa.started = true; load(); } else { follow(); loadRows(); } },
    paint,
  };

  Object.assign(window.FR = window.FR || {}, {
    "Audit a website": "Auditer un site", "Your sites": "Vos sites", "Competitors": "Concurrents", "Another address…": "Une autre adresse…",
    "Address": "Adresse", "Whole site": "Tout le site", "Up to": "Jusqu'à", "Run audit": "Lancer l'audit",
    "Starting…": "Démarrage…", "Running…": "En cours…", "Enter the address.": "Saisissez l'adresse.",
    "Reads every page the links reach, then the sitemap. Follows robots.txt. JavaScript isn't run.": "Lit chaque page atteinte par les liens, puis le sitemap. Respecte robots.txt. Le JavaScript n'est pas exécuté.",
    "today's reading budget is used up. It carries on tomorrow.": "le budget de lecture du jour est épuisé. Reprise demain.",
    "Reading pages": "Lecture des pages", "Reading the sitemap": "Lecture du sitemap", "Checking image sizes": "Vérification du poids des images", "Judging": "Analyse",
    "page read": "page lue", "pages read": "pages lues", "waiting": "en attente", "Earlier audits": "Audits précédents", "stopped": "arrêté", "failed": "échoué", "running": "en cours",
    "Stopped: what was read": "Arrêté : ce qui a été lu", "Failed": "Échec", "Page limit reached": "Limite de pages atteinte", "Delete this audit": "Supprimer cet audit",
    "Delete this audit?": "Supprimer cet audit ?", "blocked by robots.txt": "bloquées par robots.txt", "No page could be read.": "Aucune page n'a pu être lue.",
    "Addresses": "Adresses", "indexable": "indexables", "With problems": "Avec problèmes", "pages with a critical or warning problem": "pages avec un problème critique ou un avertissement",
    "Deepest page": "Page la plus profonde", "clicks from the start": "clics depuis le départ", "In the sitemap": "Dans le sitemap", "images checked": "images vérifiées",
    "Open a group, then Show pages": "Ouvrez un groupe, puis Voir les pages", "problem": "problème", "problems": "problèmes", "Found": "Trouvé", "Show pages": "Voir les pages", "No problem": "Aucun problème",
    "Critical": "Critique", "Warning": "Avertissement", "Info": "Info", "Yes": "Oui", "No": "Non", "No title": "Pas de titre",
    "Redirect": "Redirection", "Redirects away": "Redirige ailleurs", "Too many redirects": "Trop de redirections", "Refused": "Refusée",
    "Not a page": "Pas une page", "Too large": "Trop lourde", "No answer": "Pas de réponse", "Asked to slow down": "Demande de ralentir", "Error": "Erreur",
    "No page matches": "Aucune page ne correspond", "Change the filter or the search.": "Changez le filtre ou la recherche.", "Status": "Statut", "Title": "Titre", "Words": "Mots",
    "Clicks": "Clics", "address": "adresse", "addresses": "adresses", "All pages": "Toutes les pages", "Columns": "Colonnes", "Export CSV": "Exporter en CSV",
    "Search addresses, titles, H1": "Chercher adresses, titres, H1", "Show": "Afficher", "Clear the problem filter": "Retirer le filtre", "All addresses": "Toutes les adresses",
    "Indexable pages": "Pages indexables", "Pages that answered": "Pages qui répondent", "Errors": "Erreurs", "Not read": "Non lues",
    "No audit yet": "Aucun audit", "Pick a website above and press Run audit.": "Choisissez un site ci-dessus et lancez l'audit.", "Audit started": "Audit lancé",
    "Title length": "Longueur du titre", "Meta length": "Longueur meta", "Canonical": "Canonique", "Language": "Langue",
    "Links in": "Liens entrants", "Links out": "Liens sortants", "Structured data": "Données structurées", "Seconds": "Secondes", "Size": "Poids", "Redirects to": "Redirige vers",
    "Same as": "Identique à", "No problem found on this address.": "Aucun problème sur cette adresse.", "missing": "manque", "all required fields": "tous les champs requis",
    "no rule for this type": "pas de règle pour ce type", "JSON-LD block can't be read": "bloc JSON-LD illisible", "JSON-LD blocks can't be read": "blocs JSON-LD illisibles",
    "Microdata": "Microdonnées", "None on this page.": "Aucune sur cette page.", "None": "Aucune", "without alt": "sans alt", "links": "liens", "files": "fichiers",
    "Open page": "Ouvrir la page", "Facts": "Infos", "Linked from": "Liée depuis",
    "Errors and redirects": "Erreurs et redirections", "Titles and descriptions": "Titres et descriptions", "Canonical and languages": "Canonique et langues",
    "Links and structure": "Liens et structure", "Duplicate content": "Contenu dupliqué", "Images and page weight": "Images et poids des pages",
    "Error pages (4xx)": "Pages en erreur (4xx)", "Server errors (5xx)": "Erreurs serveur (5xx)", "Refused by the site (401, 403, bot check)": "Refusées par le site (401, 403, anti-robot)",
    "Redirects to another website": "Redirige vers un autre site", "More than 2 redirects in a row": "Plus de 2 redirections à la suite",
    "Hidden from search engines (noindex)": "Cachées aux moteurs (noindex)", "Slower than 3 seconds": "Plus lentes que 3 secondes", "Needs JavaScript to show its text": "Texte visible seulement avec JavaScript",
    "Same title as another page": "Même titre qu'une autre page", "Title over 60 characters": "Titre de plus de 60 caractères", "Title under 30 characters": "Titre de moins de 30 caractères",
    "Title the same as the H1": "Titre identique au H1", "Same meta description as another page": "Même meta description qu'une autre page",
    "Meta description over 155 characters": "Meta description de plus de 155 caractères", "Meta description under 70 characters": "Meta description de moins de 70 caractères",
    "No H1": "Pas de H1", "More than one H1": "Plusieurs H1", "No structured data": "Pas de données structurées",
    "Structured data that can't be read (broken JSON-LD)": "Données structurées illisibles (JSON-LD cassé)", "Structured data missing required fields": "Données structurées sans champs requis",
    "No canonical": "Pas de canonique", "Canonical points to another page": "Canonique vers une autre page", "Canonical points to a redirect, an error or a noindex page": "Canonique vers une redirection, une erreur ou une page noindex",
    "hreflang with a wrong language or region code": "hreflang avec un code de langue ou de pays faux", "hreflang without a link to itself": "hreflang sans lien vers elle-même",
    "hreflang the other page doesn't link back to": "hreflang sans lien de retour", "hreflang to a redirect or an error page": "hreflang vers une redirection ou une erreur",
    "Orphan pages: in the sitemap, linked from nowhere": "Pages orphelines : dans le sitemap, liées de nulle part", "More than 3 clicks from the start page": "Plus de 3 clics depuis la page de départ",
    "Only one internal link to it": "Un seul lien interne vers elle", "Links to a page that redirects": "Liens vers une page qui redirige", "Links to an error page": "Liens vers une page en erreur",
    "http:// links on an https page": "Liens http:// sur une page https", "http:// images or scripts on an https page": "Images ou scripts http:// sur une page https",
    "Same text as another page": "Même texte qu'une autre page", "Almost the same text as another page": "Presque le même texte qu'une autre page", "Under 200 words": "Moins de 200 mots",
    "Images without alt": "Images sans alt", "Images over 100 KB": "Images de plus de 100 Ko", "Images that don't load": "Images qui ne chargent pas", "HTML over 500 KB": "HTML de plus de 500 Ko",
    "unknown language": "langue inconnue", "unknown region": "pays inconnu", "uses _ instead of -": "utilise _ au lieu de -", "too many parts": "trop de parties", "UK is not a region code: use GB": "UK n'est pas un code pays : utilisez GB",
    "Not a website address.": "Ce n'est pas une adresse de site.", "Not a public website.": "Ce n'est pas un site public.", "An audit of this website is already running.": "Un audit de ce site est déjà en cours.",
    "Pick a website or paste an address, not both.": "Choisissez un site ou collez une adresse, pas les deux.",
  });
})();
