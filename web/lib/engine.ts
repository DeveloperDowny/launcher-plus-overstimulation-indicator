// The launcher's rules: levels, sessions, breaks, nudges, prompts and held-launch cards.
// No DOM and no network: everything outside comes in through Env, so the same rules can be tested against recorded
// behaviour (tests/engine.test.mjs) and ported to Dart (mobile/lib/engine.dart). Change both, then run both tests.

// ---------- types ----------
export type Activity = { label: string; weight: number; modes: string[] };
export type AppEntry = { aliases: string[]; url: string; default: string; supports: string[] };
export type LaunchExtra = { opens?: string; roulette: string; rouletteLabel?: string; nudge: string; covers?: string };
export type Inventory = {
  activities: Record<string, Activity>;
  apps: Record<string, AppEntry>;
  urlOverrides: Record<string, string>;
  roulette: { url: string; clipboard: string; morning: string; delayMs: number; copyLists?: Record<string, string> };
  launchExtras?: Record<string, LaunchExtra>;
  quad2Default?: Record<string, "*" | string[]>;
  doomscroll?: { activities: string[]; streak: number };
  nightMult?: Record<string, number>;
  sessionDefaultMin?: Record<string, number>;
};
export type Row = Record<string, any>; // one row of the events / feedback table
export type Session = { app: string; activity: string; weight: number; mult: number; startedAt: number; levelAtStart: number;
  launchPoints: number; device: string | null; workStart?: number };
export type Nudge = { id: string; reason: string; at: number };
export type State = {
  level: number; updatedAt: number; startedAt: number; lastEventAt: number | null; lastBreakAt: number | null;
  opens: [number, string][];                 // [ms, app] stimulating launches since the last rest, last CHECK_WINDOW_MIN
  lastSwitchPenaltyAt: number | null; lastCheckPenaltyAt: Record<string, number>; doomStreak: number; lastOpenWakeDay: string | null;
  session: Session | null;
  lastClosedSessionKey: string | null;       // "<startedAt>|<app>" of the last session_end, so a session is closed once
  work: { min: number; endedAt: number } | null; // minutes in the current Back to work stretch and when its last block ended
  orphan: Session | null;                    // a launch from long ago whose session_end was never logged; closed with the default length
  breakStartedAt: number | null; levelAtBreakStart: number | null; restStartAt: number | null;
  wakeDay: string | null; lastWakeDay: string | null; wakeAt: number | null; lastSleepLogAt: number | null;
  sleepQuality: { day: string; value: string } | null; // from the morning card
  highPrompted: boolean;                     // prompt_high already queued in this burst
  lastLaunchAt: number | null;               // for the active time between launches (random prompts)
  nudge: Nudge | null;
};
// a held launch (or a RailOne reminder). key is the app or activity in launchExtras, or an automatic nudge
export type ExtraCard = { key: string; app: string; act: string; at: number; done: { opens?: boolean; roulette?: boolean }; seen: string[]; info: LaunchExtra | null };
export type FeelCard = "self" | "prompt";
type ActionKind = "launch" | "break" | "feel" | "context" | "morning" | "roulette_btn";
type ActionInfo = { app?: string; weight?: number };

export interface Env {
  now(): number;
  random(): number;
  newId(): string;
  get(key: string): string | null;           // small per-device settings (localStorage on the web)
  set(key: string, value: string): void;
  del(key: string): void;
  post(table: "events" | "feedback", row: Row): void; // queue a row for the server
  openUrl(url: string, app?: string, activity?: string): void; // must work inside the tap that caused it
  copy(text: string): Promise<void>;
  later(fn: () => void, ms: number): void;
  toast(message: string): void;
  onState?(state: State): void;              // after a tap logged something (other tabs)
}

// ---------- constants ----------
const POINTS_PER_WEIGHT = 1.5, DECAY_PER_MIN = 0.3, BREAK_RELIEF = 0.6;
const SWITCH_WINDOW_MIN = 5, SWITCH_APPS = 3, AUTO_BREAK_IDLE_MIN = 20;
const LATE_NIGHT_START = 22, LATE_NIGHT_END = 5, LATE_NIGHT_MULT = 1.5; // 10 PM-5 AM local: likely under-rested, prioritise sleep
const SESSION_GRACE_MIN = 5;        // first 5 min of a session are covered by the launch cost
const PER_MIN_PER_WEIGHT = 0.1;     // per-minute cost after grace = weight * this (* late-night mult)
const SESSION_DEFAULT_MIN = 20;     // assumed session length when the real length is unknown
const SESSION_MAX_MIN = 90;         // upper bound for "the whole time" answers
// work build-up: in a long stretch of Back to work the level keeps rising once 25 min have passed since the last break
const WORK_GRACE_MIN = 25;
const WORK_BASE_PER_MIN = 0.1;      // points per minute just past 25 min (decay is off in that time)...
const WORK_GROWTH = 0.005;          // ...rising by this much each further minute (about +7 after 1 h, +32 after 2 h, +75 after 3 h)
const WORK_RESET_GAP_MIN = 5;       // 5+ min away from work (or a break tap) starts a new stretch
const WORK_ANSWER_MAX_MIN = 240;    // "the whole time" for a Back to work can be this long
const CHECK_REPEATS = 3, CHECK_WINDOW_MIN = 10; // same app 3 times in 10 min = checking loop
export const BREAK_FULL_MIN = 15;   // a break this long gets the full BREAK_RELIEF
const SLEEP_GAP_MIN = 300;          // a gap of 5+ hrs before an action = sleep -> wake event; never capped
export const REST_CAP_MIN = 30;     // minutes of a break or idle gap that count: phone use outside the launcher is invisible
const GLANCE_SEC = 10, GLANCE_KEEP = 0.5; // a measured session under 10 s keeps half of its launch points
const PROMPT_AFTER_REST_MIN = 60;   // first action after a non-sleep rest this long
const PROMPT_HIGH_LEVEL = 75;       // first time a burst reaches this
const PROMPT_RANDOM_EVERY_MIN = 180;// average spacing of random prompts while active
const PROMPT_MAX_PER_DAY = 4, PROMPT_MIN_GAP_MIN = 90;
const FEEL_CONFIRM_DELTA = 30;      // confirm a check-in that moves the level by 30+ points
const DOUBLE_TAP_MS = 2000;
const NUDGE_WINDOW_MIN = 10;
const EXTRA_CARD_HOURS = 3;
export const SCORING_VERSION = "2026-11-cap-glance"; // on every event, so the scoring eras can be told apart
const BANDS: [number, string, string][] = [[25, "calm", "Plenty of room. Go ahead."], [50, "steady", "Fine, but you're warming up."],
  [75, "loaded", "Getting heavy. A break would help."], [100, "frayed", "Overstimulated. Stop adding input; take a break."]];
const MIN = 60000;
const COPY_MODE_NAMES: Record<string, string> = { roulette_morning: "Morning reflections", roulette_physical_care: "Physical care", roulette_fruit: "Fruits for the train",
  roulette_alternatives: "Things to do instead", roulette_gentle: "Gentle ideas", roulette_dsa: "DSA problems" };
