// The day report's analysis: rows of one tester in, plain objects out (an analysis is saved as it is, as JSON).
// Drawing is in report-view.ts. The Android app has the same rules in mobile/lib/report.dart: change both, then run both tests.
// A day is a wake day: 4 AM to 4 AM local time (the same boundary the launcher uses for "first launch of the day").
import type { Inventory, Row } from "./engine.ts";

export type Analysis = Record<string, any>;
export type Comparison = { name: string; short: string; summary: Record<string, number | null>; curveOffsets: [number, number][]; hours: (number | null)[] };
type Pt = [number, number];
type Open = Record<string, any>;

export const ANALYSIS_VERSION = "4"; // 4: time in apps counts real apps only (measured vs assumed); office work from Back to work
export const MIN = 60000, HOUR = 60 * MIN, DAY = 24 * HOUR;
export const BANDS: [number, string][] = [[25, "calm"], [50, "steady"], [75, "loaded"], [100, "frayed"]];
export const BAND_NAMES = BANDS.map((b) => b[1]);
export const bandOf = (l: number) => BANDS.find((b) => l <= b[0])![1];
export const LATE_START = 22, LATE_END = 5; // the launcher's late-night window (stimulating launches count 1.5x)
type Dimension = { key: string; name: string; what: string; test: (o: Open) => boolean; need: number; alsoDoneBy?: (o: Open) => boolean };
export const DIMENSIONS: Dimension[] = [ // checked list: what counts as done for each dimension
  { key: "mental", name: "Mental", what: "7 Habits logged", test: (o) => o.app === "7-habits", need: 1 },
  { key: "physical", name: "Physical", what: "Surya namaskar or Pickleball logged, or Roulette physical care done",
    test: (o) => o.app === "surya namaskar" || o.app === "pickleball" || (o.app === "roulette" && o.activity === "roulette_physical_care"), need: 1 },
  { key: "spiritual", name: "Spiritual", what: "Bhagwat Gita launched", test: (o) => o.app === "gita a day", need: 1 },
  { key: "social", name: "Social", what: "WhatsApp trusted mode more than 10 times, or a trusted call or video call",
    test: (o) => o.app === "whatsapp" && o.activity === "trusted_msg", need: 11,
    alsoDoneBy: (o) => o.app === "whatsapp" && (o.activity === "trusted_call" || o.activity === "trusted_vc") },
  { key: "water", name: "Water", what: "Drink water logged more than 12 times", test: (o) => o.app === "drink water", need: 13 },
];
const RESTS = ["auto_break", "break_end", "wake"];

// ---------- small helpers ----------
const pad = (n: number) => String(n).padStart(2, "0");
const dateKey = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const dayKeyOf = (ms: number) => dateKey(new Date(ms - 4 * HOUR));
export const dayStartOf = (key: string) => { const [y, m, d] = key.split("-").map(Number); return new Date(y, m - 1, d, 4, 0, 0).getTime(); };
// always 12-hour with AM/PM, whatever the device's clock setting is
export const fmtT = (ms: number) => new Date(ms).toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit", hour12: true });
export const fmtHour = (ms: number) => new Date(ms).toLocaleTimeString("en-US", { hour: "numeric", hour12: true });
export const fmtDay = (key: string) => new Date(dayStartOf(key)).toLocaleDateString("en-US", { weekday: "short", day: "numeric", month: "short" });
export const fmtMin = (m: number | null) => (m == null ? "–" : m < 60 ? `${Math.round(m)} min` : `${Math.floor(m / 60)} h ${Math.round(m % 60)} min`);
export const r1 = (x: number) => Math.round(x * 10) / 10;
export const sum = (a: any[], f: (x: any) => number = (x) => x): number => a.reduce((s, x) => s + (f(x) || 0), 0);
const lateNight = (ms: number) => { const h = new Date(ms).getHours(); return h >= LATE_START || h < LATE_END; };
const median = (a: number[]) => { const s = [...a].sort((x, y) => x - y), n = s.length; return n ? (n % 2 ? s[(n - 1) / 2] : (s[n / 2 - 1] + s[n / 2]) / 2) : null; };
const mean = (a: number[]) => (a.length ? sum(a) / a.length : null);
export const signed = (x: number, d = 1) => (x > 0 ? "+" : x < 0 ? "−" : "") + Math.abs(d ? r1(x) : Math.round(x));

