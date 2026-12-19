import os
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

import pytest
from fastapi.testclient import TestClient

from app.main import app
from test_document_verification import candidates, publish, submission, submit

pytestmark = pytest.mark.skipif(
    os.getenv("M5B_DISPOSABLE") != "yes", reason="requires disposable PostgreSQL"
)
library = "/api/v1/documents"


def test_restart_and_replay():
    with TestClient(app) as client:
        blank = publish(client, "")
        path = publish(client, "  source  ", "", "end")
        text = client.get(path + "/text").json()
        assert text["pages"][1]["text"] == ""
        first = candidates(client, path)[0]["candidate_id"]
        command = submission(first, decision="corrected", corrected_value="  revised\\n", reason="")
        with ThreadPoolExecutor(2) as pool:
            results = list(pool.map(lambda _: submit(client, path, command), range(2)))
        assert sorted(r.status_code for r in results) == [200, 201]
        assert results[0].json() == results[1].json()
        second = submission(first, expected_version=1, decision="rejected")
        assert submit(client, path, second).status_code == 201

    with TestClient(app) as client:
        for offset, expected in enumerate([path, blank]):
            response = client.get(library, params={"limit": 1, "offset": offset})
            assert response.headers["cache-control"] == "no-store"
            assert response.json()["documents"] == [client.get(expected).json()]
        assert client.get(path + "/text").json() == text
        assert candidates(client, blank) == []
        assert len(candidates(client, path, True)[0]["history"]) == 2
        assert client.get(path + "/verified").json()["verified"] == []
        replay = submit(client, path, command)
        assert replay.status_code == 200 and replay.json() == results[0].json()
        assert submit(client, path, dict(command, request_id=str(uuid4()))).status_code == 409


def test_partial_upload_rolls_back(client, monkeypatch):
    from app.api import router
    from test_pdf_ingestion import upload, pdf_bytes

    before = client.get(library).json()
    original = router.candidates_from_text
    monkeypatch.setattr(router, "candidates_from_text", lambda text: original(text) * 2)
    assert upload(client, pdf_bytes("synthetic")).status_code == 503
    assert client.get(library).json() == before
