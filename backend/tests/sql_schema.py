"""Test helper: read supabase/migrations/ without a database.

Parses every file with Postgres's own parser (pglast wraps libpg_query), replays the statements
in file-name order into a small model of the final schema, and offers check functions that
return a list of problems (empty means fine). Statement kinds the model does not understand are
reported rather than skipped, so nothing can change the schema behind the checks' back.

Also reads docs/contracts/training-model.md so the training tables can be compared with it.
Spec: docs/features/training-schema.md.
"""

from __future__ import annotations

import re
from collections.abc import Sequence
from dataclasses import dataclass, field
from pathlib import Path

from pglast import ast, parse_sql
from pglast.enums import AlterTableType, ConstrType, GrantTargetType, ObjectType, RoleSpecType
from pglast.parser import ParseError
from pglast.stream import RawStream

OWNER_TEST = "(SELECT auth.uid()) = user_id"
OWNER_PRIVILEGES = frozenset({"select", "insert", "update"})
APP_ROLES = frozenset({"anon", "authenticated"})
SUPPORTED_CONTRACT_VERSION = "0.2.0"

_FILENAME = re.compile(r"^(\d{14})_[a-z0-9_]+\.sql$")
_TYPE_NAMES = {
    "int2": "smallint",
    "int4": "integer",
    "int8": "bigint",
    "float4": "real",
    "float8": "double precision",
    "bool": "boolean",
}
_SERIAL_TYPES = {"smallserial", "serial", "bigserial", "serial2", "serial4", "serial8"}
_ON_DELETE = {
    "c": "cascade",
    "a": "no action",
    "r": "restrict",
    "n": "set null",
    "d": "set default",
}


@dataclass
class Column:
    name: str
    type: str
    not_null: bool = False
    has_default: bool = False
    generated: bool = False


@dataclass(frozen=True)
class ForeignKey:
    columns: tuple[str, ...]
    ref_table: str
    ref_columns: tuple[str, ...]
    on_delete: str


@dataclass(frozen=True)
class Policy:
    name: str
    command: str
    roles: tuple[str, ...]
    using: str | None
    with_check: str | None
    permissive: bool


@dataclass
class Table:
    name: str
    file: str
    columns: dict[str, Column] = field(default_factory=dict)
    primary_key: tuple[str, ...] = ()
    uniques: list[tuple[str, ...]] = field(default_factory=list)
    foreign_keys: list[ForeignKey] = field(default_factory=list)
    checks: dict[str, str] = field(default_factory=dict)
    indexes: list[tuple[str, ...]] = field(default_factory=list)
    rls_enabled: bool = False
    rls_file: str | None = None
    policies: dict[str, Policy] = field(default_factory=dict)
    granted: dict[str, set[str]] = field(default_factory=dict)
    revoked_all: set[str] = field(default_factory=set)

    def keys(self) -> list[tuple[str, ...]]:
        """Everything Postgres can use as an index on this table."""
        return [k for k in (self.primary_key, *self.uniques, *self.indexes) if k]


@dataclass
class Schema:
    tables: dict[str, Table] = field(default_factory=dict)
    syntax: list[str] = field(default_factory=list)
    statements: list[str] = field(default_factory=list)


# ---------------------------------------------------------------- reading the migrations


def load_migrations(directory: Path) -> list[tuple[str, str]]:
    """(file name, SQL text) for every .sql file, in file-name order. A missing folder is empty."""
    if not directory.is_dir():
        return []
    return [(p.name, p.read_text()) for p in sorted(directory.glob("*.sql"))]


def filename_problems(names: Sequence[str]) -> list[str]:
    problems = [
        f"{n}: name must be <14-digit timestamp>_<snake_case>.sql"
        for n in names
        if not _FILENAME.match(n)
    ]
    stamps = [m.group(1) for n in names if (m := _FILENAME.match(n))]
    problems += [
        f"timestamp {t} is used by more than one file"
        for t in sorted(set(stamps))
        if stamps.count(t) > 1
    ]
    return problems


def build_schema(files: Sequence[tuple[str, str]]) -> Schema:
    """Replay the files in file-name order. Never raises on bad SQL; problems are recorded."""
    schema = Schema()
    for name, sql in sorted(files):
        try:
            statements = parse_sql(sql)
        except ParseError as error:
            schema.syntax.append(f"{name}: {error}")
            continue
        for raw in statements:
            _apply(schema, name, raw.stmt)
    return schema


