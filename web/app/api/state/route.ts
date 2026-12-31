import { json, requireUser, route } from "@/lib/server/auth";
import { db, eq } from "@/lib/server/db";

/** GET -> the newest 100 events and the time of the first one: what the engine rebuilds the level from */
export const GET = route(async (req) => {
  const user = await requireUser(req), q = `events?user_id=${eq(user)}`;
  const [events, first] = await Promise.all([db(`${q}&order=ts.desc,id.desc&limit=100&select=*`), db<{ ts: string }[]>(`${q}&order=ts.asc,id.asc&limit=1&select=ts`)]);
  return json({ user, events, firstTs: first[0]?.ts ?? null });
});
