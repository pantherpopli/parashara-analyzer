import asyncio
from uuid import UUID, uuid4, uuid5

import httpx
import pytest

from app.api import documents_router
from app.db import document_store
from app.main import app
from app.schemas import document_verification as schemas
from test_pdf_ingestion import pdf_bytes, upload


def publish(client, *pages: str, image: bool = False) -> str:
    response = upload(client, pdf_bytes(*pages, image=image))
    assert response.status_code == 201
    return response.headers["location"]


def candidates(client, document: str, history: bool = False) -> list[dict]:
    response = client.get(document + "/candidates", params={"include_history": history})
    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"
    return response.json()["candidates"]


def submission(candidate_id: str, /, **overrides) -> dict:
    return {
        "candidate_id": candidate_id, "request_id": str(uuid4()),
        "expected_version": 0, "decision": "accepted", **overrides,
    }


def submit(client, document: str, data: dict):
    return client.post(document + "/verify", json=data)


def test_candidates_preserve_exact_text_and_page_provenance(client) -> None:
    document = publish(client, "  Duplicate  ", "", "  Duplicate  ")
    source = client.get(document + "/text").json()
    collected = candidates(client, document)
    assert collected == candidates(client, document)
    assert [item["source_page_number"] for item in collected] == [1, 3]
    for item, page_number in zip(collected, (1, 3), strict=True):
        assert item == {
            "candidate_id": str(uuid5(UUID(source["document_id"]), f"generic_text:page:{page_number}")),
            "source_document_id": source["document_id"],
            "source_page_number": page_number,
            "field_type": "generic_text",
            "raw_value": source["pages"][page_number - 1]["text"],
            "verification_status": "pending",
            "version": 0,
        }
    assert collected[0]["raw_value"] == collected[1]["raw_value"] == "  Duplicate  "
    assert [item["history"] for item in candidates(client, document, True)] == [[], []]


@pytest.mark.parametrize("image", [False, True], ids=["blank", "image-only"])
def test_empty_document_has_no_candidates_or_verified_values(client, image) -> None:
    document = publish(client, "", image=image)
    response = client.get(document + "/candidates")
    assert response.json()["extraction_status"] == "no_extractable_text"
    assert response.json()["candidates"] == []
    assert client.get(document + "/verified").json()["verified"] == []
    result = submit(client, document, submission(str(uuid5(UUID(document.rsplit("/", 1)[1]), "page"))))
    assert (result.status_code, result.json()["code"]) == (409, "no_verification_candidates")


def test_decisions_preserve_originals_and_project_latest_values(client) -> None:
    document = publish(client, "  Original  ", "Second", "Pending")
    original = client.get(document + "/text").json()
    first, second, _ = candidates(client, document)
    accept = submission(first["candidate_id"])
    correction = submission(
        second["candidate_id"], decision="corrected", corrected_value="  Human text\n",
        reason="Corrected transcription",
    )
    accepted = submit(client, document, accept)
    corrected = submit(client, document, correction)
    assert accepted.status_code == corrected.status_code == 201
    assert accepted.headers["cache-control"] == "no-store"
    assert accepted.json()["timestamp"].endswith("Z")
    assert corrected.json()["reason"] == correction["reason"]

    response = client.get(document + "/verified")
    assert response.headers["cache-control"] == "no-store"
    projection = response.json()["verified"]
    assert [(item["source_page_number"], item["status"], item["value"]) for item in projection] == [
        (1, "accepted", "  Original  "), (2, "corrected", "  Human text\n"),
    ]
    assert projection[1]["decision_id"] == corrected.json()["decision_id"]

    rejection = submit(
        client, document, submission(second["candidate_id"], decision="rejected", expected_version=1)
    )
    assert rejection.status_code == 201
    assert rejection.json()["version"] == 2
    current = candidates(client, document, True)
    assert current[1]["verification_status"] == "rejected"
    assert current[1]["history"] == [corrected.json(), rejection.json()]
    assert current[1]["raw_value"] == second["raw_value"]
    assert client.get(document + "/verified").json()["verified"] == [projection[0]]
    assert client.get(document + "/text").json() == original

    retry = submit(client, document, correction)
    assert retry.status_code == 200
    assert retry.json() == corrected.json()
    assert candidates(client, document, True) == current


def test_request_id_conflicts_across_candidates_and_payloads(client) -> None:
    document = publish(client, "First", "Second")
    first, second = candidates(client, document)
    request = submission(first["candidate_id"])
    assert submit(client, document, request).status_code == 201
    for change in ({"reason": "different"}, {"candidate_id": second["candidate_id"]}):
        response = submit(client, document, {**request, **change})
        assert (response.status_code, response.json()["code"]) == (409, "idempotency_conflict")
    assert [item["version"] for item in candidates(client, document)] == [1, 0]


