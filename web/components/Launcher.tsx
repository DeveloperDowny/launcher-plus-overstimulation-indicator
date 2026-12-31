"use client";
import { useEffect, useMemo, useReducer, useRef, useState } from "react";
import Login from "./Login";
import { Engine, modesOf, searchApps } from "@/lib/engine";
import type { FeelCard, Inventory, State } from "@/lib/engine";
import { api, newId, SignedOut, store, Sync } from "@/lib/sync";
import { USER_IDS } from "@/lib/testers";

const clock = () => Date.now() + (+(store.get("debugSkewMs") || 0) || 0); // testing: time travel through localStorage.debugSkewMs

async function loadInventory(warn: (m: string) => void): Promise<Inventory> {
  for (let i = 0; i < 2; i++) {
    try {
      const r = await fetch("/inventory.json", { cache: "no-cache" });
      if (!r.ok) throw new Error("HTTP " + r.status);
      const text = await r.text(), inv = JSON.parse(text) as Inventory;
      store.set("inv", text);
      return inv;
    } catch { /* try once more, then fall back to the last good copy */ }
  }
  const cached = store.get("inv");
  if (!cached) throw new Error("Couldn't load the app list. Reload the page to try again.");
  warn("Couldn't refresh the app list; using a saved copy.");
  return JSON.parse(cached) as Inventory;
}

export default function Launcher() {
  const [user, setUser] = useState<string | null>(null), [ready, setReady] = useState(false), [note, setNote] = useState("");
  useEffect(() => { // signed in before: go straight in; the server says if the session is gone
    const saved = store.get("uid");
    if (saved && USER_IDS.includes(saved)) setUser(saved);
    setReady(true);
  }, []);
  if (!ready) return null;
  if (!user) return <Login initialId={store.get("uid") || ""} note={note} onDone={(id) => { store.set("uid", id); setNote(""); setUser(id); }} />;
  return <Main key={user} user={user} onSignedOut={() => { setNote("Enter your PIN to continue. Anything you tapped is kept and will be sent."); setUser(null); }}
    onSwitch={async () => { try { await api("auth/logout", { body: {} }); } catch { /* offline: the cookie stays until the next sign-in */ } store.del("uid"); setUser(null); }} />;
}