const AUTO_NUDGE_KEYS = ["morning_roulette", "frayed_roulette", "doomscroll_roulette"];

// ---------- helpers ----------
const pad = (n: number) => String(n).padStart(2, "0");
const localDate = (d: Date) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
export const wakeDayOf = (t: number) => localDate(new Date(t - 4 * 60 * MIN)); // the day runs 4 AM to 4 AM
const lateNight = (t: number) => { const h = new Date(t).getHours(); return h >= LATE_NIGHT_START || h < LATE_NIGHT_END; };
const bandOf = (l: number) => BANDS.find((b) => l <= b[0])!;
const clamp = (l: number) => Math.max(0, Math.min(100, l));
const round1 = (x: number) => Math.round(x * 10) / 10, round2 = (x: number) => Math.round(x * 100) / 100;
const iso = (ms: number) => new Date(ms).toISOString();
const isWorkApp = (app: string) => app === "back to work";
const sessionKey = (s: Session) => s.startedAt + "|" + s.app;
const WEEKDAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];

export function freshState(t: number): State {
  return { level: 0, updatedAt: t, startedAt: t, lastEventAt: null, lastBreakAt: null, opens: [], lastSwitchPenaltyAt: null, lastCheckPenaltyAt: {},
    doomStreak: 0, lastOpenWakeDay: null, session: null, lastClosedSessionKey: null, work: null, orphan: null, breakStartedAt: null, levelAtBreakStart: null,
    restStartAt: null, wakeDay: null, lastWakeDay: null, wakeAt: null, lastSleepLogAt: null, sleepQuality: null, highPrompted: false, lastLaunchAt: null, nudge: null };
}
// one rest formula for breaks, auto-breaks and wake: the larger of plain decay or scaled relief, never both
function restRelief(levelBefore: number, minutes: number) {
  const scaled = levelBefore * BREAK_RELIEF * Math.min(1, minutes / BREAK_FULL_MIN);
  return Math.min(levelBefore, Math.max(DECAY_PER_MIN * minutes, scaled));
}
// one place that turns a rest into a level. Sleep (5+ hrs) is never capped
function restOutcome(before: number, minutes: number) {
  const credited = minutes >= SLEEP_GAP_MIN ? minutes : Math.min(minutes, REST_CAP_MIN);
  const after = before - restRelief(before, credited);
  return { credited, capped: credited < minutes, relief: before - after, after };
}
// s0: minutes already in the stretch before this block; m: this block's minutes. Past WORK_GRACE_MIN the level builds
// up at a rate that grows with every minute, and plain decay does not run in those minutes.
function workBuildup(s0: number, m: number) {
  const x0 = Math.max(WORK_GRACE_MIN, s0), x1 = s0 + m;
  if (x1 <= x0) return { post: 0, points: 0 };
  const d0 = x0 - WORK_GRACE_MIN, d1 = x1 - WORK_GRACE_MIN;
  return { post: x1 - x0, points: WORK_BASE_PER_MIN * (d1 - d0) + (WORK_GROWTH * (d1 * d1 - d0 * d0)) / 2 };
}
// apps whose name or aliases contain the text; the first one is what Enter launches
export function searchApps(inv: Inventory, text: string): [string, AppEntry][] {
  const f = text.trim().toLowerCase();
  return f ? Object.entries(inv.apps).filter(([key, a]) => (key + " " + a.aliases.join(" ")).toLowerCase().includes(f)) : [];
}
export function modesOf(inv: Inventory, key: string) { // the buttons of an app's card
  const a = inv.apps[key];
  return a.supports.filter((id) => id !== "app_switching" || a.default === "app_switching") // auto-detected, not a mode
    .map((id) => ({ id, main: id === a.default, label: id === a.default ? `${a.url ? "Open" : "Log"} ${key}` : `${inv.activities[id].modes[0] || inv.activities[id].label} (${inv.activities[id].weight})` }));
}

// ---------- the engine ----------
export class Engine {
  S: State;
  pendingSession: { snap: Session; gap: number } | null = null; // closed after a long gap, waiting for "how long were you on X?"
  extraCard: ExtraCard | null = null;
  promptQueued: string | null = null;   // feel_source of a prompted check-in waiting to be shown
  promptShown: string | null = null;    // feel_source of the prompt card on screen
  promptSeq = 0;                        // goes up with each new prompt card, so its slider starts at 50
  pendingFeel: { v: number; card: FeelCard; cur: number } | null = null; // a big jump waiting for a yes
  lastFeel: { felt: number; computed: number } | null = null;
  askAccuracy = false;
  morningAns: Record<string, string> = {};
  leftAt: number | null = null;         // when the launcher last went out of view
  version = 0;                          // goes up on every change; the UI re-renders on it
  private inv: Inventory | null = null;
  private doom = { activities: ["short_videos", "social_profiles", "news"], streak: 3 }; // overridden by the inventory
  private lastTap: { key: string; at: number } | null = null;
  private rouletteText: string | null = null;
  private showRoulette = false;
  private acting = false;               // while a tap is handled, so a prompt never shows before that tap's nudge
  private logged = false;
  private listeners = new Set<() => void>();
  private env: Env;
  readonly userId: string;
  readonly deviceId: string;

  constructor(env: Env, userId: string) {
    this.env = env;
    this.userId = userId;
    let id = env.get("deviceId");
    if (!id) { id = env.newId(); env.set("deviceId", id); }
    this.deviceId = id;
    this.S = freshState(env.now());
  }

  subscribe = (fn: () => void) => { this.listeners.add(fn); return () => { this.listeners.delete(fn); }; };
  get inventory() { return this.inv; }
  setInventory(inv: Inventory) { this.inv = inv; if (inv.doomscroll) this.doom = inv.doomscroll; this.render(); }

  /** Begin with a state rebuilt from the tester's events, plus the cards that were on screen before a reload. */
  start(state: State) {
    this.S = state;
    try {
      const p = JSON.parse(this.env.get("promptShown_" + this.userId) || "null");
      if (p && this.env.now() - p.at < 30 * MIN) { this.promptShown = p.source; this.promptSeq++; } else this.env.del("promptShown_" + this.userId);
    } catch { /* unreadable: no prompt */ }
    try {
      const c = JSON.parse(this.env.get("extraCard_" + this.userId) || "null");
      this.extraCard = c && this.env.now() - c.at < EXTRA_CARD_HOURS * 3600000 ? c : null;
    } catch { this.extraCard = null; }
    this.render();
  }
  /** Another tab on this device changed the state. */
  mirror(state: State) { this.S = state; this.render(); }
  /** The server may know something newer than anything this device logged: adopt it, but keep a question or nudge that is on screen. */
  adopt(st: State, newestQueued = 0) {
    if (!st.lastEventAt || st.lastEventAt <= Math.max(this.S.lastEventAt || 0, newestQueued)) return false;
    const { pendingSession: p, S } = this;
    this.pendingSession = p && st.lastClosedSessionKey !== sessionKey(p.snap) ? p : null;
    if (S.nudge && !st.nudge && this.env.now() - S.nudge.at <= NUDGE_WINDOW_MIN * MIN) st.nudge = S.nudge;
    this.S = st;
    this.render();
    return true;
  }
  /** Every 30 s and after every change: shows a waiting prompt when nothing else is on screen, then updates the UI. */
  render() {
    this.maybeShowPrompt(this.env.now());
    this.version++;
    this.listeners.forEach((f) => f());
  }

