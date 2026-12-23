# Workout sync (endpoint that stores logged training)

| Field | Value |
|---|---|
| Slug | `workout-sync` (second half of `backend-and-sync` in docs/FEATURES.md; `training-schema` is the first) |
| Phase | 1 (wave 1, Worktree 3) |
| Tier | 3: `backend/app/auth/`, `backend/.env.example`, `.github/`. Ishar approves this spec before any code. |
| Status | approved by Ishar 2026-12-21 (all six recommendations accepted); part (a) built, PR #21; part (b) built, PR open; DB1–DB6 written but **never run** |
| Branch | `feat/workout-sync`, then `feat/workout-sync-store` (two PRs, see Open questions); cut from `feat/training-schema` (PR #12); rebased onto `main` once #12 merges |

## Summary
The phone can send what a lifter logged (custom exercises, workouts, the exercises in them, sets) to
the backend in batches. Sending the same batch twice changes nothing, the later edit of a record
wins, and a delete travels like any other edit. Nothing changes on screen yet: the logger and its
offline queue are wave 2.

## User story
As an intermediate lifter, I want my sets to reach the server exactly once, even when the gym has no
signal and my phone retries, so that my history is never doubled, lost or rolled back.

## Screens
None. No app code changes.
- Design reference: none needed (DESIGN.md does not exist yet).

## Data touched
| Data | Read / write | Where it lives | Units stored |
|---|---|---|---|
| Exercise (custom only) | read, upsert | `public.exercises` | none |
| Workout | read, upsert | `public.workouts` | UTC instants + IANA `time_zone` |
| WorkoutExercise | read, upsert | `public.workout_exercises` | none |
| Set | read, upsert | `public.sets` | kilograms (double), UTC instant |
| Template | read only (does this id exist?) | `public.templates` | none |
| Exercise library | read only | `ios/OvraCore/Sources/OvraCore/Resources/exercises.json` | none |

New tables, columns or RLS policies? **No.** The tables come from `training-schema`. Tier 3 comes
from the auth stub.
Numbers this feature computes: **none.** Weights are stored as received, never converted or rounded.

### The request
`POST /v1/sync/workouts`, with four flat lists. Any list may be missing or empty.
```json
{
  "exercises": [], "workouts": [], "workout_exercises": [],
  "sets": [{
    "id": "7d0c5b0e-6f0a-4c39-9c39-0b7a3c1f2a11",
    "workout_exercise_id": "1f6e0f0c-1d53-4a53-8a0e-52b6a3f0c9d2",
    "position": 0, "kind": "working", "entered_unit": "lb", "weight_kg": 102.05828325,
    "reps": 8, "rir": 2, "side": null, "completed_at": "2026-12-21T22:41:07.120Z",
    "created_at": "2026-12-21T22:40:02.000Z", "updated_at": "2026-12-21T22:41:07.120Z",
    "deleted_at": null
  }]
}
```
- Fields and names are the contract's (0.2.0). The contract nests sets inside a workout; here each
  record travels alone and names its parent (`workout_id`, `workout_exercise_id`), as the tables do,
  because "later edit wins" applies to each record. Ticking one set sends one set.
- **Every field is present, even when null.** A missing field is rejected, so "not sent" is never
  mistaken for "cleared". Unknown fields are rejected too.
- `user_id` is never accepted. It comes from the signed-in user.
- Ids are lowercase UUIDs. Instants need an offset (`Z` or `+hh:mm`); microseconds are kept.
- At most **500 records** and **1 MiB** per request. The phone splits a longer queue.

### The answer
`200` with one result per record, in the order sent (exercises, workouts, workout exercises, sets):
```json
{"results": [{"type": "set", "index": 0, "id": "7d0c…", "status": "applied"}]}
```
| `status` | Meaning | Phone |
|---|---|---|
| `applied` | stored | remove from the queue |
| `superseded` | the server already has this version or a later one | remove from the queue |
| `rejected` | not stored; has `code`, `retry`, and `field` when one field is at fault | keep; send again only if `retry` is true |

| `code` | `retry` | When |
|---|---|---|
| `invalid` | no | a field breaks the contract or a table's check |
| `id_unavailable` | no | the database refuses the id because the row is not this user's |
| `locked_field` | no | see "Custom exercises with logged sets" |
| `missing_parent` | yes | the workout or workout exercise is not stored and not accepted in this batch |
| `unknown_exercise` | yes | the exercise is neither in the library nor one of this user's |
| `unknown_template` | yes | `template_id` is not one of this user's templates |
| `clock_ahead` | yes | `updated_at` is more than 24 hours ahead of the server |

Whole-request errors store nothing: `401` not signed in, `413` too large, `422` not JSON or not
these four lists, `503` database unavailable (the phone retries the same batch).
**One bad record never blocks the others**, or one bad set would jam the queue for good. Answers and
logs carry ids, codes and field names, never the values someone logged.

### Which version wins
One pure function in `backend/app/domain/` decides, from the stored `updated_at` and `deleted_at`
and the incoming ones. Nothing else compares timestamps.
1. Nothing stored: apply, including a tombstone for a record the server never saw. Otherwise an older
   copy arriving later would bring it back.
2. Later `updated_at`: apply. The **whole record** is replaced, except `id`, the owner and
   `created_at`, which never change.
3. Same `updated_at`: a tombstone beats a live record; anything else is `superseded`. So a replay is
   always `superseded`.
4. Earlier `updated_at`: `superseded`.

This runs before the checks further down, so a replay is never turned into a rejection by something
that changed since.

An edit made after a delete, with `deleted_at` null, brings the record back. That is the same rule,
and it is how undo works. A tombstone on a workout is stored on that row only: its exercises and sets
stay as they are, and readers skip children of a deleted parent.

### Writing it
- **One transaction per request.** It first takes a per-user advisory lock, so two requests from the
  same user can't both read the old version. It then reads the stored versions, decides, and writes
  parents before children with `insert … on conflict (id) do update`.
- **Each record is written inside a savepoint**, so a refusal by the database rejects that record only.
  A lost connection rolls back everything and answers `503`.
- **Row-level security stays on.** The backend's database login would normally skip it. Before any
  query, the transaction runs `set local role authenticated` and sets the user's id as the JWT claim
  `auth.uid()` reads. Both end with the transaction, so a pooled connection never carries one user
  into the next request. The service-role key is not used.

### Checks the tables can't do (handed over by `training-schema`)
In `backend/app/domain/`, using the exercise's definition from the library file or `exercises`:
- `exercise_id` is a library slug or one of this user's custom exercises (deleted ones count, since
  old workouts still point at them); `based_on_exercise_id` is a library slug (`unknown_exercise`
  otherwise, or `invalid` when it isn't shaped like a slug, such as a custom exercise's UUID). If the library file is missing, the server refuses to start.
