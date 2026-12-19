from pydantic import BaseModel, Field


class HealthResponse(BaseModel):
    status: str = Field(..., description="Service liveness indicator")
    service: str = Field(..., description="Canonical service name")
    version: str = Field(..., description="API version")
    astrology_engine: str = Field(
        ...,
        description="Engine status. Calculations are not implemented in M3.",
    )
