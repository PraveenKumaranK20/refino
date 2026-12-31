# Refino Engineering Workflow

## GitHub Issues and project board

The [repository issues](https://github.com/PraveenKumaranK20/refino/issues) are the canonical engineering backlog. Use the private [Refino Engineering GitHub Projects board](https://github.com/users/PraveenKumaranK20/projects/2) linked to this repository. Its status columns are:

- **Backlog**: captured, scoped and not started.
- **Ready**: scoped and ready to be picked up.
- **In Progress**: an owner is actively working on the task.
- **In Review**: a pull request is open and verification/review is underway.
- **Done**: acceptance criteria are met and the issue is closed.

The repository's existing issues have been imported and prioritized (P0, P1, P2). Use the board's GitHub Projects automation to keep status and issue closure synchronized; do not create duplicate work items.

## CI

The workflow runs on Ubuntu, macOS and Windows. It must validate formatting, static analysis, automated tests, platform-specific consumer verification and a Linux package publication dry run. Actual publishing remains a manually approved release action. A successful job is not evidence that a skipped step ran.

## Repository governance

The active [Refino Main Protection ruleset](https://github.com/PraveenKumaranK20/refino/settings/rules/30882243) targets the default branch (`main`).

- All changes to `main` must go through pull requests; direct pushes are blocked, force pushes and branch deletion are prohibited.
- The required GitHub Actions checks are `Verify (ubuntu-latest)`, `Verify (macos-latest)`, and `Verify (windows-latest)`.
- The branch must be up to date before merging, and review conversations must be resolved.
- Required approving reviews are set to zero for the solo-maintainer workflow. No bypass actor is configured. The repository owner retains ruleset administration access.
- When additional maintainers join, revisit independent reviewer requirements. If workflow job names change, update the exact required check contexts in the ruleset.

For each change, create a feature or fix branch, open a pull request targeting `main`, wait for every required check to pass, resolve review threads, and merge. Do not bypass the ruleset to merge failing code.

## Next work

The latest Flutter Web UI must be synchronized from its authoritative project before adding Flutter-specific build and test steps. Preserve the existing deterministic Dart CLI and report contracts. Refino self-audit reporting and release automation are tracked in the backlog; do not enable external publishing or share audit artifacts without explicit authorization.
