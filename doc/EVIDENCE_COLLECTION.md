# Refino — Evidence Intelligence / Alpha 6

**Version:** 0.1.0-alpha.6 · Phase 1 · source implementation, SDK verification pending.

## Objective

Extend the 36 normalized evidence evaluators introduced in Alpha 2 with automatic collection/normalization of selected real evidence. Preserve all 124 engineering rule IDs and the single-command standard audit. No AI, additional runtime language, model or cloud backend. Collection is not proof of correctness; the existing external evaluators remain partial or not assessed, never confirmed-only CI gate findings.

## Developer workflow

```powershell
dart run refino
# Explicit opt-in for public package version/advisory metadata:
dart run refino --allow-network
# Focused example:
dart run refino --packages --allow-network
# Keep everything local:
dart run refino --offline
```

Default execution discovers matching local package manifests and looks for an optional `Refino/evidence/manifest.json`. No test runner, build, VM-service session, Git command, package upgrade, or native tool is launched by these collectors. `--allow-execution` remains limited to the preexisting host analyzer operation. `--allow-network` does not imply `--allow-execution` and cannot combine with `--offline`.

Only hosted lock entries explicitly pointing to `https://pub.dev` or `https://pub.dartlang.org` are sent to the public endpoints. GET `https://pub.dev/api/packages/<name>` retrieves releases for direct dependencies with simple version constraints. POST `https://api.osv.dev/v1/query` sends a locked public package name, ecosystem `Pub` and version. No source, project name, local path, token or private registry URL is sent. Requests are fixed-host HTTPS with normal certificate verification, no redirects, direct connection (no configured proxy), max 60 queries, 30-second shared deadline, six-second per-request deadline and 8 MiB response cap. The collector does not fetch package archives or install anything. Pagination, malformed replies, private sources and unavailable connections are not interpreted as clean results. A successful OSV no-match means only that the exact query returned no active advisory at that time; it is not a security guarantee. The exact-version response is not expanded into an invented affected range. No dependency solver, Flutter SDK compatibility or migration guarantee is provided.

## Collector coverage (36 of 36 bounded routes)

| Rule | Input / collector | Required context and limitation |
| --- | --- | --- |
| E01-02 | package_config root and local pubspec | Name/version match; project-local or public hosted cache only; not package authenticity |
| E04-01 | pub.dev listing | Direct version constraint, host Dart SDK and non-retracted stable releases; no solver |
| E04-02 | pub.dev listing | Newer out-of-range major; no migration or solver guarantee |
| E05-01 | OSV exact-version lookup | Public locked version; no-match is not a clean security scan |
| E05-02 | CycloneDX JSON | Exact Pub PURL, locked version, single SPDX expression or ID and configured license policy |
| E06-01 | local plugin pubspec | Direct platform declarations only; skips federated/unsupported metadata; explicit target policy |
| E08-02 | paired Android manifest XML | Numeric minSdkVersion on each effective variant manifest; capture context attested |
| E09-02 | paired iOS XML plist | `MinimumOSVersion` on both effective artifacts; not binary plist or CocoaPods solver |
| D07-01 | Flutter timeline summary | Attested mode and production benchmark intent |
| F07-02 | Flutter timeline summary | Raster microseconds converted to milliseconds; attested refresh rate/profile or release mode |
| P03-02 | Flutter timeline summary | UI microseconds converted to milliseconds; same context |
| P01-01 | VM-service CpuSamples JSON | Inclusive count deduplicates stack recursion; exclusive uses producer ticks; one capture, no cross-isolate aggregation |
| P02-02 | VM MemoryUsage checkpoints | Post-GC heap usage trend proxy only; comparable workload, cleanup and GC explicitly attested |
| P05-02 | APK/AAB/IPA bytes | Extension, size and SHA-256; variant/ABI/release status attested, not signature verification |
| P06-01 | LCOV DA records | Deduplicated executable lines in known project paths and configured scope; not full test quality |
| P06-02 | Dart test JSON reporter | Completed test events, late errors, skipped/hidden exclusions; requires configured suite |
| P08-02 | Git tracked NUL-delimited output | Project-relative captured output; requires configured report-tracking policy |

### Additional routes (Alpha 6)

