# Migraciones de Aurora

SQL que Terraform no gestiona y que debe aplicarse una vez por entorno, después
de crear el clúster (`module.data`) y **antes** de la Knowledge Base
(`module.knowledge_base`) y del backend.

| Fichero                          | Contenido                                                                 |
|----------------------------------|---------------------------------------------------------------------------|
| `001_extensions_and_schemas.sql` | Extensión `vector` (pgvector) y esquema `kb` (ADR-008).                   |
| `002_documents.sql`              | Tablas `documents` y `document_versions` usadas por DocLens.Backend.      |
| `003_kb_embeddings.sql`          | Tabla `kb.embeddings` de la Knowledge Base + índices HNSW y de texto.     |

## Modelo de datos

Nomenclatura: la estructura (tablas, columnas, restricciones, índices) y los
valores de estado del sistema van en inglés; el contenido de negocio (texto
extraído, tipos de documento como `contrato`) va en español como dato. Ver el
glosario `docs/glosario.md` de DocLens.Backend.

- `documents`: un documento por fila, con `tenant_id` (el claim
  `custom:tenantId` de Cognito), `latest_version`, `created_at` y
  `updated_at`. El backend incrementa `latest_version` de forma atómica dentro
  de una transacción del Data API, siempre filtrando por `tenant_id`.
- `document_versions`: una fila por versión subida (`document_id`,
  `version_number`, `s3_key`, `content_type`, `status`). `s3_key` sigue la
  convención `{tenant_id}/documents/{document_id}/v{version_number}.{ext}` y es
  única. `status` recorre `PENDING` (URL prefirmada emitida) → `CLEAN`
  (GuardDuty sin amenazas, lo marca la Lambda Processor) → `PROCESSED`;
  `REJECTED` queda reservado para la ruta de amenazas, aún no conectada
  (ADR-011). Las restricciones tienen nombre explícito
  (`document_versions_status_check`, `document_versions_s3_key_uq`…).
- `kb.embeddings`: almacén vectorial de Bedrock. Las columnas coinciden con el
  `field_mapping` de `modules/knowledge_base` (`id`, `embedding`, `chunk_texto`,
  `metadata`). `vector(1024)` corresponde a la dimensión por defecto de
  `amazon.titan-embed-text-v2:0`; si se cambia el modelo hay que cambiar la
  dimensión. Sus nombres (`chunk_texto`) no siguen todavía la norma: la
  Knowledge Base de sbx ya existe con ellos y cambiarlos obliga a recrearla.
  Queda como decisión pendiente.

## Cómo aplicarlas

Aurora está en una VPC privada sin NAT, así que no hay conexión `psql` directa:
`apply.py` ejecuta cada sentencia con `aws rds-data execute-statement`, una
transacción por fichero, y registra lo aplicado en `public.schema_migrations`
(volver a ejecutarlo no repite nada).

```bash
# desde la raíz del repo, con el módulo raíz ya aplicado para el entorno
python3 migrations/apply.py \
  --cluster-arn "$(terraform output -raw aurora_cluster_arn)" \
  --secret-arn  "$(terraform output -raw aurora_secret_arn)"

# ver las sentencias sin ejecutarlas
python3 migrations/apply.py --cluster-arn x --secret-arn y --dry-run
```

Requisitos: AWS CLI v2 y credenciales con `rds-data:*` sobre el clúster,
`secretsmanager:GetSecretValue` sobre el secreto y `kms:Decrypt` sobre su clave.
El script divide las sentencias por `;` al final de línea, por lo que las
migraciones no deben contener cuerpos con `$$` (funciones o bloques `DO`).

Las migraciones son idempotentes (`IF NOT EXISTS`) y se han probado en
PostgreSQL 17 + pgvector 0.8.0 en local; Aurora usa PostgreSQL 16.10
(`modules/data`).

## Entornos con tablas en español creadas a mano

Los ADR-007/008 describían las tablas como `documentos` y
`documento_versiones` (`empresa_id`, `version_numero`, `estado`, `creado_en`,
`actualizado_en`), y el backend las usaba antes de que existieran estas
migraciones. Si un entorno (p. ej. sbx) ya tiene esas tablas creadas a mano,
`002_documents.sql` crearía tablas nuevas y vacías al lado: **antes de
`apply.py` hay que renombrarlas** con
`optional/rename_spanish_tables.sql`. Ese fichero:

- no lo ejecuta `apply.py` (solo lee `NNN_*.sql` de esta carpeta);
- es idempotente y está protegido con comprobaciones de existencia: no hace
  nada si las tablas en español no existen o ya se renombraron;
- conserva los datos y no traduce los valores de `status` (el backend siempre
  escribió `PENDING`/`CLEAN`/…);
- es un único bloque `DO`, así que se puede enviar tal cual por el Data API:

```bash
aws rds-data execute-statement --resource-arn <cluster-arn> --secret-arn <secret-arn> \
  --database doclens --sql "$(cat migrations/optional/rename_spanish_tables.sql)"
```

Comprobar primero si existen: `SELECT to_regclass('public.documentos');`. Si
la tabla real tiene columnas distintas de las previstas, revisarlas antes con
`\d documento_versiones`; las columnas no listadas en el script no se tocan.

## Añadir una migración

Crear `NNN_descripcion.sql` con el siguiente número. No modificar ficheros ya
aplicados en algún entorno: crear uno nuevo.
