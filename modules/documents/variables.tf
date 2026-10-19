variable "environment" {
  type = string
}

variable "frontend_origins" {
  description = "Allowed CORS origins for direct browser PUT uploads (ADR-005). Empty skips the CORS configuration."
  type        = list(string)
  default     = []
}

variable "kms_key_arn" {
  description = "CMK for the document bucket's server-side encryption (modules/kms)."
  type        = string
}
