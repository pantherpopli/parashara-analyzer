"""Provision loopback-only development PostgreSQL. Run from backend/."""
import os
from pathlib import Path
import secrets
import subprocess
import sys


def main():
    root = Path(__file__).resolve().parent
    config = root / ".env.db"
    runtime = root / ".env.runtime"
    if not config.exists():
        if runtime.exists():
            raise RuntimeError("Restore the existing .env.db before continuing")
        with config.open("x", encoding="ascii") as stream:
            for role in ("ADMIN", "MIGRATION", "RUNTIME"):
                print(f"PG_{role}_PASSWORD={secrets.token_hex(32)}", file=stream)
    settings = dict(line.split("=", 1) for line in config.read_text().splitlines())
    env = {**os.environ, **settings, "PG_LOCAL_PORT": "55432"}
    address = "127.0.0.1:55432/parashara"
    url = f"postgresql://pa_runtime:{settings['PG_RUNTIME_PASSWORD']}@{address}"
    content = f"DATABASE_URL={url}\n"
    if runtime.exists() and runtime.read_text() != content:
        raise RuntimeError("Existing .env.runtime differs from local configuration")
    subprocess.run(
        ["docker", "compose", "-f", "compose.yaml", "-p", "parashara-local",
         "up", "-d", "--wait"],
        cwd=root, env=env, check=True,
    )
    migration = f"postgresql://pa_migrate:{settings['PG_MIGRATION_PASSWORD']}@{address}"
    subprocess.run(
        [sys.executable, "migrate.py", "up"], cwd=root, check=True,
        env={**os.environ, "MIGRATION_DATABASE_URL": migration},
    )
    if not runtime.exists():
        with runtime.open("x", encoding="ascii") as stream:
            stream.write(content)
    os.environ["DATABASE_URL"] = url
    from app.db.postgres import check_database

    check_database()
    print("Local PostgreSQL schema and runtime permissions verified.")


if __name__ == "__main__":
    main()
