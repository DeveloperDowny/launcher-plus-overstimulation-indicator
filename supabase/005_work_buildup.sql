-- Work build-up: long stretches of Back to work add overstimulation after 25 minutes without a break.
alter table public.events
  add column if not exists work_stretch_min numeric,  -- session_end of Back to work: minutes in the current work stretch, this block included
  add column if not exists work_buildup numeric;      -- session_end of Back to work: points the stretch added in this block (decay is off past 25 min)
