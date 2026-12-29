// The day report must compute exactly what it did before the Next.js move.
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { gunzipSync } from "node:zlib";
import { createReport } from "../lib/report.ts";

const name = process.env.TZ === "America/New_York" ? "newyork" : "kolkata";
const golden = JSON.parse(gunzipSync(readFileSync(new URL(`./golden/${name}.json.gz`, import.meta.url))));
const INV = JSON.parse(readFileSync(new URL("./golden/inventory.json", import.meta.url), "utf8"));
const plain = (x) => (x === undefined ? null : JSON.parse(JSON.stringify(x).replace(/\u202f/g, " ")));
const byTime = (rows) => [...rows].sort((a, b) => Date.parse(a.ts) - Date.parse(b.ts) || a.id - b.id);

for (const g of golden.reports) test(g.scenario, () => {
  const rows = byTime(golden.scenarios.find((s) => s.name === g.scenario).rows);
  const rep = createReport("tester09", INV, rows, () => g.now);
  assert.deepEqual([...rep.days.keys()], g.days.map((d) => d.day));
  for (const d of g.days) {
    const a = rep.analysisFor(d.day);
    assert.deepEqual(plain(a), d.analysis);
    assert.deepEqual(plain(rep.quad2Of(a)), d.quad2);
    assert.deepEqual(plain(rep.takeaways(a, null)), d.takeaways);
    assert.deepEqual(plain(rep.compareTarget("mean", d.day)), d.mean);
    assert.deepEqual(plain(rep.compareTarget("median", d.day)), d.median);
    assert.deepEqual(plain(rep.takeaways(a, rep.compareTarget("mean", d.day)).slice(-1)), d.vsMean);
  }
  const dirty = createReport("tester09", INV, byTime([...rows, ...g.dirtyExtra]), () => g.now);
  for (const [day, want] of Object.entries(g.dirtyProblems)) assert.deepEqual(plain(dirty.analysisFor(day).problems), want);
});
