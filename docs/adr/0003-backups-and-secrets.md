# ADR 0003: Backups and secrets

- Status: accepted
- Date: 2026-12-07
- Work item: TWIN-17

## Context

The PC runs the cluster and, later, the databases. A disk failure, a theft or a bad change must not lose
work. A copy must exist outside the house, and no secret may be stored in plain text in Git.

## Decision

- **Weekly `wsl --export` (.vhdx) to the HDD**, newest 4 kept, from Windows Task Scheduler. A
  scheduled "keep-alive" task keeps WSL2 running, so the cluster and the Linux timers do not stop when
  no Ubuntu window is open.
- **Off-site copy with rclone to Google Drive**, on a Google account used only for backups, with the
  `drive.file` scope. Chosen because it is free and needs no card. rclone hides the provider: moving to
  Backblaze B2 or Hetzner later only changes the encrypted rclone config, not the scripts.
- **age** encrypts every off-site copy before upload. Classic X25519 keys (`-pq=false`): short enough to
  send in a message; post-quantum keys are 2,000 characters long and not needed for home backups.
- **SOPS** encrypts secret files in Git for the same age keys (each laptop, the PC, and a spare key kept
  in a password manager). `.sops.yaml` is generated from `backup/age-recipients.txt`.
- **The cluster is not backed up**: it is rebuilt from Git by ArgoCD (TWIN-18). Only data is backed up.
- The PC uses the same versions of age, sops and rclone as the MacBooks (`backup/mise.toml`, checked in CI).

## Consequences

- The backup account's Google login is a secret in Git, encrypted; whoever has a key can rotate it.
- Losing every private key, including the spare, makes the off-site copies unreadable.
- Drive has no protection against deletion: if the PC is compromised, its Drive token can delete the
  copies. Backblaze B2 with Object Lock would prevent that; revisit when real data exists.
- Database dumps (daily) and the ArgoCD rebuild are added when the database and TWIN-18 exist.
