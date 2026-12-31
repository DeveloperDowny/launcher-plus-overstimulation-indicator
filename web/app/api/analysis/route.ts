import { HttpError, json, requireUser, route } from "@/lib/server/auth";
import { db, eq } from "@/lib/server/db";

/** GET -> which days have a saved analysis; GET ?day=YYYY-MM-DD -> that one (or null). Saving goes through /api/sync. */
export const GET = route(async (req) => {
  const user = await requireUser(req), day = new URL(req.url).searchParams.get("day");
  if (day === null) return json({ days: await db(`daily_analysis?user_id=${eq(user)}&order=wake_day.desc&limit=1000&select=wake_day,created_at,analysis_version`) });
  if (!/^\d{4}-\d{2}-\d{2}$/.test(day)) throw new HttpError(400, "bad_day", "day must look like 2026-12-31");
  const rows = await db<unknown[]>(`daily_analysis?user_id=${eq(user)}&wake_day=eq.${day}&select=wake_day,created_at,analysis_version,analysis`);
  return json({ saved: rows[0] ?? null });
});
