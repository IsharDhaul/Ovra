-- exercises: a user's custom exercises, and their settings for library exercises.
-- Spec: docs/features/training-schema.md. Contract: docs/contracts/training-model.md 0.1.0.
--
-- Rules every table here follows (backend/tests/test_migrations_static.py enforces them):
--   * rows belong to one user; row level security lets only that user read or change them
--   * ids and timestamps come from the phone: no defaults, no triggers, nothing generated
--   * no hard deletes: `deleted_at` is a tombstone; only deleting the account removes rows
--
-- The exercise library itself is not stored here; ios/OvraCore/Resources/exercises.json is its
-- only source. Two kinds of row, and exercises_custom_or_library allows nothing else:
--   is_custom = true   the user's own exercise: UUID id and the full definition
--   is_custom = false  the user's rest and progression settings for a library exercise:
--                      id is the library slug and the definition columns are all null
-- Because library exercises have no row, exercise_id columns elsewhere carry no foreign key.

create table public.exercises (
  user_id uuid not null references auth.users (id) on delete cascade,
  id text not null,
  is_custom boolean not null,
  name text,
  primary_muscles text[],
  secondary_muscles text[],
  equipment text,
  movement_pattern text,
  load_type text,
  is_unilateral boolean,
  based_on_exercise_id text,
  rest_seconds integer,
  switch_rest_seconds integer,
  progression_rule jsonb,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  primary key (user_id, id),
  constraint exercises_id_format check (
    (is_custom and id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
    or (not is_custom and id ~ '^[a-z][a-z0-9_]*$')
  ),
  constraint exercises_custom_or_library check (
    (
      is_custom
      and name is not null
      and primary_muscles is not null
      and cardinality(primary_muscles) >= 1
      and secondary_muscles is not null
      and equipment is not null
      and movement_pattern is not null
      and load_type is not null
      and is_unilateral is not null
    )
    or (
      not is_custom
      and name is null
      and primary_muscles is null
      and secondary_muscles is null
      and equipment is null
      and movement_pattern is null
      and load_type is null
      and is_unilateral is null
      and based_on_exercise_id is null
    )
  ),
  constraint exercises_name_not_empty check (btrim(name) <> ''),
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
  constraint exercises_based_on_exercise_id_format
    check (based_on_exercise_id ~ '^[a-z][a-z0-9_]*$'),
  constraint exercises_rest_seconds_range check (rest_seconds >= 0),
  constraint exercises_switch_rest_seconds_range check (switch_rest_seconds >= 0),
  constraint exercises_progression_rule_object
    check (jsonb_typeof(progression_rule) = 'object')
);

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
