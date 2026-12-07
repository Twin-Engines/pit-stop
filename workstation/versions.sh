#!/usr/bin/env bash
# Check that this Mac has exactly the tool versions in workstation/mise.toml.
# Usage: ./workstation/versions.sh        (prints a table; exit 1 if anything differs)
# Works with the bash 3.2 that ships with macOS.
set -euo pipefail

config="$(cd "$(dirname "$0")" && pwd)/mise.toml"

# "tool version" pairs: every tool in [tools], plus git from [vars].
expected() {
  awk '
    /^\[/          { section = $0; next }
    /^[[:space:]]*#/ || NF == 0 { next }
    section == "[tools]" { gsub(/[" ]/, ""); split($0, kv, "="); print kv[1], kv[2] }
    section == "[vars]" && $1 == "git_version" { gsub(/"/, "", $3); print "git", $3 }
  ' "$config" | sed -E 's/ temurin-/ /'
}

raw_version() {
  case "$1" in
    git)        git --version ;;
    kubectl)    kubectl version --client ;;
    helm)       helm version --short ;;
    terraform)  terraform version ;;
    uv)         uv --version ;;
    java)       java -version 2>&1 ;;
    k9s)        k9s version -s ;;
    k6)         k6 version ;;
    trivy)      trivy --version ;;
    cosign)     cosign version --json ;;
    gitleaks)   gitleaks version ;;
    pre-commit) pre-commit --version ;;
    shellcheck) shellcheck --version | grep '^version:' ;;
    sops)       sops --version --disable-version-check ;;
    rclone)     rclone version ;;
    *)          "$1" --version ;;
  esac
}

# First version number (2 to 4 parts) in the tool's output, or "missing".
version_of() {
  local v
  if ! command -v "$1" >/dev/null 2>&1; then echo "missing"; return; fi
  v="$(raw_version "$1" 2>/dev/null | grep -Eo '[0-9]+(\.[0-9]+){1,3}' | head -n1 || true)"
  echo "${v:-unknown}"
}

[ -f "$config" ] || { echo "missing $config" >&2; exit 1; }

failed=0
printf '%-11s %-11s %-11s %s\n' TOOL EXPECTED THIS-MAC RESULT
while read -r tool want; do
  have="$(version_of "$tool")"
  if [ "$have" = "$want" ]; then result="ok"; else result="DIFFERENT"; failed=1; fi
  printf '%-11s %-11s %-11s %s\n' "$tool" "$want" "$have" "$result"
done <<EOF
$(expected)
EOF

if command -v docker >/dev/null 2>&1; then
  printf '%-11s %-11s %-11s %s\n' docker "-" "$(version_of docker)" "info only (Docker Desktop updates itself)"
fi

if [ "$failed" -eq 1 ]; then
  echo >&2
  echo "Some versions differ. Open a new terminal, run 'mise install', then this check again." >&2
  echo "Still different? See docs/macbook-setup.md, section 'When a check fails'." >&2
  exit 1
fi
echo
echo "All versions match workstation/mise.toml."
