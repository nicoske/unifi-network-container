#!/bin/bash
# Usage: test/restore.sh <network container> <backup.unf>
set -euo pipefail
for _ in $(seq 60); do docker exec "$1" healthcheck 2>/dev/null && break; sleep 2; done
docker exec -i "$1" sh -c 'cat > /tmp/backup.unf' < "$2"
reply=$(docker exec "$1" sh -c '
  id=$(curl -sk -m 60 -F file=@/tmp/backup.unf https://localhost:8443/upload/backup | grep -o "\"backup_id\":\"[^\"]*" | head -1 | cut -d\" -f4)
  curl -sk -m 30 -H "Content-Type: application/json" https://localhost:8443/api/cmd/backup -d "{\"cmd\":\"restore\",\"backup_id\":\"$id\"}"')
grep -q '"rc":"ok"' <<<"$reply" || { echo "FAIL restore: $reply"; exit 1; }
echo "ok   restore accepted"
# Network restarts to apply it.
for _ in $(seq 30); do docker exec "$1" healthcheck >/dev/null 2>&1 || exit 0; sleep 1; done
echo "FAIL no restart after restore"; exit 1
