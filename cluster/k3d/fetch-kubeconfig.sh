#!/usr/bin/env bash
# Copy the twin kubeconfig from the cluster host to ~/.kube/twin.yaml.
# Usage: ./fetch-kubeconfig.sh <user>@<host>
# Optional env: PIT_STOP_DIR (repo path on the host, default ~/pit-stop)
set -euo pipefail

target="${1:-}"
if [ -z "$target" ]; then
  sed -n '2,4p' "$0" >&2
  exit 2
fi

remote_dir="${PIT_STOP_DIR:-~/pit-stop}"
out="$HOME/.kube/twin.yaml"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

mkdir -p "$HOME/.kube"
ssh "$target" "cd $remote_dir && ./cluster/k3d/cluster.sh kubeconfig" > "$tmp"
grep -q 'server: https://' "$tmp" || { echo "did not receive a valid kubeconfig" >&2; exit 1; }

install -m 600 "$tmp" "$out"
echo "saved $out"
KUBECONFIG="$out" kubectl get nodes
