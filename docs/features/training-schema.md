# Training schema (Supabase tables and row-level security)

| Field | Value |
|---|---|
| Slug | `training-schema` (first half of `backend-and-sync` in docs/FEATURES.md; `workout-sync` is the second) |
| Phase | 1 (wave 1, Worktree 3) |
| Tier | 3: `supabase/`, `.github/`, new RLS policies. Ishar approves this spec before the branch starts. |
| Status | approved by Ishar 2026-12-20 (all six recommendations accepted); revision for contract 0.2.0 approved by Ishar 2026-12-21 and plan-reviewed the same day; built, PR open |
| Branch | `feat/training-schema` |

## Summary
Nothing changes for the lifter yet. After this ships, the repo holds the Postgres tables that store
one user's training data (settings, custom exercises, per-exercise settings, templates, workouts,
sets) exactly as docs/contracts/training-model.md 0.2.0 describes it, each locked to its owner by row-level security.
There is no database yet, so the fast tests read the migration files and prove three things without
running Postgres: every file parses, every table is owner-only, and the columns match the contract.

## User story
As an intermediate lifter, I want my workouts stored where only I can read or change them, so that
logging on my phone is safe to sync and nothing I log is lost or shown to anyone else.

## Screens
None. No app code changes.
- Design reference: none needed (DESIGN.md does not exist yet).

