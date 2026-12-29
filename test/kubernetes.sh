#!/bin/bash
# Usage: test/kubernetes.sh postgres|cloudnative-pg
set -euo pipefail
cd "$(dirname "$0")/.."
variant=$1
k3s=rancher/k3s:v1.36.8-k3s1@sha256:be6b5f16c4979560eb7a6450470bff646e84e7c1f00d6cfc473c6c0894b2a834
# renovate: datasource=github-releases depName=cloudnative-pg/cloudnative-pg
CNPG_VERSION=1.31.0
export KUBECTL="docker exec -i unifi-k3s kubectl"
trap 'docker rm -fv unifi-k3s >/dev/null' EXIT

docker run -d --name unifi-k3s --privileged --tmpfs /run --tmpfs /var/run \
  "$k3s" server --disable traefik,metrics-server,servicelb >/dev/null
until grep -q ' Ready' <<<"$($KUBECTL get nodes 2>/dev/null)"; do sleep 2; done
image=$(sed -nE 's/.*image: (ghcr[^ ]+).*/\1/p' kubernetes/base/network.yaml)
docker tag unifi-network:local "$image"
docker save "$image" | docker exec -i unifi-k3s ctr -n k8s.io images import -

$KUBECTL create namespace unifi
$KUBECTL label namespace unifi pod-security.kubernetes.io/enforce=restricted
if [[ $variant == cloudnative-pg ]]; then
  curl -fsSL "https://raw.githubusercontent.com/cloudnative-pg/cloudnative-pg/release-${CNPG_VERSION%.*}/releases/cnpg-$CNPG_VERSION.yaml" | $KUBECTL apply --server-side -f - >/dev/null
  $KUBECTL -n cnpg-system rollout status deploy/cnpg-controller-manager --timeout=180s
else
  $KUBECTL -n unifi create secret generic unifi-postgres --from-literal=password="$(openssl rand -hex 32)"
fi
docker cp kubernetes unifi-k3s:/manifests
$KUBECTL -n unifi apply -k "/manifests/$variant"

test/e2e.sh unifi/unifi-network-0 first
$KUBECTL -n unifi delete pod --all
test/e2e.sh unifi/unifi-network-0 again
