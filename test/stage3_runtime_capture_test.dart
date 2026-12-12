import 'dart:convert';
import 'dart:io';

import 'package:refino/refino.dart';
import 'package:refino/src/capture/runtime_capture.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

void main() {
  group('REF-009 Alpha 8 authorized runtime & VM Service capture', () {
    test('redactVmUri strips auth tokens and validateLoopbackVmUri blocks remote hosts', () {
      expect(
        redactVmUri('ws://127.0.0.1:8181/sEcReT-ToKeN=/ws'),
        'ws://127.0.0.1:8181/%3Credacted-token%3E/ws',
      );
      expect(
        () => validateLoopbackVmUri('ws://example.com:8181/ws'),
        throwsArgumentError,
      );
      expect(
        validateLoopbackVmUri('ws://127.0.0.1:8181/abc/ws').host,
        '127.0.0.1',
      );
    });

    test('live local mock VM Service WebSocket captures CPU & heap checkpoints into manifest and evaluates P01-01/P02-02', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var heapStep = 0;
      server.transform(WebSocketTransformer()).listen((WebSocket ws) {
        ws.listen((raw) {
          final req = jsonDecode(raw.toString()) as Map<String, dynamic>;
          final id = req['id'];
          final method = req['method'];
          Map<String, dynamic> result;
          if (method == 'getVM') {
            result = {
              'type': 'VM',
              'isolates': [
                {'id': 'isolates/main'},
              ],
            };
          } else if (method == 'getCpuSamples') {
            result = {
              'type': 'CpuSamples',
              'sampleCount': 4,
              'timeExtentMicros': 1000000,
              'functions': [
                {'exclusiveTicks': 3},
                {'exclusiveTicks': 1},
              ],
              'samples': [
                {
                  'stack': [0],
                },
                {
                  'stack': [0],
                },
                {
                  'stack': [0],
                },
                {
                  'stack': [1],
                },
              ],
            };
          } else if (method == 'getMemoryUsage') {
            heapStep++;
            result = {
              'type': 'MemoryUsage',
              'heapUsage': 1000000 + heapStep * 2000000,
              'heapCapacity': 20000000,
            };
          } else {
            result = {};
          }
          ws.add(jsonEncode({'jsonrpc': '2.0', 'id': id, 'result': result}));
        });
      });

      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'void main() {}');
      base.put(
        root,
        'refino.yaml',
        'engineering:\n'
            '  cpu_sample_share_max: 0.5\n'
            '  retained_heap_growth_bytes_max: 1000000\n',
      );
      final snap = discover(root.path);
      final uri = 'ws://127.0.0.1:${server.port}/secretToken123/ws';
      final captured = await runAuthorizedCapture(
        snap,
        CaptureOptions(vmServiceUri: uri),
      );
      expect(captured.hasErrors, isFalse);
      expect(captured.artifactsAdded, hasLength(2));
      expect(jsonEncode(captured.toJson()), isNot(contains('secretToken123')));

      final collected = await collectEvidence(snap, {'P01-01', 'P02-02'});
      final outcomes = await evaluate(
        snap,
        {'P01-01', 'P02-02'},
        skipDiagnostics: true,
        collectedEvidence: collected.records,
      );
      final byRule = {for (final o in outcomes) o.id: o};
      expect(byRule['P01-01']!.status, 'partial');
      expect(byRule['P01-01']!.findings, isNotEmpty);
      expect(byRule['P02-02']!.status, 'partial');
      expect(byRule['P02-02']!.findings, isNotEmpty);
    });

    test('real git ls-files capture feeds P08-02 evidence pipeline', () async {
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'void main() {}');
      base.put(
        root,
        'refino.yaml',
        'engineering:\n  forbid_tracked_refino_reports: true\n',
      );
      await Process.run('git', ['init', '-q'], workingDirectory: root.path);
      await Process.run('git', [
        'add',
        'pubspec.yaml',
        'lib/a.dart',
      ], workingDirectory: root.path);
      final snap = discover(root.path);
      final captured = await runAuthorizedCapture(
        snap,
        const CaptureOptions(git: true),
      );
      expect(captured.hasErrors, isFalse);
      final collected = await collectEvidence(snap, {'P08-02'});
      final outcomes = await evaluate(
        snap,
        {'P08-02'},
        skipDiagnostics: true,
        collectedEvidence: collected.records,
      );
      expect(outcomes.single.status, 'partial');
      expect(outcomes.single.findings, isEmpty);
    });

    test('flutter --version --machine capture feeds D07-02 when flutter is installed or reports unavailable cleanly', () async {
      final probe = await Process.run(Platform.isWindows ? 'where' : 'which', [
        'flutter',
      ], runInShell: false);
      final hasFlutter = probe.exitCode == 0;
      final dartVer = Platform.version.split(' ').first;
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'void main() {}');
      base.put(
        root,
        'refino.yaml',
        'engineering:\n  supported_artifact_sdks: ["$dartVer"]\n',
      );
      final snap = discover(root.path);
      final captured = await runAuthorizedCapture(
        snap,
        const CaptureOptions(flutterSdk: true),
      );
      if (!hasFlutter) {
        expect(captured.hasErrors, isTrue);
        expect(
          captured.events.any((e) => e.producer == 'flutter-version'),
          isTrue,
        );
        return;
      }
      expect(captured.hasErrors, isFalse);
      final collected = await collectEvidence(snap, {'D07-02'});
      final outcomes = await evaluate(
        snap,
        {'D07-02'},
        skipDiagnostics: true,
        collectedEvidence: collected.records,
      );
      expect(outcomes.single.status, 'partial');
      expect(outcomes.single.findings, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
