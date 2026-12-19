from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Body, Depends, HTTPException, Query, Request, Response
from pydantic import ValidationError

from app.core.errors import AppError
from app.schemas.source_fields import FieldReview, KundaliSource
from app.db.document_store import DocumentStore
from app.schemas.document_verification import (
    MAX_CORRECTED_BYTES,
    CandidateList,
    CandidateView,
    VerificationDecision,
    VerificationSubmission,
    VerifiedText,
    VerifiedValue,
)

router = APIRouter()
# A one-byte control character can take six bytes in escaped JSON.
MAX_VERIFICATION_BODY_BYTES = 6 * MAX_CORRECTED_BYTES + 64 * 1024


def get_document_store(request: Request) -> DocumentStore:
    store: DocumentStore | None = getattr(request.app.state, "document_store", None)
    if store is None:
        raise AppError(
            code="document_store_unavailable",
            message="Document store not initialized",
            status_code=503,
        )
    return store


async def require_document(
    document_id: str,
    store: Annotated[DocumentStore, Depends(get_document_store)],
) -> None:
    if await store.get_document(document_id) is None:
        raise HTTPException(status_code=404, detail=f"Document not found: {document_id}")


@router.post("/extract/{document_id}", dependencies=[Depends(require_document)])
async def extract_text(
    force_reparse: bool = Query(False, description="Force re-parsing of uploaded file"),
) -> None:
    raise AppError("not_implemented", "Document text extraction is not implemented", 501)


@router.post("/parse/{document_id}", dependencies=[Depends(require_document)])
async def parse_document(
    options: dict = Body(default={}, description="Parsing options"),
    force_reparse: bool = Query(False, description="Force re-parsing of uploaded file"),
) -> None:
    raise AppError("not_implemented", "Document parsing is not implemented", 501)


def parse_document_id(document_id: str) -> UUID:
    try:
        parsed = UUID(document_id)
        if parsed.version == 4 and str(parsed) == document_id:
            return parsed
    except ValueError:
        pass
    raise AppError("not_found", "Document not found", 404)


Store = Annotated[DocumentStore, Depends(get_document_store)]
DocumentId = Annotated[UUID, Depends(parse_document_id)]


@router.get("/{document_id}/candidates", response_model_exclude_unset=True)
async def get_candidates(
    document_id: DocumentId, store: Store, response: Response, include_history: bool = False
) -> CandidateList:
    status, snapshot = await store.verification_snapshot(str(document_id))
    response.headers["Cache-Control"] = "no-store"
    return CandidateList(
        document_id=document_id,
        extraction_status=status,
        candidates=tuple(
            CandidateView(
                **candidate.model_dump(),
                verification_status=history[-1].decision if history else "pending",
                version=len(history),
                **({"history": history} if include_history else {}),
            )
            for candidate, history in snapshot
        ),
    )


async def read_submission(request: Request) -> VerificationSubmission:
    if request.headers.get("content-type", "").split(";", 1)[0].strip().lower() != "application/json":
        raise AppError("unsupported_media_type", "Expected application/json", 415)
    body = bytearray()
    async for chunk in request.stream():
        if len(body) + len(chunk) > MAX_VERIFICATION_BODY_BYTES:
            raise AppError("verification_body_too_large", "Verification body exceeds the limit", 413)
        body.extend(chunk)

    try:
        return VerificationSubmission.model_validate_json(body)
    except ValidationError as error:
        # Pydantic errors can contain submitted values and user-defined field names.
        details = []
        for item in error.errors(include_input=False, include_context=False, include_url=False):
            location = item["loc"]
            field = location[0] if location and location[0] in VerificationSubmission.model_fields else "body"
            details.append({"field": field, "type": item["type"]})
        raise AppError("validation_error", "Invalid verification submission", 422, {"errors": details}) from None


@router.post(
    "/{document_id}/verify",
    status_code=201,
    responses={200: {"model": VerificationDecision}},
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                "application/json": {"schema": VerificationSubmission.model_json_schema()}
            },
        }
    },
)
async def verify_document(
    document_id: DocumentId,
    store: Store,
    response: Response,
    submission: Annotated[VerificationSubmission, Depends(read_submission)],
) -> VerificationDecision:
    decision, created = await store.record_decision(str(document_id), submission)
    response.status_code = 201 if created else 200
    response.headers["Cache-Control"] = "no-store"
    return decision


@router.get("/{document_id}/verified")
async def get_verified(document_id: DocumentId, store: Store, response: Response) -> VerifiedText:
    _, snapshot = await store.verification_snapshot(str(document_id))
    verified = []
    for candidate, history in snapshot:
        if not history or history[-1].decision == "rejected":
            continue
        latest = history[-1]
        value = latest.corrected_value if latest.decision == "corrected" else candidate.raw_value
        verified.append(
            VerifiedValue(
                candidate_id=candidate.candidate_id,
                source_document_id=candidate.source_document_id,
                source_page_number=candidate.source_page_number,
                decision_id=latest.decision_id,
                version=latest.version,
                status=latest.decision,
                value=value,
            )
        )
    response.headers["Cache-Control"] = "no-store"
    return VerifiedText(document_id=document_id, verified=tuple(verified))


@router.get("/{document_id}/fields")
async def read_fields(document_id: DocumentId, store: Store, response: Response) -> KundaliSource:
    response.headers["Cache-Control"] = "no-store"
    return await store.source_fields(str(document_id))


@router.put("/{document_id}/fields")
async def confirm_fields(
    document_id: DocumentId, store: Store, response: Response, review: FieldReview
) -> KundaliSource:
    response.headers["Cache-Control"] = "no-store"
    return await store.source_fields(str(document_id), review)
