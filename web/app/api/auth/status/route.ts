import { hasPin, HttpError, json, knownUser, route } from "@/lib/server/auth";

/** GET ?user=tester07 -> does this ID have a PIN yet? */
export const GET = route(async (req) => {
  const user = new URL(req.url).searchParams.get("user");
  if (!knownUser(user)) throw new HttpError(400, "unknown_user", "Unknown ID. Use tester01 to tester10.");
  return json({ user, pinSet: await hasPin(user) });
});