// ---------- analysis ----------
function dedupe(rows: Row[]) {
  // 1. identical rows posted twice (two tabs flushing the same queue)
  const seen = new Set<string>(), out: Row[] = [], identical: Row[] = [];
  for (const r of rows) {
    const k = [r.event, r.ts, r.app, r.activity, r.nudge_id, r.session_key, r.tag, r.felt].join("|");
    if (seen.has(k)) { identical.push(r); continue; }
    seen.add(k); out.push(r);
  }
  // 2. the same session closed twice (once by each tab), with keys a few ms apart: keep the first close
  const kept: Row[] = [], dupSessions: Row[] = [];
  const startOf = (r: Row): number => (r.session_key ? +r.session_key.split("|")[0] : r.t - (+r.session_minutes || 0) * MIN);
  for (const r of out) {
    if (r.event !== "session_end") { kept.push(r); continue; }
    const s = startOf(r);
    const twin = kept.find((k) => k.event === "session_end" && k.app === r.app && Math.abs(startOf(k) - s) <= 2000);
    if (twin) { dupSessions.push(r); continue; }
    kept.push(r);
  }
  return { rows: kept, identical, dupSessions };
}
function buildCurve(rows: Row[]): Pt[] {
  // level over time: a step at each event (before -> after); rests are drawn as a slope, since the level
  // came down over the rest rather than at the tap that logged it
  const pts: Pt[] = [];
  for (const r of rows) {
    if (r.level_after == null) continue;
    if (!RESTS.includes(r.event) && r.level_before != null) pts.push([r.t, r.level_before]);
    pts.push([r.t, r.level_after]);
  }
  return pts.filter((p, i) => i === 0 || p[0] !== pts[i - 1][0] || p[1] !== pts[i - 1][1]);
}
export function levelAt(curve: Pt[], t: number): number | null {
  if (!curve.length || t < curve[0][0] || t > curve[curve.length - 1][0]) return null;
  let lo = 0, hi = curve.length - 1;
  while (hi - lo > 1) { const m = (lo + hi) >> 1; if (curve[m][0] <= t) lo = m; else hi = m; }
  const [t0, v0] = curve[lo], [t1, v1] = curve[hi];
  return t1 === t0 ? v1 : v0 + ((v1 - v0) * (t - t0)) / (t1 - t0);
}

