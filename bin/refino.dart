import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'package:refino/src/capture/runtime_capture.dart';
import 'package:refino/src/catalog.dart';
import 'package:refino/src/commands.dart';
import 'package:refino/src/discovery.dart';
import 'package:refino/src/engines.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/framework/widget_tree_analyzer.dart';
import 'package:refino/src/intelligence/application_intelligence.dart';
import 'package:refino/src/labs/labs_coordinator.dart';
import 'package:refino/src/model.dart';
import 'package:refino/src/recommendations/recommendation_engine.dart';
import 'package:refino/src/recommendations/recommendation_model.dart';
import 'package:refino/src/recommendations/resolution_engine.dart';
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/comparison.dart';
import 'package:refino/src/reporting/project_facts.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:refino/src/reporting/v25_adapter.dart';
import 'package:refino/src/runtime/engine_intelligence.dart';
import 'package:refino/src/semantic/semantic_engine.dart';
import 'package:refino/src/storage/cache_and_lock.dart';

Future<void> main(List<String> args) async {
  stdout.done.catchError((_) {});
  var verbose = args.contains('--verbose');
  ScopeLock? lock;
  StreamSubscription<ProcessSignal>? sigintSub;
  try {
    final plan = parseArgs(args);
    verbose = plan.verbose;
    switch (plan.info) {
      case 'help':
        stdout.write(commandReference());
        return;
      case 'version':
        stdout.writeln('Refino $version');
        return;
      case 'commands':
        final root = locateRoot(plan.project);
        writeCommands(root);
        stdout.writeln('Refino/COMMANDS.md written.');
        return;
      case 'rules':
        for (final r in catalog) {
          final id = r['id'] as String;
          stdout.writeln(
            '$id | ${extendedEvidenceIds.contains(id)
                ? 'collector-assisted evidence evaluator'
                : semanticIds.contains(id)
                ? 'semantically resolved check'
                : implementedIds.contains(id)
                ? 'bounded source/configuration check'
                : 'planned'} | ${r['title']}',
          );
        }
        return;
      case 'doctor':
        stdout.writeln(
          'Refino $version | Dart ${Platform.version.split(' ').first} | ${Platform.operatingSystem}',
        );
        final s = discover(plan.project);
        stdout.writeln(
          'Project ${s.name} | Flutter ${s.flutter} | package_config ${s.packageConfigPresent} | inventory complete ${s.complete}',
        );
        for (final l in s.limitations) stdout.writeln(l);
        return;
      case 'evidence':
        _runEvidenceInfo(plan);
        return;
      case 'validate':
        _runValidate(plan);
        return;
      case 'compare':
        _runCompare(plan);
        return;
      case 'report':
        _runReportSummary(plan);
        return;
      case 'open-report':
        await _runOpenReport(plan);
        return;
    }

    final root = locateRoot(plan.project);
    lock = ScopeLock.acquire(root, plan.scope);
    if (!Platform.isWindows) {
      sigintSub = ProcessSignal.sigint.watch().listen((_) {
        lock?.release();
        exit(130);
      });
    }

    final sdkVersion = Platform.version.split(' ').first;
    stdout.writeln('Refino $version | Standard audit | ${plan.scope}');
    final s = discover(plan.project);
    stdout.writeln(
      'Discovered ${s.units.length} Dart files; ${plan.selected.length} selected catalog contracts.',
    );

    final captureOptions = CaptureOptions(
      git: plan.flags.contains('capture-git'),
      flutterSdk: plan.flags.contains('capture-flutter-sdk'),
      devices: plan.flags.contains('capture-devices'),
      tests: plan.flags.contains('capture-tests'),
      coverage: plan.flags.contains('capture-coverage'),
      vmServiceUri: plan.captureVmUri,
    );
    CaptureSummary? captureResult;
    if (captureOptions.anyEnabled) {
      stdout.writeln(
        'Running explicitly authorized runtime/tool evidence capture...',
      );
      captureResult = await runAuthorizedCapture(s, captureOptions);
      stdout.writeln(
        'Capture complete: ${captureResult.artifactsAdded.length} artifacts recorded; ${captureResult.events.length} events.',
      );
    }

    final collected = await collectEvidence(
      s,
      plan.selected,
      allowNetwork: plan.allowNetwork,
      useSystemProxy: plan.useSystemProxy,
    );
    stdout.writeln(
      'Evidence collection: ${collected.records.length} rules with collected records; ${collected.events.length} collection events.',
    );

    Set<String>? changedSet;
    if (plan.changed) {
      changedSet = await changedFilesClosure(
        s,
        baseline: plan.baseline ?? 'HEAD',
      );
      stdout.writeln(
        'Changed-file closure (${plan.baseline ?? 'HEAD'}): ${changedSet.length} affected paths.',
      );
    }

    final cacheKey = computeCacheKey(
      s,
      plan,
      sdk: sdkVersion,
      evidenceDigest: collected.evidenceDigest(),
    );
    final cached = plan.useCache && !plan.changed && !captureOptions.anyEnabled
        ? readOutcomeCache(s.root, cacheKey)
        : null;

    List<RuleOutcome> outcomes;
    Map<String, dynamic> semanticJson;
    String semanticDetail;
    RecommendationPlan recommendations;
    SemanticScan? semanticScanObj;

    if (cached != null) {
      outcomes = cached.outcomes;
      semanticJson = cached.semanticAnalysis;
      semanticDetail =
          semanticJson['detail']?.toString() ??
          'Restored from snapshot-safe local cache.';
      recommendations = cached.recommendations;
      stdout.writeln(
        'Cache hit (snapshot ${s.digest.substring(0, 12)}): reused verified analysis and recommendations.',
      );
    } else {
      final semantic = await scanSemantics(
        s,
        enabled:
            !plan.skipSdk &&
            !plan.flags.contains('quick') &&
            (plan.domain.isEmpty ||
                plan.selected.any(semanticIds.contains) ||
                plan.domain.any(
                  const {
                    'architecture',
                    'structure',
                    'naming',
                    'unused',
                    'packages',
                  }.contains,
                ) ||
                plan.flags.contains('fix-preview')),
      );
      semanticScanObj = semantic;
      stdout.writeln(
        'Semantic analysis: ${semantic.resolvedPaths.length}/${s.units.length} units resolved; ${semantic.status}.',
      );
      outcomes = await evaluate(
        s,
        plan.selected,
        semanticScan: semantic,
        collectedEvidence: collected.records,
        allowExecution: plan.allowExecution,
        skipDiagnostics: plan.skipSdk || plan.flags.contains('quick'),
      );
      if (changedSet != null) {
        outcomes = _filterOutcomesToChanged(outcomes, changedSet);
      }
      recommendations = recommend(s, outcomes, semantic: semantic);
      semanticJson = semantic.toJson();
      semanticDetail = semantic.detail;
      if (plan.useCache && !plan.changed && !captureOptions.anyEnabled) {
        writeOutcomeCache(
          s.root,
          cacheKey,
          outcomes: outcomes,
          semanticAnalysis: semanticJson,
          recommendations: recommendations,
        );
      }
    }

    stdout.writeln(
      'Recommendation plan: ${recommendations.actions.length} actions; ${recommendations.evidenceTasks.length} evidence review tasks.',
    );

    final limitations = [
      ...s.limitations,
      if (changedSet != null)
        'Scoped --changed audit against "${plan.baseline ?? 'HEAD'}": findings filtered to ${changedSet.length} changed/reverse-imported path(s).',
      'No AI. ${plan.allowNetwork ? 'Opt-in public registry queries enabled.' : 'No network calls made by Refino.'} No application source modifications.',
      'Pinned embedded analyzer may differ from the host SDK. ${captureOptions.anyEnabled ? 'Explicitly authorized --capture-* commands ran before collection.' : 'No runtime/device, native build or test execution initiated by evidence collectors.'} Producer attestations and imported facts are not independently authenticated.',
      '$semanticDetail Local symbol and call targets are not complete runtime relationships.',
      'Sensitive values omitted; internal project paths and dependency names remain confidential.',
    ];

    final baseFacts = <String, dynamic>{
      ...collectReportFacts(s, plan),
      'evidenceCollection': collected.summary(),
      'semanticAnalysis': semanticJson,
      if (captureResult != null) 'authorizedCapture': captureResult.toJson(),
      if (changedSet != null)
        'changedScope': {
          'baseline': plan.baseline ?? 'HEAD',
          'affectedPathCount': changedSet.length,
        },
      'cacheUsed': cached != null,
    };

    // Beta 2 M2/M4 intelligence collectors (strictly read-only on consumer source).
    final intelligence = await collectApplicationIntelligence(
      s,
      semantic: semanticScanObj,
      recommendations: recommendations,
      reportFacts: baseFacts,
    );
    final widgetTree = analyzeSourceWidgetTree(s);
    final engineRuntime = collectEngineIntelligence(
      s,
      evidenceCollection: collected.summary(),
    );

    final created = DateTime.now();
    final inventoryMap = <String, dynamic>{
      'projectType': s.flutter ? 'Flutter' : 'Dart',
      'sourceFiles': s.units.length,
      'handwrittenParsedFiles': s.source.length,
      'inventoryComplete': s.complete,
      'declaredDependencies': s.deps.keys.toList()..sort(),
      'devDependencies': s.devDeps.keys.toList()..sort(),
      'localPackageConfig': s.packageConfigPresent,
      'normalizedEvidenceSupplied': s.files.containsKey(evidenceFile),
      'androidDirectory': s.directories.contains('android'),
      'iosDirectory': s.directories.contains('ios'),
    };

    final draftReport = AuditReport(
      reportFacts: {
        ...baseFacts,
        'intelligence': intelligence,
        'widgetTree': widgetTree,
        'engineRuntime': engineRuntime,
      },
      recommendations: recommendations,
      project: s.name,
      scope: plan.scope,
      sdk: sdkVersion,
      snapshot: s.digest,
      created: created,
      sourceCount: s.units.length,
      limitations: limitations,
      outcomes: outcomes,
      inventory: inventoryMap,
    );
    final draftView = ReportView(draftReport);
    final draftAuditPayload = buildV25AuditPayload(draftReport, draftView);

    // Beta 2 M3/M5 live resolution engine (with redacted local source spans) & 7 Labs.
    final liveResolutions = buildLiveResolutionBundle(
      draftAuditPayload,
      snapshot: s,
    );
    final labsBundle = buildLabsBundle(
      report: draftReport,
      view: draftView,
      intelligence: intelligence,
      resolutions: liveResolutions,
    );

    final report = AuditReport(
      reportFacts: {
        ...baseFacts,
        'intelligence': intelligence,
        'widgetTree': widgetTree,
        'engineRuntime': engineRuntime,
        'resolutions': liveResolutions,
        'labs': labsBundle,
      },
      recommendations: recommendations,
      project: s.name,
      scope: plan.scope,
      sdk: sdkVersion,
      snapshot: s.digest,
      created: created,
      sourceCount: s.units.length,
      limitations: limitations,
      outcomes: outcomes,
      inventory: inventoryMap,
    );
    final path = await publishReport(
      s.root,
      report,
      unchanged: () {
        final latest = discover(s.root);
        return latest.digest == s.digest &&
            latest.files[evidenceFile] == s.files[evidenceFile] &&
            collected.unchanged();
      },
    );
    if (plan.flags.contains('proof-plan')) {
      final proofDir = safeDirectory(
        p.join(
          safeDirectory(
            p.join(safeDirectory(p.join(s.root, 'Refino')).path, 'labs'),
          ).path,
          'proofs',
        ),
      );
      final plans = (labsBundle['proofLab']?['plans'] as List? ?? const []);
      const enc = JsonEncoder.withIndent('  ');
      for (final raw in plans) {
        if (raw is Map && raw['resolutionId'] is String) {
          final safeId = (raw['resolutionId'] as String).replaceAll(
            RegExp(r'[^A-Za-z0-9_-]'),
            '_',
          );
          File(p.join(proofDir.path, '$safeId.json'))
              .writeAsStringSync(enc.convert(raw), flush: true);
        }
      }
      stdout.writeln(
        'Exported ${plans.length} read-only Proof Lab plan(s) to ${proofDir.path}.',
      );
    }
    final counts = report.toJson()['coverage'];
    stdout.writeln('Findings: ${report.findings.length} | Coverage: $counts');
    stdout.writeln('Report: $path');
    if (plan.ci &&
        (outcomes.any((o) => o.status == 'error') || collected.hasErrors))
      exitCode = 2;
    else if (plan.failOn != null &&
        report.findings.any(
          (f) =>
              f.kind == 'confirmed' &&
              (severities[f.severity] ?? 0) >= severities[plan.failOn]!,
        ))
      exitCode = 1;
    if (plan.open && stdout.hasTerminal) {
      await tryOpen(path);
    }
  } on CommandError catch (e) {
    stderr.writeln('Refino: ${e.message}');
    exitCode = 2;
  } on StateError catch (e) {
    stderr.writeln('Refino: ${e.message}');
    exitCode = 2;
  } on FileSystemException catch (e) {
    if (e.osError?.errorCode == 32) {
      // Downstream pipe closed (e.g. `dart run refino --rules | head`).
      return;
    }
    stderr.writeln(
      'Refino could not finish the audit. Check project permissions, YAML, SDK compatibility and output paths. No success claimed.',
    );
    if (verbose) {
      stderr.writeln('Detail (${e.runtimeType}): ${e.message}');
    }
    exitCode = 2;
  } catch (e) {
    stderr.writeln(
      'Refino could not finish the audit. Check project permissions, YAML, SDK compatibility and output paths. No success claimed.',
    );
    if (verbose) {
      final safeMsg = e
          .toString()
          .replaceAll(RegExp(r'[\r\n]+'), ' ')
          .replaceAll(
            RegExp(r'([?&](token|auth|key)=)[^&\s]+'),
            r'$1<redacted>',
          );
      stderr.writeln('Detail (${e.runtimeType}): $safeMsg');
    }
    exitCode = 2;
  } finally {
    await sigintSub?.cancel();
    lock?.release();
  }
}

