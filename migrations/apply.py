#!/usr/bin/env python3
"""Apply the SQL migrations in this folder through the RDS Data API (ADR-008).

Aurora sits in a private, NAT-less VPC, so there is no direct psql
connection: every statement goes through `aws rds-data execute-statement`
using the cluster/secret ARNs from `terraform output`.

Applied files are recorded in public.schema_migrations, so re-running is a
no-op. Each file runs inside one Data API transaction.

Usage:
  python3 migrations/apply.py \
    --cluster-arn "$(terraform output -raw aurora_cluster_arn)" \
    --secret-arn  "$(terraform output -raw aurora_secret_arn)" \
    [--database doclens] [--region eu-west-1] [--dry-run]

Requires the AWS CLI v2 and credentials with rds-data:* on the cluster,
secretsmanager:GetSecretValue on the secret and kms:Decrypt on its key.
Statements are split on a trailing ';' at end of line, so migrations must
not contain dollar-quoted bodies (functions/DO blocks).
"""

import argparse
import json
import pathlib
import subprocess
import sys

HERE = pathlib.Path(__file__).resolve().parent


def split_statements(sql: str) -> list[str]:
    statements, current = [], []
    for line in sql.splitlines():
        stripped = line.strip()
        if not current and (not stripped or stripped.startswith("--")):
            continue
        current.append(line)
        if stripped.endswith(";"):
            statements.append("\n".join(current).strip().rstrip(";"))
            current = []
    if current and "\n".join(current).strip():
        statements.append("\n".join(current).strip().rstrip(";"))
    return statements


class DataApi:
    def __init__(self, cluster_arn: str, secret_arn: str, database: str, region: str):
        self.base = ["--resource-arn", cluster_arn, "--secret-arn", secret_arn, "--region", region]
        self.database = database

    def _call(self, command: str, *args: str) -> dict:
        out = subprocess.run(
            ["aws", "rds-data", command, *self.base, *args, "--output", "json"],
            check=True, capture_output=True, text=True,
        )
        return json.loads(out.stdout or "{}")

    def execute(self, sql: str, transaction_id: str | None = None) -> dict:
        args = ["--database", self.database, "--sql", sql]
        if transaction_id:
            args += ["--transaction-id", transaction_id]
        return self._call("execute-statement", *args)

    def begin(self) -> str:
        return self._call("begin-transaction", "--database", self.database)["transactionId"]

    def commit(self, transaction_id: str) -> None:
        self._call("commit-transaction", "--transaction-id", transaction_id)

    def rollback(self, transaction_id: str) -> None:
        self._call("rollback-transaction", "--transaction-id", transaction_id)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--cluster-arn", required=True)
    parser.add_argument("--secret-arn", required=True)
    parser.add_argument("--database", default="doclens")
    parser.add_argument("--region", default="eu-west-1")
    parser.add_argument("--dry-run", action="store_true", help="print the statements without running them")
    args = parser.parse_args()

    files = sorted(HERE.glob("[0-9][0-9][0-9]_*.sql"))
    if args.dry_run:
        for f in files:
            for statement in split_statements(f.read_text(encoding="utf-8")):
                print(f"-- {f.name}\n{statement};\n")
        return 0

    api = DataApi(args.cluster_arn, args.secret_arn, args.database, args.region)
    api.execute(
        "CREATE TABLE IF NOT EXISTS public.schema_migrations ("
        " filename text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now())"
    )
    applied = {
        record[0]["stringValue"]
        for record in api.execute("SELECT filename FROM public.schema_migrations").get("records", [])
    }

    for f in files:
        if f.name in applied:
            print(f"skip   {f.name}")
            continue
        transaction_id = api.begin()
        try:
            for statement in split_statements(f.read_text(encoding="utf-8")):
                api.execute(statement, transaction_id)
            api.execute(f"INSERT INTO public.schema_migrations (filename) VALUES ('{f.name}')", transaction_id)
            api.commit(transaction_id)
        except subprocess.CalledProcessError as error:
            api.rollback(transaction_id)
            print(f"FAILED {f.name}: {error.stderr}", file=sys.stderr)
            return 1
        print(f"apply  {f.name}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
