# Refino Engineering Workflow

## GitHub Issues and project board

The [repository issues](https://github.com/PraveenKumaranK20/refino/issues) are the canonical engineering backlog. Configure a GitHub Projects board named **Refino Engineering** for this repository. Suggested status columns:

- **Backlog**: captured, scoped and not started.
- **In Progress**: an owner is actively working on the task.
- **In Review**: a pull request is open and verification/review is underway.
- **Done**: acceptance criteria are met and the issue is closed.

Add existing issues to the project; do not create duplicate work items. Configure a Priority field (P0, P1, P2) if available. Use the issue title priorities in the meantime. The board's existence, visibility and automation are verified separately in the GitHub UI; this document is not evidence that repository settings have been changed.

## CI

The workflow runs on Ubuntu, macOS and Windows. It must validate formatting, static analysis, automated tests, platform-specific consumer verification and a Linux package publication dry run. Actual publishing remains a manually approved release action. A successful job is not evidence that a skipped step ran.

## Repository governance

After the cross-platform checks are green, the owner should protect the main branch with required PRs and required CI checks, disable force pushes and deletion, and confirm an appropriate solo-maintainer review policy. Use the exact observed check names. Do not require reviews that block the only maintainer without a recovery plan.

## Next work

The latest Flutter Web UI must be synchronized from its authoritative project before adding Flutter-specific build and test steps. Preserve the existing deterministic Dart CLI and report contracts. Refino self-audit reporting and release automation are tracked in the backlog; do not enable external publishing or share audit artifacts without explicit authorization.
