-- exercises and exercise_settings: a user's custom exercises, and their settings for any exercise.
-- Spec: docs/features/training-schema.md. Contract: docs/contracts/training-model.md 0.2.0.
--
-- Rules every table here follows (backend/tests/test_migrations_static.py enforces them):
--   * rows belong to one user; row level security lets only that user read or change them
--   * ids and timestamps come from the phone: no defaults, no triggers, nothing generated
--   * no hard deletes: `deleted_at` is a tombstone; only deleting the account removes rows
--
-- The exercise library itself is not stored here; ios/OvraCore/Resources/exercises.json is its
-- only source. Library exercises are not user records, so:
--   exercises          holds only a user's own (custom) exercises: UUID id, full definition
--   exercise_settings  holds a user's rest times and progression rule for one exercise,
--                      library or custom, one row per user and exercise
-- Because library exercises have no row, exercise_id columns carry no foreign key.

create table public.exercises (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  is_custom boolean not null,
  name text not null,
  primary_muscles text[] not null,
  secondary_muscles text[] not null,
  equipment text not null,
  movement_pattern text not null,
  load_type text not null,
  is_unilateral boolean not null,
  based_on_exercise_id text,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  -- A contract field the phone sends; always true here, so a library exercise can't be stored.
  constraint exercises_is_custom check (is_custom),
  constraint exercises_name_not_empty check (btrim(name) <> ''),
  constraint exercises_primary_muscles_not_empty check (cardinality(primary_muscles) >= 1),
  -- text[] accepts nested arrays such as {{chest,lats}}; these two keep the lists flat.
  -- array_ndims is null for an empty array, so the empty case is spelled out.
  constraint exercises_primary_muscles_one_dimension check (array_ndims(primary_muscles) = 1),
  constraint exercises_secondary_muscles_one_dimension check (
    cardinality(secondary_muscles) = 0 or array_ndims(secondary_muscles) = 1
  ),
  constraint exercises_primary_muscles_known check (
    primary_muscles <@ array[
      'chest', 'front_delts', 'side_delts', 'rear_delts', 'triceps', 'biceps', 'forearms',
      'lats', 'upper_back', 'traps', 'lower_back', 'abs', 'obliques', 'quads', 'hamstrings',
      'glutes', 'adductors', 'abductors', 'calves'
    ]
  ),
  constraint exercises_secondary_muscles_known check (
    secondary_muscles <@ array[
      'chest', 'front_delts', 'side_delts', 'rear_delts', 'triceps', 'biceps', 'forearms',
      'lats', 'upper_back', 'traps', 'lower_back', 'abs', 'obliques', 'quads', 'hamstrings',
      'glutes', 'adductors', 'abductors', 'calves'
    ]
  ),
  constraint exercises_equipment_known check (
    equipment in (
      'barbell', 'dumbbell', 'machine', 'cable', 'smith_machine', 'bodyweight', 'kettlebell',
      'band', 'other'
    )
  ),
  constraint exercises_movement_pattern_known check (
    movement_pattern in (
      'squat', 'hinge', 'lunge', 'horizontal_push', 'vertical_push', 'horizontal_pull',
      'vertical_pull', 'isolation', 'carry', 'core'
    )
  ),
  constraint exercises_load_type_known check (load_type in ('external', 'bodyweight')),
  -- Always a library slug: a custom exercise can't be based on another custom one.
  constraint exercises_based_on_exercise_id_format
    check (based_on_exercise_id ~ '^[a-z][a-z0-9_]*$')
);

create index exercises_user_id_idx on public.exercises (user_id);

alter table public.exercises enable row level security;

create policy exercises_select_own on public.exercises
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy exercises_insert_own on public.exercises
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy exercises_update_own on public.exercises
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.exercises from anon, authenticated;
grant select, insert, update on table public.exercises to authenticated;

-- One row per user and exercise; the contract gives it no id, so the pair is the key.
-- A missing row or a null column means "the user's default". deleted_at resets the exercise
-- to the defaults and syncs like an edit, so there is no delete right here either.
create table public.exercise_settings (
  user_id uuid not null references auth.users (id) on delete cascade,
  exercise_id text not null,
  rest_seconds integer,
  switch_rest_seconds integer,
  progression_rule jsonb,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  primary key (user_id, exercise_id),
  constraint exercise_settings_exercise_id_format check (
    exercise_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or exercise_id ~ '^[a-z][a-z0-9_]*$'
  ),
  constraint exercise_settings_rest_seconds_range check (rest_seconds >= 0),
  constraint exercise_settings_switch_rest_seconds_range check (switch_rest_seconds >= 0),
  constraint exercise_settings_progression_rule_object
    check (jsonb_typeof(progression_rule) = 'object')
);

alter table public.exercise_settings enable row level security;

create policy exercise_settings_select_own on public.exercise_settings
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy exercise_settings_insert_own on public.exercise_settings
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy exercise_settings_update_own on public.exercise_settings
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.exercise_settings from anon, authenticated;
grant select, insert, update on table public.exercise_settings to authenticated;