  // ---------- inventory lookups ----------
  // how long a session counts when its real end is unknown: 20 min, or 45 for streaming apps and Back to work
  private defaultMinFor(app: string) { return this.inv?.sessionDefaultMin?.[app] || SESSION_DEFAULT_MIN; }
  private nightMultFor(actId: string) { return this.inv?.nightMult?.[actId] || LATE_NIGHT_MULT; }
  private multAt(t: number, actId: string, weight: number) { return weight > 0 && lateNight(t) ? this.nightMultFor(actId) : 1; } // calming/neutral launches are never boosted

  // ---------- level ----------
  // an idle gap long enough to count as rest, measured from restStartAt (the end of the last session)
  private idleRest(t: number) {
    const S = this.S;
    if (S.session || this.pendingSession || S.breakStartedAt != null || S.restStartAt == null) return null;
    const gap = (t - S.restStartAt) / MIN;
    if (gap <= AUTO_BREAK_IDLE_MIN) return null;
    const before = Math.max(0, S.level - (DECAY_PER_MIN * Math.max(0, S.restStartAt - S.updatedAt)) / MIN); // level at rest start
    return { gap, before, ...restOutcome(before, gap) };
  }
  decayed(t = this.env.now()): number {
    const S = this.S;
    if (S.breakStartedAt != null) return restOutcome(S.levelAtBreakStart!, (t - S.breakStartedAt) / MIN).after; // projected
    if (S.session && isWorkApp(S.session.app)) { // a work block: the level rises live once the stretch passes 25 min
      const m = Math.min(WORK_ANSWER_MAX_MIN, Math.max(0, (t - S.session.startedAt) / MIN)), w = workBuildup(S.session.workStart || 0, m);
      return clamp(S.session.levelAtStart - DECAY_PER_MIN * (m - w.post) + w.points);
    }
    if (S.session && S.session.weight > 0) { // no decay while still in a stimulating app, up to its default length
      const past = (t - S.session.startedAt) / MIN - this.defaultMinFor(S.session.app); // beyond that nobody knows it's still going on
      return past <= 0 ? S.level : Math.max(0, S.level - DECAY_PER_MIN * past);
    }
    const rest = this.idleRest(t);
    if (rest) return rest.after; // what the next action will log; frozen once the cap is reached
    return Math.max(0, S.level - (DECAY_PER_MIN * Math.max(0, t - S.updatedAt)) / MIN);
  }
  private settle(t: number) { this.S.level = this.decayed(t); this.S.updatedAt = t; return this.S.level; }
  private minsSinceBreak() { return Math.floor((this.env.now() - (this.S.lastBreakAt ?? this.S.startedAt)) / MIN); }
  // the wake day of the latest wake; the 4 AM date when there is none, or it's 2+ days stale (short sleeps log no wake)
  private currentWakeDay() {
    const fallback = wakeDayOf(this.env.now()), day = this.S.wakeDay;
    return !day || (Date.parse(fallback) - Date.parse(day)) / 86400000 >= 2 ? fallback : day;
  }
  private resetWindows() { Object.assign(this.S, { work: null, opens: [], lastSwitchPenaltyAt: null, lastCheckPenaltyAt: {}, doomStreak: 0, highPrompted: false }); }

  // ---------- rebuild state from the newest events (pure) ----------
  deriveState(events: Row[], nowMs: number, firstTs: number | null = null): State {
    const st = freshState(nowMs);
    if (!events.length) return st;
    const ev = events.map((e): Row => ({ ...e, t: Date.parse(e.ts) })); // newest first
    const e0 = ev[0];
    st.startedAt = firstTs ?? ev[ev.length - 1].t;
    st.lastEventAt = e0.t;
    st.level = e0.level_after ?? 0; st.updatedAt = e0.t; st.restStartAt = e0.t;
    if (e0.event === "session_end") { // rest starts when the session ended, not when it was logged
      const o = ev.slice(1).find((x) => x.event === "open" && x.app === e0.app);
      if (o) st.updatedAt = st.restStartAt = o.t + (+e0.session_minutes || 0) * MIN;
    }
    // a rest resets the switching/checking windows and the doomscroll streak (pre-change "break" rows were instant rests)
    const isRest = (e: Row) => ["break_end", "auto_break", "wake"].includes(e.event) || (e.event === "break" && !e.scoring_version);
    for (const e of ev) { // the work stretch: the newest Back to work session_end since the last break or rest
      if (isRest(e) || e.event === "break") break;
      if (e.event === "session_end" && isWorkApp(e.app) && e.work_stretch_min != null) {
        const start = e.session_key ? +e.session_key.split("|")[0] : e.t - (+e.session_minutes || 0) * MIN;
        st.work = { min: +e.work_stretch_min, endedAt: start + (+e.session_minutes || 0) * MIN };
        break;
      }
    }
    for (const e of ev) { // open session: newest launch not closed by anything later (a bedtime log opens none)
      if (["session_end", "break", "break_end", "auto_break", "wake", "feel"].includes(e.event)) break;
      if (e.event !== "open") continue;
      if (e.activity !== "going_to_sleep") {
        const mult = this.multAt(e.t, e.activity, e.weight);
        const snap: Session = { app: e.app, activity: e.activity, weight: e.weight || 0, levelAtStart: e.level_after, startedAt: e.t,
          mult, launchPoints: (e.weight || 0) * POINTS_PER_WEIGHT * mult,
          device: +(this.env.get("sessionStart_" + e.user_id) || 0) === e.t ? this.deviceId : null };
        if (isWorkApp(e.app)) snap.workStart = st.work && e.t - st.work.endedAt < WORK_RESET_GAP_MIN * MIN && e.t >= st.work.endedAt ? st.work.min : 0;
        if (nowMs - e.t < SESSION_MAX_MIN * MIN) st.session = snap;
        else st.orphan = snap; // nobody came back to close it: log it with the default length at the next action
      }
      break;
    }
    for (const e of ev) { // open break: newest break with no later break_end
      if (isRest(e)) break;
      if (e.event === "break") { st.breakStartedAt = e.t; st.levelAtBreakStart = e.level_after; break; }
    }
    st.wakeDay = e0.wake_day || null;
    const wake = ev.find((e) => e.event === "wake");
    st.lastWakeDay = wake ? wake.wake_day : null;
    st.wakeAt = wake ? wake.t : null;
    const sq = ev.find((e) => e.event === "context" && e.tag === "sleep_quality");
    if (sq && sq.wake_day) st.sleepQuality = { day: sq.wake_day, value: sq.tag_value };
    const lastEnd = ev.find((e) => e.event === "session_end" && e.session_key);
    st.lastClosedSessionKey = lastEnd ? lastEnd.session_key : null;
    const restIdx = ev.findIndex(isRest);
    const sinceRest = restIdx < 0 ? ev : ev.slice(0, restIdx);
    const opens = sinceRest.filter((e) => e.event === "open" && e.weight > 0 && nowMs - e.t < CHECK_WINDOW_MIN * MIN);
    st.opens = opens.map((e): [number, string] => [e.t, e.app]).reverse();
    const sw = opens.find((e) => +e.switch_penalty > 0 && nowMs - e.t < SWITCH_WINDOW_MIN * MIN);
    st.lastSwitchPenaltyAt = sw ? sw.t : null;
    for (const e of opens) if (+e.check_penalty > 0 && st.lastCheckPenaltyAt[e.app] == null) st.lastCheckPenaltyAt[e.app] = e.t;
    for (const e of ev) { // back-to-back doomscroll launches, stopping at any other launch or a rest
      if (e.event === "open") { if (this.doom.activities.includes(e.activity)) st.doomStreak++; else break; }
      else if (isRest(e)) break;
    }
    const anyOpen = ev.find((e) => e.event === "open");
    st.lastLaunchAt = anyOpen ? anyOpen.t : null;
    const lastOpen = ev.find((e) => e.event === "open" && e.activity !== "going_to_sleep");
    st.lastOpenWakeDay = lastOpen ? lastOpen.wake_day || wakeDayOf(lastOpen.t) : null; // the oldest rows have no wake_day
    const sleepLog = ev.find((e) => e.event === "open" && e.activity === "going_to_sleep");
    st.lastSleepLogAt = sleepLog ? sleepLog.t : null;
    const rest = ev.find(isRest);
    st.lastBreakAt = rest ? (rest.break_at ? Date.parse(rest.break_at) : rest.t) : null;
    const n = ev.find((e) => e.event === "nudge");
    if (n && !ev.some((e) => e.event === "nudge_outcome" && e.nudge_id === n.nudge_id)) st.nudge = { id: n.nudge_id, reason: n.nudge_reason, at: n.t };
    return st;
  }

