from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path

from dotenv import load_dotenv

load_dotenv()


@dataclass(frozen=True)
class Settings:
    app_env: str = os.getenv("APP_ENV", "development")
    issuer_id: str = os.getenv("ISSUER_ID", "https://licenses.example.com")
    session_secret: str = os.getenv("SESSION_SECRET", "")
    session_https_only: bool = os.getenv("SESSION_HTTPS_ONLY", "false").lower() == "true"
    admin_username: str = os.getenv("ADMIN_USERNAME", "owner")
    admin_password_hash: str = os.getenv("ADMIN_PASSWORD_HASH", "")
    private_key_path: Path = Path(os.getenv("LICENSE_PRIVATE_KEY_PATH", "./keys/issuer-private.pem"))
    private_key_password: str = os.getenv("LICENSE_PRIVATE_KEY_PASSWORD", "")
    public_key_path: Path = Path(os.getenv("LICENSE_PUBLIC_KEY_PATH", "./keys/issuer-public.pem"))
    allowed_product_ids: frozenset[str] = frozenset(
        item.strip() for item in os.getenv("ALLOWED_PRODUCT_IDS", "").split(",") if item.strip()
    )
    database_path: Path = Path(os.getenv("DATABASE_PATH", "./data/license-manager.sqlite3"))


settings = Settings()
