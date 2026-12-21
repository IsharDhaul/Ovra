-- profiles: one row of training settings per user.
-- Spec: docs/features/training-schema.md. Contract: docs/contracts/training-model.md 0.2.0.
--
-- Rules every table here follows (backend/tests/test_migrations_static.py enforces them):
--   * rows belong to one user; row level security lets only that user read or change them
--   * ids and timestamps come from the phone: no defaults, no triggers, nothing generated
--   * no hard deletes: `deleted_at` is a tombstone; only deleting the account removes rows
--
-- Null means "not chosen yet": OvraCore's default applies, so no default lives in SQL.
-- No row is created at sign-up; the first settings sync inserts it.

create table public.profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  display_units text,
  default_rest_seconds integer,
  default_switch_rest_seconds integer,
  default_progression_rule jsonb,
  e1rm_formula text,
  available_dumbbells jsonb,
  created_at timestamptz not null,
  updated_at timestamptz not null,
  constraint profiles_display_units_known check (display_units in ('kg', 'lb')),
  constraint profiles_e1rm_formula_known check (e1rm_formula in ('epley', 'brzycki')),
  constraint profiles_default_rest_seconds_range check (default_rest_seconds >= 0),
  constraint profiles_default_switch_rest_seconds_range check (default_switch_rest_seconds >= 0),
  constraint profiles_default_progression_rule_object
    check (jsonb_typeof(default_progression_rule) = 'object'),
  constraint profiles_available_dumbbells_object
    check (jsonb_typeof(available_dumbbells) = 'object')
);

alter table public.profiles enable row level security;

create policy profiles_select_own on public.profiles
  for select to authenticated
  using ((select auth.uid()) = user_id);
create policy profiles_insert_own on public.profiles
  for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy profiles_update_own on public.profiles
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

revoke all on table public.profiles from anon, authenticated;
grant select, insert, update on table public.profiles to authenticated;