  // ---------- logging ----------
  private log(event: string, before: number, after: number, extra: Row = {}) {
    const S = this.S, t = this.env.now(), d = new Date(t);
    S.lastEventAt = t;
    this.env.post("events", {
      user_id: this.userId, ts: iso(t),
      date: localDate(d), hour: d.getHours(), weekday: WEEKDAYS[d.getDay()], // the tester's local time
      event, level_before: Math.round(before), band_before: bandOf(before)[1],
      level_after: Math.round(after), band_after: bandOf(after)[1],
      mins_since_break: this.minsSinceBreak(),
      last_break_at: S.lastBreakAt ? iso(S.lastBreakAt) : null,
      break_taken_yet: S.lastBreakAt != null, wake_day: this.currentWakeDay(), scoring_version: SCORING_VERSION, ...extra,
    });
    if (!this.logged) { this.logged = true; queueMicrotask(() => { this.logged = false; this.env.onState?.(this.S); }); }
    return t; // the row's own timestamp, to the millisecond
  }

  // ---------- sessions ----------
  private applySession(snap: Session, minutes: number) {
    const S = this.S;
    let cost = Math.max(0, minutes - SESSION_GRACE_MIN) * snap.weight * PER_MIN_PER_WEIGHT * snap.mult, level: number;
    let work: { stretch: number; buildup: number } | null = null;
    if (isWorkApp(snap.app)) {
      const w = workBuildup(snap.workStart || 0, minutes);
      work = { stretch: (snap.workStart || 0) + minutes, buildup: w.points };
      cost += w.points;
      level = clamp(snap.levelAtStart - DECAY_PER_MIN * (minutes - w.post) + cost);
    } else level = clamp(snap.weight > 0 ? snap.levelAtStart + cost : snap.levelAtStart - DECAY_PER_MIN * minutes + cost);
    const end = snap.startedAt + minutes * MIN;
    S.level = level; S.updatedAt = end; S.restStartAt = end; // decay and rest start when the session ended
    return { cost, work };
  }
  private logSessionEnd(snap: Session, minutes: number, endedBy: string) {
    const S = this.S, key = sessionKey(snap);
    if (S.lastClosedSessionKey === key) return; // already closed in this tab (or one that broadcast it)
    const { cost, work } = this.applySession(snap, minutes);
    if (work) S.work = { min: work.stretch, endedAt: snap.startedAt + minutes * MIN };
    let refund = 0; // a glance hands back part of the launch points (penalties are kept)
    if ((endedBy === "return" || endedBy === "next_action") && snap.weight > 0 && minutes * 60 < GLANCE_SEC) {
      refund = (1 - GLANCE_KEEP) * snap.launchPoints;
      S.level = clamp(S.level - refund);
    }
    S.lastClosedSessionKey = key;
    this.log("session_end", snap.levelAtStart, S.level, { command: "(session end)", app: snap.app, activity: snap.activity,
      activity_label: this.inv?.activities[snap.activity]?.label ?? null, weight: snap.weight,
      points_added: round1(cost), session_minutes: round1(minutes), ended_by: endedBy, session_key: key,
      glance_refund: refund ? round1(refund) : null,
      work_stretch_min: work ? round1(work.stretch) : null, work_buildup: work ? round1(work.buildup) : null });
  }
  private closeSession(t: number, reason: "return" | "next_action") {
    const snap = this.S.session;
    if (!snap) return;
    this.S.session = null;
    if (this.S.lastClosedSessionKey === sessionKey(snap)) return;
    const gap = (t - snap.startedAt) / MIN, dflt = this.defaultMinFor(snap.app);
    if (gap <= dflt) return this.logSessionEnd(snap, gap, reason);
    if (reason === "return") { this.pendingSession = { snap, gap }; this.applySession(snap, dflt); return; } // ask; the default until answered
    this.logSessionEnd(snap, dflt, "default");
  }
  private closeOrphan() { // a launch from a past visit that was never closed: its end is unknown, so the default length counts
    const snap = this.S.orphan;
    if (!snap) return;
    this.S.orphan = null;
    this.logSessionEnd(snap, this.defaultMinFor(snap.app), "default");
  }
  private resolvePending(minutes: number, endedBy: string) {
    const p = this.pendingSession;
    if (!p) return;
    this.pendingSession = null;
    this.logSessionEnd(p.snap, minutes, endedBy);
  }
  answerSession(choice: "5" | "15" | "30" | "all") {
    if (!this.pendingSession) return;
    const { gap, snap } = this.pendingSession, cap = isWorkApp(snap.app) ? WORK_ANSWER_MAX_MIN : SESSION_MAX_MIN;
    this.resolvePending(choice === "all" ? Math.min(gap, cap) : Math.min(+choice, gap), "answered");
    this.render();
  }
  dismissSession() {
    if (this.pendingSession) this.resolvePending(this.defaultMinFor(this.pendingSession.snap.app), "default");
    this.render();
  }

