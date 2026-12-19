# Backend

FastAPI backend for Parashara Analyzer.

The M3 health and error contracts are available. Existing M4 document routes
use the `/api/v1/documents` prefix. The extract and parse stubs return a
structured 404 for unknown IDs and a structured 501 for known records.

With DATABASE_URL configured, FastAPI persists document metadata, extracted
pages, candidates and verification history in PostgreSQL. Without it each
worker uses a separate in-memory store which clears at shutdown.

Use `GET /api/v1/documents?offset=0&limit=20` for newest-first summaries
under the documents key. The maximum limit is 50. The library has no user
isolation or authentication. Keep it on loopback with synthetic documents.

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
CPU or memory isolation during parsing. PDF bytes are temporary. Records have
no automatic expiry or aggregate storage cap. Use synthetic inputs and keep the development backend on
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
records no reviewer identity. In PostgreSQL, decisions are append-only
and request IDs survive server restarts.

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

## Local PostgreSQL 17 (M5B)

Use Docker Desktop with Linux containers and a Python environment installed
from requirements.txt. From the backend directory in PowerShell run

```powershell
.\.venv\Scripts\python.exe local_db.py
.\.venv\Scripts\python.exe -m uvicorn app.main:app --env-file .env.runtime --host 127.0.0.1
```

The first command starts Compose project `parashara-local`, applies migrations
001 and 002 and checks access. Repeat it after stopping Docker. The database listens
on 127.0.0.1 port 55432. Keep the generated, Git-ignored .env.db and
.env.runtime private. The first holds local bootstrap passwords and must stay
paired with the volume. Only the second belongs in the API process. Existing
environment variables take precedence over Uvicorn's env file.

With DATABASE_URL unset, the default backend runs without PostgreSQL.
Setting it requires a working pa_runtime connection and schema version 2 at
startup. A blank value fails. A storage failure returns an error without
switching to memory. Earlier memory-only sessions are not migrated.

For a separately provisioned database use the roles and schema from
migrations/bootstrap.sql and supply MIGRATION_DATABASE_URL for pa_migrate.
Run `python migrate.py up` to install the transactional schema. The down
command is for empty test schemas only and refuses populated documents.
Use `python test_postgres.py` to exercise up, down, up and the PostgreSQL verification and recovery
suite on a randomly named Compose project. It removes its own test volume.
Add `--flutter` to run the live Flutter host workflow against that database.
For the default backend suite, run `python -m pytest tests -q` with DATABASE_URL unset.

Stop the development container while preserving its volume with

```powershell
docker compose --env-file .env.db -p parashara-local stop
```

## Kundali field review

After updating an earlier local database, run local_db.py again before
starting the API. Migration 002 adds append-only field review revisions.

GET /api/v1/documents/{document_id}/fields returns the latest active fields.
PUT on the same path confirms a complete replacement sheet. Send the current
revision and an array named selections. Each entry specifies field, row,
candidate_id, decision_id, start and end. Offsets count Unicode code points
in the accepted or corrected value and exclude the end. The API resolves
the text from the verified decision. Only the references are stored.

Each row can hold one selection per field. The limits are 512 selections
per report, 1024 characters per selection and row numbers 1 through 999.
An empty selection list clears the active sheet. Older revisions remain.
Superseding a decision hides its fields. Re-select them after review.
A stale revision or invalid source returns 409. Reload before retrying.
Field mapping records the reviewer's interpretation without independently
checking or calculating astrological values.
