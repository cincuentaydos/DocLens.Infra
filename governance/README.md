# Governance

Account-level guardrails, kept as a separate Terraform root (own state, own
apply cadence) from the application stack in `../main.tf` — these resources
change rarely, are touched by fewer people, and must never block or be
coupled to an app deploy.

Single AWS account for V1 — no AWS Organizations, no SCPs, no cross-account
roles.

## Scope (not yet implemented)

- AWS CloudTrail — account-level trail, log file validation, delivery to a
  dedicated S3 bucket.
- AWS Config — recorder + delivery channel, with managed rules relevant to
  the RGPD/audit requirements in the redefinition doc (e.g. S3 encryption,
  public-access checks).
- AWS Budgets — cost alarms per environment.
- IAM permission boundaries for the roles the app stack and `processing`
  create.

## Layout (once populated)

Same pattern as `../bootstrap/`: its own `backend "s3" {}` block, initialized
against the shared state bucket from `../bootstrap/` under its own key
(e.g. `key=governance/terraform.tfstate` — no per-environment split, this is
account-wide).
