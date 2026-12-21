# Training data model (contract)

The shapes of training data, shared by OvraCore (Swift), the backend (Python) and Supabase.
Worktrees 2 and 3 of wave 1 build against this file, so changes after it is merged need a new version entry at
the bottom and a bump of `OvraCore.version`. Field names are `snake_case` in JSON and SQL,
`camelCase` in Swift.

Status: **agreed 2026-12-20** (all questions answered by Ishar).

## Rules for every record
- **IDs** are UUIDs generated on the phone (lowercase strings), so offline logs sync without
  duplicates (R5). Library exercises use a stable slug instead (`barbell_bench_press`).
- **Every user record** has `user_id`, `created_at`, `updated_at` and `deleted_at` (a tombstone,
  never a hard delete, so deletes sync like edits).
- **Times** are UTC ISO-8601 instants plus the IANA `time_zone` they were logged in (R2).
- **Weights are stored in kilograms** as full-precision numbers. Display units and rounding live in
  OvraCore and settings, never in stored data (R1). A logged weight is shown as it was entered; it is
  rounded to the lifter's step only when shown in the other unit, and suggestions always land on a
  loadable weight. Halfway values round down to the lighter load (decided 2026-12-20).
- **Derived numbers are never stored as truth.** Estimated 1RM, PRs, volume and next-session
  suggestions are computed by OvraCore from the sets. (A cache is fine; the sets are the source.)

## Exercise
| Field | Type | Notes |
|---|---|---|
| `id` | slug or UUID | slug for library exercises, UUID for custom ones |
| `name` | text | |
| `primary_muscles` | [Muscle] | at least one |
| `secondary_muscles` | [Muscle] | may be empty |
| `equipment` | Equipment | |
| `movement_pattern` | Pattern | |
| `load_type` | `external` · `bodyweight` | `bodyweight` for pull-ups, dips, push-ups and their assisted machines |
| `is_unilateral` | bool | one arm or leg at a time; each side is logged as its own set |
| `is_custom` | bool | |
| `based_on_exercise_id` | slug? | custom only, and always a library slug; counts toward the same muscles; history stays separate |

Exercise holds only what describes the lift. A lifter's own rest times and progression rule for any
exercise, library or custom, live in **ExerciseSettings** (0.2.0). Library exercises are not user
records; custom exercises are, so they also carry `user_id`, `created_at`, `updated_at`, `deleted_at`.

**Muscle:** chest, front_delts, side_delts, rear_delts, triceps, biceps, forearms, lats, upper_back,
traps, lower_back, abs, obliques, quads, hamstrings, glutes, adductors, abductors, calves.
**Equipment:** barbell, dumbbell, machine, cable, smith_machine, bodyweight, kettlebell, band, other.
**Pattern:** squat, hinge, lunge, horizontal_push, vertical_push, horizontal_pull, vertical_pull,
isolation, carry, core.

## ExerciseSettings
One user's own settings for one exercise. A user record: one row per (`user_id`, `exercise_id`).
A missing row, or a null field, means the user's default from User training settings.

| Field | Type | Notes |
|---|---|---|
| `user_id` | UUID | |
| `exercise_id` | slug or UUID | a library slug or one of this user's custom exercises |
| `rest_seconds` | int? | null = user's default rest; 0 = no timer (supersets) |
| `switch_rest_seconds` | int? | unilateral exercises only: short rest after the first side, before the second; null = user's default switch rest (45 s unless changed). The full rest timer starts once both sides are ticked |
| `progression_rule` | ProgressionRule? | null = user's default rule |
| `created_at`, `updated_at`, `deleted_at` | instant, instant, instant? | as every user record; `deleted_at` resets the exercise to the user's defaults |

## ProgressionRule
| Field | Type | Default |
|---|---|---|
| `rep_min`, `rep_max` | int | 5, 8 |
| `effort` | `failure` · `rir` (+ `rir_target` 0–4) · `failure_or_rir` | `failure_or_rir`, target 1 |
| `add_weight_at_reps` | int | 9: first working set reaching this many reps triggers a suggested increase |
| `step` | Step | barbell: plates, 2.5 lb a side · dumbbell: next size · machine/cable: 5 lb total |

**Step** is one of `per_side {value, unit}`, `total {value, unit}`, or `next_available {sizes, unit}`.
Steps keep the unit the user chose (2.5 **lb**), so a lb lifter never gets 227.6 lb (R1). Switching
the display unit offers to convert the lifter's steps to the new unit.

