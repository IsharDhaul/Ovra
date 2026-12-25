# Testing

How Ovra is tested, the bug risks we already know about, and the tests that guard each one.
Test names marked *planned* don't exist yet; the feature named beside them creates them, and
its spec lists them as acceptance criteria.

## Strategy

| Layer | Framework | Command | Speed | What belongs here |
|---|---|---|---|---|
| OvraCore | Swift Testing (`@Test`, `#expect`) | `make test-core` | seconds | Every calculation and rule: units, macros, targets, progression, 1RM, trend weight, day boundaries, barcodes, HRV, sync merge. Most tests live here. |
| App unit | Swift Testing | `make test-ios` | ~1–3 min | View models, persistence, HealthKit adapters against fakes |
| UI flows | XCUITest | `make test-ios-ui` | minutes | A handful of critical paths only (log a food, log a set, onboarding). Use only where a unit test can't prove it. |
| Backend | pytest | `make test-backend` | seconds | API, auth, sync, food-database adapters, coach structure, and static checks of `supabase/migrations/` (parsed, never run) |
| Backend + DB | pytest `-m slow` | `make test-backend-all` | slower | Queries and RLS against local Supabase (`supabase start`) |
| Exploratory | qa-ios skill | simulator | minutes | Tap through each spec's "How QA verifies" steps, screenshot every screen |

Rules:
- Tests first. A spec's acceptance criteria become failing tests before feature code; show the failure.
- Push logic down. If a view needs a number, OvraCore computes it and is tested there; the view only shows it.
- One test, one behaviour, named for the behaviour: `minorDeficitNeverExceeds300()`, `test_plan_changes_require_approval_by_default`.
- No network in fast tests. Food databases, Supabase, HealthKit, Whoop, Oura and the Anthropic API sit behind protocols with fakes. Real calls are `slow` and opt-in.
- No real people's data. Use the fixtures below.
- Deterministic time. Code takes a `Clock`/`now` and a `TimeZone`; tests pin both. Never call `Date()` or `datetime.now()` inside logic.

## Shared fixtures (`fixtures/`)

Both sides read the same JSON. Python: `backend/tests/conftest.py` fixtures `demo_lifter`, `demo_minor`, `new_user`. Swift: load from `fixtures/` with a `#filePath`-relative helper in the test target (OvraCore creates it).

| Fixture | Who | Hits |
|---|---|---|
| `demo_lifter.json` | 23-year-old intermediate male, cutting, displays lb, New York | 225 lb bench stored as 102.06 kg, a food log at 00:30, sleep across the DST change, Apple SDNN plus Whoop and Oura RMSSD on the same day, 14 weigh-ins |
| `demo_minor.json` | 17-year-old female, cutting, asks for a 600 kcal deficit, turns 18 on 2027-03-02 | Under-18 clamp, birthday edge |
| `new_user.json` | Onboarded, nothing logged, kg, Berlin, `de_DE` | Empty states, divide-by-zero, comma decimals, non-US time zone |
| `training_sync.json` | One Push session as the phone sends it (contract 0.2.0 shapes) | 225 lb bench, assisted and plain pull-ups; library exercises only (`backend/tests/sync_fakes.py` adds a custom one) |

Changing an existing fixture value is tier 3 if any test reads it; add a new fixture instead.

## Known risks and their guards

**R1 · kg/lb conversion and rounding.** Store kilograms (Double, full precision); convert only for display and input. 1 lb = 0.45359237 kg exactly. Round display to the user's plate step (2.5 lb / 1.25 kg), never the stored value. Ties round down to the lighter load. A logged set shows as entered; it rounds to the step only when shown in the other unit. Progression increments are chosen in the user's display unit, so a lb user goes 225 → 230, not 225 → 227.6.
Guards: `OvraCoreTests/UnitsTests/lbToKgToLbRoundTripsExactly()`, `displayRoundsToPlateStepWithoutChangingStoredValue()`, `progressionIncrementUsesDisplayUnit()`, `dumbbellStepGoesToNextAvailableSize()`, `demoLifterWeightsShowAs225And60()`, `loggedSetShowsWhatWasEntered()`, `loggedSetRoundsToStepAfterUnitSwitch()` (units).

**R2 · Time zones and day boundaries.** Store every event as a UTC instant plus the time zone it was logged in. A food log belongs to the local calendar day it was logged on (00:30 is the new day) unless the user moves it. Sleep counts on the wake-up day. DST days are 23 or 25 hours. Travelling doesn't move past logs.
Guards: *planned* `OvraCoreTests/DayBoundaryTests/logAfterMidnightBelongsToNewDay()`, `sleepCountsOnWakeDay()`, `sleepDurationAcrossDSTUsesElapsedTime()`, `pastLogsKeepTheirDayAfterTimeZoneChange()` (food-diary, apple-health-sync).

**R3 · Macro and calorie rounding.** Keep grams and kcal unrounded; sum first, round once for display. Show kcal from the food database, not recomputed from 4/4/9. Serving scaling multiplies the per-100 g values. "Remaining" can be negative.
Guards: *planned* `OvraCoreTests/MacroTests/dailyTotalSumsBeforeRounding()`, `servingScalesFromPer100g()`, `remainingCanGoNegative()` (food-diary, serving-editor, daily-dashboard).

**R4 · Barcode formats.** UPC-A (12 digits) is EAN-13 with a leading 0; UPC-E expands to UPC-A; validate the check digit; look up the normalized 13-digit code in both databases.
Guards: *planned* `OvraCoreTests/BarcodeTests/upcAAndEAN13NormalizeToSameKey()`, `upcEExpandsToUPCA()`, `badCheckDigitIsRejected()`; `backend/tests/test_food_lookup.py::test_lookup_tries_normalized_code` (barcode-scan).

