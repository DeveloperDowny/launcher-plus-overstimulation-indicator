-- Close the database to the public key: from here on only the Next.js backend (secret key) can read or write.
-- Apply only once the Next.js site is live, because the old page wrote straight to these tables.
-- To undo: recreate the three "anon all ..." policies from 001 and 004 and grant the tables back to anon.
drop policy if exists "anon all events" on public.events;
drop policy if exists "anon all feedback" on public.feedback;
drop policy if exists "anon all daily_analysis" on public.daily_analysis;
revoke all on public.events, public.feedback, public.daily_analysis, public.tester_summary, public.feel_calibration from anon, authenticated;
