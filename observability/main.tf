
terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "= 5.100.0"
    }
  }

  # Estado independiente de observabilidad.
  backend "s3" {}
}

# Región principal de DocLens.
provider "aws" {
  region = var.aws_region

  allowed_account_ids = [var.expected_account_id]

  default_tags {
    tags = {
      Project     = "DocLens"
      Environment = var.environment
      ManagedBy   = "terraform"
      Component   = "Observability"
    }
  }
}

# CloudFront y WAF global.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  allowed_account_ids = [var.expected_account_id]

  default_tags {
    tags = {
      Project     = "DocLens"
      Environment = var.environment
      ManagedBy   = "terraform"
      Component   = "Observability"
    }
  }
}

data "aws_caller_identity" "current" {}

locals {
  state_bucket = "doclens-terraform-state-${data.aws_caller_identity.current.account_id}"
}

# Consultamos la infraestructura existente, sin gestionarla.
data "terraform_remote_state" "infra" {
  backend = "s3"

  config = {
    bucket = local.state_bucket
    key    = "infra/${var.environment}/terraform.tfstate"
    region = var.aws_region
  }
}

# Consultamos los recursos del backend existente.
data "terraform_remote_state" "backend" {
  backend = "s3"

  config = {
    bucket = local.state_bucket
    key    = "lambda-processing/${var.environment}/terraform.tfstate"
    region = var.aws_region
  }
}

# Comprobación inicial de las conexiones.
output "verified_resources" {
  value = {
    environment                = var.environment
    account_id                 = data.aws_caller_identity.current.account_id
    api_gateway_id             = data.terraform_remote_state.backend.outputs.api_id
    cloudfront_distribution_id = data.terraform_remote_state.infra.outputs.cloudfront_distribution_id
    knowledge_base_id          = data.terraform_remote_state.infra.outputs.knowledge_base_id
  }
}
