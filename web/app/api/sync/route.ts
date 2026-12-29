import { HttpError, json, requireUser, route } from "@/lib/server/auth";
import { rpc } from "@/lib/server/db";

/**
 * POST {items: [{id, table, row}]} -> {results: [{id, status, message}]}, in order.
 * The one way anything is written, for the website and the Android app: both keep a queue on the device and send it from here.
 * id is a uuid made on the device, so sending the same item again is safe. The tester ID comes from the session, never from the row.
 */
export const POST = route(async (req) => {
  const user = await requireUser(req);
  const { items } = (await req.json().catch(() => ({}))) as { items?: unknown };
  if (!Array.isArray(items) || items.length > 200 || !items.every((x) => x && typeof x.id === "string" && typeof x.table === "string" && x.row && typeof x.row === "object"))
    throw new HttpError(400, "bad_items", "items must be up to 200 of {id, table, row}");
  return json({ results: await rpc("sync_batch", { p_user: user, p_items: items }) });
});
