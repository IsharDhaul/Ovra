"""The migration checker catches what it claims to.

docs/features/training-schema.md AC19-AC21 and AC23.

Each test feeds small SQL written here to the same check functions that guard the real
migrations, so a green run of those guards means something.
"""

from pathlib import Path

import pytest
import sql_schema as s

CONTRACT = Path(__file__).resolve().parents[2] / "docs" / "contracts" / "training-model.md"

GOOD = """
create table public.notes (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  body text not null
);
create index notes_user_id_idx on public.notes (user_id);
alter table public.notes enable row level security;
create policy notes_select_own on public.notes
  for select to authenticated using ((select auth.uid()) = user_id);
create policy notes_insert_own on public.notes
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy notes_update_own on public.notes
  for update to authenticated
  using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
revoke all on table public.notes from anon, authenticated;
grant select, insert, update on table public.notes to authenticated;
"""

SELECT_POLICY = "for select to authenticated using ((select auth.uid()) = user_id)"
INSERT_POLICY = "for insert to authenticated with check ((select auth.uid()) = user_id)"


def schema(*files: str) -> s.Schema:
    return s.build_schema([(f"2026010100000{i}_f{i}.sql", sql) for i, sql in enumerate(files)])


def changed(old: str, new: str) -> s.Schema:
    assert old in GOOD
    return schema(GOOD.replace(old, new))


def every_problem(built: s.Schema) -> list[str]:
    return [
        *s.syntax_problems(built),
        *s.statement_problems(built),
        *s.rls_problems(built),
        *s.policy_problems(built),
        *s.delete_problems(built),
        *s.grant_problems(built),
        *s.owner_problems(built),
        *s.child_key_problems(built),
        *s.default_problems(built),
        *s.index_problems(built),
    ]


def test_checker_accepts_a_correct_owner_only_table():
    built = schema(GOOD)
    assert list(built.tables) == ["public.notes"]
    assert every_problem(built) == []


def test_checker_flags_a_syntax_error():
    problems = s.syntax_problems(schema("create tabel public.notes (id uuid);"))
    assert len(problems) == 1
    assert "20260101000000_f0.sql" in problems[0]


def test_checker_flags_an_unknown_statement_kind():
    built = schema(GOOD + "create view public.all_notes as select * from public.notes;")
    problems = s.statement_problems(built)
    assert len(problems) == 1
    assert "ViewStmt" in problems[0]


def test_checker_flags_a_table_without_rls():
    built = changed("alter table public.notes enable row level security;", "")
    assert s.rls_problems(built) != []


def test_checker_flags_rls_disabled_by_a_later_file():
    built = schema(GOOD, "alter table public.notes disable row level security;")
    assert s.rls_problems(built) != []
    assert s.statement_problems(built) != []


def test_checker_flags_a_policy_that_is_always_true():
    built = changed(SELECT_POLICY, "for select to authenticated using (true)")
    assert s.policy_problems(built) != []


@pytest.mark.parametrize("roles", ["to anon", "to authenticated, anon", "to public", ""])
def test_checker_flags_a_policy_for_anon_or_no_role(roles):
    built = changed(SELECT_POLICY, f"for select {roles} using ((select auth.uid()) = user_id)")
    assert s.policy_problems(built) != []


@pytest.mark.parametrize(
    "expression",
    [
        "(select auth.uid()) = id",
        "auth.uid() is not null",
        "(select auth.uid()) = user_id or body = ''",
    ],
)
def test_checker_flags_a_policy_on_the_wrong_column(expression):
    built = changed(SELECT_POLICY, f"for select to authenticated using ({expression})")
    assert s.policy_problems(built) != []


def test_checker_flags_an_insert_policy_without_with_check():
    built = changed(INSERT_POLICY, "for insert to authenticated")
    assert s.policy_problems(built) != []


def test_checker_flags_a_dropped_policy():
    built = schema(GOOD, "drop policy notes_update_own on public.notes;")
    assert s.policy_problems(built) != []
    assert s.statement_problems(built) != []


@pytest.mark.parametrize(
    "grant",
    [
        "grant all on table public.notes to authenticated;",
        "grant select on table public.notes to anon;",
        "grant select on table public.notes to public;",
        "grant select, insert, update, delete on table public.notes to authenticated;",
    ],
)
def test_checker_flags_grant_all(grant):
    assert s.grant_problems(schema(GOOD + grant)) != []


def test_loader_refuses_an_unknown_contract_version():
    text = CONTRACT.read_text()
    assert s.load_contract(text).version == s.SUPPORTED_CONTRACT_VERSION
    bumped = text.rstrip() + "\n- 9.9.9 · 2027-01-01 · a later version\n"
    with pytest.raises(s.ContractVersionError):
        s.load_contract(bumped)


# Found by review: ways an unsafe later migration could have slipped past the checks.

