# Document storage — S3 with versioning ENABLED (protects the original per
# ADR-013's DR strategy; the previous design had this disabled) + GuardDuty
# Malware Protection for S3 (ADR-004). The scan-result → EventBridge → SQS
# wiring lives in modules/processing (ADR-011) since it also needs the queue.

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "documents" {
  bucket = "doclens-documents-${data.aws_caller_identity.current.account_id}-${var.environment}"
}

resource "aws_s3_bucket_versioning" "documents" {
  bucket = aws_s3_bucket.documents.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "documents" {
  bucket = aws_s3_bucket.documents.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Skipped while no origin is known yet (first deploy without a custom
# domain); browser uploads need it, server-side calls don't.
resource "aws_s3_bucket_cors_configuration" "documents" {
  count = length(var.frontend_origins) > 0 ? 1 : 0

  bucket = aws_s3_bucket.documents.id

  cors_rule {
    allowed_methods = ["PUT"]
    allowed_origins = var.frontend_origins
    allowed_headers = ["Content-Type"]
    max_age_seconds = 3000
  }
}

moved {
  from = aws_s3_bucket_cors_configuration.documents
  to   = aws_s3_bucket_cors_configuration.documents[0]
}

resource "aws_s3_bucket_policy" "enforce_ssl" {
  bucket = aws_s3_bucket.documents.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyNonSSL"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_s3_bucket.documents.arn,
        "${aws_s3_bucket.documents.arn}/*"
      ]
      Condition = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }]
  })
}

# --- GuardDuty Malware Protection for S3 (ADR-004) ---
# NOTE: aws_guardduty_malware_protection_plan is a comparatively new resource
# type (standalone S3 malware protection, not the classic EC2 GuardDuty
# detector). Verify its exact schema against the pinned provider version at
# `terraform validate` time — see ADR-002's note on provider lag.

resource "aws_iam_role" "guardduty_malware_protection" {
  name = "doclens-guardduty-malware-${var.environment}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "malware-protection-plan.guardduty.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "guardduty_malware_protection" {
  name = "doclens-guardduty-malware-${var.environment}"
  role = aws_iam_role.guardduty_malware_protection.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "S3Read"
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:GetObjectVersion", "s3:GetObjectTagging"]
        Resource = "${aws_s3_bucket.documents.arn}/*"
      },
      {
        Sid      = "S3Tag"
        Effect   = "Allow"
        Action   = ["s3:PutObjectTagging", "s3:PutObjectVersionTagging"]
        Resource = "${aws_s3_bucket.documents.arn}/*"
      },
      {
        # GuardDuty writes (and deletes) a small validation object of its
        # own into the bucket to confirm its permissions before it'll
        # start real scanning — without this the plan sits in status
        # WARNING / INSUFFICIENT_TEST_OBJECT_PERMISSIONS forever and never
        # actually scans anything (found 2026-09-29: zero scan events ever
        # fired, traced back to this).
        Sid      = "S3ValidationObject"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion"]
        Resource = "${aws_s3_bucket.documents.arn}/*"
      },
      {
        # The bucket's default encryption is SSE-KMS — both the validation
        # object above and every real scan need GenerateDataKey/Decrypt on
        # the same CMK the bucket uses.
        Sid      = "Kms"
        Effect   = "Allow"
        Action   = ["kms:GenerateDataKey", "kms:Decrypt"]
        Resource = var.kms_key_arn
      },
      {
        Sid      = "S3List"
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = aws_s3_bucket.documents.arn
      },
      {
        # GuardDuty configures the bucket's EventBridge notification itself
        # as part of enabling malware protection — without these it fails
        # with "does not have the required S3 bucket notification
        # permissions to verify and enable S3 EventBridge event delivery."
        Sid      = "S3Notification"
        Effect   = "Allow"
        Action   = ["s3:GetBucketNotification", "s3:PutBucketNotification"]
        Resource = aws_s3_bucket.documents.arn
      },
      {
        # GuardDuty also creates/manages the EventBridge rule that carries
        # scan-result events — without these it fails with "does not have
        # the required EventBridge PutRule and PutTargets permissions to
        # create a Managed Rule."
        Sid      = "EventBridgeManagedRule"
        Effect   = "Allow"
        Action   = ["events:PutRule", "events:PutTargets"]
        Resource = "*"
      }
    ]
  })
}

resource "aws_guardduty_malware_protection_plan" "documents" {
  role = aws_iam_role.guardduty_malware_protection.arn

  protected_resource {
    s3_bucket {
      bucket_name = aws_s3_bucket.documents.id
    }
  }

  depends_on = [aws_iam_role_policy.guardduty_malware_protection]
}

# --- KB source bucket (ADR-014) ---
#
# A bucket SEPARATE from `documents`, on purpose. Only redacted text (no PII
# in the clear) ever gets written here, by the Extraction Step Functions'
# DetectAndRedactPII step — never the original uploaded files. Bedrock
# Knowledge Bases' data source and IAM role (modules/knowledge_base) are
# scoped to ONLY this bucket, never to `documents` — that's what makes "the
# KB never sees PII" a structural, IAM-enforced guarantee instead of a
# convention that depends on some Lambda always writing to the right prefix.
#
# No GuardDuty malware protection here (nothing user-uploaded ever lands in
# this bucket — content is written by our own pipeline, already scanned as
# part of the original upload). No versioning — this is derived/regenerable
# content, not a source of truth (the original in `documents` is, per
# ADR-013); a reprocess just overwrites the same key.

resource "aws_s3_bucket" "kb_source" {
  bucket = "doclens-kb-source-${data.aws_caller_identity.current.account_id}-${var.environment}"
}

resource "aws_s3_bucket_server_side_encryption_configuration" "kb_source" {
  bucket = aws_s3_bucket.kb_source.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.kms_key_arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "kb_source" {
  bucket = aws_s3_bucket.kb_source.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "kb_source_enforce_ssl" {
  bucket = aws_s3_bucket.kb_source.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "DenyNonSSL"
      Effect    = "Deny"
      Principal = "*"
      Action    = "s3:*"
      Resource = [
        aws_s3_bucket.kb_source.arn,
        "${aws_s3_bucket.kb_source.arn}/*"
      ]
      Condition = {
        Bool = { "aws:SecureTransport" = "false" }
      }
    }]
  })
}
