# Refino — Command Reference

Version: 0.1.0-beta.1 (Phase 1 deterministic engineering audit; SDK-verified on Dart 3.13.3 / Flutter 3.47.4).

Run commands from a Dart or Flutter package containing Refino as a dev dependency. No AI, model, API key, Python, cloud backend or global activation is required.

## Standard commands

| Command | Purpose |
| --- | --- |
| `dart run refino` | Full audit of all 124 catalog contracts; unavailable checks explicitly reported |
| `dart run refino --full` | Same as default |
| `dart run refino --quick` | P0 source/configuration checks without resolved semantic indexing or SDK diagnostics |
| `dart run refino --changed` | Audit Git-changed files and their reverse import closure (use `--baseline <ref>` to pick ref) |
| `dart run refino --help` | Print this reference |
| `dart run refino --commands` | Write Refino/COMMANDS.md |
| `dart run refino --version` | Print version |
| `dart run refino --doctor` | Print environment/project prerequisites |
| `dart run refino --rules` | List rule metadata and implementation status |
| `dart run refino --evidence` | Inspect current Refino/evidence/manifest.json status |
| `dart run refino --validate` | Validate refino.yaml, evidence manifest SHA-256 hashes, and stored report integrity |
| `dart run refino --compare` | Compare stored full_audit report against latest history or `--baseline <path>` |
| `dart run refino --report` | Print summary of latest stored report without re-running analysis |
| `dart run refino --open-report` | Open latest stored index.html in the OS browser |

## Focused commands

All flags below can be combined; selected rule IDs are deduplicated. Counts represent bounded source/config checks or normalized external-evidence evaluators. External measurements are never inferred.

| Command | Catalog contracts | Evaluation paths |
| --- | ---: | ---: |
| `dart run refino --accessibility` | 5 | 5 |
| `dart run refino --android` | 2 | 2 |
| `dart run refino --architecture` | 15 | 15 |
| `dart run refino --assets` | 1 | 1 |
| `dart run refino --code` | 45 | 45 |
| `dart run refino --compatibility` | 24 | 24 |
| `dart run refino --dart` | 22 | 22 |
| `dart run refino --design` | 13 | 13 |
| `dart run refino --duplicates` | 3 | 3 |
| `dart run refino --flutter` | 31 | 31 |
| `dart run refino --ios` | 2 | 2 |
| `dart run refino --memory` | 10 | 10 |
| `dart run refino --naming` | 5 | 5 |
| `dart run refino --native` | 15 | 15 |
| `dart run refino --network` | 3 | 3 |
| `dart run refino --packages` | 13 | 13 |
| `dart run refino --performance` | 20 | 20 |
| `dart run refino --permissions` | 2 | 2 |
| `dart run refino --plugins` | 4 | 4 |
| `dart run refino --release-check` | 16 | 16 |
| `dart run refino --security` | 10 | 10 |
| `dart run refino --size` | 1 | 1 |
| `dart run refino --state` | 9 | 9 |
| `dart run refino --storage` | 3 | 3 |
| `dart run refino --structure` | 6 | 6 |
| `dart run refino --testing` | 8 | 8 |
| `dart run refino --unused` | 4 | 4 |
## Preview shortcuts & modifiers

| Flag | Behavior |
| --- | --- |
| `--fix-preview` | Generate a separate read-only recommendation preview; no changes or executable patch |
| `--rename-preview` | Read-only naming preview (`--naming --fix-preview`) |
| `--cleanup-preview` | Read-only unused resource preview (`--unused --fix-preview`) |
| `--upgrade-preview` | Read-only package upgrade preview (`--packages --fix-preview`) |
| `--migrate-preview` | Read-only compatibility/migration preview (`--compatibility --fix-preview`) |
| `--project <path>` | Select a project directory; resolve nearest pubspec |
| `--baseline <ref|path>` | Git ref for `--changed`, or baseline `findings.json` path for `--compare` |
| `--offline` | No network requests, external SDK execution, or VM Service capture |
| `--allow-network` | Opt in to public pub.dev version metadata and OSV exact-version advisory queries |
| `--use-system-proxy` | Allow OS HTTP proxy settings when `--allow-network` is enabled |
| `--ci` | No automatic report opening; collector errors cause exit 2 |
| `--fail-on <severity>` | Gate only confirmed findings at or above threshold |
| `--no-open` | Do not open browser automatically |
| `--no-cache` | Bypass snapshot-safe local analysis cache under `Refino/cache/` |
| `--verbose` | Print sanitized diagnostic details on unexpected errors |
| `--skip-sdk` | Skip embedded and official SDK diagnostic collection and resolved semantic indexing |
| `--allow-execution` | Explicitly run host SDK `dart analyze --format=machine` |
| `--capture-git` | Opt-in: run `git ls-files -z` into `Refino/evidence/` (`P08-02`) |
| `--capture-flutter-sdk` | Opt-in: run `flutter --version --machine` into `Refino/evidence/` (`D07-02`) |
| `--capture-devices` | Opt-in: run `flutter devices --machine` and record connected targets |
| `--capture-tests` | Opt-in: run Dart/Flutter machine test reporter into `Refino/evidence/` (`P06-02`) |
| `--capture-coverage` | Opt-in: capture LCOV coverage into `Refino/evidence/` (`P06-01`) |
| `--capture-vm-uri <ws>` | Opt-in: connect to loopback Dart/Flutter VM Service to capture CPU/heap (`P01-01`/`P02-02`) |
| `--git` | Focused Git & CI/CD engineering review (`release-check`) |
| `--database` | Focused Database & Storage intelligence (`storage`) |
| `--widget-tree` | Focused Flutter Widget Tree & framework review (`flutter`) |
| `--runtime` | Focused Flutter & Dart Engine runtime/performance review (`performance`, `memory`) |
| `--platforms` | Focused Android, iOS & native platform review (`android`, `ios`, `native`) |
| `--ci-cd` | Focused CI/CD pipeline & release review (`release-check`) |
| `--labs` | Full engineering audit highlighting all 7 Refino Labs |
| `--proof-plan` | Export read-only Proof Lab JSON plans to `Refino/labs/proofs/` without executing commands |

Example: `dart run refino --architecture --structure --naming --no-open`

Default audit is read-only for application source. Output is local under Refino/. No builds, tests, package updates or source modifications are initiated unless explicitly requested with `--capture-*`.

## Reserved commands (Phase 2)

- `--configure`: Phase 2 (intentionally deferred until Phase 1 release).
- `--deep`: Phase 2 (intentionally deferred until Phase 1 release).
- `--status`: Phase 2 (intentionally deferred until Phase 1 release).
## Report and exit contract

Reports: `Refino/reports/<scope>/index.html`, `<scope>.pdf`, `findings.json`, `recommendations.json`, `improvement_plan.md`, `intelligence.json`, `resolutions.json`, `application_dna.json`, `coverage.json`. Prior successful runs are archived under `Refino/history/`. HTML renders the interactive offline Master Engineering Review workspace (30 destinations, 7 Refino Labs, Widget Tree Explorer, Flutter & Dart Engine Intelligence, Resolution Studio) with strict offline CSP. JSON schema v2 includes reportFacts and reportView.

Exit 0: audit report generated; configured gate passed (or none). Exit 1: confirmed finding reaches configured severity gate. Exit 2: usage, configuration, output or required CI collector error. Unknown checks are not passed checks. A provisional bounded conformance index is shown with its eligibility denominator; no calibrated application health score is emitted.
