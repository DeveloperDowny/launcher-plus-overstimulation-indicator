// Records golden vectors from the app as it was before the Next.js move (commit b8ad1a5: plain app.js / report.js).
// The TypeScript engine (engine.test.mjs) and the Dart one (mobile/test) must both reproduce them exactly.
//   TZ=Asia/Kolkata node tests/record-golden.mjs kolkata && TZ=America/New_York node tests/record-golden.mjs newyork
import vm from "node:vm";
import { execSync } from "node:child_process";
import { writeFileSync, mkdirSync, readFileSync } from "node:fs";
import { gzipSync } from "node:zlib";

const REV = "b8ad1a5", name = process.argv[2] || "kolkata";
const legacy = (f) => execSync(`git show ${REV}:web/${f}`, { maxBuffer: 1 << 26 }).toString();
const APP = legacy("app.js"), REPORT = legacy("report.js"), CONFIG = legacy("config.js");
const INV_TEXT = legacy("inventory.json"), INV = JSON.parse(INV_TEXT);
const MIN = 60000, UID = "tester09";

function rngOf(seed) { // mulberry32
  let a = seed >>> 0;
  return () => { a = (a + 0x6d2b79f5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
}

class World { // everything that outlives a page: the clock, localStorage, the server's rows
  constructor(start, seed) {
    this.t = start; this.store = new Map([["deviceId", "device-A"]]); this.rows = []; this.feedback = []; this.nextId = 1; this.ids = 0;
    this.appRandom = rngOf(seed ^ 0x5bd1e995); this.randoms = []; this.effects = []; this.timers = [];
  }
  insert(row) {
    if (row.event === "session_end" && row.session_key && this.rows.some((r) => r.event === "session_end" && r.session_key === row.session_key)) return false;
    this.rows.push({ ...row, id: this.nextId++ }); return true;
  }
  newest() { return [...this.rows].sort((a, b) => Date.parse(b.ts) - Date.parse(a.ts) || b.id - a.id); }
}

function openPage(w) {
  const els = new Map(), docListeners = {};
  const makeEl = () => { const e = { hidden: false, textContent: "", innerHTML: "", value: "", className: "", style: {}, dataset: {}, disabled: false,
    listeners: {}, addEventListener(k, f) { this.listeners[k] = f; }, appendChild() {}, focus() {}, querySelectorAll: () => [] }; return e; };
  const document = { readyState: "complete", hidden: false, getElementById: (id) => { if (!els.has(id)) els.set(id, makeEl()); return els.get(id); },
    querySelectorAll: () => [], createElement: makeEl, addEventListener: (k, f) => { docListeners[k] = f; } };
  const effect = (...e) => { w.effects.push(e); };
  const res = (status, body) => ({ ok: status < 400, status, json: async () => body, text: async () => (typeof body === "string" ? body : JSON.stringify(body)) });
  const fetch = async (url, o = {}) => {
    if (url === "inventory.json") return res(200, INV_TEXT);
    if (o.method === "POST") {
      const row = JSON.parse(o.body);
      if (url.endsWith("/events")) return res(w.insert(row) ? 201 : 409, "");
      w.feedback.push(row); return res(201, "");
    }
    if (url.includes("limit=100&")) return res(200, structuredClone(w.newest().slice(0, 100)));
    return res(200, w.newest().slice(-1).map((r) => ({ ts: r.ts })));
  };
  const FakeDate = class extends Date { constructor(...a) { if (a.length) super(...a); else super(w.t); } static now() { return w.t; } };
  const win = { addEventListener() {}, open: (u) => { effect("open", u); }, crypto: { randomUUID: () => `id-${++w.ids}` } };
  const ctx = vm.createContext({ window: win, document, fetch, Date: FakeDate, console, structuredClone, queueMicrotask, performance: { now: () => 0 },
    crypto: win.crypto, location: { search: "", reload() {} }, setInterval: () => 0, clearTimeout: () => {},
    setTimeout: (f, ms) => { w.timers.push({ at: w.t + ms, f }); return 0; },
    navigator: { clipboard: { writeText: async (s) => { effect("copy", s); } } },
    localStorage: { getItem: (k) => (w.store.has(k) ? w.store.get(k) : null), setItem: (k, v) => w.store.set(k, String(v)), removeItem: (k) => w.store.delete(k) } });
  vm.runInContext(CONFIG, ctx);
  ctx.CONFIG = win.CONFIG;
  vm.runInContext(APP, ctx);
  ctx.__rand = () => { const r = w.appRandom(); w.randoms.push(r); return r; };
  ctx.__toast = (m) => effect("toast", m);
  vm.runInContext("Math.random = __rand; toast = __toast;", ctx);
  const ev = (code) => vm.runInContext(code, ctx);
  return { ctx, ev, $: document.getElementById, document, docListeners };
}
const settle = async () => { for (let i = 0; i < 4; i++) await new Promise((r) => setImmediate(r)); };

async function boot(w) { const p = openPage(w); p.ev(`start("${UID}")`); await settle(); return p; }

const ACTIONS = {
  launch: (p, _w, app, act) => p.ev(`openApp(${JSON.stringify(app)}, ${JSON.stringify(act)})`),
  leave: (p) => { p.document.hidden = true; p.docListeners.visibilitychange(); },
  return: (p) => { p.document.hidden = false; p.docListeners.visibilitychange(); },
  break: (p) => p.$("breakBtn").onclick(),
  feel: (p, _w, v) => { p.$("feel").value = String(v); p.$("feel").oninput(); p.$("feelBtn").onclick(); },
  prompt: (p, _w, v) => { p.$("promptFeel").value = String(v); p.$("promptFeel").oninput(); p.$("promptBtn").onclick(); },
  feelYes: (p) => p.$("feelYes").onclick(),
  feelNo: (p) => p.$("feelNo").onclick(),
  promptSkip: (p) => p.$("promptSkip").onclick(),
  ctx: (p, _w, tag) => p.ev(`tapContext("${tag}", "yes")`),
  morning: (p, _w, tag, v) => p.ev(`answerMorning("${tag}", "${v}")`),
  morningSkip: (p) => p.$("morningSkip").onclick(),
  sess: (p, _w, c) => p.ev(`answerSession("${c}")`),
  sessDismiss: (p) => p.$("sessDismiss").onclick(),
  extraGo: (p) => p.$("extraGo").onclick(),
  extraOpen: (p) => p.$("extraOpen").onclick(),
  extraRoulette: (p) => p.$("extraRoulette").onclick(),
  extraDone: (p) => p.$("extraDone").onclick(),
  roulette: (p) => p.$("rouletteBtn").onclick(),
  acc: (p, _w, ok) => p.ev(`sendAccuracy(${ok})`),
  text: (p, _w, m) => { p.$("fbText").value = m; p.$("fbBtn").onclick(); },
  tick: (p) => p.ev("render()"),
  remote: (_p, w, rows) => { for (const r of rows) w.insert(r); },
};

function snapshot(p, w) {
  p.ev("render()"); // some steps (leaving the page, another device's row) don't redraw by themselves
  const $ = p.$, vis = (id, f) => ($(id).hidden ? null : f()), txt = (id) => $(id).textContent;
  const s = JSON.parse(p.ev("JSON.stringify({ S, pendingSession, extraCard, promptQueued, promptShown, pendingFeel, lastFeel, morningAns })"));
  if (s.pendingFeel) s.pendingFeel = { v: s.pendingFeel.v, card: s.pendingFeel.card };
  const ex = vis("extraCard", () => ({ text: txt("extraText"), hold: vis("extraHold", () => txt("extraHold")),
    go: vis("extraGo", () => ({ label: txt("extraGo"), primary: $("extraGo").className === "" })), done: txt("extraDone"),
    open: vis("extraOpen", () => ({ label: txt("extraOpen"), primary: $("extraOpen").className === "" })),
    roulette: { label: txt("extraRoulette"), primary: $("extraRoulette").className === "" } }));
  return { ...s, view: { pct: +txt("pct"), band: txt("band"), comment: txt("comment"), since: txt("since"), breakLabel: txt("breakBtn"),
    roulette: !$("rouletteBtn").hidden, sessionQuestion: vis("sessQ", () => txt("sessQText")), morning: !$("morning").hidden, prompt: !$("prompt").hidden, extra: ex },
    stored: Object.fromEntries([...w.store].filter(([k]) => /^(morningDone|lastOpenWD|promptCount|promptLastAt|promptShown|sessionStart|extraCard)_/.test(k)).sort()) };
}

async function apply(p, w, step) {
  w.t += step.adv;
  w.effects = []; w.randoms = [];
  const n0 = w.rows.length, f0 = w.feedback.length;
  if (step.do[0] === "reload") p = await boot(w);
  else { ACTIONS[step.do[0]](p, w, ...step.do.slice(1)); await settle(); }
  const due = w.timers.filter((x) => x.at <= w.t + 1500).sort((a, b) => a.at - b.at); w.timers = [];
  for (const x of due) x.f(); // the roulette opens a second after the copy
  await settle();
  const out = { rows: step.do[0] === "remote" ? [] : w.rows.slice(n0).map(({ id, ...r }) => r), feedback: w.feedback.slice(f0), effects: w.effects, randoms: w.randoms, ...snapshot(p, w) };
  return [p, out];
}

// ---------- random scenarios, biased towards the interesting paths ----------
const APPS = Object.keys(INV.apps), HOT = ["instagram", "youtube", "whatsapp", "x", "chrome", "back to work", "back to work", "railone", "roulette", "headspace", "netflix", "drink water", "gita a day", "sleep", "claude", "reddit", "kindle"];
function plan(rand, p, w) {
  const pick = (a) => a[Math.floor(rand() * a.length)];
  const s = JSON.parse(p.ev("JSON.stringify({ card: extraCard, pend: !!pendingSession, prompt: promptShown, feel: !!pendingFeel, morning: morningDue(now()), acc: !!lastFeel, away: document.hidden, sess: !!S.session })"));
  const r = rand();
  const adv = Math.round((r < 0.35 ? rand() * 20 : r < 0.7 ? rand() * 240 : r < 0.9 ? 300 + rand() * 2400 : r < 0.97 ? 2400 + rand() * 9000 : 18000 + rand() * 18000) * 1000);
  const x = rand();
  if (s.away) return { adv, do: ["return"] };
  if (s.feel && x < 0.8) return { adv: Math.round(rand() * 9000), do: [rand() < 0.6 ? "feelYes" : "feelNo"] };
  if (s.card && x < 0.75) return { adv: Math.round(rand() * 30000), do: [pick(["extraGo", "extraGo", "extraGo", "extraRoulette", "extraRoulette", INV.launchExtras[s.card.key]?.opens ? "extraOpen" : "extraGo", "extraDone"])] };
  if (s.pend && x < 0.7) return { adv: Math.round(rand() * 20000), do: rand() < 0.2 ? ["sessDismiss"] : ["sess", pick(["5", "15", "30", "all"])] };
  if (s.prompt && x < 0.5) return { adv: Math.round(rand() * 30000), do: rand() < 0.3 ? ["promptSkip"] : ["prompt", Math.round(rand() * 100)] };
  if (s.morning && x < 0.5) return { adv, do: rand() < 0.15 ? ["morningSkip"] : pick([["morning", "sleep_quality", "poor"], ["morning", "sleep_quality", "good"], ["morning", "day_load", "heavy"]]) };
  if (s.sess && x < 0.5) return { adv: Math.round(rand() * 6000), do: ["leave"] };
  if (x < 0.8) { const app = rand() < 0.75 ? pick(HOT) : pick(APPS), a = INV.apps[app]; return { adv, do: ["launch", app, rand() < 0.5 ? a.default : pick(a.supports.filter((m) => m !== "app_switching" || a.default === "app_switching"))] }; }
  if (x < 0.85) return { adv, do: ["break"] };
  if (x < 0.89) return { adv, do: ["feel", Math.round(rand() * 100)] };
  if (x < 0.92) return { adv, do: ["ctx", pick(["meal", "caffeine", "stress", "alone"])] };
  if (x < 0.935) return { adv, do: ["roulette"] };
  if (x < 0.945 && s.acc) return { adv, do: ["acc", rand() < 0.5] };
  if (x < 0.95) return { adv, do: ["text", "note " + Math.round(rand() * 1000)] };
  if (x < 0.975) return { adv, do: ["reload"] };
  if (x < 0.985) return { adv, do: ["tick"] };
  return { adv, do: ["remoteLaunch", pick(["instagram", "youtube", "claude"])] };
}
function remoteRows(w, app, lvl) { // a launch logged by another device 5 s ago
  const a = INV.apps[app], act = INV.activities[a.default], d = new Date(w.t - 5000), day = new Date(w.t - 5000 - 240 * MIN);
  const ymd = (x) => `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, "0")}-${String(x.getDate()).padStart(2, "0")}`;
  const after = Math.min(100, Math.round(lvl + act.weight * 1.5)), band = (l) => (l <= 25 ? "calm" : l <= 50 ? "steady" : l <= 75 ? "loaded" : "frayed");
  return [{ user_id: UID, ts: d.toISOString(), date: ymd(d), hour: d.getHours(), weekday: d.toLocaleDateString("en-US", { weekday: "short" }), event: "open",
    level_before: Math.round(lvl), band_before: band(Math.round(lvl)), level_after: after, band_after: band(after), mins_since_break: 5, last_break_at: null, break_taken_yet: false,
    wake_day: ymd(day), scoring_version: "2026-11-cap-glance", command: `${app} ${a.default}`, app, activity: a.default, activity_label: act.label, weight: act.weight,
    points_added: act.weight * 1.5, switch_penalty: 0, check_penalty: 0, repeat_count: 1, url: a.url }];
}

const START = name === "newyork" ? "2026-03-06T13:00:00Z" : "2026-12-01T03:00:00Z"; // New York: across the March clock change
const [N, STEPS] = name === "newyork" ? [5, 110] : [12, 130];
const scenarios = [];
for (let i = 0; i < N; i++) {
  const rand = rngOf(1000 + i * 77 + (name === "newyork" ? 5 : 0)), w = new World(Date.parse(START) + i * 7 * 3600000, i + 1);
  let p = await boot(w);
  const sc = { name: `${name}-${i}`, start: w.t, first: snapshot(p, w), steps: [] };
  for (let k = 0; k < STEPS; k++) {
    let step = plan(rand, p, w);
    if (step.do[0] === "remoteLaunch") { // another device logs something; this one notices when it comes back into view
      const lvl = p.ev("decayed()"), app = step.do[1]; w.t += step.adv; const rows = remoteRows(w, app, lvl); w.t -= step.adv;
      let out; step = { adv: step.adv, do: ["remote", rows] }; [p, out] = await apply(p, w, step); sc.steps.push({ ...step, out });
      step = { adv: 500, do: ["return"] };
    }
    let out; [p, out] = await apply(p, w, step);
    sc.steps.push({ ...step, out });
  }
  sc.rows = w.rows; scenarios.push(sc);
}
// store only what changed between steps, to keep the file small
let prev = {};
const diff = (o) => { const d = {}; for (const [k, v] of Object.entries(o)) { const j = JSON.stringify(v); if (prev[k] !== j) d[k] = v; prev[k] = j; } return d; };
for (const sc of scenarios) { prev = {}; sc.first = diff(sc.first); for (const s of sc.steps) { const { rows, feedback, effects, randoms, ...snap } = s.out; const short = { ...diff(snap) };
  for (const [k, v] of Object.entries({ rows, feedback, effects, randoms })) if (v.length) short[k] = v; s.out = short; } }

// ---------- the day report ----------
function reportPage(nowMs, rows) {
  const FakeDate = class extends Date { constructor(...a) { if (a.length) super(...a); else super(nowMs); } static now() { return nowMs; } };
  const ctx = vm.createContext({ window: {}, document: { readyState: "loading", addEventListener() {}, getElementById: () => ({}) }, Date: FakeDate, URLSearchParams, location: { search: "" }, console });
  vm.runInContext(REPORT, ctx);
  ctx.__inv = INV; ctx.__rows = rows;
  vm.runInContext(`INV = __inv; userId = "${UID}"; EVENTS = __rows.map((r) => ({ ...r, t: Date.parse(r.ts) })); DAYS = new Map();
    for (const r of EVENTS) { const k = dayKeyOf(r.t); if (!DAYS.has(k)) DAYS.set(k, []); DAYS.get(k).push(r); }`, ctx);
  return (code) => { const s = vm.runInContext(`JSON.stringify(${code})`, ctx); return s === undefined ? null : JSON.parse(s); };
}
const reports = [];
for (const sc of scenarios.slice(0, name === "newyork" ? 5 : 6)) {
  const rows = [...sc.rows].sort((a, b) => Date.parse(a.ts) - Date.parse(b.ts) || a.id - b.id), last = Date.parse(rows[rows.length - 1].ts);
  const now = last + 40 * MIN, q = reportPage(now, rows), days = q("[...DAYS.keys()]");
  // a doubled row and a doubled session end, as two open tabs used to produce
  const se = rows.find((r) => r.event === "session_end");
  const dirty = se ? [...rows, { ...rows[3], id: 90001 }, { ...se, id: 90002, session_key: `${+se.session_key.split("|")[0] + 40}|${se.app}` }].sort((a, b) => Date.parse(a.ts) - Date.parse(b.ts) || a.id - b.id) : rows;
  const qd = reportPage(now, dirty);
  reports.push({ scenario: sc.name, now, dirtyExtra: se ? dirty.filter((r) => r.id > 90000) : [], days: days.map((d) => ({ day: d, analysis: q(`analysisFor("${d}")`), quad2: q(`quad2Of(analysisFor("${d}"))`),
    takeaways: q(`takeaways(analysisFor("${d}"), null)`),
    mean: q(`compareTarget("mean", "${d}")`), median: q(`compareTarget("median", "${d}")`), vsMean: q(`takeaways(analysisFor("${d}"), compareTarget("mean", "${d}")).slice(-1)`) })),
    dirtyProblems: Object.fromEntries(qd("[...DAYS.keys()]").map((d) => [d, qd(`analysisFor("${d}").problems`)])) });
}
mkdirSync(new URL("./golden/", import.meta.url), { recursive: true });
const out = new URL(`./golden/${name}.json.gz`, import.meta.url);
writeFileSync(out, gzipSync(JSON.stringify({ rev: REV, tz: process.env.TZ, scenarios, reports }).replace(/\u202f/g, " "), { level: 9 }));
const kinds = {}; for (const sc of scenarios) for (const r of sc.rows) kinds[r.event + (r.nudge_reason && r.event === "nudge" ? ":" + r.nudge_reason : "")] = (kinds[r.event + (r.nudge_reason && r.event === "nudge" ? ":" + r.nudge_reason : "")] || 0) + 1;
const acts = {}; for (const sc of scenarios) for (const s of sc.steps) acts[s.do[0]] = (acts[s.do[0]] || 0) + 1;
console.log(kinds, acts, "bytes", readFileSync(out).length, "reports", reports.map((r) => r.days.length));
