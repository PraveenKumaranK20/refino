# Refino — Normalized evidence protocol (Alpha 6)

Alpha 6 adds bounded collectors for all 36 rule IDs (bounded inputs; not autonomous capture). This document describes the still-supported manual normalized interface. For raw artifact imports and network opt-in, see [EVIDENCE_COLLECTION.md](EVIDENCE_COLLECTION.md).

## Purpose and limits

Refino remains local-first and does not run an app, a device benchmark, a build, a test suite, a package registry request, a native compiler, or a Git command by default. Explicit --allow-network enables bounded public registry and advisory collection. The 36 external-evidence evaluation paths accept *normalized facts*, not raw DevTools traces, heap snapshots, pub.dev feeds, LCOV, Gradle/CocoaPods output or native test logs. Selected raw artifact collectors now exist through the separate Alpha 6 import interface; independent producer authentication remains future work. Do not generate fictional measurements or use the synthetic examples below as real application evidence.

## Workflow

1. Set only applicable policy values in optional `refino.yaml` under `engineering` (sample `refino.example.yaml`). Set policies before the baseline audit.
2. Run `dart run refino`. Read `project` and `snapshot` from `Refino/reports/full_audit/findings.json`.
3. Collect actual evidence using approved tools outside Refino, normalize it into the envelope below, and put `refino_evidence.json` at the audited project's root. Do not include secrets. The tool reads only a regular non-linked file, up to 8 MiB.
4. Run the same full command or an applicable focused command. A source change, policy change, package config change or input inventory change invalidates the previous digest. Recollect evidence when needed.

The evidence file is excluded from the source fingerprint to avoid circular identity. It is captured once and rechecked before publishing. The envelope must match schema version 1, package name and snapshot exactly. `observedAt` must be a parseable timestamp no more than seven days old or five minutes in the future. Registry and advisory records additionally require their own `observedAt`. Each rule accepts 1–1000 records. Each record must contain nonempty `provenance` (describe real tool, target, collection context and artifact). Fields are checked for type, range and rule-specific prerequisites; invalid records are rejected. Authenticity is not independently verified. A valid record that produces no finding remains `partial`, not a pass; missing/stale/invalid records are `not_assessed`. Findings are candidates and never trigger a confirmed-only CI gate. Keep the bundle and reports out of version control if confidential.

Example (synthetic — not usable until real snapshot, timestamps and measured facts are supplied):

```json
{
  "schemaVersion": 1,
  "project": "my_app",
  "snapshot": "COPY_ACTUAL_REPORT_SNAPSHOT",
  "observedAt": "REPLACE_WITH_ACTUAL_ISO_TIMESTAMP",
  "records": {
    "P03-02": [
      {
        "provenance": "Describe actual profiler/export and recorded scenario",
        "scenario": "scrolling fixture",
        "target": "android",
        "mode": "profile",
        "refreshHz": 60,
        "uiMs": [10.0, 20.0, 11.0]
      }
    ]
  }
}
```

For runtime records, `scenario`, `target` and where applicable `mode` identify the workload; measured performance paths accept profile/release modes only. `path` is optional and must match an inventoried project path to appear as a source location. Unknown policy or incompatible units are not assessed. Policy values are illustrative only; select appropriate project/platform thresholds.

## Rule input reference

The following are synthetic positive fixture shapes for the 36 new evidence evaluators. Keys in the policy column belong under `engineering` in `refino.yaml`. In every real record, add a nonempty `provenance`. `$NOW` and `$SNAPSHOT` are documentation placeholders only; replace with real values. See `test/fixtures/evidence_cases.json` for positive and negative fixtures and `lib/src/extended_evidence.dart` for the exact evaluator semantics. Dependency rules also require actual matching manifest/lock/config facts where indicated by their catalog contract.

### D07-01 — Inappropriate profiling build mode

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "debug",
  "productionBenchmark": true
}
```

### D07-02 — Runtime artifact SDK mismatch

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "artifactSdk": "3.4.0"
}
```

Policy example:

```json
{
  "engineering": {
    "supported_artifact_sdks": [
      "3.5.0"
    ]
  }
}
```

