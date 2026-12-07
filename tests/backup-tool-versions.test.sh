#!/usr/bin/env bash
# Test: the PC (backup/mise.toml) and the MacBooks (workstation/mise.toml) use the same
# versions of the backup tools, so a backup made on one can be read on the other.
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
tools() { awk -F'"' '/^\[tools\]/{ t = 1; next } /^\[/{ t = 0 } t && /=/ { gsub(/ /, "", $1); print $1 $2 }' "$1"; }

failed=0
while IFS='=' read -r tool version; do
  laptop="$(tools "$repo/workstation/mise.toml" | awk -F= -v t="$tool" '$1 == t { print $2 }')"
  if [ "$laptop" = "$version" ]; then
    echo "ok: $tool $version"
  else
    echo "FAIL: $tool is $version on the PC but ${laptop:-missing} on the MacBooks" >&2
    failed=1
  fi
done <<EOF
$(tools "$repo/backup/mise.toml")
EOF
exit "$failed"
