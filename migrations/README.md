# Migraciones de Aurora

SQL que Terraform no gestiona y que debe aplicarse una vez por entorno, después
de crear el clúster (`module.data`) y **antes** de la Knowledge Base
(`module.knowledge_base`) y del backend.

| Fichero                          | Contenido                                                                 |
|----------------------------------|---------------------------------------------------------------------------|
| `001_extensions_and_schemas.sql` | Extensión `vector` (pgvector) y esquema `kb` (ADR-008).                   |
| `002_documentos.sql`             | Tablas `documentos` y `documento_versiones` usadas por DocLens.Backend.   |
| `003_kb_embeddings.sql`          | Tabla `kb.embeddings` de la Knowledge Base + índices HNSW y de texto.     |

## Modelo de datos

- `documentos`: un documento por fila, con `empresa_id` (el claim
  `custom:tenantId` de Cognito) y `latest_version`. El backend incrementa
  `latest_version` de forma atómica dentro de una transacción del Data API,
  siempre filtrando por `empresa_id`.
- `documento_versiones`: una fila por versión subida. `s3_key` sigue la
  convención `{empresa_id}/documents/{documento_id}/v{n}.{ext}` y es única.
  `estado` recorre `PENDING` (URL prefirmada emitida) → `CLEAN` (GuardDuty sin
  amenazas, lo marca la Lambda Processor) → `PROCESSED`; `REJECTED` queda
  reservado para la ruta de amenazas, aún no conectada (ADR-011).
- `kb.embeddings`: almacén vectorial de Bedrock. Las columnas coinciden con el
  `field_mapping` de `modules/knowledge_base` (`id`, `embedding`, `chunk_texto`,
  `metadata`). `vector(1024)` corresponde a la dimensión por defecto de
  `amazon.titan-embed-text-v2:0`; si se cambia el modelo hay que cambiar la
  dimensión.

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

## Añadir una migración

Crear `NNN_descripcion.sql` con el siguiente número. No modificar ficheros ya
aplicados en algún entorno: crear uno nuevo.
