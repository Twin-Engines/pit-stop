#!/usr/bin/env bash
# One-time host setup: automatic security updates. Usage: sudo ./setup-host.sh
set -euo pipefail

[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y unattended-upgrades

cat > /etc/apt/apt.conf.d/20auto-upgrades <<'CONF'
APT::Periodic::Update-Package-Lists "1";
APT::Periodic::Unattended-Upgrade "1";
APT::Periodic::AutocleanInterval "7";
CONF

if [[ "$(ps -p 1 -o comm=)" != "systemd" ]]; then
  echo "warning: systemd is not running, so automatic updates will not run" >&2
fi

unattended-upgrade --dry-run --debug 2>&1 | grep -E 'Allowed origins|Starting|No packages' || true