- `side` is required on a unilateral exercise and null otherwise.
- `weight_kg` is negative only on `bodyweight` exercises (assistance).
- `time_zone` is a real IANA name.

If an edit to a not-yet-logged custom exercise's `load_type` or `is_unilateral` is rejected with `retry`, the workout
exercises and sets in that batch that use it wait too (`unknown_exercise` or `missing_parent`, both
with `retry`). Checked against the old definition, they could be refused for good.

A tombstone skips the `side` and `weight_kg` checks, so a bad row can always be deleted. Name length
and duplicate names stay OvraCore's rules; the server applies only the tables' checks to a name, except
that a name of only tabs or line breaks also counts as empty, as it does in OvraCore.

**Custom exercises with logged sets.** Once a custom exercise is used in a stored workout,
`load_type` and `is_unilateral` can't change (`locked_field`). They decide what `weight_kg` and `side`
mean, so changing them would silently change the meaning of old sets. Everything else stays editable.
This narrows OvraCore's current rule, where a custom exercise's copied values are all editable
(question 5).

### Who is calling (dev-only stub)
Real Sign in with Apple is wave 4. Until then one dependency, `current_user_id`, returns the caller,
and wave 4 replaces only its inside.
- It works only when `OVRA_ENV=development` **and** both (never just one) `OVRA_DEV_USER_ID` (a UUID) and
  `OVRA_DEV_TOKEN` (32 characters or more) are set. The request sends `Authorization: Bearer <token>`,
  compared in constant time.