def _sql(node: ast.Node | None) -> str | None:
    return None if node is None else RawStream()(node)


def _names(nodes) -> tuple[str, ...]:
    return tuple(n.sval for n in nodes or ())


def _qualified(relation: ast.RangeVar) -> str:
    return f"{relation.schemaname or '?'}.{relation.relname}"


def _table(schema: Schema, file: str, relation: ast.RangeVar, what: str) -> Table | None:
    name = _qualified(relation)
    if relation.schemaname is None:
        schema.statements.append(f"{file}: {what} must name its table with a schema ({name})")
        return None
    table = schema.tables.get(name)
    if table is None:
        schema.statements.append(f"{file}: {what} touches {name}, which no migration creates")
    return table


def _type(type_name: ast.TypeName) -> str:
    base = type_name.names[-1].sval
    # Modifiers stay in the name: timestamptz(0) rounds, so it is not the same type.
    modifiers = (
        f"({', '.join(_sql(m) or '' for m in type_name.typmods)})" if type_name.typmods else ""
    )
    return _TYPE_NAMES.get(base, base) + modifiers + ("[]" if type_name.arrayBounds else "")


def _apply(schema: Schema, file: str, stmt: ast.Node) -> None:
    match stmt:
        case ast.CreateStmt():
            _create_table(schema, file, stmt)
        case ast.AlterTableStmt() if stmt.objtype == ObjectType.OBJECT_TABLE:
            _alter_table(schema, file, stmt)
        case ast.IndexStmt():
            if stmt.whereClause is not None:
                schema.statements.append(f"{file}: partial index {stmt.idxname} is not known")
            elif table := _table(schema, file, stmt.relation, "create index"):
                table.indexes.append(tuple(p.name or "<expression>" for p in stmt.indexParams))
        case ast.CreatePolicyStmt():
            _create_policy(schema, file, stmt)
        case ast.DropStmt() if stmt.removeType == ObjectType.OBJECT_POLICY:
            for target in stmt.objects:
                *table_name, policy = _names(target)
                schema.statements.append(f"{file}: drop policy {policy} is not allowed")
                if table := schema.tables.get(".".join(table_name)):
                    table.policies.pop(policy, None)
        case ast.GrantStmt():
            _grant(schema, file, stmt)
        case ast.CommentStmt():
            pass
        case _:
            kind = type(stmt).__name__
            schema.statements.append(f"{file}: {kind} is not a statement kind the checker knows")


def _create_table(schema: Schema, file: str, stmt: ast.CreateStmt) -> None:
    name = _qualified(stmt.relation)
    if stmt.relation.schemaname is None:
        schema.statements.append(f"{file}: create table must name its schema ({name})")
        return
    if name in schema.tables:
        schema.statements.append(f"{file}: {name} is created twice")
        return
    plain = stmt.relation.relpersistence == "p" and not (
        stmt.inhRelations or stmt.partbound or stmt.partspec or stmt.ofTypename
    )
    if not plain:
        schema.statements.append(
            f"{file}: {name} must be a plain table (not inherited, partitioned, typed, "
            "unlogged or temporary)"
        )
        return
    table = schema.tables[name] = Table(name=name, file=file)
    for element in stmt.tableElts or ():
        if isinstance(element, ast.ColumnDef):
            _add_column(schema, file, table, element)
        elif isinstance(element, ast.Constraint):
            _add_constraint(schema, file, table, element, column=None)
        else:
            schema.statements.append(f"{file}: {name} has an unsupported table element")


def _add_column(schema: Schema, file: str, table: Table, definition: ast.ColumnDef) -> None:
    kind = _type(definition.typeName)
    column = Column(name=definition.colname, type=kind, has_default=kind in _SERIAL_TYPES)
    table.columns[column.name] = column
    for constraint in definition.constraints or ():
        _add_constraint(schema, file, table, constraint, column=column)


