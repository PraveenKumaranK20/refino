# Refino Beta 2 — Traceable Gap Analysis (M0 Baseline)

Date: 2026-12-12  
Active Baseline Commit: `dac4b47` (`main`, `0.1.0-beta.1`)  
Host Toolchain: macOS (`macos_arm64`), Dart SDK `3.13.3 (stable)`, Flutter `3.47.4 (stable)`, `analyzer 14.7.0`, `pdf 3.13.1`, `xml 7.1.0`  
Baseline Gate: `dart format` PASS (49 files), `dart analyze --fatal-infos` PASS (0 issues), `dart test` PASS (`490/490`), `tool/verify.sh` PASS, `dart pub publish --dry-run` PASS (`0 warnings`, 323 KB).  
CI Blocker Found in M0: GitHub Actions run `48627125251` failed `Run full automated test suite` on Ubuntu/macOS/Windows because `test/stage3_runtime_capture_test.dart` assumed `flutter` was installed on `setup-dart@v1` runners and hardcoded `"3.13.3"`. Fixed in M0 so the test exercises real capture when `flutter` is present and verifies graceful error handling when absent.

---

## 1. Traceability Matrix — All 30 v2.5 Report Destinations

| # | Destination ID | Existing File / Symbol (Beta 1) | Beta 1 Evidence | Missing / Partial Behavior | Beta 2 Implementation Plan | Acceptance Test | Status |
|---|---|---|---|---|---|---|---|
| 1 | `overview` | `report_view.dart`, `workspace_consolidation.dart` | Live KPIs, coverage, review areas | Needs v2.5 layout, hidden illustrative demo score, links to all 30 views & Labs | `v25_template.dart` + `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 2 | `application` | `project_facts.dart` | Project type, SDK constraint, counts, platforms | Needs unified intelligence profile + provenance | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 3 | `application:architecture` | `context_engine.dart`, `semantic_engine.dart` | Layout candidate, feature/layer map, roles | Add supporting/conflicting pattern evidence (BLoC/Riverpod/Provider/GetX/MVC/MVVM/DI) | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 4 | `application:sdk` | `project_facts.dart`, `runtime_capture.dart` | Dart/Flutter constraint, opt-in Flutter SDK capture | Add Android/iOS toolchain file inspection (Gradle/AGP/Kotlin/Podfile/deployment target) | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 5 | `application:yaml` | `discovery.dart`, `engines.dart` | `pubspec.yaml`, `refino.yaml` parsing | Add structured inventory of `analysis_options.yaml`, `build.yaml`, `l10n.yaml`, assets, fonts, overrides | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 6 | `application:packages` | `project_facts.dart`, `collector.dart` | Direct/dev/locked packages, opt-in pub.dev/OSV | Surface direct/dev/transitive cleanly in v2.5 with explicit unknown upgrade/advisory state | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 7 | `application:plugins` | `collector.dart` (`E06-01`) | Direct plugin platform manifest inspection | Add plugin registration & native channel summary across platforms | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 8 | `labs` | None in Beta 1 | Not implemented | All 7 Refino Labs missing (`Proof Lab`, `Time Machine`, `DNA`, `Passport`, `Immunity`, `Stress`, `ROI`) | `labs/labs_coordinator.dart` + v2.5 Labs UI | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 9 | `widgettree` | `semantic_engine.dart` (widget subtype count only) | Widget count only | Needs AST widget construction graph + validated `refino-widget-tree-v1` runtime import | `framework/widget_tree_analyzer.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 10 | `engineintel` | `runtime_capture.dart` (CPU/heap VM RPC) | Opt-in VM Service capture | Needs engine/renderer/mode inventory + `refino-frame-timing-v1` validator & p95 budget metrics | `runtime/engine_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 11 | `review` | `engines.dart`, `report_view.dart` | 124 rule routes, 6 divisions | Map domain-wise assessed scope, candidates, confirmed, improvements, limits to v2.5 | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 12 | `quality` | `extended_static.dart`, `semantic_gaps.dart` | Partial API/maintainability checks | Add explicit 12-attribute quality + API client/interceptor/timeout/retry/serialization inventory | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 13 | `security` | `engines.dart`, `semantic_gaps.dart` (`Q08-*`, `E05-*`) | Secrets, TLS, taint, OSV | Add redacted security summary & MASVS-aligned coverage map (no "secure" claim on missing evidence) | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 14 | `findings` | `workspace_consolidation.dart` | 100% raw findings + batches preserved | Wire exact location, owner, evidence, resolution link into v2.5 | `v25_adapter.dart` | `workspace_consolidation_test.dart` | Planned → Implementing |
| 15 | `systemic` | `workspace_consolidation.dart` | Batches by rule/file/owner | Group repeated systemic patterns while distinguishing shared remediation from root-cause proof | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 16 | `strengths` | None explicit | Implicit only | Derive positive observations strictly from assessed rules/resolved inventory (never missing evidence) | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 17 | `blueprint` | `project_facts.dart`, `semantic_engine.dart` | `fileClasses`, `primaryRoleCandidates`, `localCalls` | Categorize screens, dialogs, widgets, routes, controllers, models, services, repositories | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 18 | `codeintel` | `semantic_engine.dart`, `extended_static.dart` | Complexity, clones, cycles, references | Expose hotspots, fan-in/fan-out, direct/indirect change impact, incomplete flow disclosure | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 19 | `resources` | `engines.dart`, `extended_evidence.dart` | Static performance rules + external evidence | Distinguish static candidates vs measured frame/CPU/memory/artifact evidence + assets/fonts size | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 20 | `testing` | `project_facts.dart`, `collector.dart` (`P06-*`) | Test file count, LCOV/NDJSON normalizers | Count actual `test(` / `testWidgets(` / `testGoldens(` registrations separately from file count | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 21 | `release` | `engines.dart`, `native_analyzer.dart` | Android/iOS manifest/plist/channel checks | Add version/build numbers, flavors, Web (`index.html`/`manifest.json`), CI pipeline inspection | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 22 | `gitintel` | `cache_and_lock.dart` (`git diff`) | Changed closure only | Passive read-only local Git metadata (branch, HEAD, dirty, tags, `.gitignore`, branch candidate) | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 23 | `dbintel` | `semantic_gaps.dart` (`Q07-*`) | Basic storage checks | Detect Hive, sqflite, Drift, Floor, SharedPreferences, SecureStorage, Firestore, Mongo, Isar, ObjectBox, Sembast, Realm + schema/migration/tx signals | `application_intelligence.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 24 | `studio` | `recommendation_engine.dart` | 124 solution entries + specialized advice | Port v2.3 `ResolutionEngine` + `contextual.json` + 18 `playbooks.json` + real redacted source spans | `recommendations/resolution_engine.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 25 | `recommend` | `recommendation_engine.dart` | Ordered actions + proposals | Link prioritized deduplicated recommendations with prerequisites & trade-offs | `recommendations/resolution_engine.dart` | `recommendation_test.dart` | Planned → Implementing |
| 26 | `structure` | `structural_engine.dart` | Relocation previews & collision guards | Observed vs proposed tree with create/move/rename/retain rationale & import impact | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 27 | `roadmap` | `workspace_consolidation.dart` | Ordered review batches | Link priority, dependencies, acceptance criteria & evidence tasks | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 28 | `backlog` | `workspace_consolidation.dart` | Batches + observations + gaps | Keep confirmed/candidates/observations/gaps separate + comparison delta | `v25_adapter.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |
| 29 | `coverage` | `report_view.dart`, `collector.dart` | 124 rules verbatim + collector ledger | Export standalone `coverage.json` + reconciled denominators | `reporting.dart` | `reporting_engine_test.dart` | Planned → Implementing |
| 30 | `design` | `html_renderer.dart` (Option C) | Static Option C layout | Freeze v2.5 visual specification; isolate fixture demo mode from production | `v25_template.dart` | `beta2_engine_and_labs_test.dart` | Planned → Implementing |

---

## 2. Refino Labs Coverage Matrix

| Lab | Beta 1 Status | Beta 2 Module & Contract | Safety Gate |
|---|---|---|---|
| **Proof Lab (Flagship)** | Missing | `labs/labs_coordinator.dart` (`refino-proof-plan-v1`, `refino-proof-result-v1`, `executeProofPlan`) | Opt-in only; verifies baseline SHA-256; isolated temp copy excluding secrets/symlinks; allowlisted `dart analyze`/`dart test`; verifies original hashes unchanged; cleans up temp dir |
| **Time Machine** | Missing | `labs/labs_coordinator.dart` (`refino-whatif-plan-v1`, 6 scenarios on live import/package graph) | Read-only blast-radius calculation; explicit unresolved paths |
| **Application DNA** | Missing | `labs/labs_coordinator.dart` (`refino-dna-v1`, `application_dna.json`, `compareApplicationDna`) | Same-methodology guard; explicit drift detection |
| **Feature Passport** | Missing | `labs/labs_coordinator.dart` (per-feature files, screens, controllers, repos, models, tests, findings) | Honest `unknown` business readiness |
| **Engineering Immunity** | Missing | `labs/labs_coordinator.dart` (`refino-guardrail-draft-v1`, policy & gate dry-run evaluator) | Dry-run default; explicit opt-in enforcement |
| **Stress Lab** | Missing | `labs/labs_coordinator.dart` (`refino-stress-plan-v1`, 11 tailored mock/sandbox resilience plans) | Safe mock/sandbox test plans only; no production fault injection |
| **Improvement ROI** | Missing | `labs/labs_coordinator.dart` (`refino-roi-v1`, transparent editable effort/impact/confidence ranking) | Transparent estimates; no fabricated savings |

---

## 3. Inherited 124 Rule Catalog & Decisions Log

- **124 Legacy Rules:** Preserved 100% intact (`knowledge/catalog.json`, `lib/src/catalog.dart`, `53` semantic routes in `knowledge/semantic_routes.json`, `36` external-evidence routes across `23` artifact kinds in `knowledge/evidence_routes.json`, `124` recommendations in `knowledge/recommendations.json`).
- **Decision D-01 (No Wholesale Directory Move):** Keep all existing `lib/src/{catalog,commands,diagnostics,discovery,engines,extended_static,extended_evidence,model,native_analyzer,reporting}.dart` and `lib/src/{capture,evidence,recommendations,reporting,semantic,storage}/` paths intact for 100% backward import compatibility; add cohesive Beta 2 packages under `lib/src/{intelligence,framework,runtime,labs}/`.
- **Decision D-02 (v2.5 HTML + Companion Artifacts):** Replace the HTML renderer with the parameterized v2.5 presentation engine (`v25_template.dart` + `v25_adapter.dart`), keeping zero HMS strings in production mode, updating `validateStaging` to validate v2.5 views + safe JSON embedding + companion artifacts (`intelligence.json`, `resolutions.json`, `application_dna.json`, `coverage.json`), while preserving `<scope>.pdf`, `findings.json`, `recommendations.json`, `improvement_plan.md`, and `COMMANDS.md`.
- **Decision D-03 (Version Gate):** Keep package version at `0.1.0-beta.1` until all M0–M7 acceptance gates pass; do not publish to pub.dev without explicit user trigger.
