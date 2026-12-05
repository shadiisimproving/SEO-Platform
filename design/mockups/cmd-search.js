/* ⌘K's matching (expert test 2026-12-05): a command is found by its name or its words, accents and case aside, and a
   small typo is forgiven ("backlnks" finds Backlinks, "helth" finds Site health). Best first: the name starting with what
   was typed, then the name containing it, then the words containing it, then every typed word close to one of its words.

     CMDSEARCH.rank(commands, query, max)   the commands that match, best first, at most max. A command: { label, words }.
     CMDSEARCH.close(a, b)                  whether two words are the same but for a small typo. */
(() => {
  "use strict";
  const fold = (s) => String(s || "").normalize("NFD").replace(/[̀-ͯ]/g, "").toLowerCase();
  const split = (s) => fold(s).split(/[^a-z0-9]+/).filter(Boolean);

  // Optimal string alignment distance (a swap of two letters counts once), stopped early past the limit.
  function distance(a, b, limit) {
    if (Math.abs(a.length - b.length) > limit) return limit + 1;
    let prev2 = null, prev = Array.from({ length: b.length + 1 }, (_, j) => j);
    for (let i = 1; i <= a.length; i += 1) {
      const row = [i];
      let best = i;
      for (let j = 1; j <= b.length; j += 1) {
        const cost = a[i - 1] === b[j - 1] ? 0 : 1;
        let v = Math.min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + cost);
        if (prev2 && i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) v = Math.min(v, prev2[j - 2] + 1);
        row.push(v);
        best = Math.min(best, v);
      }
      if (best > limit) return limit + 1;
      prev2 = prev; prev = row;
    }
    return prev[b.length];
  }
  // Short words must be typed right; one typo from 4 letters, two from 8.
  const allowed = (word) => (word.length >= 8 ? 2 : word.length >= 4 ? 1 : 0);
  function close(typed, word) {
    const a = fold(typed), b = fold(word);
    if (!a || !b) return false;
    if (b.startsWith(a) && a.length >= 2) return true;
    const limit = allowed(a);
    if (!limit) return false;
    // A typed word may be the start of a longer one ("backl" in "backlinks"): compare with the start of the same length too.
    return distance(a, b, limit) <= limit || (b.length > a.length && distance(a, b.slice(0, a.length), limit) <= limit);
  }

  function score(c, q, typed) {
    const label = fold(c.label), all = `${label} ${fold(c.words)}`;
    if (label.startsWith(q)) return 0;
    if (label.includes(q)) return 1;
    if (all.includes(q)) return 2;
    if (typed.length && typed.every((w) => all.includes(w))) return 3;
    const words = split(all);
    if (typed.length && typed.every((w) => words.some((x) => close(w, x)))) return 4;
    return -1;
  }

  function rank(commands, query, max = 9) {
    const q = fold(query).trim();
    if (!q) return commands.slice(0, max);
    const typed = split(q);
    return commands
      .map((c, i) => ({ c, i, s: score(c, q, typed) }))
      .filter((x) => x.s >= 0)
      .sort((x, y) => x.s - y.s || (x.c.order ?? 5) - (y.c.order ?? 5) || x.i - y.i)
      .slice(0, max)
      .map((x) => x.c);
  }

  window.CMDSEARCH = { rank, close, fold };
  // ⌘K's feature names that the app had no French for yet.
  window.FR = window.FR || {};
  Object.entries({ "Site health test": "Test de santé du site", "Pages not on Google": "Pages absentes de Google", "Pick lead events": "Choisir les événements de lead" })
    .forEach(([k, v]) => { if (!(k in window.FR)) window.FR[k] = v; });
})();
