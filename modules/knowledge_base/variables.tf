variable "environment" {
  type = string
}

variable "kb_source_bucket_arn" {
  description = "ARN of doclens-kb-source-{env} — the redacted-content bucket (ADR-014). Never pass the original doclens-documents-{env} bucket here; that's the whole point of this variable's name."
  type        = string
}

variable "aurora_cluster_arn" {
  type = string
}

variable "aurora_secret_arn" {
  type = string
}

variable "database_name" {
  type = string
}

variable "kms_key_arn" {
  description = "CMK the document bucket and Aurora secret are encrypted with (modules/kms) — the kb role needs kms:Decrypt on it to read both."
  type        = string
}

variable "embedding_model_id" {
  type = string
}
