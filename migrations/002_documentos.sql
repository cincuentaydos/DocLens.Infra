-- Operational document tables used by DocLens.Backend
-- (src/DocLens.Lambda/Data/AuroraDocumentRepository.cs).
--
-- empresa_id is the Cognito custom:tenantId claim (modules/auth), stored as
-- text: every query filters by it (multi-tenant logical silo).

CREATE TABLE IF NOT EXISTS documentos (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    empresa_id      text        NOT NULL,
    latest_version  integer     NOT NULL DEFAULT 1 CHECK (latest_version >= 1),
    creado_en       timestamptz NOT NULL DEFAULT now(),
    actualizado_en  timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS documentos_empresa_id_idx ON documentos (empresa_id);

-- One row per uploaded version. s3_key follows
-- {empresa_id}/documents/{documento_id}/v{version_numero}.{ext} (ADR-005).
-- estado lifecycle: PENDING (presigned URL issued) -> CLEAN (GuardDuty
-- NO_THREATS_FOUND, set by the Processor Lambda) -> PROCESSED; REJECTED is
-- reserved for the not-yet-wired THREATS_FOUND/UNSCANNABLE path (ADR-011).
CREATE TABLE IF NOT EXISTS documento_versiones (
    id              uuid        PRIMARY KEY DEFAULT gen_random_uuid(),
    documento_id    uuid        NOT NULL REFERENCES documentos (id) ON DELETE CASCADE,
    version_numero  integer     NOT NULL CHECK (version_numero >= 1),
    s3_key          text        NOT NULL,
    content_type    text        NOT NULL,
    estado          text        NOT NULL DEFAULT 'PENDING'
                                CHECK (estado IN ('PENDING', 'CLEAN', 'PROCESSED', 'REJECTED')),
    creado_en       timestamptz NOT NULL DEFAULT now(),
    actualizado_en  timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT documento_versiones_documento_version_uq UNIQUE (documento_id, version_numero),
    CONSTRAINT documento_versiones_s3_key_uq UNIQUE (s3_key)
);
