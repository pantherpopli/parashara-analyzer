from typing import Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, UUID4


ExtractionStatus = Literal["extracted", "no_extractable_text"]


class SourceMetadata(BaseModel):
    model_config = ConfigDict(frozen=True)

    original_filename: str
    media_type: Literal["application/pdf"] = "application/pdf"
    size_bytes: int = Field(gt=0)
    uploaded_at: AwareDatetime


class DocumentSummary(BaseModel):
    model_config = ConfigDict(frozen=True)

    document_id: UUID4
    status: ExtractionStatus
    source: SourceMetadata
    page_count: int = Field(gt=0)


class ExtractedPage(BaseModel):
    model_config = ConfigDict(frozen=True)

    page_number: int = Field(ge=1)
    text: str


class DocumentText(BaseModel):
    model_config = ConfigDict(frozen=True)

    document_id: UUID4
    status: ExtractionStatus
    pages: tuple[ExtractedPage, ...]
