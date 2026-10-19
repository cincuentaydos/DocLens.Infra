environment = "sbx"
aws_region  = "eu-west-1"

# Domain registration is stuck on an AWS account-verification hold
# (2026-09-10, support case open) — enable_custom_domain=false so edge
# stands up on CloudFront's own domain in the meantime. Flip this to true
# (and fill in domain_name for real) once the domain is actually
# registered and its nameservers point at this zone.
domain_name          = "doclens.org"
create_hosted_zone   = true
enable_custom_domain = false

# CORS origins for browser uploads to the document bucket. With
# enable_custom_domain=false, set this to the CloudFront URL printed by
# `terraform output site_url` (e.g. "https://dxxxxxxxxxxxxx.cloudfront.net")
# once edge has been applied. Left empty, the bucket gets no CORS rule.
frontend_origins = []