def _add_constraint(
    schema: Schema, file: str, table: Table, constraint: ast.Constraint, column: Column | None
) -> None:
    own = (column.name,) if column else ()
    enforceable = constraint.contype in (ConstrType.CONSTR_CHECK, ConstrType.CONSTR_FOREIGN)
    unenforced = enforceable and getattr(constraint, "is_enforced", True) is False
    if constraint.skip_validation or unenforced:
        schema.statements.append(
            f"{file}: {table.name} has a constraint that is `not valid` or `not enforced`"
        )
    match constraint.contype:
        case ConstrType.CONSTR_NOTNULL if column:
            column.not_null = True
        case ConstrType.CONSTR_NULL if column:
            pass
        case ConstrType.CONSTR_DEFAULT if column:
            column.has_default = True
        case ConstrType.CONSTR_GENERATED | ConstrType.CONSTR_IDENTITY if column:
            column.generated = True
        case ConstrType.CONSTR_PRIMARY:
            table.primary_key = own or _names(constraint.keys)
            for key in table.primary_key:
                if key in table.columns:
                    table.columns[key].not_null = True
        case ConstrType.CONSTR_UNIQUE:
            table.uniques.append(own or _names(constraint.keys))
        case ConstrType.CONSTR_CHECK:
            label = constraint.conname or f"<unnamed {len(table.checks) + 1}>"
            table.checks[label] = _sql(constraint.raw_expr) or ""
        case ConstrType.CONSTR_FOREIGN:
            # The model keeps a key's columns and its on-delete action, nothing else. Any other
            # option changes what the key does (a deferred key is not checked until commit;
            # `set null` or `on update cascade` rewrites the child row), so it is reported.
            options = [
                label
                for label, modelled in (
                    ("on delete", constraint.fk_del_action in ("a", "c")),
                    ("on update", constraint.fk_upd_action == "a"),
                    ("match", constraint.fk_matchtype == "s"),
                    ("deferrable", not (constraint.deferrable or constraint.initdeferred)),
                )
                if not modelled
            ]
            if options:
                schema.statements.append(
                    f"{file}: {table.name} has a foreign key with options the checker does not "
                    f"model ({', '.join(options)}); only `on delete cascade` is known"
                )
            if constraint.pktable.schemaname is None:
                schema.statements.append(
                    f"{file}: {table.name} must name the schema of the table it references "
                    f"({constraint.pktable.relname})"
                )
            table.foreign_keys.append(
                ForeignKey(
                    columns=own or _names(constraint.fk_attrs),
                    ref_table=_qualified(constraint.pktable),
                    ref_columns=_names(constraint.pk_attrs),
                    on_delete=_ON_DELETE.get(constraint.fk_del_action, "no action"),
                )
            )
        case other:
            schema.statements.append(
                f"{file}: {table.name} uses unsupported constraint {other.name}"
            )


def _alter_table(schema: Schema, file: str, stmt: ast.AlterTableStmt) -> None:
    table = _table(schema, file, stmt.relation, "alter table")
    if table is None:
        return
    for command in stmt.cmds:
        match command.subtype:
            case AlterTableType.AT_EnableRowSecurity:
                table.rls_enabled = True
                table.rls_file = table.rls_file or file
            case AlterTableType.AT_DisableRowSecurity:
                table.rls_enabled = False
                schema.statements.append(f"{file}: disabling row level security is not allowed")
            case AlterTableType.AT_AddColumn:
                _add_column(schema, file, table, command.def_)
            case AlterTableType.AT_AddConstraint:
                _add_constraint(schema, file, table, command.def_, column=None)
            case other:
                schema.statements.append(f"{file}: alter table {other.name} is not known")


def _role(role: ast.RoleSpec) -> str:
    if role.roletype == RoleSpecType.ROLESPEC_PUBLIC:
        return "public"
    return role.rolename or role.roletype.name


def _create_policy(schema: Schema, file: str, stmt: ast.CreatePolicyStmt) -> None:
    table = _table(schema, file, stmt.table, "create policy")
    if table is None:
        return
    if stmt.policy_name in table.policies:
        schema.statements.append(f"{file}: policy {stmt.policy_name} is created twice")
    table.policies[stmt.policy_name] = Policy(
        name=stmt.policy_name,
        command=stmt.cmd_name,
        roles=tuple(_role(r) for r in stmt.roles or ()),
        using=_sql(stmt.qual),
        with_check=_sql(stmt.with_check),
        permissive=bool(stmt.permissive),
    )


