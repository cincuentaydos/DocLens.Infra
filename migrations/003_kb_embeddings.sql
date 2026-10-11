-- Bedrock Knowledge Base storage table (modules/knowledge_base/main.tf,
-- storage_configuration.rds_configuration). Column names must match its
-- field_mapping: id / embedding / chunk_texto / metadata.
--
-- vector(1024) matches amazon.titan-embed-text-v2:0's default output
-- dimension (var.embedding_model_id). Change it together with the model.

CREATE TABLE IF NOT EXISTS kb.embeddings (
    id           uuid PRIMARY KEY,
    embedding    vector(1024),
    chunk_texto  text,
    metadata     json
);

-- Bedrock requires an HNSW index on the vector column (cosine distance)...
CREATE INDEX IF NOT EXISTS embeddings_embedding_hnsw_idx
    ON kb.embeddings USING hnsw (embedding vector_cosine_ops);

-- ...and a full-text index on the text column for hybrid search.
CREATE INDEX IF NOT EXISTS embeddings_chunk_texto_fts_idx
    ON kb.embeddings USING gin (to_tsvector('simple', chunk_texto));