  // ---------- rest: auto-break and wake ----------
  private sleepSource(sleepStart: number) {
    const s = this.S.lastSleepLogAt;
    return s != null && s <= sleepStart && sleepStart - s <= 60 * MIN ? "logged" : "inferred";
  }
  private restCheck(t: number, lastEventBefore: number | null) {
    const rest = this.idleRest(t), S = this.S;
    if (!rest) return;
    const { gap, before, relief, after } = rest;
    const breakAt = S.restStartAt! + AUTO_BREAK_IDLE_MIN * MIN;
    S.level = after; S.updatedAt = t; S.restStartAt = t; // the rest is used up
    if (gap >= SLEEP_GAP_MIN) {
      const sleepStart = lastEventBefore ?? t - gap * MIN;
      S.wakeDay = S.lastWakeDay = wakeDayOf(t); // a wake at 1 AM still belongs to the previous day
      S.wakeAt = t;
      S.lastBreakAt = t;
      this.log("wake", before, after, { command: "(wake)", break_minutes: round2(gap), relief: round1(relief),
        sleep_start: iso(sleepStart), sleep_minutes: Math.round(gap), sleep_source: this.sleepSource(sleepStart) });
      this.env.toast(`Good morning. ${Math.round(before)}% → ${Math.round(after)}%`);
    } else {
      S.lastBreakAt = breakAt;
      this.log("auto_break", before, after, { command: "(idle gap)", idle_minutes: Math.round(gap), inferred: true,
        break_at: iso(breakAt), break_minutes: round2(gap), relief: round1(relief),
        rest_credited_minutes: round2(rest.credited), rest_capped: rest.capped, floor_applied: null });
      this.env.toast(`Auto-break: ${Math.round(gap)} min idle. ${Math.round(before)}% → ${Math.round(after)}%`);
      if (gap >= PROMPT_AFTER_REST_MIN) this.queuePrompt("prompt_rest");
    }
    this.resetWindows();
  }

  // ---------- breaks ----------
  private endBreak(t: number) {
    const S = this.S, start = S.breakStartedAt, before = S.levelAtBreakStart;
    if (start == null || before == null) return;
    const minutes = (t - start) / MIN, rest = restOutcome(before, minutes), after = rest.after;
    S.breakStartedAt = null; S.levelAtBreakStart = null;
    S.level = after; S.updatedAt = t; S.restStartAt = t; S.lastBreakAt = t;
    this.resetWindows();
    this.log("break_end", before, after, { command: "end break", break_minutes: round2(minutes), relief: round1(rest.relief),
      rest_credited_minutes: round2(rest.credited), rest_capped: rest.capped, floor_applied: null });
    if (minutes >= SLEEP_GAP_MIN) { // slept through an open break (uncapped): the break already brought the level down
      S.wakeDay = S.lastWakeDay = wakeDayOf(t);
      S.wakeAt = t;
      this.log("wake", after, after, { command: "(wake)", break_minutes: round2(minutes), relief: 0,
        sleep_start: iso(start), sleep_minutes: Math.round(minutes), sleep_source: this.sleepSource(start) });
    } else if (minutes >= PROMPT_AFTER_REST_MIN) this.queuePrompt("prompt_rest");
  }
  takeBreak() {
    if (!this.tapOk("break")) return;
    const S = this.S, t0 = this.env.now();
    if (S.breakStartedAt != null) {
      const before = S.levelAtBreakStart!;
      this.endBreak(t0);
      this.resolveNudge("break_end", {}, t0); // ending a break only expires an old nudge
      this.env.toast(`Break ended: ${Math.round(before)}% → ${Math.round(S.level)}%`);
      return this.finishAction(t0);
    }
    const t = this.beginAction("break"), level = this.settle(t);
    this.log("break", level, level, { command: "take break", break_at: iso(t) });
    S.breakStartedAt = t; S.levelAtBreakStart = level; S.work = null;
    this.env.toast(`Break started. Counts up to ${REST_CAP_MIN} min. Full effect at ${BREAK_FULL_MIN} min.`);
    this.finishAction(t);
  }

  // ---------- nudges ----------
  private newNudge(reason: string) {
    const t = this.env.now();
    if (this.S.nudge) this.logNudgeOutcome("superseded", t);
    const n = (this.S.nudge = { id: this.env.newId(), reason, at: t }), l = this.decayed(t);
    this.log("nudge", l, l, { command: "(nudge)", nudge_id: n.id, nudge_reason: reason });
  }
  private logNudgeOutcome(outcome: string, t: number) {
    const n = this.S.nudge!, l = this.decayed(t);
    this.S.nudge = null;
    this.log("nudge_outcome", l, l, { command: "(nudge outcome)", nudge_id: n.id, nudge_reason: n.reason, nudge_outcome: outcome,
      response_min: outcome === "none" ? null : round1((t - n.at) / MIN) });
  }
  private resolveNudge(kind: ActionKind | "break_end" | "visible", d: ActionInfo, t: number) { // logged before the deciding action's own event: nudge -> outcome -> action
    if (!this.S.nudge) return;
    if ((t - this.S.nudge.at) / MIN > NUDGE_WINDOW_MIN) return this.logNudgeOutcome("none", t);
    let outcome: string | null = null;
    if (kind === "break") outcome = "break";
    else if (kind === "roulette_btn") outcome = "roulette";
    else if (kind === "launch") outcome = d.app === "roulette" ? "roulette" : d.weight! < 0 ? "calming" : d.weight! > 0 ? "ignored" : null;
    if (outcome) this.logNudgeOutcome(outcome, t); // check-ins, context and other weight-0 launches keep waiting
  }

  // ---------- the action pipeline: every tap goes through here, in this order ----------
  private tapOk(key: string) { // ignore an identical tap within DOUBLE_TAP_MS
    const t = this.env.now();
    if (this.lastTap && this.lastTap.key === key && t - this.lastTap.at < DOUBLE_TAP_MS) return false;
    this.lastTap = { key, at: t };
    return true;
  }
  private beginAction(kind: ActionKind, d: ActionInfo = {}) {
    const t = this.env.now(), lastEventBefore = this.S.lastEventAt;
    if (!this.acting) { this.acting = true; queueMicrotask(() => { this.acting = false; this.render(); }); } // runs once the whole tap is done
    if (kind !== "context") { // context chips don't close a session or end a break
      if (this.pendingSession) this.resolvePending(this.defaultMinFor(this.pendingSession.snap.app), "default");
      this.closeOrphan();
      this.closeSession(t, "next_action");
      if (kind !== "break") this.endBreak(t);
    }
    this.restCheck(t, lastEventBefore);
    this.resolveNudge(kind, d, t);
    return t;
  }
  private finishAction(t: number) {
    if (!this.S.session) this.S.restStartAt = t;
    this.render();
  }