List<RuleOutcome> _filterOutcomesToChanged(
  List<RuleOutcome> outcomes,
  Set<String> changedPaths,
) {
  return [
    for (final o in outcomes)
      RuleOutcome(
        o.id,
        o.status == 'evaluated' ? 'partial' : o.status,
        '${o.detail} [Scoped to ${changedPaths.length} changed/reverse-imported path(s).]',
        [
          for (final f in o.findings)
            if (changedPaths.contains(f.path)) f,
        ],
        [
          for (final sf in o.suppressed)
            if (changedPaths.contains(sf.finding.path)) sf,
        ],
      ),
  ];
}

void _runEvidenceInfo(RunPlan plan) {
  final s = discover(plan.project);
  final manifestPath = p.join(s.root, 'Refino', 'evidence', 'manifest.json');
  final type = FileSystemEntity.typeSync(manifestPath, followLinks: false);
  if (type == FileSystemEntityType.notFound) {
    stdout.writeln('No Refino/evidence/manifest.json found for ${s.name}.');
    stdout.writeln('Current snapshot digest: ${s.digest}');
    return;
  }
  if (type != FileSystemEntityType.file) {
    throw StateError('Unsafe manifest path: expected regular file.');
  }
  final m = jsonDecode(File(manifestPath).readAsStringSync()) as Map;
  final matches = m['snapshot'] == s.digest;
  final artifacts = (m['artifacts'] as List? ?? const []);
  stdout.writeln(
    'Evidence manifest for ${s.name} | schema ${m['schemaVersion']} | snapshot match: $matches',
  );
  stdout.writeln(
    'Observed UTC: ${m['observedAt']} | Artifacts: ${artifacts.length}',
  );
  for (final raw in artifacts) {
    if (raw is Map) {
      stdout.writeln(
        '- ${raw['kind']} | ${raw['path']} | sha256=${(raw['sha256'] ?? '').toString().substring(0, 12)}...',
      );
    }
  }
}

