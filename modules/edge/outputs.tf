output "site_url" {
  value = var.enable_custom_domain ? "https://${local.fqdn}" : "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "cloudfront_domain_name" {
  value = aws_cloudfront_distribution.site.domain_name
}

output "frontend_bucket_id" {
  value = aws_s3_bucket.frontend.id
}

output "frontend_bucket_arn" {
  value = aws_s3_bucket.frontend.arn
}

output "cloudfront_distribution_id" {
  value = aws_cloudfront_distribution.site.id
}

output "cloudfront_distribution_arn" {
  value = aws_cloudfront_distribution.site.arn
}

output "zone_id" {
  value = local.zone_id
}

output "name_servers" {
  description = "If enable_custom_domain and create_hosted_zone are both true, point your registrar at these NS records."
  value       = var.enable_custom_domain && var.create_hosted_zone ? aws_route53_zone.main[0].name_servers : null
}
