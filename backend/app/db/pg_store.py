"""PostgreSQL document repository. Each operation owns one transaction."""
from uuid import UUID

import psycopg
from psycopg.rows import dict_row
from psycopg.types.json import Jsonb
from app.schemas.source_fields import FieldReview
from starlette.concurrency import run_in_threadpool

from app.core.errors import AppError
from app.db.document_store import DocumentRecord, DocumentStore
from app.schemas.document_verification import Candidate, VerificationDecision, VerificationSubmission
from app.schemas.pdf_documents import DocumentSummary, DocumentText, ExtractedPage, SourceMetadata


def summary(row):
    return DocumentSummary(
        document_id=row["document_id"], status=row["status"], page_count=row["page_count"],
        source=SourceMetadata(
            original_filename=row["original_filename"].decode(), size_bytes=row["size_bytes"],
            uploaded_at=row["uploaded_at"],
        ),
    )


class PostgresStore(DocumentStore):
    def __init__(self, url):
        self._url = url

    async def close(self):
        # No connections survive a transaction.
        pass

    def _transaction(self, operation, *args):
        try:
            with psycopg.connect(self._url, row_factory=dict_row, connect_timeout=5) as db:
                db.execute("SET TRANSACTION ISOLATION LEVEL READ COMMITTED")
                db.execute("SET LOCAL statement_timeout = '20s'")
                return operation(db, *args)
        except psycopg.Error:
            raise AppError("document_store_unavailable", "Document storage unavailable", 503) from None

    async def list_documents(self, offset, limit):
        def read(db):
            return [summary(row) for row in db.execute(
                "SELECT * FROM ingest.documents ORDER BY uploaded_at DESC, document_id DESC "
                "LIMIT %s OFFSET %s", (limit, offset)
            )]
        return await run_in_threadpool(self._transaction, read)

    async def save_document(self, document_id, data):
        def save(db):
            item = data["summary"]
            source = item.source
            pages = data["text"].pages
            if (str(item.document_id) != document_id or len(pages) != item.page_count
                    or any(p.page_number != i for i, p in enumerate(pages, 1))
                    or sum(len(p.text.encode()) for p in pages) > 8 * 1024 * 1024
                    or (item.status == "extracted") != any(p.text.strip() for p in pages)):
                raise ValueError("Inconsistent upload")
            db.execute(
                "INSERT INTO ingest.documents (document_id, original_filename, size_bytes, "
                "uploaded_at, page_count, status) VALUES (%s,%s,%s,%s,%s,%s)",
                (item.document_id, source.original_filename.encode(), source.size_bytes,
                 source.uploaded_at, item.page_count, item.status),
            )
            with db.cursor() as cursor:
                cursor.executemany(
                    "INSERT INTO ingest.pages (document_id,page_number,raw_text) VALUES (%s,%s,%s)",
                    [(item.document_id, p.page_number, p.text.encode()) for p in pages],
                )
                cursor.executemany(
                    "INSERT INTO ingest.candidates (document_id,candidate_id,page_number) "
                    "VALUES (%s,%s,%s)",
                    [(item.document_id, c.candidate_id, c.source_page_number) for c in data["candidates"]],
                )
        await run_in_threadpool(self._transaction, save)

    async def get_document(self, document_id):
        try:
            key = UUID(document_id)
        except ValueError:
            return None

        def read(db):
            row = db.execute("SELECT * FROM ingest.documents WHERE document_id=%s", (key,)).fetchone()
            if not row:
                return None
            item = summary(row)
            pages = tuple(ExtractedPage(page_number=p["page_number"], text=p["raw_text"].decode())
                          for p in db.execute("SELECT page_number,raw_text FROM ingest.pages "
                                              "WHERE document_id=%s ORDER BY page_number", (key,)))
            return {"summary": item, "text": DocumentText(document_id=key, status=item.status, pages=pages)}
        return await run_in_threadpool(self._transaction, read)

    @staticmethod
    def _review(db, key):
        row = db.execute("SELECT status FROM ingest.documents WHERE document_id=%s", (key,)).fetchone()
        if not row:
            raise AppError("not_found", "Document not found", 404)
        record = DocumentRecord(source=row, candidates={})
        for c in db.execute(
            "SELECT candidate_id,page_number,raw_text FROM ingest.candidates "
            "JOIN ingest.pages USING(document_id,page_number) WHERE document_id=%s ORDER BY page_number",
            (key,),
        ):
            record.candidates[c["candidate_id"]] = Candidate(
                candidate_id=c["candidate_id"], source_document_id=key,
                source_page_number=c["page_number"], raw_value=c["raw_text"].decode(),
            )
        for d in db.execute(
            "SELECT * FROM ingest.decisions WHERE document_id=%s ORDER BY version", (key,)
        ):
            record.correction_history_bytes += len(d["corrected_value"] or b"")
            for field in ("corrected_value", "reason"):
                if d[field] is not None:
                    d[field] = d[field].decode()
            decision = VerificationDecision(
                timestamp=d["decided_at"], **{k: d[k] for k in VerificationDecision.model_fields if k != "timestamp"}
            )
            command = VerificationSubmission(
                candidate_id=decision.candidate_id, request_id=decision.request_id,
                expected_version=decision.version - 1, decision=decision.decision,
                corrected_value=decision.corrected_value, reason=decision.reason,
            )
            record.history.setdefault(decision.candidate_id, []).append(decision)
            record.requests[decision.request_id] = (command, decision)
        return record

    async def verification_snapshot(self, document_id):
        record = await run_in_threadpool(self._transaction, self._review, UUID(document_id))
        return record.source["status"], tuple(
            (candidate, tuple(record.history.get(key, ())))
            for key, candidate in record.candidates.items()
        )

    async def record_decision(self, document_id, submission):
        def write(db):
            # SELECT FOR UPDATE requires UPDATE permission. Serialize writers
            # per document without granting mutation rights to the API.
            db.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))", (document_id,))
            record = self._review(db, UUID(document_id))
            d, created = self.apply_decision(record, submission)
            if created:
                db.execute(
                    "INSERT INTO ingest.decisions (document_id,candidate_id,version,decision_id,"
                    "request_id,decision,corrected_value,reason,decided_at) "
                    "VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",
                    (document_id, d.candidate_id, d.version, d.decision_id, d.request_id, d.decision,
                     d.corrected_value.encode() if d.corrected_value is not None else None,
                     d.reason.encode() if d.reason is not None else None, d.timestamp),
                )
            return d, created
        return await run_in_threadpool(self._transaction, write)

    async def source_fields(self, document_id, change=None):
        def resolve(db):
            db.execute("SELECT pg_advisory_xact_lock(hashtextextended(%s, 0))", (document_id,))
            record = self._review(db, UUID(document_id))
            row = db.execute(
                "SELECT revision,selections FROM ingest.field_reviews WHERE document_id=%s "
                "ORDER BY revision DESC LIMIT 1", (document_id,),
            ).fetchone()
            if row:
                record.fields = FieldReview.model_validate(row)
            result = self.resolve_fields(document_id, record, change)
            if change:
                db.execute(
                    "INSERT INTO ingest.field_reviews (document_id,revision,selections) VALUES (%s,%s,%s)",
                    (document_id, result.revision, Jsonb(change.model_dump(mode="json")["selections"])),
                )
            return result
        return await run_in_threadpool(self._transaction, resolve)