void _runValidate(RunPlan plan) {
  final s = discover(plan.project);
  var ok = true;
  // 1. Validate refino.yaml if present.
  final cfgText = s.files['refino.yaml'];
  if (cfgText != null) {
    try {
      final parsed = loadYaml(cfgText);
      if (parsed != null && parsed is! YamlMap) {
        stderr.writeln('FAIL: refino.yaml root must be a YAML mapping.');
        ok = false;
      } else {
        stdout.writeln('OK: refino.yaml parsed.');
      }
    } catch (_) {
      stderr.writeln('FAIL: refino.yaml is invalid YAML.');
      ok = false;
    }
  } else {
    stdout.writeln('INFO: No refino.yaml present (defaults apply).');
  }
  // 2. Validate Refino/evidence/manifest.json and artifact SHA-256 hashes.
  final evBase = p.join(s.root, 'Refino', 'evidence');
  final manifestPath = p.join(evBase, 'manifest.json');
  if (FileSystemEntity.typeSync(manifestPath, followLinks: false) ==
      FileSystemEntityType.file) {
    try {
      final m = jsonDecode(File(manifestPath).readAsStringSync()) as Map;
      if (m['schemaVersion'] != 1 || m['project'] != s.name) {
        stderr.writeln('FAIL: evidence manifest schema or project mismatch.');
        ok = false;
      } else {
        final items = (m['artifacts'] as List? ?? const []);
        var verified = 0;
        for (final raw in items) {
          final item = raw as Map;
          final rel = item['path'] as String;
          final expected = item['sha256'] as String;
          if (p.isAbsolute(rel) || rel.contains('..')) {
            stderr.writeln('FAIL: unsafe artifact path $rel');
            ok = false;
            continue;
          }
          final f = File(p.join(evBase, rel));
          if (FileSystemEntity.typeSync(f.path, followLinks: false) !=
              FileSystemEntityType.file) {
            stderr.writeln('FAIL: missing or non-regular artifact $rel');
            ok = false;
            continue;
          }
          final actual = sha256.convert(f.readAsBytesSync()).toString();
          if (actual != expected) {
            stderr.writeln('FAIL: SHA-256 mismatch for $rel');
            ok = false;
          } else {
            verified++;
          }
        }
        stdout.writeln(
          'Evidence manifest checked: $verified/${items.length} artifacts SHA-256 verified (snapshot match: ${m['snapshot'] == s.digest}).',
        );
      }
    } catch (_) {
      stderr.writeln('FAIL: Refino/evidence/manifest.json is malformed.');
      ok = false;
    }
  } else {
    stdout.writeln('INFO: No Refino/evidence/manifest.json present.');
  }
  // 3. Validate latest stored full_audit findings.json if present.
  final reportPath = p.join(
    s.root,
    'Refino',
    'reports',
    'full_audit',
    'findings.json',
  );
  if (FileSystemEntity.typeSync(reportPath, followLinks: false) ==
      FileSystemEntityType.file) {
    try {
      final data = jsonDecode(File(reportPath).readAsStringSync()) as Map;
      if (data['schemaVersion'] != schemaVersion ||
          data['outcomes'] is! List ||
          data['findings'] is! List) {
        stderr.writeln('FAIL: full_audit/findings.json schema mismatch.');
        ok = false;
      } else {
        stdout.writeln(
          'OK: Refino/reports/full_audit/findings.json valid (${(data['findings'] as List).length} findings).',
        );
      }
    } catch (_) {
      stderr.writeln(
        'FAIL: Refino/reports/full_audit/findings.json malformed.',
      );
      ok = false;
    }
  }
  if (!ok) exitCode = 2;
}

