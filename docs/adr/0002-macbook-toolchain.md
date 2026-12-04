# ADR 0002: MacBook toolchain

- Status: accepted
- Date: 2026-12-04
- Work item: TWIN-15

## Context

Both MacBooks must have the same tools at exactly the same versions, and a new laptop must be ready
with one command. The work item leaves two choices open: OrbStack or Docker, and a JDK or Go.

Homebrew alone cannot do this: it always installs the newest version, so two laptops set up on
different days end up with different versions.

## Decision

- **mise** installs the command-line tools at the exact versions written in `workstation/mise.toml`
  (kubectl, k9s, Helm, Terraform, uv, Java, k6, Trivy, cosign, gitleaks, pre-commit, shellcheck).
  The versions were the newest releases on 2026-12-04.
- **Homebrew** (`workstation/Brewfile`) installs mise itself, git, and the apps that update themselves
  (Docker Desktop, Tailscale). mise cannot install git, so its version is written in `mise.toml`
  under `[vars]` and checked by `workstation/versions.sh`.
- **Docker Desktop** as the container runtime: both of us already use it, and k3d works with it.
- **Java 21 (Eclipse Temurin)** for the services.
- **Upgrades go through a pull request** that changes `mise.toml`; after the merge, both run `mise install`.
- **pre-commit with gitleaks** blocks secrets before they are committed; CI scans the history again.
- **CI installs the same `mise.toml`**, so a version that does not exist fails the pull request.

## Consequences

- Setup is one command; installed tools are skipped and nothing is upgraded by surprise.
- Both MacBooks get identical versions whenever they run setup; `versions.sh` proves it.
- The tools are active in every terminal through `mise activate` in `~/.zshrc`.
- git can drift when Homebrew publishes a new git; `versions.sh` shows it and the fix is documented.
- Switching to OrbStack later only changes one line of the Brewfile; the `docker` commands stay the same.
