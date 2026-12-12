## 0.1.0-beta.1 — Complete Phase 1 Semantic Intelligence, Beta 2 Engineering Intelligence & Frozen v2.5 Workspace, Opt-In Capture, CLI/Cache/Security Hardening & Benchmarks

- **Beta 2 — Complete Engineering Intelligence & Dynamic v2.5 Workspace (M0–M7):**
  - **M0 (Cross-Platform CI Fix & Gap Analysis):** Fixed `test/stage3_runtime_capture_test.dart` to probe `flutter` availability and read `Platform.version` dynamically so Linux/macOS/Windows Dart-only CI passes; added `doc/BETA2_GAP_ANALYSIS.md`.
  - **M1 (`lib/src/intelligence/intelligence_models.dart`):** Added canonical Beta 2 schemas, XSS-safe script JSON serialization (`safeEmbedJson`), secret redaction (`redactSourceExcerpt`), and strict validators (`validateWidgetTreeImport`, `validateFrameTimingImport`, `validateDnaImport`, `validateProofResultImport`).
  - **M2 (`lib/src/intelligence/application_intelligence.dart`):** Added full static intelligence covering architecture/patterns, SDK/YAML/assets/fonts/Gradle/Podfile, client-side API/HTTP clients/endpoints, 14 Dart DB/storage packages, passive read-only Git & CI/CD workflows, Android/iOS/Web/Desktop + native channel matching, blueprint, complexity hotspots, test registrations, 12 quality attributes, and strengths.
  - **M3 (`lib/src/recommendations/resolution_engine.dart`):** Integrated universal `ResolutionEngine` with embedded `contextual.json` + 18 `playbooks.json`, rollback guidance, and live redacted source excerpts from the local snapshot.
  - **M4 (`lib/src/framework/widget_tree_analyzer.dart`, `lib/src/runtime/engine_intelligence.dart`):** Added static AST widget inventory & `build()` construction graph (`sourceOnly: true`) and Flutter/Dart engine runtime signal collector.
  - **M5 (`lib/src/labs/labs_coordinator.dart`):** Implemented all 7 Refino Labs (`Proof Lab`, `Time Machine`, `Application DNA`, `Feature Passport`, `Engineering Immunity`, `Stress Lab`, `Improvement ROI`) plus flagship opt-in isolated `executeProofPlan(...)` with baseline snapshot checks, path traversal rejection, temp-dir cleanup, and original working-tree hash verification.
  - **M6 & M7 (`v25_adapter.dart`, `v25_template.dart`, `html_renderer.dart`, `reporting.dart`, `commands.dart`):** Parameterized the frozen v2.5 Master Engineering Review workspace dynamically for any Dart/Flutter project (0 HMS/demo/Google-Fonts leakage, strict offline CSP), added atomic companion exports (`intelligence.json`, `resolutions.json`, `application_dna.json`, `coverage.json`), added Beta 2 CLI flags (`--git`, `--database`, `--widget-tree`, `--runtime`, `--platforms`, `--ci-cd`, `--labs`, `--proof-plan`), and verified 500/500 tests + live audits on HMS (100% parity: 52 findings / 25 batches / 150 resolutions), Dude (non-HMS Flutter, 0 leaks), and pure Dart (0 leaks).

- **Option C — Complete Engineering Workspace (`workspace_consolidation.dart`, `html_renderer.dart`, `pdf_renderer.dart`, `reporting.dart`):** Integrated dynamic presentation-layer finding consolidation (`WorkspaceOccurrence`, `WorkspaceBatch`, `WorkspaceResult`, `consolidateWorkspace`, `buildWorkspaceModel`) grouping review work by compatible rule, file, known owner, remediation family, classification, and severity while keeping observations separate and guaranteeing strict occurrence conservation. Replaced diagnostics-style reports with the calm Flutter/Dart-blue (`#02569B`, `#027DFD`, `#13B9FD`, `#F5F8FC`, `#FFFFFF`) 8-primary + 3-secondary offline workspace (zero gradients/animations/gauges, no 100/100 score promoted on primary overview), complete-location PDF output (no silent batch truncation), and concise task-oriented Markdown improvement plans. Verified live against unchanged HMS (`52` raw findings = `48` candidates + `4` observations → `25` review batches, exact `5`-controller `GuestFormPageState` `F03-01` batch, `100%` fingerprint match vs. approved workspace).

