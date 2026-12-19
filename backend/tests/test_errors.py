from app.schemas.errors import ErrorResponse


def test_unknown_route_uses_error_schema(client) -> None:
    response = client.get("/api/v1/does-not-exist")
    assert response.status_code == 404
    body = ErrorResponse.model_validate(response.json())
    assert body.code == "not_found"
    assert "traceback" not in response.text.lower()
    assert "stack" not in response.json()


def test_app_error_uses_error_schema(client) -> None:
    response = client.get("/api/v1/__test__/app-error")
    assert response.status_code == 409
    body = ErrorResponse.model_validate(response.json())
    assert body.code == "test_app_error"
    assert body.message == "Application error for tests"
    assert body.details == {"reason": "fixture"}


def test_unhandled_error_hides_internals(client) -> None:
    response = client.get("/api/v1/__test__/unhandled")
    assert response.status_code == 500
    body = ErrorResponse.model_validate(response.json())
    assert body.code == "internal_error"
    assert "secret" not in response.text.lower()
    assert "RuntimeError" not in response.text
    assert "traceback" not in response.text.lower()
