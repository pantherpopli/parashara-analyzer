"""M6 source-only field selections. No inference, normalization or computation."""
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, UUID4, UUID5

from app.schemas.document_verification import VerifiedText

FieldName = Literal[
    "birth_date", "birth_time", "birth_place", "time_zone",
    "chart", "planet", "longitude", "sign", "house", "nakshatra", "pada",
    "vimshottari_lord", "vimshottari_start", "vimshottari_end",
]


class FieldSelection(BaseModel):
    """Human-selected half-open Python character offsets in a reviewed value."""

    model_config = ConfigDict(frozen=True, extra="forbid")
    row: int = Field(default=1, ge=1, le=999, strict=True)
    field: FieldName
    candidate_id: UUID5
    decision_id: UUID4
    start: int = Field(ge=0, strict=True)
    end: int = Field(gt=0, strict=True)


class SourceField(BaseModel):
    model_config = ConfigDict(frozen=True, extra="forbid")
    selection: FieldSelection
    page: int = Field(ge=1)
    version: int = Field(ge=1)
    review: Literal["accepted", "corrected"]
    value: str


class KundaliSource(BaseModel):
    model_config = ConfigDict(frozen=True, extra="forbid")
    document_id: UUID4
    revision: int = 0
    fields: tuple[SourceField, ...]

    @classmethod
    def from_verified(cls, snapshot: VerifiedText, selections: tuple[FieldSelection, ...]):
        """Resolve against the server's current verified projection, never client text."""
        values = {(v.candidate_id, v.decision_id): v for v in snapshot.verified}
        fields = []
        for span in selections:
            row = values.get((span.candidate_id, span.decision_id))
            if row is None or row.source_document_id != snapshot.document_id:
                raise ValueError("Missing or superseded field source")
            if not span.start < span.end <= len(row.value):
                raise ValueError("Invalid field range")
            value = row.value[span.start:span.end]
            if not value.strip():
                raise ValueError("Blank field selection")
            fields.append(SourceField(
                selection=span, page=row.source_page_number, version=row.version,
                review=row.status, value=value,
            ))
        return cls(document_id=snapshot.document_id, fields=tuple(fields))


class FieldReview(BaseModel):
    model_config = ConfigDict(extra="forbid", frozen=True)
    revision: int = Field(ge=0, strict=True)
    selections: tuple[FieldSelection, ...] = Field(max_length=512)
