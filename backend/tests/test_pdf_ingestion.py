from io import BytesIO
from uuid import UUID, uuid4

import httpx
import pytest
from pypdf import PdfReader, PdfWriter
from pypdf.generic import (
    DecodedStreamObject,
    DictionaryObject,
    NameObject,
    NumberObject,
)
from starlette import formparsers

from app.api import router as upload_api
from app.main import app
from app.services import file_upload_handler, pdf_parser

UPLOAD = "/api/v1/documents/upload"


def pdf_bytes(*contents: str, encrypted: bool = False, image: bool = False) -> bytes:
    writer = PdfWriter()
    for content in contents:
        page = writer.add_blank_page(width=100, height=100)
        resources = DictionaryObject()
        if content:
            resources[NameObject("/Font")] = DictionaryObject({
                NameObject("/F1"): DictionaryObject({
                    NameObject("/Type"): NameObject("/Font"),
                    NameObject("/Subtype"): NameObject("/Type1"),
                    NameObject("/BaseFont"): NameObject("/Helvetica"),
                })
            })
            stream = DecodedStreamObject()
            stream.set_data(f"BT /F1 12 Tf 10 30 Td ({content}) Tj ET".encode("ascii"))
            page[NameObject("/Contents")] = writer._add_object(stream)
        if image:
            pixel = DecodedStreamObject()
            pixel.set_data(b"\x00")
            pixel.update({
                NameObject("/Type"): NameObject("/XObject"),
                NameObject("/Subtype"): NameObject("/Image"),
                NameObject("/Width"): NumberObject(1),
                NameObject("/Height"): NumberObject(1),
                NameObject("/ColorSpace"): NameObject("/DeviceGray"),
                NameObject("/BitsPerComponent"): NumberObject(8),
            })
            resources[NameObject("/XObject")] = DictionaryObject({
                NameObject("/Im1"): writer._add_object(pixel),
            })
            stream = DecodedStreamObject()
            stream.set_data(b"q 50 0 0 50 0 0 cm /Im1 Do Q")
            page[NameObject("/Contents")] = writer._add_object(stream)
        page[NameObject("/Resources")] = resources
    if encrypted:
        writer.encrypt("synthetic")
    output = BytesIO()
    writer.write(output)
    return output.getvalue()


def upload(client, data: bytes):
    return client.post(UPLOAD, files={"file": ("sample.dat", data, "application/octet-stream")})


def test_pdf_round_trip_preserves_exact_page_text(client) -> None:
    data = pdf_bytes("  First page  ", "", "Last page")
    response = upload(client, data)
    assert response.status_code == 201
    summary = response.json()
    document_id = summary["document_id"]
    assert UUID(document_id).version == 4
    assert summary["status"] == "extracted"
    assert summary["page_count"] == 3
    assert summary["source"] == {
        "original_filename": "sample.dat",
        "media_type": "application/pdf",
        "size_bytes": len(data),
        "uploaded_at": summary["source"]["uploaded_at"],
    }
    assert summary["source"]["uploaded_at"].endswith("Z")
    location = response.headers["location"]
    assert location == f"/api/v1/documents/{document_id}"
    metadata = client.get(location)
    text = client.get(f"{location}/text")
    assert metadata.status_code == text.status_code == 200
    assert metadata.json() == summary
    assert all(result.headers["cache-control"] == "no-store" for result in (response, metadata, text))
    with PdfReader(BytesIO(data), strict=True) as reader:
        expected = [
            {"page_number": index, "text": page.extract_text() or ""}
            for index, page in enumerate(reader.pages, start=1)
        ]
    assert expected[0]["text"] == "  First page  "
    assert text.json() == {"document_id": document_id, "status": "extracted", "pages": expected}


@pytest.mark.parametrize("image", [False, True], ids=["blank", "image-only"])
def test_valid_pdf_without_text_is_retrievable(client, image: bool) -> None:
    response = upload(client, pdf_bytes("", image=image))
    assert response.status_code == 201
    assert response.json()["status"] == "no_extractable_text"
    text = client.get(response.headers["location"] + "/text").json()
    assert text["status"] == "no_extractable_text"
    assert text["pages"] == [{"page_number": 1, "text": ""}]


@pytest.mark.parametrize(
    ("data", "status", "code"),
    [
        (b"%PDF-1.7\nmalformed", 422, "invalid_pdf"),
        (pdf_bytes("", encrypted=True), 422, "unsupported_pdf"),
        (pdf_bytes(), 422, "unsupported_pdf"),
        (b"other file format", 415, "unsupported_media_type"),
        (b"", 422, "validation_error"),
    ],
    ids=["malformed", "encrypted", "zero-page", "non-pdf", "empty"],
)
def test_rejected_files_do_not_create_records(client, data, status, code) -> None:
    response = upload(client, data)
    assert response.status_code == status
    assert response.json()["code"] == code
    assert app.state.document_store._documents == {}