- `OVRA_ENV` defaults to `production`, where every sync request gets `401`. If either dev variable is
  set outside development, the server refuses to start.
- The token is needed because a phone reaches the Mac over Wi-Fi, where others can too. It lives in
  `backend/.env`, never in the repo or an app build. How a debug build gets it is for the logger's spec.
- On a real database the dev user must already exist in `auth.users`.

### What the phone must do (for the logger's spec, not built here)
- Keep a record queued until its result is `applied` or `superseded`.
- Stamp each edit with the later of "now" and "this record's last `updated_at` + 1 ms". Otherwise, when
  a fast clock is corrected, new edits would lose to old ones.
- Swap an exercise mid-workout by deleting that workout exercise and adding a new one. Sets are checked
  when they arrive, so pointing an existing row at a different exercise would leave its old sets unchecked.
- Show records rejected with `retry: false` as "not synced"; never drop them silently.

### Files in scope
```
backend/app/main.py, config.py, db.py           (and an `__init__.py` per new package) router; new settings; the per-user transaction
backend/app/auth/current_user.py                the dev-only stub
backend/app/domain/sync_merge.py                which version wins
backend/app/domain/training_checks.py           the four checks and the locked fields
backend/app/domain/exercise_library.py          reads the library JSON
backend/app/sync/{schemas,service,store,routes}.py   request shapes; the batch; Postgres; HTTP
backend/tests/test_sync*.py, test_dev_auth.py, sync_fakes.py
backend/.env.example                            three new names, no values
backend/pyproject.toml, uv.lock                 tzdata
fixtures/training_sync.json                     new: one Push session in contract 0.2.0 shape
.github/workflows/backend.yml                   also run when the library JSON changes
docs/{TESTING,DECISIONS,PROGRESS}.md, this spec
```
In docs/TESTING.md, R5's three planned backend guards become "exist", the DB tests are added to R5 and
R12 as planned, and `training_sync.json` joins the fixture table.

No change to `supabase/`, `docs/contracts/training-model.md`, existing fixtures or existing tests.

## Product rules that apply
- [x] 1 No model arithmetic — no model is involved and nothing is computed; estimated 1RM, PRs and
  volume stay in OvraCore.
- [ ] 2 Nutrients from the database only — no food data.
- [x] 3 Suggest and approve — the endpoint stores what the lifter logged. It never changes a template
  or a suggestion.
- [ ] 4 SDNN and RMSSD kept apart — no HRV.
- [ ] 5 Under-18 deficit ≤ 300 kcal — no targets.
- [x] 6 No secrets in the app — the dev token and database URL stay in `backend/.env`; only names go
  in `.env.example`.
- [x] 7 Never push to main — one branch per PR, merged by Ishar (tier 3).

## Edge cases
- **R5 duplicates and conflicts** (the reason for this feature) · replay, partial replay, a lost
  response, two requests at once, the same record twice in one batch, edits out of order, a delete
  before or after an older edit, a delete of a record never seen → AC1–AC10, DB3, DB4
- **R5 clock** · a phone set far ahead would win every later edit → AC11
- **R1 kg/lb** · a pound entry's kilograms are stored bit for bit → AC12, DB5
- **R2 time zones** · instants without an offset and made-up zones are rejected; a workout across
  midnight or a clock change keeps its instants and zone → AC13
- **R8 new user** · first ever sync, empty batch → AC14
- **R12 another user's data** · `user_id` in the body, another user's id or parent, a role left on a
  pooled connection → AC15, AC18, AC23–AC25, AC29, DB1, DB2