**Stored as JSON.** A ProgressionRule is one JSON value per exercise (and in user settings), with the
step inside it. The server stores and syncs it without reading it; OvraCore validates it. Step JSON
is flat with a `kind`:
```json
{"kind": "per_side", "value": 2.5, "unit": "lb"}
{"kind": "total", "value": 5, "unit": "lb"}
{"kind": "next_available", "sizes": [5, 10, 15, 20], "unit": "lb"}
```
`value` and every size are finite and > 0; `sizes` is non-empty; `unit` is `kg` or `lb`.

## Template
| Field | Type | Notes |
|---|---|---|
| `id`, `name`, `notes` | | Push, Pull, Legs ship as starter templates |
| `exercises` | [TemplateExercise] | ordered |

**TemplateExercise:** `exercise_id`, `position`, `target_sets`, optional `rep_min`/`rep_max` and
`rest_seconds` overrides, `superset_group` (int?, exercises sharing a number are done back to back).

## Workout
| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `template_id` | UUID? | null for an empty workout |
| `started_at`, `ended_at` | instant | `ended_at` null while in progress |
| `time_zone` | IANA | |
| `notes` | text | |
| `exercises` | [WorkoutExercise] | ordered |

**WorkoutExercise:** `id`, `exercise_id`, `position`, `superset_group`, `notes`, `sets`.

## Set
| Field | Type | Notes |
|---|---|---|
| `id` | UUID | |
| `position` | int | order within the exercise; on unilateral exercises the left and right sets of one round share a position |
| `kind` | `warmup` · `working` | drop and failure tags come in Phase 2 |
| `entered_unit` | `kg` · `lb` · null | the unit the weight was typed in; display only (null = unknown, shown rounded to the step) |
| `weight_kg` | number? | `external`: the load on the bar or machine. `bodyweight`: added weight only, so 0 = bodyweight, +9.07 = a 20 lb belt, and **negative = assistance** (−18.14 = 40 lb assisted) |
| `reps` | int | |
| `rir` | int? | 0–4 (4 means 4+); null = not logged |
| `side` | `left` · `right` · null | required on unilateral exercises, null otherwise |
| `completed_at` | instant? | set when ticked done; starts the rest timer |

PRs and estimated 1RM use only `working` sets with 1–10 reps (Epley by default).
**Bodyweight exercises** use effective load = latest weigh-in on or before the workout + `weight_kg`
(so assistance counts as negative). Progress on an assisted pull-up shows as the assistance going down,
then added weight going up, on one continuous line. With no weigh-in yet, PRs use reps only.

## User training settings
`display_units` (kg/lb) · `default_rest_seconds` · `default_switch_rest_seconds` · `default_progression_rule` · `e1rm_formula`
(epley/brzycki) · `available_dumbbells` (for `next_available` steps).

## Open questions
1. ✅ **Bodyweight exercises:** log added weight only (0 = bodyweight); assistance is negative weight;
   effective load uses the latest weigh-in (decided 2026-12-20).
2. ✅ **One-arm/one-leg exercises:** each side is its own set (left and right share a position);
   progression, PRs and 1RM are tracked per side (decided 2026-12-20). Logger shows each round as a
   split row (left half, right half, each with its own tick); a 45 s switch rest runs between sides
   and the full rest after both; a flag shows when one side falls behind.
3. ✅ **Changing a workout that came from a template:** at the end of the workout, if it differs from
   its template, Ovra asks "Update the template too?" (yes / no). The template never changes silently.
4. ✅ **Per-user settings on library exercises:** library exercises are shared, so a lifter's own rest
   times and progression rule live in ExerciseSettings, one row per user and exercise, for library and
   custom exercises alike. Exercise keeps only descriptive fields (decided 2026-12-20).
5. ✅ **Timed and distance lifts:** none in Phase 1. Set records reps only, so planks and carries are
   left out of the library and `carry` is unused for now (decided 2026-12-20).

## Versions
- 0.1.0 · 2026-12-20 · first version: bodyweight load with negative assistance, per-side sets with switch rest, template update prompt
- 0.1.1 · 2026-12-20 · Step JSON shape (flat, with `kind`); ProgressionRule stored as one JSON value; `Set.entered_unit`; display rounding rules
- 0.2.0 · 2026-12-21 · ExerciseSettings holds per-user rest, switch rest and progression rule for any exercise; Exercise is descriptive only; `based_on_exercise_id` is always a library slug; no timed or distance lifts in Phase 1
