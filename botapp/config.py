"""Fail-closed configuration for the unified bot foundation."""
from __future__ import annotations

from dataclasses import dataclass
import os


@dataclass(frozen=True)
class Settings:
    host: str = "127.0.0.1"
    port: int = 8088
    environment: str = "development"
    enable_modules: bool = False


def load_settings(environ: dict[str, str] | None = None) -> Settings:
    env = os.environ if environ is None else environ
    host = env.get("BOT_HOST", "127.0.0.1").strip()
    if host not in {"127.0.0.1", "::1", "localhost"}:
        raise ValueError("BOT_HOST must remain loopback-only until deployment review")
    raw_port = env.get("BOT_PORT", "8088")
    try:
        port = int(raw_port)
    except ValueError as exc:
        raise ValueError("BOT_PORT must be an integer") from exc
    if not 1024 <= port <= 65535:
        raise ValueError("BOT_PORT must be between 1024 and 65535")
    environment = env.get("BOT_ENV", "development").strip().lower()
    if environment not in {"development", "test"}:
        raise ValueError("Only development/test environments are enabled in this foundation")
    # Integrations deliberately remain disabled; no credentials are read here.
    return Settings(host=host, port=port, environment=environment, enable_modules=False)
