
variable "aws_region" {
  description = "Primary AWS region."
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  description = "DocLens environment."
  type        = string

  validation {
    condition     = contains(["sbx", "prod"], var.environment)
    error_message = "Only sbx and prod are supported."
  }
}

variable "expected_account_id" {
  description = "AWS account where DocLens is deployed."
  type        = string
}

variable "alert_emails" {
  description = "Email recipients for CloudWatch alerts."
  type        = set(string)
  default     = []
}

variable "guardduty_plan_id" {
  description = "GuardDuty Malware Protection plan ID."
  type        = string
}

variable "aurora_instance_id" {
  description = "Aurora Serverless v2 instance identifier."
  type        = string
}