- **Unified Single-Pass Analyzer & Hardened Flow (`REF-006`):** `SemanticScan.embeddedDiagnostics` collects diagnostics directly inside `scanSemantics()`, eliminating the duplicate `AnalysisContextCollection` build. Hardened `extended_flow.dart` with fixed-point bounded loop iteration (up to 3 rounds), `SwitchExpression`, `EmptyStatement`/`AssertStatement`, and `TryStatement` exception-edge propagation into `catch` blocks.
- **Closed All 28 Remaining Semantic Contract Gaps (`REF-007`):** Added `lib/src/semantic/semantic_gaps.dart` covering all 26 remaining Dart/Flutter semantic rules (expanding `semanticIds` from 27 → **53**), plus `lib/src/native_analyzer.dart` for brace-balanced Kotlin/Java/Swift/Obj-C method-channel analysis (`E06-02`, `E07-02`). Updated `knowledge/semantic_routes.json` (53 routes) and `knowledge/semantic_review.json` (`0` remaining `further_semantic_work`).
- **Pub Workspaces & Formal Suppressions (`REF-008`):** Added shared `.dart_tool/package_config.json` & `pubspec.lock` resolution for Dart 3.5+ `workspace:` / `resolution: workspace` monorepos, plus formal `suppressions:` in `refino.yaml` (`rule`, `path`, `reason`, `owner`, `expires`) rendered visibly in JSON, HTML, Markdown, and PDF without earning pass credit in `boundedConformance`.
- **Opt-In Authorized Runtime & VM Service Capture (`REF-009`):** Added `lib/src/capture/runtime_capture.dart` (pure Dart, zero new deps) supporting `--capture-git`, `--capture-flutter-sdk`, `--capture-devices`, `--capture-tests`, `--capture-coverage`, and loopback-only, token-redacted WebSocket JSON-RPC `--capture-vm-uri <ws>` for CPU samples (`P01-01`) and heap checkpoints (`P02-02`).
- **CLI Activation, Snapshot-Safe Caching & Security Hardening (`REF-010`, `REF-011`):** Activated `--changed`, `--baseline`, `--compare`, `--report`, `--open-report`, `--evidence`, `--validate`, `--rename-preview`, `--cleanup-preview`, `--upgrade-preview`, `--migrate-preview`, `--no-cache`, `--verbose`, and `--use-system-proxy` (leaving only Phase 2 `--deep`, `--configure`, `--status` reserved). Added `ScopeLock` + `SIGINT` cleanup, snapshot-safe outcome/semantic/recommendation cache (`Refino/cache/`), bounded PDF pagination cap (400 detailed items with truncation notice), and `.pubignore`.
- **Release Packaging & Cross-Platform CI (`REF-013`):** Added MIT `LICENSE` (replacing `LICENSE_PENDING.md`), removed `publish_to: none`, added `homepage`/`repository`/`issue_tracker`/`topics` to `pubspec.yaml`, renamed `docs/` → `doc/`, added `.github/workflows/ci.yml` for Linux/macOS/Windows CI, verified `refino` availability on pub.dev (`HTTP 404`), and passed `dart pub publish --dry-run` with zero warnings.
- **Benchmarks & Real Flutter Validation (`REF-012`, `REF-013`):** Measured on Dart 3.13.3 / Flutter 3.47.4 (`macos_arm64`): 50 files `2.52s` cold / `1.14s` warm, 300 files `3.13s` cold / `1.31s` warm, 1,000 files `4.62s` cold / `1.61s` warm (all cache hits); real Flutter 3.47.4 multi-pattern validation detected 6/6 seeded rule categories in `BadWidget.dart` with 0 false positives in `clean_screen.dart`.

