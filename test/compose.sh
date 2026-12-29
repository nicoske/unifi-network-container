#!/bin/bash
# Fresh install, container replacement, backup and restore into an empty stack.
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME=unifi-test UNIFI_IMAGE=unifi-network:local POSTGRES_PASSWORD=test
container=unifi-test-network-1
backup=$(mktemp)
trap 'docker rm -f "switch-$container" >/dev/null 2>&1; docker compose down -v; rm -f "$backup"' EXIT

docker compose up -d
path=$(test/e2e.sh "$container" first | tee /dev/stderr | grep -o '/dl/backup/.*')
docker exec "$container" curl -skf -b /tmp/jar "https://localhost:8443$path" > "$backup"

docker compose up -d --force-recreate
test/e2e.sh "$container" again

docker rm -f "switch-$container" >/dev/null
docker compose down -v
docker compose up -d
test/restore.sh "$container" "$backup"
test/e2e.sh "$container" again
