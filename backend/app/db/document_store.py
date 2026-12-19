from copy import deepcopy
from dataclasses import dataclass, field
from datetime import datetime, timezone
from typing import Any
from uuid import UUID, uuid4

from app.core.errors import AppError
from app.schemas.document_verification import Candidate, VerificationDecision, VerificationSubmission
from app.schemas.source_fields import FieldReview, KundaliSource
from app.schemas.document_verification import VerifiedText, VerifiedValue
from app.schemas.pdf_documents import ExtractionStatus

MAX_DECISIONS = 1_000
MAX_CORRECTION_HISTORY_BYTES = 16 * 1024 * 1024


@dataclass
class DocumentRecord:
    source: dict[str, Any]
    candidates: dict[UUID, Candidate]
    history: dict[UUID, list[VerificationDecision]] = field(default_factory=dict)
    requests: dict[UUID, tuple[VerificationSubmission, VerificationDecision]] = field(
        default_factory=dict
    )
    correction_history_bytes: int = 0
    fields: FieldReview = field(default_factory=lambda: FieldReview(revision=0, selections=()))


class DocumentStore:
    """Process-local in-memory document records owned by one app lifespan."""

    def __init__(self) -> None:
        self._documents: dict[str, DocumentRecord] = {}

    async def list_documents(self, offset: int, limit: int):
        summaries = [r.source["summary"] for r in self._documents.values() if "summary" in r.source]
        summaries.sort(key=lambda s: (s.source.uploaded_at, s.document_id), reverse=True)
        return summaries[offset:offset + limit]

    async def get_document(self, document_id: str) -> dict[str, Any] | None:
        record = self._documents.get(document_id)
        return deepcopy(record.source) if record is not None else None

    async def save_document(self, document_id: str, data: dict[str, Any]) -> None:
        if document_id in self._documents:
            raise ValueError("Document ID already exists")
        source = deepcopy(data)
        candidates = source.pop("candidates", ())
        self._documents[document_id] = DocumentRecord(
            source=source, candidates={item.candidate_id: item for item in candidates}
        )

    def _review_record(self, document_id: str) -> DocumentRecord:
        record = self._documents.get(document_id)
        if record is None or "summary" not in record.source:
            raise AppError("not_found", "Document not found", 404)
        return record

    async def verification_snapshot(
        self, document_id: str
    ) -> tuple[ExtractionStatus, tuple[tuple[Candidate, tuple[VerificationDecision, ...]], ...]]:
        record = self._review_record(document_id)
        return record.source["summary"].status, tuple(
            (candidate, tuple(record.history.get(candidate.candidate_id, ())))
            for candidate in record.candidates.values()
        )

    async def record_decision(
        self, document_id: str, submission: VerificationSubmission
    ) -> tuple[VerificationDecision, bool]:
        # Keep checks and publication free of await points on the lifespan's event loop.
        record = self._review_record(document_id)
        return self.apply_decision(record, submission)

    @staticmethod
    def apply_decision(record: DocumentRecord, submission: VerificationSubmission):
        previous = record.requests.get(submission.request_id)
        if previous is not None:
            if previous[0] != submission:
                raise AppError("idempotency_conflict", "Request ID already used", 409)
            return previous[1], False
        if not record.candidates:
            raise AppError("no_verification_candidates", "Document has no candidates", 409)
        if submission.candidate_id not in record.candidates:
            raise AppError("not_found", "Candidate not found", 404)

        history = record.history.get(submission.candidate_id, [])
        current_version = len(history)
        if submission.expected_version != current_version:
            raise AppError(
                "stale_verification_version", "Candidate version has changed", 409,
                {"current_version": current_version},
            )
        if len(record.requests) >= MAX_DECISIONS:
            raise AppError("verification_history_limit", "Document decision limit reached", 409)

        correction_bytes = (
            len(submission.corrected_value.encode("utf-8"))
            if submission.corrected_value is not None
            else 0
        )
        new_total = record.correction_history_bytes + correction_bytes
        if new_total > MAX_CORRECTION_HISTORY_BYTES:
            raise AppError(
                "verification_history_limit", "Document correction history byte limit reached", 409
            )

        decision = VerificationDecision(
            decision_id=uuid4(),
            candidate_id=submission.candidate_id,
            request_id=submission.request_id,
            decision=submission.decision,
            corrected_value=submission.corrected_value,
            reason=submission.reason,
            timestamp=datetime.now(timezone.utc),
            version=current_version + 1,
        )
        history.append(decision)
        record.history[submission.candidate_id] = history
        record.requests[submission.request_id] = (submission, decision)
        record.correction_history_bytes = new_total
        return decision, True

    async def source_fields(self, document_id: str, change: FieldReview | None = None):
        return self.resolve_fields(document_id, self._review_record(document_id), change)

    @staticmethod
    def resolve_fields(document_id, record, change):
        current = record.fields
        if change and current.revision != change.revision:
            raise AppError("field_conflict", "Reload the latest fields", 409)
        values = []
        for key, history in record.history.items():
            latest = history[-1]
            if latest.decision == "rejected":
                continue
            candidate = record.candidates[key]
            values.append(VerifiedValue(
                candidate_id=key, source_document_id=document_id,
                source_page_number=candidate.source_page_number,
                decision_id=latest.decision_id, version=latest.version,
                status=latest.decision, value=latest.corrected_value or candidate.raw_value,
            ))
        verified = VerifiedText(document_id=document_id, verified=tuple(values))
        active = {v.decision_id for v in values}
        selections = change.selections if change else tuple(
            s for s in current.selections if s.decision_id in active
        )
        if len({(s.row, s.field) for s in selections}) != len(selections):
            raise AppError("duplicate_field", "Choose a different row for repeated fields", 422)
        if any(s.end - s.start > 1024 for s in selections):
            raise AppError("field_length", "Select at most 1024 characters per field", 422)
        try:
            result = KundaliSource.from_verified(verified, selections)
        except ValueError:
            raise AppError("invalid_source", "Refresh verified text and select again", 409) from None
        if change:
            record.fields = FieldReview(revision=current.revision + 1, selections=selections)
        return result.model_copy(update={"revision": record.fields.revision})

    async def close(self) -> None:
        self._documents.clear()
