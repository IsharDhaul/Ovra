-- workouts, workout_exercises and sets: what the lifter logged.
-- Spec: docs/features/training-schema.md. Contract: docs/contracts/training-model.md 0.1.1.
--
-- Rules every table here follows (backend/tests/test_migrations_static.py enforces them):
--   * rows belong to one user; row level security lets only that user read or change them
--   * ids and timestamps come from the phone: no defaults, no triggers, nothing generated
--   * no hard deletes: `deleted_at` is a tombstone; only deleting the account removes rows
--
-- Weights are kilograms at full precision (double precision is a Swift Double, bit for bit).
-- Display units and rounding live in OvraCore, never here. `position` is not unique: the left
-- and right sets of one round share a position, and a reorder syncs one row at a time.

create table public.workouts (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  template_id uuid,
  started_at timestamptz not null,
  ended_at timestamptz,
  -- timestamptz keeps the instant, not the zone it was logged in, so the zone is its own column.
  time_zone text not null,
  notes text not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  unique (id, user_id),
  foreign key (template_id, user_id) references public.templates (id, user_id),
  constraint workouts_ended_after_started check (ended_at >= started_at),
  constraint workouts_time_zone_not_empty check (btrim(time_zone) <> '')
);

create index workouts_user_started_idx on public.workouts (user_id, started_at);
create index workouts_user_template_idx on public.workouts (user_id, template_id);

alter table public.workouts enable row level security;

create policy workouts_select_own on public.workouts
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy workouts_insert_own on public.workouts
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy workouts_update_own on public.workouts
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.workouts from anon, authenticated;
grant select, insert, update on table public.workouts to authenticated;

create table public.workout_exercises (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_id uuid not null,
  exercise_id text not null,
  position integer not null,
  superset_group integer,
  notes text not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  unique (id, user_id),
  foreign key (workout_id, user_id) references public.workouts (id, user_id) on delete cascade,
  constraint workout_exercises_position_range check (position >= 0),
  constraint workout_exercises_exercise_id_format check (
    exercise_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or exercise_id ~ '^[a-z][a-z0-9_]*$'
  )
);

create index workout_exercises_user_workout_idx
  on public.workout_exercises (user_id, workout_id);
create index workout_exercises_user_exercise_idx
  on public.workout_exercises (user_id, exercise_id);

alter table public.workout_exercises enable row level security;

create policy workout_exercises_select_own on public.workout_exercises
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy workout_exercises_insert_own on public.workout_exercises
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy workout_exercises_update_own on public.workout_exercises
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.workout_exercises from anon, authenticated;
grant select, insert, update on table public.workout_exercises to authenticated;

create table public.sets (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  workout_exercise_id uuid not null,
  position integer not null,
  kind text not null,
  -- The unit the weight was typed in. Display only: weight_kg is the stored value.
  entered_unit text,
  -- Negative is allowed: on bodyweight exercises it is assistance.
  weight_kg double precision,
  reps integer not null,
  rir integer,
  side text,
  completed_at timestamptz,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  foreign key (workout_exercise_id, user_id)
    references public.workout_exercises (id, user_id) on delete cascade,
  constraint sets_position_range check (position >= 0),
  constraint sets_kind_known check (kind in ('warmup', 'working')),
  constraint sets_entered_unit_known check (entered_unit in ('kg', 'lb')),
  constraint sets_weight_kg_finite check (weight_kg not in ('NaN', 'Infinity', '-Infinity')),
  constraint sets_reps_range check (reps >= 0),
  constraint sets_rir_range check (rir between 0 and 4),
  constraint sets_side_known check (side in ('left', 'right'))
);

create index sets_user_workout_exercise_idx on public.sets (user_id, workout_exercise_id);

alter table public.sets enable row level security;

create policy sets_select_own on public.sets
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy sets_insert_own on public.sets
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy sets_update_own on public.sets
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.sets from anon, authenticated;
grant select, insert, update on table public.sets to authenticated;
