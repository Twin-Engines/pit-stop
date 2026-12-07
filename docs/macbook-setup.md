# MacBook setup

Every Twin Engine MacBook gets the same tools at **exactly the same versions**, with one command.

| File | What it is |
|---|---|
| `workstation/mise.toml` | The exact version of every command-line tool. **The single source of truth.** |
| `workstation/Brewfile` | mise, git, Docker Desktop and Tailscale (installed with Homebrew) |
| `workstation/setup-mac.sh` | Installs everything, sets up the terminal and the git hooks, runs the checks |
| `workstation/versions.sh` | Checks that this Mac has exactly the versions in `mise.toml` |
| `.pre-commit-config.yaml` | Before every commit: blocks secrets (gitleaks), checks shell scripts (shellcheck) |
| `tests/gitleaks-hook.test.sh` | Proves that a commit with a fake secret is blocked |

Tools and versions (from `workstation/mise.toml`):

| Tool | Version | | Tool | Version |
|---|---|---|---|---|
| kubectl | 1.37.3 | | k6 | 2.4.0 |
| k9s | 0.51.0 | | Trivy | 0.77.0 |
| Helm | 4.3.2 | | cosign | 3.1.6 |
| Terraform | 1.17.3 | | gitleaks | 8.30.1 |
| uv | 0.13.13 | | pre-commit | 4.7.0 |
| Java (Temurin) | 21.0.13.1 | | shellcheck | 0.12.0 |
| git (Homebrew) | 2.56.1 | | Docker Desktop | updates itself |
| age | 1.4.0 | | sops | 3.13.3 |
| rclone | 1.76.0 | | | |

age, sops and rclone are for the backups and secrets (see `docs/backups.md`).

---

## 1. Before you start

- Open **Docker Desktop** (if you already have it) so the Docker check at the end can run.
- Have your **Mac password** ready: Homebrew asks for it.
- About 1.5 GB of free space and 10–15 minutes.

## 2. Get the code

If you already have the repository, just update it:

```bash
cd ~/Developer/TwinEngine/pit-stop && git pull
```

Otherwise clone it:

```bash
git clone https://github.com/Twin-Engines/pit-stop.git ~/Developer/TwinEngine/pit-stop
```

## 3. Run the setup

```bash
cd ~/Developer/TwinEngine/pit-stop && ./workstation/setup-mac.sh
```

It runs seven steps and prints each one:

| Step | What happens |
|---|---|
| 1/7 Homebrew | Installs Homebrew if it is missing (asks for your Mac password) |
| 2/7 Brewfile | Installs mise, git, Docker Desktop and Tailscale. **Already installed ones are skipped**; Docker Desktop installed by hand is kept |
| 3/7 git | Upgrades git if it is older than the team version |
| 4/7 ~/.zshrc | Adds a few lines (Homebrew, mise), only once |
| 5/7 mise | Downloads every tool at the exact version from `mise.toml` |
| 6/7 pre-commit | Turns on the secret check for commits in this repository |
| 7/7 Checks | Runs a test container and the version check |

You can run it again at any time: it only adds what is missing, and never upgrades anything by surprise.

## 4. Open a new terminal

Close the terminal window and open a new one. The `~/.zshrc` changes (and so the exact tool versions)
apply only to new terminals.

## 5. Sign in to the apps

1. **Docker Desktop**: open it and wait until it says it is running (signing in is optional).
2. **Tailscale**: open it from Applications and log in to the team tailnet.

## 6. Check that everything works

In the new terminal:

```bash
cd ~/Developer/TwinEngine/pit-stop
./workstation/versions.sh          # every line must say "ok"; ends with "All versions match"
docker run --rm hello-world        # prints "Hello from Docker!"
./tests/gitleaks-hook.test.sh      # prints "commit with a fake secret is blocked" and "clean commit is allowed"
```

Take a screenshot of each one for the Jira work item.

---

## When a check fails

| What you see | What to do |
|---|---|
| A new terminal starts with an error such as `~/.zshrc:...: not valid in this context` | A line in `~/.zshrc` is broken and zsh stops there, before the mise lines. Open it (`open -e ~/.zshrc`), fix or delete the line named in the error, then open a new terminal |
| A tool says `DIFFERENT` or `missing` | Open a **new** terminal, then `cd ~/Developer/TwinEngine/pit-stop && mise install`, then run `./workstation/versions.sh` again |
| `java` shows another version (e.g. 25 or 27) | The terminal was opened before setup: open a new one. Check with `which java`: it must be under `~/.local/share/mise` |
| `kubectl` shows another version | Same: open a new terminal. `which kubectl` must be under `~/.local/share/mise`, not `~/.docker/bin` |
| `git` is older than the team version | `brew upgrade git` |
| `git` is newer than the team version | Homebrew published a new git: one of you changes `git_version` in `mise.toml` in a pull request, and after the merge the other runs `brew upgrade git` |
| `mise: command not found` | Open a new terminal; if it persists, run the setup again |
| `Docker is not running` | Open Docker Desktop, wait until it is running, then `docker run --rm hello-world` |
| The gitleaks test fails | Run `./workstation/versions.sh`: `gitleaks` and `pre-commit` must say `ok` |

## Upgrading a tool (both MacBooks together)

1. On a new branch, change the version in `workstation/mise.toml` (newest releases: `mise latest <tool>`).
2. Run `mise install` and `./workstation/versions.sh`, then open a pull request. CI installs the same versions.
3. After the merge, the other person runs:

```bash
cd ~/Developer/TwinEngine/pit-stop && git pull && mise install && ./workstation/versions.sh
```

Do the same after every `git pull` that changes `mise.toml`.

## Secrets: what gitleaks does

Before every `git commit` in this repository, gitleaks scans the changes. If it finds something that looks
like a password, token or key, the commit stops and gitleaks shows the file and line (with the value
hidden). Remove the secret and commit again. CI scans the whole history again on every pull request.

If gitleaks blocks something that is not a secret, add the comment `# gitleaks:allow` at the end of that
line and say why in the pull request.

## Java in IntelliJ

The JDK installed by mise is in `~/.local/share/mise/installs/java/`. In IntelliJ:
File → Project Structure → SDKs → + → Add JDK → choose that folder.

---

## Acceptance test on a clean account

The work item asks for a run on a new, empty macOS user:

1. System Settings → Users & Groups → Add User. Choose **Administrator** (Homebrew needs it).
2. Log out, log in as the new user.
3. Do steps 2–6 above. The only manual steps should be the Mac password and the app sign-ins.
4. Take screenshots of step 6, log out, and delete the test user.

Then run step 6 on **both** MacBooks: the `versions.sh` tables must be identical.