def test_concurrent_submissions_cannot_both_use_the_same_version(client) -> None:
    document = publish(client, "Original")
    candidate = candidates(client, document)[0]

    async def race():
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://testserver"
        ) as session:
            return await asyncio.gather(*(
                session.post(document + "/verify", json=submission(candidate["candidate_id"], decision=action))
                for action in ("accepted", "rejected")
            ))

    results = sorted(client.portal.call(race), key=lambda response: response.status_code)
    assert [result.status_code for result in results] == [201, 409]
    assert results[1].json() == {
        "code": "stale_verification_version",
        "message": "Candidate version has changed",
        "details": {"current_version": 1},
    }
    assert candidates(client, document, True)[0]["history"] == [results[0].json()]


def test_unknown_and_cross_document_candidate_ids_are_indistinguishable(client) -> None:
    document = publish(client, "First")
    other = publish(client, "Other")
    unknown = str(uuid5(uuid4(), "unknown"))
    foreign = candidates(client, other)[0]["candidate_id"]
    for candidate_id in (unknown, foreign):
        response = submit(client, document, submission(candidate_id))
        assert response.status_code == 404
        assert response.json() == {"code": "not_found", "message": "Candidate not found"}


@pytest.mark.parametrize("document_id", ["invalid", str(uuid4())])
def test_missing_and_malformed_document_ids(client, document_id) -> None:
    document = f"/api/v1/documents/{document_id}"
    request = submission(str(uuid5(uuid4(), "unknown")))
    for response in (
        client.get(document + "/candidates"), client.get(document + "/verified"),
        submit(client, document, request),
    ):
        assert response.status_code == 404
        assert response.json()["code"] == "not_found"


@pytest.mark.parametrize("overrides", [
    {"candidate_id": "PRIVATE"},
    {"request_id": "PRIVATE"},
    {"decision": "PRIVATE"},
    {"expected_version": -1},
    {"decision": "corrected"},
    {"decision": "corrected", "corrected_value": "  "},
    {"corrected_value": "PRIVATE"},
    {"PRIVATE": "PRIVATE"},
    {"reason": "PRIVATE" * 100},
])
def test_verification_validation_does_not_echo_private_values(client, overrides) -> None:
    document = publish(client, "First")
    candidate = candidates(client, document)[0]
    response = submit(client, document, submission(candidate["candidate_id"], **overrides))
    assert response.status_code == 422
    assert response.json()["code"] == "validation_error"
    assert "PRIVATE" not in response.text
    assert candidates(client, document)[0]["version"] == 0


def test_malformed_json_does_not_echo_request_body(client) -> None:
    document = publish(client, "First")
    response = client.post(
        document + "/verify", content=b'{"reason":"PRIVATE"',
        headers={"Content-Type": "application/json"},
    )
    assert response.status_code == 422
    assert "PRIVATE" not in response.text


def test_correction_limit_counts_utf8_bytes(client, monkeypatch) -> None:
    monkeypatch.setattr(schemas, "MAX_CORRECTED_BYTES", 4)
    document = publish(client, "First")
    candidate = candidates(client, document)[0]
    request = submission(candidate["candidate_id"], decision="corrected", corrected_value="éé")
    assert submit(client, document, request).status_code == 201
    rejected = submit(client, document, {
        **request, "corrected_value": "ééa", "request_id": str(uuid4()), "expected_version": 1,
    })
    assert rejected.status_code == 422
    assert candidates(client, document)[0]["version"] == 1


def test_full_eight_mib_correction_is_accepted(client) -> None:
    document = publish(client, "First")
    candidate = candidates(client, document)[0]
    value = "é" * (4 * 1024 * 1024)
    request = submission(candidate["candidate_id"], decision="corrected", corrected_value=value)
    accepted = submit(client, document, request)
    assert accepted.status_code == 201
    assert accepted.json()["corrected_value"] == value
    rejected = submit(client, document, {
        **request, "request_id": str(uuid4()), "expected_version": 1, "corrected_value": value + "x",
    })
    assert rejected.status_code == 422
    assert candidates(client, document)[0]["version"] == 1


