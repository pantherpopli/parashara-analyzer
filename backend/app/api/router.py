from collections.abc import AsyncIterator
from datetime import datetime, timezone
from typing import Annotated
from uuid import uuid4

from fastapi import Query, APIRouter, Depends, Request, Response
from python_multipart.exceptions import MultipartParseError
from python_multipart.multipart import parse_options_header
from starlette.concurrency import run_in_threadpool
from starlette.datastructures import FormData, UploadFile
from starlette.formparsers import MultiPartException, MultiPartParser

from app.api.documents_router import DocumentId, Store
from app.core.errors import AppError
from app.schemas.document_verification import candidates_from_text
from app.schemas.pdf_documents import DocumentSummary, DocumentText, SourceMetadata
from app.services.file_upload_handler import MAX_MULTIPART_BYTES, process_pdf

router = APIRouter(tags=["Documents"])


class RequestTooLarge(MultiPartException):
    pass


class UnexpectedPart(MultiPartException):
    pass


class UploadFormParser(MultiPartParser):
    """Apply upload policy around Starlette's multipart parser."""

    complete = False

    def on_headers_finished(self) -> None:
        # Reject extra parts before Starlette opens additional spool files.
        if self.items:
            raise UnexpectedPart("Only one file part is allowed")
        super().on_headers_finished()
        if self._current_part.field_name != "file" or self._current_part.file is None:
            raise UnexpectedPart("Expected a file part named file")

    def on_end(self) -> None:
        self.complete = True
        super().on_end()

    async def parse(self) -> FormData:
        try:
            form = await super().parse()
            if not self.complete:
                raise MultiPartException("Incomplete multipart body")
            return form
        except BaseException:
            # Starlette 0.50 only closes its spools for MultiPartException.
            # Decoder errors and disconnects also need cleanup.
            for spool in self._files_to_close_on_error:
                spool.close()
            raise


async def bounded_body(request: Request) -> AsyncIterator[bytes]:
    received = 0
    async for chunk in request.stream():
        received += len(chunk)
        if received > MAX_MULTIPART_BYTES:
            raise RequestTooLarge("Multipart body exceeds the limit")
        # Keep individual parser writes small, including for ASGI transports
        # that deliver an entire request body in one chunk.
        for offset in range(0, len(chunk), 64 * 1024):
            yield chunk[offset : offset + 64 * 1024]


@router.post(
    "/upload",
    status_code=201,
    response_model=DocumentSummary,
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                "multipart/form-data": {
                    "schema": {
                        "type": "object",
                        "properties": {"file": {"type": "string", "format": "binary"}},
                        "required": ["file"],
                        "additionalProperties": False,
                    }
                }
            },
        }
    },
)
async def upload_pdf(request: Request, response: Response, store: Store) -> DocumentSummary:
    media_type, _ = parse_options_header(request.headers.get("content-type"))
    if media_type.lower() != b"multipart/form-data":
        raise AppError("unsupported_media_type", "Expected multipart/form-data", 415)

    try:
        form = await UploadFormParser(
            request.headers, bounded_body(request), max_files=1, max_fields=1
        ).parse()
    except RequestTooLarge:
        raise AppError("upload_too_large", "Multipart body exceeds the upload size limit", 413) from None
    except UnexpectedPart:
        raise AppError("validation_error", "Expected exactly one file part named file", 422) from None
    except (MultiPartException, MultipartParseError):
        raise AppError("invalid_multipart", "Malformed multipart request", 400) from None

    try:
        file = form.get("file")
        if len(form) != 1 or not isinstance(file, UploadFile) or not file.filename:
            raise AppError("validation_error", "Expected exactly one file part named file", 422)
        filename = file.filename
        size, pages = await run_in_threadpool(process_pdf, file.file)
    finally:
        await form.close()

    document_id = uuid4()
    status = "extracted" if any(page.text.strip() for page in pages) else "no_extractable_text"
    summary = DocumentSummary(
        document_id=document_id,
        status=status,
        page_count=len(pages),
        source=SourceMetadata(
            original_filename=filename, size_bytes=size, uploaded_at=datetime.now(timezone.utc)
        ),
    )
    text = DocumentText(document_id=document_id, status=status, pages=pages)
    await store.save_document(
        str(document_id),
        {"summary": summary, "text": text, "candidates": candidates_from_text(text)},
    )
    response.headers["Location"] = f"/api/v1/documents/{document_id}"
    response.headers["Cache-Control"] = "no-store"
    return summary


async def retrieve_document(document_id: DocumentId, store: Store) -> dict:
    record = await store.get_document(str(document_id))
    if record is not None and "summary" in record:
        return record
    raise AppError("not_found", "Document not found", 404)


@router.get("")
async def list_documents(
    store: Store, response: Response,
    offset: Annotated[int, Query(ge=0, le=2147483647)] = 0,
    limit: Annotated[int, Query(ge=1, le=50)] = 20,
) -> dict[str, list[DocumentSummary]]:
    response.headers["Cache-Control"] = "no-store"
    return {"documents": await store.list_documents(offset, limit)}


@router.get("/{document_id}", response_model=DocumentSummary)
async def get_document(
    response: Response, record: Annotated[dict, Depends(retrieve_document)]
) -> DocumentSummary:
    response.headers["Cache-Control"] = "no-store"
    return record["summary"]


@router.get("/{document_id}/text", response_model=DocumentText)
async def get_text(
    response: Response, record: Annotated[dict, Depends(retrieve_document)]
) -> DocumentText:
    response.headers["Cache-Control"] = "no-store"
    return record["text"]
