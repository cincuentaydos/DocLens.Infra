# DocLens.Infra — Proyecto 52

Infraestructura compartida de DocLens (plataforma multi-tenant de IA para expedientes jurídicos) en AWS, gestionada solo con Terraform (ADR-002). Ver `README.md` para la estructura, la conexión con `DocLens.Backend` y el orden del primer despliegue.

## Norma de idioma

- **Documentación en español**: READMEs, `docs/`, ADRs, este fichero y las descripciones de pull requests.
- **Código en inglés**: HCL, nombres de recursos/variables/salidas de Terraform, scripts, comentarios en el código y mensajes de commit.
- Los términos técnicos se mantienen en su forma original.

## Nomenclatura

Fuente de verdad: el glosario `docs/glosario.md` de DocLens.Backend.

- **Estructura y estado del sistema en inglés**: tablas, columnas, restricciones, índices, la tabla de control de migraciones (`schema_migrations`) y los valores de estado del sistema (escaneo de malware y procesamiento: `PENDING`, `CLEAN`, `PROCESSED`, `REJECTED`). Ejemplos: `documents.tenant_id`, `document_versions.version_number`, `document_versions.status`.
- **Contenido de negocio en español como dato**: el contenido extraído de los documentos y los valores de dominio que ve el usuario (p. ej. tipos de documento `contrato`, `escrito`) se guardan como datos, no como esquema.
- **Código en inglés** (HCL, recursos, variables, scripts, comentarios, commits) y **documentación en español**.
- Las restricciones CHECK, UNIQUE y FK se nombran explícitamente (`<tabla>_<columna>_check`, `_uq`, `_fkey`, `_idx`).
- Excepciones pendientes de decisión (no tocar sin acordarlo): atributos de Cognito `custom:tipoUsuario` y `custom:clienteId` (y `custom:tenantId`, ya en inglés), y la tabla `kb.embeddings` (`chunk_texto`), que usa la Knowledge Base de sbx ya creada.

## Convenciones

- Entornos `sbx` y `prod` (`envs/*.tfvars`), región `eu-west-1`, una sola cuenta.
- Estado remoto compartido creado por `bootstrap/`; las salidas consumidas por `DocLens.Backend` (y viceversa) se leen con `terraform_remote_state`. No renombrar salidas sin actualizar el otro repo: `governance/` debe referenciar solo salidas que existan (`api_lambda_arn`, `processor_lambda_arn`, `ocr_result_lambda_arn`, `artifacts_bucket_arn`).
- No introducir dependencias de `module.documents` (u otros módulos aplicados en el primer `apply`) hacia `module.edge`: rompería el orden del primer despliegue.
- Esquema de Aurora: solo mediante ficheros nuevos `migrations/NNN_*.sql` (idempotentes, sin cuerpos `$$`), aplicados con `migrations/apply.py`. No editar migraciones ya aplicadas. `migrations/optional/` contiene SQL manual que `apply.py` no ejecuta.
- IAM con mínimo privilegio; los roles de CI confían solo en el `sub` OIDC del entorno de GitHub (`...:environment:sbx`).
- Nunca versionar estado ni planes (`*.tfstate*`, `tfplan*`).

## Validación

```bash
terraform fmt -check -recursive
terraform init -backend=false && terraform validate        # también en bootstrap/ y governance/
python3 migrations/apply.py --cluster-arn x --secret-arn y --dry-run
```

El workflow `CI` (`.github/workflows/ci.yml`) ejecuta lo mismo en cada pull request.
