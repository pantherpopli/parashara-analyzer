"""Run only as a script. Isolate all migration tests in a fresh Compose project."""
import os
import secrets
import subprocess
import sys
from pathlib import Path


def main():
    root = Path(__file__).resolve().parent
    project = "m5b" + secrets.token_hex(8)
    env = {**os.environ, "PG_LOCAL_PORT": "0"}
    for role in ("ADMIN", "MIGRATION", "RUNTIME"):
        env[f"PG_{role}_PASSWORD"] = secrets.token_hex(32)

    def compose(*args):
        return subprocess.check_output(
            ["docker", "compose", "-f", "compose.yaml", "-p", project, *args],
            cwd=root, env=env, text=True,
        )

    try:
        compose("up", "-d", "--wait")
        address = compose("port", "db", "5432").strip()
        if not address.startswith("127.0.0.1:"):
            raise RuntimeError("Expected a local ephemeral database")
        env["DATABASE_URL"] = f"postgresql://pa_runtime:{env['PG_RUNTIME_PASSWORD']}@{address}/parashara"
        env["MIGRATION_DATABASE_URL"] = f"postgresql://pa_migrate:{env['PG_MIGRATION_PASSWORD']}@{address}/parashara"
        env["M5B_DISPOSABLE"] = "yes"
        subprocess.run([sys.executable, "migrate.py", "up"], env=env, cwd=root, check=True)
        subprocess.run(
            [sys.executable, "-B", "-m", "pytest", "tests", "-q", "-p", "no:cacheprovider"],
            env=env, cwd=root, check=True,
        )
    finally:
        compose("down", "--volumes")


if __name__ == "__main__":
    main()
