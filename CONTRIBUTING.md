# Contributing to Refino

Refino is a local-first deterministic Dart and Flutter engineering intelligence tool. Contributions should preserve evidence boundaries, reproducibility, privacy and explicit authorization for external operations.

## Work tracking

Use [GitHub Issues](https://github.com/PraveenKumaranK20/refino/issues) as the source of truth. Each issue should have a concise problem, evidence, acceptance criteria and priority. The engineering planning board uses GitHub Projects; a separate Jira service is not required.

## Branch and pull request workflow

- Work on a branch such as `fix/1-windows-line-endings` or `feat/8-self-audit`.
- Reference the issue number in the PR. Use `Closes #123` only when the PR completes that issue.
- Avoid introducing a change directly on `main`. Require successful checks before merging.
- Review the PR template, document limitations, and request review when a reviewer is available.
- Prefer small, focused changes. Keep private source excerpts, credentials and audit artifacts out of the public repository.

## Local checks

From the repository root:

```sh
dart pub get
dart format --output=none --set-exit-if-changed bin lib test tool
dart analyze --fatal-infos
dart test
bash tool/verify.sh
dart pub publish --dry-run
```

On Windows use `pwsh -File tool/verify.ps1` instead of the POSIX consumer script. The dry run validates package readiness; it does not publish. Use the SDK constraint in `pubspec.yaml` and record the actual SDK used.

## Reporting and evidence

Do not invent runtime facts, proof, coverage or calibrated health results. Keep findings, evidence and unresolved assessments distinguishable. Standard audits remain local and review-only. Capture, network use and source changes require their own explicit authorization.

See [Engineering workflow](doc/ENGINEERING_WORKFLOW.md) for repository and board setup.
