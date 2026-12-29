import "server-only";

// Supabase's REST API with the secret key. Only this server can reach the tables (supabase/007_lock_direct_access.sql).
const REST = process.env.SUPABASE_REST_URL || "https://ptlqkgjscqgsywaksxox.supabase.co/rest/v1"; // tests point it at a local copy
const KEY = process.env.SUPABASE_SECRET_KEY || "";

export class DbError extends Error {
  status: number;
  constructor(status: number, message: string) { super(message); this.status = status; }
}

export async function db<T = any>(path: string, init: { method?: string; body?: unknown; prefer?: string } = {}): Promise<T> {
  if (!KEY) throw new DbError(503, "The server has no database key yet (SUPABASE_SECRET_KEY).");
  const headers: Record<string, string> = { apikey: KEY, "Content-Type": "application/json" };
  if (KEY.startsWith("eyJ")) headers.Authorization = `Bearer ${KEY}`; // the older kind of key is a JWT and needs both headers
  if (init.prefer) headers.Prefer = init.prefer;
  const r = await fetch(`${REST}/${path}`, { method: init.method || "GET", headers, body: init.body === undefined ? undefined : JSON.stringify(init.body), cache: "no-store" });
  const text = await r.text();
  if (!r.ok) throw new DbError(r.status, text);
  return (text ? JSON.parse(text) : null) as T;
}
export const rpc = <T = any>(fn: string, args: Record<string, unknown>) => db<T>(`rpc/${fn}`, { method: "POST", body: args });
export const eq = (v: string) => `eq.${encodeURIComponent(v)}`;
