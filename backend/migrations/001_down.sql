LOCK TABLE ingest.documents IN ACCESS EXCLUSIVE MODE;
DO $$
BEGIN
    IF EXISTS (SELECT FROM ingest.documents) THEN
        RAISE EXCEPTION 'Refusing to drop populated ingestion tables';
    END IF;
END $$;
DROP TABLE IF EXISTS ingest.field_reviews;
DROP TABLE ingest.decisions, ingest.candidates, ingest.pages, ingest.documents,
    ingest.schema_version;
