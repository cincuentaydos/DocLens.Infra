-- OPTIONAL, MANUAL. Not picked up by apply.py (it only runs NNN_*.sql in the
-- parent folder).
--
-- Renames hand-made Spanish document tables (documentos /
-- documento_versiones, as described in ADR-007/008) to the English schema of
-- 002_documents.sql, keeping their data. Run it only if an environment
-- already has those tables, BEFORE running apply.py, then run apply.py so
-- 002_documents.sql adds anything still missing (its statements are
-- IF NOT EXISTS).
--
-- Idempotent: every step is guarded, so re-running it, or running it where
-- the Spanish tables never existed, is a no-op. It is one DO block (one
-- statement), so it can be sent through the Data API as is:
--
--   aws rds-data execute-statement --resource-arn <cluster> \
--     --secret-arn <secret> --database doclens \
--     --sql "$(cat migrations/optional/rename_spanish_tables.sql)"
--
-- Status values are not translated: the backend has always written English
-- values (PENDING/CLEAN/PROCESSED/REJECTED). Review the column list against
-- the real table first (\d documento_versiones): columns not listed here
-- are left untouched.

DO $$
DECLARE
    renames constant text[][] := ARRAY[
        -- table, old column, new column
        ['documentos', 'empresa_id', 'tenant_id'],
        ['documentos', 'creado_en', 'created_at'],
        ['documentos', 'actualizado_en', 'updated_at'],
        ['documento_versiones', 'documento_id', 'document_id'],
        ['documento_versiones', 'version_numero', 'version_number'],
        ['documento_versiones', 'estado', 'status'],
        ['documento_versiones', 'creado_en', 'created_at'],
        ['documento_versiones', 'actualizado_en', 'updated_at']
    ];
    constraint_renames constant text[][] := ARRAY[
        -- new table, old constraint, new constraint
        ['document_versions', 'documento_versiones_documento_version_uq', 'document_versions_document_id_version_number_uq'],
        ['document_versions', 'documento_versiones_s3_key_uq', 'document_versions_s3_key_uq'],
        ['document_versions', 'documento_versiones_documento_id_fkey', 'document_versions_document_id_fkey'],
        ['document_versions', 'documento_versiones_version_numero_check', 'document_versions_version_number_check'],
        ['document_versions', 'documento_versiones_estado_check', 'document_versions_status_check'],
        ['document_versions', 'documento_versiones_pkey', 'document_versions_pkey'],
        ['documents', 'documentos_latest_version_check', 'documents_latest_version_check'],
        ['documents', 'documentos_pkey', 'documents_pkey']
    ];
    r text[];
BEGIN
    -- 1. Columns (on the old table names, before renaming the tables).
    FOREACH r SLICE 1 IN ARRAY renames LOOP
        IF EXISTS (SELECT 1 FROM information_schema.columns
                   WHERE table_schema = 'public' AND table_name = r[1] AND column_name = r[2])
           AND NOT EXISTS (SELECT 1 FROM information_schema.columns
                   WHERE table_schema = 'public' AND table_name = r[1] AND column_name = r[3]) THEN
            EXECUTE format('ALTER TABLE public.%I RENAME COLUMN %I TO %I', r[1], r[2], r[3]);
        END IF;
    END LOOP;

    -- 2. Tables.
    IF to_regclass('public.documentos') IS NOT NULL AND to_regclass('public.documents') IS NULL THEN
        ALTER TABLE public.documentos RENAME TO documents;
    END IF;
    IF to_regclass('public.documento_versiones') IS NOT NULL AND to_regclass('public.document_versions') IS NULL THEN
        ALTER TABLE public.documento_versiones RENAME TO document_versions;
    END IF;

    -- 3. Constraints (renaming a PK/UNIQUE constraint renames its index too).
    FOREACH r SLICE 1 IN ARRAY constraint_renames LOOP
        IF EXISTS (SELECT 1 FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
                   WHERE t.relname = r[1] AND c.conname = r[2])
           AND NOT EXISTS (SELECT 1 FROM pg_constraint c JOIN pg_class t ON t.oid = c.conrelid
                   WHERE t.relname = r[1] AND c.conname = r[3]) THEN
            EXECUTE format('ALTER TABLE public.%I RENAME CONSTRAINT %I TO %I', r[1], r[2], r[3]);
        END IF;
    END LOOP;

    -- 4. Plain indexes.
    IF to_regclass('public.documentos_empresa_id_idx') IS NOT NULL
       AND to_regclass('public.documents_tenant_id_idx') IS NULL THEN
        ALTER INDEX public.documentos_empresa_id_idx RENAME TO documents_tenant_id_idx;
    END IF;
END
$$;
