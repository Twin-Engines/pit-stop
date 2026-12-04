#!/usr/bin/env bash
# Manage the "twin" k3d cluster (1 server, 2 agents) on the cluster host.
# Usage: ./cluster.sh create|delete|recreate|status|kubeconfig
# Optional env: TWIN_TS_NAME, TWIN_TS_IP, TWIN_API_PORT, K3S_IMAGE
set -euo pipefail

CLUSTER_NAME="twin"
SERVERS=1
AGENTS=2
API_PORT="${TWIN_API_PORT:-6443}"
CREATE_TIMEOUT="180s"

log() { printf '[cluster] %s\n' "$*" >&2; }
die() { log "error: $*"; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is not installed"; }

tailscale_ip() {
  if [[ -n "${TWIN_TS_IP:-}" ]]; then echo "$TWIN_TS_IP"; return; fi
  need tailscale
  tailscale ip -4 | head -n1
}

tailscale_name() {
  if [[ -n "${TWIN_TS_NAME:-}" ]]; then echo "${TWIN_TS_NAME%.}"; return; fi
  need tailscale; need python3
  tailscale status --json \
    | python3 -c 'import json,sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))'
}

cluster_exists() {
  k3d cluster list -o json | python3 -c \
    'import json,sys; sys.exit(0 if any(c["name"]==sys.argv[1] for c in json.load(sys.stdin)) else 1)' \
    "$CLUSTER_NAME"
}

create() {
  need docker; need k3d; need kubectl; need python3
  docker info >/dev/null 2>&1 || die "Docker is not running"
  cluster_exists && die "cluster '$CLUSTER_NAME' already exists (use: $0 recreate)"

  local ts_ip ts_name ts_short
  ts_ip="$(tailscale_ip)"
  ts_name="$(tailscale_name)"
  ts_short="${ts_name%%.*}"
  [[ -n "$ts_ip" && -n "$ts_name" ]] || die "could not read Tailscale IP/name; is Tailscale up?"
  log "Tailscale: $ts_name ($ts_ip)"

  # Add the Tailscale IP and names to the API certificate so kubectl works from other machines.
  local args=(
    cluster create "$CLUSTER_NAME"
    --servers "$SERVERS"
    --agents "$AGENTS"
    --api-port "0.0.0.0:${API_PORT}"
    --k3s-arg "--tls-san=${ts_ip}@server:*"
    --k3s-arg "--tls-san=${ts_name}@server:*"
    --k3s-arg "--tls-san=${ts_short}@server:*"
    --wait
    --timeout "$CREATE_TIMEOUT"
  )
  [[ -n "${K3S_IMAGE:-}" ]] && args+=(--image "$K3S_IMAGE")

  local start end
  start=$(date +%s)
  k3d "${args[@]}"
  kubectl --context "k3d-${CLUSTER_NAME}" wait --for=condition=Ready node --all --timeout=120s
  end=$(date +%s)
  log "cluster '$CLUSTER_NAME' ready in $((end - start))s"
  kubectl --context "k3d-${CLUSTER_NAME}" get nodes -o wide
}

delete() {
  need k3d; need python3
  if cluster_exists; then
    k3d cluster delete "$CLUSTER_NAME"
  else
    log "cluster '$CLUSTER_NAME' does not exist, nothing to delete"
  fi
}

# Kubeconfig with the Tailscale name as server address instead of localhost.
kubeconfig() {
  need k3d
  local ts_name
  ts_name="$(tailscale_name)"
  k3d kubeconfig get "$CLUSTER_NAME" \
    | sed -E "s#server: https://[^[:space:]]+#server: https://${ts_name}:${API_PORT}#"
}

status() {
  need kubectl
  kubectl --context "k3d-${CLUSTER_NAME}" get nodes -o wide
}

case "${1:-}" in
  create)     create ;;
  delete)     delete ;;
  recreate)   delete; create ;;
  kubeconfig) kubeconfig ;;
  status)     status ;;
  *) sed -n '2,4p' "$0" >&2; exit 2 ;;
esac
