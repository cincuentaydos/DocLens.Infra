# DocLens.Infra

Shared platform infrastructure for DocLens (Project 52), managed with
**Terraform** (see [ADR-002](../DocLens.Docs/docs/adrs/002-iac-strategy.md)).
Two environments: `sbx` and `prod`, single AWS account.

This repo owns everything that isn't specific to one application's deploy
cadence: identity, data, document storage, the AI knowledge base, and the
CloudFront/WAF/DNS entry point. The backend's own compute (API Lambda,
Processor Lambda, OCR result Lambda, API Gateway, SQS) lives in
[`DocLens.Lambda.Template/infra/terraform`](../DocLens.Lambda.Template/infra/terraform)
instead — see "Cross-repo wiring" below for why, and how the two are
connected.

## Layout

```
bootstrap/     # one-time, local state — creates the S3 bucket + DynamoDB table
               # used as the remote backend for THIS repo, governance/, and
               # DocLens.Lambda.Template's infra/terraform
governance/    # separate state — CloudTrail, Config, budgets, IAM boundaries
               # (see governance/README.md — not yet implemented)
main.tf        # root module — wires the modules below together
variables.tf
outputs.tf
envs/
  sbx.tfvars
  prod.tfvars
modules/
  network/         # minimal VPC + 2 private subnets — exists only for Aurora's DB subnet group
  auth/             # Cognito User Pool (tenantId / tipoUsuario / clienteId — see DocLens.Docs/docs/tenant-onboarding.md)
  data/             # Aurora PostgreSQL Serverless v2 + Data API (ADR-008)
  documents/        # S3 document bucket + GuardDuty Malware Protection (ADR-004)
  knowledge_base/   # Bedrock Knowledge Base on Aurora+pgvector (ADR-001/008) — best-effort, see the module's header comment
  edge/             # Route 53 + ACM + CloudFront + WAF + frontend S3 bucket (ADR-009)
```

## Cross-repo wiring

`modules/edge`'s CloudFront distribution proxies `/api/*` straight to API
Gateway (ADR-009 — CloudFront is the single app entry point), so it needs
the API's invoke URL. That URL is created by `DocLens.Lambda.Template`'s
`processing` module, in a different repo and a different Terraform state.
Rather than colocate all modules in one root (which would tie a backend
code deploy to this repo, and vice versa), the two states read each other's
outputs from the same shared S3 state bucket via `terraform_remote_state`:

- **This repo → Lambda.Template**: `main.tf`'s `data.terraform_remote_state.lambda`
  reads `processing`'s `api_endpoint` output, for `module.edge`.
- **Lambda.Template → this repo**: `processing`'s own root reads this repo's
  `document_bucket_arn`/`document_bucket_id`, `aurora_cluster_arn`/`aurora_secret_arn`,
  and `user_pool_client_id`/`user_pool_endpoint` outputs (see `outputs.tf`).

Both directions read a state file; neither writes to the other's state, so
there's no cross-repo locking. The only wrinkle is **first deploy order**,
since each direction needs the other's state to already exist:

1. Apply this repo's `bootstrap/` (once per account).
2. Apply this repo's root module **excluding `edge`**, since `processing`'s
   state doesn't exist yet:
   ```bash
   terraform apply -var-file=envs/sbx.tfvars \
     -target=module.network -target=module.auth -target=module.data \
     -target=module.documents -target=module.knowledge_base
   ```
3. Apply `DocLens.Lambda.Template/infra/terraform` (its `processing` module
   can now read this repo's outputs).
4. Apply this repo's root module again, with no `-target` — `module.edge`
   can now read `processing`'s `api_endpoint`.

After that first bootstrap, every later `terraform apply` in either repo is
independent — `api_endpoint` doesn't change across ordinary code deploys,
only if the API Gateway resource itself were destroyed and recreated.

## One-time setup

1. **Configure AWS credentials** (`aws configure`, SSO, or env vars) for the
   account you're deploying into.
2. **Buy a domain** (any cheap TLD works) — manual, billable, outside
   Terraform. Only needed for `modules/edge`.
3. **Bootstrap the state backend** (once per account):
   ```bash
   cd bootstrap
   terraform init
   terraform apply
   terraform output   # note state_bucket and lock_table
   ```
4. **Fill in `envs/sbx.tfvars` / `envs/prod.tfvars`** with your `domain_name`.
5. **Init the root module** against the bucket from step 3:
   ```bash
   terraform init \
     -backend-config="bucket=<state_bucket from step 3>" \
     -backend-config="key=infra/sbx/terraform.tfstate" \
     -backend-config="region=eu-west-1" \
     -backend-config="dynamodb_table=doclens-terraform-locks" \
     -backend-config="encrypt=true"
   ```
   Use `key=infra/prod/terraform.tfstate` for the prod environment instead.
6. **Plan, then apply** following the ordering in "Cross-repo wiring" above.
7. **Run the one-time Aurora migration** — `CREATE EXTENSION IF NOT EXISTS vector;`
   and the `kb` schema (ADR-008) — via the RDS Data API using the cluster
   ARN and secret ARN from `terraform output`. Not a Terraform resource; do
   this once per environment before the Knowledge Base module can index
   anything.
8. **Point your registrar at `terraform output name_servers`** if
   `create_hosted_zone=true` (the default) and you didn't register the
   domain directly through Route 53.

## Why the RDS Data API instead of Lambda-in-VPC

Aurora Serverless v2 still requires a VPC (an RDS constraint), but with
`enable_http_endpoint = true` both `processing`'s Lambdas and Bedrock
Knowledge Bases reach it over the AWS API plane instead of a direct network
connection — no NAT gateway, no VPC-attached Lambda cold-start penalty. See
ADR-008 and `modules/network`'s header comment.

## Known rough edges

- `modules/knowledge_base` uses `aws_bedrockagent_knowledge_base`/`aws_bedrockagent_data_source`
  with an RDS-backed storage configuration — a newer resource shape that may
  lag in the pinned `hashicorp/aws ~> 5.0` provider (see ADR-002's
  provider-lag note). If `terraform plan` fails on this module, comment its
  instantiation out of `main.tf`; nothing else depends on its outputs.
- `modules/documents`' GuardDuty Malware Protection plan (`aws_guardduty_malware_protection_plan`)
  is a best-effort reconstruction — verify the exact resource schema against
  current AWS docs before treating it as final.
