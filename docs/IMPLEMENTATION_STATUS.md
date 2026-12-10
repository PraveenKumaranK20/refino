# Refino — Alpha 2 engineering implementation ledger

**124/124 catalog IDs have source evaluation routes.** This does not certify full catalog predicates, runtime execution, semantic accuracy, or production readiness. Alpha 1 retains 41 bounded checks; Alpha 2 adds 47 bounded source/config checks and 36 normalized evidence evaluators. All 83 added paths are unverified, bounded, and either partial, not assessed, not applicable or error at execution. There are no untouched catalog IDs, but there are still incomplete contracts.

| Division | Retained source | New source | Evidence | Total |
|---|---:|---:|---:|---:|
| Dart | 10 | 7 | 3 | 20 |
| Flutter | 5 | 11 | 5 | 21 |
| Architecture | 11 | 10 | 0 | 21 |
| Ecosystem/native | 5 | 7 | 9 | 21 |
| Quality | 6 | 8 | 6 | 20 |
| Performance/production | 4 | 4 | 13 | 21 |
| Total | 41 | 47 | 36 | 124 |

## Per-rule source routes

| ID | Contract | Route | Remaining verification |
|---|---|---|---|
| D01-01 | SDK diagnostic import | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D01-02 | Deprecated API reference | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D02-01 | Unproven null assertion | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D02-02 | Unchecked boundary cast | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D03-01 | Equality contract pair | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D03-02 | Mutable field on immutable contract | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D04-01 | Repeated linear lookup in loop | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D04-02 | Structural mutation during iteration | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D05-01 | Discarded Future in async function | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D05-02 | Context use after async gap | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D06-01 | UI-reachable synchronous heavy work | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D06-02 | Unclosed owned receive port | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D07-01 | Inappropriate profiling build mode | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| D07-02 | Runtime artifact SDK mismatch | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| D08-01 | Retained disposed-state candidate | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| D08-02 | Unbounded cache growth candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| D09-01 | Dart file name convention | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D09-02 | Identifier convention diagnostic | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D10-01 | Resolved SDK outside declared constraint | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| D10-02 | Package resolution entry missing | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F01-01 | Missing required super call | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F01-02 | Flutter deprecated framework usage | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| F02-01 | Repeated GlobalKey in simultaneous siblings | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F02-02 | Index key during stateful reorder | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F03-01 | Owned controller without disposal | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F03-02 | Subscription cleanup path gap | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F03-03 | Controller allocated inside build | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F04-01 | Widget-scoped observer not removed | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F04-02 | Lifecycle listener not disposed | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F05-01 | Expanded under incompatible parent | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F05-02 | Observed layout overflow | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| F06-01 | State mutation during build | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F06-02 | Expensive paint operation in frame path | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F07-01 | Unsupported rendering artifact | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| F07-02 | Raster frame budget breach | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| F08-01 | Animation controller ownership gap | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F08-02 | Gesture target below policy threshold | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| F09-01 | Nonconstant widget with constant inputs | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F09-02 | Asynchronous setState after disposal risk | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| F10-01 | Flutter SDK path inconsistent | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| F10-02 | Unsupported analyzer adapter combination | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A01-01 | Architecture boundary edge | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A01-02 | Architecture classification candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A01-03 | Circular library import graph | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A02-01 | Circular concrete service dependencies | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A02-02 | Singleton mutable global state | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A03-01 | UI directly accesses persistence boundary | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A03-02 | Repeated normalized implementation | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A04-01 | Primary type filename mismatch | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A04-02 | Responsibility-folder mismatch | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A05-01 | Generic filename candidate | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A05-02 | Folder casing inconsistency | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A06-01 | Mixed responsibility groups | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A06-02 | Cross-feature utility ownership | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A07-01 | Cyclomatic complexity budget | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A07-02 | Excessive outgoing dependency count | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A08-01 | Analyzer unused private declaration | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A08-02 | Unreachable source-file candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A09-01 | Exact duplicate code block | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| A09-02 | Parameterized clone candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A10-01 | State management adapter lifecycle gap | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| A10-02 | Business policy embedded in widget | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E01-01 | Direct import missing declared dependency | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| E01-02 | Declared/resolved dependency inventory gap | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E01-03 | Declared dependency override | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| E02-01 | Potentially unused direct dependency | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| E02-02 | Dev-only dependency in production section | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E03-01 | Overlapping package capability | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E03-02 | Same library from multiple source roots | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E04-01 | Newer compatible-range release available | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E04-02 | Major migration opportunity | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E05-01 | Version matches published advisory | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E05-02 | Dependency license policy conflict | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E06-01 | Plugin target declaration absent | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E06-02 | Plugin lifecycle detach gap | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E07-01 | Platform-channel contract mismatch | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| E07-02 | Native result completion gap | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E08-01 | Android release debuggable setting | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| E08-02 | Android min SDK requirement conflict | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E09-01 | iOS usage description missing | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E09-02 | iOS deployment target conflict | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| E10-01 | Permission declaration required for known API | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| E10-02 | Potentially excessive sensitive permission | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q01-01 | Design token bypass | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q01-02 | Repeated component style divergence | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q02-01 | Typography outside approved scale | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q02-02 | Measured contrast below policy | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q03-01 | Hardcoded viewport layout risk | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q03-02 | Responsive scenario failure | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q04-01 | Unlabeled icon-only action candidate | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q04-02 | Semantics accessibility test failure | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q05-01 | Duplicate route registration | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q05-02 | Deep-link target missing test evidence | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q06-01 | Cleartext URL transport candidate | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q06-02 | Missing network timeout policy | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q07-01 | Sensitive data written to unapproved storage | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q07-02 | Storage schema migration evidence gap | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q08-01 | Embedded secret pattern candidate | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q08-02 | Certificate validation disabled | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| Q09-01 | Empty catch block swallows error candidate | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q09-02 | Offline recovery policy evidence gap | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| Q10-01 | Missing localization key | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| Q10-02 | Hardcoded user-facing text candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| P01-01 | Measured CPU hotspot | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P01-02 | Synchronous disk I/O on UI path | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| P02-01 | Owned timer not canceled | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| P02-02 | Retained heap growth trend | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P03-01 | Eager list materialization candidate | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| P03-02 | Measured UI frame budget breach | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P04-01 | Background periodic work review | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| P04-02 | Measured energy budget exceedance | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P05-01 | Declared asset path missing | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| P05-02 | Build artifact size exceeds budget | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P06-01 | Coverage threshold miss | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P06-02 | Required test suite failure | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P06-03 | Current coverage artifact unavailable | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |
| P07-01 | Release signing evidence absent | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P07-02 | Flavor environment endpoint mismatch | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P08-01 | CI policy command absent | New bounded source/config | SDK, actual behavior, full predicate/exception tests |
| P08-02 | Sensitive report tracking candidate | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P09-01 | Production crash reporting evidence gap | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P09-02 | Required release evidence missing | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P10-01 | Repeated unresolved confirmed findings | New normalized evidence evaluator | Raw evidence collection/normalization, provenance and SDK/fixture verification |
| P10-02 | Long method budget violation | Retained bounded source/config/SDK | SDK, actual behavior, full predicate/exception tests |

## Remaining engineering work (not blank rule IDs)

- Compile and run all tests against installed Dart and Flutter; resolve analyzer version/API and pub dependency conflicts.
- Benchmark rule precision, recall, performance and real-project compatibility; refine the 88 source paths to full contract semantics (type resolution, alias analysis, data/control flow, workspace and native semantics).
- Implement and validate raw external artifact collectors/normalizers, fresh authorized online metadata collection and safe device/test/CI artifact pipelines. Imported normalized facts are only candidates.
- Calibrate health scoring, verify all report formats, validate Windows/macOS/Linux and package publishing/availability/license.
- Keep Phase 2 `--deep` and provider integrations deferred.

## Alpha 5 addendum

All 124 routes retained. See EVIDENCE_COLLECTION.md for the 17 bounded collector-assisted paths and 19 manual-only evidence paths. These do not upgrade any partial rule to fully verified.

## Alpha 6 addendum

All 36 external rule IDs now have bounded collection/normalization or derived inventory routes. See EVIDENCE_COLLECTION.md for exact formats, context requirements and remaining autonomous-capture gaps. No rule is upgraded to verified, and all 124 catalog contracts and recommendation entries are unchanged.
