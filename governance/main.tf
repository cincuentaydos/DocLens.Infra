# Account-level IAM guardrails — see README.md for why this is a separate
# Terraform root (own state, own apply cadence) from ../main.tf.
#
# Single AWS account for V1, so this state is account-wide, not split by
# environment like the app stack's envs/sbx.tfvars / envs/prod.tfvars.

terraform {
  required_version = ">= 1.9"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # Same shared state bucket ../bootstrap/ creates, own key — no per-env
  # split (see header comment above):
  #   terraform init \
  #     -backend-config="bucket=doclens-terraform-state-<ACCOUNT_ID>" \
  #     -backend-config="key=governance/terraform.tfstate" \
  #     -backend-config="region=eu-west-1" \
  #     -backend-config="dynamodb_table=doclens-terraform-locks" \
  #     -backend-config="encrypt=true"
  backend "s3" {}
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = "DocLens"
      ManagedBy = "terraform"
    }
  }
}

# --- Developers group ---
#
# Broad access (AdministratorAccess) so day-to-day work — deploying via
# Terraform, poking around any AWS service — has no friction, capped by two
# explicit-Deny guardrails below. An explicit Deny always overrides an Allow
# from any attached policy, including AdministratorAccess, regardless of
# attachment order.

resource "aws_iam_group" "developers" {
  name = "doclens-developers"
}

resource "aws_iam_group_policy_attachment" "developers_admin" {
  group      = aws_iam_group.developers.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

resource "aws_iam_group_policy" "developers_guardrail" {
  name  = "doclens-developers-guardrail"
  group = aws_iam_group.developers.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # The classic IAM privilege-escalation vectors: creating a new
        # identity, attaching/writing a policy, creating a role with a
        # favorable trust policy, stripping a permissions boundary.
        # Credentials on *other* users (another route to the same place —
        # e.g. a new access key or console password for the admin user)
        # are covered by DenyCredentialsOnOtherUsers below.
        Sid    = "DenyIamPrivilegeEscalation"
        Effect = "Deny"
        Action = [
          "iam:CreateUser",
          "iam:DeleteUser",
          "iam:UpdateUser",
          "iam:CreateGroup",
          "iam:DeleteGroup",
          "iam:UpdateGroup",
          "iam:AddUserToGroup",
          "iam:RemoveUserFromGroup",
          "iam:CreateRole",
          "iam:DeleteRole",
          "iam:UpdateAssumeRolePolicy",
          "iam:CreatePolicy",
          "iam:CreatePolicyVersion",
          "iam:SetDefaultPolicyVersion",
          "iam:DeletePolicy",
          "iam:DeletePolicyVersion",
          "iam:AttachUserPolicy",
          "iam:DetachUserPolicy",
          "iam:PutUserPolicy",
          "iam:DeleteUserPolicy",
          "iam:AttachGroupPolicy",
          "iam:DetachGroupPolicy",
          "iam:PutGroupPolicy",
          "iam:DeleteGroupPolicy",
          "iam:AttachRolePolicy",
          "iam:DetachRolePolicy",
          "iam:PutRolePolicy",
          "iam:DeleteRolePolicy",
          "iam:PutUserPermissionsBoundary",
          "iam:DeleteUserPermissionsBoundary",
          "iam:PutRolePermissionsBoundary",
          "iam:DeleteRolePermissionsBoundary"
        ]
        Resource = "*"
      },
      {
        # Self-service only: a developer can manage their own access keys,
        # console password and MFA, but not anyone else's. Without this,
        # AdministratorAccess lets them mint an access key or reset the
        # console password of the admin user (full takeover), or deactivate
        # another user's MFA — the last one even from a session without MFA,
        # since the MFA actions are exempt from DenyAllExceptSelfServiceWithoutMfa.
        # $${aws:username} is escaped so Terraform leaves the IAM policy
        # variable for AWS to resolve per request.
        Sid    = "DenyCredentialsOnOtherUsers"
        Effect = "Deny"
        Action = [
          "iam:CreateAccessKey",
          "iam:UpdateAccessKey",
          "iam:DeleteAccessKey",
          "iam:CreateLoginProfile",
          "iam:UpdateLoginProfile",
          "iam:DeleteLoginProfile",
          "iam:EnableMFADevice",
          "iam:DeactivateMFADevice",
          "iam:ResyncMFADevice",
          "iam:CreateServiceSpecificCredential",
          "iam:UpdateServiceSpecificCredential",
          "iam:ResetServiceSpecificCredential",
          "iam:DeleteServiceSpecificCredential",
          "iam:UploadSSHPublicKey",
          "iam:UpdateSSHPublicKey",
          "iam:DeleteSSHPublicKey",
          "iam:UploadSigningCertificate",
          "iam:UpdateSigningCertificate",
          "iam:DeleteSigningCertificate"
        ]
        NotResource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:user/$${aws:username}"
      },
      {
        # Passing a role to a service (Lambda, EC2, ECS, ...) runs code with
        # that role's permissions, so an unrestricted PassRole would let a
        # developer borrow any role more powerful than their own. Limited to
        # the app stacks' own roles (all named doclens-*, in this repo and
        # DocLens.Backend's processing module).
        Sid         = "DenyPassRoleOutsideApp"
        Effect      = "Deny"
        Action      = "iam:PassRole"
        NotResource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/doclens-*"
      },
      {
        # doclens-* above also matches the GitHub Actions deploy roles below.
        # They only trust GitHub's OIDC provider, so no service could assume
        # them anyway — denied explicitly so that stays true if a trust
        # policy ever changes.
        Sid      = "DenyPassRoleCiRoles"
        Effect   = "Deny"
        Action   = "iam:PassRole"
        Resource = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/doclens-github-actions-*"
      },
      {
        Sid    = "DenyBillingAndAccount"
        Effect = "Deny"
        Action = [
          "aws-portal:*",
          "account:CloseAccount",
          "account:PutContactInformation",
          "account:PutChallengeQuestions",
          "organizations:*",
          "budgets:ModifyBudget",
          "budgets:DeleteBudget"
        ]
        Resource = "*"
      },
      {
        # Same spirit as the two guardrails above, different trigger: if
        # MFA isn't present on the session, only allow the handful of
        # actions needed to set MFA up (or manage your own password) —
        # everything else is denied. This is AWS's own documented pattern
        # for "force MFA" (see the IAM user guide's example policy of the
        # same name).
        Sid    = "DenyAllExceptSelfServiceWithoutMfa"
        Effect = "Deny"
        NotAction = [
          "iam:CreateVirtualMFADevice",
          "iam:EnableMFADevice",
          "iam:ResyncMFADevice",
          "iam:DeactivateMFADevice",
          "iam:ListMFADevices",
          "iam:ListVirtualMFADevices",
          "iam:GetUser",
          "iam:ChangePassword",
          "iam:GetAccountPasswordPolicy",
          "sts:GetSessionToken"
        ]
        Resource = "*"
        Condition = {
          BoolIfExists = { "aws:MultiFactorAuthPresent" = "false" }
        }
      }
    ]
  })
}

