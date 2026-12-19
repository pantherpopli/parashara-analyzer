from typing import Any

from pydantic import BaseModel, Field


class ErrorResponse(BaseModel):
    """Stable client-facing error body. Never includes stack traces."""

    code: str = Field(..., description="Machine-readable error code")
    message: str = Field(..., description="Human-readable explanation")
    details: dict[str, Any] | None = Field(
        default=None,
        description="Optional structured context without secrets",
    )
