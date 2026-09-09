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
  description = "Consumed by DocLens.Lambda.Template's processing module via terraform_remote_state — see README.md \"Cross-repo wiring\"."
  value       = module.documents.bucket_arn
}

output "user_pool_id" {
  value = module.auth.user_pool_id
}

output "user_pool_client_id" {
  description = "Consumed by DocLens.Lambda.Template's processing module (API Gateway JWT authorizer audience) via terraform_remote_state."
  value       = module.auth.user_pool_client_id
}

output "user_pool_endpoint" {
  description = "Consumed by DocLens.Lambda.Template's processing module (API Gateway JWT authorizer issuer) via terraform_remote_state."
  value       = module.auth.user_pool_endpoint
}

output "aurora_cluster_endpoint" {
  value = module.data.cluster_endpoint
}

output "aurora_cluster_arn" {
  description = "Consumed by DocLens.Lambda.Template's processing module (RDS Data API calls) via terraform_remote_state."
  value       = module.data.cluster_arn
}

output "aurora_secret_arn" {
  description = "Secrets Manager ARN holding the Aurora master credentials. Also consumed by DocLens.Lambda.Template's processing module via terraform_remote_state — use it to run the one-time `CREATE EXTENSION vector;` / kb schema migration via the RDS Data API (see ADR-008)."
  value       = module.data.master_user_secret_arn
}

output "knowledge_base_id" {
  value = module.knowledge_base.knowledge_base_id
}
