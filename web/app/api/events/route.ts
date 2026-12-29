import { json, requireUser, route } from "@/lib/server/auth";
import { db, eq } from "@/lib/server/db";

const PAGE = 1000; // Supabase returns at most 1000 rows a request

/** GET ?after=<row id>&since=<ISO time> -> {rows, more}, oldest row id first; pass the last id as after for the next page */
export const GET = route(async (req) => {
  const user = await requireUser(req), p = new URL(req.url).searchParams;
  const after = Math.max(0, Math.floor(Number(p.get("after")) || 0)), since = Date.parse(p.get("since") || "");
  const rows = await db<unknown[]>(`events?user_id=${eq(user)}&id=gt.${after}${Number.isNaN(since) ? "" : `&ts=gte.${new Date(since).toISOString()}`}&order=id.asc&limit=${PAGE}&select=*`);
  return json({ rows, more: rows.length === PAGE });
});
