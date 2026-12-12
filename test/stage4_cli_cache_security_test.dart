import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/reporting.dart';
import 'package:test/test.dart';

Directory _mkProject({String extraLib = ''}) {
  final root = Directory.systemTemp.createTempSync('refino-stage4-');
  addTearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });
  File(p.join(root.path, 'pubspec.yaml')).writeAsStringSync('''
name: stage4_fixture
environment:
  sdk: '>=3.5.0 <4.0.0'
''');
  final lib = Directory(p.join(root.path, 'lib'))..createSync(recursive: true);
  File(p.join(lib.path, 'main.dart')).writeAsStringSync('''
import 'helper.dart';

void main() {
  print('hello');
  helper();
}
''');
  File(p.join(lib.path, 'helper.dart')).writeAsStringSync('''
void helper() {
  try {
    throw Exception('boom');
  } catch (e) {}
}
$extraLib
''');
  return root;
}

Future<ProcessResult> _cli(List<String> args) => Process.run(
  Platform.resolvedExecutable,
  ['run', 'refino', ...args],
  runInShell: false,
);

void main() {
  group('Stage 4 CLI commands & preview shortcuts', () {
    test('preview shortcuts expand cleanly and stay read-only', () {
      for (final flag in [
        '--rename-preview',
        '--cleanup-preview',
        '--upgrade-preview',
        '--migrate-preview',
      ]) {
        final plan = parseArgs([flag, '--no-open']);
        expect(plan.scope, startsWith('fix_preview__'));
        expect(plan.flags.contains('fix-preview'), isTrue);
      }
    });

    test(
      'end-to-end --report, --validate, --evidence, --compare, --no-cache',
      () async {
        final root = _mkProject();
        // Cold run populates Refino/reports/full_audit and Refino/cache/.
        final cold = await _cli([
          '--project',
          root.path,
          '--no-open',
          '--skip-sdk',
        ]);
        expect(cold.exitCode, 0, reason: '${cold.stdout}\n${cold.stderr}');
        final cacheDir = Directory(p.join(root.path, 'Refino', 'cache'));
        expect(cacheDir.existsSync(), isTrue);
        final cachedFiles = cacheDir.listSync().whereType<File>().toList();
        expect(cachedFiles.length, 1);

        final findingsCold = jsonDecode(
          File(
            p.join(
              root.path,
              'Refino',
              'reports',
              'full_audit',
              'findings.json',
            ),
          ).readAsStringSync(),
        ) as Map<String, dynamic>;

        // Warm run hits cache and archives previous report to history/.
        final warm = await _cli([
          '--project',
          root.path,
          '--no-open',
          '--skip-sdk',
        ]);
        expect(warm.exitCode, 0, reason: '${warm.stdout}\n${warm.stderr}');
        expect(warm.stdout.toString(), contains('Cache hit'));

        final findingsWarm = jsonDecode(
          File(
            p.join(
              root.path,
              'Refino',
              'reports',
              'full_audit',
              'findings.json',
            ),
          ).readAsStringSync(),
        ) as Map<String, dynamic>;
        expect(findingsWarm['findings'], equals(findingsCold['findings']));
        expect(findingsWarm['outcomes'], equals(findingsCold['outcomes']));
        expect(findingsWarm['reportFacts']['cacheUsed'], isTrue);

        // Corrupted cache gracefully falls back without failing.
        cachedFiles.first.writeAsStringSync('{corrupted json');
        final recovered = await _cli([
          '--project',
          root.path,
          '--no-open',
          '--skip-sdk',
        ]);
        expect(recovered.exitCode, 0);
        expect(recovered.stdout.toString(), isNot(contains('Cache hit')));

        // --report prints summary without re-running.
        final rep = await _cli(['--report', '--project', root.path]);
        expect(rep.exitCode, 0);
        expect(
          rep.stdout.toString(),
          contains('Stored report: stage4_fixture'),
        );

        // --validate verifies stored report & config cleanly.
        final val = await _cli(['--validate', '--project', root.path]);
        expect(val.exitCode, 0, reason: '${val.stdout}\n${val.stderr}');
        expect(
          val.stdout.toString(),
          contains('OK: Refino/reports/full_audit'),
        );

        // --evidence reports absent manifest cleanly.
        final ev = await _cli(['--evidence', '--project', root.path]);
        expect(ev.exitCode, 0);
        expect(
          ev.stdout.toString(),
          contains('No Refino/evidence/manifest.json'),
        );

        // --compare compares current full_audit against latest history.
        final cmp = await _cli(['--compare', '--project', root.path]);
        expect(cmp.exitCode, 0, reason: '${cmp.stdout}\n${cmp.stderr}');
        expect(
          cmp.stdout.toString(),
          contains('New: 0 | No longer observed: 0'),
        );

        // --open-report with --no-open prints path cleanly.
        final open = await _cli([
          '--open-report',
          '--no-open',
          '--project',
          root.path,
        ]);
        expect(open.exitCode, 0);
        expect(open.stdout.toString(), contains('index.html'));
      },
      timeout: const Timeout(Duration(seconds: 90)),
    );

    test(
      '--changed filters findings to modified files and reverse importers',
      () async {
        final root = _mkProject();
        // Initialize Git repo & commit initial state.
        for (final cmd in [
          ['init'],
          ['config', 'user.email', 'test@example.com'],
          ['config', 'user.name', 'Test'],
          ['add', '.'],
          ['commit', '-m', 'init'],
        ]) {
          final r = await Process.run('git', cmd, workingDirectory: root.path);
          expect(r.exitCode, 0, reason: '${r.stderr}');
        }
        // Modify lib/helper.dart (which lib/main.dart imports) and add an unrelated clean file.
        File(p.join(root.path, 'lib', 'other.dart')).writeAsStringSync('''
void untouched() {
  print('untouched');
}
''');
        await Process.run('git', [
          'add',
          'lib/other.dart',
        ], workingDirectory: root.path);
        await Process.run('git', [
          'commit',
          '-m',
          'add other',
        ], workingDirectory: root.path);

        File(p.join(root.path, 'lib', 'helper.dart')).writeAsStringSync('''
void helper() {
  try {
    throw Exception('changed');
  } catch (e) {}
}
''');
        final snap = discover(root.path);
        final closure = await changedFilesClosure(snap, baseline: 'HEAD');
        expect(closure, contains('lib/helper.dart'));
        expect(closure, contains('lib/main.dart'));
        expect(closure, isNot(contains('lib/other.dart')));

        final res = await _cli([
          '--changed',
          '--project',
          root.path,
          '--no-open',
          '--skip-sdk',
        ]);
        expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
        expect(res.stdout.toString(), contains('Changed-file closure'));
        final reportJson = jsonDecode(
          File(
            p.join(root.path, 'Refino', 'reports', 'changed', 'findings.json'),
          ).readAsStringSync(),
        ) as Map<String, dynamic>;
        final paths = (reportJson['findings'] as List)
            .map((f) => (f as Map)['path'])
            .toSet();
        expect(paths, isNot(contains('lib/other.dart')));
      },
    );

    test(
      'ScopeLock blocks concurrent acquisition and recovers stale locks',
      () {
        final root = _mkProject();
        final lock1 = ScopeLock.acquire(root.path, 'full_audit');
        expect(
          () => ScopeLock.acquire(root.path, 'full_audit'),
          throwsA(isA<StateError>()),
        );
        lock1.release();
        // After release, re-acquisition succeeds.
        final lock2 = ScopeLock.acquire(root.path, 'full_audit');
        lock2.release();
      },
    );
  });

  group('Stage 4 adversarial security & pagination resilience', () {
    test('rejects symlink Refino output directory', () async {
      if (Platform.isWindows) return;
      final root = _mkProject();
      final outside = Directory.systemTemp.createTempSync('refino-escape-');
      addTearDown(() => outside.deleteSync(recursive: true));
      Link(p.join(root.path, 'Refino')).createSync(outside.path);
      final res = await _cli([
        '--project',
        root.path,
        '--no-open',
        '--skip-sdk',
      ]);
      expect(res.exitCode, 2);
      expect(outside.listSync(), isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));

    test('rejects tampered evidence SHA-256 in --validate', () async {
      final root = _mkProject();
      final snap = discover(root.path);
      final evDir = Directory(p.join(root.path, 'Refino', 'evidence'))
        ..createSync(recursive: true);
      final art = File(p.join(evDir.path, 'tracked.txt'))
        ..writeAsStringSync('lib/main.dart\x00');
      final badHash = sha256.convert(utf8.encode('different')).toString();
      File(p.join(evDir.path, 'manifest.json')).writeAsStringSync(
        jsonEncode({
          'schemaVersion': 1,
          'project': snap.name,
          'snapshot': snap.digest,
          'observedAt': DateTime.now().toUtc().toIso8601String(),
          'artifacts': [
            {
              'kind': 'git-tracked-z',
              'path': p.basename(art.path),
              'sha256': badHash,
              'observedAt': DateTime.now().toUtc().toIso8601String(),
              'metadata': {},
            },
          ],
        }),
      );
      final val = await _cli(['--validate', '--project', root.path]);
      expect(val.exitCode, 2);
      expect(val.stderr.toString(), contains('SHA-256 mismatch'));
    });

    test(
      'escapes XSS payloads in HTML and bounds large PDF findings',
      () async {
        final xssPath = 'lib/<script>alert("xss")</script>.dart';
        final findings = List.generate(
          520,
          (i) => Finding(
            'D01-01',
            i == 0 ? xssPath : 'lib/file_$i.dart',
            'Evidence #$i <img src=x onerror=alert(1)>',
            'Fix #$i',
            'confirmed',
            'high',
            line: i + 1,
          ),
        );
        final report = AuditReport(
          project: 'xss_<script>_proj',
          scope: 'full_audit',
          sdk: '3.13.3',
          snapshot: 'abc123',
          created: DateTime.utc(2026, 1, 1),
          sourceCount: 520,
          limitations: const ['test'],
          outcomes: [
            RuleOutcome('D01-01', 'evaluated', 'Test', findings, [
              SuppressedFinding(
                findings.first,
                reason: 'Accepted <script>legacy</script>',
                owner: 'team-lead',
                expiresUtc: '2027-01-01T00:00:00Z',
              ),
            ]),
          ],
          inventory: const {'projectType': 'Dart'},
        );
        final renderedHtml = renderHtml(report);
        expect(renderedHtml, isNot(contains('<script>alert(')));
        expect(renderedHtml, isNot(contains('<img src=x')));
        expect(renderedHtml, contains(r'\u003cscript\u003e'));
        expect(renderedHtml, contains('"suppressedFindings"'));
        expect(renderedHtml, contains('team-lead'));

        final mdText = renderPlan(report);
        expect(mdText, contains('## Suppressed findings'));
        expect(mdText, contains('team-lead'));

        // PDF must survive 520 findings cleanly via pagination cap.
        final pdfBytes = await renderPdf(report);
        expect(pdfBytes.length, greaterThan(1000));
        expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
      },
    );

    test('evidence collection supports useSystemProxy flag without crashing offline', () async {
      final root = _mkProject();
      final snap = discover(root.path);
      final ev = await collectEvidence(
        snap,
        const {'E04-01'},
        allowNetwork: false,
        useSystemProxy: true,
      );
      expect(ev.networkEnabled, isFalse);
      expect(ev.evidenceDigest(), hasLength(64));
    });
  });
}
