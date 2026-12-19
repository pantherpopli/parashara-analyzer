import os
from uuid import uuid4

import psycopg
import pytest
from fastapi.testclient import TestClient

from app.main import app
from migrate import migrate


@pytest.mark.parametrize("url", ["", "invalid-secret"])
def test_configured_failure_stops_startup(monkeypatch, url):
    monkeypatch.setenv("DATABASE_URL", url)
    with pytest.raises(RuntimeError, match="^PostgreSQL startup check failed$"):
        with TestClient(app):
            pytest.fail("Unexpected startup")


@pytest.mark.skipif(os.getenv("M5B_DISPOSABLE") != "yes", reason="requires isolated Compose project")
def test_disposable_database():
    migrate("up")
    migrate("up")
    migrate("down")
    with pytest.raises(RuntimeError, match="PostgreSQL startup check failed"):
        with TestClient(app):
            pytest.fail("Missing schema")
    migrate("up")
    with TestClient(app) as client:
        assert client.get("/api/v1/health").status_code == 200
    doc, other, candidate, request = (uuid4() for _ in range(4))
    with psycopg.connect(os.environ["DATABASE_URL"], autocommit=True) as db:
        for key in (doc, other):
            db.execute(
                "INSERT INTO ingest.documents VALUES (%s,%s,42,now(),2,'extracted')",
                (key, b"synthetic.pdf"),
            )
        raw = "  पृष्ठ\x00\r\n".encode()
        db.execute("INSERT INTO ingest.pages VALUES (%s,1,%s),(%s,2,%s)", (doc, raw, doc, b""))
        assert db.execute("SELECT raw_text FROM ingest.pages ORDER BY page_number").fetchall() == [
            (raw,), (b"",)
        ]
        db.execute("INSERT INTO ingest.candidates VALUES (%s,%s,1)", (doc, candidate))
        sql = "INSERT INTO ingest.decisions VALUES (%s,%s,%s,%s,%s,%s,NULL,NULL,now())"
        with pytest.raises(psycopg.errors.ForeignKeyViolation):
            db.execute(sql, (other, candidate, 1, uuid4(), request, "accepted"))
        with pytest.raises(psycopg.errors.CheckViolation):
            db.execute(sql, (doc, candidate, 1, uuid4(), request, "corrected"))
        db.execute(sql, (doc, candidate, 1, uuid4(), request, "accepted"))
        with pytest.raises(psycopg.errors.UniqueViolation):
            db.execute(sql, (doc, candidate, 2, uuid4(), request, "accepted"))
        for query in ("DELETE FROM ingest.decisions", "CREATE TABLE ingest.bad (id int)"):
            with pytest.raises(psycopg.errors.InsufficientPrivilege):
                db.execute(query)
        with pytest.raises(psycopg.errors.RaiseException, match="populated"):
            migrate("down")
        assert db.execute("SELECT count(*) FROM ingest.decisions").fetchone() == (1,)
