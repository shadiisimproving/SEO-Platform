// Runs track D's screen helpers from tests/test_fixall_d.py: ⌘K's matching, the few-visits change and the few-points chart.
// Reads one JSON request on stdin.
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const DIR = path.join(__dirname, "..", "..", "design", "mockups");

function load(names, must) {
  const page = { window: {}, console };
  page.window.window = page.window;
  page.window.addEventListener = () => {};
  page.document = { addEventListener: () => {}, querySelectorAll: () => [], querySelector: () => null, documentElement: { dataset: {} } };
  page.window.document = page.document;
  page.setInterval = () => 0;
  vm.createContext(page);
  for (const name of names) {
    try { vm.runInContext(`with (window) {${fs.readFileSync(path.join(DIR, name), "utf8")}}`, page); } catch (err) { if (name === must) throw err; }
  }
  return page.window;
}

const ask = JSON.parse(fs.readFileSync(0, "utf8"));
let answer;
if (ask.ask === "rank") {
  answer = load(["cmd-search.js"], "cmd-search.js").CMDSEARCH.rank(ask.commands, ask.q).map((c) => c.label);
} else if (ask.ask === "close") {
  const s = load(["cmd-search.js"], "cmd-search.js").CMDSEARCH;
  answer = ask.pairs.map(([a, b]) => s.close(a, b));
} else if (ask.ask === "few") {
  const w = load(["data.js", "shared-ui.js", "tasks.js", "screens-live.js", "google-ai-report.js", "ai-search-view.js"], "ai-search-view.js");
  answer = ask.pairs.map(([now, before]) => w.AISearch.fewChange(now, before));
} else if (ask.ask === "straight") {
  const c = load(["cb-chart.js"], "cb-chart.js").CBChart;
  answer = { few: c.FEW_POINTS, path: c.straight([[0, 10], [5, 4], [10, 8]]) };
}
process.stdout.write(JSON.stringify(answer ?? null));
