\getenv migration_password MIGRATION_PASSWORD
\getenv runtime_password RUNTIME_PASSWORD
BEGIN;
CREATE ROLE pa_migrate LOGIN PASSWORD :'migration_password';
CREATE ROLE pa_runtime LOGIN PASSWORD :'runtime_password';
REVOKE ALL ON DATABASE parashara FROM PUBLIC;
GRANT CONNECT ON DATABASE parashara TO pa_migrate, pa_runtime;
REVOKE CREATE ON SCHEMA public FROM PUBLIC;
CREATE SCHEMA ingest AUTHORIZATION pa_migrate;
GRANT USAGE ON SCHEMA ingest TO pa_runtime;
COMMIT;
