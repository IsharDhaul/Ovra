"""The training tables against docs/contracts/training-model.md, with no database.

docs/features/training-schema.md AC13-AC18, AC22, AC24-AC26. Field names and the Muscle,
Equipment and Pattern lists are read from the contract file; types and nullability are the
spec's tables. The contract loader refuses any version but the one these tables were built
for (AC19).
"""

import re
from pathlib import Path

import pytest
import sql_schema as s

ROOT = Path(__file__).resolve().parents[2]
MIGRATIONS = ROOT / "supabase" / "migrations"
CONTRACT = ROOT / "docs" / "contracts" / "training-model.md"

OWNER = {"user_id": ("uuid", True)}
STAMPS = {"created_at": ("timestamptz", True), "updated_at": ("timestamptz", True)}
RECORD = {**STAMPS, "deleted_at": ("timestamptz", False)}

# table -> column -> (type, not null). From the tables in docs/features/training-schema.md.
EXPECTED = {
    "public.profiles": {
        **OWNER,
        "display_units": ("text", False),
        "default_rest_seconds": ("integer", False),
        "default_switch_rest_seconds": ("integer", False),
        "default_progression_rule": ("jsonb", False),
        "e1rm_formula": ("text", False),
        "available_dumbbells": ("jsonb", False),
        **STAMPS,
    },
    "public.exercises": {
        "id": ("uuid", True),
        **OWNER,
        "is_custom": ("boolean", True),
        "name": ("text", True),
        "primary_muscles": ("text[]", True),
        "secondary_muscles": ("text[]", True),
        "equipment": ("text", True),
        "movement_pattern": ("text", True),
        "load_type": ("text", True),
        "is_unilateral": ("boolean", True),
        "based_on_exercise_id": ("text", False),
        **RECORD,
    },
    "public.exercise_settings": {
        **OWNER,
        "exercise_id": ("text", True),
        "rest_seconds": ("integer", False),
        "switch_rest_seconds": ("integer", False),
        "progression_rule": ("jsonb", False),
        **RECORD,
    },
    "public.templates": {
        "id": ("uuid", True),
        **OWNER,
        "name": ("text", True),
        "notes": ("text", True),
        **RECORD,
    },
    "public.template_exercises": {
        "template_id": ("uuid", True),
        **OWNER,
        "position": ("integer", True),
        "exercise_id": ("text", True),
        "target_sets": ("integer", True),
        "rep_min": ("integer", False),
        "rep_max": ("integer", False),
        "rest_seconds": ("integer", False),
        "superset_group": ("integer", False),
    },
    "public.workouts": {
        "id": ("uuid", True),
        **OWNER,
        "template_id": ("uuid", False),
        "started_at": ("timestamptz", True),
        "ended_at": ("timestamptz", False),
        "time_zone": ("text", True),
        "notes": ("text", True),
        **RECORD,
    },
    "public.workout_exercises": {
        "id": ("uuid", True),
        **OWNER,
        "workout_id": ("uuid", True),
        "exercise_id": ("text", True),
        "position": ("integer", True),
        "superset_group": ("integer", False),
        "notes": ("text", True),
        **RECORD,
    },
    "public.sets": {
        "id": ("uuid", True),
        **OWNER,
        "workout_exercise_id": ("uuid", True),
        "position": ("integer", True),
        "kind": ("text", True),
        "entered_unit": ("text", False),
        "weight_kg": ("double precision", False),
        "reps": ("integer", True),
        "rir": ("integer", False),
        "side": ("text", False),
        "completed_at": ("timestamptz", False),
        **RECORD,
    },
}

# contract entity -> (table, columns that are storage rather than contract fields)
ENTITIES = {
    "User training settings": ("public.profiles", {*OWNER, *STAMPS}),
    "Exercise": ("public.exercises", {*OWNER, *RECORD}),
    "ExerciseSettings": ("public.exercise_settings", {*OWNER, *RECORD}),
    "Template": ("public.templates", {*OWNER, *RECORD}),
    "TemplateExercise": ("public.template_exercises", {*OWNER, "template_id"}),
    "Workout": ("public.workouts", {*OWNER, *RECORD}),
    "WorkoutExercise": ("public.workout_exercises", {*OWNER, *RECORD, "workout_id"}),
    "Set": ("public.sets", {*OWNER, *RECORD, "workout_exercise_id"}),
}
# Contract fields that are lists of child records, stored as the child tables.
NESTED = {("Template", "exercises"), ("Workout", "exercises"), ("WorkoutExercise", "sets")}