PARENT_AND_CHILD = (
    GOOD.replace("body text not null\n", "body text not null,\n  unique (id, user_id)\n")
    + """
create table public.replies (
  id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  note_id uuid not null,
  FOREIGN_KEY
);
"""
)


def child(foreign_key: str) -> s.Schema:
    return schema(PARENT_AND_CHILD.replace("FOREIGN_KEY", foreign_key))


def test_checker_accepts_a_child_key_that_carries_the_owner():
    built = child("foreign key (note_id, user_id) references public.notes (id, user_id)")
    assert s.child_key_problems(built) == []
    assert s.statement_problems(built) == []


@pytest.mark.parametrize(
    "foreign_key",
    [
        "foreign key (note_id) references public.notes (id)",
        "foreign key (note_id) references notes (id)",
        "foreign key (note_id, user_id) references notes (id, user_id)",
        "foreign key (note_id, user_id) references public.notes (user_id, id)",
        "foreign key (user_id, note_id) references public.notes (id, user_id)",
    ],
)
def test_checker_flags_a_child_key_that_could_cross_users(foreign_key):
    built = child(foreign_key)
    assert s.child_key_problems(built) + s.statement_problems(built) != []


def test_checker_flags_a_child_key_with_no_matching_unique_key_on_the_parent():
    built = schema(
        PARENT_AND_CHILD.replace(",\n  unique (id, user_id)", "").replace(
            "FOREIGN_KEY", "foreign key (note_id, user_id) references public.notes (id, user_id)"
        )
    )
    assert s.child_key_problems(built) != []


@pytest.mark.parametrize(
    "kind", ["serial", "serial2", "serial4", "serial8", "bigserial", "smallserial"]
)
def test_checker_flags_a_serial_column_as_filled_in_by_the_database(kind):
    built = changed("body text not null", f"body text not null,\n  n {kind}")
    assert s.default_problems(built) != []


def test_checker_keeps_type_modifiers_in_the_column_type():
    built = changed("body text not null", "body text not null,\n  at timestamptz(0)")
    assert built.tables["public.notes"].columns["at"].type == "timestamptz(0)"


@pytest.mark.parametrize(
    "statement",
    [
        "create index notes_live_idx on public.notes (user_id) where body <> '';",
        "create table public.more_notes () inherits (public.notes);",
        "create unlogged table public.scratch (id uuid primary key);",
        "create temporary table pg_temp.scratch (id uuid primary key);",
        "create table public.by_day (id uuid, day date) partition by range (day);",
        "create table public.one_day partition of public.notes for values in ('x');",
        "create table public.typed of public.some_type;",
        "alter table public.notes add constraint c check (body <> '') not valid;",
    ],
)
def test_checker_flags_table_and_index_forms_it_does_not_model(statement):
    assert s.statement_problems(schema(GOOD + statement)) != []


# Contract 0.2.0 revision (AC23): foreign-key options the model has no place for.

CHILD_KEY = "foreign key (note_id, user_id) references public.notes (id, user_id)"


@pytest.mark.parametrize(
    "options",
    [
        "on update cascade",
        "on update set null",
        "on update restrict",
        "on delete set null",
        "on delete set null (note_id)",
        "on delete set default",
        "on delete restrict",
        "match full",
        "deferrable",
        "deferrable initially deferred",
        "initially deferred",
    ],
)
def test_checker_flags_foreign_key_options_it_does_not_model(options):
    assert s.statement_problems(child(f"{CHILD_KEY} {options}")) != []


def test_checker_flags_foreign_key_options_on_a_column_and_in_alter_table():
    for options in ["on update cascade", "on delete set null", "match full", "deferrable"]:
        column = f"body text not null,\n  other uuid references auth.users (id) {options}"
        assert s.statement_problems(changed("body text not null", column)) != [], options
    assert s.statement_problems(changed("on delete cascade", "on delete cascade")) == []
    parent_and_child = PARENT_AND_CHILD.replace("FOREIGN_KEY", CHILD_KEY)
    later = f"alter table public.replies add constraint k {CHILD_KEY} on update cascade;"
    assert s.statement_problems(schema(parent_and_child)) == []
    assert s.statement_problems(schema(parent_and_child, later)) != []


@pytest.mark.parametrize(
    "options",
    ["", "on delete cascade", "on delete no action", "on update no action", "match simple"],
)
def test_checker_accepts_the_foreign_key_options_the_migrations_use(options):
    assert s.statement_problems(child(f"{CHILD_KEY} {options}")) == []


# AC28: a grant on some columns only is not a plain table grant, so it is reported, not modelled.
@pytest.mark.parametrize(
    "grant",
    [
        "grant all (body) on table public.notes to authenticated;",
        "grant select (body) on table public.notes to anon;",
        "revoke update (body) on table public.notes from authenticated;",
    ],
)
def test_checker_flags_a_column_level_grant(grant):
    assert s.statement_problems(schema(GOOD + grant)) != []
