#!/usr/bin/env bash
# Temporary development acceptance test. Pause downloads and disable competing syncs.
set -Eeuo pipefail
cd "$(dirname "$0")"
mode=${1:---full}
case "$mode" in --full|--check|--arcane) ;; *) echo "Usage: bash test-vpn.sh [--check|--arcane]"; exit 2;; esac
services=(gluetun qbittorrent slskd)
changed=0
step=preflight
fail() { echo "FAIL: $step: $*" >&2; exit 1; }
dc() { docker compose -p vpn "$@"; }
id() { docker inspect -f '{{.Id}}' "$1"; }
probe() { docker run --rm --pull never --network "container:$1" curlimages/curl -4fsS --max-time 5 https://api.ipify.org; }
cleanup() {
  local rc=$?
  trap - EXIT
  if ((rc)); then
    echo "FAILED at: $step"
    dc ps || true
    for s in "${services[@]}"; do
      docker inspect -f '{{.Name}} status={{.State.Status}} health={{if .State.Health}}{{.State.Health.Status}}{{end}} network={{.HostConfig.NetworkMode}}' "$s" 2>/dev/null || true
    done
    # Only allowlisted diagnostic messages; no environment or raw logs.
    dc logs --tail 100 gluetun 2>/dev/null | grep -Eo 'healthy!|restarting VPN|DNS server listening|DNS server.*ready|i/o timeout|context canceled' | tail -20 || true
    if ((changed)); then
      echo "Attempting full project recovery..."
      if dc up -d --force-recreate --wait --wait-timeout 180 >/dev/null 2>&1 && ready; then echo "Recovery: PASS"; else echo "Recovery: FAILED; keep downloads paused"; fi
    fi
  fi
  exit "$rc"
}
trap cleanup EXIT
ready() {
  local i g q s ip client
  for ((i=0;i<30;i++)); do
    if [[ $(docker inspect -f '{{.State.Health.Status}}' gluetun 2>/dev/null) == healthy &&
          $(docker inspect -f '{{.State.Health.Status}}' slskd 2>/dev/null) == healthy &&
          $(docker inspect -f '{{.State.Running}}' qbittorrent 2>/dev/null) == true ]]; then
      g=$(id gluetun) || return 1
      for client in qbittorrent slskd; do
        [[ $(docker inspect -f '{{.HostConfig.NetworkMode}}' "$client") == "container:$g" ]] || return 1
      done
      ip=$(docker exec gluetun cat /tmp/gluetun/ip 2>/dev/null) || continue
      q=$(probe qbittorrent 2>/dev/null) || continue
      s=$(probe slskd 2>/dev/null) || continue
      [[ -n "$ip" && "$ip" == "$q" && "$ip" == "$s" && "$ip" != "$host_ip" ]] && return 0
    fi
    sleep 2
  done
  return 1
}
storage() {
  docker exec slskd sh -c 'test -w /app && test -f /app/slskd.yml && test -w /data/downloads/music && test -w /data/downloads/incomplete/slskd' &&
  docker exec qbittorrent sh -c 'test -f /config/qBittorrent/qBittorrent.conf'
}
hashes() {
  docker exec slskd sha256sum /app/slskd.yml | cut -d' ' -f1
  docker exec qbittorrent sha256sum /config/qBittorrent/qBittorrent.conf | cut -d' ' -f1
}
dc config -q >/dev/null 2>&1 || fail "Invalid configuration (check .env locally; do not share resolved config)"
docker image inspect curlimages/curl >/dev/null 2>&1 || fail "Cached curlimages/curl image missing"
for s in "${services[@]}"; do
  [[ $(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$s" 2>/dev/null) == vpn ]] || fail "$s must already belong to the local vpn project"
done
host_ip=$(curl -4fsS --max-time 15 https://api.ipify.org) || fail "Host IP lookup failed"
echo "PASS: preflight"
step=baseline
if [[ "$mode" == --full ]]; then
  changed=1
  dc up -d --force-recreate --wait --wait-timeout 180 || fail "Initial project deployment"
fi
ready || fail "Health, namespace or VPN egress"
period=$(docker inspect -f '{{json .Config.Healthcheck.StartPeriod}}' gluetun)
[[ "$period" == 60000000000 ]] || fail "Expected 60-second startup period; observed $period"
storage || fail "Configuration files or slskd permissions"
before=$(hashes) || fail "Configuration hashes"
echo "PASS: health, namespace, VPN egress distinct from host, storage, startup period"
if [[ "$mode" == --arcane ]]; then
  step=arcane
  old=(); for s in "${services[@]}"; do old+=("$(id "$s")"); done
  echo "READY: original IDs captured; waiting up to 10 minutes for Arcane Git Sync"
  for ((attempt=0;attempt<120;attempt++)); do
    all_new=1
    for i in "${!services[@]}"; do
      current=$(id "${services[i]}" 2>/dev/null) || { all_new=0; continue; }
      [[ "$current" != "${old[i]}" ]] || all_new=0
    done
    if ((all_new)); then
      ready || fail "Arcane redeployment connectivity"
      storage || fail "Arcane storage"
      [[ $(hashes) == "$before" ]] || fail "Configuration contents changed; inspect locally"
      echo "PASS: Arcane recreated all three containers; VPN and storage verified"
      exit 0
    fi
    sleep 5
  done
  for i in "${!services[@]}"; do
    current=$(id "${services[i]}" 2>/dev/null || true)
    if [[ -n "$current" && "$current" != "${old[i]}" ]]; then echo "${services[i]}: recreated"; else echo "${services[i]}: not confirmed recreated"; fi
  done
  fail "Arcane did not recreate all three containers within the observation window"
fi
if [[ "$mode" == --check ]]; then echo "PASS: read-only checks (does not establish recreation occurred)"; exit 0; fi
step=restart
old_q=$(docker inspect -f '{{.State.StartedAt}}' qbittorrent)
old_s=$(docker inspect -f '{{.State.StartedAt}}' slskd)
dc restart gluetun || fail "Compose restart"
ready || fail "Restart recovery"
[[ $(docker inspect -f '{{.State.StartedAt}}' qbittorrent) != "$old_q" && $(docker inspect -f '{{.State.StartedAt}}' slskd) != "$old_s" ]] || fail "Dependents did not restart"
echo "PASS: Compose-managed restart"
step=recreation
old=(); for s in "${services[@]}"; do old+=("$(id "$s")"); done
dc up -d --force-recreate --wait --wait-timeout 180 || fail "Full recreation"
ready || fail "Recreation recovery"
for i in "${!services[@]}"; do [[ $(id "${services[i]}") != "${old[i]}" ]] || fail "${services[i]} was not recreated"; done
storage || fail "Storage after recreation"
[[ $(hashes) == "$before" ]] || fail "Configuration contents changed (application may rewrite settings; inspect locally)"
echo "PASS: full recreation and configuration persistence"
step=kill-switch
kill_inconclusive=0
# Sample a controlled VPN stop using concurrent DNS-independent HTTPS probes.
# Any successful response during the outage is inconclusive unless it shows host egress.
control() { docker run --rm --pull never --network container:gluetun curlimages/curl -fsS --max-time 5 -X PUT -H 'Content-Type: application/json' -d "{\"status\":\"$1\"}" http://127.0.0.1:8000/v1/vpn/status; }
direct() { docker run --rm --pull never --network "container:$1" curlimages/curl -4fsS --connect-timeout 2 --max-time 3 https://1.1.1.1/cdn-cgi/trace 2>/dev/null; }
direct qbittorrent >/dev/null && direct slskd >/dev/null || fail "Direct-IP probe baseline unavailable"
control stopped >/dev/null || fail "VPN control stop failed"
# Capture concurrent probes before automatic VPN recovery.
tmp=$(mktemp -d)
direct qbittorrent >"$tmp/q" & p1=$!
direct slskd >"$tmp/s" & p2=$!
a=0; b=0; wait "$p1" || a=$?; wait "$p2" || b=$?
control running >/dev/null 2>&1 || true
if grep -Fxq "ip=$host_ip" "$tmp/q" "$tmp/s"; then rm -rf "$tmp"; fail "Host egress observed"; fi
rm -rf "$tmp"
if ((a==0 || b==0)); then
  echo "INCONCLUSIVE: outage sample (VPN may already have recovered)"
  kill_inconclusive=1
elif [[ "$a" == 28 && "$b" == 28 ]]; then
  echo "PASS: both direct-IP probes timed out during sampled VPN stop"
else
  echo "INCONCLUSIVE: probe exit codes $a/$b (not both timeouts)"
  kill_inconclusive=1
fi
step=final
ready || fail "VPN recovery"
storage || fail "Final storage"
changed=0
echo "PASS: final health and VPN recovery"
if ((kill_inconclusive)); then
  echo "INCONCLUSIVE: kill switch needs another sample; all other local checks passed"
  exit 2
fi
echo "PASS: local acceptance checks; Arcane redeployment still requires separate verification"
