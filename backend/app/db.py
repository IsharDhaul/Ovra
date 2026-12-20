from sqlalchemy import Engine, create_engine
from sqlalchemy.orm import DeclarativeBase

from app.config import get_settings


class Base(DeclarativeBase):
    """Base for ORM models. Tables are created by Supabase migrations in supabase/migrations/,
    never by create_all(), so row-level security stays the single source of access rules."""


def make_engine() -> Engine:
    url = get_settings().database_url
    if url is None:
        raise RuntimeError("DATABASE_URL is not set; see backend/.env.example")
    return create_engine(url.get_secret_value(), pool_pre_ping=True)
