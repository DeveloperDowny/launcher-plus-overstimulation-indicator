// The website against a local copy of the backend: sign-in, launching, offline queueing, two devices, the report.
//   eval "$(tests/local-db.sh start | sed 's/^/export /')"; npm run build; npx next start -p 3100 &  node tests/e2e.mjs
import { createRequire } from "node:module";
import assert from "node:assert/strict";
import { execSync } from "node:child_process";
const { chromium } = createRequire(import.meta.url)("playwright");
const URL_ = process.env.BASE_URL || "http://localhost:3100", U = "tester09", PIN = "246810";
const sql = (q) => execSync(`psql -h localhost -p 54399 -U postgres -At -c "${q}"`).toString().trim();
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const until = async (f, what) => { for (let i = 0; i < 60; i++) { if (await f()) return; await sleep(100); } assert.fail("timed out: " + what); };
sql("truncate events, feedback, daily_analysis, tester_pins cascade");

const browser = await chromium.launch();
const errors = [];
async function device(opts = {}) {
  const ctx = await browser.newContext({ timezoneId: "Asia/Kolkata", viewport: { width: 390, height: 844 }, permissions: ["clipboard-read", "clipboard-write"], ...opts });
  await ctx.addInitScript(() => { window.opened = []; window.open = (u) => { window.opened.push(u); return null; }; });
  const page = await ctx.newPage();
  page.on("pageerror", (e) => errors.push(String(e)));
  page.on("console", (m) => { if (m.type() === "error" && !/Failed to load resource/.test(m.text())) errors.push(m.text()); });
  return { ctx, page };
}
const step = (s) => console.log("ok  " + s);
const launch = async (page, app, mode) => { await page.fill("#search", app); const c = page.locator("#apps .card", { has: page.locator(`strong:text-is("${app}")`) }); await (mode ? c.getByRole("button", { name: mode }) : c.locator("button").first()).click(); };
const signIn = async (page, pin) => { await page.fill("#uid", U); await page.click("#loginBtn"); await page.waitForSelector("#pin"); await page.fill("#pin", pin); if (await page.locator("#pin2").count()) await page.fill("#pin2", pin); await page.click("#loginBtn"); };
const away = async (page, ms = 100) => { await page.evaluate(() => { Object.defineProperty(document, "hidden", { configurable: true, get: () => true }); document.dispatchEvent(new Event("visibilitychange")); }); await sleep(ms);
  await page.evaluate(() => { Object.defineProperty(document, "hidden", { configurable: true, get: () => false }); document.dispatchEvent(new Event("visibilitychange")); }); };

// sign-in
const A = await device();
await A.page.goto(URL_);
await A.page.fill("#uid", "nobody"); await A.page.click("#loginBtn");
assert.match(await A.page.textContent("#loginErr"), /Unknown ID/);
await signIn(A.page, PIN);
await A.page.waitForSelector("#appview");
assert.equal(await A.page.textContent("#pct"), "0");
step("first sign-in sets the PIN");
const anon = await (await browser.newContext()).request.get(URL_ + "/api/state");
assert.equal(anon.status(), 401);
for (const path of ["events", "analysis"]) assert.equal((await (await browser.newContext()).request.get(`${URL_}/api/${path}`)).status(), 401);
step("no data without a session");

// a first launch of the day is held, then launched
await launch(A.page, "claude");
await A.page.waitForSelector("#extraCard");
assert.deepEqual(await A.page.evaluate(() => window.opened), []);
await A.page.click("#extraGo");
await until(async () => (await A.page.evaluate(() => window.opened)).length === 1, "app opened");
assert.equal((await A.page.evaluate(() => window.opened))[0], "https://claude.ai/");
await until(() => sql("select string_agg(event, ',' order by id) from events") === "nudge,nudge_outcome,open", "rows stored");
assert.equal(sql("select distinct user_id from events"), U);
step("held launch, then opened and stored");
await away(A.page);
await until(() => sql("select ended_by from events where event='session_end'") === "return", "session closed");
step("coming back closes the session");

// a wrong device id in the row, or another tester's tab, can't write elsewhere
const forged = await A.page.evaluate(async () => (await fetch("/api/sync", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ items: [{ id: crypto.randomUUID(), table: "feedback", row: { user_id: "tester01", kind: "text", message: "x" } }] }) })).json());
assert.equal(forged.results[0].status, "ok"); assert.equal(sql("select user_id from feedback"), U);
assert.equal(await A.page.evaluate(async () => (await fetch("/api/state", { headers: { "X-Tester": "tester01" } })).status), 401);
step("rows are stored under the signed-in ID only");

// offline: taps queue up, then go out once each, in order
const n0 = +sql("select count(*) from events");
await A.ctx.setOffline(true);
await A.page.click('[data-ctx="caffeine"]'); await A.page.click('[data-ctx="alone"]'); await A.page.click("#breakBtn");
await A.page.fill("#fbText", "written offline"); await A.page.click("#fbBtn");
await sleep(500);
assert.equal(+sql("select count(*) from events"), n0);
assert.equal(await A.page.evaluate(() => JSON.parse(localStorage.pending).length), 4);
await A.ctx.setOffline(false);
await until(() => +sql("select count(*) from events") === n0 + 3, "queue sent");
assert.equal(sql(`select string_agg(coalesce(tag, event), ',' order by id) from events where id > (select max(id) - 3 from events)`), "caffeine,alone,break");
assert.equal(sql("select count(*) from feedback where message = 'written offline'"), "1");
await until(async () => (await A.page.evaluate(() => JSON.parse(localStorage.pending).length)) === 0, "queue empty");
step("offline taps are queued and sent in order");