function Main({ user, onSignedOut, onSwitch }: { user: string; onSignedOut: () => void; onSwitch: () => void }) {
  const [, redraw] = useReducer((n: number) => n + 1, 0);
  const [diag, setDiag] = useState(""), [toast, setToast] = useState(""), [loaded, setLoaded] = useState(false);
  const signedOut = useRef(onSignedOut); signedOut.current = onSignedOut;

  const { engine, sync, channel } = useMemo(() => {
    let timer = 0;
    const sync = new Sync(user, setDiag, () => signedOut.current());
    const channel = "BroadcastChannel" in window ? new BroadcastChannel("osl-" + user) : null; // other tabs on this device
    const engine = new Engine({
      now: clock, random: Math.random, newId, get: store.get, set: store.set, del: store.del,
      post: (table, row) => sync.post(table, table === "feedback" ? { ...row, ts: new Date(clock()).toISOString() } : row),
      openUrl: (url) => { if (url) window.open(url, "_blank", "noopener"); },
      copy: (text) => navigator.clipboard.writeText(text),
      later: (fn, ms) => { setTimeout(fn, ms); },
      toast: (m) => { setToast(m); clearTimeout(timer); timer = window.setTimeout(() => setToast(""), 3500); },
      onState: (S) => channel?.postMessage({ S }),
    }, user);
    return { engine, sync, channel };
  }, [user]);

  useEffect(() => {
    let live = true, refreshing = false;
    const off = engine.subscribe(redraw);
    if (channel) channel.onmessage = (e: MessageEvent<{ S?: State }>) => { if (e.data?.S) engine.mirror(e.data.S); };
    const fetchState = () => sync.fetchState(engine, clock());
    const refresh = async () => { // another device may have logged something newer
      if (refreshing) return;
      refreshing = true;
      try { await sync.flush(); const { state, offline } = await fetchState(); if (live && !offline) engine.adopt(state); }
      catch (e) { if (e instanceof SignedOut && live) signedOut.current(); }
      refreshing = false;
    };
    (async () => {
      const inv = loadInventory(setDiag).then((i) => { if (live) engine.setInventory(i); }).catch((e: Error) => setDiag(e.message));
      try {
        await sync.flush();
        const first = fetchState().catch((e) => e as Error);
        await inv;
        const got = await first;
        if (!live) return;
        if (got instanceof Error) { if (got instanceof SignedOut) signedOut.current(); else setDiag(got.message); return; }
        if (got.offline) setDiag("You're offline. Your level comes from this browser's last copy; what you tap is sent when you're back online.");
        engine.start(got.state);
        setLoaded(true);
      } catch (e) { setDiag("Couldn't start: " + (e as Error).message); }
    })();
    const onVisibility = () => { if (document.hidden) engine.leave(); else { engine.comeBack(); void refresh(); } };
    const onOnline = () => { setDiag(""); void refresh(); };
    const tick = setInterval(() => engine.render(), 30000);
    document.addEventListener("visibilitychange", onVisibility);
    window.addEventListener("online", onOnline);
    return () => { live = false; off(); clearInterval(tick); document.removeEventListener("visibilitychange", onVisibility); window.removeEventListener("online", onOnline); if (channel) channel.onmessage = null; };
  }, [engine, sync, channel]);

  if (!loaded) return <><Diag text={diag} /><p className="muted" style={{ textAlign: "center", marginTop: "20vh" }}>Loading {user}…</p></>;
  const v = engine.view(), color = `var(--${v.band})`;
  const cls = (primary: boolean) => (primary ? "" : "ghost");
  return (
    <section id="appview">
      <Diag text={diag} />
      <div className="flex" style={{ minHeight: 34 }}>
        <strong id="who">{user}</strong>
        <span><a href="/report" className="nav">Day report</a><a href="/help" className="nav">Help</a><button className="ghost" id="logout" onClick={onSwitch}>Switch ID</button></span>
      </div>

      {v.sessionQuestion && <div className="card" id="sessQ" style={{ marginTop: 12 }}>
        <button className="ghost x" id="sessDismiss" aria-label="Dismiss" onClick={() => engine.dismissSession()}>&times;</button>
        <strong id="sessQText">{v.sessionQuestion}</strong>
        <div className="chips">{([["5", "~5 min"], ["15", "~15 min"], ["30", "~30 min"], ["all", "The whole time"]] as const).map(([k, l]) =>
          <button key={k} className="ghost" data-sess={k} onClick={() => engine.answerSession(k)}>{l}</button>)}</div>
      </div>}

      {v.morning && <div className="card" id="morning" style={{ marginTop: 12 }}>
        {([["sleep_quality", "Good morning. How did you sleep?", ["poor", "ok", "good"]], ["day_load", "How heavy does today look?", ["light", "normal", "heavy"]]] as const).map(([tag, q, opts], i) =>
          <div key={tag} style={i ? { marginTop: 10 } : undefined}><strong>{q}</strong>
            <div className="chips">{opts.map((o) => <button key={o} className={cls(v.morningAns[tag] === o)} data-morning={`${tag}:${o}`} onClick={() => engine.answerMorning(tag, o)}>
              {o === "ok" ? "OK" : o[0].toUpperCase() + o.slice(1)}</button>)}</div></div>)}
        <div className="chips"><button className="ghost" id="morningSkip" onClick={() => engine.skipMorning()}>Skip</button></div>
      </div>}

      {v.extra && <div className="card" id="extraCard" style={{ marginTop: 12 }}>
        <strong id="extraText">{v.extra.text}</strong>
        {v.extra.hold && <div className="muted" id="extraHold">{v.extra.hold}</div>}
        <div className="chips">
          {v.extra.open && <button id="extraOpen" className={cls(v.extra.open.primary)} onClick={() => engine.extraStep("opens")}>{v.extra.open.label}</button>}
          <button id="extraRoulette" className={cls(v.extra.roulette.primary)} onClick={() => engine.extraStep("roulette")}>{v.extra.roulette.label}</button>
          {v.extra.go && <button id="extraGo" className={cls(v.extra.go.primary)} onClick={() => engine.continueHeld()}>{v.extra.go.label}</button>}
          <button className="ghost" id="extraDone" onClick={() => engine.closeExtraCard()}>{v.extra.done}</button>
        </div>
      </div>}

      {v.prompt && <div className="card" id="prompt" style={{ marginTop: 12 }}>
        <strong>How do you feel right now?</strong>
        <Feel key={engine.promptSeq} engine={engine} card="prompt" />
      </div>}

      <h2>Your level</h2>
      <div className="card">
        <div className="big"><span id="pct">{v.pct}</span>% <span id="band" style={{ color }}>{v.band.toUpperCase()}</span></div>
        <div className="bar"><div id="fill" style={{ width: v.level + "%", background: color }} /></div>
        <div id="comment">{v.comment}</div>
        <div className="muted" id="since">{v.since}</div>
        {v.roulette && <button className="row" id="rouletteBtn" style={{ marginTop: 10, background: "var(--frayed)" }} onClick={() => engine.tapRoulette()}>Spin the calming roulette (copies the list)</button>}
      </div>

      <h2>How do you feel right now?</h2>
      <div className="card">
        <Feel engine={engine} card="self" />
        {v.accuracyQuestion && <div id="accBox" style={{ marginTop: 10 }}>
          <div className="muted" id="accQ">{v.accuracyQuestion}</div>
          <div className="chips"><button className="ghost" data-acc="1" onClick={() => engine.sendAccuracy(true)}>Close enough</button>
            <button className="ghost" data-acc="0" onClick={() => engine.sendAccuracy(false)}>Way off</button></div>
        </div>}
      </div>

      <button className="row" id="breakBtn" style={{ background: "var(--calm)" }} onClick={() => engine.takeBreak()}>{v.breakLabel}</button>

      <div className="card">
        <div className="muted">Right now I…</div>
        <div className="chips">{[["meal", "Ate a meal"], ["caffeine", "Had caffeine"], ["with_people", "Am with people"], ["alone", "Am alone"], ["stress", "Am stressed"], ["exercise", "Exercised"], ["outside", "Am outside"]].map(([k, l]) =>
          <button key={k} className="ghost" data-ctx={k} onClick={() => engine.tapContext(k)}>{l}</button>)}</div>
      </div>

      <h2>Launch</h2>
      <Search engine={engine} inv={engine.inventory} />

      <h2>Feedback</h2>
      <Feedback engine={engine} />
      {toast && <div id="toast" role="status">{toast}</div>}
    </section>
  );
}