| Rule | Artifact kind | Collection boundary |
| --- | --- | --- |
| D07-02 | flutter-sdk-version | Flutter version machine JSON; build SDK association must be attested |
| D08-01 | vm-disposed-retaining-paths | Multiple VM retaining-path responses for same disposed identity/session after GC; not independent leak proof |
| F01-02 | resolved-deprecations | Producer-resolved diagnostic export with source range and Flutter library URI; no local semantic resolver added |
| F05-02 | scenario-test-json | Exact named failing test and actual RenderFlex overflow signature |
| F07-01 | renderer-trace-descriptor | Explicit capture renderer/format descriptor; not arbitrary trace decoding |
| F08-02 | hit-region-bounds | Attested effective hit-region rectangle in logical coordinates |
| E03-02 | multi-package-contexts | Multiple package config v2 exports with producer-canonical absolute roots; compare hashed library roots |
| Q02-02 | rendered-color-samples | Composited foreground/background sRGB samples, not static theme guesses |
| Q03-02 | scenario-test-json | Named responsive assertions and viewport/text scaling context |
| Q04-02 | scenario-test-json | Named semantics/accessibility assertions |
| Q05-02 | scenario-test-json | Union of mapped passing deep-link tests |
| Q07-02 | migration-registrations | Version edges with matching source hashes; no database execution |
| Q09-02 | scenario-test-json | Union of mapped passing offline tests |
| P04-02 | power-samples-csv | Sampled watts integrated over elapsed seconds, comparable workload attested |
| P07-01 | apk-signing-log | APK paired with captured apksigner verbose result and exit code; Android only |
| P07-02 | effective-release-config | Effective release JSON at an explicitly selected key path; host only |
| P09-01 | scenario-test-json | Union of mapped passing crash reporting scenarios |
| P09-02 | derived manifest inventory | Artifact kinds with at least one successfully normalized observation; not proof of release approval |
| P10-01 | audit-report-series | Same-version/scope/SDK/policy, distinct snapshots, current snapshot included, confirmed fully evaluated source finding identity verified |

**Coverage is now 36/36 at the route-registration level.** This includes 5 local/registry routes, 30 artifact-backed routes and 1 derived inventory route. There are 23 accepted manifest artifact kinds. All remain bounded, externally supplied evidence is not independently authenticated, and there is no automatic app launch, live VM attachment, accessibility capture, signing command execution, semantic analyzer export, or hardware energy collection. Specialized capture descriptors are explicit Refino formats, not native exports. All 36 can still use the manual normalized interface in EVIDENCE.md. Missing evidence remains not assessed. The 88 source/configuration paths are unchanged.

## Local manifest and evidence safety

1. Configure applicable policy values in `refino.yaml` first (see `refino.example.yaml`). Resolve packages using your normal development workflow.
2. Run the standard audit and retain the `project` and `snapshot` fields in `findings.json` **before collecting** evidence. Keep source, dependency lock/configuration and policy unchanged during collection. The digest covers inventoried source/config content and entries, not every binary or workspace package; it is not full build provenance.
3. Capture actual artifacts with approved tools. Copy the outputs into `Refino/evidence/`. `Refino/` is excluded from discovery, so copying inputs here does not change the snapshot. If tooling creates new non-excluded project files, recheck the digest and recapture if necessary. Never attach a new snapshot to old evidence just to pass validation.
4. Compute SHA-256 for each copied file (Windows: `(Get-FileHash .\Refino\evidence\coverage.info -Algorithm SHA256).Hash.ToLowerInvariant()`). Record real observed UTC times and metadata, then create `Refino/evidence/manifest.json` from the template below. On subsequent runs, Refino automatically reads all selected formats whose manifest matches.
5. Run `dart run refino` again. View collection events, normalized observations (before policy validation), rule outcomes and evidence tasks in the report.

The manifest must be a regular non-linked file within the project, <=512 KiB, schema 1, current project/snapshot, with recent ISO timestamps including timezone (7 days, +5 minute clock tolerance). Up to 100 entries, up to 16 MiB per text artifact and 1 GiB total bytes; binary release artifacts up to 1 GiB. Relative slash-separated paths cannot contain traversal, drive prefixes, backslashes, or symlink components. Each file hash is verified and collected local inputs are rehashed before publication. These checks are not cryptographic attestation of producer identity or proof of actual workload; use trusted capture workflows and avoid concurrent edits. Data held in a local package cache is only read when it is within the project or the configured/default Pub cache for a public hosted lock entry; arbitrary external paths and linked roots are skipped. Package-cache scan limited to 500 names and 512 KiB per pubspec.