/** Everything about one tester's days. now is when the report is computed: it decides whether a day is still in progress. */
export function createReport(user: string, INV: Inventory | null, rows: Row[], clock: () => number = Date.now) {
  const EVENTS = rows.map((r): Row => ({ ...r, t: Date.parse(r.ts) }));
  const DAYS = new Map<string, Row[]>();
  for (const r of EVENTS) { const k = dayKeyOf(r.t); if (!DAYS.has(k)) DAYS.set(k, []); DAYS.get(k)!.push(r); }

  function modeOf(app: string, activity: string) {
    const a = INV && INV.apps[app], act = INV && INV.activities[activity];
    const label = act ? act.label : activity;
    if (!a || a.default === activity) return { mode: "default", label };
    return { mode: (act && act.modes[0]) || activity, label };
  }

  // Quad 2 (7 Habits: important, not urgent): the time of every session launched in an app's "quad 2" mode, wherever it
  // ran (apps, walks, work, ...). Recomputed from the saved sessions whenever a day is shown. Sessions whose end was
  // never seen count their assumed default length, kept apart from measured time like time in apps.
  // Headspace and the reading apps count as quad 2 by default (inventory quad2Default), keeping their calming weights
  const quad2Default = (app: string, activity: string) => { const d = INV && INV.quad2Default && INV.quad2Default[app]; return d === "*" || (Array.isArray(d) && d.includes(activity)); };
  const isQuad2 = (app: string, activity: string) => (typeof activity === "string" && activity.startsWith("quad2_")) || quad2Default(app, activity);
  function quad2Of(a: Analysis) {
    const ss = a.sessions.filter((s: Open) => isQuad2(s.app, s.activity)), by = new Map<string, { app: string; measured: number; assumed: number; n: number }>();
    for (const s of ss) {
      const x = by.get(s.app) || { app: s.app, measured: 0, assumed: 0, n: 0 };
      if (s.endedBy === "default") x.assumed += s.minutes; else x.measured += s.minutes;
      x.n++; by.set(s.app, x);
    }
    const apps = [...by.values()].sort((p, q) => q.measured + q.assumed - (p.measured + p.assumed));
    return { launches: a.launches.filter((o: Open) => isQuad2(o.app, o.activity)).length, sessions: ss.length,
      measured: r1(sum(apps, (x) => x.measured)), assumed: r1(sum(apps, (x) => x.assumed)), apps };
  }

  const dimsOf = (opens: Open[]) => DIMENSIONS.map((d) => {
    const n = opens.filter(d.test).length, calls = d.alsoDoneBy ? opens.filter(d.alsoDoneBy).length : 0;
    return { key: d.key, name: d.name, what: d.what, count: n, need: d.need, calls, done: n >= d.need || calls > 0 };
  });

  const isApp = (app: string) => !!(INV && INV.apps[app] && INV.apps[app].url);
  function analyze(dayRows: Row[], day: string): Analysis {
    const start = dayStartOf(day), end = start + DAY;
    const { rows, identical, dupSessions } = dedupe(dayRows);
    const ev = (n: string) => rows.filter((r) => r.event === n);
    const opens: Open[] = ev("open").map((r) => {
      const m = modeOf(r.app, r.activity);
      return { t: r.t, app: r.app, activity: r.activity, label: m.label, mode: m.mode, weight: r.weight || 0,
        points: +r.points_added || 0, before: r.level_before, after: r.level_after, band: r.band_after,
        sw: +r.switch_penalty || 0, ck: +r.check_penalty || 0 };
    });
    const counted = opens.filter((o) => o.app !== "back to work"); // "Back to work" is a marker, not a launch (any of its modes)
    const sessions: Open[] = ev("session_end").map((r) => {
      const s = r.session_key ? +r.session_key.split("|")[0] : r.t - (+r.session_minutes || 0) * MIN;
      return { start: s, end: s + (+r.session_minutes || 0) * MIN, app: r.app, activity: r.activity, minutes: +r.session_minutes || 0,
        endedBy: r.ended_by, weight: r.weight || 0, refund: +r.glance_refund || 0, levelStart: r.level_before, levelEnd: r.level_after,
        points: +r.points_added || 0, workBuildup: +r.work_buildup || 0, workStretch: +r.work_stretch_min || 0 };
    });
    // "time in apps" is time in apps with a link: not Back to work, meals, walks or other log-only launches.
    // A session whose end was never seen counts its assumed default length: kept apart from measured time.
    const appSessions = sessions.filter((x) => isApp(x.app));
    for (const o of opens) {
      const s = sessions.find((x) => x.app === o.app && Math.abs(x.start - o.t) <= 2000);
      o.session = s ? { minutes: s.minutes, endedBy: s.endedBy, refund: s.refund } : null;
    }
    const curve = buildCurve(rows);
    const first = rows.length ? rows[0].t : start, last = rows.length ? rows[rows.length - 1].t : start;
    const now = clock(), inProgress = now >= start && now < end;

    // time in each band, minute by minute between first and last use
    const bandMinutes: Record<string, number> = { calm: 0, steady: 0, loaded: 0, frayed: 0 };
    for (let t = first; t < last; t += MIN) { const l = levelAt(curve, t); if (l != null) bandMinutes[bandOf(l)]++; }

    const wakeRow = ev("wake")[0];
    const peakRow = rows.reduce<Row | null>((p, r) => (r.level_after != null && (!p || r.level_after > p.level_after) ? r : p), null);
    let peak: Open | null = null;
    if (peakRow) {
      const o = opens.find((x) => x.t === peakRow.t);
      const refundRow = sessions.find((s) => o && s.app === o.app && Math.abs(s.start - o.t) <= 2000 && s.refund);
      peak = { level: peakRow.level_after, t: peakRow.t, app: o ? o.app : null, mode: o ? o.mode : null,
        afterRefund: refundRow ? refundRow.levelEnd : null };
    }
    const feels = ev("feel").map((r) => ({ t: r.t, felt: +r.felt, computed: r.computed_level, gap: +r.felt - r.computed_level,
      confirmed: r.feel_confirmed, source: r.feel_source || "self" }));
    const nudgeIds = [...new Set(ev("nudge").map((r) => r.nudge_id))];
    const nudges = nudgeIds.map((id) => {
      const n = rows.find((r) => r.event === "nudge" && r.nudge_id === id)!;
      const o = rows.filter((r) => r.event === "nudge_outcome" && r.nudge_id === id).pop();
      return { id, t: n.t, reason: n.nudge_reason, outcome: o ? o.nudge_outcome : "open", responseMin: o && o.response_min != null ? +o.response_min : null };
    });
    const dupNudgeRows = ev("nudge").length - nudgeIds.length;
    const rests = rows.filter((r) => RESTS.includes(r.event)).map((r) => ({ t: r.t, kind: r.event, minutes: +r.break_minutes || 0,
      credited: r.rest_credited_minutes != null ? +r.rest_credited_minutes : null, capped: !!r.rest_capped,
      before: r.level_before, after: r.level_after, sleepMinutes: r.sleep_minutes }));
    const autoBreaks = rests.filter((r) => r.kind === "auto_break");

    // by hour, from 4 AM
    const byHour = Array.from({ length: 24 }, (_, i) => ({ i, t: start + i * HOUR, launches: 0, net: 0, added: 0, removed: 0, peak: null, minutes: 0 } as Open));
    const slot = (t: number) => Math.max(0, Math.min(23, Math.floor((t - start) / HOUR)));
    for (const o of counted) { const h = byHour[slot(o.t)]; h.launches++; h.net += o.points; if (o.points > 0) h.added += o.points; else h.removed += o.points; }
    for (const r of rows) if (r.level_after != null) { const h = byHour[slot(r.t)]; h.peak = Math.max(h.peak ?? 0, r.level_after); }
    for (const s of appSessions) if (s.endedBy !== "default") byHour[slot(s.start)].minutes += s.minutes;

    // by app
    const apps = new Map<string, Open>();
    for (const o of counted) {
      if (!apps.has(o.app)) apps.set(o.app, { app: o.app, launches: 0, net: 0, minutes: 0, noSession: 0 });
      const a = apps.get(o.app)!; a.launches++; a.net += o.points;
      if (!o.session && o.activity !== "going_to_sleep") a.noSession++;
    }
    for (const s of appSessions) if (apps.has(s.app)) {
      const a = apps.get(s.app)!;
      if (s.endedBy === "default") a.assumed = (a.assumed || 0) + s.minutes; else a.minutes += s.minutes;
    }
    const byApp = [...apps.values()].sort((a, b) => b.net - a.net || b.launches - a.launches);

    const dims = dimsOf(opens);

    const s: Open = {
      firstUse: first, lastUse: last, inProgress,
      wake: wakeRow ? { t: wakeRow.t, sleepMinutes: wakeRow.sleep_minutes } : null,
      launchesAll: opens.length, launches: counted.length, backToWork: opens.length - counted.length,
      net: r1(sum(counted, (o) => o.points)), added: r1(sum(counted.filter((o) => o.points > 0), (o) => o.points)),
      removed: r1(sum(counted.filter((o) => o.points < 0), (o) => o.points)),
      glance: r1(sum(sessions, (x) => x.refund)),
      bands: Object.fromEntries(BAND_NAMES.map((b) => [b, opens.filter((o) => o.band === b).length])),
      peak, timeInApps: r1(sum(appSessions.filter((x) => x.endedBy !== "default"), (x) => x.minutes)),
      timeInAppsAssumed: r1(sum(appSessions.filter((x) => x.endedBy === "default"), (x) => x.minutes)),
      assumedSessions: appSessions.filter((x) => x.endedBy === "default").length,
      work: officeWork(rows, opens, now, inProgress),
      manualBreaks: rests.filter((r) => r.kind === "break_end").length,
      idleBreaks: autoBreaks.length, idleCapped: autoBreaks.filter((r) => r.capped).length,
      checkins: feels.length, checkinGap: feels.length ? r1(mean(feels.map((f) => Math.abs(f.gap)))!) : null,
      nudges: nudges.length, nudgesFollowed: nudges.filter((n) => ["break", "calming", "roulette"].includes(n.outcome)).length,
      nudgesOpen: nudges.filter((n) => n.outcome === "open").length,
      dimsDone: dims.filter((d) => d.done).length,
    };
    s.effective = r1(s.net - s.glance);
    const out: Analysis = { version: ANALYSIS_VERSION, day, user, computedAt: now, start, end, summary: s, bandMinutes,
      curve, launches: opens, sessions, rests, byHour, byApp, feels, nudges, dims };
    out.moments = keyMoments(out);
    out.problems = loggingProblems(out, { identical, dupSessions, dupNudgeRows, rows });
    return out;
  }

  // Office work: each "Back to work" runs until your next action (a launch, break, check-in or chip),
  // since the phone wasn't used in between. If you answered "how long?", that answer counts. A gap of
  // 5+ hours (or no next action) can't be told apart from leaving work, so it counts the logged default.
  function officeWork(rows: Row[], opens: Open[], now: number, inProgress: boolean) {
    const actions = rows.filter((r) => ["open", "break", "feel", "context"].includes(r.event)).map((r) => r.t);
    const blocks: { start: number; end: number; minutes: number; kind: string }[] = [];
    for (const o of opens.filter((x) => x.app === "back to work")) {
      const next = actions.find((t) => t > o.t), s = o.session;
      let minutes: number, kind: string;
      if (s && s.endedBy === "answered") { minutes = s.minutes; kind = "answered"; }
      else if (next && next - o.t < 300 * MIN) { minutes = (next - o.t) / MIN; kind = "measured"; }
      else if (!next && inProgress) { minutes = Math.min(now - o.t, 300 * MIN) / MIN; kind = "ongoing"; }
      else { minutes = s ? s.minutes : (INV && INV.sessionDefaultMin && INV.sessionDefaultMin["back to work"]) || 20; kind = "assumed"; }
      blocks.push({ start: o.t, end: o.t + minutes * MIN, minutes: r1(minutes), kind });
    }
    if (!blocks.length) return null;
    return { start: blocks[0].start, end: blocks[blocks.length - 1].end, minutes: r1(sum(blocks, (b) => b.minutes)), blocks,
      assumed: r1(sum(blocks.filter((b) => b.kind === "assumed"), (b) => b.minutes)) };
  }

  function keyMoments(a: Analysis) {
    const m: { t: number; text: string }[] = [], L: Open[] = a.launches, stim = L.filter((o) => o.weight > 0);
    if (a.summary.wake) {
      const morning = a.nudges.find((n: Open) => n.reason === "morning_roulette" && Math.abs(n.t - a.summary.wake.t) < 30 * MIN);
      m.push({ t: a.summary.wake.t, text: `Wake after ${fmtMin(a.summary.wake.sleepMinutes)} of sleep.${morning ? " The morning roulette fired on the first launch." : ""}` });
    }
    // bursts: 4+ stimulating launches, each within 3 min of the last
    for (let i = 0; i < stim.length;) {
      let j = i;
      while (j + 1 < stim.length && stim[j + 1].t - stim[j].t <= 3 * MIN) j++;
      if (j - i + 1 >= 4) {
        const b = stim.slice(i, j + 1), apps = [...new Set(b.map((o) => o.app))];
        const ck = sum(b, (o) => o.ck), sw = sum(b, (o) => o.sw);
        let text = `${b.length} launches in ${Math.max(1, Math.round((b[b.length - 1].t - b[0].t) / MIN))} min (${apps.join(", ")}). Level ${b[0].before} → ${b[b.length - 1].after}`;
        if (ck || sw) text += `, including ${[ck ? `${r1(ck)} checking-loop` : "", sw ? `${r1(sw)} switching` : ""].filter(Boolean).join(" and ")} penalty points`;
        const f = a.feels.find((x: Open) => x.t > b[0].t && x.t - b[b.length - 1].t < 30 * MIN);
        if (f) text += `. You reported felt ${f.felt} at ${fmtT(f.t)} (tracker ${f.computed})`;
        m.push({ t: b[0].t, text: text + "." });
      }
      i = j + 1;
    }
    for (let i = 1; i < L.length; i++) { // long quiet stretches
      const gap = L[i].t - L[i - 1].t;
      if (gap >= 2 * HOUR) m.push({ t: L[i - 1].t, text: `No launches for ${fmtMin(gap / MIN)} (until ${fmtT(L[i].t)}).` });
    }
    const lateFirst = stim.find((o) => lateNight(o.t) && o.t > a.start + 12 * HOUR);
    if (lateFirst) m.push({ t: lateFirst.t, text: `${lateFirst.app} (${lateFirst.label}). From here the late-night 1.5× applies to every stimulating launch.` });
    for (const o of L) if (o.after > 75 && o.before <= 75) {
      const n = a.nudges.find((x: Open) => Math.abs(x.t - o.t) < 5000);
      const follow = n ? (n.outcome === "open" ? " A frayed nudge fired and is still open." : ` A frayed nudge fired: ${n.outcome}${n.responseMin != null ? ` after ${n.responseMin} min` : ""}.`) : "";
      m.push({ t: o.t, text: `${o.app} (${o.mode === "default" ? o.label : o.mode}) took the level to ${o.after} (frayed).${follow}` });
    }
    for (const s of a.sessions) {
      if (s.weight < 0 && s.minutes >= 8 && s.levelStart - s.levelEnd >= 3) m.push({ t: s.start, text: `${s.app} for ~${Math.round(s.minutes)} min. Level ${s.levelStart} → ${s.levelEnd}.` });
      if (s.weight > 0 && s.minutes >= 15) m.push({ t: s.start, text: `${s.app} for ${s.endedBy === "default" ? `${Math.round(s.minutes)} min (assumed: the real end wasn't seen)` : `~${Math.round(s.minutes)} min`}, ${signed(s.points)} for the time.` });
    }
    for (const f of a.feels) if (Math.abs(f.gap) >= 30) m.push({ t: f.t, text: `Check-in: felt ${f.felt} vs tracker ${f.computed} (${f.gap > 0 ? "tracker too low" : "tracker too high"}).` });
    return m.sort((x, y) => x.t - y.t);
  }

  function loggingProblems(a: Analysis, d: { identical: Row[]; dupSessions: Row[]; dupNudgeRows: number; rows: Row[] }) {
    const p: string[] = [];
    if (d.dupNudgeRows) p.push(`${d.dupNudgeRows} nudge row(s) were logged twice (counted once here).`);
    if (d.identical.length) p.push(`${d.identical.length} row(s) were posted twice, identically (counted once here): ${d.identical.map((r) => `${r.event}${r.nudge_reason ? ` (${r.nudge_reason.replace(/_/g, " ")})` : r.app ? ` (${r.app})` : ""} at ${fmtT(r.t)}`).join(", ")}.`);
    if (d.dupSessions.length) p.push(`${d.dupSessions.length} session end(s) were written twice: ${[...new Set(d.dupSessions.map((r) => r.app))].join(", ")} (the first close is kept).`);
    const lastOpen = a.launches[a.launches.length - 1];
    const missing: Open[] = a.launches.filter((o: Open) => !o.session && o.activity !== "going_to_sleep" && o.app !== "back to work"
      && !(a.summary.inProgress && o === lastOpen));
    if (missing.length) {
      const by: Record<string, number> = {};
      for (const o of missing) by[o.app] = (by[o.app] || 0) + 1;
      p.push(`${missing.length} launch(es) have no session end, so their time is unknown: ${Object.entries(by).map(([k, v]) => `${k}${v > 1 ? ` ×${v}` : ""}`).join(", ")}.`);
    }
    if (!p.length) p.push("None found.");
    return p;
  }

  function takeaways(a: Analysis, cmp: Comparison | null) {
    const t: string[] = [], s = a.summary, H: Open[] = a.byHour;
    // spikes: runs of hours with 15+ net points
    const wins: { from: number; to: number; net: number }[] = [];
    for (let i = 0; i < 24; i++) if (H[i].net >= 15) {
      const w = wins[wins.length - 1];
      if (w && w.to === i - 1) { w.to = i; w.net += H[i].net; } else wins.push({ from: i, to: i, net: H[i].net });
    }
    wins.sort((x, y) => y.net - x.net);
    if (wins.length && s.net > 0) {
      const top = wins.slice(0, 2), share = Math.round((100 * sum(top, (w) => w.net)) / s.net);
      const name = (w: { from: number; to: number }) => (w.from === w.to ? fmtT(H[w.from].t) : `${fmtT(H[w.from].t)}–${fmtT(H[w.to].t + HOUR)}`);
      t.push(`${top.length > 1 ? "Two spikes" : "One spike"}: ${top.map((w) => `${name(w)} (${signed(w.net)})`).join(" and ")}, ${share}% of the day's ${s.net} net points.`);
    }
    // the longest stretch at or under 50
    let best: [number, number] | null = null, runStart: number | null = null;
    for (let x = s.firstUse; x <= s.lastUse; x += MIN) {
      const l = levelAt(a.curve, x);
      if (l != null && l <= 50) { const from: number = runStart ?? x; runStart = from; if (!best || x - from > best[1] - best[0]) best = [from, x]; }
      else runStart = null;
    }
    if (best && best[1] - best[0] >= 2 * HOUR) t.push(`Calm stretch: from ${fmtT(best[0])} to ${fmtT(best[1])} the level stayed at or under 50.`);
    { const q = quad2Of(a), tot = q.measured + q.assumed;
      t.push(q.launches ? `Quad 2 (important, not urgent): ${q.launches} launch${q.launches > 1 ? "es" : ""}, ${fmtMin(tot)} across ${q.apps.length} app${q.apps.length === 1 ? "" : "s"}${q.assumed ? ` (${fmtMin(q.assumed)} of it assumed)` : ""}.`
        : "No quad 2 time today: nothing was launched in quad 2 mode."); }
    { const wb = sum(a.sessions, (x) => x.workBuildup), longest = Math.max(0, ...a.sessions.map((x: Open) => x.workStretch));
      if (wb > 0) t.push(`Long work stretches added ${r1(wb)} points (the longest ran ${fmtMin(longest)} without a break; the build-up starts after 25 min).`);
      else if (longest) t.push(`Work stretches stayed under the 25-minute build-up (longest ${fmtMin(longest)}).`); }
    if (s.work) t.push(`Office work: ${fmtMin(s.work.minutes)} between ${fmtT(s.work.start)} and ${fmtT(s.work.end)}, in ${s.work.blocks.length} Back to work block${s.work.blocks.length > 1 ? "s" : ""}${s.work.assumed ? ` (${fmtMin(s.work.assumed)} of it assumed)` : ""}.`);
    if (s.timeInAppsAssumed) t.push(`Time in apps: ${fmtMin(s.timeInApps)} measured. Another ${fmtMin(s.timeInAppsAssumed)} is assumed: ${s.assumedSessions} session${s.assumedSessions > 1 ? "s" : ""} where you didn't come back to the launcher, so each counts its default length (20 min, 45 for streaming).`);
    if (s.glance > 0 && s.added > 0) t.push(`${s.glance} points (${Math.round((100 * s.glance) / s.added)}% of those added) came back as glance refunds: many launches were quick looks of under 10 seconds.`);
    const late = a.launches.filter((o: Open) => lateNight(o.t) && o.t > a.start + 12 * HOUR && o.app !== "back to work");
    const lateNet = sum(late, (o) => o.points);
    if (lateNet > 0 && s.net > 0) t.push(`${r1(lateNet)} points (${Math.round((100 * lateNet) / s.net)}%) came after 10 PM, where each stimulating launch counts 1.5×.`);
    if (s.peak && s.peak.app) t.push(`Peak ${s.peak.level} at ${fmtT(s.peak.t)} came from ${s.peak.app}${s.peak.mode && s.peak.mode !== "default" ? ` (${s.peak.mode})` : ""}${s.peak.afterRefund != null ? `; ${s.peak.afterRefund} after its glance refund` : ""}.`);
    if (s.nudges) t.push(`Nudges: ${s.nudgesFollowed} of ${s.nudges} followed${s.nudgesOpen ? `, ${s.nudgesOpen} still open` : ""}.`);
    if (!s.checkins) t.push("No check-ins today, so the tracker is uncalibrated for this day.");
    else {
      const hi = a.feels.reduce((p: Open | null, f: Open) => (!p || f.gap < p.gap ? f : p), null), lo = a.feels.reduce((p: Open | null, f: Open) => (!p || f.gap > p.gap ? f : p), null);
      t.push(`${s.checkins} check-in(s), mean gap ${s.checkinGap} points. Biggest misses: tracker too high at ${fmtT(hi.t)} (${hi.computed} vs felt ${hi.felt}), too low at ${fmtT(lo.t)} (${lo.computed} vs felt ${lo.felt}).`);
    }
    const frayedTimes: number[] = a.launches.filter((o: Open) => o.after > 75).map((o: Open) => o.t);
    if (frayedTimes.length && !frayedTimes.some((ft) => a.feels.some((f: Open) => f.t >= ft && f.t - ft < 30 * MIN)))
      t.push("No check-in within 30 min of any frayed reading, so the frayed level is unconfirmed.");
    const missing = a.dims.filter((d: Open) => !d.done).map((d: Open) => d.name);
    t.push(`${s.dimsDone} of ${DIMENSIONS.length} dimensions done${missing.length ? ` (missing: ${missing.join(", ")})` : ""}.`);
    if (cmp && cmp.summary) {
      const c = cmp.summary, num = (v: number | null) => (v != null ? r1(v) : "–");
      t.push(`Compared with ${cmp.name}: points ${s.net} vs ${num(c.net)}, launches ${s.launches} vs ${num(c.launches)}, peak ${s.peak ? s.peak.level : "–"} vs ${num(c.peakLevel)}, frayed launches ${s.bands.frayed} vs ${num(c.frayed)}.`);
    }
    return t;
  }

  // ---------- comparison targets (computed live from events) ----------
  const numbers = (a: Analysis): Record<string, number | null> => ({ launches: a.summary.launches, net: a.summary.net, added: a.summary.added, removed: a.summary.removed,
    glance: a.summary.glance, effective: a.summary.effective, peakLevel: a.summary.peak ? a.summary.peak.level : null,
    timeInApps: a.summary.timeInApps, officeMin: a.summary.work ? a.summary.work.minutes : 0, quad2Min: quad2Of(a).measured + quad2Of(a).assumed, frayed: a.summary.bands.frayed, idleBreaks: a.summary.idleBreaks,
    manualBreaks: a.summary.manualBreaks, checkins: a.summary.checkins, dimsDone: a.summary.dimsDone,
    frayedMin: a.bandMinutes.frayed, loadedMin: a.bandMinutes.loaded, steadyMin: a.bandMinutes.steady, calmMin: a.bandMinutes.calm });
  const analyzedCache = new Map<string, Analysis>();
  function analysisFor(day: string): Analysis {
    if (!analyzedCache.has(day)) analyzedCache.set(day, analyze(DAYS.get(day) || [], day));
    return analyzedCache.get(day)!;
  }
  function priorDays(day: string, n = 7) {
    return [...DAYS.keys()].filter((k) => k < day && DAYS.get(k)!.length >= 3).sort().slice(-n);
  }
  function compareTarget(sel: string | null, day: string): Comparison | null {
    if (!sel || sel === "none") return null;
    if (sel === "mean" || sel === "median") {
      const days = priorDays(day);
      if (!days.length) return null;
      const as = days.map(analysisFor), f = sel === "mean" ? mean : median;
      const keys = Object.keys(numbers(as[0])), summary: Record<string, number | null> = {};
      for (const k of keys) summary[k] = f(as.map((x) => numbers(x)[k]).filter((v) => v != null) as number[]);
      const curve: Pt[] = [];
      for (let off = 0; off <= DAY; off += 10 * MIN) {
        const vals = as.map((x) => levelAt(x.curve, x.start + off)).filter((v) => v != null) as number[];
        if (vals.length) curve.push([off, f(vals)!]);
      }
      const hours = Array.from({ length: 24 }, (_, i) => f(as.map((x) => x.byHour[i].net)));
      return { name: `the ${sel} of ${days.length} earlier day${days.length > 1 ? "s" : ""}`, short: sel === "mean" ? "Average" : "Median", summary, curveOffsets: curve, hours };
    }
    const a = analysisFor(sel);
    return { name: fmtDay(sel), short: fmtDay(sel), summary: numbers(a), curveOffsets: a.curve.map(([t, v]: Pt) => [t - a.start, v]), hours: a.byHour.map((h: Open) => h.net) };
  }

  return { days: DAYS, analyze, analysisFor, compareTarget, priorDays, keyMoments, takeaways, quad2Of, dimsOf, numbers, isApp };
}
export type Report = ReturnType<typeof createReport>;