def _grant(schema: Schema, file: str, stmt: ast.GrantStmt) -> None:
    plain_table_grant = (
        stmt.targtype == GrantTargetType.ACL_TARGET_OBJECT
        and stmt.objtype == ObjectType.OBJECT_TABLE
        and not stmt.grant_option
        and not any(p.cols for p in stmt.privileges or ())
    )
    if not plain_table_grant:
        schema.statements.append(f"{file}: only plain grants and revokes on named tables are known")
        return
    privileges = {p.priv_name.lower() for p in stmt.privileges or ()} or {"all"}
    for relation in stmt.objects:
        table = _table(schema, file, relation, "grant or revoke")
        if table is None:
            continue
        for role in map(_role, stmt.grantees):
            held = table.granted.setdefault(role, set())
            if stmt.is_grant:
                held |= privileges
            elif privileges == {"all"}:
                held.clear()
                table.revoked_all.add(role)
            else:
                held -= privileges


# ---------------------------------------------------------------- checks (empty list = fine)


def syntax_problems(schema: Schema) -> list[str]:
    return list(schema.syntax)


def statement_problems(schema: Schema) -> list[str]:
    return list(schema.statements)


def rls_problems(schema: Schema) -> list[str]:
    problems = []
    for table in schema.tables.values():
        if not table.rls_enabled:
            problems.append(f"{table.name}: row level security is not enabled")
        elif table.rls_file != table.file:
            problems.append(
                f"{table.name}: created in {table.file} but row level security is enabled in "
                f"{table.rls_file}; enable it in the file that creates the table"
            )
    return problems


def policy_problems(schema: Schema) -> list[str]:
    """Owner-only: select, insert and update policies, for `authenticated`, on OWNER_TEST only."""
    problems = []
    for table in schema.tables.values():
        commands = {p.command for p in table.policies.values()}
        problems += [
            f"{table.name}: no {command} policy"
            for command in ("select", "insert", "update")
            if command not in commands
        ]
        for policy in table.policies.values():
            where = f"{table.name}: policy {policy.name}"
            if policy.roles != ("authenticated",):
                roles = ", ".join(policy.roles) or "nobody named"
                problems.append(f"{where} must be `to authenticated` only (is: {roles})")
            if not policy.permissive:
                problems.append(f"{where} must be permissive")
            reads_rows = policy.command in ("select", "update", "delete", "all")
            writes_rows = policy.command in ("insert", "update", "all")
            if policy.using != (OWNER_TEST if reads_rows else None):
                problems.append(f"{where} has `using` {policy.using!r}, expected {OWNER_TEST!r}")
            if policy.with_check != (OWNER_TEST if writes_rows else None):
                problems.append(
                    f"{where} has `with check` {policy.with_check!r}, expected {OWNER_TEST!r}"
                )
    return problems


def delete_problems(schema: Schema, deletable: frozenset[str] = frozenset()) -> list[str]:
    """No hard deletes: no `for all` policy, no delete policy or grant outside `deletable`."""
    problems = []
    for table in schema.tables.values():
        for policy in table.policies.values():
            if policy.command == "all":
                problems.append(f"{table.name}: policy {policy.name} is `for all`")
            elif policy.command == "delete" and table.name not in deletable:
                problems.append(f"{table.name}: policy {policy.name} allows deleting rows")
        if table.name not in deletable:
            problems += [
                f"{table.name}: {role} is granted delete"
                for role, held in table.granted.items()
                if "delete" in held
            ]
    return problems


def grant_problems(schema: Schema, deletable: frozenset[str] = frozenset()) -> list[str]:
    """Explicit grants: revoke all from the app roles, then grant the owner privileges."""
    problems = []
    for table in schema.tables.values():
        allowed = OWNER_PRIVILEGES | ({"delete"} if table.name in deletable else set())
        for role in sorted(APP_ROLES - table.revoked_all):
            problems.append(f"{table.name}: does not `revoke all` from {role}")
        for role, held in table.granted.items():
            extra = held - (allowed if role == "authenticated" else set())
            if extra:
                problems.append(f"{table.name}: {role} is granted {', '.join(sorted(extra))}")
        missing = OWNER_PRIVILEGES - table.granted.get("authenticated", set())
        if missing:
            problems.append(f"{table.name}: authenticated lacks {', '.join(sorted(missing))}")
    return problems


