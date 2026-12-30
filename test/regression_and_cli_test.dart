import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'refino_test.dart' as base;
import 'semantic_engine_test.dart' as sem_fixture;

void main() {
  group('REF-003 regressions', () {
    test('model version matches pubspec.yaml and COMMANDS.md', () {
      final spec = loadYaml(File('pubspec.yaml').readAsStringSync()) as Map;
      expect(version, spec['version']);
      expect(
        File('COMMANDS.md').readAsStringSync().replaceAll('\r\n', '\n'),
        commandReference().replaceAll('\r\n', '\n'),
      );
    });

    test(
      'opt-in semantic policy evaluates cleanly as partial when 0 findings',
      () async {
        final root = sem_fixture.configured();
        base.put(
          root,
          'lib/a.dart',
          'String readSecret() => "x"; void writeValue(String v) {} void safe() { writeValue("public"); }',
        );
        base.put(
          root,
          'refino.yaml',
          "engineering:\n  semantic_taint_sources: ['package:audit_fixture/a.dart#readSecret']\n  semantic_taint_sinks: ['package:audit_fixture/a.dart#writeValue']\n",
        );
        final snap = discover(root.path);
        final sem = await sem_fixture.resolved(root);
        final outcomes = await evaluate(
          snap,
          {'Q07-01'},
          skipDiagnostics: true,
          semanticScan: sem,
        );
        expect(outcomes.single.status, 'partial');
        expect(outcomes.single.findings, isEmpty);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('unresolved AnimationController does not duplicate under F03-01 and F08-01', () async {
      final root = base.fixture(flutter: true);
      base.put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart'; class A extends State<Foo> { final c = AnimationController(vsync: owner); }",
      );
      final res = await base.scan(root, {'F03-01', 'F08-01'});
      expect(res['F03-01']!.findings, isEmpty);
      expect(res['F08-01']!.findings, hasLength(1));
    });

    test(
      'identifier-only clones trigger A03-02 without duplicating A09-02',
      () async {
        final root = base.fixture();
        base.put(
          root,
          'lib/demo.dart',
          'int f(int x){int v=x; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; v = v + 1; return v;} '
              'int g(int y){int w=y; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; w = w + 1; return w;}',
        );
        final res = await base.scan(root, {'A03-02', 'A09-02'});
        expect(res['A03-02']!.findings, hasLength(1));
        expect(res['A09-02']!.findings, isEmpty);
      },
    );

    test('Markdown plan includes evidence collection and coverage gaps with recommendations', () {
      final plan = const RecommendationPlan([], [], {'projectType': 'Dart'});
      final report = AuditReport(
        project: 'demo',
        scope: 'full_audit',
        sdk: '3.13.3',
        snapshot: List.filled(64, 'a').join(),
        created: DateTime.utc(2026, 12, 10),
        sourceCount: 1,
        limitations: const [],
        outcomes: const [RuleOutcome('P03-02', 'not_assessed', 'No timeline.')],
        inventory: const {},
        recommendations: plan,
        reportFacts: const {
          'evidenceCollection': {
            'networkEnabled': false,
            'events': [
              {
                'collector': 'artifact-manifest',
                'status': 'skipped',
                'detail': 'No manifest.',
              },
            ],
          },
        },
      );
      final mdText = renderPlan(report);
      expect(mdText, contains('## Evidence collection'));
      expect(mdText, contains('## Coverage gaps'));
      expect(mdText, contains('P03-02: not_assessed'));
    });

    test('PDF ascii transliteration preserves Refino punctuation cleanly', () {
      expect(
        ascii('Review a.dart \u2192 b.dart \u2014 30 \u00d7 30\u2026'),
        'Review a.dart -> b.dart -- 30 x 30...',
      );
      expect(
        ascii('a \u00b7 b \u2018c\u2019 \u201cd\u201d'),
        "a | b 'c' \"d\"",
      );
    });

    test('clean retaining-path sentinel capture emits valid D08-01 observation and P09-02 inventory', () async {
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'class A {}');
      final snap = discover(root.path);
      final now = DateTime.now().toUtc().toIso8601String();
      final payload = jsonEncode([
        {
          'sequence': 1,
          'session': 's1',
          'objectId': 'obj/1',
          'disposed': true,
          'postGc': true,
          'response': {
            'type': 'RetainingPath',
            'length': 1,
            'elements': [
              {
                'value': {'id': 'obj/1'},
              },
            ],
          },
        },
        {
          'sequence': 2,
          'session': 's1',
          'objectId': 'obj/1',
          'disposed': true,
          'postGc': true,
          'response': {'type': 'Sentinel', 'kind': 'Collected'},
        },
      ]);
      base.put(root, 'Refino/evidence/retain.json', payload);
      final hash = sha256.convert(utf8.encode(payload)).toString();
      base.put(
        root,
        'Refino/evidence/manifest.json',
        jsonEncode({
          'schemaVersion': 1,
          'project': snap.name,
          'snapshot': snap.digest,
          'observedAt': now,
          'artifacts': [
            {
              'kind': 'vm-disposed-retaining-paths',
              'path': 'retain.json',
              'sha256': hash,
              'observedAt': now,
              'metadata': {
                'scenario': 'dispose-check',
                'target': 'android',
                'mode': 'profile',
              },
            },
          ],
        }),
      );
      final collected = await collectEvidence(snap, {'D08-01', 'P09-02'});
      expect(collected.records['D08-01'], hasLength(1));
      expect(
        collected.records['P09-02']!.single['currentValidatedArtifacts'],
        contains('vm-disposed-retaining-paths'),
      );
      final outcomes = await evaluate(
        snap,
        {'D08-01'},
        skipDiagnostics: true,
        collectedEvidence: collected.records,
      );
      expect(outcomes.single.status, 'partial');
      expect(outcomes.single.findings, isEmpty);
    });

    test('BuildContext.mounted guard prevents false F09-02 candidate and named args preserve flow certainty', () async {
      final root = sem_fixture.configured(flutter: true);
      final flutterPkg = jsonDecode(
        File(p.join(root.path, '.dart_tool', 'package_config.json'))
            .readAsStringSync(),
      )['packages'].firstWhere((e) => e['name'] == 'flutter');
      final fakeWidgets = File(
        p.join(
          Uri.parse(flutterPkg['rootUri'] as String).toFilePath(),
          'lib',
          'widgets.dart',
        ),
      );
      fakeWidgets.writeAsStringSync(
        '${fakeWidgets.readAsStringSync()}\nclass BuildContext { bool get mounted => true; }\nclass Box { Box({int? width}); }\n',
      );
      base.put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart';\n"
            "Future<void> job() async {}\n"
            "class C extends State<int> {\n"
            "  final BuildContext context = BuildContext();\n"
            "  Future<void> guarded() async { await job(); if (!context.mounted) return; setState(() {}); }\n"
            "  void namedArg() { final b = Box(width: 10); }\n"
            "}\n",
      );
      final sem = await sem_fixture.resolved(root);
      expect(sem.issues.where((i) => i.rule == 'F09-02'), isEmpty);
      final graphs = (sem.extended['flowGraphs'] as List).cast<Map>();
      final namedGraph = graphs.firstWhere(
        (g) => (g['function'] as String).endsWith(':namedArg'),
      );
      expect(namedGraph['incomplete'], isFalse);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test(
      'A07-01 remains partial and excluded from boundedConformance',
      () async {
        final root = base.fixture();
        base.put(root, 'lib/a.dart', 'int f(bool x) => x ? 1 : 0;');
        base.put(
          root,
          'refino.yaml',
          'thresholds:\n  cyclomatic_complexity: 5',
        );
        final outcomes = await evaluate(discover(root.path), {
          'A07-01',
        }, skipDiagnostics: true);
        expect(outcomes.single.status, 'partial');
        final m = metricsFor(outcomes);
        expect((m['boundedConformance'] as Map)['eligibleRules'], 0);
      },
    );
  });

  group('CLI end-to-end subprocess checks', () {
    Future<ProcessResult> runCli(
      List<String> args, {
      String? workingDirectory,
    }) {
      return Process.run(Platform.resolvedExecutable, [
        'run',
        'refino',
        ...args,
      ], workingDirectory: workingDirectory ?? Directory.current.path);
    }

    test('--version, --help, --rules, --doctor exit 0', () async {
      final ver = await runCli(['--version']);
      expect(ver.exitCode, 0);
      expect(ver.stdout.toString().trim(), 'Refino $version');

      final help = await runCli(['--help']);
      expect(help.exitCode, 0);
      expect(help.stdout.toString(), contains('dart run refino'));

      final rules = await runCli(['--rules']);
      expect(rules.exitCode, 0);
      final lines = rules.stdout
          .toString()
          .trim()
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();
      expect(lines.length, 124);

      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'class A {}');
      final doc = await runCli(['--doctor', '--project', root.path]);
      expect(doc.exitCode, 0);
      expect(doc.stdout.toString(), contains('Project audit_fixture'));
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('reserved --deep and unknown flags exit 2', () async {
      expect((await runCli(['--deep'])).exitCode, 2);
      expect((await runCli(['--not-a-real-flag'])).exitCode, 2);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('--fail-on exits 1 when confirmed finding meets threshold, 0 on clean pass', () async {
      final bad = base.fixture();
      base.put(bad, 'lib/BadFile.dart', 'class BadFile {}');
      final failRes = await runCli([
        '--naming',
        '--skip-sdk',
        '--no-open',
        '--fail-on',
        'low',
        '--project',
        bad.path,
      ]);
      expect(failRes.exitCode, 1, reason: failRes.stderr.toString());
      expect(
        File(p.join(bad.path, 'Refino', 'reports', 'naming', 'index.html'))
            .existsSync(),
        isTrue,
      );

      final good = base.fixture();
      base.put(good, 'lib/good_file.dart', 'class GoodFile {}');
      final okRes = await runCli([
        '--naming',
        '--skip-sdk',
        '--no-open',
        '--fail-on',
        'low',
        '--project',
        good.path,
      ]);
      expect(okRes.exitCode, 0, reason: okRes.stderr.toString());
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
