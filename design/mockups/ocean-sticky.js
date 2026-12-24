/* Column titles stick under the head bar while the page scrolls. A table inside a box that scrolls by itself sticks to
   that box instead, so there the head bar's height must not be added: the titles would sit on top of the first rows
   (Positions, Today's Sites table, a competitor's Changes, Settings > Sites). This marks those tables; the CSS reads
   --th-top (look-ocean-tables.css). */
(() => {
  const scrolls = (el) => { const s = getComputedStyle(el); return /(auto|scroll|hidden)/.test(s.overflowY + s.overflowX); };
  function mark() {
    if (document.documentElement.dataset.brand !== "ocean") return;
    document.querySelectorAll("table.data").forEach((table) => {
      let box = table.parentElement, inside = false;
      for (; box && box !== document.body; box = box.parentElement) {
        if (box.matches("main, .main, .app, .content")) break; // the page's own scroller: the head bar is above it
        if (scrolls(box)) { inside = true; break; }
      }
      if (inside) table.style.setProperty("--th-top", "0px"); else table.style.removeProperty("--th-top");
    });
  }
  let waiting = false;
  const later = () => { if (waiting) return; waiting = true; requestAnimationFrame(() => { waiting = false; mark(); }); };
  new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true });
  addEventListener("resize", later);
  later();
})();