### D08-01 — Retained disposed-state candidate

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "identityMatched": true,
  "cleanupObserved": true,
  "gcObserved": true,
  "retainingPathPresent": true,
  "retainedDisposedStateCounts": [
    2,
    2
  ]
}
```

### F01-02 — Flutter deprecated framework usage

Record fields (synthetic):

```json
{
  "libraryUri": "package:flutter/widgets.dart",
  "diagnosticCode": "deprecated_member_use",
  "path": "lib/demo.dart",
  "resolvedTarget": true
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### F05-02 — Observed layout overflow

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "viewportWidth": 320,
  "viewportHeight": 640,
  "diagnostic": "A RenderFlex overflowed by 10 pixels"
}
```

### F07-01 — Unsupported rendering artifact

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "backend": "unknown",
  "traceSchema": "1"
}
```

Policy example:

```json
{
  "engineering": {
    "supported_trace_formats": [
      "impeller:1"
    ]
  }
}
```

### F07-02 — Raster frame budget breach

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "refreshHz": 60,
  "rasterMs": [
    10,
    20
  ]
}
```

### F08-02 — Gesture target below policy threshold

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "unit": "logical_px",
  "hitWidth": 30,
  "hitHeight": 60
}
```

Policy example:

```json
{
  "engineering": {
    "touch_target_minimum": {
      "android": 48
    }
  }
}
```

### E01-02 — Declared/resolved dependency inventory gap

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "identityVerified": true,
  "resolvedVersion": "2.0.0"
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E03-02 — Same library from multiple source roots

Record fields (synthetic):

```json
{
  "libraryIdentity": "test",
  "identityVerified": true,
  "canonicalRoots": [
    "/root/a",
    "/root/b"
  ]
}
```

### E04-01 — Newer compatible-range release available

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "observedAt": "$NOW",
  "releases": [
    {
      "version": "1.2.0",
      "retracted": false,
      "sdkConstraint": ">=3.5.0 <4.0.0"
    }
  ]
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E04-02 — Major migration opportunity

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "observedAt": "$NOW",
  "releases": [
    {
      "version": "2.0.0",
      "retracted": false,
      "sdkConstraint": ">=3.5.0 <4.0.0"
    }
  ]
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E05-01 — Version matches published advisory

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "observedAt": "$NOW",
  "ecosystem": "pub",
  "advisoryId": "fixture",
  "affectedRange": ">=1.0.0 <2.0.0",
  "active": true
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E05-02 — Dependency license policy conflict

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "version": "1.0.0",
  "licenseExpression": "MIT AND GPL-3.0-only"
}
```

Policy example:

```json
{
  "engineering": {
    "allowed_licenses": [
      "MIT"
    ]
  }
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E06-01 — Plugin target declaration absent

Record fields (synthetic):

```json
{
  "package": "sample_dep",
  "metadataComplete": true,
  "implementedPlatforms": [
    "android"
  ],
  "fallbackPlatforms": []
}
```

Policy example:

```json
{
  "engineering": {
    "target_platforms": [
      "android",
      "ios"
    ]
  }
}
```

Also requires supporting project configuration/lock/package evidence; see matching fixture and rule.

### E08-02 — Android min SDK requirement conflict

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "effectiveConfig": true,
  "appMinSdk": 21,
  "dependencyMinSdk": 24
}
```

### E09-02 — iOS deployment target conflict

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "ios",
  "effectiveConfig": true,
  "appDeploymentTarget": "12.0",
  "dependencyDeploymentTarget": "14.0"
}
```

### Q02-02 — Measured contrast below policy

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "compositedColors": true,
  "foregroundRgb": "#aaaaaa",
  "backgroundRgb": "#ffffff",
  "largeText": false
}
```

Policy example:

```json
{
  "engineering": {
    "contrast_normal_min": 4.5,
    "contrast_large_min": 3
  }
}
```

### Q03-02 — Responsive scenario failure

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "assertionType": "overflow",
  "viewportWidth": 320,
  "textScale": 1,
  "status": "failed"
}
```

### Q04-02 — Semantics accessibility test failure

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "assertionType": "semantics",
  "status": "failed"
}
```

### Q05-02 — Deep-link target missing test evidence

Record fields (synthetic):

```json
{
  "passingScenarios": []
}
```

Policy example:

```json
{
  "engineering": {
    "required_deep_link_scenarios": [
      "required"
    ]
  }
}
```

### Q09-02 — Offline recovery policy evidence gap

Record fields (synthetic):

```json
{
  "passingScenarios": []
}
```

Policy example:

```json
{
  "engineering": {
    "required_offline_scenarios": [
      "required"
    ]
  }
}
```

### P09-01 — Production crash reporting evidence gap

Record fields (synthetic):

```json
{
  "passingScenarios": []
}
```

Policy example:

```json
{
  "engineering": {
    "required_crash_reporting_scenarios": [
      "required"
    ]
  }
}
```

### Q07-02 — Storage schema migration evidence gap

Record fields (synthetic):

```json
{
  "adapter": "sqlite",
  "previousSchemaVersion": 1,
  "currentSchemaVersion": 3,
  "migrationEdges": [
    {
      "from": 1,
      "to": 2
    }
  ]
}
```

### P01-01 — Measured CPU hotspot

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "symbol": "fixture",
  "totalSamples": 100,
  "symbolSamples": 80,
  "durationSeconds": 10,
  "metric": "inclusive"
}
```

