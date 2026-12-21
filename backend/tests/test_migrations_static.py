"""Guards for every file in supabase/migrations/, present and future, with no database.

docs/features/training-schema.md AC1-AC12. The migrations are replayed in file-name order into a
model of the final schema (tests/sql_schema.py). The fixtures fail when there are no files or no
tables, so no check can pass on nothing.
"""

from pathlib import Path

import pytest
import sql_schema as s

ROOT = Path(__file__).resolve().parents[2]
MIGRATIONS = ROOT / "supabase" / "migrations"
WORKFLOW = ROOT / ".github" / "workflows" / "backend.yml"

# The one table whose rows are part of another record (a template) and are replaced with it.
DELETABLE = frozenset({"public.template_exercises"})


@pytest.fixture(scope="module")
def files() -> list[tuple[str, str]]:
    found = s.load_migrations(MIGRATIONS)
    assert found, f"no .sql files in {MIGRATIONS}"
    return found


@pytest.fixture(scope="module")
def schema(files) -> s.Schema:
    built = s.build_schema(files)
    assert built.tables, "the migrations create no tables"
    return built


def test_every_migration_parses_as_postgres(files):
    assert s.syntax_problems(s.build_schema(files)) == []


def test_migration_filenames_are_timestamped_and_unique(files):
    assert s.filename_problems([name for name, _ in files]) == []


def test_only_known_statement_kinds_are_used(schema):
    assert s.statement_problems(schema) == []


def test_every_table_enables_rls_in_the_file_that_creates_it(schema):
    assert s.rls_problems(schema) == []


def test_every_table_has_owner_only_policies(schema):
    assert s.policy_problems(schema) == []


def test_only_template_exercises_rows_can_be_deleted(schema):
    assert s.delete_problems(schema, deletable=DELETABLE) == []
    assert DELETABLE <= set(schema.tables)


def test_grants_are_explicit_and_anon_gets_nothing(schema):
    assert s.grant_problems(schema, deletable=DELETABLE) == []


def test_every_table_is_owned_by_a_user(schema):
    assert s.owner_problems(schema) == []


def test_children_cannot_point_at_another_users_parent(schema):
    assert s.child_key_problems(schema) == []


def test_the_database_fills_in_nothing(schema):
    assert s.default_problems(schema) == []


def test_owner_and_foreign_keys_are_indexed(schema):
    assert s.index_problems(schema) == []


def test_ci_runs_when_migrations_or_the_contract_change():
    paths = [line for line in WORKFLOW.read_text().splitlines() if "paths:" in line]
    assert len(paths) == 1
    assert '"supabase/**"' in paths[0]
    assert '"docs/contracts/**"' in paths[0]
