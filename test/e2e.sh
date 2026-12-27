#!/bin/bash
# Usage: test/e2e.sh <container | namespace/pod> [first|again]
set -euo pipefail
cd "$(dirname "$0")"

target=$1 phase=${2:-first}
kubectl=${KUBECTL:-kubectl}
base=https://localhost:8443
mac=02:4d:54:47:00:03
python=python:3.14-slim@sha256:6d1ef73b35eb9aa9e2e268517bc82e2e8ec7a74dbac397b46c70b020331084d0
device="pip -q install --root-user-action=ignore cryptography==46.0.3 && exec python -u /s/device.py --kind switch --mac $mac --url URL --ip 10.254.10.4 --state /tmp/sw.json"

if [[ $target == */* ]]; then
  run() { $kubectl -n "${target%/*}" exec -i "${target#*/}" -- "$@"; }
  logs() { $kubectl -n "${target%/*}" logs --tail 40 "${target#*/}"; }
  start_switch() {
    $kubectl delete --ignore-not-found --now pod/switch configmap/switch
    $kubectl create configmap switch --from-file=device.py=/dev/stdin < unifi_device.py
    $kubectl run switch --image="$python" --restart=Never --overrides='{"spec":{"volumes":[{"name":"s","configMap":{"name":"switch"}}],"containers":[{"name":"switch","image":"'"$python"'","command":["sh","-c","'"${device//URL/http://unifi-network.${target%/*}:8080/inform}"'"],"volumeMounts":[{"name":"s","mountPath":"/s"}]}]}}'
  }
else
  run() { docker exec -i "$target" "$@"; }
  logs() { docker logs --tail 40 "$target"; }
  start_switch() {
    docker rm -f "switch-$target" 2>/dev/null || true
    docker run -d --name "switch-$target" --network "container:$target" -v "$PWD/unifi_device.py:/s/device.py:ro" "$python" \
      sh -c "${device//URL/http://127.0.0.1:8080/inform}"
  }
fi
api() {
  run sh -c '
    token=$(awk "/csrf_token/{print \$7}" /tmp/jar 2>/dev/null)
    exec curl -sk -m 60 -b /tmp/jar -c /tmp/jar -H "Content-Type: application/json" -H "X-Csrf-Token: $token" "$@"' sh "$@"
}
post() { # label, path, body
  local reply; reply=$(api "$base$2" -d "$3"); ok "$reply" "$1"
}
ok() { grep -q '"rc":"ok"' <<<"$1" || { echo "FAIL $2: ${1:0:300}"; exit 1; }; echo "ok   $2"; }

wait_ready() {
  for _ in $(seq 150); do
    grep -q '"db_connected":true\|"up":true' <<<"$(run curl -fs http://127.0.0.1:8080/status 2>/dev/null)" && return
    sleep 2
  done
  echo "FAIL not ready"; logs; exit 1
}
device_state() { api "$base/api/s/default/stat/device-basic" | tr '{' '\n' | grep "$mac" | grep -o '"state":[0-9]*' | cut -d: -f2; }

wait_ready; echo "ok   ready"

if [[ $phase == first ]]; then
  post "create admin" /api/cmd/sitemgr '{"cmd":"add-default-admin","name":"labadmin","email":"lab@example.test","x_password":"lab-only-Passw0rd"}'
  post "finish setup" /api/cmd/system '{"cmd":"set-installed"}'
fi
if [[ $target != *network10* ]]; then
  grep -q 'id="login"' <<<"$(api "$base/manage/account/login?redirect=%2Fmanage")" || { echo "FAIL login page"; exit 1; }
  echo "ok   login page"
fi
post "local login" /api/login '{"username":"labadmin","password":"lab-only-Passw0rd"}'

if [[ $phase == first ]]; then
  post "create VLAN" /api/s/default/rest/networkconf '{"name":"lab20","purpose":"vlan-only","vlan":20,"vlan_enabled":true,"enabled":true}'
  start_switch >/dev/null
  for _ in $(seq 30); do [[ -n $(device_state || true) ]] && break; sleep 2; done
  post "adopt switch" /api/s/default/cmd/devmgr '{"cmd":"adopt","mac":"02:4d:54:47:00:03"}'
  for _ in $(seq 40); do [[ $(device_state || true) == 1 ]] && break; sleep 2; done
fi
[[ $(device_state) == 1 || $phase == again ]] || { echo "FAIL switch state $(device_state)"; logs; exit 1; }
[[ -n $(device_state) ]] || { echo "FAIL switch lost"; exit 1; }
echo "ok   switch adopted"

grep -q lab20 <<<"$(api $base/api/s/default/rest/networkconf)" || { echo "FAIL VLAN lost"; exit 1; }
echo "ok   VLAN present"
backup=$(api $base/api/s/default/cmd/backup -d '{"cmd":"backup","days":0}')
ok "$backup" "backup"
echo "     $(grep -o '/dl/[^"]*' <<<"$backup")"
