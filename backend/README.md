# Backend

FastAPI backend for Parashara Analyzer.

The M3 health and error contracts are available. Existing M4 document routes
use the `/api/v1/documents` prefix. The extract and parse stubs return a
structured 404 for unknown IDs and a structured 501 for known records.

FastAPI creates one in-memory document store per application lifespan and
clears it on shutdown. The state is process-local and is not shared across
multiple Uvicorn workers.

Upload a PDF as the single multipart file field `file` at
`POST /api/v1/documents/upload`. A successful upload returns HTTP 201,
a document summary, and a Location header for
`GET /api/v1/documents/{document_id}`. Use
`GET /api/v1/documents/{document_id}/text` for the extracted strings in
original page order. Blank and image-only PDFs have status
`no_extractable_text`. Extracted text is unverified. The source filename
is untrusted display metadata. Successful upload and retrieval responses
use `Cache-Control: no-store`.

The PDF limit is 50 MiB. The streamed multipart body limit is 50 MiB plus
64 KiB. Encrypted, malformed, and zero-page PDFs are rejected. Extraction
runs one operation at a time per process and retains up to 500 pages and
8 MiB of UTF-8 text per document. These development limits do not guarantee
CPU or memory isolation during parsing. PDF bytes are temporary. Records
and extracted text stay in memory until shutdown, with no aggregate memory
cap or expiry. Use synthetic inputs and keep the development backend on
loopback. Public uploads are outside this development setup.

## Human verification

`GET /api/v1/documents/{document_id}/candidates` lists generic text candidates
in source page order. Each nonblank page yields one stable UUIDv5 candidate
with its original page number and exact extracted text. Add
`?include_history=true` to include the ordered decision records.

`POST /api/v1/documents/{document_id}/verify` takes `candidate_id`,
`request_id` (a client-generated UUIDv4), `expected_version` (initially zero),
and `decision` (`accepted`, `rejected`, or `corrected`). Only
`corrected` takes a required, nonblank `corrected_value`. A `reason` is
optional. A new decision returns HTTP 201. An exact retry returns HTTP 200
and the original decision. A stale version or a reused request ID with
different input returns HTTP 409. Request IDs are unique per document.

`GET /api/v1/documents/{document_id}/verified` projects the latest accepted
or corrected value per candidate. Pending and rejected values are excluded.
Original extracted text remains available through the text endpoint.
Verification responses carry `Cache-Control: no-store` on success.

Reasons are limited to 500 characters and each correction to 8 MiB of UTF-8.
Each document can retain up to 1,000 decisions and 16 MiB of UTF-8 correction
text across its full history, including superseded corrections. Accept and
reject decisions use no correction bytes. New decisions that exceed their
applicable history limit return HTTP 409 with `verification_history_limit`.
Exact retries remain available at either limit. The verification JSON body
is capped at 48 MiB plus 64 KiB to accommodate escaped text. The history
records no reviewer identity and lasts until the single-worker backend
shuts down.

OpenAPI / Swagger UI is available at `/docs` when the server is running.

## Local setup (Windows)

From the `backend` directory:

```text
python -m venv .venv
.\.venv\Scripts\Activate.ps1
python -m pip install --upgrade pip
pip install -r requirements.txt
```

Copy `.env.example` to `.env` if you need local overrides. Do not commit `.env`.

## Run tests

```text
pytest
```

Compile / import check:

```text
python -m compileall app tests
```

## Start the server

```text
uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 1
```

Health check:

```text
GET http://127.0.0.1:8000/api/v1/health
```

Expected: HTTP 200 JSON with `status`, `service`, `version`, and
`astrology_engine` set to `not_implemented`.
