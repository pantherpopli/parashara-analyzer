"""Run only as a script. Isolate all migration tests in a fresh Compose project."""
import os
import secrets
import subprocess
import sys
import shutil
import socket
import time
from urllib.request import urlopen
from pathlib import Path


def live_flutter(root, url):
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    origin = f"http://127.0.0.1:{port}"
    server = subprocess.Popen(
        [sys.executable, "-m", "uvicorn", "app.main:app", "--port", str(port)],
        cwd=root, env={**os.environ, "DATABASE_URL": url},
    )
    try:
        for _ in range(50):
            if server.poll() is not None:
                raise RuntimeError("Server exited")
            try:
                with urlopen(origin + "/api/v1/health", timeout=1):
                    break
            except OSError:
                time.sleep(0.2)
        else:
            raise RuntimeError("Server startup timed out")
        subprocess.run(
            [shutil.which("flutter"), "test", "--no-pub", f"--dart-define=BACKEND_BASE_URL={origin}",
             "tool/batch4d/host_workflow_test.dart"],
            cwd=root.parent, check=True,
        )
    finally:
        server.terminate()
        server.wait(timeout=10)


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
            [sys.executable, "-B", "-m", "pytest", "tests/test_database.py", "tests/test_persistence.py",
             "tests/test_document_verification.py", "tests/test_source_fields.py", "-q", "-p", "no:cacheprovider"],
            env=env, cwd=root, check=True,
        )
        if "--flutter" in sys.argv:
            live_flutter(root, env["DATABASE_URL"])
    finally:
        compose("down", "--volumes")


if __name__ == "__main__":
    main()
