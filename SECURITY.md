# Security policy

## Reporting a vulnerability

Use [GitHub private vulnerability reporting](https://github.com/PraveenKumaranK20/refino/security/advisories/new). Do not disclose suspected vulnerabilities, credentials, access tokens, customer information, source snippets, or raw Refino evidence in public issues, discussions or CI logs. Include the affected version, sanitized reproduction, impact, and any mitigation. If a credential is exposed, revoke/rotate it with the relevant provider; reporting alone does not remediate exposure.

## Supported versions

Refino is currently a beta package. The maintained source is `main` and compatibility is documented in `pubspec.yaml`, README and CHANGELOG. No older-version support or response-time SLA is implied. Maintainers triage reports and coordinate disclosure when remediation is available.

## Engineering safeguards

Dependency updates are review-only PRs and must pass normal CI. Standard Refino analysis is local-first and deterministic; no scanner finding or absence of findings establishes comprehensive security. Only explicitly sanitized aggregate test/audit results may be shared from this public repository. Never run privileged workflows on untrusted pull-request code.
