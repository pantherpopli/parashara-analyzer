import logging
from threading import Lock
from typing import BinaryIO

from pypdf import PdfReader

from app.core.errors import AppError
from app.schemas.pdf_documents import ExtractedPage

MAX_PAGES = 500
MAX_TEXT_BYTES = 8 * 1024 * 1024
_extraction_lock = Lock()

# Library diagnostics may include data from the PDF.
_pdf_logger = logging.getLogger("pypdf")
_pdf_logger.addHandler(logging.NullHandler())
_pdf_logger.propagate = False


class PDFParser:
    def parse(self, source: BinaryIO) -> tuple[ExtractedPage, ...]:
        with _extraction_lock:
            try:
                with PdfReader(source, strict=True) as reader:
                    if reader.is_encrypted:
                        raise AppError("unsupported_pdf", "Encrypted PDFs are unsupported", 422)
                    page_count = len(reader.pages)
                    if not page_count:
                        raise AppError("unsupported_pdf", "PDF has no pages", 422)
                    if page_count > MAX_PAGES:
                        raise AppError("pdf_processing_limit", "PDF exceeds the page limit", 422)

                    pages = []
                    text_bytes = 0
                    for page_number, page in enumerate(reader.pages, start=1):
                        text = page.extract_text() or ""
                        text_bytes += len(text.encode("utf-8"))
                        if text_bytes > MAX_TEXT_BYTES:
                            raise AppError(
                                "pdf_processing_limit", "PDF exceeds the extracted text limit", 422
                            )
                        pages.append(ExtractedPage(page_number=page_number, text=text))
                    return tuple(pages)
            except AppError:
                raise
            except OSError:
                raise AppError("internal_error", "An unexpected error occurred", 500) from None
            except Exception:
                # Malformed PDF objects can raise errors outside pypdf's exception hierarchy.
                raise AppError("invalid_pdf", "PDF could not be parsed or extracted", 422) from None
