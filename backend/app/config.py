from typing import Literal, Self
from uuid import UUID

from pydantic import SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

MIN_DEV_TOKEN_LENGTH = 32


class Settings(BaseSettings):
    """Server settings, read from the environment or backend/.env (never committed).

    Names only live in backend/.env.example. Keys are SecretStr so they never print.
    All are optional while prototyping; code that needs one must fail clearly when it is missing.
    A blank value counts as unset, so a freshly copied example file is valid.
    """

    model_config = SettingsConfigDict(
        env_file=".env", env_ignore_empty=True, extra="ignore", hide_input_in_errors=True
    )

    database_url: SecretStr | None = None
    supabase_url: str | None = None
    supabase_anon_key: SecretStr | None = None
    supabase_service_role_key: SecretStr | None = None
    supabase_jwt_secret: SecretStr | None = None
    anthropic_api_key: SecretStr | None = None
    usda_fdc_api_key: SecretStr | None = None

    # The dev-only sign-in stub (app/auth/current_user.py). Production unless told otherwise.
    ovra_env: Literal["development", "production"] = "production"
    ovra_dev_user_id: UUID | None = None
    ovra_dev_token: SecretStr | None = None

    @model_validator(mode="after")
    def _dev_sign_in_is_complete_and_only_in_development(self) -> Self:
        user_id, token = self.ovra_dev_user_id, self.ovra_dev_token
        if user_id is None and token is None:
            return self
        if self.ovra_env != "development":
            raise ValueError("OVRA_DEV_USER_ID and OVRA_DEV_TOKEN need OVRA_ENV=development")
        if user_id is None or token is None:
            raise ValueError("set both OVRA_DEV_USER_ID and OVRA_DEV_TOKEN, or neither")
        if len(token.get_secret_value()) < MIN_DEV_TOKEN_LENGTH:
            raise ValueError(f"OVRA_DEV_TOKEN needs {MIN_DEV_TOKEN_LENGTH} characters or more")
        return self


def get_settings() -> Settings:
    return Settings()
