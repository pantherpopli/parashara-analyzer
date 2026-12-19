CREATE TABLE ingest.field_reviews (
    document_id uuid REFERENCES ingest.documents,
    revision bigint CHECK (revision >= 1),
    selections jsonb NOT NULL CHECK (jsonb_typeof(selections) = 'array'
                                    AND jsonb_array_length(selections) <= 512),
    confirmed_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (document_id, revision)
);
GRANT SELECT, INSERT ON ingest.field_reviews TO pa_runtime;
ALTER TABLE ingest.schema_version DROP CONSTRAINT schema_version_version_check;
UPDATE ingest.schema_version SET version = 2;
ALTER TABLE ingest.schema_version ADD CONSTRAINT schema_version_version_check CHECK (version = 2);
