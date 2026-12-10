# refino.

**Engineer Better.** — Dart & Flutter engineering intelligence.

Development alpha `0.1.0-alpha.7.1` (Phase 1 only). Alpha 7 adds bounded resolved semantic indexing, local symbol/reference/call and inheritance graphs, typed lifecycle and async candidates, framework role hints, resolved dependency evidence and recommendation impact enrichment. Revision 1 extends the same Alpha 7 milestone with bounded structured flow, assignment/taint paths, helper summaries, local dispatch candidates and a review of all 124 contracts. See [Extended Semantic Analysis](docs/SEMANTIC_EXTENSION.md) and [Contract Review](docs/SEMANTIC_CONTRACT_REVIEW.md). The original [Semantic Analysis](docs/SEMANTIC_ANALYSIS.md) describes the foundation. This is actual Dart source, not a published or verified binary. All 124 catalog IDs now have bounded evaluation paths: 88 source/configuration/SDK checks (41 retained and 47 added), and 36 normalized external-evidence evaluators. This is route coverage, not complete contract fulfillment. Some source checks are policy-dependent or heuristic; All 36 evidence paths now have bounded local, opt-in public-registry, artifact-normalization or derived inventory routes. This does not mean all 36 are automatically captured. All newly added checks are partial or not assessed, never verified passes. No AI, Python, model, provider, cloud backend, global install or production imports.

## Alpha 6 — Extended evidence intelligence

Default audit reads matching package manifests and snapshot-attested artifacts if present. `--allow-network` enables bounded public pub.dev/OSV requests. Twenty-three artifact kinds are supported via `Refino/evidence/manifest.json`; Refino never starts builds, tests, device sessions or benchmarks automatically. See [Evidence collection](docs/EVIDENCE_COLLECTION.md). Collection status and numeric observations appear in the report; external rule outcomes remain partial or not assessed.

## Alpha 4 — Comprehensive reporting

The standard audit now prepares one shared report view, a 32-section master HTML report (focused views limit domain sections), an expanded PDF with summary bars, inventory and full finding/action details, JSON schema v2 and a Markdown action plan. Module graphs are literal import/export relationships, not semantic call graphs. Locked versions and literal usage come from local evidence; opt-in registry evidence is reported separately. The provisional bounded conformance index explicitly excludes partial/unassessed/candidate-only results; no calibrated application health score. Same-scope previous reports are compared conservatively; disappearing identities are not proof of fixes. See `docs/REPORT_ENGINE.md`.

## Alpha 3 — Recommendation Engine

All 124 rule contracts have inherited solution knowledge, exception handling guidance and validation requirements. Every emitted finding gets review-only advice; supported structural, lifecycle, package, asset, ownership and literal-cycle patterns receive contextual previews. Related naming/placement findings merge into a single proposal. Collision, generated/part-library and overlapping-move safeguards block unsafe previews. Missing or partial evidence produces a separate review task. Effort and unverified root causes are not fabricated. No source edits or executable patches are produced.

The report includes an ordered `recommendations.json` alongside the four existing report formats. Run `dart run refino --fix-preview` or `dart run refino --structure --fix-preview` for a separate read-only preview report. See `docs/RECOMMENDATION_ENGINE.md` for supported behavior and remaining limitations.

## Start with a safe test project (Windows)

1. Extract the ZIP into `E:\Tools\refino_alpha7` (adjust the path to yours).
2. Open PowerShell in that package. Ensure the Dart SDK from your Flutter installation is on PATH.

```powershell
cd E:\Tools\refino_alpha7
dart --version
dart pub get
dart analyze
dart test
```

The environment that authored this source had no Dart or Flutter SDK and no working SDK download access. These are the first required verification commands, not commands already executed. The analyzer is pinned to 7.7.1 (minimum Dart 3.5) as a provisional API target. Current Flutter/test/code-generator constraints may conflict, and newer syntax may be unsupported. Do not bypass dependency resolution using overrides in a production project.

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

No imports or changes to main.dart. `flutter pub add --dev refino` is the intended future pub.dev installation, not a usable release instruction today. The package is explicitly unpublished (`publish_to: none`). Standard audits do not invoke builds/tests/upgrades or external AI. Refino writes local reports only; the host `dart run` command may resolve dependencies before launching the program.

## Full, focused and combined commands

```powershell
dart run refino
dart run refino --structure
dart run refino --architecture --structure --naming
dart run refino --packages --plugins
dart run refino --security
dart run refino --quick
dart run refino --commands
dart run refino --help
```

Every catalog domain is selectable. Missing policy, data or compatible evidence produces partial or not-assessed status, never a false pass. `--deep` is reserved for Phase 2 and rejects execution. Use `--no-open` on headless or sensitive machines. The default embedded analyzer can differ from the installed SDK; its diagnostics are candidates, not guaranteed equivalent to `dart analyze`. If you trust the project and explicitly permit SDK/plugin execution, add `--allow-execution` to invoke the installed SDK analyzer; analyzer plugins can execute code. `--offline` forbids that opt-in. `--skip-sdk` bypasses diagnostic collection and resolved semantic indexing.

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

After a baseline audit, `findings.json` contains the source snapshot digest. Supply `refino_evidence.json` only when you have real, normalized facts for that exact snapshot. The file is excluded from the source digest but rechecked before report publication. See `docs/EVIDENCE.md` for the envelope and per-rule input reference. All imported evidence is untrusted and findings remain candidates. No network requests occur by default. See the Alpha 6 collectors and supported artifact formats in `docs/EVIDENCE_COLLECTION.md`.

## Coverage and limitations

- Parsed AST plus limited literal graph, not a comprehensive resolved symbol graph. Heuristics are candidate findings, not proven defects.
- No automatic runtime/device capture, native execution, business logic proof, or AI. 36 bounded collector/normalizer routes support selected raw or producer-attested artifact inputs and opt-in registry metadata. Specialized descriptors require real capture producers; no live device/VM, signing or semantic export is performed. All 36 retain manual evidence support.
- No full workspace support, advanced analyzer adapter compatibility or calibrated health score. Source limits, unreadable files and symlinks are reported as gaps. Analyzer option parity has not been validated.
- No automatic fixes or package removal. Read-only application inspection; output directories checked for symlinks, staging and snapshot check used; not hardened against adversarial concurrent filesystem modification.
- The full 124-rule specification remains the validation target. Full contract semantics, collectors, evidence adapters and benchmark accuracy are not certified. `docs/IMPLEMENTATION_STATUS.md` lists each contract and its source status.

## Project structure

`bin/` command entry, `lib/src/` catalog, commands, discovery, diagnostics, engines, models and reporting; `knowledge/` original rule catalog; `test/` runnable Dart fixtures; `tool/` maintainer verification; `example/consumer/` local consumer; `docs/` engineering status and technical spike notes.
