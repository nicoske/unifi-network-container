#!/bin/bash
# Fresh install, container replacement, backup and restore into an empty stack.
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME=unifi-test
container=unifi-test-network-1
backup=$(mktemp)
trap 'docker rm -f "switch-$container" >/dev/null 2>&1; docker compose down -v; rm -f "$backup"' EXIT

mkdir -p secrets
[[ -s secrets/postgres_password ]] || openssl rand -hex 32 > secrets/postgres_password
chmod 644 secrets/postgres_password

docker compose up -d --no-build
path=$(test/e2e.sh "$container" first | tee /dev/stderr | grep -o '/dl/backup/.*')
docker exec "$container" curl -skf -b /tmp/jar "https://localhost:8443$path" > "$backup"

docker compose up -d --no-build --force-recreate
test/e2e.sh "$container" again

docker rm -f "switch-$container" >/dev/null
docker compose down -v
docker compose up -d --no-build
test/restore.sh "$container" "$backup"
test/e2e.sh "$container" again
