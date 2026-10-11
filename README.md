# DocLens.Infra

Infraestructura compartida de la plataforma DocLens (Proyecto 52), gestionada con
**Terraform** (ver [ADR-002](../DocLens.Docs/docs/adrs/002-iac-strategy.md)).
Dos entornos, `sbx` y `prod`, en una única cuenta de AWS.

Este repositorio contiene todo lo que no depende del ritmo de despliegue de una
aplicación concreta: identidad, datos, almacenamiento de documentos, la Knowledge
Base de IA y el punto de entrada CloudFront/WAF/DNS. El cómputo propio del
backend (Lambda de API, Lambda Processor, Lambda de resultado OCR, API Gateway,
SQS) vive en [`DocLens.Backend/infra/terraform`](https://github.com/cincuentaydos/DocLens.Backend/tree/development/infra/terraform);
ver "Conexión entre repositorios".

## Estructura

```
bootstrap/     # una sola vez, estado local: crea el bucket S3 + la tabla DynamoDB
               # usados como backend remoto por ESTE repo, governance/ y
               # DocLens.Backend/infra/terraform
governance/    # estado propio: IAM de la cuenta (grupo de desarrolladores,
               # OIDC de GitHub Actions, roles de despliegue) — ver governance/README.md
migrations/    # SQL de Aurora (pgvector, esquema kb, tablas de documentos) + apply.py
main.tf        # módulo raíz — conecta los módulos siguientes
variables.tf
outputs.tf
envs/
  sbx.tfvars
  prod.tfvars
modules/
  network/          # VPC mínima + 2 subredes privadas, solo para el DB subnet group de Aurora
  auth/             # Cognito User Pool (tenantId / tipoUsuario / clienteId)
  kms/              # CMK por entorno (Aurora, secreto maestro, buckets de documentos)
  data/             # Aurora PostgreSQL Serverless v2 + Data API (ADR-008)
  documents/        # bucket S3 de documentos + GuardDuty Malware Protection (ADR-004) + bucket kb-source (ADR-014)
  knowledge_base/   # Bedrock Knowledge Base sobre Aurora+pgvector (ADR-001/008) — ver comentario de cabecera
  edge/             # Route 53 + ACM + CloudFront + WAF + bucket del frontend (ADR-009)
```

## Conexión entre repositorios

El CloudFront de `modules/edge` reenvía `/api/*` directamente a API Gateway
(ADR-009, CloudFront es el único punto de entrada), **sin modificar la ruta**: el
backend sirve sus rutas bajo `/api`. La URL del API la crea el módulo
`processing` de `DocLens.Backend`, en otro repositorio y otro estado. Ambos
estados leen las salidas del otro desde el mismo bucket de estado mediante
`terraform_remote_state`:

- **Este repo → Backend**: `data.terraform_remote_state.lambda` en `main.tf` lee
  `api_endpoint` para `module.edge`; `governance/` lee `api_lambda_arn`,
  `processor_lambda_arn`, `ocr_result_lambda_arn` y `artifacts_bucket_arn` para
  el rol de despliegue de CI.
- **Backend → este repo**: `processing` lee `document_bucket_arn`/`document_bucket_id`,
  `aurora_cluster_arn`/`aurora_secret_arn`, `user_pool_client_id`/`user_pool_endpoint`
  y `kms_key_arn` (ver `outputs.tf`).

Ninguno escribe en el estado del otro. Lo único delicado es el **orden del
primer despliegue**, porque cada dirección necesita que el otro estado exista.

`modules/documents` ya **no depende de `modules/edge`**: los orígenes CORS del
bucket de documentos salen del dominio propio (si `enable_custom_domain = true`)
y de la variable `frontend_origins`. Así el primer `apply` sin `edge` funciona.

### Orden del primer despliegue

1. Aplicar `bootstrap/` (una vez por cuenta).
2. Aplicar el módulo raíz **sin `edge`** (el estado de `processing` aún no existe):
   ```bash
   terraform apply -var-file=envs/sbx.tfvars \
     -target=module.network -target=module.auth -target=module.kms \
     -target=module.data -target=module.documents
   ```
3. Ejecutar las **migraciones SQL** (ver `migrations/README.md`). Son necesarias
   antes de la Knowledge Base (tabla `kb.embeddings`) y del backend (tablas
   `documents`/`document_versions`). Si el entorno ya tiene tablas creadas a
   mano con nombres en español, ejecutar antes
   `migrations/optional/rename_spanish_tables.sql`.
4. Aplicar la Knowledge Base:
   ```bash
   terraform apply -var-file=envs/sbx.tfvars -target=module.knowledge_base
   ```
5. Aplicar `DocLens.Backend/infra/terraform` (su módulo `processing` ya puede leer
   las salidas de este repo).
6. Aplicar de nuevo este módulo raíz, **sin `-target`**: `module.edge` ya puede leer
   `api_endpoint`.
7. Si `enable_custom_domain = false`, poner la URL de `terraform output site_url`
   en `frontend_origins` (`envs/<env>.tfvars`) y aplicar otra vez para habilitar
   CORS en el bucket de documentos (subidas desde el navegador).
8. Aplicar `governance/` (roles de despliegue de CI; lee los estados anteriores).

Después del primer despliegue, cada `terraform apply` en cualquiera de los repos
es independiente: `api_endpoint` no cambia con los despliegues normales de código.

## Configuración inicial

1. **Configurar credenciales de AWS** (`aws configure`, SSO o variables de
   entorno) para la cuenta de destino.
2. **Comprar un dominio** (manual, de pago, fuera de Terraform). Solo necesario
   para `modules/edge` con `enable_custom_domain = true`.
3. **Inicializar el backend de estado** (una vez por cuenta):
   ```bash
   cd bootstrap
   terraform init
   terraform apply
   terraform output   # anotar state_bucket y lock_table
   ```
4. **Rellenar `envs/sbx.tfvars` / `envs/prod.tfvars`** (`domain_name`,
   `enable_custom_domain`, `frontend_origins`).
5. **Inicializar el módulo raíz** contra el bucket del paso 3:
   ```bash
   terraform init \
     -backend-config="bucket=<state_bucket del paso 3>" \
     -backend-config="key=infra/sbx/terraform.tfstate" \
     -backend-config="region=eu-west-1" \
     -backend-config="dynamodb_table=doclens-terraform-locks" \
     -backend-config="encrypt=true"
   ```
   Para prod, `key=infra/prod/terraform.tfstate`.
6. **Planificar y aplicar** siguiendo el orden anterior.
7. **Apuntar el registrador a `terraform output name_servers`** si
   `create_hosted_zone = true` y el dominio no se registró en Route 53.

## Por qué RDS Data API en lugar de Lambda dentro de la VPC

Aurora Serverless v2 exige una VPC, pero con `enable_http_endpoint = true` tanto
las Lambdas de `processing` como Bedrock Knowledge Bases acceden por el plano de
API de AWS, sin conexión de red directa: sin NAT gateway y sin el arranque en
frío de una Lambda en VPC. Ver ADR-008 y el comentario de cabecera de
`modules/network`.

## CI

El workflow `CI` (`.github/workflows/ci.yml`) se ejecuta en cada pull request:
`terraform fmt -check -recursive` y `terraform init -backend=false` +
`terraform validate` para el módulo raíz, `bootstrap/` y `governance/`.

## Puntos pendientes conocidos

- `modules/knowledge_base` usa `aws_bedrockagent_knowledge_base`/`aws_bedrockagent_data_source`
  con almacenamiento RDS, que puede ir por detrás en el proveedor fijado
  `hashicorp/aws ~> 5.0`. Si `terraform plan` falla en este módulo, comentar su
  instanciación en `main.tf`; nada más depende de sus salidas salvo las salidas
  raíz `knowledge_base_*`.
- El plan de GuardDuty Malware Protection de `modules/documents` es una
  reconstrucción aproximada: verificar el esquema del recurso con la
  documentación actual de AWS.
- CloudTrail, AWS Config y Budgets siguen sin implementar (ver
  `governance/README.md`).
