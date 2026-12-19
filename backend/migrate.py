"""Run from the backend directory with the migration role."""
import argparse
import os
from pathlib import Path

import psycopg


def migrate(direction: str) -> None:
    if direction not in ("up", "down"):
        raise ValueError("Invalid migration direction")
    scripts = Path(__file__).parent / "migrations"
    with psycopg.connect(os.environ["MIGRATION_DATABASE_URL"], connect_timeout=5) as db:
        db.execute("SET LOCAL lock_timeout = '5s'")
        db.execute("SELECT pg_advisory_xact_lock(50101)")
        installed = db.execute(
            "SELECT to_regclass('ingest.schema_version') IS NOT NULL"
        ).fetchone()[0]
        versions = db.execute("SELECT version FROM ingest.schema_version").fetchall() if installed else [(0,)]
        if versions not in ([(0,)], [(1,)], [(2,)]):
            raise RuntimeError("Unexpected migration version")
        version = versions[0][0]
        if direction == "down" and installed:
            db.execute((scripts / "001_down.sql").read_text(encoding="utf-8"))
        elif direction == "up":
            for number in range(version + 1, 3):
                db.execute((scripts / f"{number:03}_up.sql").read_text(encoding="utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("direction", choices=["up", "down"])
    migrate(parser.parse_args().direction)
