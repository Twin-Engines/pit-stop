#!/usr/bin/env bash
# Off-site copy: pack the local backups, encrypt them with age, upload them to the
# "offsite" rclone remote (Google Drive; see backup/rclone.enc.ini) and delete old copies.
# Runs weekly on the PC from the systemd timer installed by backup/install-wsl.sh.
#
# Usage:
#   ./backup/offsite-backup.sh run               upload one encrypted copy of $TWIN_BACKUP_SOURCE now
#   ./backup/offsite-backup.sh list              list the copies in the off-site folder
#   ./backup/offsite-backup.sh restore NAME DIR  download copy NAME, decrypt it and unpack it into DIR
#   ./backup/offsite-backup.sh status            last successful upload and next scheduled run
#
# Settings (environment, optional):
#   TWIN_BACKUP_SOURCE       folder to copy off-site      (default: ~/backups/offsite)
#   TWIN_OFFSITE_REMOTE      rclone remote and folder     (default: offsite:twin-backups)
#   TWIN_OFFSITE_KEEP_DAYS   delete copies older than     (default: 56 days = 8 weeks)
#   TWIN_AGE_RECIPIENTS      public keys to encrypt for   (default: backup/age-recipients.txt)
#   TWIN_RCLONE_ENC          encrypted rclone config      (default: backup/rclone.enc.ini)
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
SOURCE="${TWIN_BACKUP_SOURCE:-$HOME/backups/offsite}"
REMOTE="${TWIN_OFFSITE_REMOTE:-offsite:twin-backups}"
KEEP_DAYS="${TWIN_OFFSITE_KEEP_DAYS:-56}"
RECIPIENTS="${TWIN_AGE_RECIPIENTS:-$here/age-recipients.txt}"
RCLONE_ENC="${TWIN_RCLONE_ENC:-$here/rclone.enc.ini}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/twin-backup"
export SOPS_AGE_KEY_FILE="${SOPS_AGE_KEY_FILE:-$HOME/.config/sops/age/keys.txt}"

log() { printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*" >&2; }
die() { log "error: $*"; exit 1; }
need() { command -v "$1" >/dev/null 2>&1 || die "'$1' is missing: run 'mise install'"; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

# Decrypt the rclone config into the temporary folder (never written anywhere else).
rclone_config() {
  need sops
  [ -f "$RCLONE_ENC" ] || die "missing $RCLONE_ENC (docs/backups.md, 'Connect Google Drive')"
  (umask 077 && sops --decrypt --input-type ini --output-type ini "$RCLONE_ENC" > "$work/rclone.conf")
  echo "$work/rclone.conf"
}

run() {
  need rclone; need age; need tar
  grep -Eq '^age1' "$RECIPIENTS" || die "no public keys in $RECIPIENTS"
  [ -d "$SOURCE" ] || die "source folder $SOURCE does not exist"
  [ -n "$(ls -A "$SOURCE")" ] || die "source folder $SOURCE is empty: nothing to back up"

  local name conf
  name="twin-backup-$(date -u +%Y-%m-%dT%H%MZ).tar.gz.age"
  conf="$(rclone_config)"

  log "packing and encrypting $SOURCE"
  tar -C "$SOURCE" -czf - . | age --encrypt -R "$RECIPIENTS" -o "$work/$name"
  log "uploading $name ($(du -h "$work/$name" | cut -f1)) to $REMOTE"
  rclone --config "$conf" copyto "$work/$name" "$REMOTE/$name"

  log "deleting copies older than $KEEP_DAYS days"
  rclone --config "$conf" delete --min-age "${KEEP_DAYS}d" --include 'twin-backup-*.tar.gz.age' "$REMOTE"

  mkdir -p "$STATE_DIR"
  echo "$(date -u +%Y-%m-%dT%H:%M:%SZ) $name" > "$STATE_DIR/last-success"
  log "OK $name"
}

list() {
  need rclone
  rclone --config "$(rclone_config)" lsl --include 'twin-backup-*.tar.gz.age' "$REMOTE" | sort -k2,3
}

restore() {
  need rclone; need age; need tar
  local name="${1:-}" dest="${2:-}"
  [ -n "$name" ] && [ -n "$dest" ] || die "usage: $0 restore NAME DIR (names: $0 list)"
  [ -f "$SOPS_AGE_KEY_FILE" ] || die "no private key at $SOPS_AGE_KEY_FILE"
  mkdir -p "$dest"
  rclone --config "$(rclone_config)" copyto "$REMOTE/$name" "$work/$name"
  age --decrypt -i "$SOPS_AGE_KEY_FILE" "$work/$name" | tar -C "$dest" -xzf -
  log "restored $name into $dest"
}

status() {
  if [ -f "$STATE_DIR/last-success" ]; then
    echo "last successful upload: $(cat "$STATE_DIR/last-success")"
  else
    echo "last successful upload: never"
  fi
  if command -v systemctl >/dev/null 2>&1; then
    systemctl --user list-timers twin-offsite-backup.timer --no-pager 2>/dev/null || true
  fi
}

case "${1:-}" in
  run)     run ;;
  list)    list ;;
  restore) shift; restore "$@" ;;
  status)  status ;;
  *) sed -n '2,19p' "$0" >&2; exit 2 ;;
esac
