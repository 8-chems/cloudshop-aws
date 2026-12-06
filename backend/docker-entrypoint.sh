#!/bin/sh
# Apply database migrations, then start the API.
set -e

echo "Running Alembic migrations..."
alembic upgrade head

if [ "${SEED_DEMO_DATA:-false}" = "true" ]; then
  echo "Seeding demo data (idempotent)..."
  python -m app.seed
fi

exec "$@"
