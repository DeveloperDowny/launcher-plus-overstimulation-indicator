// The engine must do exactly what the app did before the Next.js move, over about 2,000 recorded taps.
//   npm test
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { gunzipSync } from "node:zlib";
import { Engine } from "../lib/engine.ts";

const name = process.env.TZ === "America/New_York" ? "newyork" : "kolkata";
const golden = JSON.parse(gunzipSync(readFileSync(new URL(`./golden/${name}.json.gz`, import.meta.url))));
const INV = JSON.parse(readFileSync(new URL("./golden/inventory.json", import.meta.url), "utf8")); // the app list the vectors were recorded with
const UID = "tester09", MIN = 60000;
const settle = async () => { for (let i = 0; i < 4; i++) await new Promise((r) => setImmediate(r)); };

class World {
  constructor(t) { this.t = t; this.store = new Map([["deviceId", "device-A"]]); this.server = []; this.nextId = 1; this.ids = 0; this.clear(); this.timers = []; }
  clear() { this.rows = []; this.feedback = []; this.effects = []; this.randoms = []; }
  insert(row) {
    if (row.event === "session_end" && this.server.some((r) => r.event === "session_end" && r.session_key === row.session_key)) return false;
    this.server.push({ ...row, id: this.nextId++ }); return true;
  }
  newest() { return [...this.server].sort((a, b) => Date.parse(b.ts) - Date.parse(a.ts) || b.id - a.id); }
  derive(e) { const all = this.newest(); return e.deriveState(all.slice(0, 100), this.t, all.length ? Date.parse(all.at(-1).ts) : null); }
  boot() {
    const w = this;
    const e = new Engine({ now: () => w.t, random: () => w.random.shift(), newId: () => `id-${++w.ids}`,
      get: (k) => w.store.get(k) ?? null, set: (k, v) => w.store.set(k, v), del: (k) => w.store.delete(k),
      post: (table, row) => { row = JSON.parse(JSON.stringify(row)); if (table === "events") { if (w.insert(row)) w.rows.push(row); } else w.feedback.push(row); },
      openUrl: (u) => { if (u) w.effects.push(["open", u]); }, copy: async (s) => { w.effects.push(["copy", s]); },
      later: (f, ms) => w.timers.push({ at: w.t + ms, f }), toast: (m) => w.effects.push(["toast", m]) }, UID);
    e.setInventory(INV);
    e.start(w.derive(e));
    return e;
  }
}
const ACT = {
  launch: (e, _w, app, act) => e.openApp(app, act),
  leave: (e) => e.leave(),
  return: (e, w) => { e.comeBack(); const n = w.derive(e); e.adopt(n); },
  break: (e) => e.takeBreak(),
  feel: (e, _w, v) => { e.cancelFeel(); e.submitFeel("self", v); },
  prompt: (e, _w, v) => { e.cancelFeel(); e.submitFeel("prompt", v); },
  feelYes: (e) => e.confirmFeel(), feelNo: (e) => e.cancelFeel(), promptSkip: (e) => e.skipPrompt(),
  ctx: (e, _w, tag) => e.tapContext(tag), morning: (e, _w, tag, v) => e.answerMorning(tag, v), morningSkip: (e) => e.skipMorning(),
  sess: (e, _w, c) => e.answerSession(c), sessDismiss: (e) => e.dismissSession(),
  extraGo: (e) => e.continueHeld(), extraOpen: (e) => e.extraStep("opens"), extraRoulette: (e) => e.extraStep("roulette"), extraDone: (e) => e.closeExtraCard(),
  roulette: (e) => e.tapRoulette(), acc: (e, _w, ok) => e.sendAccuracy(ok), text: (e, _w, m) => e.sendText(m), tick: (e) => e.render(),
  remote: (_e, w, rows) => rows.forEach((r) => w.insert(r)),
};
function snapshot(e, w) {
  e.render(); // as the recorder does
  const v = e.view();
  return JSON.parse(JSON.stringify({ S: e.S, pendingSession: e.pendingSession, extraCard: e.extraCard, promptQueued: e.promptQueued, promptShown: e.promptShown,
    pendingFeel: e.pendingFeel && { v: e.pendingFeel.v, card: e.pendingFeel.card }, lastFeel: e.lastFeel, morningAns: e.morningAns,
    view: { pct: v.pct, band: v.band.toUpperCase(), comment: v.comment, since: v.since, breakLabel: v.breakLabel, roulette: v.roulette, sessionQuestion: v.sessionQuestion,
      morning: v.morning, prompt: v.prompt, extra: v.extra },
    stored: Object.fromEntries([...w.store].filter(([k]) => /^(morningDone|lastOpenWD|promptCount|promptLastAt|promptShown|sessionStart|extraCard)_/.test(k)).sort()) }));
}

for (const sc of golden.scenarios) test(sc.name, async () => {
  const w = new World(sc.start);
  let e = w.boot(), want = { ...sc.first };
  await settle();
  assert.deepEqual(snapshot(e, w), want, "at the start");
  for (const [i, s] of sc.steps.entries()) {
    w.t += s.adv; w.clear(); w.random = [...(s.out.randoms || [])];
    if (s.do[0] === "reload") e = w.boot(); else ACT[s.do[0]](e, w, ...s.do.slice(1));
    await settle();
    const due = w.timers; w.timers = [];
    due.forEach((x) => x.f());
    await settle();
    const { rows = [], feedback = [], effects = [], randoms, ...snap } = s.out;
    want = { ...want, ...snap };
    const at = `step ${i} ${JSON.stringify(s.do)}`;
    assert.deepEqual(w.rows, rows, `rows, ${at}`);
    assert.deepEqual(w.feedback, feedback, `feedback, ${at}`);
    assert.deepEqual(w.effects, effects, `effects, ${at}`);
    assert.equal(w.random.length, 0, `random numbers used, ${at}`);
    assert.deepEqual(snapshot(e, w), want, at);
  }
});
