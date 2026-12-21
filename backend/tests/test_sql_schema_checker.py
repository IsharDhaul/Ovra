"""The migration checker catches what it claims to (docs/features/training-schema.md, AC19-AC20).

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
