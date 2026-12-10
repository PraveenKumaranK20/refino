# Refino — Command Reference

Version: 0.1.0-alpha.7 (development alpha; not published or Dart-runtime verified).

Run commands from a Dart or Flutter package containing Refino as a dev dependency. No AI, model, API key, Python, cloud backend or global activation is required.

## Standard commands

| Command | Purpose |
| --- | --- |
| `dart run refino` | Full audit of all 124 catalog contracts; unavailable checks explicitly reported |
| `dart run refino --full` | Same as default |
| `dart run refino --quick` | P0 source/configuration checks without resolved semantic indexing or SDK diagnostics |
| `dart run refino --help` | Print this reference |
| `dart run refino --commands` | Write Refino/COMMANDS.md |
| `dart run refino --version` | Print version |
| `dart run refino --doctor` | Print environment/project prerequisites |
| `dart run refino --rules` | List rule metadata and implementation status |

## Focused commands

All flags below can be combined; selected rule IDs are deduplicated. Counts represent bounded source/config checks or normalized external-evidence evaluators, not validated rule accuracy. External measurements are never inferred.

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

## Modifiers

| Flag | Behavior |
| --- | --- |
| `--fix-preview` | Generate a separate read-only recommendation preview; no changes or executable patch |
| `--project <path>` | Select a project directory; resolve nearest pubspec |
| `--offline` | No network requests or external SDK execution; local evidence collection permitted |
| `--allow-network` | Opt in to public pub.dev version metadata and OSV exact-version advisory queries; sends public locked package names/versions only. |
| `--ci` | No automatic report opening; collector errors cause exit 2 |
| `--fail-on <severity>` | Gate only confirmed findings at or above threshold |
| `--no-open` | Do not open browser automatically |
| `--skip-sdk` | Skip embedded and official SDK diagnostic collection and resolved semantic indexing |
| `--allow-execution` | Explicitly run the host SDK `dart analyze --format=machine`; analyzer plugins may execute. Not compatible with --offline. |

Example: `dart run refino --architecture --structure --naming --no-open`

Default audit is read-only for application source. Output is local under Refino/. No builds, tests, package updates or source modifications are initiated. Local package metadata and snapshot-matched artifacts under Refino/evidence/ are collected automatically. Optional project-root refino_evidence.json supplies additional normalized facts. No builds, tests or profiler sessions are started. All 36 external IDs have bounded collection/import routes (23 artifact kinds); specialized capture descriptors and live evidence still require producers. See docs/EVIDENCE_COLLECTION.md. The host `dart run` command can perform dependency resolution before Refino starts; use the SDK's offline options if necessary.

## Reserved / unavailable commands

- `--baseline`: Not implemented in this alpha.
- `--changed`: Not implemented in this alpha.
- `--cleanup-preview`: Not implemented in this alpha.
- `--compare`: Not implemented in this alpha.
- `--configure`: Phase 2.
- `--deep`: Phase 2.
- `--evidence`: Not implemented in this alpha.
- `--migrate-preview`: Not implemented in this alpha.
- `--open-report`: Not implemented in this alpha.
- `--rename-preview`: Not implemented in this alpha.
- `--report`: Not implemented in this alpha.
- `--status`: Phase 2.
- `--upgrade-preview`: Not implemented in this alpha.
- `--validate`: Not implemented in this alpha.

## Report and exit contract

Reports: `Refino/reports/<scope>/index.html`, `<scope>.pdf`, `findings.json`, `improvement_plan.md`, `recommendations.json`. Prior successful runs are archived under `Refino/history/`. HTML includes 32 sections, inventory, findings, recommendations, command search and prior same-scope comparison. JSON schema v2 includes reportFacts and reportView.

Exit 0: audit report generated; configured gate passed (or none). Exit 1: confirmed finding reaches configured severity gate. Exit 2: usage, configuration, output or required CI collector error. Unknown checks are not passed checks. A provisional bounded conformance index is shown with its eligibility denominator; no calibrated application health score is emitted.