# --- Developer users ---
#
# Identity + group membership only — no login profile, no access key.
# Provisioning actual credentials (console password or access key) for each
# person is a manual console step by an admin, same flow used for the
# initial admin user — keeps secrets out of Terraform state entirely.

resource "aws_iam_user" "developers" {
  for_each = toset(var.developer_usernames)
  name     = each.value
}

resource "aws_iam_user_group_membership" "developers" {
  for_each = aws_iam_user.developers
  user     = each.value.name
  groups   = [aws_iam_group.developers.name]
}

# --- GitHub Actions OIDC ---
#
# Lets GitHub Actions workflows assume IAM roles by presenting a short-lived
# OIDC token instead of long-lived AWS access keys stored as repo secrets
# (architecture.md's documented CI/CD pattern). Account-level, singleton —
# AWS allows only one provider per issuer URL per account — so this lives
# here even though the roles that trust it (below) are added incrementally,
# one per repo/environment, as each one's deploy pipeline is built.

data "tls_certificate" "github_actions" {
  url = "https://token.actions.githubusercontent.com/.well-known/openid-configuration"
}

resource "aws_iam_openid_connect_provider" "github_actions" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.github_actions.certificates[0].sha1_fingerprint]
}

# --- DocLens.Web.Template CD -> sbx ---
#
# Reads the frontend bucket + CloudFront distribution this role needs to be
# scoped to from ../main.tf's state — same shared state bucket, different
# key, same pattern DocLens.Backend uses to read this repo's state
# (see ../README.md "Cross-repo wiring"), just within this one repo instead
# of across two.

data "aws_caller_identity" "current" {}

locals {
  state_bucket = "doclens-terraform-state-${data.aws_caller_identity.current.account_id}"
}

data "terraform_remote_state" "infra_sbx" {
  backend = "s3"

  config = {
    bucket = local.state_bucket
    key    = "infra/sbx/terraform.tfstate"
    region = var.aws_region
  }
}

# --- DocLens.Backend CD -> sbx ---
#
# Same pattern as the web deploy role below, reading DocLens.Backend's
# own state (a different repo, same shared state bucket) for the three
# Lambda function ARNs this role needs to be scoped to.

data "terraform_remote_state" "lambda_sbx" {
  backend = "s3"

  config = {
    bucket = local.state_bucket
    key    = "lambda-processing/sbx/terraform.tfstate"
    region = var.aws_region
  }
}