- **Poison record** · one invalid set among good ones → AC17
- **Child before parent** · → AC18
- **App newer than the server** · a new library slug or template the server doesn't know: rejected
  with `retry`, so it stays on the phone → AC19, AC20
- **R10 units and locales** · no locale is read; `entered_unit` is stored, never used → AC12
- R3, R4, R6, R7, R9, R11 · do not apply: no food, barcodes, HealthKit, HRV, targets or model output.

## Acceptance criteria
Fast tests: no database, no network. The clock and the user id are passed in. They run the real
endpoint, merge rule and checks against an in-memory store (`sync_fakes.py`). The fake only keeps
rows and simulates refusals; it never decides who wins. `training_sync.json` is the batch.

**R5: no duplicates, later edit wins** (first three names are the ones docs/TESTING.md plans)
- [x] AC1 Given a stored batch, when the same batch is sent again, then row counts and contents are unchanged and every result is `superseded` → `backend/tests/test_sync.py::test_replaying_same_batch_creates_no_duplicates`
- [x] AC2 Given a stored set, when an edit with a later `updated_at` arrives, then the whole record is replaced; when an earlier one arrives, then nothing changes → `test_sync.py::test_later_edit_wins`
- [x] AC3 Given a stored tombstone, when an older edit arrives, then the record stays deleted → `test_sync.py::test_delete_beats_older_edit`
- [x] AC4 Given an edit and a delete of one record, when they arrive in either order, then the final row is the same, including when `updated_at` is equal → `test_sync_merge.py::test_result_does_not_depend_on_arrival_order`
- [x] AC5 Given an id the server never saw, when its tombstone arrives and then an older live copy, then it is stored deleted and stays deleted → `test_sync.py::test_unseen_tombstone_is_stored_and_blocks_older_copy`
- [x] AC6 Given a tombstone, when a later edit with `deleted_at` null arrives, then the record is live again → `test_sync.py::test_later_edit_restores_a_deleted_record`
- [x] AC7 Given one record twice in a batch with different `updated_at`, in either order, then one row holds the later version and each copy has its own result → `test_sync.py::test_same_record_twice_in_one_batch_keeps_the_later`
- [x] AC8 Given half of a batch was stored, when the full batch is sent, then only the missing half is `applied` → `test_sync.py::test_replay_after_partial_sync_fills_the_gap`
- [x] AC9 Given a tombstoned workout, then its exercises and sets are unchanged → `test_sync.py::test_deleting_a_workout_leaves_child_rows_untouched`
- [x] AC10 Given an edit with a different `created_at`, then the first `created_at` is kept → `test_sync.py::test_created_at_never_changes`
- [x] AC11 Given `updated_at` 24 h ahead of the server, then it is accepted; 24 h and 1 s ahead gives `clock_ahead` with `retry` true → `test_sync.py::test_far_future_updated_at_is_rejected`

**Matches the contract**
- [x] AC12 Given 225 lb as 102.05828325 kg, `entered_unit` `lb`, then the stored double and unit are identical to those sent → `test_sync.py::test_weight_and_entered_unit_are_stored_as_sent`
- [x] AC13 Given an instant without an offset, or time zone `Mars/Base` or empty, then the record is `invalid` naming the field; a workout crossing the New York clock change keeps its instants and zone → `test_sync_schemas.py::test_instants_need_an_offset_and_zones_must_exist`
- [x] AC14 Given a user with no rows, then an empty batch returns `200` with no results, and a first batch is all `applied` → `test_sync.py::test_new_user_can_sync_nothing_and_then_a_first_batch`
- [x] AC15 Given a record with `user_id`, any other unknown field, or a missing field, then it is `invalid` → `test_sync_schemas.py::test_fields_must_match_exactly`
- [x] AC16 Given the migrations (read with the existing `sql_schema.py`), then each request shape has exactly its table's columns except `user_id`, with the same nullability → `test_sync_schemas.py::test_record_fields_match_the_migrations`
- [x] AC17 Given a batch with one bad record of each kind (rir 5, `reps` −1, `reps` "8", NaN weight, kind `drop`, uppercase id, unknown muscle, empty name, end before start, integer over 32 bits, text containing a null character), then each is `invalid` and every good record is `applied` → `test_sync.py::test_one_bad_record_does_not_block_the_rest`
- [x] AC18 Given a set whose parent is neither stored nor in the batch, or whose parent was rejected, then it is `missing_parent`; given parent and child in one batch, both are `applied` → `test_sync.py::test_children_need_a_stored_parent`