def test_request_stream_is_bounded_without_content_length(client, monkeypatch) -> None:
    monkeypatch.setattr(documents_router, "MAX_VERIFICATION_BODY_BYTES", 16)
    document = publish(client, "First")

    async def send():
        async def body():
            yield b'{"value":"'
            yield b"0123456789"
            pytest.fail("Verification continued reading after the limit")

        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://testserver"
        ) as session:
            response = await session.post(
                document + "/verify", content=body(), headers={"Content-Type": "application/json"}
            )
            assert "content-length" not in response.request.headers
            return response

    response = client.portal.call(send)
    assert (response.status_code, response.json()["code"]) == (413, "verification_body_too_large")
    assert candidates(client, document)[0]["version"] == 0


def test_exact_retries_survive_decision_count_limit(client, monkeypatch) -> None:
    monkeypatch.setattr(document_store, "MAX_DECISIONS", 1)
    document = publish(client, "First", "Second")
    first, second = candidates(client, document)
    request = submission(first["candidate_id"])
    initial = submit(client, document, request)
    assert initial.status_code == 201
    capped = submit(client, document, submission(second["candidate_id"]))
    assert (capped.status_code, capped.json()["code"]) == (409, "verification_history_limit")
    retry = submit(client, document, request)
    assert retry.status_code == 200 and retry.json() == initial.json()
    assert [item["version"] for item in candidates(client, document)] == [1, 0]


def test_aggregate_correction_history_limit_preserves_superseded_decisions(client) -> None:
    document = publish(client, "First", "Second")
    source = client.get(document + "/text").json()
    first, second = candidates(client, document)
    first_id, second_id = first["candidate_id"], second["candidate_id"]
    value = "é" * (4 * 1024 * 1024)
    initial = submission(first_id, decision="corrected", corrected_value=value)
    replacement = submission(
        first_id, decision="corrected", corrected_value="x" * (8 * 1024 * 1024),
        expected_version=1,
    )
    below = submit(client, document, initial)
    exact = submit(client, document, replacement)
    assert below.status_code == exact.status_code == 201
    assert sum(len(item["corrected_value"].encode("utf-8")) for item in (initial, replacement)) == (
        16 * 1024 * 1024
    )

    overflow = submission(second_id, decision="corrected", corrected_value="x", reason="PRIVATE")
    rejected = submit(client, document, overflow)
    assert rejected.status_code == 409
    assert rejected.json() == {
        "code": "verification_history_limit",
        "message": "Document correction history byte limit reached",
    }
    first_after, second_after = candidates(client, document, True)
    assert first_after["history"] == [below.json(), exact.json()]
    assert second_after["version"] == 0 and second_after["history"] == []

    retry = submit(client, document, initial)
    assert retry.status_code == 200 and retry.json() == below.json()
    conflict = submit(client, document, {**initial, "reason": "different"})
    assert (conflict.status_code, conflict.json()["code"]) == (409, "idempotency_conflict")

    # An over-limit request reserves neither a version nor a request ID.
    accepted = submit(client, document, {
        **overflow, "decision": "accepted", "corrected_value": None,
    })
    assert accepted.status_code == 201 and accepted.json()["version"] == 1
    rejection = submit(client, document, submission(first_id, expected_version=2, decision="rejected"))
    assert rejection.status_code == 201
    still_full = submit(client, document, submission(
        second_id, expected_version=1, decision="corrected", corrected_value="x",
    ))
    assert (still_full.status_code, still_full.json()["code"]) == (409, "verification_history_limit")
    assert client.get(document + "/text").json() == source
    assert [value["value"] for value in client.get(document + "/verified").json()["verified"]] == [
        second["raw_value"]
    ]


def test_concurrent_corrections_share_the_document_byte_ceiling(client, monkeypatch) -> None:
    monkeypatch.setattr(document_store, "MAX_CORRECTION_HISTORY_BYTES", 5)
    document = publish(client, "Seed", "First", "Second")
    seed, first, second = candidates(client, document)
    assert submit(client, document, submission(
        seed["candidate_id"], decision="corrected", corrected_value="abc",
    )).status_code == 201
    competing = [
        submission(item["candidate_id"], decision="corrected", corrected_value="é")
        for item in (first, second)
    ]

    async def race():
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://testserver"
        ) as session:
            return await asyncio.gather(*(
                session.post(document + "/verify", json=request) for request in competing
            ))

    results = client.portal.call(race)
    assert sorted(result.status_code for result in results) == [201, 409]
    winning_index = next(index for index, result in enumerate(results) if result.status_code == 201)
    winner, loser = results[winning_index], results[1 - winning_index]
    assert loser.json()["code"] == "verification_history_limit"
    after = candidates(client, document, True)[1:]
    assert after[winning_index]["history"] == [winner.json()]
    assert after[1 - winning_index]["history"] == []
    assert after[1 - winning_index]["version"] == 0