# constraint -> allowed values. The three long lists come from the contract file instead.
SMALL_LISTS = {
    ("public.exercises", "exercises_load_type_known"): {"external", "bodyweight"},
    ("public.sets", "sets_kind_known"): {"warmup", "working"},
    ("public.sets", "sets_side_known"): {"left", "right"},
    ("public.sets", "sets_entered_unit_known"): {"kg", "lb"},
    ("public.profiles", "profiles_display_units_known"): {"kg", "lb"},
    ("public.profiles", "profiles_e1rm_formula_known"): {"epley", "brzycki"},
}
CONTRACT_LISTS = {
    ("public.exercises", "exercises_primary_muscles_known"): "Muscle",
    ("public.exercises", "exercises_secondary_muscles_known"): "Muscle",
    ("public.exercises", "exercises_equipment_known"): "Equipment",
    ("public.exercises", "exercises_movement_pattern_known"): "Pattern",
}
OTHER_CONSTRAINTS = {
    "public.profiles": {
        "profiles_default_rest_seconds_range",
        "profiles_default_switch_rest_seconds_range",
        "profiles_default_progression_rule_object",
        "profiles_available_dumbbells_object",
    },
    "public.exercises": {
        "exercises_is_custom",
        "exercises_name_not_empty",
        "exercises_primary_muscles_not_empty",
        "exercises_primary_muscles_one_dimension",
        "exercises_secondary_muscles_one_dimension",
        "exercises_based_on_exercise_id_format",
    },
    "public.exercise_settings": {
        "exercise_settings_exercise_id_format",
        "exercise_settings_rest_seconds_range",
        "exercise_settings_switch_rest_seconds_range",
        "exercise_settings_progression_rule_object",
    },
    "public.templates": {"templates_name_not_empty"},
    "public.template_exercises": {
        "template_exercises_position_range",
        "template_exercises_exercise_id_format",
        "template_exercises_target_sets_range",
        "template_exercises_rep_range",
        "template_exercises_rest_seconds_range",
    },
    "public.workouts": {"workouts_ended_after_started", "workouts_time_zone_not_empty"},
    "public.workout_exercises": {
        "workout_exercises_position_range",
        "workout_exercises_exercise_id_format",
    },
    "public.sets": {
        "sets_position_range",
        "sets_weight_kg_finite",
        "sets_reps_range",
        "sets_rir_range",
    },
}


@pytest.fixture(scope="module")
def schema() -> s.Schema:
    files = s.load_migrations(MIGRATIONS)
    assert files, f"no .sql files in {MIGRATIONS}"
    built = s.build_schema(files)
    assert built.tables, "the migrations create no tables"
    return built


@pytest.fixture(scope="module")
def contract() -> s.Contract:
    return s.load_contract(CONTRACT.read_text())


def test_columns_match_the_contract_fields(schema, contract):
    assert set(schema.tables) == set(EXPECTED)
    assert len(EXPECTED) == 8
    for entity, (table, storage) in ENTITIES.items():
        fields = {f for f in contract.fields[entity] if (entity, f) not in NESTED}
        columns = set(schema.tables[table].columns)
        assert fields, f"no fields read from the contract for {entity}"
        assert fields - columns == set(), f"{table} lacks contract fields of {entity}"
        assert columns - fields - storage == set(), f"{table} has columns the contract lacks"


def test_column_types_and_nullability_match_the_spec(schema):
    for table, expected in EXPECTED.items():
        actual = {c.name: (c.type, c.not_null) for c in schema.tables[table].columns.values()}
        assert actual == expected, table


def test_allowed_values_match_the_contract_lists(schema, contract):
    for (table, constraint), name in CONTRACT_LISTS.items():
        allowed = s.string_literals(schema.tables[table].checks[constraint])
        assert allowed == set(contract.lists[name]), constraint
    for (table, constraint), values in SMALL_LISTS.items():
        assert s.string_literals(schema.tables[table].checks[constraint]) == values, constraint
    assert schema.tables["public.sets"].checks["sets_rir_range"] == "rir BETWEEN 0 AND 4"


def test_record_tables_have_timestamps_and_a_tombstone(schema):
    without_tombstone = {"public.profiles": set(STAMPS), "public.template_exercises": set()}
    for name, table in schema.tables.items():
        stamps = set(table.columns) & set(RECORD)
        assert stamps == without_tombstone.get(name, set(RECORD)), name
        for column in stamps:
            assert (table.columns[column].type, table.columns[column].not_null) == RECORD[column]


