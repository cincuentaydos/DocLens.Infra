# Single customer-managed key for DocLens application data — Aurora storage
# and the Aurora-managed master secret (modules/data), and the document
# bucket (modules/documents). Kept as one key per environment rather than
# one per resource: nothing here requires the isolation multiple keys would
# buy, and each additional CMK is another $1/mo plus another policy to
# maintain. Split it later if a real requirement (e.g. per-tenant key
# isolation) shows up.
#
# The frontend S3 bucket (modules/edge) intentionally stays on SSE-S3
# (AES256) — it only holds compiled static assets, not case/client data, so
# a CMK there wouldn't buy anything.
#
# Key policy grants the account root full access (the standard AWS-recommended
# pattern — IAM policies on individual roles are what actually scope usage,
# not this policy) plus the specific AWS services that need to encrypt/decrypt
# under this key.

data "aws_caller_identity" "current" {}

resource "aws_kms_key" "app_data" {
  description             = "DocLens application data (Aurora, document bucket) — ${var.environment}"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "EnableIamUserPermissions"
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root" }
        Action    = "kms:*"
        Resource  = "*"
      },
      {
        Sid       = "AllowRdsUse"
        Effect    = "Allow"
        Principal = { Service = "rds.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey", "kms:CreateGrant", "kms:DescribeKey"]
        Resource  = "*"
        Condition = { StringEquals = { "kms:CallerAccount" = data.aws_caller_identity.current.account_id } }
      },
      {
        Sid       = "AllowS3Use"
        Effect    = "Allow"
        Principal = { Service = "s3.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = "*"
        Condition = { StringEquals = { "kms:CallerAccount" = data.aws_caller_identity.current.account_id } }
      },
      {
        Sid       = "AllowSecretsManagerUse"
        Effect    = "Allow"
        Principal = { Service = "secretsmanager.amazonaws.com" }
        Action    = ["kms:Decrypt", "kms:GenerateDataKey"]
        Resource  = "*"
        Condition = { StringEquals = { "kms:CallerAccount" = data.aws_caller_identity.current.account_id } }
      }
    ]
  })
}

resource "aws_kms_alias" "app_data" {
  name          = "alias/doclens-app-data-${var.environment}"
  target_key_id = aws_kms_key.app_data.key_id
}
