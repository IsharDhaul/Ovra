from collections.abc import Callable
from datetime import UTC, datetime

from fastapi import FastAPI

from app.config import Settings, get_settings
from app.domain.exercise_library import load_library
from app.sync import routes as sync_routes
from app.sync.store import NoStore, SyncStore


def _utc_now() -> datetime:
    return datetime.now(UTC)


def create_app(
    settings: Settings | None = None,
    store: SyncStore | None = None,
    now: Callable[[], datetime] = _utc_now,
) -> FastAPI:
    """Fails here, before serving anything, if the settings or the exercise library are unusable."""
    app = FastAPI(title="Ovra API", version="0.1.0")
    app.state.settings = settings or get_settings()
    app.state.sync_store = store or NoStore()
    app.state.library = load_library()
    app.state.now = now
    app.include_router(sync_routes.router)

    @app.get("/health")
    def health() -> dict[str, str]:
        """Liveness check. Returns no configuration, keys or user data."""
        return {"status": "ok"}

    return app


app = create_app()
