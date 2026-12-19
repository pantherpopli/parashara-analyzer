import os
from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient

from app.core.errors import AppError
from app.main import app


@app.get("/api/v1/__test__/app-error", include_in_schema=False)
def _raise_app_error() -> None:
    raise AppError(
        code="test_app_error",
        message="Application error for tests",
        status_code=409,
        details={"reason": "fixture"},
    )


@app.get("/api/v1/__test__/unhandled", include_in_schema=False)
def _raise_unhandled() -> None:
    raise RuntimeError("secret stack must not leak")


@pytest.fixture
def client() -> Iterator[TestClient]:
    with TestClient(app, raise_server_exceptions=False) as test_client:
        yield test_client


@pytest.fixture(autouse=True)
def isolate_storage(monkeypatch):
    if os.getenv("M5B_DISPOSABLE") != "yes":
        monkeypatch.delenv("DATABASE_URL", raising=False)