  // ---------- the roulette ----------
  // delayMs: copy first, then wait before opening the site (the first launch of the day and the roulette modes with a list).
  // The wait starts once the copy has finished and stays inside the browser's window after a tap for opening a tab.
  private openRoulette(text: string | null, why: string, siteOpen = false, delayMs = 0) {
    if (!this.inv) return;
    const { env, inv } = this, list = text || inv.roulette.clipboard;
    this.rouletteText = list; this.showRoulette = true; // keep the button around in case the extra tab is blocked
    const open = () => { if (!siteOpen) env.openUrl(inv.roulette.url); };
    let copy: Promise<void>;
    try { copy = env.copy(list); } catch { copy = Promise.reject(new Error("no clipboard")); }
    if (!delayMs) { // nothing to wait for: open inside the tap
      copy.then(() => env.toast(`${why}: list copied, opening the roulette.`), () => env.toast(`${why}: opening the roulette (couldn't copy the list).`));
      open();
    } else {
      const then = (msg: string) => { env.toast(msg); env.later(open, delayMs); };
      copy.then(() => then(`${why}: list copied. Opening the roulette in a second.`), () => then(`${why}: opening the roulette (couldn't copy the list).`));
    }
    this.render();
  }
  private maybeRoulette(before: number, after: number, doomscrolling = false, firstOfDay = false, siteOpen = false, seen: string[] = []) {
    const frayed = bandOf(before)[1] !== "frayed" && bandOf(after)[1] === "frayed";
    const key = frayed ? "frayed_roulette" : doomscrolling ? "doomscroll_roulette" : firstOfDay ? "morning_roulette" : null;
    if (!key) return false;
    if (seen.includes(key)) return true; // its card was shown before this launch
    const n = this.autoNudge(key)!;
    this.openRoulette(n.list, n.why, siteOpen, n.delayMs);
    this.newNudge(key);
    return true;
  }
  tapRoulette() {
    if (!this.tapOk("roulette_btn")) return;
    this.openRoulette(this.rouletteText, "Roulette");
    this.finishAction(this.beginAction("roulette_btn"));
  }

  // ---------- held launches ----------
  // nudges that fire on their own at a launch (first of the day, frayed, doomscroll streak): the same held card, with a roulette step only
  private autoNudge(key: string) {
    const calming = { rouletteLabel: "Open roulette: calming ideas (copies the list)", list: null, delayMs: 0 }, n = this.doom.streak;
    if (key === "morning_roulette") return { nudge: "First launch of the day. Start with the morning reflections.", rouletteLabel: "Open roulette: morning reflections (copies the list)",
      why: "First launch of the day", list: this.inv?.roulette.morning ?? null, delayMs: this.inv?.roulette.delayMs ?? 0 };
    if (key === "frayed_roulette") return { nudge: "Lots of overstimulation. Try something calming first.", why: "Lots of overstimulation", ...calming };
    if (key === "doomscroll_roulette") return { nudge: `${n} doomscroll launches in a row. Try something calming instead.`, why: `${n} doomscroll launches in a row`, ...calming };
    return null;
  }
  private extraOf(key: string, card?: ExtraCard | null): LaunchExtra | { nudge: string; rouletteLabel: string } | null {
    return this.inv?.launchExtras?.[key] || this.autoNudge(key) || card?.info || null; // card.info: the copy taken when it was held
  }
  // the nudge that must be shown before this launch: the mode's own (obsessive scroll, RailOne), then an automatic roulette one.
  // seen: cards already shown for this launch, so Continue leads on to the next card or to the launch itself.
  private pendingNudge(appKey: string, actId: string, seen: string[]) {
    const x = this.inv!.launchExtras || {}, own = x[appKey] ? appKey : x[actId] ? actId : null;
    const covered = own && x[own].covers; // the mode's own card already offers a roulette: no second card for it
    return [own, this.predictAutoNudge(appKey, actId)].find((k) => k && k !== covered && !seen.includes(k)) || null;
  }
  private setExtraCard(c: ExtraCard | null) {
    this.extraCard = c;
    if (c) this.env.set("extraCard_" + this.userId, JSON.stringify(c)); else this.env.del("extraCard_" + this.userId);
    this.render();
  }
  private holdLaunch(key: string, app: string, act: string, seen: string[]) {
    const x = this.extraOf(key)!, auto = AUTO_NUDGE_KEYS.includes(key);
    this.newNudge(auto ? key : `${key}_card`); // logged, so its outcome (roulette, ignored...) can be measured
    this.setExtraCard({ key, app, act, at: this.env.now(), done: {}, seen, info: auto ? null : { ...(x as LaunchExtra) } });
    this.env.toast(`${x.nudge} Your ${app} launch waits until you continue.`);
    this.render();
  }
  continueHeld() {
    const c = this.extraCard;
    if (!c || !c.act) return;
    const x = this.extraOf(c.key, c), covers = x && "covers" in x ? x.covers : undefined;
    this.setExtraCard(null);
    this.openApp(c.app, c.act, { fromCard: true, seen: [...(c.seen || []), c.key, ...(covers ? [covers] : [])] });
  }
  extraStep(step: "opens" | "roulette") {
    const c = this.extraCard, x = c && this.extraOf(c.key || c.app, c);
    if (!c || !x) return;
    const auto = this.autoNudge(c.key);
    if (auto) { // copy the list and open the roulette, like the level card's roulette button
      if (!this.tapOk("auto_roulette")) return;
      this.openRoulette(auto.list, auto.why, false, auto.delayMs);
      this.finishAction(this.beginAction("roulette_btn"));
    } else {
      const { opens, roulette } = x as LaunchExtra;
      if (step === "opens" && opens) this.openApp(opens, this.inv!.apps[opens].default);
      else this.openApp("roulette", roulette);
    }
    c.done[step] = true; this.setExtraCard(c);
  }
  closeExtraCard() { this.setExtraCard(null); }

