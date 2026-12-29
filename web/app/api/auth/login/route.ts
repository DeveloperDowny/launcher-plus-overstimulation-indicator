import { route, signIn } from "@/lib/server/auth";

/** POST {user, pin, create?, client?} -> a session cookie, or {token} for the Android app */
export const POST = route(signIn);