## Data touched
| Data | Read / write | Where it lives | Units stored |
|---|---|---|---|
| User training settings | new table | `public.profiles` | seconds; display unit is a setting (`kg`/`lb`), never applied to stored data |
| Exercise (custom exercises only) | new table | `public.exercises` | none |
| ExerciseSettings (a user's rest times and progression rule for one exercise) | new table | `public.exercise_settings` | seconds |
| Template, TemplateExercise | new tables | `public.templates`, `public.template_exercises` | seconds |
| Workout, WorkoutExercise | new tables | `public.workouts`, `public.workout_exercises` | UTC instant + IANA time zone |
| Set | new table | `public.sets` | kilograms (`double precision`), UTC instant |

New tables, columns or RLS policies? **yes** (tier 3).
Numbers this feature computes: **none.** The schema stores what the phone logged. It has no
generated columns, triggers, functions or column defaults, so the database never produces a number.

### Rules for every table
- **Owner column.** `user_id uuid not null references auth.users (id) on delete cascade`. Account
  deletion (wave 4) is the only hard delete, and the cascade does it.
- **Record columns.** `created_at timestamptz not null`, `updated_at timestamptz not null`,
  `deleted_at timestamptz` (tombstone). No defaults and no `updated_at` trigger: R5 says the edit
  carries its own `updated_at` and the later edit wins, so the server must not overwrite it.
- **IDs come from the phone.** `uuid` primary keys with no default.
- **Nullable only where the contract says so** (`?`, "optional", or "null = …"). Contract `text`
  with no `?` (e.g. `notes`) is `not null`; an empty string means "no notes".
- **Types.** UUID → `uuid` · text → `text` · int → `integer` · bool → `boolean` · number →
  `double precision` (bit-for-bit the same as a Swift `Double`, R1) · instant → `timestamptz` ·
  lists of enum values → `text[]` · ProgressionRule and other nested values → `jsonb`.
- **Enumerations are `text` with a CHECK**, not Postgres enum types, so a later contract version
  can add a value with one ordinary migration. The allowed values are the contract's lists.
- **A child carries its owner.** Child tables repeat `user_id` and reference their parent with a
  two-column foreign key `(parent_id, user_id) → parent (id, user_id)`. A row can then never hang
  off another user's workout or template, even though foreign-key checks ignore RLS.
- **Indexes.** Every table has an index or key that starts with `user_id`, and every foreign key's
  columns lead an index. Beyond the keys: `workouts (user_id, started_at)` for history,
  `workout_exercises (user_id, exercise_id)` for "last time's numbers", and one index per parent key.

### Tables
`R` marks the three record columns above. Checks are listed after each table.

**`profiles`** (contract: User training settings). Key: `user_id`.
| Column | Type | Null | Check |
|---|---|---|---|
| `user_id` | uuid | no | primary key, owner column |
| `display_units` | text | yes | `kg`, `lb` |
| `default_rest_seconds` | integer | yes | ≥ 0 |
| `default_switch_rest_seconds` | integer | yes | ≥ 0 |
| `default_progression_rule` | jsonb | yes | is a JSON object |
| `e1rm_formula` | text | yes | `epley`, `brzycki` |
| `available_dumbbells` | jsonb | yes | is a JSON object |
| `created_at`, `updated_at` | timestamptz | no | |

Null means "not chosen; OvraCore's default applies", so each default (45 s switch rest, 5–8 reps…)
lives only in OvraCore. No `deleted_at`: settings change, they are never deleted. Birth date, sex,
height and goal are not here; they arrive with `onboarding-profile` in a new migration. No trigger
creates a profile at sign-up (that would need a privileged function); the first settings sync
inserts the row, and a user without one is valid.

**`exercises`** (contract: Exercise, custom exercises only). Key: `id`.
| Column | Type | Null | Check |
|---|---|---|---|
| `id` | uuid | no | primary key |
| `user_id` | uuid | no | owner column |
| `is_custom` | boolean | no | always true |
| `name` | text | no | not empty |
| `primary_muscles` | text[] | no | at least one; one-dimensional; only contract Muscle values |
| `secondary_muscles` | text[] | no | may be empty; one-dimensional; only contract Muscle values |
| `equipment` | text | no | contract Equipment values |
| `movement_pattern` | text | no | contract Pattern values |
| `load_type` | text | no | `external`, `bodyweight` |
| `is_unilateral` | boolean | no | |
| `based_on_exercise_id` | text | yes | a library slug `^[a-z][a-z0-9_]*$` |
| R | | | |

The library (about 80 lifts) is **not** stored in the database: WT2's
`ios/OvraCore/Resources/exercises.json` is its only source, and library exercises are not user
records (contract 0.2.0). So every row here is a user's own exercise, with a UUID id and its full
definition. `is_custom` is kept because it is a contract field and the phone sends it; a CHECK
(`exercises_is_custom`) makes it always true, so a library exercise can't be stored here.
An index on `user_id` serves "all my exercises".

The muscle lists are `text[]`, and Postgres lets any array column hold a nested array such as
`{{chest,lats}}`. Two CHECKs require one dimension (an empty `secondary_muscles` is allowed).

**`exercise_settings`** (contract: ExerciseSettings). Key: `(user_id, exercise_id)`.
| Column | Type | Null | Check |
|---|---|---|---|
| `user_id` | uuid | no | owner column |
| `exercise_id` | text | no | slug or UUID |
| `rest_seconds` | integer | yes | ≥ 0 |
| `switch_rest_seconds` | integer | yes | ≥ 0 |
| `progression_rule` | jsonb | yes | is a JSON object |
| R | | | |

One row per user and exercise, library or custom alike; the contract gives it no `id`, so the pair
is the key. A missing row or a null column means "the user's default". The row is a record like
any other: `deleted_at` resets the exercise to the user's defaults and syncs like an edit, so the
owner has no delete right.

Every `exercise_id` (here, in `template_exercises` and in `workout_exercises`) is `text` with the
same slug-or-UUID format check and **no foreign key**, because a library exercise has no database
row to point at. That a UUID names one of this user's own custom exercises is checked by
`workout-sync`, not by the database.

**`templates`**. Key: `id`; also unique `(id, user_id)` for child foreign keys.
| Column | Type | Null | Check |
|---|---|---|---|
| `id` | uuid | no | primary key |
| `user_id` | uuid | no | owner column |
| `name` | text | no | not empty |
| `notes` | text | no | |
| R | | | |

**`template_exercises`** (contract: TemplateExercise). Key: `(template_id, position)`.
| Column | Type | Null | Check |
|---|---|---|---|
| `template_id` | uuid | no | `(template_id, user_id) → templates (id, user_id)` on delete cascade |
| `user_id` | uuid | no | owner column |
| `position` | integer | no | ≥ 0 |
| `exercise_id` | text | no | slug or UUID |
| `target_sets` | integer | no | ≥ 1 |
| `rep_min`, `rep_max` | integer | yes | ≥ 1; `rep_min ≤ rep_max` when both are set |
| `rest_seconds` | integer | yes | ≥ 0 |
| `superset_group` | integer | yes | |

The contract gives TemplateExercise no id, so it is part of its template, not a record of its own:
no record columns, and the template's `updated_at` decides which version wins. Saving a template
replaces its rows, so this is the **only** table whose owner may delete rows.

**`workouts`**. Key: `id`; also unique `(id, user_id)`.
| Column | Type | Null | Check |
|---|---|---|---|
| `id` | uuid | no | primary key |
| `user_id` | uuid | no | owner column |
| `template_id` | uuid | yes | `(template_id, user_id) → templates (id, user_id)`; no cascade |
| `started_at` | timestamptz | no | |
| `ended_at` | timestamptz | yes | ≥ `started_at` |
| `time_zone` | text | no | not empty (the IANA name is validated in `workout-sync`) |
| `notes` | text | no | |
| R | | | |

**`workout_exercises`**. Key: `id`; also unique `(id, user_id)`.
| Column | Type | Null | Check |
|---|---|---|---|
| `id` | uuid | no | primary key |
| `user_id` | uuid | no | owner column |
| `workout_id` | uuid | no | `(workout_id, user_id) → workouts (id, user_id)` on delete cascade |
| `exercise_id` | text | no | slug or UUID |
| `position` | integer | no | ≥ 0 |
| `superset_group` | integer | yes | |
| `notes` | text | no | |
| R | | | |

**`sets`**. Key: `id`.
| Column | Type | Null | Check |
|---|---|---|---|
| `id` | uuid | no | primary key |
| `user_id` | uuid | no | owner column |
| `workout_exercise_id` | uuid | no | `(workout_exercise_id, user_id) → workout_exercises (id, user_id)` on delete cascade |
| `position` | integer | no | ≥ 0 |
| `kind` | text | no | `warmup`, `working` |
| `entered_unit` | text | yes | `kg`, `lb`; the unit the weight was typed in, display only (contract 0.1.1) |
| `weight_kg` | double precision | yes | not NaN, not infinite; may be negative (assistance) |
| `reps` | integer | no | ≥ 0 |
| `rir` | integer | yes | 0–4 |
| `side` | text | yes | `left`, `right` |
| `completed_at` | timestamptz | yes | |
| R | | | |

`position` is deliberately **not unique** in `workout_exercises` or `sets`: left and right sets of
one round share a position (contract), and a reorder syncs one row at a time.

### Row-level security and grants (the same for every table)
- `alter table … enable row level security` in the **same file** that creates the table, so no
  table ever exists unprotected between two migrations.
- One policy per operation, each `to authenticated`, each with exactly this test:
  `(select auth.uid()) = user_id`. Select: `using`. Insert: `with check`. Update: `using` and
  `with check` (so a row can't be handed to another user). No `for all` policies.
- No delete policy, except on `template_exercises`.
- `revoke all … from anon, authenticated`, then `grant select, insert, update … to authenticated`
  (plus `delete` on `template_exercises`). `anon` gets nothing. Nothing relies on Supabase's default grants.
- Policies do not hide tombstoned rows, because tombstones have to sync. Readers filter on
  `deleted_at is null` themselves.
- The policies have to be right on their own. Tables in `public` can be reached through Supabase's
  built-in REST API by any signed-in user, not only through our backend.
- What a refusal looks like, for `workout-sync` and the database tests: a select returns no rows,
  an update or delete changes no rows, an insert raises an error.

### Files in scope
```
supabase/migrations/<timestamp>_profiles.sql
supabase/migrations/<timestamp>_exercises.sql       exercises, exercise_settings
supabase/migrations/<timestamp>_templates.sql       templates, template_exercises
supabase/migrations/<timestamp>_workouts.sql        workouts, workout_exercises, sets
backend/tests/sql_schema.py                         test helper: parse the migrations, replay them into a model
backend/tests/test_sql_schema_checker.py            the helper's own tests, on small bad SQL written in the test
backend/tests/test_migrations_static.py             guards for every migration, present and future
backend/tests/test_training_contract.py             training tables against the contract
backend/pyproject.toml, backend/uv.lock             one dev dependency (open question 4)
.github/workflows/backend.yml                       also run when supabase/** or docs/contracts/** change
docs/TESTING.md, docs/PROGRESS.md, docs/DECISIONS.md, this spec
```
Size: estimated at about 800 changed lines; it came to about 2,200 (about 400 SQL, 620 checker,
700 tests, 400 this spec, the rest docs and the lock file). Kept as one PR, as the goal asked,
because migrations without their guards would be unchecked. The commits are in build order
(spec, checker tests, checker, migration tests, migrations, docs, review fixes, then the contract
0.1.1 and 0.2.0 revisions) so it can be read or split commit by commit.

## Product rules that apply
- [x] 1 No model arithmetic — the schema computes nothing: no defaults, generated columns, triggers
  or functions (AC3, AC10). Estimated 1RM, PRs, volume and suggestions have no columns (AC13).
- [ ] 2 Nutrients from the database only — not touched; no food tables.
- [x] 3 Suggest and approve — next-session suggestions are not stored. A progression rule is the
  user's own setting, and `template_exercises` changes only when the user saves the template.
- [ ] 4 SDNN and RMSSD kept apart — not touched; no HRV tables.
- [ ] 5 Under-18 deficit ≤ 300 kcal — not touched; `profiles` holds no birth date or targets yet.
- [x] 6 No secrets in the app — migrations and tests contain no keys or URLs; the fast tests need
  no `DATABASE_URL`; no `.env` file is read or changed.
- [x] 7 Never push to main — one branch, one PR, merged by Ishar (tier 3).

## Edge cases
- R1 kg/lb · weights are `double precision` kilograms; no pound column and no rounding in SQL; the
  Step inside a progression rule keeps the unit the user chose (it is JSON, never converted) → AC14, AC17
- R2 time zones · every instant is `timestamptz` (which keeps the instant, not the zone), so
  `workouts.time_zone` is required; sets belong to their workout's zone → AC14
- R5 duplicates after offline use · client UUID keys with no server default, tombstones on every
  record table, no delete right, no `updated_at` trigger → AC6, AC10, AC16. Replays and
  later-edit-wins themselves are `workout-sync`. Because `updated_at` comes from the phone, a phone
  clock set far in the future would win every later edit; `workout-sync` decides the guard.
  `exercise_settings` has no id of its own: two phones that each set a rest time for the same lift
  offline write the same `(user_id, exercise_id)` row, so they can't make duplicates → AC25.
- R8 new user · a user with no rows at all is valid; a profile row and settings rows are optional
  and every setting is nullable; `weight_kg` can't be NaN → AC14, D7
- R10 units and locales · `display_units` is a stored setting, never taken from the locale → AC15
- **R12 (new) · one user reading or changing another's data.** A table without RLS, a policy that
  is always true, a policy open to `anon`, a later migration that drops a policy, or a child row
  attached to someone else's parent → AC4–AC9, AC20, AC21, AC23; proven on a real database by D2–D6.
  Add R12 to docs/TESTING.md in this PR.
- R3, R4, R6, R7, R9, R11 · do not apply: no food, barcodes, HealthKit, HRV, birth dates, targets or
  model output are stored here.
- Not enforceable in a CHECK (needs the exercise's definition, which for library lifts is not in the
  database): `side` required on unilateral exercises, negative `weight_kg` only on bodyweight
  exercises, `switch_rest_seconds` only on unilateral ones, and an `exercise_id` or
  `based_on_exercise_id` that names a real exercise. `workout-sync` validates these in
  `backend/app/domain`.
- A nested muscle array (`{{chest,lats}}`) passes a plain "only known values" check → AC26.

## Acceptance criteria
All fast, no database, no network. Fixtures from `fixtures/`: none (the inputs are the migration
files, the contract file, and small SQL strings inside the checker's tests).

Every criterion in the first two groups reads the same way. **Given** the files in
`supabase/migrations/`, replayed in file-name order into a model of the final schema, **when** the
check runs, **then** the line below holds. The shared loader fails when there are no files or no
tables, so no check can pass on nothing and each one is seen failing before the migrations exist.

Build order, two red-to-green rounds, both shown:
1. Dependency and the checker's tests (AC19, AC20) fail, then `sql_schema.py` makes them pass.
2. The migration and contract tests (AC1–AC18) fail on an empty `supabase/migrations/`, then the
   four migrations and the CI change make them pass.
3. Contract 0.2.0 revision: the changed tests (AC13–AC16, AC18, AC19, AC22) and the new ones
   (AC23–AC26) fail against the 0.1.1 migrations and checker, then the exercises migration and
   the checker change make them pass.

Every migration, now and later (`backend/tests/test_migrations_static.py`):
- [x] AC1 Given the files in `supabase/migrations/`, when each is parsed with Postgres's own parser, then all parse and there is at least one → `::test_every_migration_parses_as_postgres`
- [x] AC2 File names are `<14-digit timestamp>_<snake_case>.sql` with no repeated timestamp → `::test_migration_filenames_are_timestamped_and_unique`
- [x] AC3 Only known statement kinds appear (create table, alter table to enable RLS or add a constraint or column, create index, create policy, grant, revoke, comment); anything else, such as a function, trigger, view, `do` block, `drop policy` or `disable row level security`, fails until the checker is taught about it → `::test_only_known_statement_kinds_are_used`
- [x] AC4 Every table has RLS enabled in the file that creates it → `::test_every_table_enables_rls_in_the_file_that_creates_it`
- [x] AC5 Every table has a select, an insert and an update policy; every policy is for `authenticated` only and its `using` / `with check` is exactly `(select auth.uid()) = user_id`; insert and update have `with check` → `::test_every_table_has_owner_only_policies`
- [x] AC6 No table has a delete policy, a delete grant or a `for all` policy, except delete on `template_exercises` → `::test_only_template_exercises_rows_can_be_deleted`
- [x] AC7 Every table revokes everything from `anon` and `authenticated`, then grants only select, insert, update to `authenticated`; nothing is granted to `anon` or `public` → `::test_grants_are_explicit_and_anon_gets_nothing`
- [x] AC8 Every table has `user_id uuid not null` referencing `auth.users (id)` on delete cascade → `::test_every_table_is_owned_by_a_user`
- [x] AC9 Every foreign key between two of our tables includes `user_id` on both sides → `::test_children_cannot_point_at_another_users_parent`
- [x] AC10 No column has a default and no column is generated → `::test_the_database_fills_in_nothing`
- [x] AC11 Every table has an index or key starting with `user_id`, and every foreign key's columns lead one → `::test_owner_and_foreign_keys_are_indexed`
- [x] AC12 The backend CI workflow's path filter includes `supabase/**` and `docs/contracts/**` → `::test_ci_runs_when_migrations_or_the_contract_change`

Training tables against the contract (`backend/tests/test_training_contract.py`):
- [x] AC13 The tables are exactly the eight above. Field names are read from the contract file (the first column of each field table, ExerciseSettings included, and the backticked names on the TemplateExercise, WorkoutExercise and User training settings lines). Every field is a column of its table (the nested lists `exercises` and `sets` are the child tables), and every column is a contract field, an owner or record column, or a parent key; nothing else, so no derived numbers → `::test_columns_match_the_contract_fields`
- [x] AC14 Each column's type and nullability equal the tables in this spec → `::test_column_types_and_nullability_match_the_spec`
- [x] AC15 The values each CHECK allows equal the contract's: Muscle, Equipment and Pattern are read from the contract file; `load_type`, `kind`, `side`, `entered_unit`, `display_units`, `e1rm_formula` and `rir` 0–4 are written in the test (AC19 catches a contract change) → `::test_allowed_values_match_the_contract_lists`
- [x] AC16 Every table except `profiles` and `template_exercises` (so `exercise_settings` too) has `created_at`, `updated_at` (not null) and `deleted_at` (nullable); `profiles` has the first two → `::test_record_tables_have_timestamps_and_a_tombstone`
- [x] AC17 `sets.weight_kg` is `double precision`, and no column name mentions pounds → `::test_weight_is_stored_only_as_full_precision_kilograms`
- [x] AC18 The named constraints in the tables above exist (`exercises_is_custom`, the muscle-list checks, the range checks, `ended_at ≥ started_at`, `rep_min ≤ rep_max`); the 0.1.1 checks `exercises_custom_or_library` and `exercises_id_format` are gone → `::test_named_constraints_exist`

The checker catches what it claims to (`backend/tests/test_sql_schema_checker.py`):
- [x] AC19 Given contract text whose newest version entry is not `0.2.0`, when the contract is loaded, then the loader refuses it, so a contract bump fails the tests that read the contract (AC13, AC15, AC22) until the schema is re-checked → `::test_loader_refuses_an_unknown_contract_version`
- [x] AC20 Given small bad SQL written inside the test, when the same check functions used above run on it, then each problem is reported, one test per case:
  `::test_checker_flags_a_syntax_error` · `::test_checker_flags_an_unknown_statement_kind` ·
  `::test_checker_flags_a_table_without_rls` · `::test_checker_flags_rls_disabled_by_a_later_file` ·
  `::test_checker_flags_a_policy_that_is_always_true` · `::test_checker_flags_a_policy_for_anon_or_no_role` ·
  `::test_checker_flags_a_policy_on_the_wrong_column` · `::test_checker_flags_an_insert_policy_without_with_check` ·
  `::test_checker_flags_a_dropped_policy` · `::test_checker_flags_grant_all` ·
  `::test_checker_accepts_a_correct_owner_only_table` (so it is not simply rejecting everything)
- [x] AC21 (added after review) Given SQL a later migration might contain, when the checker runs, then it also reports: a child key that leaves out `user_id`, pairs it with the wrong column, names its parent without a schema, or matches no unique key on the parent; `serial` columns under any alias; partial indexes; inherited, partitioned, unlogged or temporary tables; `not valid` constraints. Type modifiers such as `timestamptz(0)` stay in the column type → `::test_checker_flags_a_child_key_that_could_cross_users` · `::test_checker_flags_a_child_key_with_no_matching_unique_key_on_the_parent` · `::test_checker_accepts_a_child_key_that_carries_the_owner` · `::test_checker_flags_a_serial_column_as_filled_in_by_the_database` · `::test_checker_keeps_type_modifiers_in_the_column_type` · `::test_checker_flags_table_and_index_forms_it_does_not_model`
- [x] AC22 (added after review) Every CHECK reads exactly as reviewed, so loosening one (say `reps >= 0` to `reps >= -5`) fails → `backend/tests/test_training_contract.py::test_checks_are_worded_as_reviewed`


Contract 0.2.0 revision (approved 2026-12-21):
- [x] AC23 Given a foreign key with an option the checker does not model (`on update` anything but no action, `on delete` anything but cascade or no action, `match full`, `deferrable`, `initially deferred`; Postgres's parser already rejects `match partial`, so AC1 covers it), when the checker runs, then it reports the key; a key with `on delete cascade` or no option is still accepted → `backend/tests/test_sql_schema_checker.py::test_checker_flags_foreign_key_options_it_does_not_model` · `::test_checker_flags_foreign_key_options_on_a_column_and_in_alter_table` · `::test_checker_accepts_the_foreign_key_options_the_migrations_use`
- [x] AC24 `exercises` holds custom exercises only: `id` is `uuid` and the primary key; `is_custom` is `not null` and its CHECK reads `is_custom`; every definition column except `based_on_exercise_id` is `not null`; `based_on_exercise_id` allows only a library slug; there is no `rest_seconds`, `switch_rest_seconds` or `progression_rule` column → `backend/tests/test_training_contract.py::test_exercises_holds_only_custom_exercises`
- [x] AC25 `exercise_settings` has one row per user and exercise: its primary key is exactly `(user_id, exercise_id)`, it has no `id` column, `exercise_id` is `text` with the same slug-or-UUID check as `template_exercises` and `workout_exercises`, and no foreign key other than the owner's → `backend/tests/test_training_contract.py::test_exercise_settings_is_one_row_per_user_and_exercise`
- [x] AC26 Both muscle columns have a CHECK requiring a one-dimensional array (`array_ndims(…) = 1`; an empty `secondary_muscles` is allowed), and `primary_muscles` has at least one value → `backend/tests/test_training_contract.py::test_muscle_arrays_are_one_dimensional`

Added after the review of the 0.2.0 revision:
- [x] AC27 Every table's primary key is the one named in the tables above, and each table's foreign keys are exactly the owner key plus, for a child table, the one parent key named above with its on-delete action → `backend/tests/test_training_contract.py::test_keys_are_as_the_spec_names_them`
- [x] AC28 Given a grant or revoke on some columns only (`grant all (body) on table …`), when the checker runs, then it reports the statement and does not raise → `backend/tests/test_sql_schema_checker.py::test_checker_flags_a_column_level_grant`

Gates: `make test-backend` and `make lint-backend` exit 0; `make pr-tier` prints Tier 3.

### Deferred: checks that need a real database
A static check proves a policy or constraint is written down, not that Postgres enforces it. These
are **not** written in this PR (a test that has never run proves nothing). They are named here, go
in `backend/tests/test_training_schema_db.py` marked `slow`, and are built on a `test/` branch once
local Supabase or a dev project exists.
- D1 `::test_migrations_apply_cleanly_to_an_empty_database`
- D2 `::test_user_cannot_read_another_users_rows` (every table)
- D3 `::test_user_cannot_insert_or_move_rows_to_another_user`
- D4 `::test_anon_can_do_nothing`
- D5 `::test_rows_cannot_be_hard_deleted_except_template_exercises`
- D6 `::test_child_cannot_attach_to_another_users_parent`
- D7 `::test_checks_reject_bad_values` (rir 5, kind `drop`, NaN weight, an exercise with `is_custom` false, an exercise with no primary muscles, a nested muscle array such as `{{chest,lats}}`)
- D8 `::test_deleting_the_auth_user_removes_all_their_rows`
- D9 `::test_weight_round_trips_bit_for_bit`

## Out of scope
- The sync endpoint, upsert by client UUID, later-edit-wins, the dev-only auth stub, SQLAlchemy
  models, validating IANA names and ProgressionRule JSON → `workout-sync`.
- **How the backend connects.** A direct Postgres connection as the default role skips RLS.
  `workout-sync` must run each request as `authenticated` with the user's id, or these policies
  protect nothing on that path. Recorded here so that spec picks it up.
- A server-side change cursor for pulling to a second device → `workout-sync`, if it needs one.
- Birth date, sex, height, goal → `onboarding-profile`. Weigh-ins (used for bodyweight effective
  load) → `trend-weight`. Food, sleep, HRV tables → their own features.
- Seeding data. Starter templates (Push, Pull, Legs) are OvraCore data (WT2) and become rows only
  when the phone syncs them.
- `supabase/config.toml` and running Supabase locally → with the deferred database tests.
- Contract-shaped training fixtures. `fixtures/demo_lifter.json` workouts use an older shape
  (`w-0001` ids, `tag`, flat sets); `workout-sync` adds a new fixture instead of changing that one.

## How QA verifies it on the simulator
None: no screens. Verified by commands instead, output pasted in the PR:
1. `make test-backend` with `supabase/migrations/` empty: the new tests fail (red run).
2. `make test-backend` after the migrations: exit 0, every AC test listed as passed.
3. `make lint-backend`, `make pr-tier` (Tier 3), `git diff --stat origin/main` (only files in scope).

## Open questions
None open. Answered by Ishar on 2026-12-20, each as recommended (recorded in docs/DECISIONS.md):
1. Library exercises are not stored in the database. (Superseded in part by contract 0.2.0: the
   user's settings for a lift moved from `exercises` to `exercise_settings`; see below.)
2. `template_exercises` is keyed by `(template_id, position)` and replaced when its template is saved.
3. `profiles` settings are nullable with no SQL defaults; no `deleted_at`; no onboarding fields yet.
4. `pglast` is the parser: a test-only dependency (GPL-3.0-or-later), never imported by
   `backend/app` and never shipped.
5. The deferred database tests (D1–D9) must pass before the schema holds real logs.
6. Still for Ishar to apply, since Claude may not edit them: make `.claude/hooks/fast_tests.py`
   run the backend fast suite when `supabase/` or `docs/contracts/` change, and add the same paths
   to the ship skill's gate table (`make lint-backend test-backend`).

Contract 0.1.1 (PR #9) merged while this was being built. As AC19 intends, the version check
failed on the rebase; `sets.entered_unit` was then added to the still-unmerged workouts migration
and the checks moved to 0.1.1. The weight itself is still stored only in kilograms (AC17); the
contract's Step JSON is stored inside `progression_rule` without being read, as 0.1.1 specifies.

Contract 0.2.0 (PR #13) merged after the PR was opened, and the version check failed on the merge
of `main` in the same way. Ishar approved this revision on 2026-12-21 (recorded in
docs/DECISIONS.md):
1. New `exercise_settings` table keyed by `(user_id, exercise_id)`; `exercises` holds custom
   exercises only, with a `uuid` id, `not null` definition columns and no settings columns;
   `based_on_exercise_id` is a library slug. The still-unmerged exercises migration was edited in
   place, so no table is created and then altered.
2. The two minor findings of the last review are fixed in this PR: muscle arrays must be
   one-dimensional (AC26) and the checker reports foreign-key options it does not model (AC23).
3. The database tests D1–D9 stay deferred and must still pass before the schema holds real logs.