void _runCompare(RunPlan plan) {
  final root = locateRoot(plan.project);
  final currentDir = p.join(root, 'Refino', 'reports', 'full_audit');
  final current = readBaseline(currentDir);
  if (current == null) {
    throw StateError(
      'No stored report at Refino/reports/full_audit/findings.json. Run an audit first.',
    );
  }
  Map<String, dynamic>? before;
  if (plan.baseline != null) {
    final target = plan.baseline!;
    final type = FileSystemEntity.typeSync(target, followLinks: false);
    if (type == FileSystemEntityType.directory) {
      before = readBaseline(target);
    } else if (type == FileSystemEntityType.file) {
      final raw = jsonDecode(File(target).readAsStringSync());
      if (raw is Map) before = Map<String, dynamic>.from(raw);
    }
  } else {
    final historyDir = Directory(p.join(root, 'Refino', 'history'));
    if (historyDir.existsSync()) {
      final candidates =
          historyDir
              .listSync(followLinks: false)
              .whereType<Directory>()
              .where((d) => p.basename(d.path).startsWith('full_audit-'))
              .toList()
            ..sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
      if (candidates.isNotEmpty) before = readBaseline(candidates.first.path);
    }
  }
  if (before == null) {
    stdout.writeln(
      'Comparison: no_baseline (no readable history or --baseline report found).',
    );
    return;
  }
  final curKeys = <String, int>{};
  for (final raw in (current['findings'] as List? ?? const [])) {
    final k = (raw as Map)['findingKey'] as String?;
    if (k != null) curKeys.update(k, (v) => v + 1, ifAbsent: () => 1);
  }
  final oldKeys = <String, int>{};
  for (final raw in (before['findings'] as List? ?? const [])) {
    final k = (raw as Map)['findingKey'] as String?;
    if (k != null) oldKeys.update(k, (v) => v + 1, ifAbsent: () => 1);
  }
  var added = 0, absent = 0, unchanged = 0;
  for (final k in {...curKeys.keys, ...oldKeys.keys}) {
    final a = oldKeys[k] ?? 0, b = curKeys[k] ?? 0, common = a < b ? a : b;
    unchanged += common;
    added += b - common;
    absent += a - common;
  }
  stdout.writeln(
    'Comparison (${before['createdUtc']} -> ${current['createdUtc']}):',
  );
  stdout.writeln(
    'New: $added | No longer observed: $absent | Unchanged: $unchanged',
  );
}

