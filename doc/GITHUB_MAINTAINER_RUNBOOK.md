# GitHub maintainer runbook

## One engineering workspace

Use [Refino Engineering](https://github.com/users/PraveenKumaranK20/projects/2) and [Issues](https://github.com/PraveenKumaranK20/refino/issues). Keep one issue per outcome. Move Backlog → Ready → In progress → In review → Done after acceptance criteria and verification. Use the project Priority field and an appropriate milestone. Link partial work with `Refs #N`; only close fully satisfied issues. Native automation is convenience, not evidence of completion.

## Branch and PR policy

Use topic branches and a normal PR into protected main. Prefer squash merge; never bypass the ruleset. Required contexts are Verify (ubuntu-latest), Verify (macos-latest), Verify (windows-latest), with up-to-date branch and resolved conversations. Solo-maintainer required approvers remain zero; CODEOWNERS is routing, not mandatory self-approval. Review all additional advisory workflow failures too. If a runner cancels, inspect the actual run and retry only the affected job when appropriate. A skipped check is not a pass.

## Workflows

- Refino CI: Dart format/analyze/test/consumer verification on all three platforms; Linux dry-run only.
- Refino Quality Evidence: actual LCOV aggregate and minimum Dart SDK check; advisory until an agreed baseline.
- Refino Self Audit: offline controlled consumer fixture, report schema and two-run canonical finding comparison; advisory; no raw report artifacts.
- Refino Release Validation: manually triggered dry-run only. See [release process](RELEASE_PROCESS.md).

Check [Actions](https://github.com/PraveenKumaranK20/refino/actions) for results on the actual PR head and merged main. Do not claim a test count, coverage percentage or security outcome from an incomplete run.

## Security, community and deployment

Use [private vulnerability reporting](https://github.com/PraveenKumaranK20/refino/security/advisories/new) and [SECURITY](../SECURITY.md). Review Dependabot pull requests; no auto-merge or blind major upgrades. Only share sanitized aggregate evidence in public workflows. GitHub Discussions is for questions and ideas; Issues are actionable work. Moderation follows [community conduct](../CODE_OF_CONDUCT.md).

GitHub Pages and production deployments are owner-approved only. Do not publish an actual application report or source evidence. Any future Flutter Web build/preview requires the actual source in issue #4 and a verified privacy-safe build. Do not substitute legacy HTML or demo data. Public Pages may expose data even if a project board is private.

## Triage and rollback

For a regression, record the exact job, commit, SDK and repro, link the issue, and fix or revert through a new PR. Leave inaccessible/unassessed capabilities open with a reason. Avoid force-push or rewriting history. Do not publish packages or deploy from untrusted PR events.
