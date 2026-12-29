import "server-only";
import { createHash, randomBytes, scrypt, timingSafeEqual } from "node:crypto";
import { promisify } from "node:util";
import { db, eq, rpc, DbError } from "./db.ts";
import { PIN_RULE, USER_IDS } from "../testers.ts";

// One PIN per tester, set at the first sign-in. The browser keeps its session in an httpOnly cookie, the Android app sends
// it as a Bearer token; the database only stores the token's hash.
export const COOKIE = "osl_session";
const hashToken = (t: string) => createHash("sha256").update(t).digest("hex");
const derive = promisify(scrypt) as (pin: string, salt: Buffer, len: number) => Promise<Buffer>;

export const json = (body: unknown, status = 200, headers: Record<string, string> = {}) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store", ...headers } });
export class HttpError extends Error {
  status: number; code: string;
  constructor(status: number, code: string, message: string) { super(message); this.status = status; this.code = code; }
}
/** Wraps a route: known problems become a JSON error, a database that can't be reached a 503 the clients retry later. */
export const route = (fn: (req: Request) => Promise<Response>) => async (req: Request) => {
  try { return await fn(req); } catch (e) {
    if (e instanceof HttpError) return json({ error: e.code, message: e.message }, e.status);
    console.error(e);
    const noKey = e instanceof DbError && e.status === 503;
    return json({ error: "unavailable", message: noKey ? e.message : "The server can't reach the database right now." }, 503);
  }
};

function tokenOf(req: Request) {
  const bearer = req.headers.get("authorization")?.match(/^Bearer (\S+)$/)?.[1];
  return bearer ?? req.headers.get("cookie")?.match(new RegExp(`(?:^|; )${COOKIE}=([^;]+)`))?.[1] ?? null;
}
/** The tester this request is signed in as. Everything a route reads or writes is limited to this ID. */
export async function requireUser(req: Request): Promise<string> {
  const token = tokenOf(req);
  const rows = token ? await db<{ user_id: string }[]>(`tester_sessions?token_hash=${eq(hashToken(token))}&select=user_id`) : [];
  if (!rows.length) throw new HttpError(401, "sign_in", "Sign in with your tester ID and PIN.");
  // the device says who it thinks it is: a tab still open for one ID must not write into another one's history after a switch
  const claimed = req.headers.get("x-tester");
  if (claimed && claimed !== rows[0].user_id) throw new HttpError(401, "sign_in", `This device is now signed in as ${rows[0].user_id}.`);
  return rows[0].user_id;
}
const cookie = (value: string, maxAge: number) =>
  `${COOKIE}=${value}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${maxAge}${process.env.NODE_ENV === "production" ? "; Secure" : ""}`;

export const knownUser = (user: unknown): user is string => typeof user === "string" && USER_IDS.includes(user);
export async function hasPin(user: string) {
  return (await db<unknown[]>(`tester_pins?user_id=${eq(user)}&select=user_id`)).length > 0;
}
export async function signIn(req: Request) {
  const { user, pin, create, client } = (await req.json().catch(() => ({}))) as Record<string, unknown>;
  if (!knownUser(user)) throw new HttpError(400, "unknown_user", "Unknown ID. Use tester01 to tester10.");
  if (typeof pin !== "string" || !PIN_RULE.test(pin)) throw new HttpError(400, "bad_pin", "The PIN is 6 to 12 digits.");
  if (create === true) { // the first sign-in sets the PIN; if two devices race, the second one has to match the first
    const salt = randomBytes(16);
    const made = await db<unknown[]>("tester_pins?on_conflict=user_id", { method: "POST", prefer: "resolution=ignore-duplicates,return=representation",
      body: { user_id: user, salt: salt.toString("hex"), pin_hash: (await derive(pin, salt, 32)).toString("hex") } });
    if (!made.length) throw new HttpError(409, "pin_exists", "This ID already has a PIN. Enter it to sign in.");
  } else {
    if (!(await hasPin(user))) throw new HttpError(409, "no_pin", "This ID has no PIN yet. Choose one.");
    const [row] = await rpc<{ pin_hash: string; salt: string }[]>("pin_attempt", { p_user: user });
    if (!row) throw new HttpError(429, "locked", "Too many wrong PINs. Wait 15 minutes, then try again.");
    if (!timingSafeEqual(await derive(pin, Buffer.from(row.salt, "hex"), 32), Buffer.from(row.pin_hash, "hex")))
      throw new HttpError(401, "wrong_pin", "Wrong PIN.");
    await db(`tester_pins?user_id=${eq(user)}`, { method: "PATCH", body: { failed_attempts: 0, locked_until: null } });
  }
  const token = randomBytes(32).toString("base64url"), android = client === "android";
  await db("tester_sessions", { method: "POST", body: { token_hash: hashToken(token), user_id: user, client: android ? "android" : "web" } });
  return android ? json({ user, token }) : json({ user }, 200, { "Set-Cookie": cookie(token, 400 * 86400) }); // 400 days: the longest browsers allow
}
export async function signOut(req: Request) {
  const token = tokenOf(req);
  if (token) await db(`tester_sessions?token_hash=${eq(hashToken(token))}`, { method: "DELETE" });
  return json({ ok: true }, 200, { "Set-Cookie": cookie("", 0) });
}
