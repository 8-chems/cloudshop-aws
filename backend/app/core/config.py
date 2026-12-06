"""Application settings loaded from environment variables."""

from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    database_url: str = "postgresql+psycopg://app_user:change_me@localhost:5432/app_db"
    log_level: str = "INFO"
    cors_origins: str = "http://localhost:3000"
    app_name: str = "CloudShop API"
    # Empty string disables /api/admin/* entirely (403 for everyone).
    admin_api_key: str = ""

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
