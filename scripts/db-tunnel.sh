#!/usr/bin/env bash
# Forward the server's PostgreSQL (bound to 127.0.0.1:5432 on EC2) to localhost:15432,
# so DBeaver / psql on your laptop can connect WITHOUT opening port 5432 to the internet.
#
#   Via SSM (no SSH needed, default):   scripts/db-tunnel.sh ssm i-0123456789abcdef0 eu-west-3
#   Via SSH (if you enabled SSH):       scripts/db-tunnel.sh ssh ec2-user@203.0.113.10 ~/.ssh/id_ed25519
set -euo pipefail
MODE="${1:?mode: ssm | ssh}"
LOCAL_PORT="${LOCAL_PORT:-15432}"

case "$MODE" in
  ssm)
    INSTANCE="${2:?instance id}"; REGION="${3:-eu-west-3}"
    echo "Tunnel open on localhost:$LOCAL_PORT (Ctrl+C to close)"
    aws ssm start-session --target "$INSTANCE" --region "$REGION" \
      --document-name AWS-StartPortForwardingSession \
      --parameters "{\"portNumber\":[\"5432\"],\"localPortNumber\":[\"$LOCAL_PORT\"]}"
    ;;
  ssh)
    TARGET="${2:?user@host}"; KEY="${3:?path to private key}"
    echo "Tunnel open on localhost:$LOCAL_PORT (Ctrl+C to close)"
    ssh -N -i "$KEY" -L "$LOCAL_PORT:127.0.0.1:5432" "$TARGET"
    ;;
  *) echo "unknown mode $MODE"; exit 1 ;;
esac
