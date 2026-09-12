environment = "prod"
aws_region  = "eu-west-1"

# Same domain-registration hold as sbx (see envs/sbx.tfvars) — not
# deploying prod yet regardless, but keeping this consistent.
domain_name          = "doclens.org"
create_hosted_zone   = true
enable_custom_domain = false
