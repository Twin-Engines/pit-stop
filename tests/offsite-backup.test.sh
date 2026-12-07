#!/usr/bin/env bash
# Test: an off-site copy is encrypted, uploaded, listed and restored byte for byte,
# using a temporary age key, a SOPS-encrypted rclone config and a local folder as the "cloud".
# Needs age, sops, rclone. Usage: ./tests/offsite-backup.test.sh
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
t="$(mktemp -d)"
trap 'rm -rf "$t"' EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }

# A key pair and its public key as the only recipient.
export SOPS_AGE_KEY_FILE="$t/key.txt"
age-keygen -pq=false -o "$SOPS_AGE_KEY_FILE" 2>/dev/null
pub="$(age-keygen -y "$SOPS_AGE_KEY_FILE")"
echo "$pub" > "$t/recipients.txt"

# An rclone config whose "offsite" remote is a local folder, encrypted with SOPS like the real one.
printf '[offsite]\ntype = local\n' > "$t/rclone.ini"
sops --encrypt --age "$pub" --input-type ini --output-type ini "$t/rclone.ini" > "$t/rclone.enc.ini"
grep -q 'ENC\[' "$t/rclone.enc.ini" || fail "rclone config was not encrypted"

# Something to back up.
mkdir -p "$t/source/db" "$t/cloud"
echo "pretend database dump" > "$t/source/db/ledger.sql"
head -c 100000 /dev/urandom > "$t/source/db/blob.bin"

export TWIN_BACKUP_SOURCE="$t/source"
export TWIN_OFFSITE_REMOTE="offsite:$t/cloud"
export TWIN_AGE_RECIPIENTS="$t/recipients.txt"
export TWIN_RCLONE_ENC="$t/rclone.enc.ini"
export XDG_STATE_HOME="$t/state"

"$repo/backup/offsite-backup.sh" run 2>"$t/run.log" || { cat "$t/run.log"; fail "run failed"; }
name="$(find "$t/cloud" -name 'twin-backup-*.tar.gz.age' -exec basename {} \;)"
[ -n "$name" ] || fail "no copy in the cloud folder"
echo "ok: encrypted copy uploaded ($name)"

if grep -q "pretend database dump" "$t/cloud/$name"; then fail "the copy is not encrypted"; fi
echo "ok: the uploaded copy is encrypted"

grep -q "$name" <<<"$("$repo/backup/offsite-backup.sh" list)" || fail "list does not show the copy"
echo "ok: list shows the copy"

"$repo/backup/offsite-backup.sh" restore "$name" "$t/restored" 2>/dev/null
diff -r "$t/source" "$t/restored" || fail "restored files differ from the originals"
echo "ok: restore gives back the same files"

grep -q "$name" <<<"$("$repo/backup/offsite-backup.sh" status)" || fail "status does not show the last upload"
echo "ok: status shows the last upload"