  // ---------- launches ----------
  // What a launch at t costs, given the recent launches (opens already holds this one). Pure: openApp applies it, and
  // predictAutoNudge uses it to know before the tap's launch whether a roulette nudge is coming.
  private scoreLaunch(t: number, appKey: string, actId: string, opens: [number, string][]) {
    const acts = this.inv!.activities, act = acts[actId], S = this.S;
    let sw = 0, ck = 0, repeat: number | null = null;
    if (act.weight > 0) {
      // 3+ distinct apps in 5 min, penalised at most once per window
      const distinct = new Set(opens.filter((r) => r[0] >= t - SWITCH_WINDOW_MIN * MIN).map((r) => r[1])).size;
      if (distinct >= SWITCH_APPS && (S.lastSwitchPenaltyAt == null || t - S.lastSwitchPenaltyAt >= SWITCH_WINDOW_MIN * MIN))
        sw = acts.app_switching.weight * POINTS_PER_WEIGHT;
      // the same app 3+ times in 10 min is a checking loop, penalised at most once per window per app
      repeat = opens.filter((r) => r[1] === appKey).length;
      const lastCheck = S.lastCheckPenaltyAt[appKey];
      if (repeat >= CHECK_REPEATS && (lastCheck == null || t - lastCheck >= CHECK_WINDOW_MIN * MIN))
        ck = (acts.checking_loop ? acts.checking_loop.weight : 6) * POINTS_PER_WEIGHT;
    }
    const mult = this.multAt(t, actId, act.weight);
    return { sw, ck, repeat, mult, points: (act.weight * POINTS_PER_WEIGHT + sw + ck) * mult };
  }
  // the wake day of the last launch; kept on the device too, since the server's newest rows may not reach back that far
  private lastOpenDay() { return [this.S.lastOpenWakeDay, this.env.get("lastOpenWD_" + this.userId)].filter(Boolean).sort().pop() ?? null; }
  // Which roulette nudge a launch right now would trigger on its own (same rules and priority as maybeRoulette), or null.
  private predictAutoNudge(appKey: string, actId: string) {
    const act = this.inv!.activities[actId];
    if (appKey === "roulette" || !act) return null; // the roulette itself is never held
    const t = this.env.now(), before = this.decayed(t);
    const opens = this.S.opens.filter((r) => r[0] >= t - CHECK_WINDOW_MIN * MIN);
    if (act.weight > 0) opens.push([t, appKey]);
    const after = clamp(before + this.scoreLaunch(t, appKey, actId, opens).points);
    const streak = this.doom.activities.includes(actId) ? (this.S.doomStreak || 0) + 1 : 0;
    if (bandOf(before)[1] !== "frayed" && bandOf(after)[1] === "frayed") return "frayed_roulette";
    if (streak > 0 && streak % this.doom.streak === 0) return "doomscroll_roulette";
    return actId !== "going_to_sleep" && this.lastOpenDay() !== this.currentWakeDay() ? "morning_roulette" : null;
  }
  openApp(appKey: string, actId: string, opts: { fromCard?: boolean; seen?: string[] } = {}) {
    if (!this.inv) return;
    const { inv, env, S } = this, seen = opts.seen || [];
    if (!this.tapOk(`${opts.fromCard ? "continue" : "launch"}:${appKey}|${actId}`)) return;
    // a launch with a nudge is held: its card comes first and the app opens from the card's Continue tap
    const held = this.pendingNudge(appKey, actId, seen);
    if (held) return this.holdLaunch(held, appKey, actId, seen);
    const act = inv.activities[actId], url = inv.urlOverrides[`${appKey}|${actId}`] || inv.apps[appKey].url;
    // roulette modes that copy their own list, wait, then open the site (morning reflections, physical care)
    const copyList = inv.roulette.copyLists?.[actId];
    if (!copyList) env.openUrl(url, appKey, actId); // inside the tap; an empty url is a log-only launch
    const t = this.beginAction("launch", { app: appKey, weight: act.weight });
    const before = this.settle(t);
    S.opens = S.opens.filter((r) => r[0] >= t - CHECK_WINDOW_MIN * MIN);
    if (act.weight > 0) S.opens.push([t, appKey]); // calming launches count as neither switching nor checking
    const { sw, ck, repeat, mult, points } = this.scoreLaunch(t, appKey, actId, S.opens);
    if (sw) S.lastSwitchPenaltyAt = t;
    if (ck) S.lastCheckPenaltyAt[appKey] = t;
    S.level = clamp(before + points);
    S.doomStreak = this.doom.activities.includes(actId) ? (S.doomStreak || 0) + 1 : 0; // any other launch restarts the count
    // first launch of the wake day (4 AM to 4 AM, or from the last wake), not of the calendar date
    const wd = this.currentWakeDay(); // after beginAction(), so a wake due now has been logged
    const firstOfDay = actId !== "going_to_sleep" && this.lastOpenDay() !== wd; // a bedtime log doesn't use up the day's first launch
    if (actId !== "going_to_sleep") { S.lastOpenWakeDay = wd; env.set("lastOpenWD_" + this.userId, wd); }
    else S.lastSleepLogAt = t;
    // prompted check-ins, the first time a burst gets high and at random during active use
    if (!S.highPrompted && before < PROMPT_HIGH_LEVEL && S.level >= PROMPT_HIGH_LEVEL) { S.highPrompted = true; this.queuePrompt("prompt_high"); }
    const activeMin = S.lastLaunchAt == null ? 0 : Math.min(30, (t - S.lastLaunchAt) / MIN);
    if (env.random() < activeMin / PROMPT_RANDOM_EVERY_MIN) this.queuePrompt("prompt_random");
    S.lastLaunchAt = t;
    const doomscrolling = S.doomStreak > 0 && S.doomStreak % this.doom.streak === 0;
    const loggedAt = this.log("open", before, S.level, { command: `${appKey} ${actId}`, app: appKey, activity: actId, activity_label: act.label,
      weight: act.weight, points_added: round1(points), switch_penalty: round1(sw), check_penalty: round1(ck * mult),
      repeat_count: repeat, url });
    env.toast(`${appKey}: ${points > 0 ? "+" : ""}${Math.round(points)}%${sw ? " (app-switching penalty)" : ""}${ck ? " (checking loop)" : ""}${mult > 1 ? ` (late night x${mult}: prioritise sleep)` : ""}`);
    if (actId !== "going_to_sleep") { // the time spent is costed when you come back or act again; weight 0 and no-link launches count too
      // startedAt is the logged row's own ts, so a page that rebuilds this session from the server derives the same session_key
      S.session = { app: appKey, activity: actId, weight: act.weight, mult, startedAt: loggedAt, levelAtStart: S.level,
        launchPoints: act.weight * POINTS_PER_WEIGHT * mult, device: this.deviceId }; // launchPoints: what a glance hands half of back
      // Back to work continues the work stretch unless you were away 5+ min (or took a break, which cleared S.work)
      if (isWorkApp(appKey)) S.session.workStart = S.work && t - S.work.endedAt < WORK_RESET_GAP_MIN * MIN ? S.work.min : 0;
      env.set("sessionStart_" + this.userId, String(loggedAt));
    }
    this.finishAction(t);
    let nudged: boolean;
    if (copyList) {
      this.openRoulette(copyList, COPY_MODE_NAMES[actId] || "Roulette", false, inv.roulette.delayMs);
      if (firstOfDay && actId === "roulette_morning") this.newNudge("morning_roulette");
      nudged = true;
    } else nudged = this.maybeRoulette(before, S.level, doomscrolling, firstOfDay, appKey === "roulette", seen);
    if (!nudged && before <= 50 && S.level > 50) this.newNudge("loaded_band");
  }