## 0.1.0-alpha.7.2 — First local SDK verification, Analyzer 14 migration & Stage 0–1 stabilization

- First verified compilation, static analysis, automated test execution, and real Flutter consumer audit on local Dart 3.13.3 / Flutter 3.47.4 (`macos_arm64`).
- Migrated embedded semantic & diagnostic adapters from deprecated Analyzer 7.7.1 V1 APIs to modern `analyzer ^14.0.0` (`Element`, `Fragment`, `DiagnosticsResult`, `ClassNamePart`, `BlockClassBody`, `NamedArgument`), eliminating the V1 `PrefixElement.librarySource` runtime crash and unblocking modern Flutter + `build_runner` consumers.
- Upgraded `pdf ^3.13.1`, `xml ^7.0.0` (`namespaceUri`), and `test ^1.26.0`, resolving the upstream `pdf 3.12.0` → `image 4.11.0` / `archive 4.0.9` (`ZLibDecoder.decodeLazy`) compilation failure without `dependency_overrides`.
- Fixed 2 real baseline test failures (`AssignmentExpression.writeElement` in `extended_semantics.dart` & `extended_flow.dart`, `PrefixElement` crash) and 8 audited Alpha 7.1 defects: version drift (`0.1.0-alpha.7.2` synced across `pubspec.yaml`, `model.dart`, and `COMMANDS.md`), opt-in semantic policy status overwrite (`Q07-01`, `A03-01`, `A10-02`), duplicate `F03-01`/`F08-01` and `A03-02`/`A09-02` emissions, `renderPlan()` early return dropping Evidence/Coverage sections, PDF `ascii()` Unicode transliteration, clean retaining-path sentinel drops (`D08-01`/`P09-02`), `BuildContext.mounted` & `InstanceCreationExpression` flow certainty, `A07-01` partial classification, and symlink-safe nested `pubspec.yaml` check in `discovery.dart`.
- Formatted all 38 Dart files with `dart format`, added 37 missing negative static fixtures (`45/47` non-observation rules covered) plus 12 regression & CLI subprocess E2E tests (**463/463 passing**), added `example/consumer/analysis_options.yaml` (`2/2` semantic resolution), and verified a real Flutter 3.47.4 consumer audit.

## 0.1.0-alpha.7.1 — Extended Alpha 7 semantic source revision

- Retains Alpha 7 and all earlier registries; 27 semantic rule routes, 26 additional authored tests.
- Adds bounded structured flow, local hierarchy dispatch candidates, helper summaries, opt-in sensitive-data flow, ownership escape review and local symbol reachability.
- Adds typed collection, JSON, lifecycle and framework checks, report/impact integration and all-124 contract review.
- Not a complete whole-program analyzer; SDK compilation and behavioral testing pending.

## 0.1.0-alpha.7 — Advanced semantic intelligence (source milestone)

- Adds pinned Analyzer 7.7.1 resolved-unit indexing, declaration identities, inferred variable/return types and nullability, project-local references, static call sites and transitive local inheritance.
- Adds bounded semantic routes or enrichments for 14 existing rule IDs; retains the original 124 contracts, 124 recommendation entries and all 36 evidence routes.
- Adds real API identity checks, same-field/alias cleanup observation, direct async mounted-return review, static build-to-work paths, resolved policy boundary checks, framework-based role candidates and resolved reachability/impact evidence.
- Integrates semantic coverage and graphs into JSON and HTML, summary into PDF/Markdown. `--quick`/`--skip-sdk` skip semantic resolution; unresolved units retain fallback heuristics.
- Adds 23 Dart test registrations (unexecuted). SDK compilation, behavior, real Flutter SDK/device tests and performance/accuracy benchmarking remain pending. No AI or application source modifications.