Policy example:

```json
{
  "engineering": {
    "cpu_sample_share_max": 0.5
  }
}
```

### P02-02 — Retained heap growth trend

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "comparableWorkload": true,
  "postCleanup": true,
  "gcObserved": true,
  "retainedBytes": [
    100,
    200,
    400
  ]
}
```

Policy example:

```json
{
  "engineering": {
    "retained_heap_growth_bytes_max": 150
  }
}
```

### P03-02 — Measured UI frame budget breach

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "refreshHz": 60,
  "uiMs": [
    20,
    21
  ]
}
```

### P04-02 — Measured energy budget exceedance

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "profile",
  "comparableWorkload": true,
  "unit": "joules",
  "durationSeconds": 60,
  "energy": 110
}
```

Policy example:

```json
{
  "engineering": {
    "energy_scenario_seconds": 60,
    "energy_joules_max": 100
  }
}
```

### P05-02 — Build artifact size exceeds budget

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "mode": "release",
  "abi": "arm64",
  "artifactKind": "apk",
  "bytes": 1000
}
```

Policy example:

```json
{
  "engineering": {
    "artifact_size_budgets": {
      "android:arm64:apk": 500
    }
  }
}
```

### P06-01 — Coverage threshold miss

Record fields (synthetic):

```json
{
  "scenario": "fixture",
  "target": "android",
  "coverageScope": "lib",
  "instrumentedLines": 100,
  "coveredLines": 50
}
```

Policy example:

```json
{
  "engineering": {
    "coverage_scope": "lib",
    "coverage_min_fraction": 0.8
  }
}
```

### P06-02 — Required test suite failure

Record fields (synthetic):

```json
{
  "suite": "unit",
  "failedTests": 1,
  "executedTests": 10
}
```

Policy example:

```json
{
  "engineering": {
    "required_test_suites": [
      "unit"
    ]
  }
}
```

### P07-01 — Release signing evidence absent

Record fields (synthetic):

```json
{
  "target": "android",
  "flavor": "production",
  "signatureVerified": false
}
```

Policy example:

```json
{
  "engineering": {
    "required_signed_variants": [
      "android:production"
    ]
  }
}
```

### P07-02 — Flavor environment endpoint mismatch

Record fields (synthetic):

```json
{
  "variant": "production",
  "effectiveEndpointHost": "test.example"
}
```

Policy example:

```json
{
  "engineering": {
    "release_allowed_hosts": {
      "production": [
        "prod.example"
      ]
    }
  }
}
```

### P08-02 — Sensitive report tracking candidate

Record fields (synthetic):

```json
{
  "trackedPaths": [
    "Refino/reports/full_audit/index.html"
  ]
}
```

Policy example:

```json
{
  "engineering": {
    "forbid_tracked_refino_reports": true
  }
}
```

### P09-02 — Required release evidence missing

Record fields (synthetic):

```json
{
  "currentValidatedArtifacts": []
}
```

Policy example:

```json
{
  "engineering": {
    "required_release_evidence": [
      "signing",
      "tests"
    ]
  }
}
```

### P10-01 — Repeated unresolved confirmed findings

Record fields (synthetic):

```json
{
  "fingerprint": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "ruleId": "D09-01",
  "audits": [
    {
      "ruleVersion": "1",
      "policyDigest": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      "fingerprint": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "ruleId": "D09-01",
      "confirmed": true,
      "snapshot": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
    },
    {
      "ruleVersion": "1",
      "policyDigest": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      "fingerprint": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      "ruleId": "D09-01",
      "confirmed": true,
      "snapshot": "$SNAPSHOT"
    }
  ]
}
```

Policy example:

```json
{
  "engineering": {
    "repeated_findings_min_audits": 2
  }
}
```

