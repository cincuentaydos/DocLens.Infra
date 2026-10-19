variable "aws_region" {
  description = "Primary AWS region."
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  description = "Deployment environment."
  type        = string

  validation {
    condition     = contains(["sbx", "prod"], var.environment)
    error_message = "environment must be sbx or prod."
  }
}

variable "domain_name" {
  description = "Root domain you registered yourself (e.g. \"doclens-example.com\"). prod uses it bare; sbx (and any future env) gets \"<environment>.<domain_name>\". Domain purchase is manual — Terraform only manages the hosted zone and everything downstream (ADR-009)."
  type        = string
}

variable "create_hosted_zone" {
  description = "true: Terraform creates the Route 53 hosted zone. Set to false and Terraform will read an existing zone instead if you registered the domain directly through Route 53's registrar (which auto-creates its own zone)."
  type        = bool
  default     = true
}

variable "enable_custom_domain" {
  description = "false: edge serves off CloudFront's own *.cloudfront.net domain, no ACM cert / Route 53 record — for standing up the stack before domain_name is a real, registered domain. See modules/edge/variables.tf."
  type        = bool
  default     = true
}

variable "frontend_origins" {
  description = "Extra https:// origins allowed to PUT to the document bucket via presigned URLs (CORS, ADR-005). With enable_custom_domain=true the site's own fqdn is added automatically; with false, set this to the CloudFront URL (`terraform output site_url`) after edge exists."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for o in var.frontend_origins : can(regex("^https://[^/*]+$", o))])
    error_message = "frontend_origins entries must be bare https:// origins (no path, no wildcard)."
  }
}

variable "embedding_model_id" {
  description = "Bedrock embedding model for the Knowledge Base (ADR-001). Must match the value DocLens.Backend's processing module uses to build documents — see README.md \"Cross-repo wiring\"."
  type        = string
  default     = "amazon.titan-embed-text-v2:0"
}
