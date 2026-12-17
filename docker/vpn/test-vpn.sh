#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
fail() { echo "FAIL: $*" >&2; exit 1; }
check() {
  local id ip q s client i
  for ((i=0;i<60;i++)); do
    if [[ $(docker inspect -f '{{.State.Health.Status}}' gluetun 2>/dev/null) == healthy &&
          $(docker inspect -f '{{.State.Health.Status}}' slskd 2>/dev/null) == healthy &&
          $(docker inspect -f '{{.State.Running}}' qbittorrent 2>/dev/null) == true ]]; then break; fi
    sleep 2
  done
  ((i<60)) || fail "Containers did not become ready"
  id=$(docker inspect -f '{{.Id}}' gluetun)
  for client in qbittorrent slskd; do
    [[ $(docker inspect -f '{{.HostConfig.NetworkMode}}' "$client") == "container:$id" ]] || fail "$client has stale VPN reference"
  done
  docker exec slskd sh -c 'test -w /app && test -f /app/slskd.yml && test -w /data/downloads/music && test -w /data/downloads/incomplete/slskd' || fail "slskd storage"
  ip=$(docker exec gluetun cat /tmp/gluetun/ip)
  q=$(docker exec qbittorrent curl -fsS --max-time 15 https://api.ipify.org)
  s=$(docker run --rm --pull never --network container:slskd curlimages/curl -fsS --max-time 15 https://api.ipify.org)
  [[ -n "$ip" && "$ip" == "$q" && "$ip" == "$s" ]] || fail "VPN IP mismatch"
  echo "PASS: health, network references, slskd storage, matching VPN egress"
}
docker compose config -q
docker image inspect curlimages/curl >/dev/null 2>&1 || fail "Existing temporary curlimages/curl image required; no automatic pull"
check
if [[ ${1:-} == --recovery ]]; then
  echo "Testing Compose-managed restart"
  docker compose restart gluetun
  check
  echo "Testing Compose-managed recreation"
  old=$(docker inspect -f '{{.Id}}' gluetun)
  docker compose up -d --force-recreate gluetun
  [[ $(docker inspect -f '{{.Id}}' gluetun) != "$old" ]] || fail "Gluetun was not recreated"
  check
fi
echo "PASS: requested checks"