**Checks the tables can't do**
- [x] AC19 Given a library slug, an own custom exercise and an own deleted one, then each is accepted; an unknown slug or UUID, or a `based_on_exercise_id` that is not a library slug, gives `unknown_exercise` → `test_training_checks.py::test_exercise_must_be_in_the_library_or_the_users_own`
- [x] AC20 Given a `template_id` that is not stored for this user, then the workout is `unknown_template`; null is accepted → `test_sync.py::test_template_must_exist_or_be_null`
- [x] AC21 Given a unilateral exercise without `side`, a bilateral one with it, or negative weight on an `external` exercise, then the set is `invalid`; −18.14 on a pull-up is accepted; a tombstone of a bad set is accepted → `test_training_checks.py::test_side_and_assistance_fit_the_exercise`
- [x] AC22 Given a custom exercise used in a stored workout, when `load_type` or `is_unilateral` changes, then it is `locked_field`; a new name is `applied`; both may change while it is unused → `test_training_checks.py::test_logged_custom_exercise_keeps_its_meaning`

**Who is calling, and safety**
- [x] AC23 Given no token, a wrong token, or `OVRA_ENV` unset, then `401` and the store is never called → `test_dev_auth.py::test_sync_needs_the_dev_token_in_development`
- [x] AC24 Given a dev variable outside development, only one of the two in development, or a token under 32 characters, then the server refuses to start and the message does not contain the token → `test_dev_auth.py::test_dev_auth_cannot_be_on_in_production`
- [x] AC25 Given a recording database connection, then the first statements are the role, the user's claim and the lock, all transaction-local, before any table is touched → `test_sync_store_sql.py::test_every_transaction_becomes_the_user_first`
- [x] AC26 Given 501 records or a body over 1 MiB, then `413`; given invalid JSON or an unknown list, then `422`; nothing is stored → `test_sync.py::test_bad_requests_store_nothing`
- [x] AC27 Given the store loses its connection midway, then `503`, nothing is stored, and the same batch succeeds afterwards → `test_sync.py::test_database_failure_stores_nothing_and_can_be_retried`
- [x] AC28 Given a rejected record with a recognisable note and weight, then neither appears in the answer or the logs → `test_sync.py::test_logged_values_never_appear_in_errors_or_logs`
- [x] AC29 Given the store refuses one id as not this user's, then that record is `id_unavailable`, its children are `missing_parent`, and the rest are `applied` → `test_sync.py::test_refused_id_rejects_only_that_record_and_its_children`

**Real database** (`-m slow`, `backend/tests/test_sync_db.py`; written with the Postgres store, run once
a database exists). They read `OVRA_TEST_DATABASE_URL`, refuse any host but localhost, and **fail**
rather than skip when it is missing. They cannot be ticked until they have really run.
- [ ] DB1 `::test_requests_run_as_authenticated_with_the_users_id`, and the next transaction on that connection starts clean
- [ ] DB2 `::test_another_users_id_or_parent_is_refused` and the other user's row is unchanged
- [ ] DB3 `::test_replaying_same_batch_creates_no_duplicates_in_postgres` (R5)
- [ ] DB4 `::test_two_simultaneous_batches_keep_the_later_edit` (R5)
- [ ] DB5 `::test_weight_and_microseconds_round_trip`
- [ ] DB6 `::test_a_refused_row_does_not_undo_the_others`

