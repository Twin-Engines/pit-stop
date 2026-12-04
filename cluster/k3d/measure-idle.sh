#!/usr/bin/env bash
# Average idle CPU and memory of the twin cluster containers.
# Usage: ./measure-idle.sh [samples=10] [interval=6]
set -euo pipefail

SAMPLES="${1:-10}"
INTERVAL="${2:-6}"
FILTER="name=k3d-twin-"

containers=$(docker ps --filter "$FILTER" --format '{{.Names}}')
[[ -n "$containers" ]] || { echo "no k3d-twin containers running" >&2; exit 1; }

tmp="$(mktemp)"; trap 'rm -f "$tmp"' EXIT
for ((i = 1; i <= SAMPLES; i++)); do
  # shellcheck disable=SC2086
  docker stats --no-stream --format '{{.Name}} {{.CPUPerc}} {{.MemUsage}}' $containers >> "$tmp"
  if ((i < SAMPLES)); then sleep "$INTERVAL"; fi
done

awk -v n="$SAMPLES" '
  function mib(v) {
    if (v ~ /GiB$/) return v * 1024
    if (v ~ /MiB$/) return v + 0
    if (v ~ /KiB$/) return v / 1024
    if (v ~ /B$/)   return v / 1048576
    return v
  }
  { sub(/%/, "", $2); cpu[$1] += $2; mem[$1] += mib($3); }
  END {
    printf "| Container | CPU (avg %%) | Memory (avg MiB) |\n|---|---:|---:|\n"
    for (c in cpu) {
      printf "| %s | %.2f | %.0f |\n", c, cpu[c] / n, mem[c] / n
      tc += cpu[c] / n; tm += mem[c] / n
    }
    printf "| **Total** | **%.2f** | **%.0f** |\n", tc, tm
  }' "$tmp"
echo
echo "Host: $(nproc) CPUs, $(free -m | awk '/^Mem:/ {print $2}') MiB RAM; $SAMPLES samples x ${INTERVAL}s, $(date -u +%Y-%m-%dT%H:%MZ)"
