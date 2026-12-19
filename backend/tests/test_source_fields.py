from uuid import uuid4, uuid5

import pytest
from pydantic import ValidationError

from app.schemas.document_verification import VerifiedText, VerifiedValue
from app.schemas.source_fields import FieldSelection, KundaliSource


def test_only_selected_verified_text_is_projected():
    doc = uuid4()
    row = VerifiedValue(
        candidate_id=uuid5(doc, "generic_text:page:3"), source_document_id=doc,
        source_page_number=3, decision_id=uuid4(), version=2, status="corrected",
        value="Label:  Synthetic  ",
    )
    snapshot = VerifiedText(document_id=doc, verified=(row,))
    span = FieldSelection(field="planet", candidate_id=row.candidate_id,
                          decision_id=row.decision_id, start=7, end=len(row.value))
    result = KundaliSource.from_verified(snapshot, (span,))
    field, = result.fields
    assert field.value == " Synthetic  "
    assert (field.page, field.version, field.review) == (3, 2, "corrected")
    assert KundaliSource.from_verified(snapshot, ()).fields == ()
    for change in ({"end": 100}, {"end": 7}, {"end": 8}, {"decision_id": uuid4()}):
        with pytest.raises(ValueError):
            KundaliSource.from_verified(snapshot, (span.model_copy(update=change),))
    with pytest.raises(ValueError):
        KundaliSource.from_verified(VerifiedText(document_id=uuid4(), verified=(row,)), (span,))
    with pytest.raises(ValidationError):
        FieldSelection(**span.model_dump(), value="unverified")


def test_confirm_reopen_and_invalidate():
    import os
    from fastapi.testclient import TestClient
    from app.main import app
    from test_document_verification import publish, candidates, submission, submit

    with TestClient(app) as client:
        doc = publish(client, "Synthetic")
        endpoint = doc + "/fields"
        candidate = candidates(client, doc)[0]["candidate_id"]
        decision = submit(client, doc, submission(candidate, decision="corrected",
                          corrected_value="A\U0001f30d Moon")).json()
        selection = dict(candidate_id=candidate, decision_id=decision["decision_id"],
                         field="planet", row=2, start=3, end=7)
        body = {"revision": 0, "selections": [selection]}
        assert client.get(endpoint).json()["fields"] == []
        assert client.put(endpoint, json=dict(body, selections=[selection]*2)).status_code == 422
        result = client.put(endpoint, json=body)
        assert result.status_code == 200
        assert result.json()["fields"][0]["value"] == "Moon"
        assert client.put(endpoint, json=body).status_code == 409
        assert client.get(endpoint).json() == result.json()
        if os.getenv("M5B_DISPOSABLE") != "yes":
            invalidate(client, doc, candidate, body)
            return
    with TestClient(app) as client:
        assert client.get(endpoint).json() == result.json()
        invalidate(client, doc, candidate, body)


def invalidate(client, doc, candidate, body):
    from test_document_verification import submission, submit
    assert submit(client, doc, submission(candidate, expected_version=1,
                                         decision="rejected")).status_code == 201
    assert client.get(doc + "/fields").json()["fields"] == []
    assert client.put(doc + "/fields", json=dict(body, revision=1)).status_code == 409


def test_repeated_rows_replace_and_remove(client):
    from test_document_verification import candidates, publish, submission, submit
    doc = publish(client, "Alpha Beta")
    key = candidates(client, doc)[0]["candidate_id"]
    decision = submit(client, doc, submission(key)).json()
    first = dict(field="planet", row=1, candidate_id=key, decision_id=decision["decision_id"],
                 start=0, end=5)
    second = dict(first, row=2, start=6, end=10)
    for revision, (fields, expected) in enumerate([
        ([first, second], ["Alpha", "Beta"]),
        ([dict(second, row=1)], ["Beta"]),
        ([], []),
    ]):
        result = client.put(doc + "/fields", json=dict(revision=revision, selections=fields))
        assert result.status_code == 200
        assert result.json()["revision"] == revision + 1
        assert [item["value"] for item in result.json()["fields"]] == expected
