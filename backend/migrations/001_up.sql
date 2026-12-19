CREATE TABLE ingest.documents (
    document_id uuid PRIMARY KEY,
    original_filename bytea NOT NULL,
    size_bytes bigint NOT NULL CHECK (size_bytes BETWEEN 1 AND 52428800),
    uploaded_at timestamptz NOT NULL,
    page_count integer NOT NULL CHECK (page_count BETWEEN 1 AND 500),
    status text NOT NULL CHECK (status IN ('extracted', 'no_extractable_text'))
);
CREATE INDEX document_library ON ingest.documents (uploaded_at DESC, document_id DESC);

CREATE TABLE ingest.pages (
    document_id uuid REFERENCES ingest.documents,
    page_number integer CHECK (page_number BETWEEN 1 AND 500),
    raw_text bytea NOT NULL,
    PRIMARY KEY (document_id, page_number)
);
CREATE TABLE ingest.candidates (
    document_id uuid,
    candidate_id uuid,
    page_number integer NOT NULL,
    PRIMARY KEY (document_id, candidate_id),
    UNIQUE (document_id, page_number),
    FOREIGN KEY (document_id, page_number) REFERENCES ingest.pages
);
CREATE TABLE ingest.decisions (
    document_id uuid,
    candidate_id uuid,
    version bigint CHECK (version >= 1),
    decision_id uuid NOT NULL UNIQUE,
    request_id uuid NOT NULL,
    decision text NOT NULL CHECK (decision IN ('accepted', 'rejected', 'corrected')),
    corrected_value bytea,
    reason bytea,
    decided_at timestamptz NOT NULL,
    PRIMARY KEY (document_id, candidate_id, version),
    UNIQUE (document_id, request_id),
    FOREIGN KEY (document_id, candidate_id) REFERENCES ingest.candidates,
    CHECK ((decision = 'corrected') = (corrected_value IS NOT NULL)),
    CHECK (octet_length(corrected_value) BETWEEN 1 AND 8388608)
);
GRANT SELECT, INSERT ON ingest.documents, ingest.pages, ingest.candidates,
    ingest.decisions TO pa_runtime;
CREATE TABLE ingest.schema_version (version integer PRIMARY KEY CHECK (version = 1));
INSERT INTO ingest.schema_version VALUES (1);
GRANT SELECT ON ingest.schema_version TO pa_runtime;
