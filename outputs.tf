output "site_url" {
  value = module.edge.site_url
}

output "name_servers" {
  description = "Point your domain registrar at these (or skip this if create_hosted_zone=false)."
  value       = module.edge.name_servers
}

output "document_bucket_id" {
  value = module.documents.bucket_id
}

output "document_bucket_arn" {
  description = "Consumed by DocLens.Backend's processing module via terraform_remote_state — see README.md \"Cross-repo wiring\"."
  value       = module.documents.bucket_arn
}

output "kb_source_bucket_id" {
  value = module.documents.kb_source_bucket_id
}

output "kb_source_bucket_arn" {
  description = "Redacted-content bucket (ADR-014) — consumed by DocLens.Backend's Extraction/Sync Step Functions Lambdas via terraform_remote_state. Never confuse with document_bucket_arn above."
  value       = module.documents.kb_source_bucket_arn
}

output "user_pool_id" {
  value = module.auth.user_pool_id
}

output "user_pool_client_id" {
  description = "Consumed by DocLens.Backend's processing module (API Gateway JWT authorizer audience) via terraform_remote_state."
  value       = module.auth.user_pool_client_id
}

output "user_pool_endpoint" {
  description = "Consumed by DocLens.Backend's processing module (API Gateway JWT authorizer issuer) via terraform_remote_state."
  value       = module.auth.user_pool_endpoint
}

output "aurora_cluster_endpoint" {
  value = module.data.cluster_endpoint
}

output "aurora_cluster_arn" {
  description = "Consumed by DocLens.Backend's processing module (RDS Data API calls) via terraform_remote_state."
  value       = module.data.cluster_arn
}

output "aurora_secret_arn" {
  description = "Secrets Manager ARN holding the Aurora master credentials. Also consumed by DocLens.Backend's processing module via terraform_remote_state — use it to run the one-time `CREATE EXTENSION vector;` / kb schema migration via the RDS Data API (see ADR-008)."
  value       = module.data.master_user_secret_arn
}

output "knowledge_base_id" {
  value = module.knowledge_base.knowledge_base_id
}

output "knowledge_base_data_source_id" {
  value = module.knowledge_base.data_source_id
}

output "frontend_bucket_id" {
  description = "Consumed by DocLens.Web.Template's CD workflow (GitHub Actions) via terraform_remote_state, through the deploy role in governance/ — see that directory's main.tf."
  value       = module.edge.frontend_bucket_id
}

output "frontend_bucket_arn" {
  value = module.edge.frontend_bucket_arn
}

output "cloudfront_distribution_id" {
  description = "Consumed by DocLens.Web.Template's CD workflow for cache invalidation after each deploy."
  value       = module.edge.cloudfront_distribution_id
}

output "cloudfront_distribution_arn" {
  value = module.edge.cloudfront_distribution_arn
}

output "kms_key_arn" {
  description = "CMK for Aurora + the document bucket (modules/kms). Consumed by DocLens.Backend's processing module via terraform_remote_state — see README.md \"Cross-repo wiring\"."
  value       = module.kms.key_arn
}
