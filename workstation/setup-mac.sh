#!/usr/bin/env bash
# Set up a Twin Engine MacBook. Safe to run again: installed tools are skipped.
# Usage: ./workstation/setup-mac.sh
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/.." && pwd)"
zshrc="$HOME/.zshrc"

step() { printf '\n==> %s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }

[ "$(uname -s)" = "Darwin" ] || { echo "this script is for macOS" >&2; exit 1; }

step "1/7 Homebrew"
if ! command -v brew >/dev/null 2>&1; then
  # Official installer; it asks for your Mac password once.
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  if [ -x /opt/homebrew/bin/brew ]; then eval "$(/opt/homebrew/bin/brew shellenv)"; fi
  if [ -x /usr/local/bin/brew ]; then eval "$(/usr/local/bin/brew shellenv)"; fi
fi
brew --version | head -n1

step "2/7 Apps and base tools from workstation/Brewfile (installed ones are skipped)"
brew bundle install --file="$here/Brewfile" --no-upgrade

step "3/7 git at the team version"
want_git="$(awk -F'"' '/^git_version/ { print $2 }' "$here/mise.toml")"
have_git="$(brew list --versions git | awk '{ print $2 }' | sed 's/_.*//')"
if [ "$have_git" != "$want_git" ]; then
  brew upgrade git || true
  have_git="$(brew list --versions git | awk '{ print $2 }' | sed 's/_.*//')"
fi
echo "git $have_git (team version: $want_git)"
[ "$have_git" = "$want_git" ] || warn "Homebrew has git $have_git, the team version is $want_git: see docs/macbook-setup.md"

step "4/7 Shell settings in ~/.zshrc (added once)"
touch "$zshrc"
add_line() {
  grep -qxF "$1" "$zshrc" || { echo "$1" >> "$zshrc"; echo "added: $1"; }
}
add_line '# Twin Engine workstation (workstation/setup-mac.sh)'
# shellcheck disable=SC2016  # these lines must reach ~/.zshrc unexpanded
{
  add_line 'eval "$(brew shellenv)"'
  add_line "export MISE_GLOBAL_CONFIG_FILE=\"$here/mise.toml\""
  add_line 'eval "$(mise activate zsh)"'
}
eval "$(brew shellenv)"
export MISE_GLOBAL_CONFIG_FILE="$here/mise.toml"

step "5/7 Tools at the exact versions from workstation/mise.toml"
mise trust "$here/mise.toml" >/dev/null 2>&1 || true
mise install
mise ls

step "6/7 pre-commit hooks in this repository"
(cd "$repo" && mise exec -- pre-commit install)

step "7/7 Checks"
if docker info >/dev/null 2>&1; then
  hello="$(docker run --rm hello-world 2>&1 || true)"
  if grep -q 'Hello from Docker' <<<"$hello"; then
    echo "Hello from Docker! (test container works)"
  else
    warn "test container did not print the expected text"
  fi
else
  warn "Docker is not running: open Docker Desktop, sign in, then run: docker run --rm hello-world"
fi
mise exec -- "$here/versions.sh" check || warn "some versions differ (see the table above)"

printf '\nDone. Open a NEW terminal window so the ~/.zshrc changes apply.\n'
