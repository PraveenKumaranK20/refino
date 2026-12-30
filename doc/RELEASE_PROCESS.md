# Refino release readiness

This is a manually authorized release process, not a publication workflow. The source of truth is the actual package version in pubspec.yaml; README and CHANGELOG should match. Do not infer the current version from report UI labels.

## Before release

- Confirm intended version and compatibility; review changelog, license, dependency constraints and generated command reference.
- Verify protected main's Ubuntu/macOS/Windows checks; review advisory coverage, minimum SDK and fixture audit results.
- Manually run Refino Release Validation on the approved ref. Verify the package dry-run completes; inspect warnings and packaged files.
- Review security alerts, dependency changes and known limitations. Never claim absence of vulnerabilities from lack of evidence.
- Draft release notes with summary, breaking changes, migration, known gaps and validation links. Check existing tags before choosing a tag that matches the approved version.
- Review artifact contents; raw consumer reports and evidence are not release artifacts.
- Obtain explicit owner approval before creating a release/tag, publishing to pub.dev, or deploying. No credentials are required for validation or dry-run.

## Rollback

For repository changes, use a revert/fix PR and normal checks. For a published package, follow pub.dev's supported corrective release/remediation process and communicate version impact. Reverting a Git commit does not unpublish a package. Never rewrite the published history or tags without a separately authorized recovery plan.