### Minimal manifest template (placeholders, NOT actual evidence)

```json
{
  "schemaVersion": 1,
  "project": "YOUR_PACKAGE_NAME",
  "snapshot": "COPY_PRE_CAPTURE_FINDINGS_SNAPSHOT",
  "observedAt": "ACTUAL_ISO_UTC_TIMESTAMP",
  "artifacts": [
    {
      "kind": "lcov",
      "path": "coverage.info",
      "sha256": "ACTUAL_64_CHARACTER_LOWERCASE_SHA256",
      "observedAt": "ACTUAL_CAPTURE_ISO_UTC_TIMESTAMP",
      "metadata": {
        "scenario": "unit tests",
        "target": "android",
        "coverageScope": "lib"
      }
    }
  ]
}
```

Every artifact needs `kind`, `path`, `sha256`, `observedAt`, and `metadata`. Paired native/signing inputs also require `dependencyPath` and `dependencySha256` at artifact-entry level. Do not include absolute paths, access tokens, session URLs or raw private profiler data in shared reports.

## Supported artifact formats and metadata

| kind | File | metadata keys |
| --- | --- | --- |
| `lcov` | LCOV text with SF/DA/end_of_record | scenario, target, coverageScope (`lib`, `bin`, `test`) |
| `dart-test-json` | newline-delimited test protocol 0.1.x with start/testStart/testDone/done | suite (matches required_test_suites) |
| `flutter-timeline-summary` | Flutter driver's JSON summary with `frame_build_times`, `frame_rasterizer_times` (microseconds) | scenario, target, mode, refreshHz (actual display), optional productionBenchmark (bool) |
| `vm-cpu-samples` | direct VM-service `CpuSamples` JSON response, not arbitrary DevTools export | scenario, target, mode (profile/release), metric (inclusive/exclusive) |
| `vm-heap-checkpoints` | JSON array of at least three actual VM-service `MemoryUsage` responses | scenario, target, mode, comparableWorkload=true, postCleanup=true, gcObserved=true, only when true |
| `release-artifact` | actual APK, AAB or IPA | scenario, target (android/ios), mode=release, abi, artifactKind (apk/aab/ipa) |
| `android-min-sdk` | paired effective manifest XML documents containing numeric minSdkVersion | scenario, target=android, effectiveConfig=true |
| `ios-minimum-os` | paired effective XML Info.plist with MinimumOSVersion | scenario, target=ios, effectiveConfig=true |
| `cyclonedx-json` | CycloneDX 1.4–1.7 JSON top-level components | `{}`; explicit Pub PURL and single license expression/ID required |
| `git-tracked-z` | binary-safe UTF-8 output of `git ls-files -z` relative to project | projectRelative=true |

### Alpha 6 capture contracts

Use the existing manifest envelope and real SHA-256 values for every file. The following JSON shapes show fields only; values are illustrative, not real measurements. Each capture producer must maintain the original source snapshot. `scenario` and `target` are required manifest metadata wherever stated; `mode` is profile/release for profiling. A descriptor asserts capture context rather than proving it. Keep these inputs private.

