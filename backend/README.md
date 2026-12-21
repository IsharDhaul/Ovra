# Ovra backend

FastAPI + SQLAlchemy on Supabase Postgres. Python 3.12+, managed with [uv](https://docs.astral.sh/uv/).

```bash
cd backend
uv sync                              # install
uv run uvicorn app.main:app --reload # run locally (http://127.0.0.1:8000/health)
uv run pytest -m "not slow"          # fast suite (same as `make test-backend` from the repo root)
uv run ruff check . && uv run ruff format --check .
```

- `app/main.py` – API entry point. `app/config.py` – settings from env (names in `.env.example`).
- `app/domain/` – plain, tested calculations. `app/agent/specialists.py` – coach structure (Phase 3).
- `tests/` – pytest. Shared fixtures (demo lifter, minor, new user) live in `../fixtures/`.
- Tables and row-level security are defined by migrations in `../supabase/migrations/` (tier 3).
