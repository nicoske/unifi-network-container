#!/bin/bash
# Upgrade from an older release. Expects its image as unifi-network:previous.
set -euo pipefail
cd "$(dirname "$0")/.."
export COMPOSE_PROJECT_NAME=unifi-upgrade UNIFI_IMAGE=unifi-network:local POSTGRES_PASSWORD=test
container=unifi-upgrade-network-1
previous=$(mktemp)
trap 'docker rm -f "switch-$container" >/dev/null 2>&1; docker compose down -v; rm -f "$previous"' EXIT

echo "services: {network: {image: unifi-network:previous}}" > "$previous"

docker compose -f compose.yaml -f "$previous" up -d
test/e2e.sh "$container" first
docker rm -f "switch-$container" >/dev/null
docker compose up -d
test/e2e.sh "$container" again
