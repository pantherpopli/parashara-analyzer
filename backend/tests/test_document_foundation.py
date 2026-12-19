import pytest
from fastapi.testclient import TestClient

from app.db.document_store import DocumentStore
from app.main import app


def test_document_store_lifespan() -> None:
    assert not hasattr(app.state, "document_store")
    with TestClient(app) as client:
        store = app.state.document_store
        assert isinstance(store, DocumentStore)
        client.portal.call(store.save_document, "sample", {"filename": "sample.pdf"})

        for operation in ("extract", "parse"):
            response = client.post(f"/api/v1/documents/{operation}/sample")
            assert response.status_code == 501
            assert response.json()["code"] == "not_implemented"
            assert app.state.document_store is store

    assert not hasattr(app.state, "document_store")
    with TestClient(app) as client:
        next_store = app.state.document_store
        assert next_store is not store
        assert client.portal.call(store.get_document, "sample") is None
        assert client.portal.call(next_store.get_document, "sample") is None


@pytest.mark.parametrize("operation", ["extract", "parse"])
def test_unknown_document_returns_not_found(client, operation: str) -> None:
    response = client.post(f"/api/v1/documents/{operation}/missing")
    assert response.status_code == 404
    assert response.json() == {
        "code": "not_found",
        "message": "Document not found: missing",
    }


def test_document_routes_use_canonical_paths(client) -> None:
    paths = client.get("/openapi.json").json()["paths"]
    assert {
        path: set(methods)
        for path, methods in paths.items()
        if path.startswith("/api/v1/documents")
    } == {
        "/api/v1/documents": {"get"},
        "/api/v1/documents/upload": {"post"},
        "/api/v1/documents/{document_id}": {"get"},
        "/api/v1/documents/{document_id}/text": {"get"},
        "/api/v1/documents/extract/{document_id}": {"post"},
        "/api/v1/documents/parse/{document_id}": {"post"},
        "/api/v1/documents/{document_id}/candidates": {"get"},
        "/api/v1/documents/{document_id}/verify": {"post"},
        "/api/v1/documents/{document_id}/fields": {"get", "put"},
        "/api/v1/documents/{document_id}/verified": {"get"},
    }
    assert {(route.path, method) for route in app.routes for method in route.methods}.isdisjoint({
        ("/documents/health", "GET"),
        ("/upload/ingest-file", "POST"),
        ("/upload/document-status/{document_id}", "GET"),
        ("/documents/extract/{document_id}", "POST"),
        ("/documents/parse/{document_id}", "POST"),
        ("/documents/verify/{document_id}", "POST"),
        ("/api/v1/documents/verify/{document_id}", "POST"),
        ("/api/v1/documents/ingest-file", "POST"),
        ("/api/v1/documents/document-status/{document_id}", "GET"),
    })


def test_library_limits_and_empty_state(client):
    path = "/api/v1/documents"
    assert client.get(path).json() == {"documents": []}
    for params in ({"offset": -1}, {"limit": 0}, {"limit": 51}):
        assert client.get(path, params=params).status_code == 422