// the reply to a write is lost: it is sent again and stored once
let dropped = 0;
await A.page.route("**/api/sync", async (r) => { if (dropped++) return r.continue(); await r.fetch(); await r.abort(); });
await A.page.click('[data-ctx="stress"]');
await until(() => sql("select count(*) from events where tag='stress'") === "1", "stored once"); await sleep(200);
await away(A.page);
await until(async () => (await A.page.evaluate(() => JSON.parse(localStorage.pending).length)) === 0, "resent");
assert.equal(sql("select count(*) from events where tag='stress'"), "1"); assert.ok(dropped >= 2);
await A.page.unroute("**/api/sync");
step("a write whose reply was lost is stored once");

// rows queued by the page from before the move (no ids)
await A.page.evaluate((u) => { localStorage.pending = JSON.stringify([{ table: "events", row: { user_id: u, ts: new Date().toISOString(), event: "context", tag: "old_queue", tag_value: "yes", level_after: 1, scoring_version: "2026-11-cap-glance" } }]); }, U);
await A.page.reload(); await A.page.waitForSelector("#appview");
await until(() => sql("select count(*) from events where tag='old_queue'") === "1", "old queue sent");
step("a queue left by the old page is sent");

// second device: wrong PIN, lock, right state
const B = await device();
await B.page.goto(URL_); await signIn(B.page, "111111");
await until(async () => /Wrong PIN/.test(await B.page.textContent("#loginErr")), "wrong pin");
await B.page.fill("#pin", PIN); await B.page.click("#loginBtn"); await B.page.waitForSelector("#appview");
assert.match(await B.page.textContent("#breakBtn"), /End break/);
step("a second device needs the same PIN and sees the open break");
await B.page.click("#breakBtn");
await until(() => sql("select count(*) from events where event='break_end'") === "1", "break ended");
await away(A.page);
await until(async () => (await A.page.textContent("#breakBtn")) === "Take a break", "A adopts B's change");
step("the first device picks up the second one's change");
const C = (await browser.newContext()).request;
const codes = await Promise.all(Array.from({ length: 12 }, () => C.post(URL_ + "/api/auth/login", { data: { user: U, pin: "999999" } }).then((r) => r.status())));
assert.equal(codes.filter((c) => c === 401).length, 5, String(codes)); assert.equal(codes.filter((c) => c === 429).length, 7);
assert.equal((await C.post(URL_ + "/api/auth/login", { data: { user: U, pin: PIN } })).status(), 429);
assert.equal((await C.post(URL_ + "/api/auth/login", { data: { user: U, pin: PIN, create: true } })).status(), 409);
step("guessing PINs in parallel locks after 5; signed-in devices keep working");
sql("update tester_pins set locked_until = now() - interval '1 minute'");
const phone = await (await C.post(URL_ + "/api/auth/login", { data: { user: U, pin: PIN, client: "android" } })).json();
assert.ok(phone.token);
assert.equal((await C.get(URL_ + "/api/events?after=0", { headers: { Authorization: "Bearer " + phone.token } })).status(), 200);
step("the lock ends, and the phone gets a token");

// check-in with a confirm, then the report
await A.page.locator("#feel").fill("60"); await A.page.click("#feelBtn"); await A.page.click("#feelYes");
await A.page.waitForSelector("#accBox"); await A.page.click('[data-acc="1"]');
assert.equal(await A.page.textContent("#pct"), "60"); assert.ok(await A.page.locator("#feelBtn").isDisabled());
await launch(A.page, "headspace");
await A.page.click('a[href="/report"]'); await A.page.waitForSelector("#runBtn:not([disabled])");
await until(async () => /Not analysed yet/.test(await A.page.textContent("#status")), "not analysed");
await A.page.click("#runBtn");
await until(async () => /Analysed and saved/.test(await A.page.textContent("#status")), "saved");
assert.equal(sql("select count(*) from daily_analysis"), "1");
assert.ok(await A.page.locator("#tlWrap svg path").count() > 3); assert.ok(await A.page.locator("#takeaways li").count() > 2);
await A.page.reload(); await until(async () => /Redo/.test(await A.page.textContent("#runBtn")), "saved analysis shown");
await A.page.goto(URL_ + `/report.html?u=${U}`); assert.match(A.page.url(), /\/report\?u=/);
await A.page.goto(URL_ + "/help.html"); assert.ok(await A.page.locator("li").count() > 40);
step("report runs, saves and reopens; old addresses redirect");

// a PIN reset signs every device out, and nothing queued is lost
await A.page.goto(URL_); await A.page.waitForSelector("#appview");
sql(`delete from tester_pins where user_id='${U}'`);
await A.page.click('[data-ctx="outside"]'); await A.page.waitForSelector("#login");
assert.equal(await A.page.inputValue("#uid"), U);
await signIn(A.page, "135790"); await A.page.waitForSelector("#appview");
await until(() => sql("select count(*) from events where tag='outside'") === "1", "kept through the reset");
step("after a PIN reset: sign in again, nothing lost");
await A.page.click("#logout"); await A.page.waitForSelector("#login"); assert.equal(sql("select count(*) from tester_sessions where client='web'"), "0");
step("Switch ID signs out");
assert.deepEqual(errors, []);
await browser.close();
console.log("all passed");
