from typing import Literal
from uuid import uuid5

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, UUID4, UUID5, model_validator

from app.schemas.pdf_documents import DocumentText, ExtractionStatus

MAX_CORRECTED_BYTES = 8 * 1024 * 1024

Decision = Literal["accepted", "rejected", "corrected"]
VerificationStatus = Literal["pending", "accepted", "rejected", "corrected"]


class Candidate(BaseModel):
    model_config = ConfigDict(frozen=True)

    candidate_id: UUID5
    source_document_id: UUID4
    source_page_number: int = Field(ge=1)
    field_type: Literal["generic_text"] = "generic_text"
    raw_value: str


def candidates_from_text(text: DocumentText) -> tuple[Candidate, ...]:
    if text.status == "no_extractable_text":
        return ()
    return tuple(
        Candidate(
            candidate_id=uuid5(text.document_id, f"generic_text:page:{page.page_number}"),
            source_document_id=text.document_id,
            source_page_number=page.page_number,
            raw_value=page.text,
        )
        for page in text.pages
        if page.text.strip()
    )


class VerificationSubmission(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)

    candidate_id: UUID5
    request_id: UUID4
    expected_version: int = Field(ge=0, strict=True)
    decision: Decision
    corrected_value: str | None = None
    reason: str | None = Field(default=None, max_length=500)

    @model_validator(mode="after")
    def validate_decision_fields(self) -> "VerificationSubmission":
        if self.decision == "corrected":
            if not self.corrected_value or not self.corrected_value.strip():
                raise ValueError("A correction requires nonblank text")
            if len(self.corrected_value.encode("utf-8")) > MAX_CORRECTED_BYTES:
                raise ValueError("Corrected text exceeds the byte limit")
        elif self.corrected_value is not None:
            raise ValueError("Only a correction may supply corrected text")
        if self.reason is not None:
            self.reason.encode("utf-8")
        return self


class VerificationDecision(BaseModel):
    model_config = ConfigDict(frozen=True)

    decision_id: UUID4
    candidate_id: UUID5
    request_id: UUID4
    decision: Decision
    corrected_value: str | None
    reason: str | None
    timestamp: AwareDatetime
    version: int = Field(ge=1)


class CandidateView(Candidate):
    verification_status: VerificationStatus
    version: int = Field(ge=0)
    history: tuple[VerificationDecision, ...] | None = None


class CandidateList(BaseModel):
    document_id: UUID4
    extraction_status: ExtractionStatus
    candidates: tuple[CandidateView, ...]


class VerifiedValue(BaseModel):
    candidate_id: UUID5
    source_document_id: UUID4
    source_page_number: int
    decision_id: UUID4
    version: int
    status: Literal["accepted", "corrected"]
    value: str


class VerifiedText(BaseModel):
    document_id: UUID4
    verified: tuple[VerifiedValue, ...]
