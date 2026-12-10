import 'dart:io';

import 'package:refino/src/catalog.dart';
import 'package:refino/src/commands.dart';
import 'package:refino/src/discovery.dart';
import 'package:refino/src/engines.dart';
import 'package:refino/src/model.dart';
import 'package:refino/src/semantic/semantic_engine.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/project_facts.dart';
import 'package:refino/src/recommendations/recommendation_engine.dart';

Future<void> main(List<String> args) async {
  try {
    final plan = parseArgs(args);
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
          stdout.writeln(
            '${r['id']} | ${extendedEvidenceIds.contains(r['id'])
                ? 'collector-assisted evidence evaluator (unverified)'
                : implementedIds.contains(r['id'])
                ? 'bounded source/configuration check (unverified)'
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
    }
    stdout.writeln('Refino $version | Standard audit | ${plan.scope}');
    stdout.writeln(
      'Development alpha: implemented checks are not yet independently runtime verified.',
    );
    final s = discover(plan.project);
    stdout.writeln(
      'Discovered ${s.units.length} Dart files; ${plan.selected.length} selected catalog contracts.',
    );
    final collected = await collectEvidence(
      s,
      plan.selected,
      allowNetwork: plan.allowNetwork,
    );
    stdout.writeln(
      'Evidence collection: ${collected.records.length} rules with collected records; ${collected.events.length} collection events.',
    );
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
    stdout.writeln(
      'Semantic analysis: ${semantic.resolvedPaths.length}/${s.units.length} units resolved; ${semantic.status}.',
    );
    final outcomes = await evaluate(
      s,
      plan.selected,
      semanticScan: semantic,
      collectedEvidence: collected.records,
      allowExecution: plan.allowExecution,
      skipDiagnostics: plan.skipSdk || plan.flags.contains('quick'),
    );
    final limitations = [
      ...s.limitations,
      'No AI. ${plan.allowNetwork ? 'Opt-in public registry queries enabled.' : 'No network calls made by Refino.'} No application source modifications.',
      'Pinned embedded analyzer may differ from the host SDK. No runtime/device, native build or test execution initiated by evidence collectors; supported local artifacts and opt-in online registry responses are normalized. Producer attestations and imported facts are not independently authenticated.',
      '${semantic.detail} Local symbol and call targets are not complete runtime relationships.',
      'Rule catalog contracts remain proposed. Source implementations are not certified.',
      'Sensitive values omitted; internal project paths and dependency names remain confidential.',
    ];
    final recommendations = recommend(s, outcomes, semantic: semantic);
    stdout.writeln(
      'Recommendation plan: ${recommendations.actions.length} actions; ${recommendations.evidenceTasks.length} evidence review tasks.',
    );
    final report = AuditReport(
      reportFacts: {
        ...collectReportFacts(s, plan),
        'evidenceCollection': collected.summary(),
        'semanticAnalysis': semantic.toJson(),
      },
      recommendations: recommendations,
      project: s.name,
      scope: plan.scope,
      sdk: Platform.version.split(' ').first,
      snapshot: s.digest,
      created: DateTime.now(),
      sourceCount: s.units.length,
      limitations: limitations,
      outcomes: outcomes,
      inventory: {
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
      },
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
  } catch (_) {
    stderr.writeln(
      'Refino could not finish the audit. Check project permissions, YAML, SDK compatibility and output paths. No success claimed.',
    );
    exitCode = 2;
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