def test_weight_is_stored_only_as_full_precision_kilograms(schema):
    assert schema.tables["public.sets"].columns["weight_kg"].type == "double precision"
    pounds = re.compile(r"(^|_)(lb|lbs|pound|pounds)(_|$)")
    named_in_pounds = [
        f"{table.name}.{column}"
        for table in schema.tables.values()
        for column in table.columns
        if pounds.search(column)
    ]
    assert named_in_pounds == []


def test_named_constraints_exist(schema):
    expected = {table: set(names) for table, names in OTHER_CONSTRAINTS.items()}
    for table, constraint in [*SMALL_LISTS, *CONTRACT_LISTS]:
        expected[table].add(constraint)
    for table, names in expected.items():
        assert set(schema.tables[table].checks) == names, table


# Every CHECK as Postgres's parser prints it. The four long enumeration checks are built from
# the contract's lists inside the test, so all checks are pinned, operator included.
# A static test can't run a constraint, so it pins the reviewed wording instead: loosening
# `reps >= 0` to `reps >= -5` fails here. Behaviour is proven by D7 once a database exists.
SLUG_OR_UUID = (
    "exercise_id ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' "
    "OR exercise_id ~ '^[a-z][a-z0-9_]*$'"
)
REVIEWED_CHECKS = {
    "profiles_display_units_known": "display_units IN ('kg', 'lb')",
    "profiles_e1rm_formula_known": "e1rm_formula IN ('epley', 'brzycki')",
    "profiles_default_rest_seconds_range": "default_rest_seconds >= 0",
    "profiles_default_switch_rest_seconds_range": "default_switch_rest_seconds >= 0",
    "profiles_default_progression_rule_object": "jsonb_typeof(default_progression_rule) = 'object'",
    "profiles_available_dumbbells_object": "jsonb_typeof(available_dumbbells) = 'object'",
    "exercises_is_custom": "is_custom",
    "exercises_name_not_empty": "btrim(name) <> ''",
    "exercises_primary_muscles_not_empty": "cardinality(primary_muscles) >= 1",
    "exercises_primary_muscles_one_dimension": "array_ndims(primary_muscles) = 1",
    "exercises_secondary_muscles_one_dimension": "cardinality(secondary_muscles) = 0 OR "
    "array_ndims(secondary_muscles) = 1",
    "exercises_load_type_known": "load_type IN ('external', 'bodyweight')",
    "exercises_based_on_exercise_id_format": "based_on_exercise_id ~ '^[a-z][a-z0-9_]*$'",
    "exercise_settings_exercise_id_format": SLUG_OR_UUID,
    "exercise_settings_rest_seconds_range": "rest_seconds >= 0",
    "exercise_settings_switch_rest_seconds_range": "switch_rest_seconds >= 0",
    "exercise_settings_progression_rule_object": "jsonb_typeof(progression_rule) = 'object'",
    "templates_name_not_empty": "btrim(name) <> ''",
    "template_exercises_position_range": "position >= 0",
    "template_exercises_exercise_id_format": SLUG_OR_UUID,
    "template_exercises_target_sets_range": "target_sets >= 1",
    "template_exercises_rep_range": "rep_min >= 1 AND rep_max >= 1 AND rep_min <= rep_max",
    "template_exercises_rest_seconds_range": "rest_seconds >= 0",
    "workouts_ended_after_started": "ended_at >= started_at",
    "workouts_time_zone_not_empty": "btrim(time_zone) <> ''",
    "workout_exercises_position_range": "position >= 0",
    "workout_exercises_exercise_id_format": SLUG_OR_UUID,
    "sets_position_range": "position >= 0",
    "sets_kind_known": "kind IN ('warmup', 'working')",
    "sets_entered_unit_known": "entered_unit IN ('kg', 'lb')",
    "sets_weight_kg_finite": "weight_kg NOT IN ('NaN', 'Infinity', '-Infinity')",
    "sets_reps_range": "reps >= 0",
    "sets_rir_range": "rir BETWEEN 0 AND 4",
    "sets_side_known": "side IN ('left', 'right')",
}


