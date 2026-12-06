#!/usr/bin/env bash
# Runs ON THE EC2 INSTANCE (invoked by GitHub Actions through SSM Run Command).
# Usage: deploy.sh <ecr-repo-prefix> <image-tag> [bundle-s3-uri]
#   deploy.sh 123456789012.dkr.ecr.eu-west-3.amazonaws.com/cloudshop-dev abc1234 s3://bucket/deploy/bundle.tgz
# The prefix is "<registry host>/<project>-<environment>"; images are <prefix>/backend, /frontend, /dashboard.
set -euo pipefail

REGISTRY="${1:?ECR repository prefix required}"
REGISTRY_HOST="${REGISTRY%%/*}"
TAG="${2:?image tag required}"
BUNDLE="${3:-}"
APP_DIR=/opt/cloudshop
cd "$APP_DIR"

REGION="$(grep -E '^AWS_REGION=' .env | cut -d= -f2)"

# 1. Refresh compose files / scripts from the deploy bundle uploaded by CI
if [ -n "$BUNDLE" ]; then
  echo "==> Fetching deploy bundle"
  aws s3 cp "$BUNDLE" /tmp/bundle.tgz --region "$REGION"
  tar -xzf /tmp/bundle.tgz -C "$APP_DIR"
  chmod +x "$APP_DIR"/scripts/*.sh
  rm -f /tmp/bundle.tgz
fi

# 2. Record which images to run (idempotent edit of .env)
set_env() { # key value
  if grep -q "^$1=" .env; then sed -i "s|^$1=.*|$1=$2|" .env; else echo "$1=$2" >> .env; fi
}
set_env REGISTRY "$REGISTRY"
set_env IMAGE_TAG "$TAG"

COMPOSE=(docker compose -f docker-compose.yml -f docker-compose.prod.yml)
# When a DOMAIN is configured, Caddy (automatic HTTPS) replaces Nginx.
DOMAIN_VALUE="$(grep -E '^DOMAIN=' .env | cut -d= -f2 || true)"
if [ -n "$DOMAIN_VALUE" ]; then
  COMPOSE+=(-f docker-compose.https.yml)
  docker rm -f nginx_container >/dev/null 2>&1 || true   # free port 80 for Caddy
fi

# 3. Authenticate to ECR with the instance role (no stored credentials)
echo "==> ECR login"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY_HOST"

# 4. Pull and restart only what changed
echo "==> Pulling images ($TAG)"
"${COMPOSE[@]}" pull backend frontend dashboard
echo "==> Starting services"
"${COMPOSE[@]}" up -d --remove-orphans --no-build

# 5. Health checks: fail the deployment (non-zero exit) if the app is not healthy
container_healthy() { [ "$(docker inspect -f '{{.State.Health.Status}}' "$1" 2>/dev/null)" = "healthy" ]; }

all_healthy() {
  for c in postgres_container backend_container frontend_container dashboard_container; do
    container_healthy "$c" || return 1
  done
  if [ -n "$DOMAIN_VALUE" ]; then
    [ "$(docker inspect -f '{{.State.Running}}' caddy_container 2>/dev/null)" = "true" ]
  else
    curl -fsS http://127.0.0.1/healthz >/dev/null \
      && curl -fsS http://127.0.0.1/api/health >/dev/null \
      && curl -fsS -o /dev/null http://127.0.0.1/ \
      && curl -fsS http://127.0.0.1/dashboard/_stcore/health >/dev/null
  fi
}

echo "==> Waiting for health checks"
for i in $(seq 1 40); do
  if all_healthy; then
    echo "==> HEALTHY after $((i * 5))s"
    docker image prune -f >/dev/null
    "${COMPOSE[@]}" ps
    exit 0
  fi
  sleep 5
done

echo "!! Deployment unhealthy; recent logs:" >&2
"${COMPOSE[@]}" ps >&2
"${COMPOSE[@]}" logs --tail=40 >&2
exit 1
