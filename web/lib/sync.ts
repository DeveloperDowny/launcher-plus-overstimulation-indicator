// The browser's side of the backend: a queue in localStorage that survives being offline, and the reads.
// Rows leave the queue only once the server has answered for them; each has its own id, so sending one twice is harmless.
import type { Engine, Row, State } from "./engine.ts";
import { ANALYSIS_VERSION } from "./report.ts";
import type { Analysis } from "./report.ts";

type Item = { id: string; table: "events" | "feedback" | "daily_analysis"; row: Row };
type Result = { id: string; status: "ok" | "duplicate" | "conflict" | "rejected"; message: string | null };
export type Saved = { wake_day: string; created_at: string; analysis_version: string; analysis: Analysis };

export const store = { // localStorage can be full or blocked: the page must still work
  get: (k: string): string | null => { try { return localStorage.getItem(k); } catch { return null; } },
  set: (k: string, v: string) => { try { localStorage.setItem(k, v); } catch { /* nothing to do */ } },
  del: (k: string) => { try { localStorage.removeItem(k); } catch { /* nothing to do */ } },
};
export const newId = (): string => crypto.randomUUID();
const parse = <T,>(s: string | null, dflt: T): T => { try { return s ? JSON.parse(s) : dflt; } catch { return dflt; } };

export class SignedOut extends Error {}
export async function api<T>(path: string, { user, body }: { user?: string; body?: unknown } = {}): Promise<T> {
  const headers: Record<string, string> = { ...(user && { "X-Tester": user }), ...(body !== undefined && { "Content-Type": "application/json" }) };
  const r = await fetch(`/api/${path}`, { headers, cache: "no-store", ...(body !== undefined && { method: "POST", body: JSON.stringify(body) }) });
  const j = await r.json().catch(() => ({}));
  if (r.ok) return j as T;
  const message = j.message || `The server answered with an error (HTTP ${r.status}).`;
  throw r.status === 401 && j.error === "sign_in" ? new SignedOut(message) : Object.assign(new Error(message), { code: j.error, status: r.status });
}

// ---------- the queue ----------
const readQueue = (): Item[] => {
  const q = parse<Item[]>(store.get("pending"), []);
  if (q.every((x) => x.id)) return q;
  const fixed = q.map((x) => (x.id ? x : { ...x, id: newId() })); // rows queued by the page from before the move have no id
  store.set("pending", JSON.stringify(fixed));
  return fixed;
};
export const queued = (user: string) => readQueue().filter((x) => x.row.user_id === user);

export class Sync {
  readonly user: string;
  private notify: (message: string) => void;
  private onSignedOut: () => void;
  private flushing = false;
  constructor(user: string, notify: (message: string) => void, onSignedOut: () => void) { this.user = user; this.notify = notify; this.onSignedOut = onSignedOut; }

  post(table: Item["table"], row: Row) {
    store.set("pending", JSON.stringify([...readQueue(), { id: newId(), table, row }]));
    void this.flush();
  }
  saveAnalysis(day: string, analysis: Analysis) {
    this.post("daily_analysis", { user_id: this.user, wake_day: day, created_at: new Date().toISOString(), analysis_version: ANALYSIS_VERSION, analysis });
    return this.flush();
  }
  // the queue is shared by every tab on this device, so only one tab sends from it at a time
  async flush(): Promise<void> {
    if (!navigator.locks) return this.send();
    await navigator.locks.request("osl-flush", () => this.send()).catch(() => {});
  }
  private async send() {
    if (this.flushing) return;
    this.flushing = true;
    try {
      for (;;) {
        const batch = queued(this.user).slice(0, 50); // re-read: new rows may be added while we wait
        if (!batch.length) break;
        const { results } = await api<{ results: Result[] }>("sync", { user: this.user, body: { items: batch } });
        const done = new Set(results.map((r) => r.id));
        if (!done.size) break;
        const events = batch.filter((x) => x.table === "events").map((x) => x.row);
        if (events.length) store.set("recent_" + this.user, JSON.stringify(newest([...events, ...parse<Row[]>(store.get("recent_" + this.user), [])])));
        store.set("pending", JSON.stringify(readQueue().filter((x) => !done.has(x.id))));
        const bad = results.filter((r) => r.status === "rejected");
        if (bad.length) this.notify(`The server rejected ${bad.length} record${bad.length > 1 ? "s" : ""}; dropped. (${bad[0].message})`);
      }
    } catch (e) {
      if (e instanceof SignedOut) this.onSignedOut();
      // offline or a server problem: the queue stays, and the next tap, return or reconnect tries again
    }
    this.flushing = false;
  }

  // ---------- reads ----------
  /** The state as the server knows it, plus anything still waiting on this device. Offline: from the last copy seen here. */
  async fetchState(engine: Engine, now: number): Promise<{ state: State; offline: boolean }> {
    let events: Row[], firstTs: string | null, offline = false;
    try {
      ({ events, firstTs } = await api<{ events: Row[]; firstTs: string | null }>("state", { user: this.user }));
      store.set("recent_" + this.user, JSON.stringify(events)); store.set("firstTs_" + this.user, firstTs || "");
    } catch (e) {
      if (e instanceof SignedOut) throw e;
      events = parse<Row[]>(store.get("recent_" + this.user), []); firstTs = store.get("firstTs_" + this.user) || null; offline = true;
    }
    const seen = new Set(events.map((e) => e.client_id).filter(Boolean));
    const waiting = queued(this.user).filter((x) => x.table === "events" && !seen.has(x.id)).map((x) => x.row);
    return { state: engine.deriveState(newest([...waiting.reverse(), ...events]), now, firstTs ? Date.parse(firstTs) : null), offline };
  }
  async events(sinceMs: number): Promise<Row[]> {
    const out: Row[] = [];
    for (let after = 0; ; after = out[out.length - 1].id) {
      const { rows, more } = await api<{ rows: Row[]; more: boolean }>(`events?after=${after}&since=${new Date(sinceMs).toISOString()}`, { user: this.user });
      out.push(...rows);
      if (!more) return out.sort((a, b) => Date.parse(a.ts) - Date.parse(b.ts) || a.id - b.id);
    }
  }
}
// newest first; the sort is stable, so rows with the same time keep their order
const newest = (rows: Row[]) => [...rows].sort((a, b) => Date.parse(b.ts) - Date.parse(a.ts)).slice(0, 100);
