import os

import psycopg

TABLES = ("documents", "pages", "candidates", "decisions", "field_reviews")


def check_database() -> None:
    """Validate runtime permissions before selecting persistent storage."""
    url = os.getenv("DATABASE_URL")
    if url is None:
        return
    try:
        if not url.strip():
            raise ValueError
        with psycopg.connect(url, connect_timeout=5) as db:
            db.execute("SET LOCAL statement_timeout = '5s'")
            if db.execute(
                "SELECT current_user, version, current_setting('server_encoding') "
                "FROM ingest.schema_version"
            ).fetchall() != [("pa_runtime", 2, "UTF8")]:
                raise ValueError
            for table in TABLES:
                permissions = db.execute(
                    "SELECT has_table_privilege(%s, 'SELECT'), "
                    "has_table_privilege(%s, 'INSERT'), "
                    "has_table_privilege(%s, 'UPDATE,DELETE,TRUNCATE')",
                    (f"ingest.{table}",) * 3,
                ).fetchone()
                if permissions != (True, True, False):
                    raise ValueError
    except (psycopg.Error, ValueError):
        raise RuntimeError("PostgreSQL startup check failed") from None