  // ---------- check-ins ----------
  submitFeel(card: FeelCard, v: number) { // big jumps need a yes
    const cur = this.decayed();
    if (Math.abs(v - cur) >= FEEL_CONFIRM_DELTA) { this.pendingFeel = { v, card, cur }; return this.render(); }
    this.setFeel(v, false, this.feelSource(card));
  }
  confirmFeel() { if (this.pendingFeel) this.setFeel(this.pendingFeel.v, true, this.feelSource(this.pendingFeel.card)); }
  cancelFeel() { this.pendingFeel = null; this.render(); }
  private feelSource(card: FeelCard) { return card === "self" ? "self" : this.promptShown || "prompt_random"; }
  private setFeel(v: number, confirmed: boolean, source: string) {
    if (!this.tapOk("feel")) return;
    this.pendingFeel = null;
    const t = this.beginAction("feel"), before = this.settle(t);
    this.S.level = v;
    this.log("feel", before, v, { command: "feel", felt: v, computed_level: Math.round(before), feel_confirmed: confirmed, feel_source: source });
    if (source !== "self") { this.promptShown = null; this.savePrompt(); }
    this.lastFeel = { felt: v, computed: Math.round(before) };
    this.askAccuracy = true;
    this.finishAction(t);
    this.maybeRoulette(before, v);
  }
  sendAccuracy(ok: boolean) {
    if (!this.lastFeel) return;
    this.env.post("feedback", { user_id: this.userId, kind: "accuracy", accurate: ok, felt: this.lastFeel.felt, computed_level: this.lastFeel.computed });
    this.askAccuracy = false; this.env.toast("Thanks!");
    this.render();
  }
  sendText(text: string) {
    const m = text.trim();
    if (!m) return false;
    this.env.post("feedback", { user_id: this.userId, kind: "text", message: m });
    this.env.toast("Feedback sent. Thank you!");
    return true;
  }
  // prompts are limited per wake day and spaced out; skipping changes nothing but still counts
  private promptCount(day: string): number {
    try { const c = JSON.parse(this.env.get("promptCount_" + this.userId) || "{}"); return c.day === day ? c.n : 0; } catch { return 0; }
  }
  private promptAllowed(t: number) {
    return this.promptCount(this.currentWakeDay()) < PROMPT_MAX_PER_DAY && t - (+(this.env.get("promptLastAt_" + this.userId) || 0) || 0) >= PROMPT_MIN_GAP_MIN * MIN;
  }
  private queuePrompt(source: string) { if (!this.promptQueued && !this.promptShown && this.promptAllowed(this.env.now())) this.promptQueued = source; }
  private maybeShowPrompt(t: number) { // held while a morning card or an unresolved nudge is on screen
    if (this.acting || !this.promptQueued || this.promptShown || this.morningDue(t)) return;
    if (this.S.nudge && (t - this.S.nudge.at) / MIN <= NUDGE_WINDOW_MIN) return;
    const source = this.promptQueued, day = this.currentWakeDay();
    this.promptQueued = null;
    if (!this.promptAllowed(t)) return;
    this.env.set("promptCount_" + this.userId, JSON.stringify({ day, n: this.promptCount(day) + 1 }));
    this.env.set("promptLastAt_" + this.userId, String(t));
    this.promptShown = source; this.promptSeq++; this.savePrompt();
  }
  private savePrompt() {
    if (this.promptShown) this.env.set("promptShown_" + this.userId, JSON.stringify({ source: this.promptShown, at: this.env.now() }));
    else this.env.del("promptShown_" + this.userId);
  }
  skipPrompt() { this.promptShown = null; this.savePrompt(); if (this.pendingFeel?.card === "prompt") this.pendingFeel = null; this.render(); }

  // ---------- context and the morning card ----------
  private logContext(tag: string, value: string, t: number) { // context never changes the level; it's for analysis
    const l = this.decayed(t);
    this.log("context", l, l, { command: "context", tag, tag_value: value });
  }
  tapContext(tag: string, value = "yes") {
    if (!this.tapOk(`context:${tag}:${value}`)) return;
    const t = this.beginAction("context");
    this.logContext(tag, value, t);
    this.env.toast("Noted");
    this.finishAction(t);
  }
  answerMorning(tag: "sleep_quality" | "day_load", value: string) {
    if (!this.tapOk(`context:${tag}:${value}`)) return;
    const t = this.beginAction("morning"); // counts as an action, so it logs the wake if one is due
    this.logContext(tag, value, t);
    this.morningAns[tag] = value;
    if (tag === "sleep_quality") this.S.sleepQuality = { day: this.currentWakeDay(), value };
    if (this.morningAns.sleep_quality && this.morningAns.day_load) this.env.set("morningDone_" + this.userId, this.currentWakeDay());
    this.finishAction(t);
  }
  skipMorning() { this.env.set("morningDone_" + this.userId, this.currentWakeDay()); this.render(); }
  private morningDue(t: number) {
    const S = this.S, doneDay = this.env.get("morningDone_" + this.userId);
    // a launch that never closed (a meal logged before bed, no link to come back from) must not hide the morning card
    const restStart = S.session ? S.session.startedAt : S.restStartAt;
    const resting = restStart != null && !this.pendingSession && S.breakStartedAt == null && (!S.session || (t - S.session.startedAt) / MIN >= SLEEP_GAP_MIN);
    const byGap = resting && (t - restStart) / MIN >= SLEEP_GAP_MIN && doneDay !== wakeDayOf(t);
    const byWake = S.lastWakeDay != null && S.lastWakeDay === S.wakeDay && doneDay !== S.wakeDay;
    return byGap || byWake;
  }

  // ---------- leaving and coming back ----------
  leave() { this.leftAt = this.env.now(); }
  /** Coming back to the launcher closes the session started on this device. */
  comeBack() {
    const t = this.env.now(), s = this.S.session;
    if (s && s.device === this.deviceId && this.leftAt != null && this.leftAt >= s.startedAt) this.closeSession(t, "return");
    this.resolveNudge("visible", {}, t); // an expired nudge is logged as "none"
    this.render();
  }

  // ---------- what the screen shows ----------
  view() {
    const { S, extraCard: c } = this, t = this.env.now(), l = this.decayed(t), [, band, comment] = bandOf(l);
    const onBreak = S.breakStartedAt != null, breakMin = onBreak ? Math.floor((t - S.breakStartedAt!) / MIN) : 0;
    const x = c && this.extraOf(c.key || c.app, c);
    let extra = null;
    if (c && x) {
      const opens = (x as LaunchExtra).opens, d = c.done, held = !!c.act; // a card with no companion app has just the roulette step
      extra = { text: x.nudge, hold: held ? `${c.app} is not launched yet.` : null, done: held ? "Cancel" : "Done",
        go: held ? { label: `Continue to ${c.app}`, primary: !!((!opens || d.opens) && d.roulette) } : null,
        open: opens ? { label: `${d.opens ? "✓" : "1 ·"} Open ${opens}`, primary: !d.opens } : null, // the next step to take is the filled button
        roulette: { label: `${d.roulette ? "✓" : opens ? "2 ·" : ""} ${x.rouletteLabel || "Open roulette (copies the list)"}`.trim(), primary: (!opens || !!d.opens) && !d.roulette } };
    }
    return {
      level: l, pct: Math.round(l), band, comment, onBreak,
      since: onBreak ? `On a break · ${breakMin} min`
        : S.session && (t - S.session.startedAt) / MIN <= SESSION_MAX_MIN ? `In ${S.session.app} · ${Math.floor((t - S.session.startedAt) / MIN)} min`
        : S.lastBreakAt ? `${this.minsSinceBreak()} min since last break` : `No break yet (${this.minsSinceBreak()} min since you started)`,
      breakLabel: onBreak ? `End break · ${breakMin} min · Counts up to ${REST_CAP_MIN} min. Full effect at ${BREAK_FULL_MIN} min.` : "Take a break",
      roulette: band === "frayed" || this.showRoulette,
      sessionQuestion: this.pendingSession ? `How long were you on ${this.pendingSession.snap.app}?` : null,
      morning: this.morningDue(t), morningAns: this.morningAns,
      prompt: !!this.promptShown, extra,
      accuracyQuestion: this.askAccuracy && this.lastFeel ? `The app estimated ${this.lastFeel.computed}% and you said ${this.lastFeel.felt}%. Was the estimate:` : null,
    };
  }
}
