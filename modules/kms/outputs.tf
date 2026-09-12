output "key_id" {
  value = aws_kms_key.app_data.key_id
}

output "key_arn" {
  value = aws_kms_key.app_data.arn
}