void _runReportSummary(RunPlan plan) {
  final root = locateRoot(plan.project);
  final currentDir = p.join(root, 'Refino', 'reports', 'full_audit');
  final data = readBaseline(currentDir);
  if (data == null) {
    throw StateError(
      'No stored report at Refino/reports/full_audit/findings.json. Run `dart run refino` first.',
    );
  }
  stdout.writeln(
    'Stored report: ${data['project']} | ${data['scope']} | ${data['refinoVersion']} | ${data['createdUtc']}',
  );
  stdout.writeln(
    'Findings: ${(data['findings'] as List).length} | Coverage: ${data['coverage']}',
  );
  stdout.writeln('HTML: ${p.join(currentDir, 'index.html')}');
}

Future<void> _runOpenReport(RunPlan plan) async {
  final root = locateRoot(plan.project);
  final htmlPath = p.join(
    root,
    'Refino',
    'reports',
    'full_audit',
    'index.html',
  );
  if (FileSystemEntity.typeSync(htmlPath, followLinks: false) !=
      FileSystemEntityType.file) {
    throw StateError(
      'No stored HTML report at Refino/reports/full_audit/index.html.',
    );
  }
  stdout.writeln('Report: $htmlPath');
  if (plan.open && stdout.hasTerminal) {
    await tryOpen(htmlPath);
  }
}

Future<void> tryOpen(String path) async {
  // Only invoke fixed OS programs, never a shell or command from configuration.
  try {
    if (Platform.isWindows) {
      await Process.start(
        'explorer.exe',
        [path],
        runInShell: false,
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isMacOS) {
      await Process.start(
        '/usr/bin/open',
        [path],
        runInShell: false,
        mode: ProcessStartMode.detached,
      );
    } else if (Platform.isLinux &&
        (Platform.environment.containsKey('DISPLAY') ||
            Platform.environment.containsKey('WAYLAND_DISPLAY'))) {
      await Process.start(
        'xdg-open',
        [path],
        runInShell: false,
        mode: ProcessStartMode.detached,
      );
    }
  } catch (_) {
    stdout.writeln('Open index.html manually in a browser.');
  }
}
