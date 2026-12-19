# M5A PostgreSQL design

The PostgreSQL implementation lives in `backend/app/db/pg_store.py`.
Without DATABASE_URL the API uses the in-memory document store. Flutter only talks to FastAPI.

## Logical schema

All columns are required except correction and reason. Use a UTF-8 database,
application-generated UUIDs and timezone-aware timestamps. Store arbitrary
source strings as UTF-8 bytea where noted to preserve embedded NUL, spacing
and line endings. Decode strictly at the repository boundary.

| Relation | Columns | Keys and constraints |
| --- | --- | --- |
| documents | document_id uuid, original_filename bytea, size_bytes bigint, uploaded_at timestamptz, page_count integer, status text | Primary key document_id. Size 1 through 52428800, pages 1 through 500. Status extracted or no_extractable_text. Media type is always application/pdf. |
| pages | document_id uuid, page_number integer, raw_text bytea | Primary key (document_id, page_number). Reference documents. Number from 1 through 500. Keep empty pages. |
| candidates | document_id uuid, candidate_id uuid, page_number integer | Primary key (document_id, candidate_id). Unique (document_id, page_number) referencing pages. One generic_text candidate per nonblank page. |
| decisions | document_id uuid, candidate_id uuid, version bigint, decision_id uuid, request_id uuid, decision text, corrected_value bytea nullable, reason bytea nullable, decided_at timestamptz | Primary key (document_id, candidate_id, version) referencing candidates on the first two columns. Unique decision_id and unique (document_id, request_id). Version starts at 1. |

Index documents on (uploaded_at DESC, document_id DESC) for stable library
pagination. The decision primary key supports ordered history and latest-version
lookups. Allow accepted, rejected and corrected only. Require a correction of
1 through 8388608 bytes exactly when corrected. Keep the existing Pydantic
checks for nonblank corrections and the 500-character reason limit.

## Transactions and reads

1. Parse outside the transaction. Insert document, contiguous pages and candidates
   atomically. Check page count, total extracted bytes (8 MiB), and extraction
   status against the pages. Reuse candidates_from_text for UUIDv5 generation
   and whitespace rules. Roll back the entire upload on failure. Discard PDF bytes.
2. At READ COMMITTED take a transaction advisory lock keyed by the canonical
   document ID before checking request IDs. All decision writers take this
   lock because the runtime role lacks UPDATE privileges for row locking. For an existing request
   compare candidate, expected version (stored version minus one), decision,
   correction and reason exactly. Return the original decision with 200 on
   a match or 409 on conflict, even if newer decisions exist.
3. For new requests preserve the existing no-candidates and missing-candidate
   errors. Compare expected version with the latest version or zero. Reject
   stale input with 409. Under the same lock enforce 1000 decisions and
   16 MiB cumulative corrections per document. Append version plus one and
   commit before returning 201. Never overwrite a decision.
4. Read immutable source rows and fetch all decisions in a single ordered
   statement for a consistent view of the append-only history.
   Join candidates to their source pages in page order. No decision means
   pending. The latest acceptance exposes exact raw text, correction exposes
   corrected text, and rejection omits the candidate from verified output.
   Keep all previous decisions available in version order.

## Rollout and acceptance

M5B should use a separate migration role and a runtime role limited to reads
and inserts. Load connection details outside Git. Test migration up, down on
an empty disposable database, and up again. Fail startup on a configured
database error. Never silently fall back to memory. Existing volatile records
cannot be recovered after shutdown.

M5C through M5E must test restart recovery, partial upload rollback, byte-exact
Unicode and blank pages, cross-document references, replay after a later edit,
and races from two connections. Identical races produce 201 and 200 with one
row. Different requests at the same version produce 201 and 409. Test limits
across multiple candidates. Run the live Flutter suite against PostgreSQL.

Keep development local and synthetic. Exclude filenames, content, corrections,
reasons and credentials from logs. Before real reports, define ownership,
access checks, retention, deletion and backup recovery. Future calculated data,
rules, remedies and AI explanations need separate records with provenance.
