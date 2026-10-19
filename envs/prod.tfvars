environment = "prod"
aws_region  = "eu-west-1"

# Same domain-registration hold as sbx (see envs/sbx.tfvars) — not
# deploying prod yet regardless, but keeping this consistent.
domain_name          = "doclens.org"
create_hosted_zone   = true
enable_custom_domain = false

# CORS origins for browser uploads to the document bucket. With
# enable_custom_domain=false, set this to the CloudFront URL printed by
# `terraform output site_url` (e.g. "https://dxxxxxxxxxxxxx.cloudfront.net")
# once edge has been applied. Left empty, the bucket gets no CORS rule.
frontend_origins = []
