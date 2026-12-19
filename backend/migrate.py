"""Run from the backend directory with the migration role."""
import argparse
import os
from pathlib import Path

import psycopg


def migrate(direction: str) -> None:
    if direction not in ("up", "down"):
        raise ValueError("Invalid migration direction")
    script = Path(__file__).parent / "migrations" / f"001_{direction}.sql"
    with psycopg.connect(os.environ["MIGRATION_DATABASE_URL"], connect_timeout=5) as db:
        db.execute("SET LOCAL lock_timeout = '5s'")
        db.execute("SELECT pg_advisory_xact_lock(50101)")
        installed = db.execute(
            "SELECT to_regclass('ingest.schema_version') IS NOT NULL"
        ).fetchone()[0]
        if installed and db.execute(
            "SELECT version FROM ingest.schema_version"
        ).fetchall() != [(1,)]:
            raise RuntimeError("Unexpected migration version")
        if installed != (direction == "up"):
            db.execute(script.read_text(encoding="utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("direction", choices=["up", "down"])
    migrate(parser.parse_args().direction)
