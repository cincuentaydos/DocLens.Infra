terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Backend values are intentionally omitted here and passed at init time so
  # sbx and prod can share one state bucket/lock table (created by
  # bootstrap/) under different keys:
  #
  #   terraform init \
  #     -backend-config="bucket=doclens-terraform-state-<ACCOUNT_ID>" \
  #     -backend-config="key=infra/<ENV>/terraform.tfstate" \
  #     -backend-config="region=eu-west-1" \
  #     -backend-config="dynamodb_table=doclens-terraform-locks" \
  #     -backend-config="encrypt=true"
  #
  # <ACCOUNT_ID> and the bucket name come from `terraform output` in
  # bootstrap/ (run once, see bootstrap/main.tf). <ENV> is "sbx" or "prod".
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "DocLens"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

# ACM certificates and the CloudFront WAF WebACL must live in us-east-1
# regardless of the primary region — see ADR-009.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "DocLens"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}

locals {
  site_fqdn = var.environment == "prod" ? var.domain_name : "${var.environment}.${var.domain_name}"

  # Same deterministic name bootstrap/main.tf gives the shared state bucket —
  # DocLens.Backend's "processing" module writes its own state into
  # this same bucket under a different key (see README's cross-repo section).
  state_bucket = "doclens-terraform-state-${data.aws_caller_identity.current.account_id}"

  # Custom domain known up front -> derive it. Without one, the CloudFront
  # *.cloudfront.net domain only exists after edge is applied, so it is
  # passed in through var.frontend_origins (see envs/*.tfvars).
  document_cors_origins = distinct(concat(
    var.enable_custom_domain ? ["https://${local.site_fqdn}"] : [],
    var.frontend_origins
  ))
}

data "aws_caller_identity" "current" {}

# Reads DocLens.Backend's "processing" module state for the one
# value edge/cloudfront.tf needs as a custom origin: the API Gateway invoke
# URL. This is the only cross-repo dependency in this direction — everything
# else (document_bucket_arn, aurora_cluster_arn, user_pool_*) flows the other
# way, from this repo's outputs.tf into DocLens.Backend's own
# terraform_remote_state read. See README.md "Cross-repo wiring".
data "terraform_remote_state" "lambda" {
  backend = "s3"

  config = {
    bucket = local.state_bucket
    key    = "lambda-processing/${var.environment}/terraform.tfstate"
    region = var.aws_region
  }
}

module "network" {
  source      = "./modules/network"
  environment = var.environment
}

module "auth" {
  source      = "./modules/auth"
  environment = var.environment
}

module "kms" {
  source      = "./modules/kms"
  environment = var.environment
}

module "data" {
  source               = "./modules/data"
  environment          = var.environment
  db_subnet_group_name = module.network.db_subnet_group_name
  security_group_id    = module.network.aurora_security_group_id
  kms_key_arn          = module.kms.key_arn
}

module "documents" {
  source      = "./modules/documents"
  environment = var.environment
  # Must match wherever the frontend is actually served from, for the
  # presigned-PUT CORS check (ADR-005). Deliberately NOT derived from
  # module.edge: that would make documents depend on edge, which needs
  # DocLens.Backend's state, which needs this module's outputs — the
  # first-deploy cycle. See local.document_cors_origins.
  frontend_origins = local.document_cors_origins
  kms_key_arn      = module.kms.key_arn
}

module "knowledge_base" {
  source               = "./modules/knowledge_base"
  environment          = var.environment
  kb_source_bucket_arn = module.documents.kb_source_bucket_arn
  aurora_cluster_arn   = module.data.cluster_arn
  aurora_secret_arn    = module.data.master_user_secret_arn
  database_name        = module.data.database_name
  embedding_model_id   = var.embedding_model_id
  kms_key_arn          = module.kms.key_arn
}

module "edge" {
  source = "./modules/edge"
  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }
  environment          = var.environment
  domain_name          = var.domain_name
  create_hosted_zone   = var.create_hosted_zone
  enable_custom_domain = var.enable_custom_domain
  api_endpoint         = data.terraform_remote_state.lambda.outputs.api_endpoint
}
