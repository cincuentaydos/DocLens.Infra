-- pgvector for the Bedrock Knowledge Base vector store (ADR-001/008) and the
-- dedicated schema the Knowledge Base table lives in.
-- gen_random_uuid() is built into PostgreSQL 13+, no pgcrypto needed.

CREATE EXTENSION IF NOT EXISTS vector;

CREATE SCHEMA IF NOT EXISTS kb;
