from app.core.config import APP_VERSION, SERVICE_NAME
from app.schemas.health import HealthResponse


def test_health_returns_200_json(client) -> None:
    response = client.get("/api/v1/health")
    assert response.status_code == 200
    assert response.headers["content-type"].startswith("application/json")
    payload = response.json()
    parsed = HealthResponse.model_validate(payload)
    assert parsed.status == "ok"
    assert parsed.service == SERVICE_NAME
    assert parsed.version == APP_VERSION
    assert parsed.astrology_engine == "not_implemented"


def test_health_schema_fields(client) -> None:
    payload = client.get("/api/v1/health").json()
    assert set(payload.keys()) == {
        "status",
        "service",
        "version",
        "astrology_engine",
    }


def test_openapi_includes_health(client) -> None:
    spec = client.get("/openapi.json").json()
    assert spec["info"]["title"] == "Parashara Analyzer API"
    assert "/api/v1/health" in spec["paths"]
