<p align="center">
  <img src="assets/branding/refino_logo.png" alt="Refino — Engineer Better." width="320" />
</p>

# Refino

**Engineer Better.** — Standalone, deterministic Dart & Flutter engineering intelligence platform.

Beta `0.1.0-beta.1` (Phase 1 only — SDK-verified on Dart `3.13.3` / Flutter `3.47.4`, zero AI dependencies).

Refino unifies single-pass resolved Dart Analyzer 14.x semantic indexing, 124 catalog engineering rule contracts (53 semantically enhanced Dart/Flutter routes, structural Kotlin/Java/Swift/Obj-C native channel analysis, and 36 bounded external-evidence routes across 23 artifact kinds), 124 recommendation entries, opt-in authorized runtime/VM Service capture (`--capture-*`), Pub workspace support, formal expiring suppressions, snapshot-safe local analysis caching, Git `--changed` reverse-import closure auditing, and offline 4-format reporting (HTML, PDF, JSON schema v2, Markdown). No AI, Python, Node.js, cloud backend, global activation, or source modification is required.

## Beta 2 — Complete Engineering Intelligence & Frozen v2.5 Workspace

Refino now embeds the complete offline **v2.5 Master Engineering Review Workspace** dynamically parameterized for any Dart or Flutter project (zero hardcoded project data, strict offline CSP `connect-src 'none'`, safe script-tag JSON embedding):

- **Application & Platform Intelligence (`intelligence.json`):** Architecture & design pattern signals, SDK/YAML/assets/fonts, client-side API & HTTP clients, Database & Storage inventory, passive read-only Git & CI/CD workflows, Android/iOS/Web/Desktop + native channel metadata, Application Blueprint, code complexity hotspots, test registrations, 12 quality attributes, and evidence-backed strengths.
- **Universal Resolution Intelligence (`resolutions.json`):** Live `ResolutionEngine` combining the 124-rule solution registry, contextual rule guidance, 18 conditional playbooks, rollback guidance, and redacted read-only source excerpts.
- **Widget Tree & Flutter/Dart Engine:** Static AST widget class inventory and `build()` construction edges (`sourceOnly: true`) paired with strict `refino-widget-tree-v1` and `refino-frame-timing-v1` runtime import validators.
- **All 7 Refino Labs (`application_dna.json`, `--proof-plan`):** Proof Lab (plan generation + opt-in isolated executor verifying original source stays untouched), Time Machine, Application DNA (+ snapshot comparator), Feature Passport, Engineering Immunity, Stress Lab (11 resilience plans), and Improvement ROI.
- **Beta 2 Focus Flags:** `--git`, `--database`, `--widget-tree`, `--runtime`, `--platforms`, `--ci-cd`, `--labs`, and `--proof-plan`. See `doc/BETA2_IMPLEMENTATION_STATUS.md` and `doc/BETA2_VERIFICATION.md`.

## Alpha 6 — Extended evidence intelligence

Default audit reads matching package manifests and snapshot-attested artifacts if present. `--allow-network` enables bounded public pub.dev/OSV requests. Twenty-three artifact kinds are supported via `Refino/evidence/manifest.json`; Refino never starts builds, tests, device sessions or benchmarks automatically. See [Evidence collection](doc/EVIDENCE_COLLECTION.md). Collection status and numeric observations appear in the report; external rule outcomes remain partial or not assessed.

## Alpha 4 — Comprehensive reporting

The standard audit now prepares one shared report view, a 32-section master HTML report (focused views limit domain sections), an expanded PDF with summary bars, inventory and full finding/action details, JSON schema v2 and a Markdown action plan. Module graphs are literal import/export relationships, not semantic call graphs. Locked versions and literal usage come from local evidence; opt-in registry evidence is reported separately. The provisional bounded conformance index explicitly excludes partial/unassessed/candidate-only results; no calibrated application health score. Same-scope previous reports are compared conservatively; disappearing identities are not proof of fixes. See `doc/REPORT_ENGINE.md`.

