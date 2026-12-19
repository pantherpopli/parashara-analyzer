from tempfile import TemporaryFile
from typing import BinaryIO

from app.core.errors import AppError
from app.schemas.pdf_documents import ExtractedPage
from app.services.pdf_parser import PDFParser

MAX_PDF_BYTES = 50 * 1024 * 1024
MAX_MULTIPART_BYTES = MAX_PDF_BYTES + 64 * 1024
COPY_CHUNK_BYTES = 64 * 1024


def process_pdf(source: BinaryIO) -> tuple[int, tuple[ExtractedPage, ...]]:
    """Copy and extract in a worker thread. The temporary file owns no client path."""
    try:
        with TemporaryFile(mode="w+b") as temporary:
            size = 0
            header = bytearray()
            while chunk := source.read(min(COPY_CHUNK_BYTES, MAX_PDF_BYTES + 1 - size)):
                size += len(chunk)
                if size > MAX_PDF_BYTES:
                    raise AppError("upload_too_large", "PDF exceeds the upload size limit", 413)
                header.extend(chunk[: max(0, 5 - len(header))])
                temporary.write(chunk)

            if not size:
                raise AppError("validation_error", "Upload must not be empty", 422)
            if header != b"%PDF-":
                raise AppError("unsupported_media_type", "A PDF file is required", 415)

            temporary.seek(0)
            pages = PDFParser().parse(temporary)
    except OSError:
        raise AppError("internal_error", "An unexpected error occurred", 500) from None
    return size, pages
