import secrets
from uuid import UUID

from fastapi import HTTPException, Request

from app.config import Settings


def current_user_id(request: Request) -> UUID:
    """The signed-in user, or 401.

    Dev-only stub: one user, one token, and only in development. sign-in-with-apple replaces the
    inside of this function; the routes that depend on it stay as they are.
    """
    settings: Settings = request.app.state.settings
    user_id, token = settings.ovra_dev_user_id, settings.ovra_dev_token
    if settings.ovra_env == "development" and user_id is not None and token is not None:
        scheme, _, sent = request.headers.get("Authorization", "").partition(" ")
        expected = token.get_secret_value()
        if scheme.lower() == "bearer" and secrets.compare_digest(sent.encode(), expected.encode()):
            return user_id
    raise HTTPException(401, "Not signed in", headers={"WWW-Authenticate": "Bearer"})
