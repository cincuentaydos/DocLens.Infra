# Governance

Barreras de seguridad a nivel de cuenta, en una raíz de Terraform separada
(estado propio, ritmo de `apply` propio) del stack de aplicación de `../main.tf`:
estos recursos cambian poco, los toca menos gente y nunca deben bloquear ni
acoplarse a un despliegue de la aplicación.

Una única cuenta de AWS para la V1: sin AWS Organizations, sin SCPs, sin roles
entre cuentas.

## Implementado

- **Grupo IAM `doclens-developers`**: `AdministratorAccess` más denegaciones
  explícitas (siempre ganan a cualquier Allow, incluido AdministratorAccess):
  - no pueden crear/modificar identidades, políticas ni *permissions boundaries*
    de IAM (los vectores de escalada de privilegios);
  - solo pueden gestionar claves de acceso, contraseña de consola, MFA y demás
    credenciales de **su propio** usuario, no las de otros (p. ej. el admin);
  - solo pueden hacer `iam:PassRole` sobre los roles `doclens-*` de la
    aplicación (y nunca sobre los roles de CI `doclens-github-actions-*`);
  - no pueden tocar facturación ni el cierre de la cuenta;
  - una sesión sin MFA queda limitada a la autogestión de MFA/contraseña.
- **Usuarios IAM de desarrolladores** (`aws_iam_user.developers` en `main.tf`,
  nombres en `variables.tf`): solo identidad y pertenencia al grupo. El perfil
  de acceso y las claves **no** se gestionan aquí (pondrían una contraseña o una
  clave secreta en el estado de Terraform); un administrador las emite a mano
  desde la consola.
- **Proveedor OIDC de GitHub Actions** y roles de despliegue para sbx:
  - `doclens-github-actions-lambda-deploy-sbx` (DocLens.Backend):
    `lambda:UpdateFunctionCode`/`GetFunction` sobre las tres Lambdas
    (`api`, `processor`, `ocr_result`) y `s3:PutObject`/`GetObject` sobre
    `ci/*` del bucket de artefactos.
  - `doclens-github-actions-web-deploy-sbx` (DocLens.Web.Template): despliegue
    al bucket del frontend e invalidación de CloudFront.

  Ambos roles solo confían en tokens con `sub` del **entorno de GitHub `sbx`**
  (`repo:<org>/<repo>:environment:sbx`). Los workflows de CD declaran
  `environment:`, por lo que GitHub emite un `sub` por entorno y no por rama: una
  condición `ref:refs/heads/...` nunca coincidiría. Para limitar los despliegues
  a una rama hay que configurar la **regla de ramas de despliegue** del entorno
  `sbx` en GitHub (Settings → Environments → sbx): `development` en
  DocLens.Backend y `main` en DocLens.Web.Template. Para DocLens.Backend también
  se acepta el formato de `sub` inmutable de GitHub (con IDs de organización y
  repositorio, variables `github_org_id` y `backend_repo_id`), que GitHub indica
  como activo en ese repositorio.

## Sin implementar

Plan de implementación: DocLens.Docs → `docs/governance-plan.md`
("Plan de Gobernanza" en el sitio de documentación).

- AWS CloudTrail: trail de cuenta, validación de ficheros de log, entrega a un
  bucket S3 dedicado.
- AWS Config: grabador + canal de entrega, con reglas gestionadas relevantes para
  los requisitos de RGPD/auditoría (p. ej. cifrado de S3, acceso público).
- AWS Budgets: alarmas de coste por entorno (hoy configuradas a mano en la consola).
- Roles de despliegue para `prod`.

## Configuración inicial

Mismo patrón que `../bootstrap/`, una vez aplicado `../bootstrap/` y después de
que existan los estados `infra/sbx` y `lambda-processing/sbx` (este módulo los lee):

```bash
cd governance
terraform init \
  -backend-config="bucket=<state_bucket de ../bootstrap>" \
  -backend-config="key=governance/terraform.tfstate" \
  -backend-config="region=eu-west-1" \
  -backend-config="dynamodb_table=doclens-terraform-locks" \
  -backend-config="encrypt=true"
terraform plan
terraform apply
```
