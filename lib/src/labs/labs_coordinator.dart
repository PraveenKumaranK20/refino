/// M5 Refino Labs Coordinator — all seven Refino Labs:
/// 1. Proof Lab (flagship — plan generator + safe opt-in isolated executor)
/// 2. Time Machine (6 graph-backed what-if scenarios)
/// 3. Application DNA (versioned technical fingerprint + comparator)
/// 4. Feature Passport (per-feature inventory & honest unknown readiness)
/// 5. Engineering Immunity (policy guardrails dry-run & gate evaluator)
/// 6. Stress Lab (11 resilience sandbox plans tailored to project stack)
/// 7. Improvement ROI (transparent editable impact/effort prioritization)
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../discovery.dart';
import '../intelligence/intelligence_models.dart';
import '../model.dart';
import '../reporting/report_view.dart';

/// Build the complete live data bundle for all 7 Refino Labs from actual
/// project facts, intelligence, and resolution records. Zero fake proofs.
Map<String, dynamic> buildLabsBundle({
  required AuditReport report,
  required ReportView view,
  required Map<String, dynamic> intelligence,
  required Map<String, dynamic> resolutions,
}) {
  final facts = report.reportFacts;
  final ws = view.workspace;
  final sourcePaths = listOf(facts['sourcePaths'])
      .map((e) => e.toString())
      .toList();
  final packages = listOf(facts['packages']).map(objectOf).toList();
  final fileEdges = listOf(facts['localFileEdges']).map(objectOf).toList();
  final reviewRecords = (resolutions['records'] as List? ?? const [])
      .whereType<Map>()
      .where((r) => r['type'] == 'review')
      .map((r) => Map<String, dynamic>.from(r))
      .toList();

  // Reverse import map for Time Machine blast radius.
  final importedBy = <String, Set<String>>{};
  for (final e in fileEdges) {
    final from = e['from']?.toString(), to = e['to']?.toString();
    if (from != null && to != null) {
      importedBy.putIfAbsent(to, () => {}).add(from);
    }
  }

  // 1. Proof Lab Plans (from real review resolutions; zero simulated proofs).
  final proofPlans = [
    for (final rec in reviewRecords.take(30))
      {
        'schema': proofPlanSchemaVersion,
        'resolutionId': rec['id'],
        'rule': rec['rule'],
        'title': rec['title'],
        'path': rec['path'],
        'baselineSnapshot': report.snapshot,
        'status': 'planned_not_executed',
        'isolatedExecutionRequired': true,
        'commands': const ['dart analyze', 'dart test'],
        'safetyGuarantee': 'Requires explicit user opt-in; runs in an isolated temporary copy excluding secrets and symlinks; original source hashes verified unchanged.',
      },
  ];

  // 2. Time Machine — 6 graph-backed what-if scenarios.
  final hotspotFile = ws.tasks.isNotEmpty
      ? ws.tasks.first.path
      : (sourcePaths.isNotEmpty ? sourcePaths.first : '');
  final directImporters = (importedBy[hotspotFile] ?? const <String>{}).toList()
    ..sort();
  final directPkgs = packages
      .where((p) => p['relationship'] == 'direct')
      .toList();
  final samplePkg = directPkgs.isNotEmpty
      ? directPkgs.first['name'].toString()
      : 'none';
  final storageList =
      (intelligence['databaseStorage']?['detectedTechnologies'] as List? ??
      const []);
  final timeMachine = {
    'schema': 'refino-whatif-plan-v1',
    'scenarios': [
      {
        'id': 'remove_file',
        'title': 'Remove or refactor file',
        'target': hotspotFile,
        'directImporters': directImporters,
        'risk': directImporters.isEmpty ? 'low_static' : 'medium_to_high',
        'note': 'Literal import graph only; dynamic/generated/reflection callers not proven.',
      },
      {
        'id': 'remove_package',
        'title': 'Remove direct dependency',
        'target': samplePkg,
        'referencingFiles': directPkgs.isEmpty
            ? 0
            : directPkgs.first['literalImportFiles'],
        'risk': 'review_required',
        'note': 'Verify pubspec.yaml, transitive usage and native plugin registrations before removal.',
      },
      {
        'id': 'upgrade_sdk',
        'title': 'Upgrade Dart / Flutter SDK',
        'target': intelligence['sdkAndYaml']?['dartSdkConstraint'] ?? 'unknown',
        'risk': 'review_required',
        'note': 'Requires isolated `dart pub upgrade --dry-run`, `dart analyze`, and full test suite.',
      },
      {
        'id': 'change_api_model',
        'title': 'Change API / domain model schema',
        'target':
            '${(intelligence['blueprint']?['models'] as List? ?? const []).length} model class(es)',
        'risk': 'medium',
        'note': 'Check JSON serialization (`fromJson`/`toJson`), persistence migrations and tests.',
      },
      {
        'id': 'restructure_architecture',
        'title': 'Restructure module boundaries',
        'target':
            intelligence['architecture']?['layoutCandidate'] ?? 'observed',
        'risk': 'high',
        'note': 'Move files in small batches with import updates verified by analyzer and tests.',
      },
      {
        'id': 'replace_database',
        'title': 'Replace local storage / database',
        'target': storageList.isEmpty
            ? 'No direct DB package declared'
            : storageList.first['technology'],
        'risk': 'high',
        'note': 'Requires explicit data migration, backup/rollback plan, and sanitized fixture tests.',
      },
    ],
  };

  // 3. Application DNA (`refino-dna-v1`).
  final applicationDna = buildApplicationDna(
    report: report,
    view: view,
    intelligence: intelligence,
  );

  // 4. Feature Passport (per-feature real inventory).
  final features = <String, List<String>>{};
  for (final path in sourcePaths) {
    final parts = path.split('/');
    if (parts.length >= 4 && parts[0] == 'lib' && parts[1] == 'features') {
      features.putIfAbsent(parts[2], () => []).add(path);
    }
  }
  final featurePassports = [
    for (final entry
        in (features.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
      {
        'feature': entry.key,
        'fileCount': entry.value.length,
        'files': entry.value,
        'findingCount': report.findings
            .where((f) => entry.value.contains(f.path))
            .length,
        'batchCount': ws.tasks
            .where((t) => entry.value.contains(t.path))
            .length,
        'readiness': 'unknown (business completion and runtime verification not inferred statically)',
      },
  ];

  // 5. Engineering Immunity (`refino-guardrail-draft-v1`).
  final confirmedCrit = view.metrics['confirmedCritical'] as int? ?? 0;
  final immunity = {
    'schema': guardrailSchemaVersion,
    'mode': 'dry_run',
    'policy': {
      'failOnConfirmedSeverity': 'high',
      'changedScopeOnly': false,
      'forbidNewCycles': false,
    },
    'dryRunOutcome': confirmedCrit > 0
        ? 'would_block_confirmed_critical'
        : 'would_pass_confirmed_gate',
    'confirmedCriticalCount': confirmedCrit,
    'note': 'Dry-run only. Enforcement requires explicit CI flags such as `dart run refino --ci --fail-on high`.',
  };

  // 6. Stress Lab (11 safe mock/sandbox resilience scenario plans).
  final hasHttp =
      (intelligence['apiServices']?['httpClients'] as List? ?? const [])
          .isNotEmpty;
  final stressScenarios = [
    for (final s in const [
      (
        'disconnect',
        'Network disconnect / offline transition',
        'Mock offline client & verify graceful UI/retry state.',
      ),
      (
        'http_500',
        'HTTP 500 / server error burst',
        'Return simulated 500s in mock client; verify error handling.',
      ),
      (
        'auth_expiry',
        'Auth token expiry / 401 refresh',
        'Mock 401 response; verify single-flight refresh or safe sign-out.',
      ),
      (
        'invalid_json',
        'Malformed or schema-drifted JSON',
        'Feed unexpected JSON types into parsers; verify no uncaught cast crash.',
      ),
      (
        'migration_failure',
        'Local database migration failure',
        'Test rollback/fallback on corrupted or older schema version in temp dir.',
      ),
      (
        'repeated_submit',
        'Double-tap / repeated form submission',
        'Pump rapid widget taps; verify idempotency or in-flight guard.',
      ),
      (
        'screen_close_async',
        'Route disposed while async call pending',
        'Dispose widget before Future resolves; verify zero setState-after-dispose.',
      ),
      (
        'denied_permission',
        'OS permission denied / permanently denied',
        'Mock denied permission handler; verify non-crashing recovery UI.',
      ),
      (
        'full_storage',
        'Local storage write failure / disk full',
        'Simulate FileSystemException on write; verify safe user feedback.',
      ),
      (
        'native_exception',
        'PlatformChannel MissingPluginException / error',
        'Mock PlatformException on channel; verify Dart fallback.',
      ),
      (
        'app_interruption',
        'App lifecycle pause/resume interruption',
        'Simulate AppLifecycleState.paused/detached; verify resource cleanup.',
      ),
    ])
      {
        'id': s.$1,
        'title': s.$2,
        'plan': s.$3,
        'applicableSignal':
            (s.$1 == 'http_500' ||
                s.$1 == 'auth_expiry' ||
                s.$1 == 'disconnect')
            ? (hasHttp ? 'http_client_detected' : 'verify_if_network_used')
            : 'general_resilience_check',
        'executionMode': 'sandbox_mock_plan_only',
      },
  ];

  // 7. Improvement ROI (transparent, editable ranking derived from real batches).
  final roiItems = [
    for (var i = 0; i < ws.tasks.length; i++)
      {
        'rank': i + 1,
        'taskId': ws.tasks[i].id,
        'rule': ws.tasks[i].rule,
        'area': ws.tasks[i].group,
        'severity': ws.tasks[i].severity,
        'locations': ws.tasks[i].occurrences.length,
        'estimatedImpact': ws.tasks[i].groupOrder <= 3 ? 'high' : 'medium',
        'estimatedEffort': ws.tasks[i].occurrences.length <= 3
            ? 'small'
            : 'medium',
        'editable': true,
      },
  ];

  return {
    'proofLab': {
      'planCount': proofPlans.length,
      'plans': proofPlans,
      'executedProofs': const [],
      'note': 'Proof Lab executes only via explicit opt-in CLI/API in an isolated temporary workspace.',
    },
    'timeMachine': timeMachine,
    'applicationDna': applicationDna,
    'featurePassport': {
      'featureCount': featurePassports.length,
      'features': featurePassports,
    },
    'engineeringImmunity': immunity,
    'stressLab': {
      'schema': 'refino-stress-plan-v1',
      'scenarioCount': stressScenarios.length,
      'scenarios': stressScenarios,
    },
    'improvementRoi': {
      'schema': 'refino-roi-v1',
      'items': roiItems,
      'note': 'Transparent editable priority estimates; no fabricated financial ROI or guaranteed time savings.',
    },
  };
}

/// Build the versioned `refino-dna-v1` technical fingerprint for `application_dna.json`.
Map<String, dynamic> buildApplicationDna({
  required AuditReport report,
  required ReportView view,
  required Map<String, dynamic> intelligence,
}) {
  final facts = report.reportFacts;
  final inv = objectOf(facts['inventory']).isEmpty
      ? report.inventory
      : objectOf(facts['inventory']);
  final pkgs = {
    for (final p in listOf(facts['packages']).map(objectOf))
      if (p['name'] is String)
        p['name'] as String:
            (p['lockedVersion'] ?? p['relationship'] ?? 'unknown').toString(),
  };
  return {
    'schema': dnaSchemaVersion,
    'project': report.project,
    'scope': report.scope,
    'snapshot': report.snapshot,
    'refinoVersion': version,
    'hostDartSdk': report.sdk,
    'createdUtc': report.created.toUtc().toIso8601String(),
    'methodology': {
      'comparisonPolicy': facts['comparisonPolicy'],
      'inventoryComplete': facts['inventoryComplete'],
    },
    'metrics': {
      'sourceFiles': report.sourceCount,
      'physicalDartLines': inv['physicalDartLines'] ?? 0,
      'classes': inv['classes'] ?? 0,
      'methods': inv['methods'] ?? 0,
      'findings': report.findings.length,
      'reviewBatches': view.workspace.tasks.length,
      'observations': view.workspace.observations.length,
      'evaluatedRules':
          objectOf(view.metrics['statusCounts'])['evaluated'] ?? 0,
      'partialRules': objectOf(view.metrics['statusCounts'])['partial'] ?? 0,
      'notAssessedRules':
          objectOf(view.metrics['statusCounts'])['not_assessed'] ?? 0,
    },
    'layoutCandidate': intelligence['architecture']?['layoutCandidate'],
    'packages': pkgs,
    'sourcePaths': listOf(facts['sourcePaths']),
    'ruleStatuses': {for (final o in report.outcomes) o.id: o.status},
  };
}

/// Compare two `refino-dna-v1` snapshots, explicitly surfacing methodology drift.
Map<String, dynamic> compareApplicationDna(
  Map<String, dynamic> baseline,
  Map<String, dynamic> current,
) {
  final drift = <String>[];
  if (baseline['project'] != current['project']) drift.add('project');
  if (baseline['scope'] != current['scope']) drift.add('scope');
  if (baseline['hostDartSdk'] != current['hostDartSdk'])
    drift.add('hostDartSdk');
  if (baseline['refinoVersion'] != current['refinoVersion']) {
    drift.add('refinoVersion');
  }
  if (objectOf(baseline['methodology'])['comparisonPolicy'] !=
      objectOf(current['methodology'])['comparisonPolicy']) {
    drift.add('comparisonPolicy');
  }

  final mBase = objectOf(baseline['metrics']);
  final mCurr = objectOf(current['metrics']);
  final deltas = <String, num>{};
  for (final k in {...mBase.keys, ...mCurr.keys}) {
    final a = mBase[k], b = mCurr[k];
    if (a is num && b is num) deltas[k] = b - a;
  }
  final pBase = objectOf(baseline['packages']);
  final pCurr = objectOf(current['packages']);
  return {
    'comparable': drift.isEmpty,
    'methodologyDrift': drift,
    'metricDeltas': deltas,
    'packagesAdded': pCurr.keys.where((k) => !pBase.containsKey(k)).toList()
      ..sort(),
    'packagesRemoved': pBase.keys.where((k) => !pCurr.containsKey(k)).toList()
      ..sort(),
    'packagesChanged': [
      for (final k in pCurr.keys)
        if (pBase.containsKey(k) && pBase[k] != pCurr[k])
          {'package': k, 'before': pBase[k], 'after': pCurr[k]},
    ],
  };
}

/// Flagship Proof Lab opt-in isolated execution protocol (Section 10).
///
/// Copies [projectRoot] into a fresh system temp directory (skipping `.git`,
/// `Refino/`, `build/`, symlinks, and sensitive dotfiles like `.env`),
/// runs allowlisted `dart analyze` (and optional `dart test`) before and after
/// applying bounded relative [fileReplacements], verifies original project
/// snapshot digest is 100% unchanged, and deletes the temporary copy in `finally`.
Future<Map<String, dynamic>> executeProofPlan({
  required String projectRoot,
  required String resolutionId,
  required String expectedBaselineSnapshot,
  required Map<String, String> fileReplacements,
  required bool explicitlyAuthorized,
  bool runTests = false,
}) async {
  if (!explicitlyAuthorized) {
    throw StateError(
      'Proof Lab execution requires explicit user authorization.',
    );
  }
  final beforeSnap = discover(projectRoot);
  if (beforeSnap.digest != expectedBaselineSnapshot) {
    throw StateError(
      'Stale baseline snapshot: current project digest does not match proof plan.',
    );
  }
  // Validate all replacement paths stay strictly within projectRoot.
  for (final rel in fileReplacements.keys) {
    if (p.isAbsolute(rel) ||
        rel.contains('..') ||
        rel.contains('\\') ||
        rel.startsWith('.git') ||
        rel.startsWith('Refino/')) {
      throw ArgumentError('Unsafe patch target path: $rel');
    }
  }

  final isolated = Directory.systemTemp.createTempSync('refino-proof-lab-');
  try {
    _copySafeTree(Directory(projectRoot), isolated);

    Future<Map<String, dynamic>> runCheck(List<String> args) async {
      final res = await Process.run(
        Platform.resolvedExecutable,
        args,
        workingDirectory: isolated.path,
        runInShell: false,
      ).timeout(const Duration(minutes: 2));
      return {
        'command': 'dart ${args.join(' ')}',
        'exitCode': res.exitCode,
        'outputHash': sha256
            .convert(utf8.encode('${res.stdout}\n${res.stderr}'))
            .toString(),
      };
    }

    final beforeAnalyze = await runCheck(['analyze']);
    final beforeTest = runTests ? await runCheck(['test']) : null;

    // Apply bounded replacements ONLY inside isolated copy.
    for (final entry in fileReplacements.entries) {
      final target = File(p.join(isolated.path, entry.key));
      if (!target.parent.existsSync())
        target.parent.createSync(recursive: true);
      target.writeAsStringSync(entry.value, flush: true);
    }

    final afterAnalyze = await runCheck(['analyze']);
    final afterTest = runTests ? await runCheck(['test']) : null;

    // Verify original working tree was never modified.
    final verifyOrig = discover(projectRoot);
    final originalUnchanged = verifyOrig.digest == beforeSnap.digest;
    if (!originalUnchanged) {
      throw StateError(
        'Original workspace hash changed unexpectedly during proof run.',
      );
    }

    return {
      'schema': proofResultSchemaVersion,
      'resolutionId': resolutionId,
      'baselineSnapshot': beforeSnap.digest,
      'independentlyVerified': true,
      'originalSourceUnchanged': originalUnchanged,
      'patchedFiles': fileReplacements.keys.toList()..sort(),
      'before': {
        'analyze': beforeAnalyze,
        if (beforeTest != null) 'test': beforeTest,
      },
      'after': {
        'analyze': afterAnalyze,
        if (afterTest != null) 'test': afterTest,
      },
      'analyzeImprovedOrClean': (afterAnalyze['exitCode'] as int) == 0,
      'testsPassed': afterTest == null
          ? null
          : (afterTest['exitCode'] as int) == 0,
      'note': 'Executed in an isolated temporary directory; original project source was verified unchanged and temporary copy was removed.',
    };
  } finally {
    if (isolated.existsSync()) {
      isolated.deleteSync(recursive: true);
    }
  }
}

void _copySafeTree(Directory src, Directory dst) {
  const skipDirs = {'.git', 'Refino', 'build', '.gradle', 'Pods'};
  const skipFiles = {
    '.env',
    '.env.local',
    'google-services.json',
    'GoogleService-Info.plist',
    'key.properties',
  };
  for (final entity in src.listSync(followLinks: false)) {
    final name = p.basename(entity.path);
    final type = FileSystemEntity.typeSync(entity.path, followLinks: false);
    if (type == FileSystemEntityType.link) continue; // Never follow symlinks.
    if (type == FileSystemEntityType.directory) {
      if (skipDirs.contains(name)) continue;
      final sub = Directory(p.join(dst.path, name))
        ..createSync(recursive: true);
      _copySafeTree(Directory(entity.path), sub);
    } else if (type == FileSystemEntityType.file) {
      if (skipFiles.contains(name) ||
          name.endsWith('.jks') ||
          name.endsWith('.p12') ||
          name.endsWith('.pem')) {
        continue;
      }
      final f = File(entity.path);
      if (f.lengthSync() > 16 * 1024 * 1024) continue;
      f.copySync(p.join(dst.path, name));
    }
  }
}
