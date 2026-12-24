/* Backlinks → Bought links (plan-seo-command-center-mickaz-features-and-ai-brand.md, step 3).

   Bought links: the links paid for, one card per keyword they were bought for, answer first: billed of the overall budget,
   what they really cost, how many. A card opens its links: day placed, site, status, anchor, billed / real cost, and the
   keyword's Search Console position 28 days before → 28 days after (seo/backlinks/bought.py). Edit opens the usual
   backlink form; Duplicate opens it filled in but for the source page; Delete asks first, like the Done list.

   Boost URL was removed (owner, 2026-12-24): the boosts logged before stay in the database.

   mockup.js draws the section tabs and calls BoughtLinks.body(); this file fetches and draws the rest. */
(function () {
  const fr = {
    "Bought links": "Liens achetés", "Billed": "Facturé", "Real cost": "Coût réel", "What you were billed": "Ce qu'on vous a facturé",
    "Pick a site to see its bought links.": "Choisissez un site pour voir ses liens achetés.",
    "Couldn't load the bought links.": "Impossible de charger les liens achetés.",
    "of {total}": "sur {total}", "links": "liens", "1 link": "1 lien", "{n} links": "{n} liens", "Set an overall budget": "Définir un budget global", "Overall budget": "Budget global", "Change": "Modifier",
    "No prices yet: Edit a link to add what you were billed and what it really cost.": "Pas encore de prix : modifiez un lien pour ajouter le montant facturé et le coût réel.",
    "Position: Search Console, 28 days before each link against 28 days after. Correlation, not proof.": "Position : Search Console, 28 jours avant chaque lien contre 28 jours après. Corrélation, pas preuve.",
    "No keyword": "Sans mot-clé", "Placed": "Posé", "Site": "Site", "Anchor": "Ancre", "Price": "Prix", "Before → after": "Avant → après", "Actions": "Actions",
    "Edit": "Modifier", "Duplicate": "Dupliquer", "Delete": "Supprimer", "See the chart": "Voir la courbe", "Ready on {d}": "Prêt le {d}", "Not enough data": "Pas assez de données",
    "No date": "Sans date", "first link → now": "premier lien → maintenant", "Pending": "En attente", "No bought links yet": "Pas encore de liens achetés",
    "Links you log in Done, with a keyword, show here with what they cost and what they did.": "Les liens notés dans Fait, avec un mot-clé, s'affichent ici avec leur coût et leur effet.",
    "Save": "Enregistrer", "Cancel": "Annuler", "Currency": "Devise", "Saved": "Enregistré", "Delete this backlink?": "Supprimer ce backlink ?",
    // Plain words other screens may also read from the shared dictionary.
    "Page": "Page", "Keywords": "Mots-clés", "One per line": "Un par ligne", "Start": "Début", "End": "Fin", "Source": "Source", "Note": "Note",
    "ads": "publicité", "social": "réseaux sociaux", "newsletter": "newsletter", "other": "autre", "running": "en cours",
    "Visits": "Visites", "during": "pendant",
    "waiting": "en attente", "{n} pending": "{n} en attente",
  };
  Object.keys(fr).forEach((k) => { if (window.FR && window.FR[k] === undefined) window.FR[k] = fr[k]; });

  const B = { data: {}, open: new Set() };
  const UIx = () => window.UI;
  const t = (w) => UIx().t(w), esc = (s) => UIx().esc(s), icon = (n, c) => UIx().icon(n, c), num = (n) => UIx().num(n), dec = (n) => UIx().dec(n);
  const api = (...a) => window.COMP.api(...a);
  const SYMBOL = { EUR: "€", USD: "$", GBP: "£", AED: "AED" };
  const money = (value, currency) => {
    if (value === null || value === undefined) return "—";
    const n = num(Math.round(value));
    if (!currency) return n;
    return currency === "USD" || currency === "GBP" ? `${SYMBOL[currency]}${n}` : `${n} ${SYMBOL[currency] || currency}`;
  };
  // One amount per currency, never added across currencies (bought.py by_currency); "—" when no link has that price.
  const perCurrency = (groups, field) => (groups || []).filter((g) => g[field] !== null && g[field] !== undefined).map((g) => money(g[field], g.currency));
  const moneyLine = (groups, field) => { const parts = perCurrency(groups, field); return parts.length ? parts.join(" · ") : "—"; };
  const fmt = (d) => UIx().fmtDay(d, { day: "numeric", month: "short" });
  const redraw = () => { if (UIx().state.route === "backlinks") UIx().render({ keepScroll: true }); };
  // Edits, deletes and imports change window.BACKLINKS: the same links drawn again ask the server again.
  const linksStamp = () => (window.BACKLINKS || []).map((b) => `${b.serverId}|${b.status}|${b.placed}|${b.keyword}|${b.cost}|${b.billed}`).join(";");

  function load(siteId) {
    const store = B.data, key = `${siteId}|${linksStamp()}`;
    if (!store[key]) {
      store[key] = "loading";
      api("GET", `backlinks/bought?site_id=${siteId}`)
        .then((answer) => { store[key] = answer; redraw(); })
        .catch((err) => { store[key] = { error: err.message || "error" }; redraw(); });
    }
    return store[key];
  }

  /* ---- Bought links -------------------------------------------------------------------------------------------------------- */
  function effectCell(e, short = false) {
    if (!e || e.state === "no_keyword" || e.state === "no_date" || e.state === "no_data") return `<span class="muted">—</span>`;
    if (e.state === "waiting") return `<span class="small muted">${esc(t("Ready on {d}").replace("{d}", fmt(e.ready_on)))}</span>`;
    if (e.state === "few") return `<span class="small muted" data-tip="${esc(t("Not enough data"))}">${short ? "?" : esc(t("Not enough data"))}</span>`;
    const r = (v) => Math.max(1, Math.round(v)), moved = r(e.before) - r(e.after);
    return `<span class="bgt-eff nowrap"><span class="tabular">${r(e.before)} → ${r(e.after)}</span>${moved ? `<span class="kwb-mv ${moved > 0 ? "up" : "down"}">${moved > 0 ? "+" : "−"}${Math.abs(moved)}</span>` : `<span class="kwb-mv same"><span aria-hidden="true">=</span><span class="sr">${esc(t("No change"))}</span></span>`}</span>`;
  }
  const statusWord = (s) => (s === "planned" ? UIx().status("planned", t("Pending")) : UIx().linkStatus(s));
  const linkOf = (row) => (window.BACKLINKS || []).find((b) => b.serverId === row.id);

  function body() {
    const siteId = UIx().siteIdPicked?.();
    if (!siteId) return `<div class="table-wrap"><div class="empty"><h3>${t("Bought links")}</h3><p>${t("Pick a site to see its bought links.")}</p></div></div>`;
    const d = load(siteId);
    if (d === "loading") return UIx().skeleton ? UIx().skeleton("page", { tiles: 3, chart: false, rows: 4 }) : `<p class="muted">${t("Loading…")}</p>`;
    if (d.error) return UIx().failCard(d.error, { title: "Couldn't load the bought links.", onRetry: () => { B.data = {}; redraw(); } });
    if (!d.cards.length) return `<div class="table-wrap"><div class="empty"><h3>${t("No bought links yet")}</h3><p>${t("Links you log in Done, with a keyword, show here with what they cost and what they did.")}</p></div></div>`;
    const cur = d.currency, total = d.budget?.total ?? null, by = d.totals.by_currency || [];
    // The budget bar compares only what was billed in the budget's own currency.
    const billedHere = by.filter((g) => g.currency === cur).reduce((s, g) => s + (g.billed || 0), 0);
    const share = total ? Math.min(100, (billedHere / total) * 100) : 0;
    const priced = by.length > 0;
    const pending = d.totals.pending || 0;
    const top = `<section class="bgt-top card" aria-label="${esc(t("Bought links"))}">
      <div class="bgt-fig"><span class="bgt-label">${t("Billed")}</span><span class="bgt-num tabular">${moneyLine(by, "billed")}</span>${total ? `<span class="bgt-of">${esc(t("of {total}").replace("{total}", money(total, cur)))}</span>` : ""}
        <button type="button" class="link-btn" data-bgt-budget>${total ? t("Change") : t("Set an overall budget")}</button></div>
      <div class="bgt-fig"><span class="bgt-label">${t("Real cost")}</span><span class="bgt-num tabular">${moneyLine(by, "cost")}</span></div>
      <div class="bgt-fig"><span class="bgt-label">${t("Bought links")}</span><span class="bgt-num tabular">${num(d.totals.links)}</span>${pending ? `<span class="bgt-of">${esc(t("{n} pending").replace("{n}", num(pending)))}</span>` : ""}</div>
      ${total ? `<div class="bgt-bar" role="img" aria-label="${esc(`${money(billedHere, cur)} ${t("of {total}").replace("{total}", money(total, cur))}`)}"><span style="width:${share.toFixed(1)}%"></span></div>` : ""}
    </section>
    ${priced ? "" : `<p class="note">${icon("info")}<span>${t("No prices yet: Edit a link to add what you were billed and what it really cost.")}</span></p>`}
    <p class="small muted bgt-why">${t("Position: Search Console, 28 days before each link against 28 days after. Correlation, not proof.")}</p>`;
    const cards = d.cards.map((c, i) => {
      const id = `bgt-${i}`, open = B.open.has(c.keyword || "");
      const head = `<button type="button" class="bgt-head" data-bgt-open="${esc(c.keyword || "")}" aria-expanded="${open}" aria-controls="${id}">
        ${icon(open ? "chevron-down" : "chevron-right")}<span class="bgt-kw" dir="auto">${c.keyword ? esc(c.keyword) : `<span class="muted">${t("No keyword")}</span>`}</span>
        <span class="bgt-count">${esc(c.count === 1 ? t("1 link") : t("{n} links").replace("{n}", num(c.count)))}</span>
        <span class="bgt-money tabular">${(c.by_currency || []).length ? `${moneyLine(c.by_currency, "billed")} <span class="muted">/ ${moneyLine(c.by_currency, "cost")}</span>` : '<span class="muted">—</span>'}</span>
        <span class="bgt-card-eff" data-tip="${esc(t("first link → now"))}">${effectCell(c.effect, true)}</span></button>`;
      if (!open) return `<section class="bgt-card">${head}</section>`;
      const rows = c.links.map((x) => `<tr>
        <td data-label="${t("Placed")}" class="nowrap">${x.placed_day ? esc(fmt(x.placed_day)) : `<span class="muted" data-tip="${esc(x.placed || "")}">${t("No date")}</span>`}</td>
        <td data-label="${t("Site")}"><span class="with-logo">${UIx().siteLogo ? UIx().siteLogo(x.domain) : ""}<a href="${esc(x.source_url)}" target="_blank" rel="noopener" dir="auto">${esc(x.domain)}</a></span></td>
        <td data-label="${t("Status")}">${statusWord(x.status)}</td>
        <td data-label="${t("Anchor")}" dir="auto">${x.anchor ? esc(x.anchor) : '<span class="muted">—</span>'}</td>
        <td data-label="${t("Price")}" class="r tabular nowrap">${x.billed !== null || x.cost !== null ? `${money(x.billed, x.currency || cur)} <span class="muted">/ ${money(x.cost, x.currency || cur)}</span>` : '<span class="muted">—</span>'}</td>
        <td data-label="${t("Before → after")}" class="r">${effectCell(x.effect)}</td>
        <td class="r nowrap bgt-acts"><button type="button" class="btn btn-small" data-bgt-edit="${x.id}">${t("Edit")}</button><button type="button" class="btn btn-small" data-bgt-dup="${x.id}">${t("Duplicate")}</button><button type="button" class="icon-btn danger" data-bgt-del="${x.id}" aria-label="${esc(`${t("Delete")}: ${x.domain}`)}" data-tip="${esc(t("Delete"))}">${icon("trash-2")}</button></td>
      </tr>`).join("");
      return `<section class="bgt-card is-open">${head}<div id="${id}" class="bgt-body">
        ${c.keyword_id ? `<p class="bgt-chart"><a class="link-btn" href="#keywords?site=${encodeURIComponent(d.host)}&amp;kw=${encodeURIComponent(`${d.site_id}:${c.keyword_id}`)}">${icon("trending-up")}${t("See the chart")}</a></p>` : ""}
        <div class="table-wrap"><table class="data bgt-table"><thead><tr><th scope="col">${t("Placed")}</th><th scope="col">${t("Site")}</th><th scope="col">${t("Status")}</th><th scope="col">${t("Anchor")}</th><th scope="col" class="r">${t("Billed")} / ${t("Real cost")}</th><th scope="col" class="r">${t("Before → after")}</th><th scope="col"><span class="sr">${t("Actions")}</span></th></tr></thead><tbody>${rows}</tbody></table></div>
      </div></section>`;
    }).join("");
    return `${top}<div class="bgt-cards">${cards}</div>`;
  }

  function budgetDialog() {
    const siteId = UIx().siteIdPicked?.();
    const key = Object.keys(B.data).find((k) => k.startsWith(`${siteId}|`) && typeof B.data[k] === "object" && !B.data[k].error);
    const d = key ? B.data[key] : null;
    const cur = d?.budget?.currency || d?.currency || "EUR";
    const dlg = UIx().$("#dlg");
    dlg.classList.remove("wide");
    UIx().setHTML(dlg, `<div class="dlg-head"><h2 id="dlg-title">${t("Overall budget")}</h2><button class="icon-btn" data-close-dlg aria-label="${t("Close")}">${icon("x")}</button></div>
      <form class="dlg-body" id="bgt-budget-form" novalidate>
        <div class="field-row"><label class="field"><span>${t("Overall budget")}</span><input class="input" id="bgt-total" inputmode="decimal" value="${d?.budget?.total ?? ""}" data-autofocus></label>
        <label class="field"><span>${t("Currency")}</span><select class="select" id="bgt-cur">${["EUR", "USD", "AED", "GBP"].map((c) => `<option ${c === cur ? "selected" : ""}>${c}</option>`).join("")}</select></label></div>
        <div id="bgt-budget-err" role="alert"></div>
      </form>
      <div class="dlg-foot"><button class="btn btn-main" id="bgt-budget-save">${t("Save")}</button><button class="btn" data-close-dlg>${t("Cancel")}</button></div>`);
    dlg.showModal();
    UIx().$("#bgt-total")?.focus();
  }
  async function saveBudget(button) {
    const siteId = UIx().siteIdPicked?.();
    const raw = UIx().$("#bgt-total").value.replace(/\s/g, "").replace(",", ".");
    button.disabled = true;
    try {
      const old = await api("GET", `backlinks/budget?site_id=${siteId}`);
      // The monthly amount (Mediators) stays as it was; a site without one gets 0, which that bar reads as "no monthly budget".
      await api("PUT", "backlinks/budget", { site_id: siteId, amount: old.budget?.amount ?? 0, currency: UIx().$("#bgt-cur").value, total: raw === "" ? null : Number(raw) });
      UIx().$("#dlg").close();
      B.data = {};
      UIx().toast(t("Saved"));
      redraw();
    } catch (err) {
      button.disabled = false;
      UIx().setHTML(UIx().$("#bgt-budget-err"), `<p class="error">${icon("octagon-alert")}<span>${esc(t(err.message))}</span></p>`);
    }
  }

  /* ---- clicks ---------------------------------------------------------------------------------------------------------------- */
  document.addEventListener("click", async (e) => {
    if (UIx()?.state?.route !== "backlinks") return;
    const hit = (sel) => e.target.closest?.(sel);
    let el;
    if ((el = hit("[data-bgt-open]"))) { const k = el.dataset.bgtOpen; B.open.has(k) ? B.open.delete(k) : B.open.add(k); redraw(); UIx().$(`[data-bgt-open="${CSS.escape(k)}"]`)?.focus({ preventScroll: true }); return; }
    if (hit("[data-bgt-budget]")) { budgetDialog(); return; }
    if ((el = hit("#bgt-budget-save"))) { saveBudget(el); return; }
    if ((el = hit("[data-bgt-edit]"))) { const b = linkOf({ id: Number(el.dataset.bgtEdit) }); if (b) UIx().addBacklinkPanel({ edit: b, site: b.site, src: b.src, target: b.target }, el); return; }
    if ((el = hit("[data-bgt-dup]"))) { const b = linkOf({ id: Number(el.dataset.bgtDup) }); if (b) UIx().addBacklinkPanel({ copy: b, site: b.site }, el); return; }
    if ((el = hit("[data-bgt-del]"))) {
      const b = linkOf({ id: Number(el.dataset.bgtDel) });
      if (!b) return;
      // The Done list's own delete: its dialog, its words, and it updates window.BACKLINKS (mockup.js #bl-delete).
      const proxy = document.createElement("button");
      proxy.id = "bl-delete"; proxy.dataset.id = b.id; proxy.hidden = true;
      document.body.append(proxy); proxy.click(); proxy.remove();
      return;
    }
  });

  window.BoughtLinks = { body };
})();