def owner_problems(schema: Schema) -> list[str]:
    owner_key = ForeignKey(("user_id",), "auth.users", ("id",), "cascade")
    problems = []
    for table in schema.tables.values():
        column = table.columns.get("user_id")
        if column is None or column.type != "uuid" or not column.not_null:
            problems.append(f"{table.name}: needs `user_id uuid not null`")
        if owner_key not in table.foreign_keys:
            problems.append(
                f"{table.name}: user_id must reference auth.users (id) on delete cascade"
            )
    return problems


def child_key_problems(schema: Schema) -> list[str]:
    """A foreign key between two of our tables pairs user_id with user_id and hits a real key."""
    problems = []
    for table in schema.tables.values():
        for key in table.foreign_keys:
            parent = schema.tables.get(key.ref_table)
            if parent is None:
                continue
            where = f"{table.name}: foreign key {key.columns} to {key.ref_table} {key.ref_columns}"
            if ("user_id", "user_id") not in zip(key.columns, key.ref_columns, strict=False):
                problems.append(f"{where} must pair user_id with the parent's user_id")
            if key.ref_columns not in (parent.primary_key, *parent.uniques):
                problems.append(f"{where} does not match a primary or unique key of the parent")
    return problems


def default_problems(schema: Schema) -> list[str]:
    return [
        f"{table.name}.{column.name}: the database must not fill in values (default or generated)"
        for table in schema.tables.values()
        for column in table.columns.values()
        if column.has_default or column.generated
    ]


def index_problems(schema: Schema) -> list[str]:
    problems = []
    for table in schema.tables.values():
        keys = table.keys()
        if not any(key[0] == "user_id" for key in keys):
            problems.append(f"{table.name}: no index or key starts with user_id")
        for foreign in table.foreign_keys:
            wanted = set(foreign.columns)
            if not any(set(key[: len(wanted)]) == wanted for key in keys):
                problems.append(f"{table.name}: no index leads with {foreign.columns}")
    return problems


def string_literals(sql: str) -> set[str]:
    """The quoted values in a CHECK expression, e.g. the allowed values of an enumeration."""
    return set(re.findall(r"'([^']*)'", sql))


# ---------------------------------------------------------------- the contract


class ContractVersionError(Exception):
    """The contract is not the version these checks were written for."""


@dataclass(frozen=True)
class Contract:
    version: str
    fields: dict[str, tuple[str, ...]]
    lists: dict[str, tuple[str, ...]]


_IDENT = re.compile(r"`([a-z0-9_]+)`")


def load_contract(text: str) -> Contract:
    """Field names per entity, the enumeration lists and the newest version from the contract."""
    sections: dict[str, list[str]] = {}
    heading = ""
    for line in text.splitlines():
        if line.startswith("## "):
            heading = line[3:].strip()
        sections.setdefault(heading, []).append(line)

    versions = [
        m.group(1)
        for line in sections.get("Versions", [])
        if (m := re.match(r"- (\d+\.\d+\.\d+) ·", line))
    ]
    if not versions or versions[-1] != SUPPORTED_CONTRACT_VERSION:
        raise ContractVersionError(
            f"contract is at {versions[-1] if versions else 'no version'}; the schema checks were "
            f"written for {SUPPORTED_CONTRACT_VERSION}. Re-check the schema against the contract, "
            "then update SUPPORTED_CONTRACT_VERSION."
        )

    fields: dict[str, tuple[str, ...]] = {}
    for entity in ("Exercise", "ExerciseSettings", "ProgressionRule", "Template", "Workout", "Set"):
        rows = [line for line in sections.get(entity, []) if line.startswith("|")]
        fields[entity] = tuple(name for row in rows for name in _IDENT.findall(row.split("|")[1]))
    for entity in ("TemplateExercise", "WorkoutExercise"):
        paragraph = re.search(rf"\*\*{entity}:\*\*(.*?)(?:\n\s*\n|\Z)", text, re.DOTALL)
        fields[entity] = tuple(_IDENT.findall(paragraph.group(1))) if paragraph else ()
    settings = " ".join(sections.get("User training settings", [])[1:])
    fields["User training settings"] = tuple(
        m.group(1) for item in settings.split("·") if (m := _IDENT.search(item))
    )

    lists = {
        name: tuple(value.strip() for value in values.split(","))
        for name, values in re.findall(
            r"\*\*(Muscle|Equipment|Pattern):\*\*\s*([a-z_,\s]+)\.", text
        )
    }
    return Contract(version=versions[-1], fields=fields, lists=lists)