@pytest.mark.parametrize("extra", ["duplicate", "field", "other-file"])
def test_rejects_extra_multipart_parts(client, extra: str) -> None:
    parts = [("file", ("sample.pdf", pdf_bytes("")))]
    parts.append({
        "duplicate": ("file", ("duplicate.pdf", b"duplicate")),
        "field": ("description", (None, "unexpected")),
        "other-file": ("another", ("another.pdf", b"unexpected")),
    }[extra])
    response = client.post(UPLOAD, files=parts)
    assert response.status_code == 422
    assert response.json()["code"] == "validation_error"
    assert app.state.document_store._documents == {}


def test_file_size_boundary(client) -> None:
    prefix, marker, suffix = pdf_bytes("").rpartition(b"startxref")
    assert marker
    # The cross-reference offsets precede this padding and remain valid.
    padding = 50 * 1024 * 1024 - len(prefix) - len(marker) - len(suffix)
    data = prefix + b" " * (padding - 1) + b"\n" + marker + suffix
    assert upload(client, data).status_code == 201
    response = upload(client, data + b"x")
    assert response.status_code == 413
    assert response.json()["code"] == "upload_too_large"
    assert len(app.state.document_store._documents) == 1


def test_streaming_body_limit_without_content_length(client, monkeypatch) -> None:
    prefix = b'--test\r\nContent-Disposition: form-data; name="file"; filename="sample.pdf"\r\n\r\n'
    data = pdf_bytes("")
    suffix = b"\r\n--test--\r\n"
    limit = len(prefix) + len(data) + len(suffix)
    monkeypatch.setattr(upload_api, "MAX_MULTIPART_BYTES", limit)

    async def request(over: bool):
        async def body():
            yield prefix
            yield data
            yield suffix + (b"x" if over else b"")
            if over:
                pytest.fail("The application read beyond the limit")

        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://testserver"
        ) as async_client:
            response = await async_client.post(
                UPLOAD, content=body(), headers={"Content-Type": "multipart/form-data; boundary=test"}
            )
            assert "content-length" not in response.request.headers
            return response

    assert client.portal.call(request, False).status_code == 201
    response = client.portal.call(request, True)
    assert response.status_code == 413
    assert response.json()["code"] == "upload_too_large"
    assert len(app.state.document_store._documents) == 1


def test_temporary_files_close_before_publication_and_on_failure(client, monkeypatch) -> None:
    resources = []

    def track(factory):
        def open_file(*args, **kwargs):
            file = factory(*args, **kwargs)
            resources.append(file)
            return file

        return open_file

    monkeypatch.setattr(formparsers, "SpooledTemporaryFile", track(formparsers.SpooledTemporaryFile))
    monkeypatch.setattr(
        file_upload_handler, "TemporaryFile", track(file_upload_handler.TemporaryFile)
    )
    store = app.state.document_store
    original_save = store.save_document

    async def save_document(document_id, data):
        assert len(resources) == 2
        assert all(file.closed for file in resources)
        await original_save(document_id, data)

    monkeypatch.setattr(store, "save_document", save_document)
    assert upload(client, pdf_bytes("sample")).status_code == 201
    assert upload(client, b"%PDF-1.7\ninvalid").status_code == 422
    assert len(resources) == 4
    assert all(file.closed for file in resources)
    assert len(store._documents) == 1


def test_truncated_multipart_is_rejected(client, monkeypatch) -> None:
    spools = []
    original_open = formparsers.SpooledTemporaryFile

    def track_spool(*args, **kwargs):
        file = original_open(*args, **kwargs)
        spools.append(file)
        return file

    monkeypatch.setattr(formparsers, "SpooledTemporaryFile", track_spool)
    response = client.post(
        UPLOAD,
        content=b'--test\r\nContent-Disposition: form-data; name="file"; filename="sample.pdf"\r\n\r\ndata',
        headers={"Content-Type": "multipart/form-data; boundary=test"},
    )
    assert response.status_code == 400
    assert response.json()["code"] == "invalid_multipart"
    assert spools and all(file.closed for file in spools)
    assert app.state.document_store._documents == {}


@pytest.mark.parametrize("suffix", ["", "/text"])
def test_unknown_and_invalid_document_id(client, suffix: str) -> None:
    for document_id in (str(uuid4()), "not-a-uuid"):
        response = client.get(f"/api/v1/documents/{document_id}{suffix}")
        assert response.status_code == 404
        assert response.json()["code"] == "not_found"


def test_page_and_text_ceilings(client, monkeypatch) -> None:
    monkeypatch.setattr(pdf_parser, "MAX_PAGES", 1)
    response = upload(client, pdf_bytes("", ""))
    assert (response.status_code, response.json()["code"]) == (422, "pdf_processing_limit")
    monkeypatch.setattr(pdf_parser, "MAX_TEXT_BYTES", 3)
    response = upload(client, pdf_bytes("four"))
    assert (response.status_code, response.json()["code"]) == (422, "pdf_processing_limit")
    assert app.state.document_store._documents == {}