def test_checks_are_worded_as_reviewed(schema, contract):
    def quoted(name: str) -> str:
        return ", ".join(f"'{value}'" for value in contract.lists[name])

    reviewed = {
        **REVIEWED_CHECKS,
        "exercises_primary_muscles_known": f"primary_muscles <@ ARRAY[{quoted('Muscle')}]",
        "exercises_secondary_muscles_known": f"secondary_muscles <@ ARRAY[{quoted('Muscle')}]",
        "exercises_equipment_known": f"equipment IN ({quoted('Equipment')})",
        "exercises_movement_pattern_known": f"movement_pattern IN ({quoted('Pattern')})",
    }
    actual = {
        name: " ".join(expression.split())
        for table in schema.tables.values()
        for name, expression in table.checks.items()
    }
    assert actual == reviewed


# Contract 0.2.0 (AC24-AC26).


def test_exercises_holds_only_custom_exercises(schema):
    table = schema.tables["public.exercises"]
    assert table.columns["id"].type == "uuid"
    assert table.primary_key == ("id",)
    assert table.columns["is_custom"].not_null
    assert table.checks["exercises_is_custom"] == "is_custom"
    definition = [
        "name",
        "primary_muscles",
        "secondary_muscles",
        "equipment",
        "movement_pattern",
        "load_type",
        "is_unilateral",
    ]
    assert [c for c in definition if not table.columns[c].not_null] == []
    assert not table.columns["based_on_exercise_id"].not_null
    slug_only = "based_on_exercise_id ~ '^[a-z][a-z0-9_]*$'"
    assert table.checks["exercises_based_on_exercise_id_format"] == slug_only
    settings = {"rest_seconds", "switch_rest_seconds", "progression_rule"}
    assert settings & set(table.columns) == set()


def test_exercise_settings_is_one_row_per_user_and_exercise(schema):
    table = schema.tables["public.exercise_settings"]
    assert table.primary_key == ("user_id", "exercise_id")
    assert "id" not in table.columns
    assert table.columns["exercise_id"].type == "text"
    formats = {
        " ".join(schema.tables[name].checks[check].split())
        for name, check in [
            ("public.exercise_settings", "exercise_settings_exercise_id_format"),
            ("public.template_exercises", "template_exercises_exercise_id_format"),
            ("public.workout_exercises", "workout_exercises_exercise_id_format"),
        ]
    }
    assert formats == {SLUG_OR_UUID}
    assert [key.ref_table for key in table.foreign_keys] == ["auth.users"]


def test_muscle_arrays_are_one_dimensional(schema):
    checks = schema.tables["public.exercises"].checks
    assert checks["exercises_primary_muscles_not_empty"] == "cardinality(primary_muscles) >= 1"
    assert checks["exercises_primary_muscles_one_dimension"] == "array_ndims(primary_muscles) = 1"
    assert " ".join(checks["exercises_secondary_muscles_one_dimension"].split()) == (
        "cardinality(secondary_muscles) = 0 OR array_ndims(secondary_muscles) = 1"
    )


# AC27: the keys the spec's tables name. A table that lost its primary key would let a replayed
# offline sync insert the same row twice (R5); a child key aimed at the wrong parent would still
# carry user_id and so pass the general child-key guard.
PRIMARY_KEYS = {
    "public.profiles": ("user_id",),
    "public.exercises": ("id",),
    "public.exercise_settings": ("user_id", "exercise_id"),
    "public.templates": ("id",),
    "public.template_exercises": ("template_id", "position"),
    "public.workouts": ("id",),
    "public.workout_exercises": ("id",),
    "public.sets": ("id",),
}
OWNER_KEY = s.ForeignKey(("user_id",), "auth.users", ("id",), "cascade")
PARENT_KEYS = {
    "public.template_exercises": s.ForeignKey(
        ("template_id", "user_id"), "public.templates", ("id", "user_id"), "cascade"
    ),
    "public.workouts": s.ForeignKey(
        ("template_id", "user_id"), "public.templates", ("id", "user_id"), "no action"
    ),
    "public.workout_exercises": s.ForeignKey(
        ("workout_id", "user_id"), "public.workouts", ("id", "user_id"), "cascade"
    ),
    "public.sets": s.ForeignKey(
        ("workout_exercise_id", "user_id"), "public.workout_exercises", ("id", "user_id"), "cascade"
    ),
}


def test_keys_are_as_the_spec_names_them(schema):
    assert {name: table.primary_key for name, table in schema.tables.items()} == PRIMARY_KEYS
    for name, table in schema.tables.items():
        expected = [OWNER_KEY, *([PARENT_KEYS[name]] if name in PARENT_KEYS else [])]
        assert sorted(table.foreign_keys, key=repr) == sorted(expected, key=repr), name