## 0.1.0-alpha.6 — Extended evidence intelligence

- Add bounded artifact or derived-inventory routes for all 19 remaining external-evidence IDs; 36/36 route registration, 23 manifest artifact kinds.
- Support named test scenarios, actual overflow signatures, retaining paths, SDK/deprecation exports, multi-context package roots, composited colors, hit-region bounds, migration graphs, sampled energy, APK verification logs, effective release configuration, release evidence inventory and historical findings.
- Preserve existing source and manual-evidence paths. Reject malformed or mismatched captures; atomic per-artifact normalization and merge accepted scenario passes. No application execution or independent producer authentication.
- SDK and live capture verification remain pending.

## 0.1.0-alpha.5 — Evidence intelligence

- 17 of 36 evidence rule paths gain bounded local, opt-in network or raw artifact collectors. All 124 rule IDs retained.
- 10 artifact formats; strict snapshot/timestamp/SHA-256 checks; no automatic app, test or build execution.
- Public pub.dev and OSV queries require `--allow-network`.
- Report collection ledger and numeric observations; external outcomes remain partial or not assessed.
- New authored tests; Dart execution unverified.

# 0.1.0-alpha.4 — Comprehensive reporting source

- Shared report view, 32 master section descriptors, focused section selection, inventory and literal module graph.
- Offline interactive HTML with search, severity/classification/domain filters, sorting, package and command search, copy and structured previews.
- Expanded PDF section guide, count bars, inventory, all findings and actions, coverage and references; no calibrated application health score.
- JSON schema v2, stable multiset finding identities, provisional bounded conformance and conservative same-scope previous-audit comparison.
- Stage validation and 22 new authored Dart tests. SDK compilation and runtime tests remain pending.

# 0.1.0-alpha.3 — Recommendation Engine

- Retain the 124 bounded engineering evaluation paths from Alpha 2.
- Add a structured 124-rule solution registry, inherited engineering reference links, project context and direct relationship index.
- Add merged file relocation previews, collision/overlap guards, lifecycle cleanup candidates, literal cycle explanations, package/asset review and feature ownership advice.
- Add deterministic recommendation IDs, duplicate suppression, priority ordering, same-file review prerequisites and separate evidence tasks.
- Integrate into HTML, PDF, Markdown and JSON; add recommendations.json and --fix-preview (read-only, separate report scope).
- Add 21 test registrations (not executed). No AI, source edits, automatic fixes or automatic evidence collection. SDK verification still pending.

# 0.1.0-alpha.2 — Extended engineering evaluation source

- Retains all 41 Alpha 1 bounded checks; adds 47 source/configuration checks and 36 normalized external-evidence evaluators for the remaining catalog IDs.
- 124/124 catalog IDs now have evaluation paths, not 124 verified or fully implemented rule contracts. New checks are partial/candidate or not assessed by design.
- Adds bounded AST/source algorithms, graph-based architecture/clone/ownership checks, policy-driven native, UI and production review, and typed evidence comparisons for runtime, registry, tests and release data.
- Adds snapshot-matched, freshness-checked local normalized evidence envelope, with validation and no external calls. Evidence records are not authenticated; raw artifact collectors are pending.
- Adds per-ID fixtures: 47 source cases and 36 evidence cases, plus generated positive, negative, missing, stale and malformed evidence tests. No Dart tests executed in the authoring environment.
- Keeps `dart run refino`, focused/combined commands, four local report formats and generated command documentation. `--deep` remains reserved for Phase 2.
- Unpublished, SDK compilation pending, no calibrated health score, no automatic application modifications.

# 0.1.0-alpha.1 — Development source build

Initial core CLI, 41 bounded checks, 124-catalog ledger, four report formats, sample consumer and original test source.
