-- The Next.js backend: PINs, sign-ins, and one idempotent write path shared by the website and the Android app.
-- Additive: the old page keeps working until 007 closes direct access.

-- a client-made id per queued row, so a write that is sent twice (the reply was lost) is stored once
alter table public.events add column if not exists client_id uuid;
alter table public.feedback add column if not exists client_id uuid;
create unique index if not exists events_client_id on public.events (client_id);
create unique index if not exists feedback_client_id on public.feedback (client_id);

-- one PIN per tester, set at the first sign-in. To reset a PIN: delete the tester's row (that also signs out every device).
create table if not exists public.tester_pins (
  user_id text primary key,
  pin_hash text not null,               -- scrypt
  salt text not null,
  failed_attempts int not null default 0,
  locked_until timestamptz,             -- 5 wrong PINs in a row lock sign-in for 15 minutes
  created_at timestamptz not null default now()
);
-- one row per signed-in browser or phone; only a hash of its token is stored
create table if not exists public.tester_sessions (
  token_hash text primary key,
  user_id text not null references public.tester_pins (user_id) on delete cascade,
  client text not null,                 -- web | android
  created_at timestamptz not null default now()
);
create index if not exists tester_sessions_user on public.tester_sessions (user_id);

-- only the backend's secret key (service_role) may touch these: row level security is on and there are no policies
alter table public.tester_pins enable row level security;
alter table public.tester_sessions enable row level security;
revoke all on public.tester_pins, public.tester_sessions from anon, authenticated;
grant select, insert, update, delete on public.tester_pins, public.tester_sessions, public.events, public.feedback, public.daily_analysis to service_role;

-- Counts a sign-in attempt before the PIN is checked, so parallel guesses can't get around the limit.
-- Returns no row while locked (or when no PIN is set). The backend resets the count after a correct PIN.
create or replace function public.pin_attempt(p_user text) returns table (pin_hash text, salt text)
language sql volatile security invoker set search_path = '' as $$
  update public.tester_pins t set
    failed_attempts = case when t.locked_until is null then t.failed_attempts + 1 else 1 end, -- a lock that ran out starts a new count
    locked_until = case when t.locked_until is null and t.failed_attempts + 1 >= 5 then now() + interval '15 minutes' end
  where t.user_id = p_user and (t.locked_until is null or t.locked_until <= now())
  returning t.pin_hash, t.salt;
$$;

-- Stores a batch of queued rows, in order, for one tester. Each item is {id, table, row}. Per item it answers
--   ok | duplicate (this id is already stored) | conflict (another device already closed that session) | rejected (bad data).
create or replace function public.sync_batch(p_user text, p_items jsonb) returns jsonb
language plpgsql volatile security invoker set search_path = '' as $$
declare
  v_item jsonb; v_row jsonb; v_id uuid; v_n int; v_status text; v_out jsonb := '[]'; v_msg text;
begin
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_status := 'ok'; v_msg := null; v_row := v_item -> 'row';
    begin
      v_id := (v_item ->> 'id')::uuid;
      case v_item ->> 'table'
      when 'events' then
        insert into public.events (client_id, user_id, ts, date, hour, weekday, event, command, level_before, band_before, level_after, band_after,
          mins_since_break, last_break_at, break_taken_yet, app, activity, activity_label, weight, points_added, switch_penalty, url, felt, computed_level,
          idle_minutes, inferred, break_at, wake_day, session_minutes, ended_by, check_penalty, repeat_count, break_minutes, relief, sleep_start, sleep_minutes,
          sleep_source, tag, tag_value, feel_confirmed, nudge_id, nudge_reason, nudge_outcome, response_min, scoring_version, rest_credited_minutes, rest_capped,
          glance_refund, floor_applied, feel_source, session_key, work_stretch_min, work_buildup)
        select v_id, p_user, r.ts, r.date, r.hour, r.weekday, r.event, r.command, r.level_before, r.band_before, r.level_after, r.band_after,
          r.mins_since_break, r.last_break_at, r.break_taken_yet, r.app, r.activity, r.activity_label, r.weight, r.points_added, r.switch_penalty, r.url, r.felt, r.computed_level,
          r.idle_minutes, r.inferred, r.break_at, r.wake_day, r.session_minutes, r.ended_by, r.check_penalty, r.repeat_count, r.break_minutes, r.relief, r.sleep_start, r.sleep_minutes,
          r.sleep_source, r.tag, r.tag_value, r.feel_confirmed, r.nudge_id, r.nudge_reason, r.nudge_outcome, r.response_min, r.scoring_version, r.rest_credited_minutes, r.rest_capped,
          r.glance_refund, r.floor_applied, r.feel_source, r.session_key, r.work_stretch_min, r.work_buildup
        from jsonb_populate_record(null::public.events, v_row) r
        on conflict do nothing;
        get diagnostics v_n = row_count;
        if v_n = 0 then
          v_status := case when exists (select 1 from public.events e where e.client_id = v_id) then 'duplicate' else 'conflict' end;
        end if;
      when 'feedback' then
        insert into public.feedback (client_id, user_id, ts, kind, accurate, felt, computed_level, message)
        select v_id, p_user, coalesce(r.ts, now()), r.kind, r.accurate, r.felt, r.computed_level, r.message
        from jsonb_populate_record(null::public.feedback, v_row) r
        on conflict do nothing;
        get diagnostics v_n = row_count;
        if v_n = 0 then v_status := 'duplicate'; end if;
      when 'daily_analysis' then -- the newest computation of a day wins, whatever order they arrive in
        insert into public.daily_analysis as d (user_id, wake_day, created_at, analysis_version, analysis)
        select p_user, r.wake_day, r.created_at, r.analysis_version, r.analysis
        from jsonb_populate_record(null::public.daily_analysis, v_row) r
        on conflict (user_id, wake_day) do update
          set created_at = excluded.created_at, analysis_version = excluded.analysis_version, analysis = excluded.analysis
          where excluded.created_at >= d.created_at;
      else
        v_status := 'rejected'; v_msg := 'unknown table';
      end case;
    exception when data_exception or integrity_constraint_violation then -- one bad row must not hold up the rest of the queue
      v_status := 'rejected'; v_msg := sqlerrm;
    end;
    v_out := v_out || jsonb_build_object('id', v_item ->> 'id', 'status', v_status, 'message', v_msg);
  end loop;
  return v_out;
end $$;

revoke execute on function public.pin_attempt(text), public.sync_batch(text, jsonb) from public, anon, authenticated;
grant execute on function public.pin_attempt(text), public.sync_batch(text, jsonb) to service_role;
