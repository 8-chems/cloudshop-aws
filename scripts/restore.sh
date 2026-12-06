#!/usr/bin/env bash
# Restore a dump produced by backup.sh. DESTRUCTIVE: replaces the current data.
# Usage:
#   scripts/restore.sh backups/app_db_20261206T031500Z.sql.gz
#   scripts/restore.sh s3://my-bucket/backups/app_db_20261206T031500Z.sql.gz
set -euo pipefail

SRC="${1:?usage: restore.sh <file.sql.gz | s3://bucket/key>}"
APP_DIR="${APP_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$APP_DIR"
if [ -f .env ]; then set -a; . ./.env; set +a; fi

COMPOSE_FILES=(-f docker-compose.yml)
[ -f docker-compose.prod.yml ] && [ "${USE_PROD_COMPOSE:-true}" = "true" ] && COMPOSE_FILES+=(-f docker-compose.prod.yml)

if [[ "$SRC" == s3://* ]]; then
  LOCAL="$(mktemp --suffix=.sql.gz)"
  aws s3 cp "$SRC" "$LOCAL" --region "${AWS_REGION:-eu-west-3}"
else
  LOCAL="$SRC"
fi
gzip -t "$LOCAL"

echo "This will OVERWRITE database '$POSTGRES_DB'. Type the database name to continue:"
read -r CONFIRM
[ "$CONFIRM" = "$POSTGRES_DB" ] || { echo "Aborted."; exit 1; }

echo "Stopping API and dashboard to release connections..."
docker compose "${COMPOSE_FILES[@]}" stop backend dashboard

echo "Restoring..."
gunzip -c "$LOCAL" | docker compose "${COMPOSE_FILES[@]}" exec -T postgres \
  psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1 --single-transaction

echo "Restarting services..."
docker compose "${COMPOSE_FILES[@]}" start backend dashboard
echo "Restore complete."
