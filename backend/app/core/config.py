import os

APP_NAME = "Parashara Analyzer API"
APP_VERSION = "0.1.0"
SERVICE_NAME = "parashara-analyzer"


def get_app_env() -> str:
    return os.getenv("APP_ENV", "development")


def get_log_level() -> str:
    return os.getenv("LOG_LEVEL", "info")


def get_api_host() -> str:
    return os.getenv("API_HOST", "127.0.0.1")


def get_api_port() -> int:
    raw = os.getenv("API_PORT", "8000")
    try:
        return int(raw)
    except ValueError:
        return 8000
