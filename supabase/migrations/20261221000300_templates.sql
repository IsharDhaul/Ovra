-- templates and template_exercises: reusable routines.
-- Spec: docs/features/training-schema.md. Contract: docs/contracts/training-model.md 0.1.1.
--
-- Rules every table here follows (backend/tests/test_migrations_static.py enforces them):
--   * rows belong to one user; row level security lets only that user read or change them
--   * ids and timestamps come from the phone: no defaults, no triggers, nothing generated
--   * no hard deletes: `deleted_at` is a tombstone; only deleting the account removes rows
--
-- A template exercise has no id in the contract: it is part of its template, not a record of
-- its own. Saving a template replaces its rows, so template_exercises is the one table whose
-- owner may delete rows, and the template's updated_at decides which version wins.

create table public.templates (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  name text not null,
  notes text not null,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  deleted_at timestamptz,
  unique (id, user_id),
  constraint templates_name_not_empty check (btrim(name) <> '')
);

create index templates_user_id_idx on public.templates (user_id);

alter table public.templates enable row level security;

create policy templates_select_own on public.templates
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy templates_insert_own on public.templates
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy templates_update_own on public.templates
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.templates from anon, authenticated;
grant select, insert, update on table public.templates to authenticated;

create table public.template_exercises (
  template_id uuid not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  position integer not null,
  exercise_id text not null,
  target_sets integer not null,
  rep_min integer,
  rep_max integer,
  rest_seconds integer,
  superset_group integer,
  primary key (template_id, position),
  -- Two columns, so a row can never hang off another user's template.
  foreign key (template_id, user_id) references public.templates (id, user_id) on delete cascade,
  constraint template_exercises_position_range check (position >= 0),
  constraint template_exercises_exercise_id_format check (
    exercise_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    or exercise_id ~ '^[a-z][a-z0-9_]*$'
  ),
  constraint template_exercises_target_sets_range check (target_sets >= 1),
  constraint template_exercises_rep_range
    check (rep_min >= 1 and rep_max >= 1 and rep_min <= rep_max),
  constraint template_exercises_rest_seconds_range check (rest_seconds >= 0)
);

create index template_exercises_user_template_idx
  on public.template_exercises (user_id, template_id);

alter table public.template_exercises enable row level security;

create policy template_exercises_select_own on public.template_exercises
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy template_exercises_insert_own on public.template_exercises
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy template_exercises_update_own on public.template_exercises
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy template_exercises_delete_own on public.template_exercises
  for delete to authenticated
  using ((select auth.uid()) = user_id);

revoke all on table public.template_exercises from anon, authenticated;
grant select, insert, update, delete on table public.template_exercises to authenticated;
