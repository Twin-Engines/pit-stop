#!/usr/bin/env bash
# Test: the pre-commit hook blocks a commit with a fake secret and allows a clean one.
# Needs git, pre-commit and gitleaks. Usage: ./tests/gitleaks-hook.test.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

cd "$work"
git init -q
git config user.name "hook test"
git config user.email "hook-test@example.invalid"
cp "$repo/.pre-commit-config.yaml" .
git add .pre-commit-config.yaml
git commit -q --no-verify -m "chore: add hooks"
pre-commit install >/dev/null

fail() { echo "FAIL: $*" >&2; exit 1; }

# 1. A fake GitHub token, generated now so no secret-looking text lives in the repo.
token="ghp_$(openssl rand -hex 18)"
printf 'GITHUB_TOKEN=%s\n' "$token" > config.env
git add config.env
if git commit -q -m "feat: add config" >hook.log 2>&1; then
  cat hook.log; fail "commit with a fake secret was NOT blocked"
fi
grep -q "gitleaks" hook.log || { cat hook.log; fail "commit failed, but not because of gitleaks"; }
echo "ok: commit with a fake secret is blocked"

# 2. A clean file must still be committable.
git rm -q --cached config.env && rm config.env
echo "hello" > notes.txt
git add notes.txt
git commit -q -m "docs: add notes" >hook.log 2>&1 || { cat hook.log; fail "clean commit was blocked"; }
echo "ok: clean commit is allowed"
