# ADR 0001: Repository structure and conventions

- Status: accepted
- Date: 2026-12-21
- Work item: TWIN-16

## Context

We are two people building five projects over several months. We want every
repository to look and work the same way, so either of us can review any change,
and so reviewers outside the team can follow our history.

## Decision

- All code lives in the GitHub organization `Twin-Engines`. Repositories are public,
  so branch rules work on the Free plan and the work is visible to reviewers.
- `pit-stop` holds the shared platform: workstation setup, clusters, backups, CI.
  `gitops` will hold the Kubernetes manifests that ArgoCD deploys.
  Each project gets its own repository, created from a template repository.
- `main` is protected. Every change goes through a pull request that the other
  person approves, with green checks. We merge with Squash and merge only.
- Branch names start with the Jira key, for example `TWIN-16-repo-conventions`.
- Pull request titles follow Conventional Commits, for example
  `feat(cluster): add k3d script`. A CI check enforces this.
- `CODEOWNERS` lists both of us, and every pull request uses the shared template.
- Decisions that are hard to undo are written as ADRs in `docs/adr/`, numbered in order,
  using `docs/adr/template.md`.
- Code is released under the MIT license. Secrets never go into Git.

## Consequences

- Every change is reviewed, so both of us learn every part of the system.
- Squash merges keep one commit per pull request on `main`, with a readable title.
- Merging takes a little longer, because one person cannot merge alone.
- New projects start with the same structure, checks and templates.
