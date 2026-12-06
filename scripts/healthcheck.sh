#!/usr/bin/env bash
# External availability check for every component through the public entry point.
# Usage: scripts/healthcheck.sh [base-url]     e.g. scripts/healthcheck.sh http://203.0.113.10
set -u
BASE="${1:-http://localhost}"
fail=0
check() { # label path
  if curl -fsS -m 10 -o /dev/null "$BASE$2"; then printf '  OK    %-12s %s\n' "$1" "$2"
  else printf '  FAIL  %-12s %s\n' "$1" "$2"; fail=1; fi
}
echo "Health checks against $BASE"
check nginx     /healthz
check backend   /api/health          # also verifies PostgreSQL connectivity
check frontend  /
check streamlit /dashboard/_stcore/health
exit $fail
