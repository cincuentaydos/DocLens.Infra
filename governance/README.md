# Governance

Account-level guardrails, kept as a separate Terraform root (own state, own
apply cadence) from the application stack in `../main.tf` — these resources
change rarely, are touched by fewer people, and must never block or be
coupled to an app deploy.

Single AWS account for V1 — no AWS Organizations, no SCPs, no cross-account
roles.

## Implemented

- **`doclens-developers` IAM group** — `AdministratorAccess` plus two
  explicit-Deny guardrails (always win over any Allow, including
  AdministratorAccess): developers can't create/modify IAM identities or
  policies (the privilege-escalation vectors), and can't touch
  billing/account-closure actions. A third Deny locks a session down to
  self-service MFA/password management whenever MFA isn't present on it.
- **Developer IAM users** (`main.tf`'s `aws_iam_user.developers`, usernames
  in `variables.tf`) — identity and group membership only. Login profile /
  access keys are deliberately NOT managed here (would put a password or
  secret key into Terraform state); an admin issues those manually per
  person via the console, the same flow used for the first admin user.

## Not yet implemented

- AWS CloudTrail — account-level trail, log file validation, delivery to a
  dedicated S3 bucket.
- AWS Config — recorder + delivery channel, with managed rules relevant to
  the RGPD/audit requirements in the redefinition doc (e.g. S3 encryption,
  public-access checks).
- AWS Budgets — cost alarms per environment (currently set up manually in
  the console).

## One-time setup

Same pattern as `../bootstrap/`, once `../bootstrap/` has been applied:

```bash
cd governance
terraform init \
  -backend-config="bucket=<state_bucket from ../bootstrap output>" \
  -backend-config="key=governance/terraform.tfstate" \
  -backend-config="region=eu-west-1" \
  -backend-config="dynamodb_table=doclens-terraform-locks" \
  -backend-config="encrypt=true"
terraform plan
terraform apply
```
