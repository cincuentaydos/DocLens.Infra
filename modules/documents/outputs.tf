output "bucket_arn" {
  value = aws_s3_bucket.documents.arn
}

output "bucket_id" {
  value = aws_s3_bucket.documents.id
}

output "malware_protection_plan_id" {
  value = aws_guardduty_malware_protection_plan.documents.id
}

output "kb_source_bucket_arn" {
  description = "Separate from bucket_arn on purpose — see the ADR-014 note in main.tf. Only this one should ever be passed to modules/knowledge_base."
  value       = aws_s3_bucket.kb_source.arn
}

output "kb_source_bucket_id" {
  value = aws_s3_bucket.kb_source.id
}
