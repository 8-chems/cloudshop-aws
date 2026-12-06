#!/usr/bin/env bash
# PostgreSQL backup: pg_dump -> gzip -> local retention -> optional S3 upload.
# Runs ON THE SERVER (cron, 03:15 daily) or on your laptop next to docker-compose.yml.
#   Env (read from .env when present): BACKUP_DIR, RETENTION_DAYS, BACKUP_S3_BUCKET, AWS_REGION
set -euo pipefail

APP_DIR="${APP_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
cd "$APP_DIR"
if [ -f .env ]; then set -a; . ./.env; set +a; fi

BACKUP_DIR="${BACKUP_DIR:-$APP_DIR/backups}"
RETENTION_DAYS="${RETENTION_DAYS:-7}"
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
FILE="$BACKUP_DIR/${POSTGRES_DB:-app_db}_$STAMP.sql.gz"
mkdir -p "$BACKUP_DIR"

COMPOSE_FILES=(-f docker-compose.yml)
[ -f docker-compose.prod.yml ] && [ "${USE_PROD_COMPOSE:-true}" = "true" ] && COMPOSE_FILES+=(-f docker-compose.prod.yml)

echo "[$(date -u +%FT%TZ)] Dumping ${POSTGRES_DB} to $FILE"
# -T: no TTY (needed in cron). The password is already inside the container.
docker compose "${COMPOSE_FILES[@]}" exec -T postgres \
  pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner --clean --if-exists \
  | gzip -9 > "$FILE.tmp"
mv "$FILE.tmp" "$FILE"
# A valid dump contains at least the CREATE TABLE statements
gzip -t "$FILE"
echo "[$(date -u +%FT%TZ)] Backup OK ($(du -h "$FILE" | cut -f1))"

# Local retention
find "$BACKUP_DIR" -name '*.sql.gz' -mtime +"$RETENTION_DAYS" -print -delete

# Optional off-host copy (S3 lifecycle rule expires objects after 30 days)
if [ -n "${BACKUP_S3_BUCKET:-}" ]; then
  aws s3 cp "$FILE" "s3://$BACKUP_S3_BUCKET/backups/$(basename "$FILE")" --region "${AWS_REGION:-eu-west-3}"
  echo "[$(date -u +%FT%TZ)] Uploaded to s3://$BACKUP_S3_BUCKET/backups/"
fi
