from pydantic import SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Server settings, read from the environment or backend/.env (never committed).

    Names only live in backend/.env.example. Keys are SecretStr so they never print.
    All are optional while prototyping; code that needs one must fail clearly when it is missing.
    """

    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: SecretStr | None = None
    supabase_url: str | None = None
    supabase_anon_key: SecretStr | None = None
    supabase_service_role_key: SecretStr | None = None
    supabase_jwt_secret: SecretStr | None = None
    anthropic_api_key: SecretStr | None = None
    usda_fdc_api_key: SecretStr | None = None


def get_settings() -> Settings:
    return Settings()
