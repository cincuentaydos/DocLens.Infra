-- Operational document tables used by DocLens.Backend
-- (src/DocLens.Lambda/Data/AuroraDocumentRepository.cs).
--
-- Schema names (tables, columns, constraints, indexes) and system status
-- values are English; business content stays in the data. tenant_id holds
-- the Cognito custom:tenantId claim (modules/auth) as text: every query
-- filters by it (multi-tenant logical silo).
--
-- If an environment already has hand-made Spanish tables (documentos /
-- documento_versiones), run optional/rename_spanish_tables.sql first.

CREATE TABLE IF NOT EXISTS documents (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    tenant_id       text        NOT NULL,
    latest_version  integer     NOT NULL DEFAULT 1,
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT documents_latest_version_check CHECK (latest_version >= 1)
);

CREATE INDEX IF NOT EXISTS documents_tenant_id_idx ON documents (tenant_id);

-- One row per uploaded version. s3_key follows
-- {tenant_id}/documents/{document_id}/v{version_number}.{ext} (ADR-005).
-- status lifecycle: PENDING (presigned URL issued) -> CLEAN (GuardDuty
-- NO_THREATS_FOUND, set by the Processor Lambda) -> PROCESSED; REJECTED is
-- reserved for the not-yet-wired THREATS_FOUND/UNSCANNABLE path (ADR-011).
-- Keep the list in sync with DocLens.Backend Models/DocumentVersionStatus.cs.
CREATE TABLE IF NOT EXISTS document_versions (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    document_id     uuid        NOT NULL,
    version_number  integer     NOT NULL,
    s3_key          text        NOT NULL,
    content_type    text        NOT NULL,
    status          text        NOT NULL DEFAULT 'PENDING',
    created_at      timestamptz NOT NULL DEFAULT now(),
    updated_at      timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT document_versions_document_id_fkey
        FOREIGN KEY (document_id) REFERENCES documents (id) ON DELETE CASCADE,
    CONSTRAINT document_versions_version_number_check CHECK (version_number >= 1),
    CONSTRAINT document_versions_status_check
        CHECK (status IN ('PENDING', 'CLEAN', 'PROCESSED', 'REJECTED')),
    CONSTRAINT document_versions_document_id_version_number_uq UNIQUE (document_id, version_number),
    CONSTRAINT document_versions_s3_key_uq UNIQUE (s3_key)
);
