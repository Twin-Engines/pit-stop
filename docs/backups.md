# Backups and restore (TWIN-17)

## What is backed up, where, and how often

| What | How | Where | How often | Runs on |
|---|---|---|---|---|
| Ubuntu in WSL2 (tools, settings, repo, Docker, cluster) | `wsl --export` as `.vhdx`, newest 4 kept | HDD of the PC | Sundays 03:00 | Windows Task Scheduler |
| Everything in `~/backups/offsite` (database dumps, later) | packed, encrypted with age, uploaded with rclone | Google Drive (backup account), 8 weeks kept | Sundays 05:00 | systemd timer in WSL2 |
| Database dumps | dump into MinIO / `~/backups/offsite` | PC, then Google Drive | daily | Kubernetes CronJob (**later**, with the database) |
| Personal Windows files | File History or OneDrive | external disk / OneDrive | Windows decides | Windows (Diana's PC) |
| The cluster | not backed up: rebuilt from Git by ArgoCD | — | — | **later**, with TWIN-18 |

If the PC is off at the scheduled time, both jobs run as soon as it is on again.

### Secrets

No secret is stored in plain text in the repository:

- **age** keys: each person and the PC has a private key that never leaves the machine
  (`~/.config/sops/age/keys.txt`). The public keys are in `backup/age-recipients.txt`.
  A spare key is kept in a password manager, in case all machines are lost.
- **SOPS** encrypts the values of secret files (`backup/rclone.enc.ini`, the Google Drive login) for
  all those public keys. The file is committed; only the values are encrypted.
- Backups are encrypted with the same public keys before they leave the PC, so Google cannot read them.
- **gitleaks** (pre-commit and CI) blocks a secret that was committed by mistake.

### Files

| File | Where it runs | What it does |
|---|---|---|
| `backup/windows/Install-Tasks.ps1` | PC, Windows (once) | Copies the scripts to `C:\TwinEngine\backup`, registers the keep-alive and weekly export tasks |
| `backup/windows/Export-Wsl.ps1` | PC, Windows (weekly task) | Exports WSL2 to the HDD, keeps the newest 4 |
| `backup/windows/Test-WslRestore.ps1` | PC, Windows (monthly, by hand) | Imports the newest export under a test name, times it, checks it, removes it |
| `backup/install-wsl.sh` | PC, WSL2 (once) | Installs age/sops/rclone, creates the PC key, installs the weekly off-site timer |
| `backup/offsite-backup.sh` | PC, WSL2 (weekly timer) | Encrypts and uploads; also `list`, `restore`, `status` |
| `backup/secrets.sh` | laptops and PC | Keys (`new-key`, `spare-key`), `sync`, `import-rclone`, `edit` |
| `backup/age-recipients.txt` | — | Public keys that can decrypt |
| `backup/rclone.enc.ini` | — | Google Drive login, encrypted (created in Part 2) |

---

## Part 1: Each laptop (both MacBooks)

```bash
cd ~/Developer/TwinEngine/pit-stop && git pull && mise install
./workstation/versions.sh            # age, sops, rclone must say "ok"
./backup/secrets.sh new-key          # prints your public key: age1...
```

Add your public key, with your name, to `backup/age-recipients.txt`, for example:

```
age1lvyvwawkr0mcnnnncaghunadrqkmuf9e6507x9y920xxpp866cnql7dp2z   # Alexandra's MacBook
```

**Only one of you, once:** create the spare key and keep it in a password manager (both lines):

```bash
./backup/secrets.sh spare-key
```

Add its public key to `age-recipients.txt` as well (`# spare key, in the password manager`).

Then, on a branch: `./backup/secrets.sh sync`, commit, open a pull request.

## Part 2: Connect Google Drive (one of you, on a laptop, once)

1. Create a **new Google account only for backups** (not a personal one). Save its password in the password manager.
2. On the laptop:

   ```bash
   rclone config
   ```

   Answer: `n` (new remote) → name **`offsite`** → storage **`drive`** → client_id and client_secret: press Enter
   (see the note below) → scope **`drive.file`** (rclone only sees the files it created) → leave the rest at the defaults →
   `y` to log in with the browser: sign in with the **backup** account → shared drive: `n` → `y` to keep the remote.
3. Encrypt it into the repository and remove the plain copy:

   ```bash
   ./backup/secrets.sh import-rclone
   rclone config delete offsite
   git add backup/rclone.enc.ini && git commit -m "chore(backup): add encrypted Google Drive remote" -m "Refs TWIN-17"
   ```

Note: rclone's built-in Google app works but is shared by all rclone users and sometimes slowed down.
If uploads get slow or fail with "rate limit", create your own app (Google Cloud Console → APIs → enable
Google Drive API → OAuth client "Desktop app"), set the **publishing status to "In production"**
(in "Testing" the login expires every 7 days), and run `rclone config` again with that client_id/secret.

To use another provider later (Backblaze B2, Hetzner, ...): create a remote called `offsite` of that type
with `rclone config`, run `import-rclone` again. The scripts do not change.

## Part 3: PC, inside WSL2 Ubuntu

Needs the PC set up as in `docs/k3d-cluster.md` (WSL2 with systemd, Docker, the repository in `~/pit-stop`).

```bash
cd ~/pit-stop && git pull
./backup/install-wsl.sh             # asks for your Ubuntu password once (for loginctl)
```

It prints the **PC's public key**. Add it to `backup/age-recipients.txt` from a laptop (`# PC`), run
`./backup/secrets.sh sync`, commit and merge. Then on the PC:

```bash
cd ~/pit-stop && git pull
echo "test $(date)" > ~/backups/offsite/test.txt
./backup/offsite-backup.sh run      # ends with "OK twin-backup-....tar.gz.age"
./backup/offsite-backup.sh list     # the copy is in Google Drive
./backup/offsite-backup.sh status   # last upload and next scheduled run
```

## Part 4: PC, in Windows PowerShell (with Diana)

Use the HDD's drive letter for `-Destination` (here `D:`). Replace `<user>` with the Ubuntu user name.

```powershell
powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\pit-stop\backup\windows\Install-Tasks.ps1 -Destination D:\Backups\wsl
```

It registers two tasks (visible in Task Scheduler as "Twin WSL ..."). Run the first export and the first
restore test now, to check both:

```powershell
powershell -ExecutionPolicy Bypass -File C:\TwinEngine\backup\Export-Wsl.ps1 -Destination D:\Backups\wsl
powershell -ExecutionPolicy Bypass -File C:\TwinEngine\backup\Test-WslRestore.ps1 -Destination D:\Backups\wsl
```

The export stops Ubuntu (and the cluster) for a few minutes. The restore test ends with
`restore test OK: <seconds> s` and adds a line to `D:\Backups\wsl\restore-tests.csv`.

Also on Windows, for personal files: turn on **File History** (Control Panel → File History) with an
external disk, or **OneDrive folder backup** (OneDrive → Settings → Sync and back up → Manage back up).

## Part 5: Monthly restore test in Jira (once)

Jira → project TWIN → Project settings → Automation → Create rule:

1. Trigger: **Scheduled**, every month (e.g. the first Monday, 10:00).
2. Action: **Create work item**: type Activitate, summary "Monthly restore test", description:
   "Run Test-WslRestore.ps1 and `offsite-backup.sh restore` of the newest copy; attach the results."
3. Turn the rule on.

Each month: run `Test-WslRestore.ps1` on the PC, and restore the newest off-site copy on a laptop:

```bash
./backup/offsite-backup.sh list
./backup/offsite-backup.sh restore twin-backup-<date>.tar.gz.age /tmp/restore-test && ls -R /tmp/restore-test
```

Attach the output to the Jira item.

---

## Checks (acceptance criteria)

| # | Check | Passes when |
|---|---|---|
| 1 | Task Scheduler → "Twin WSL weekly export" | Next run is a Sunday 03:00; `D:\Backups\wsl` has at most 4 `.vhdx` files |
| 2 | `./backup/offsite-backup.sh status` on the PC | A recent upload; the timer shows the next Sunday |
| 3 | `Test-WslRestore.ps1` | `restore test OK`, time recorded in `restore-tests.csv` |
| 4 | Cluster rebuilt from Git through ArgoCD | **later**, with TWIN-18 |
| 5 | Open `backup/rclone.enc.ini` on GitHub; CI gitleaks job | Every value is `ENC[...]`; CI green |
| 6 | Jira automation rule | Turned on, monthly |

## Troubleshooting

| Problem | Fix |
|---|---|
| `no public keys in backup/age-recipients.txt` | Part 1 (add keys, `sync`) |
| `missing backup/rclone.enc.ini` | Part 2 |
| `Failed to get data key` / `no identity matched` | This machine's key is not in `age-recipients.txt` yet, or `sync` was not run after adding it |
| `source folder ... is empty` | Nothing to back up yet: put a file in `~/backups/offsite` |
| Google: `invalid_grant` / token expired | The Google app is in "Testing" mode (see the note in Part 2); run Part 2 again |
| The timer did not run | `systemctl --user status twin-offsite-backup.timer`; `loginctl show-user $USER -p Linger` must be `yes` |
| Logs of the last upload | `journalctl --user -u twin-offsite-backup -n 50` |
| Export task failed | `D:\Backups\wsl\export.log` |
| WSL2 stops when Ubuntu is closed | The "Twin WSL keep-alive" task: Task Scheduler → Run |