## Alpha 3 — Recommendation Engine

All 124 rule contracts have inherited solution knowledge, exception handling guidance and validation requirements. Every emitted finding gets review-only advice; supported structural, lifecycle, package, asset, ownership and literal-cycle patterns receive contextual previews. Related naming/placement findings merge into a single proposal. Collision, generated/part-library and overlapping-move safeguards block unsafe previews. Missing or partial evidence produces a separate review task. Effort and unverified root causes are not fabricated. No source edits or executable patches are produced.

The report includes an ordered `recommendations.json` alongside the four existing report formats. Run `dart run refino --fix-preview` or `dart run refino --structure --fix-preview` for a separate read-only preview report. See `doc/RECOMMENDATION_ENGINE.md` for supported behavior and remaining limitations.

## Quick verification (Dart 3.13+ / Flutter 3.47+)

```bash
dart --version
dart pub get
dart analyze
dart test
bash tool/verify.sh
```

`0.1.0-beta.1` targets `analyzer ^14.0.0` (modern Element2/Fragment API, minimum Dart SDK `^3.13.0`), `pdf ^3.13.1`, and `xml ^7.0.0` with zero `dependency_overrides`. See `doc/VERIFICATION.md` for full local SDK verification, scale benchmarks (50 / 300 / 1,000 files), and real Flutter consumer validation records.

## Test through the actual consumer workflow

```powershell
cd E:\Tools\refino_alpha7\example\consumer
dart pub get
dart run refino --no-open
dart run refino --architecture --structure --naming --no-open
```

The example intentionally has a bad filename, mismatched class name and missing declared asset. Its purpose is to exercise the pipeline, not to demonstrate production app quality. For automated verification use `tool/verify.ps1` or `bash tool/verify.sh` from the package root. Neither script is required at runtime.

## Add to your Flutter project locally

Once the smoke tests pass, add the local package to an existing Flutter project's `pubspec.yaml`:

```yaml
dev_dependencies:
  refino:
    path: E:/Tools/refino_alpha7
```

Keep the existing dev dependencies; do not create a second dev_dependencies key. Then from your Flutter app root:

```powershell
flutter pub get
dart run refino
```

No imports or changes to `main.dart`. Once published to pub.dev, install with `flutter pub add --dev refino` (or `dart pub add --dev refino`). Standard audits do not invoke builds/tests/upgrades or external AI. Refino writes local reports only; the host `dart run` command may resolve dependencies before launching the program.

## Full, focused, utility and capture commands

```bash
dart run refino
dart run refino --structure
dart run refino --architecture --structure --naming
dart run refino --packages --plugins
dart run refino --security
dart run refino --quick
dart run refino --changed --baseline HEAD
dart run refino --rename-preview
dart run refino --report
dart run refino --compare
dart run refino --validate
dart run refino --evidence
dart run refino --commands
dart run refino --help
```

Opt-in authorized capture flags (`--capture-git`, `--capture-flutter-sdk`, `--capture-devices`, `--capture-tests`, `--capture-coverage`, `--capture-vm-uri <ws>`) remain strictly off unless explicitly passed by the developer.

Every catalog domain is selectable. Missing policy, data or compatible evidence produces partial or not-assessed status, never a false pass. `--deep`, `--configure`, and `--status` remain reserved for Phase 2 and reject execution. Use `--no-open` on headless or sensitive machines. Local analysis results are cached snapshot-safely under `Refino/cache/` (bypass with `--no-cache`) and guarded by an exclusive per-scope lock file. Use `--use-system-proxy` alongside `--allow-network` in corporate proxy environments, and `--verbose` for sanitized diagnostic error details.

## Reports

```
Refino/
  COMMANDS.md
  reports/
    full_audit/
      index.html
      full_audit.pdf
      findings.json
      improvement_plan.md
      recommendations.json
    architecture__naming__structure/
      index.html
      architecture__naming__structure.pdf
      findings.json
      improvement_plan.md
      recommendations.json
  history/
```

