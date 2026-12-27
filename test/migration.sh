#!/bin/bash
# Network 10 with an external MongoDB, moved in place to this image.
set -euo pipefail
cd "$(dirname "$0")/.."
compose() { docker compose -f test/migration/compose.yaml --profile v10 --profile v11 "$@"; }
trap 'docker rm -f switch-unifi-migration-network10-1 >/dev/null 2>&1; compose down -v' EXIT

compose up -d network10 mongo postgres
test/e2e.sh unifi-migration-network10-1 first
compose stop network10
compose up -d network11
test/e2e.sh unifi-migration-network11-1 again