| kind | Artifact contents | Required metadata |
| --- | --- | --- |
| `flutter-sdk-version` | JSON from `flutter --version --machine`, `dartSdkVersion` exact semantic version | scenario, target, artifactBuildSdk=true (only if captured for that build) |
| `vm-disposed-retaining-paths` | JSON array of at least two `{sequence, session, objectId, disposed, postGc, response}` records, response is original VM `RetainingPath` or `Collected` Sentinel; sequence strictly increasing, same session/object ID, complete path length | scenario, target, mode |
| `resolved-deprecations` | JSON array of `{file, offset, length, code, targetLibraryUri, resolution: "resolved"}`; UTF-16 offsets into current source, only exact deprecation codes and Flutter package library URI | `{}` |
| `scenario-test-json` | Completed Dart test reporter NDJSON with full test names; no arbitrary test names inferred | scenario, target, scenarios mapping; viewportWidth/viewportHeight for overflow; viewportWidth/textScale/responsiveAssertion for responsive; accessibilityAssertion for accessibility |
| `renderer-trace-descriptor` | `{schemaVersion:1, renderer, format}` from producer-known trace capture context | scenario, target |
| `hit-region-bounds` | `{coordinateSpace:"logical_px", measurement:"effective-hit-region", bounds:{left,top,right,bottom}}` from actual hit region capture | scenario, target |
| `multi-package-contexts` | JSON array of at least two `{context, canonicalRoots:true, config}` objects, config is package_config v2 with canonical absolute file rootUri and relative packageUri for every package | `{}` |
| `rendered-color-samples` | `{colorSpace:"sRGB", composited:true, largeText, foreground:[r,g,b], background:[r,g,b]}` integers 0–255 from effective rendered colors | scenario, target |
| `migration-registrations` | `{adapter, fromVersion, toVersion, registrations:[{from,to,source,sourceSha256}]}` derived from real adapter migration registration exports | `{}` |
| `power-samples-csv` | Header `elapsed_seconds,watts`, >=2 numeric rows, start zero, strictly increasing time, maximum 10-second interval, nonnegative watts. Derived trapezoidal device energy, not app-specific attribution. | scenario, target, mode, comparableWorkload=true |
| `apk-signing-log` | Output of `apksigner verify --verbose app.apk`, paired with the same APK via dependencyPath and dependencySha256. Exact `Verifies`/`DOES NOT VERIFY` plus exit code. Other outputs rejected. | target=android, flavor, tool=apksigner, operation=verify, verbose=true, exitCode (actual process exit code) |
| `effective-release-config` | JSON of actual effective release configuration; URL parsed only at declared key path, no URL fetched | variant, effectiveRelease=true, keyPath (array of JSON object keys) |
| `audit-report-series` | JSON array of 2–100 actual Refino `findings.json` reports; same schema/version/scope/SDK/comparison policy, distinct source snapshots including current, matching method and recomputed finding fingerprints; external rules excluded | `{}` |

**P09-02** has no dedicated input file. For the release evidence inventory, Refino derives `currentValidatedArtifacts` from accepted manifest artifact kinds producing observations. Configure `engineering.required_release_evidence` using exact artifact kind strings, e.g. `dart-test-json`, `apk-signing-log`, `release-artifact`. Artifact presence does not establish success or release readiness. Rejected/missing artifacts do not count. This is an inventory only; policy-specific correctness is evaluated separately.

#### Scenario mapping example (metadata only)

```json
{
  "scenario": "login-small-screen",
  "target": "android",
  "viewportWidth": 320,
  "viewportHeight": 640,
  "textScale": 1.5,
  "responsiveAssertion": "overflow",
  "accessibilityAssertion": "semantics",
  "scenarios": {
    "F05-02": {"login-small": "Login small viewport"},
    "Q03-02": {"login-small": "Login small viewport"},
    "Q04-02": {"login-semantics": "Login accessibility semantics"},
    "Q05-02": {"open-loan": "Deep link opens loan"},
    "Q09-02": {"offline-retry": "Offline retry works"},
    "P09-01": {"crash-event": "Crash event captured"}
  }
}
```

Use actual full reporter names, including group prefixes; the example names are not supplied tests. Only unique completed, visible, non-skipped successful test results count. Duplicate names in one capture are ambiguous. Late errors disqualify a pass. Passing scenario IDs are unioned across accepted inputs; a passing run does not prove all runs succeeded or all product requirements are met. The three required scenario lists in policy are coverage expectations, not a proof of failure. Failed assertion records are emitted for named responsive/accessibility cases. Overflow records require an actual matching error signature and do not echo arbitrary log text.

For audit history, first run a same-scope audit on each source state and retain the actual generated JSON; include an already completed audit of the current snapshot in the imported array, then rerun. Different snapshots alone do not establish elapsed time or severity trends; current artifact capture time and original report identities remain separate. This route does not autonomously search history. For signing, iOS code-sign verification and AAB-specific verification remain unsupported by the new raw importer; use the existing normalized interface with actual trusted verification output. A zero exit code alone is not accepted. For VM retaining paths, a collected sentinel suppresses the repeated-retention candidate; no positive safety assertion is emitted. SDK, diagnostic, hit region, color, migration and trace descriptors are producer-attested and must not be synthesized from guesses.

