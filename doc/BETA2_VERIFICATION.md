# Refino Beta 2 — Verification Record

**Date (UTC):** 2026-12-12  
**Host Environment:** macOS arm64 · Dart SDK `3.13.3` · Flutter SDK `3.47.4` · Analyzer `14.7.0`  
**Package Version:** `0.1.0-beta.1`

## 1. Automated SDK Verification Gates

| Command | Result | Details |
| :--- | :--- | :--- |
| `dart format --output=none --set-exit-if-changed bin lib test tool` | **PASS** | 58 files, 0 formatting diffs |
| `dart analyze --fatal-infos` | **PASS** | 0 errors, 0 warnings, 0 infos |
| `dart test -r compact` | **PASS** | **500 / 500** tests passing (including new `test/beta2_engine_and_labs_test.dart`) |
| `bash tool/verify.sh` | **PASS** | Full + focused + fix-preview consumer runs; all 9 Beta 2 artifacts + CSP + embedded JSON verified |
| `node --check` on generated v2.5 JS | **PASS** | 0 JS syntax errors across template & all 3 live generated reports |

## 2. Live Real-Application Audits (Isolated Copies Only — Originals Untouched)

| Target Application | Type | Files / Resolved | Findings / Batches / Obs | Resolutions / Playbooks | Static Widget Tree | 9 Artifacts & CSP | Zero HMS Leakage |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **HMS** (`hms`) | Flutter | `28` / `28` | `52` / `25` / `4` (100% parity; 25/25 live redacted spans; 25 Proof Lab plans exported via `--proof-plan`) | `150` / `18` | `115` classes · `2,703` build edges (`sourceOnly: true`) | **PASS** | N/A (HMS project) |
| **Dude** (`dude`) | Flutter (non-HMS) | `70` / `70` | `39` / `19` / `3` | `143` / `18` | `55` classes · `1,381` build edges (`sourceOnly: true`) | **PASS** | **PASS (0 hits)** |
| **Pure Dart CLI** (`pure_dart_cli`) | Pure Dart | `1` / `0` | `1` / `0` / `1` | `90` / `18` | `0` classes · `0` edges (`sourceOnly: true`) | **PASS** | **PASS (0 hits)** |

## 3. Published Report Artifacts Per Audit (`Refino/reports/<scope>/`)

1. `index.html` — Frozen v2.5 Master Engineering Review workspace (30 destinations, 7 Labs, Widget Tree Explorer, Flutter & Dart Engine, Resolution Studio, strict offline CSP `connect-src 'none'`, safe JSON embedding).
2. `<scope>.pdf` — Executive summary PDF (unchanged from approved Beta 1 layout).
3. `findings.json` — Canonical schema v2 findings + `reportFacts` + `reportView`.
4. `recommendations.json` — Prioritized review-only action plan and evidence tasks.
5. `improvement_plan.md` — Consolidated task-oriented Markdown plan.
6. `intelligence.json` — Complete M2/M4 application intelligence, static widget tree, engine runtime signals, and Labs bundle.
7. `resolutions.json` — M3 `refino-resolution-replay-v1` records + 18 conditional engineering playbooks.
8. `application_dna.json` — M5 `refino-dna-v1` portable technical fingerprint for cross-audit comparison.
9. `coverage.json` — Full rule-level assessment coverage & bounded conformance ledger.

## 4. Known Boundaries & Remaining Limitations

- **Runtime Captures Are Opt-In / Imported:** Static analysis does not invent mounted Widget/Element/RenderObject trees, GPU/Impeller renderer identity, frame timings, CPU samples, or heap retaining paths. Developers can supply validated `refino-widget-tree-v1` / `refino-frame-timing-v1` JSON captures or run explicit `--capture-*` commands.
- **No Unapproved Live Pub.dev Publish:** Version remains `0.1.0-beta.1` pending explicit release approval; `dart pub publish --dry-run` verified with 0 warnings.