The HTML report is local and self-contained with search, severity and classification filters, rule ledger and command reference. JSON contains canonical coverage, evidence and findings. PDF uses standard fonts (non-ASCII approximated; JSON/HTML retain Unicode). The report does not include raw source snippets or raw diagnostic messages; file paths and symbol/dependency names can still be confidential. Add `Refino/` to your project's .gitignore manually if appropriate. The tool never changes Git or source files.

## Optional policies

Copy `refino.example.yaml` to the audited project's root as `refino.yaml` only if you want explicit folder, architecture, complexity, localization, package review or native contract policies. No config required. No default forced architecture or complexity threshold.

## Optional evidence

After a baseline audit, `findings.json` contains the source snapshot digest. Supply `refino_evidence.json` only when you have real, normalized facts for that exact snapshot. The file is excluded from the source digest but rechecked before report publication. See `doc/EVIDENCE.md` for the envelope and per-rule input reference. All imported evidence is untrusted and findings remain candidates. No network requests occur by default. See the Alpha 6 collectors and supported artifact formats in `doc/EVIDENCE_COLLECTION.md`.

## Coverage and limitations

- All 124 catalog contracts have bounded evaluation paths: 53 semantically enhanced Dart/Flutter routes (`knowledge/semantic_routes.json`, `0` remaining `further_semantic_work` items in `knowledge/semantic_review.json`), structural brace-balanced Kotlin/Java/Swift/Obj-C native channel analysis (`E06-02`, `E07-02`), configuration/SDK routes, and 36 bounded external-evidence routes (23 artifact kinds). Bounded static and semantic heuristics remain review candidates, not mathematical whole-program proof.
- No automatic runtime/device capture, native execution, business logic proof, or AI. Opt-in `--capture-*` flags execute only when explicitly requested and record loopback-only, token-redacted, SHA-256-verified evidence under `Refino/evidence/`.
- Pub workspace roots (`workspace:` / `resolution: workspace`) and formal expiring `suppressions:` in `refino.yaml` are supported; suppressed findings are reported visibly and never receive pass credit in `boundedConformance`. No calibrated application health score is emitted (`healthScore: null`).
- No automatic source edits, package removals, or Git mutations. Output directories and cache/lock paths reject symlinks; HTML escapes all untrusted strings and enforces a strict offline CSP; PDF detailed sections cap at 400 items with an explicit truncation notice pointing to `findings.json`/`index.html`.
- Licensed under the MIT License (`LICENSE`). Configured for pub.dev publication (`refino` verified available via `https://pub.dev/api/packages/refino`, `dart pub publish --dry-run` passes with 0 errors and 0 warnings). See `doc/VERIFICATION.md` for measured SDK verification and benchmark evidence.

## Project structure

`bin/` command entry, `lib/src/` catalog, commands, discovery, diagnostics, engines, models and reporting; `knowledge/` original rule catalog; `test/` runnable Dart fixtures; `tool/` maintainer verification; `example/consumer/` local consumer; `doc/` engineering status and verification records; `.github/workflows/ci.yml` cross-platform Linux/macOS/Windows CI.

## Engineering workspace

- [Documentation index](doc/DOCUMENTATION_INDEX.md) and [maintainer runbook](doc/GITHUB_MAINTAINER_RUNBOOK.md)
- [Issues](https://github.com/PraveenKumaranK20/refino/issues) and [Refino Engineering project](https://github.com/users/PraveenKumaranK20/projects/2)
- [Actions and verification](https://github.com/PraveenKumaranK20/refino/actions)
- [Release readiness](doc/RELEASE_PROCESS.md) and [security policy](SECURITY.md)
- [Discussions](https://github.com/PraveenKumaranK20/refino/discussions) for questions and ideas; use private reporting for vulnerabilities.