Examples of **user-run** collection (not executed by Refino): `flutter test --coverage` (LCOV), `dart test --reporter json` (capture stdout as UTF-8 NDJSON), Flutter integration profiling guide (timeline summary), `git ls-files -z` (preserve NUL bytes), platform build outputs, VM Service export and SBOM generator. Windows PowerShell 5 redirection may change encodings or binary NUL contents; use a binary-safe capture workflow for Git and UTF-8 for JSON. A completed report, successful command or file extension alone does not establish evidence validity. CPU sample share is not CPU utilization; heap usage after GC is not leak proof. No arbitrary native binary parser or application instrumentation is added to the production app.

## Report and execution semantics

- `findings.json` schema v2 gains `reportFacts.evidenceCollection`: configured network state, supported collector IDs, record counts, bounded event ledger, and derived numeric observations. HTML coverage section and PDF display the same collection information; Markdown adds collection event summaries.
- Events: collected, partial, skipped or error. These describe input collection, not rule pass/fail. Derived observations can precede policy validation. Numeric summary and ledger are capped at 2,000 rows and 500 events respectively; event omissions are counted. Record cap 1,000 per rule. Raw traces, raw responses, package root URIs, and source content are not emitted in the ledger.
- Valid collected and valid manually imported evidence are evaluated together, bounded to 1,000 records per rule (collected first). An invalid manual bundle does not discard independent valid collected records. Evidence findings remain candidates. Missing policy or stale/invalid facts stay not assessed. Partial outcomes are not credited as successful checks.
- `--ci` returns exit 2 for collector errors; optional skipped inputs alone do not force failure. `--fail-on` continues to gate confirmed findings only. Historical comparison excludes external evidence and includes the network opt-in in policy fingerprint.
- Alpha 6 does not modify application source or write producer artifacts; outputs remain in Refino reports/history. Keep Refino/ and manual evidence files out of Git when confidential.

## Research references used for these adapters

- Pub repository specification: https://dart.googlesource.com/pub.git/+/c7d67a5b3e74ba4d5c7bdd35fb24c1c197bf8d0a/doc/repository-spec-v2.md
- OSV exact version query: https://google.github.io/osv.dev/post-v1-query/
- OSV schema, Pub ecosystem: https://ossf.github.io/osv-schema/
- Dart test JSON protocol: https://github.com/dart-lang/test/blob/master/pkgs/test/doc/json_reporter.md
- Flutter integration performance recipe: https://docs.flutter.dev/cookbook/testing/integration/profiling
- VM CpuSamples: https://pub.dev/documentation/vm_service/latest/vm_service/CpuSamples-class.html
- VM ProfileFunction: https://pub.dev/documentation/vm_service/latest/vm_service/ProfileFunction-class.html
- CycloneDX JSON format: https://cyclonedx.org/docs/1.7/json/
- Git tracked-file output: https://git-scm.com/docs/git-ls-files
- VM service retaining paths: https://api.flutter.dev/flutter/vm_service/VmService/getRetainingPath.html
- Flutter machine version field: https://flutter.googlesource.com/mirrors/flutter.git/+/refs/heads/roll-2025-05-23/dev/tools/create_api_docs.dart
- Package config v2: https://github.com/dart-lang/language/blob/main/accepted/2.8/language-versioning/package-config-file-v2.md
- APK signing verify help: https://android.googlesource.com/platform/tools/apksig/+/936ee9e5ed43fcf7b44cbd5edd9509bf7974b1f4/src/apksigner/java/com/android/apksigner/help_verify.txt

## Verification gate

Run `dart pub get`, `dart analyze`, `dart test`, then the example consumer. Test fixtures are synthetic and are not actual profiler results. Live registry requests, real artifact exports across SDK versions, native toolchains, Windows paths, memory use, PDF/HTML rendering, and all prior engineering behavior require verification on installed SDKs. Do not publish or describe Alpha 6 as production-ready until these gates are passed.
