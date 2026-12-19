from fastapi import APIRouter

from app.core.config import APP_VERSION, SERVICE_NAME
from app.schemas.health import HealthResponse

router = APIRouter()


@router.get(
    "/health",
    response_model=HealthResponse,
    summary="Service health",
    description="Liveness check. Astrology calculations are not implemented.",
)
def get_health() -> HealthResponse:
    return HealthResponse(
        status="ok",
        service=SERVICE_NAME,
        version=APP_VERSION,
        astrology_engine="not_implemented",
    )