const Diag = ({ text }: { text: string }) => (text ? <div id="diag" role="alert">{text}</div> : null);

/** The check-in slider: the button works only after the slider moved, and a big jump needs a yes. */
function Feel({ engine, card }: { engine: Engine; card: FeelCard }) {
  const self = card === "self", [v, setV] = useState(50), [touched, setTouched] = useState(false);
  const p = engine.pendingFeel?.card === card ? engine.pendingFeel : null, last = engine.lastFeel;
  useEffect(() => { if (last) setTouched(false); }, [last]); // set: move the slider again for the next one
  const id = (a: string, b: string) => (self ? a : b);
  return <>
    <div className="flex" style={{ marginTop: self ? 0 : 6 }}><span className="muted">0%</span><strong><span id={id("feelVal", "promptVal")}>{v}</span>% overstimulated</strong><span className="muted">100%</span></div>
    <input type="range" id={id("feel", "promptFeel")} aria-label="How overstimulated you feel, 0 to 100" min={0} max={100} value={v}
      onChange={(e) => { setV(+e.target.value); setTouched(true); if (engine.pendingFeel) engine.cancelFeel(); }} />
    {self ? <button className="row" id="feelBtn" style={{ marginTop: 6 }} disabled={!touched} onClick={() => engine.submitFeel(card, v)}>Set my level</button>
      : <div className="chips"><button id="promptBtn" disabled={!touched} onClick={() => engine.submitFeel(card, v)}>Save</button><button className="ghost" id="promptSkip" onClick={() => engine.skipPrompt()}>Skip</button></div>}
    {!touched && <div className="muted" id={id("feelHint", "promptHint")} style={{ marginTop: self ? 4 : 6 }}>Move the slider first</div>}
    {p && <div id={id("feelConfirm", "promptConfirm")} style={{ marginTop: 10 }}>
      <div>The app thinks you're at <strong>{Math.round(p.cur)}%</strong>. Set it to <strong>{p.v}%</strong>?</div>
      <div className="chips"><button id={id("feelYes", "promptYes")} onClick={() => engine.confirmFeel()}>Yes, set {p.v}%</button><button className="ghost" id={id("feelNo", "promptNo")} onClick={() => engine.cancelFeel()}>Cancel</button></div>
    </div>}
  </>;
}

function Search({ engine, inv }: { engine: Engine; inv: Inventory | null }) {
  const [text, setText] = useState(""), hits = inv ? searchApps(inv, text) : [];
  return <>
    <input type="text" id="search" placeholder="Search apps…" autoComplete="off" value={text} onChange={(e) => setText(e.target.value)}
      onKeyDown={(e) => { if (e.key === "Enter" && hits[0]) { e.preventDefault(); engine.openApp(hits[0][0], hits[0][1].default); } }} />
    <div id="apps" style={{ marginTop: 8 }}>
      {inv && !text.trim() && <div className="muted" id="searchHint">Type in the box above to see options.</div>}
      {inv && hits.map(([key, a]) => <div className="card" key={key}>
        <div className="flex"><div><strong>{key}</strong><div className="muted">{inv.activities[a.default].label} · weight {inv.activities[a.default].weight}</div></div></div>
        <div className="chips">{modesOf(inv, key).map((m) => <button key={m.id} className={m.main ? "" : "ghost"} onClick={() => engine.openApp(key, m.id)}>{m.label}</button>)}</div>
      </div>)}
    </div>
  </>;
}

function Feedback({ engine }: { engine: Engine }) {
  const [text, setText] = useState("");
  return <div className="card">
    <textarea id="fbText" rows={3} placeholder="What's useful, confusing, or missing?" value={text} onChange={(e) => setText(e.target.value)} />
    <button className="row" id="fbBtn" style={{ marginTop: 8 }} onClick={() => { if (engine.sendText(text)) setText(""); }}>Send feedback</button>
  </div>;
}
