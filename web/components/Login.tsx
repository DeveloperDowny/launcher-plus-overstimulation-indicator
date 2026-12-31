"use client";
import { useRef, useState } from "react";
import { api } from "@/lib/sync";
import { PIN_RULE, USER_IDS } from "@/lib/testers";

// tolerate full-width characters, zero-width characters, stray spaces and capitals
const normId = (s: string) => s.normalize("NFKC").replace(/[\u200b-\u200d\ufeff\s]/g, "").toLowerCase();

/** Tester ID first; then the PIN, or a new PIN if this ID doesn't have one yet. */
export default function Login({ initialId, note, onDone }: { initialId: string; note: string; onDone: (id: string) => void }) {
  const [id, setId] = useState(initialId), [pin, setPin] = useState(""), [again, setAgain] = useState("");
  const [step, setStep] = useState<"id" | "pin" | "create">("id"), [err, setErr] = useState(note), [busy, setBusy] = useState(false);
  const pinBox = useRef<HTMLInputElement>(null);

  async function submit() {
    const user = normId(id);
    if (!user) return setErr("Type your tester ID (for example tester01).");
    if (!USER_IDS.includes(user)) return setErr(`Unknown ID "${user}". Use tester01 to tester10.`);
    if (step !== "id" && !PIN_RULE.test(pin)) return setErr("The PIN is 6 to 12 digits.");
    if (step === "create" && pin !== again) return setErr("The two PINs are different.");
    setErr(""); setBusy(true);
    try {
      if (step === "id") {
        const { pinSet } = await api<{ pinSet: boolean }>(`auth/status?user=${user}`);
        setId(user); setStep(pinSet ? "pin" : "create"); setTimeout(() => pinBox.current?.focus(), 0);
      } else {
        await api("auth/login", { body: { user, pin, create: step === "create" } });
        onDone(user);
      }
    } catch (e) {
      const { code, message } = e as Error & { code?: string };
      if (code === "pin_exists") setStep("pin");
      if (code === "no_pin") setStep("create");
      setErr(code ? message : "Can't reach the server. Check your connection and try again.");
    }
    setBusy(false);
  }
  const digits = (set: (v: string) => void) => (e: React.ChangeEvent<HTMLInputElement>) => { set(e.target.value.replace(/\D/g, "").slice(0, 12)); setErr(""); };
  const pinProps = { type: "password", inputMode: "numeric", autoComplete: step === "create" ? "new-password" : "current-password", maxLength: 12 } as const;

  return (
    <section id="login">
      <div className="card">
        <h1 style={{ marginTop: 0 }}>Overstimulation Launcher</h1>
        <p className="muted">Enter your tester ID to start. Each app you open adds to an estimate of how overstimulated you are; you can correct it any time.</p>
        <form id="loginForm" autoComplete="off" noValidate onSubmit={(e) => { e.preventDefault(); if (!busy) void submit(); }}>
          <label htmlFor="uid" className="muted" style={{ display: "block", marginBottom: 6 }}>Tester ID</label>
          <input type="text" id="uid" name="username" placeholder="e.g. tester01" autoComplete="username" autoCapitalize="none" autoCorrect="off" spellCheck={false}
            enterKeyHint="go" autoFocus value={id} onChange={(e) => { setId(e.target.value); setStep("id"); setPin(""); setAgain(""); setErr(""); }} />
          {step !== "id" && <>
            <label htmlFor="pin" className="muted" style={{ display: "block", margin: "10px 0 6px" }}>
              {step === "create" ? "This ID has no PIN yet. Choose one (6 to 12 digits); you'll use it on every device." : "PIN"}</label>
            <input id="pin" ref={pinBox} value={pin} onChange={digits(setPin)} {...pinProps} />
          </>}
          {step === "create" && <>
            <label htmlFor="pin2" className="muted" style={{ display: "block", margin: "10px 0 6px" }}>PIN again</label>
            <input id="pin2" value={again} onChange={digits(setAgain)} {...pinProps} />
          </>}
          <p id="loginErr" className="muted" role="alert" style={{ color: "var(--frayed)" }}>{err}</p>
          <button className="row" id="loginBtn" type="submit" disabled={busy}>{step === "id" ? "Next" : step === "create" ? "Set PIN and start" : "Start"}</button>
        </form>
        <p className="muted" style={{ textAlign: "center" }}><a href="/help" style={{ color: "var(--accent)" }}>Help &amp; how it works</a></p>
      </div>
    </section>
  );
}
