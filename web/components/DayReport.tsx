"use client";
import { useCallback, useEffect, useRef, useState } from "react";
import type { Inventory } from "@/lib/engine";
import { ANALYSIS_VERSION, createReport, DAY, dayKeyOf, fmtDay, fmtMin, fmtT } from "@/lib/report";
import type { Analysis, Report } from "@/lib/report";
import { drawReport, renderTimeline } from "@/lib/report-view";
import { api, queued, SignedOut, store, Sync } from "@/lib/sync";
import type { Saved } from "@/lib/sync";
import { USER_IDS } from "@/lib/testers";

const savedNote = (at: number, launches: number) => `Analysis saved ${new Date(at).toLocaleString("en-US", { month: "short", day: "numeric", year: "numeric", hour: "numeric", minute: "2-digit", hour12: true })} (computed from ${launches} launches). "Redo analysis" re-computes it from the latest data and saves over it.`;
function headline(a: Analysis) {
  const s = a.summary;
  return `${fmtDay(a.day)} · 4 AM to 4 AM · first use ${fmtT(s.firstUse)}, last ${fmtT(s.lastUse)}${s.inProgress ? " · day still in progress" : ""}${s.wake ? ` · woke ${fmtT(s.wake.t)} after ${fmtMin(s.wake.sleepMinutes)}` : ""}`;
}