resource "aws_iam_role" "github_actions_lambda_deploy_sbx" {
  name = "doclens-github-actions-lambda-deploy-sbx"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github_actions.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        # Only the job that targets the GitHub "sbx" environment. cd.yml
        # declares `environment:`, so GitHub issues an environment-scoped
        # subject ("...:environment:sbx") instead of a ref-scoped one —
        # a "ref:refs/heads/development" condition would never match. The
        # branch restriction belongs in the environment's deployment branch
        # policy (Settings → Environments → sbx → development only).
        #
        # Two subject shapes are accepted: the classic name-based one and
        # GitHub's immutable-subject format (owner/repo IDs), which GitHub
        # reports as enabled for this repo (actions/oidc/customization/sub:
        # use_immutable_subject = true).
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = [
            "repo:${var.github_org}/DocLens.Backend:environment:sbx",
            "repo:${var.github_org}@${var.github_org_id}/DocLens.Backend@${var.backend_repo_id}:environment:sbx"
          ]
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github_actions_lambda_deploy_sbx" {
  name = "doclens-github-actions-lambda-deploy-sbx"
  role = aws_iam_role.github_actions_lambda_deploy_sbx.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # UpdateFunctionCode only — this pipeline deploys code, not
        # infrastructure. Route/IAM/queue changes still go through a
        # reviewed `terraform apply` in DocLens.Backend's own
        # infra/terraform (architecture.md's documented split).
        Sid    = "LambdaCodeDeploy"
        Effect = "Allow"
        Action = ["lambda:UpdateFunctionCode", "lambda:GetFunction"]
        Resource = [
          # Exactly the three functions DocLens.Backend's infra/terraform
          # outputs (and .github/workflows/cd.yml updates). Add new ARNs
          # here only once the matching output exists in that repo's state,
          # or this root fails to plan.
          data.terraform_remote_state.lambda_sbx.outputs.api_lambda_arn,
          data.terraform_remote_state.lambda_sbx.outputs.processor_lambda_arn,
          data.terraform_remote_state.lambda_sbx.outputs.ocr_result_lambda_arn
        ]
      },
      {
        # Stages the CI-built package before UpdateFunctionCode reads it —
        # see infra/terraform/modules/processing/artifacts.tf for why a
        # self-contained .NET build needs this instead of a direct upload.
        # GetObject is needed too: Lambda's UpdateFunctionCode fetches the
        # object using this same caller's authorization, not its own
        # execution role.
        Sid      = "StageArtifact"
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject"]
        Resource = "${data.terraform_remote_state.lambda_sbx.outputs.artifacts_bucket_arn}/ci/*"
      },
      {
        # DocLens.Backend/migrations/run-migrations.sh, run as a cd.yml step
        # before the Lambda code deploy — same RDS Data API access pattern
        # the Lambdas themselves use (ADR-008, no VPC networking).
        Sid    = "RunMigrations"
        Effect = "Allow"
        Action = [
          "rds-data:ExecuteStatement",
          "rds-data:BatchExecuteStatement",
          "rds-data:BeginTransaction",
          "rds-data:CommitTransaction",
          "rds-data:RollbackTransaction"
        ]
        Resource = data.terraform_remote_state.infra_sbx.outputs.aurora_cluster_arn
      },
      {
        Sid      = "RunMigrationsSecret"
        Effect   = "Allow"
        Action   = ["secretsmanager:GetSecretValue"]
        Resource = data.terraform_remote_state.infra_sbx.outputs.aurora_secret_arn
      },
      {
        # The RDS-managed master secret is encrypted with the app-data CMK
        # (modules/data's master_user_secret_kms_key_id), so GetSecretValue
        # alone fails with "Access to KMS is not allowed". Scoped to
        # Decrypt via Secrets Manager only — not a general use of the key.
        Sid      = "RunMigrationsSecretKms"
        Effect   = "Allow"
        Action   = ["kms:Decrypt"]
        Resource = data.terraform_remote_state.infra_sbx.outputs.kms_key_arn
        Condition = {
          StringEquals = { "kms:ViaService" = "secretsmanager.eu-west-1.amazonaws.com" }
        }
      }
    ]
  })
}

resource "aws_iam_role" "github_actions_web_deploy_sbx" {
  name = "doclens-github-actions-web-deploy-sbx"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github_actions.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        # Same reasoning as the Backend role above: DocLens.Web.Template's
        # cd.yml deploys through the "sbx" GitHub environment, so the subject
        # is environment-scoped. Restrict that environment to `main` in the
        # repo settings to pin deploys to the main branch.
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = "repo:${var.github_org}/DocLens.Web.Template:environment:sbx"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "github_actions_web_deploy_sbx" {
  name = "doclens-github-actions-web-deploy-sbx"
  role = aws_iam_role.github_actions_web_deploy_sbx.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3Deploy"
        Effect = "Allow"
        Action = ["s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
        Resource = [
          data.terraform_remote_state.infra_sbx.outputs.frontend_bucket_arn,
          "${data.terraform_remote_state.infra_sbx.outputs.frontend_bucket_arn}/*"
        ]
      },
      {
        Sid      = "CloudFrontInvalidate"
        Effect   = "Allow"
        Action   = ["cloudfront:CreateInvalidation"]
        Resource = data.terraform_remote_state.infra_sbx.outputs.cloudfront_distribution_arn
      }
    ]
  })
}