**R5 · Duplicate or conflicting logs after offline use.** Each entry gets a client-generated UUID; the server upserts by it, so replaying the offline queue never duplicates. Edits carry `updated_at`; later edit wins per entry. Deletes are tombstones that sync like edits.
Guards: `backend/tests/test_sync.py::test_replaying_same_batch_creates_no_duplicates`, `::test_later_edit_wins`, `::test_delete_beats_older_edit`, `::test_far_future_updated_at_is_rejected`; `backend/tests/test_sync_merge.py::test_result_does_not_depend_on_arrival_order` (workout-sync, exist; they use an in-memory store). Written, slow, **not yet run** (no database): `backend/tests/test_sync_db.py::test_replaying_same_batch_creates_no_duplicates_in_postgres`, `::test_two_simultaneous_batches_keep_the_later_edit` (workout-sync-store). *Planned* `OvraCoreTests/SyncQueueTests/queueSurvivesRestartAndReplaysOnce()` (live-workout-logger).

**R6 · HealthKit permission denied or partial data.** iOS doesn't say when read access is denied; no data looks the same. Treat missing as unknown, never zero. Readiness needs 7 days of baseline before it shows a score.
Guards: *planned* `OvraTests/HealthSyncTests/deniedAccessShowsUnknownNotZero()`, `partialSleepWithoutHRVStillSyncs()`; `OvraCoreTests/ReadinessTests/noScoreBeforeSevenDaysOfBaseline()` (apple-health-sync, readiness-score).

**R7 · Mixing SDNN and RMSSD.** Separate types (`HRVSDNN`, `HRVRMSSD`) with no shared numeric protocol, separate columns, separate 28-day baselines per source. Nothing averages, converts or compares across them.
Guards: *planned* `OvraCoreTests/HRVTests/baselinesAreKeptPerMetricAndSource()`, `readinessUsesOneMetricOnly()`; `backend/tests/test_fixtures.py::test_every_hrv_reading_names_its_metric_and_source` (exists).

**R8 · Brand-new users with no data.** Every screen has an empty state. Trend weight with 0 or 1 weigh-ins, e1RM with no sets, averages over empty weeks: no crash, no NaN, no 0 shown as if measured.
Guards: *planned* `OvraCoreTests/TrendWeightTests/oneWeighInReturnsThatWeight()`, `noWeighInsReturnsNil()`; QA variant "new user" in every spec; `backend/tests/test_fixtures.py::test_new_user_has_no_logged_data` (exists).

**R9 · Under-18 rules.** Age comes from birth date on the date of the calculation (birthday edge). Deficit is clamped to 300 kcal below estimated expenditure everywhere: starting targets, adaptive targets, coach proposals. The backend enforces it again, so a modified client can't bypass it.
Guards: *planned* `OvraCoreTests/MinorDeficitRuleTests/deficitClampedTo300ForUnder18()`, `turns18OnBirthdayNotBefore()`; `backend/tests/test_targets.py::test_server_rejects_deficit_over_300_for_minor` (starting-targets, adaptive-targets).

**R10 · Units and locales.** Parse and display with the user's locale: `82,5` in `de_DE`, 12/24-hour time, first weekday. Display units come from settings, not the locale. Energy is always kcal. Use `FormatStyle` / `Measurement`, never string formatting.
Guards: *planned* `OvraCoreTests/LocaleTests/commaDecimalParsesInGerman()`, `weekStartsOnLocaleFirstWeekday()` (settings-and-units, serving-editor).

**R11 · Numbers from a model.** Coach text may only quote numbers passed to it as facts; it never calculates. Proposals always need approval.
Guards: `backend/tests/test_specialists.py::test_a_plan_change_cannot_skip_approval` (exists); *planned* `test_coach_reply_numbers_all_come_from_facts` (coach-chat).

**R12 · One user reading or changing another's data.** Every table has row-level security enabled in the migration that creates it, one owner-only policy per operation (`(select auth.uid()) = user_id`, `authenticated` only), explicit grants with nothing for `anon`, and no delete right on record tables. A child row carries `user_id` in its foreign key, so it can't hang off another user's parent. A static check proves a policy is written down, not that Postgres enforces it: the database tests must pass before the schema holds real logs.
Guards: `backend/tests/test_migrations_static.py` (every migration, present and future: `test_every_table_enables_rls_in_the_file_that_creates_it`, `test_every_table_has_owner_only_policies`, `test_only_template_exercises_rows_can_be_deleted`, `test_grants_are_explicit_and_anon_gets_nothing`, `test_children_cannot_point_at_another_users_parent`, `test_only_known_statement_kinds_are_used`); `backend/tests/test_sql_schema_checker.py` proves the checker catches each case, including foreign-key options it does not model such as `deferrable` or `on delete set null` (exist). *Planned*, slow, once a database exists: `backend/tests/test_training_schema_db.py::test_user_cannot_read_another_users_rows`, `::test_user_cannot_insert_or_move_rows_to_another_user`, `::test_anon_can_do_nothing`, `::test_child_cannot_attach_to_another_users_parent` (training-schema, D1–D9 in its spec). `backend/tests/test_sync_store_sql.py::test_every_transaction_becomes_the_user_first` (exists) checks the SQL sent; written, slow, **not yet run**: `backend/tests/test_sync_db.py::test_requests_run_as_authenticated_with_the_users_id`, `::test_another_users_id_or_parent_is_refused` (workout-sync-store).

## When a bug gets through
Follow the investigate skill: failing test first, one hypothesis at a time, fix, the test turns green, entry in docs/BUGS.md. If the bug belongs to a risk above, add the new test name under that risk here. If it's a new kind of bug, add R13.