## Out of scope
- The phone's queue, retries and restart (`SyncQueueTests` in R5) → `live-workout-logger`.
- **Downloading** training data to a new or second phone → a later `workout-pull`. Until it exists the
  server is a backup the app can't restore from.
- Syncing templates, `profiles` and `exercise_settings`, and checking ProgressionRule JSON → a later
  `template-and-settings-sync`. It must ship before the logger syncs a workout started from a template.
- Sign in with Apple and real token checks → `sign-in-with-apple` (wave 4).
- `supabase/config.toml`, running or hosting a database, deploying the backend (a deployed copy must
  include the library JSON).
- Permanently removing tombstones → `delete-and-export`.

## How QA verifies it on the simulator
None: no screens. Verified by commands, with output pasted in the PR:
1. `make test-backend` with the new tests and no feature code: they fail (red run).
2. `make test-backend` after: exit 0, each AC test listed as passed. Existing tests unchanged.
3. `make lint-backend`, `make pr-tier` (Tier 3), `git diff --stat` against the base (only files in scope).
4. The PR states plainly that DB1–DB6 have **not** run, unless a database exists by then.

## Open questions
None block either PR. Defaults chosen while building part (b), which Ishar may overrule:
- If a table refuses a value the service let through, that record is `invalid` with no `field`, the
  rest are stored, and the server logs the error code. It means the two sets of checks have drifted.
- Any database error that isn't clearly about one row (missing grants, a user who isn't in
  `auth.users`, a deadlock) answers `503`. The phone keeps everything; it never gives up on a record
  because the server is set up wrongly.
- "This id is another user's" is recognised from Postgres's error code and its English wording. In
  another language it would answer `503`, not lose anything.
- Every query also filters by user, on top of row-level security.
- A `DATABASE_URL` switches the store on; without one the endpoint still answers `503`. The login in
  it must be allowed to become `authenticated`, as Supabase's `postgres` login is.
- DB1–DB6 have never run, because this Mac has no database. **Don't set `DATABASE_URL` for real logs
  until they and `training-schema`'s D1–D9 have passed.**

Defaults chosen while building part (a), which Ishar may overrule:
- A rejection for a field name the contract doesn't have (such as `user_id`) has no `field`. The
  name is the sender's own text, and answers and logs never repeat that.
- A blank setting counts as unset, for every backend setting. Otherwise a freshly copied example env
  file, with its empty `OVRA_DEV_USER_ID=`, would stop the server from starting.
- `OVRA_ENV` accepts only `development` and `production`; anything else stops the server.
- "Used in a stored workout" counts deleted workouts and deleted workout exercises too, because a
  later edit can restore them.
- A record that repeats a JSON key is `invalid`; a request that repeats a list is `422`.
- JSON nested thousands of levels deep is refused as a whole (`422`). The app can't produce it.
- Zone names are case-sensitive and must be exact IANA names, so every server agrees.

Answered by Ishar on 2026-12-21, each as recommended (recorded in docs/DECISIONS.md):
1. "Exercises" covers both the exercises inside a workout and the lifter's custom exercises.
2. A workout whose template the server doesn't have is rejected with `retry` and stays on the phone.
   Template sync ships before the logger.
3. `updated_at` may be up to 24 hours ahead of the server; beyond that, `clock_ahead` with `retry`.
4. `tzdata` is added as a dependency.
5. `load_type` and `is_unilateral` lock once a custom exercise is used in a stored workout. OvraCore
   needs the matching rule before the edit screen is built (WT2's area, not this feature).
6. Two PRs, both tier 3:
   - **(a)** `feat/workout-sync`: auth stub, request shapes, merge rule, checks and endpoint, with every
     fast test except AC25. The endpoint answers `503` until a store exists.
   - **(b)** `feat/workout-sync-store`: the Postgres store and per-user transaction, AC25 and DB1–DB6.