export default function DayReport() {
  const [user, setUser] = useState(""), [status, setStatus] = useState<{ text: string; err?: boolean }>({ text: "Loading your data…" });
  const [rep, setRep] = useState<Report | null>(null), [savedDays, setSavedDays] = useState<Set<string>>(new Set());
  const [day, setDay] = useState(""), [cmp, setCmp] = useState("none"), [full, setFull] = useState(false);
  const [shown, setShown] = useState<{ a: Analysis; at: number } | null>(null), [busy, setBusy] = useState(true);
  const inv = useRef<Inventory | null>(null), sync = useRef<Sync | null>(null);

  const fail = useCallback((e: unknown, prefix = "") => {
    const text = e instanceof SignedOut ? "Sign in on the launcher first, then come back here." : prefix + (e as Error).message;
    setStatus({ text, err: true });
  }, []);
  const load = useCallback(async (u: string) => {
    const s = (sync.current ??= new Sync(u, (m) => setStatus({ text: m, err: true }), () => {}));
    await s.flush(); // anything tapped a moment ago belongs in the report
    return createReport(u, inv.current, await s.events(Date.now() - 60 * DAY));
  }, []);

  useEffect(() => { // first load
    const q = new URLSearchParams(location.search), u = q.get("u") || store.get("uid") || "";
    if (!USER_IDS.includes(u)) return setStatus({ text: "Sign in on the launcher first, then come back here.", err: true });
    setUser(u);
    (async () => {
      try {
        const who = await api<{ days: { wake_day: string }[] }>("analysis", { user: u });
        inv.current = await fetch("/inventory.json", { cache: "no-cache" }).then((r) => r.json());
        const r = await load(u), days = [...r.days.keys()].sort(), want = q.get("day");
        setSavedDays(new Set(who.days.map((d) => d.wake_day)));
        if (!days.length) return setStatus({ text: "No data in the last 60 days." });
        setRep(r); setDay(want && r.days.has(want) ? want : days[days.length - 1]);
      } catch (e) { fail(e, "Couldn't load your data: "); }
    })();
  }, [load, fail]);

  useEffect(() => { // a day was picked: show its saved analysis, if there is one
    if (!day || !rep) return;
    let live = true;
    setBusy(true); setStatus({ text: "Loading…" });
    api<{ saved: Saved | null }>(`analysis?day=${day}`, { user }).then(({ saved }) => {
      if (!live) return;
      setShown(saved ? { a: saved.analysis, at: Date.parse(saved.created_at) } : null);
      setStatus({ text: !saved ? `Not analysed yet. ${rep.days.get(day)?.length ?? 0} events this day. Run the analysis to see and save it.`
        : saved.analysis_version !== ANALYSIS_VERSION ? "Saved with an older version of the report: redo it to update." : "" });
    }).catch((e) => { if (live) fail(e, "Couldn't load: "); }).finally(() => { if (live) setBusy(false); });
    return () => { live = false; };
    // rep changes when the analysis is re-run, which shows its own result
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [day, user, fail]);

  const prior = rep && day ? rep.priorDays(day) : [], last = prior[prior.length - 1];
  const others = rep ? [...rep.days.keys()].sort().reverse().filter((k) => k !== day) : [];
  const cmpNow = cmp === "none" || ((cmp === "mean" || cmp === "median") ? prior.length > 0 : others.includes(cmp)) ? cmp : "none"; // the day stands alone unless you pick a comparison

  useEffect(() => {
    if (!shown || !rep) return;
    drawReport(rep, shown.a, rep.compareTarget(cmpNow, shown.a.day));
  }, [shown, rep, cmpNow]);
  useEffect(() => {
    if (!shown || !rep) return;
    const draw = () => renderTimeline(rep, shown.a, rep.compareTarget(cmpNow, shown.a.day));
    draw();
    addEventListener("resize", draw);
    return () => removeEventListener("resize", draw);
  }, [full, shown, rep, cmpNow]);

  async function run() {
    setBusy(true); setStatus({ text: "Analysing…" });
    try {
      const r = await load(user), a = r.analyze(r.days.get(day) || [], day);
      await sync.current!.saveAnalysis(day, a);
      setRep(r); setShown({ a, at: Date.now() }); setSavedDays((s) => new Set(s).add(day));
      setStatus({ text: queued(user).some((x) => x.table === "daily_analysis") ? "Analysed. It will be saved when you're back online." : "Analysed and saved." });
    } catch (e) { fail(e); }
    setBusy(false);
  }

  const today = dayKeyOf(Date.now());
  return <>
    <main>
      <div className="spread"><div><a href="/">&larr; Launcher</a></div><div className="muted" id="who">{user}</div></div>
      <h1>Overstimulation day report</h1>
      <div className="sub" id="dayline">{shown ? headline(shown.a) : "Pick a day."}</div>

      <div className="card row" style={{ marginTop: 10 }}>
        <label className="muted" htmlFor="day">Day</label>
        <select id="day" value={day} onChange={(e) => setDay(e.target.value)}>
          {rep && [...rep.days.keys()].sort().reverse().map((k) => <option key={k} value={k}>{`${fmtDay(k)}${k === today ? " (today)" : ""}${savedDays.has(k) ? " ✓ saved" : ""}`}</option>)}
        </select>
        <span style={{ flex: 1 }} />
        <button className="primary" id="runBtn" disabled={busy || !rep} onClick={run}>{shown ? "Redo analysis" : "Run analysis"}</button>
      </div>
      {/* secondary: the report stands on its own; comparing is opt-in */}
      <div className="row muted" style={{ margin: "-2px 2px 4px" }}>
        <label htmlFor="cmp">Compare (optional)</label>
        <select id="cmp" style={{ fontSize: 13, padding: "4px 8px" }} value={cmpNow} onChange={(e) => setCmp(e.target.value)}>
          <option value="none">Nothing</option>
          {last && <><option value={last}>{`Previous day (${fmtDay(last)})`}</option>
            <option value="mean">{`Average of the ${prior.length} days before`}</option><option value="median">{`Median of the ${prior.length} days before`}</option></>}
          {others.filter((k) => k !== last).map((k) => <option key={k} value={k}>{fmtDay(k)}</option>)}
        </select>
      </div>
      <div id="status" className={status.err ? "err" : "muted"}>{status.text}</div>

      {/* report-view.ts fills the boxes with ids */}
      <div id="report" hidden={!shown} className={busy ? "stale" : ""}>
        <div className="tiles" id="tiles" />
        <h2>Timeline</h2>
        <div className="card">
          <div className="spread"><div className="row" id="tlLegend" />
            <label className="muted"><input type="checkbox" id="fullDay" checked={full} onChange={(e) => setFull(e.target.checked)} /> Full 24 h</label></div>
          <div className="scroll" id="tlWrap" />
          <details><summary>Show every launch as a table</summary><div className="scroll" id="launchTable" /></details>
        </div>
        <div className="two">
          <div><h2>Time in each band</h2><div className="card" id="bandBars" /></div>
          <div><h2>Dimensions</h2><div className="card"><div id="dims" /><div className="muted" style={{ margin: "10px 0 4px" }}>Last 7 days</div><div id="dims7" /></div></div>
        </div>
        <h2>Points by hour</h2>
        <div className="card"><div className="row" id="hourLegend" style={{ marginBottom: 4 }} /><div className="scroll" id="hourChart" />
          <details><summary>Show as a table</summary><div className="scroll" id="hourTable" /></details></div>
        <div className="two">
          <div><h2>By app</h2><div className="card" id="apps" /></div>
          <div><h2>Check-ins: felt vs tracker</h2><div className="card" id="feels" /></div>
        </div>
        <h2>Key moments</h2>
        <div className="card"><ul className="moments" id="moments" /></div>
        <div className="two">
          <div><h2>Takeaways</h2><div className="card"><ul id="takeaways" className="plain" /></div></div>
          <div><h2>Nudges</h2><div className="card" id="nudges" /></div>
        </div>
        <div id="compareSection" hidden><h2>Compared</h2><div className="card scroll" id="compareTable" /></div>
        <h2>Logging problems</h2>
        <div className="card"><ul id="problems" className="plain" /></div>
        <div className="muted" id="savedNote" style={{ marginTop: 12 }}>{shown ? savedNote(shown.at, shown.a.launches.length) : ""}</div>
      </div>
    </main>
    <div className="tip" id="tip" hidden />
  </>;
}
