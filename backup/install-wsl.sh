#!/usr/bin/env bash
# One-time setup of the backups inside WSL2 on the PC. Safe to run again.
#   - installs mise and the backup tools (age, sops, rclone) at the team versions
#   - creates the PC's age key and prints its public key
#   - installs the weekly systemd timer for the off-site copy
# Usage: ./backup/install-wsl.sh
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
unit_dir="$HOME/.config/systemd/user"
source_dir="$HOME/backups/offsite"

step() { printf '\n==> %s\n' "$*"; }

[ "$(uname -s)" = "Linux" ] || { echo "run this inside WSL2 on the PC" >&2; exit 1; }
[ "$(ps -p 1 -o comm=)" = "systemd" ] || { echo "systemd is off: see docs/k3d-cluster.md, 'Turn on systemd'" >&2; exit 1; }

step "1/5 mise and the backup tools"
if ! command -v mise >/dev/null 2>&1 && [ ! -x "$HOME/.local/bin/mise" ]; then
  curl -fsSL https://mise.run | sh
fi
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"
export MISE_GLOBAL_CONFIG_FILE="$here/mise.toml"
mise trust "$here/mise.toml" >/dev/null 2>&1 || true
mise install
mise reshim
# shellcheck disable=SC2016  # $HOME/$PATH must reach ~/.bashrc unexpanded
grep -qxF "export MISE_GLOBAL_CONFIG_FILE=\"$here/mise.toml\"" "$HOME/.bashrc" ||
  printf '\n# Twin Engine backups (backup/install-wsl.sh)\nexport MISE_GLOBAL_CONFIG_FILE="%s"\nexport PATH="$HOME/.local/share/mise/shims:$PATH"\n' "$here/mise.toml" >> "$HOME/.bashrc"

step "2/5 The PC's age key"
"$here/secrets.sh" new-key

step "3/5 Folder for the backups that go off-site"
mkdir -p "$source_dir"
echo "$source_dir"

step "4/5 Weekly off-site timer (Sundays 05:00, after the WSL export)"
mkdir -p "$unit_dir"
cat > "$unit_dir/twin-offsite-backup.service" <<EOF
[Unit]
Description=Twin Engine: encrypted off-site backup copy
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
Environment=MISE_GLOBAL_CONFIG_FILE=$here/mise.toml
Environment=PATH=$HOME/.local/share/mise/shims:$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin
Environment=TWIN_BACKUP_SOURCE=$source_dir
ExecStart=$here/offsite-backup.sh run
EOF
cat > "$unit_dir/twin-offsite-backup.timer" <<'EOF'
[Unit]
Description=Twin Engine: weekly off-site backup copy

[Timer]
OnCalendar=Sun *-*-* 05:00:00
RandomizedDelaySec=10min
# If the PC was off at that time, run as soon as it is on again.
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl --user daemon-reload
systemctl --user enable --now twin-offsite-backup.timer

step "5/5 Run the timer even when nobody is logged in to Ubuntu"
sudo loginctl enable-linger "$USER"

systemctl --user list-timers twin-offsite-backup.timer --no-pager
cat <<'EOF'

Next (docs/backups.md, "Part 3: PC"):
  1. Send the PC's public key above to a laptop: it goes in backup/age-recipients.txt (then sync + push).
  2. git pull here, put a test file in ~/backups/offsite and run: ./backup/offsite-backup.sh run
EOF
