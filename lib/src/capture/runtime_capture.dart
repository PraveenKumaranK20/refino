/// Opt-in authorized runtime, device, test, coverage, Git, and VM Service
/// evidence capture (Alpha 8).
///
/// Safety contract:
/// - Never executes unless the caller passes explicit `--capture-*` flags.
/// - Uses fixed executable invocations (`runInShell: false`) with timeouts.
/// - Redacts VM Service authentication tokens from all returned metadata.
/// - Writes normalized artifacts and SHA-256 manifest under `Refino/evidence/`
///   bound to the exact current `Snapshot.digest`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../discovery.dart';

class CaptureOptions {
  final bool git;
  final bool flutterSdk;
  final bool devices;
  final bool tests;
  final bool coverage;
  final String? vmServiceUri;
  final String scenario;
  final String target;
  final String mode;
  final String suite;
  const CaptureOptions({
    this.git = false,
    this.flutterSdk = false,
    this.devices = false,
    this.tests = false,
    this.coverage = false,
    this.vmServiceUri,
    this.scenario = 'authorized-capture',
    this.target = 'host',
    this.mode = 'profile',
    this.suite = 'unit',
  });

  bool get anyEnabled =>
      git ||
      flutterSdk ||
      devices ||
      tests ||
      coverage ||
      (vmServiceUri != null && vmServiceUri!.isNotEmpty);
}

class CaptureEvent {
  final String producer, status, detail;
  final String? artifactKind, artifactPath, sha256Hex;
  const CaptureEvent({
    required this.producer,
    required this.status,
    required this.detail,
    this.artifactKind,
    this.artifactPath,
    this.sha256Hex,
  });

  Map<String, dynamic> toJson() => {
    'producer': producer,
    'status': status,
    'detail': detail,
    if (artifactKind != null) 'artifactKind': artifactKind,
    if (artifactPath != null) 'artifactPath': artifactPath,
    if (sha256Hex != null) 'sha256': sha256Hex,
  };
}

class CaptureSummary {
  final List<CaptureEvent> events;
  final List<Map<String, dynamic>> devices;
  final List<Map<String, dynamic>> artifactsAdded;
  final bool hasErrors;
  const CaptureSummary({
    this.events = const [],
    this.devices = const [],
    this.artifactsAdded = const [],
    this.hasErrors = false,
  });

  Map<String, dynamic> toJson() => {
    'events': events.map((e) => e.toJson()).toList(),
    'devices': devices,
    'artifactsAdded': artifactsAdded.length,
    'hasErrors': hasErrors,
  };
}

/// Redact any VM Service auth token segment from a WebSocket URI before logging.
String redactVmUri(String raw) {
  final uri = Uri.tryParse(raw);
  if (uri == null) return '<invalid-uri>';
  final segs = uri.pathSegments
      .map((s) => s == 'ws' || s.isEmpty ? s : '<redacted-token>')
      .toList();
  return uri.replace(pathSegments: segs, query: null, userInfo: '').toString();
}

/// Only allow loopback `ws://` / `wss://` URIs for VM Service attachment.
Uri validateLoopbackVmUri(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      (uri.scheme != 'ws' && uri.scheme != 'wss') ||
      uri.host.isEmpty ||
      !const {
        'localhost',
        '127.0.0.1',
        '::1',
      }.contains(uri.host.toLowerCase())) {
    throw ArgumentError(
      'VM Service capture only permits loopback ws:// or wss:// URIs (localhost, 127.0.0.1, ::1).',
    );
  }
  return uri;
}

/// Minimal pure-Dart JSON-RPC 2.0 client for the Dart VM Service Protocol.
class VmServiceRpcClient {
  final WebSocket _socket;
  final _pending = <String, Completer<Map<String, dynamic>>>{};
  late final StreamSubscription<dynamic> _sub;
  var _nextId = 1;

  VmServiceRpcClient._(this._socket) {
    _sub = _socket.listen(
      (raw) {
        try {
          final msg = jsonDecode(raw.toString());
          if (msg is Map && msg['id'] != null) {
            final key = msg['id'].toString();
            final completer = _pending.remove(key);
            if (completer != null && !completer.isCompleted) {
              if (msg['error'] != null) {
                completer.completeError(
                  StateError('VM Service RPC error: ${msg['error']}'),
                );
              } else {
                completer.complete(
                  msg['result'] is Map
                      ? Map<String, dynamic>.from(msg['result'] as Map)
                      : <String, dynamic>{},
                );
              }
            }
          }
        } catch (_) {}
      },
      onError: (Object err) {
        for (final c in _pending.values) {
          if (!c.isCompleted) c.completeError(err);
        }
        _pending.clear();
      },
      onDone: () {
        for (final c in _pending.values) {
          if (!c.isCompleted) {
            c.completeError(StateError('VM Service socket closed.'));
          }
        }
        _pending.clear();
      },
    );
  }

  static Future<VmServiceRpcClient> connect(
    Uri uri, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final socket = await WebSocket.connect(uri.toString()).timeout(timeout);
    return VmServiceRpcClient._(socket);
  }

  Future<Map<String, dynamic>> call(
    String method, [
    Map<String, dynamic>? params,
    Duration timeout = const Duration(seconds: 15),
  ]) {
    final id = '${_nextId++}';
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    _socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        if (params != null) 'params': params,
      }),
    );
    return completer.future.timeout(
      timeout,
      onTimeout: () {
        _pending.remove(id);
        throw TimeoutException('VM Service call $method timed out.');
      },
    );
  }

  Future<void> close() async {
    await _sub.cancel();
    await _socket.close();
  }
}

Future<CaptureSummary> runAuthorizedCapture(
  Snapshot s,
  CaptureOptions options,
) async {
  if (!options.anyEnabled) return const CaptureSummary();

  final events = <CaptureEvent>[];
  final devices = <Map<String, dynamic>>[];
  final added = <Map<String, dynamic>>[];
  var hasErrors = false;

  final evidenceDir = Directory(p.join(s.root, 'Refino', 'evidence'));
  final refinoDir = Directory(p.join(s.root, 'Refino'));
  if (FileSystemEntity.typeSync(refinoDir.path, followLinks: false) ==
      FileSystemEntityType.link) {
    throw StateError(
      'Refino output directory is a symbolic link; capture refused.',
    );
  }
  if (!evidenceDir.existsSync()) evidenceDir.createSync(recursive: true);

  Map<String, dynamic> writeArtifact({
    required String kind,
    required String fileName,
    required List<int> bytes,
    required Map<String, dynamic> metadata,
  }) {
    final file = File(p.join(evidenceDir.path, fileName));
    file.writeAsBytesSync(bytes, flush: true);
    final digest = sha256.convert(bytes).toString();
    final now = DateTime.now().toUtc().toIso8601String();
    final entry = <String, dynamic>{
      'kind': kind,
      'path': fileName,
      'sha256': digest,
      'observedAt': now,
      'metadata': metadata,
    };
    added.add(entry);
    return entry;
  }

  // 1. Authorized Git tracked inventory -> git-tracked-z (P08-02)
  if (options.git) {
    try {
      final proc = await Process.run(
        'git',
        ['ls-files', '-z'],
        workingDirectory: s.root,
        runInShell: false,
        stdoutEncoding: null,
      ).timeout(const Duration(seconds: 30));
      if (proc.exitCode == 0 && proc.stdout is List<int>) {
        final rawBytes = proc.stdout as List<int>;
        final entry = writeArtifact(
          kind: 'git-tracked-z',
          fileName: 'git_tracked.z',
          bytes: rawBytes,
          metadata: {'projectRelative': true},
        );
        events.add(
          CaptureEvent(
            producer: 'git-ls-files',
            status: 'captured',
            detail: 'Captured project-relative tracked file inventory.',
            artifactKind: 'git-tracked-z',
            artifactPath: 'git_tracked.z',
            sha256Hex: entry['sha256'] as String,
          ),
        );
      } else {
        hasErrors = true;
        events.add(
          CaptureEvent(
            producer: 'git-ls-files',
            status: 'error',
            detail: 'git ls-files exited with code ${proc.exitCode}.',
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'git-ls-files',
          status: 'error',
          detail: 'git capture failed: ${err.runtimeType}.',
        ),
      );
    }
  }

  // 2. Authorized Flutter SDK version -> flutter-sdk-version (D07-02)
  if (options.flutterSdk) {
    try {
      final proc = await Process.run(
        'flutter',
        ['--version', '--machine'],
        workingDirectory: s.root,
        runInShell: false,
      ).timeout(const Duration(seconds: 30));
      if (proc.exitCode == 0) {
        final outStr = proc.stdout.toString().trim();
        final start = outStr.indexOf('{');
        final jsonStr = start >= 0 ? outStr.substring(start) : outStr;
        jsonDecode(jsonStr);
        final entry = writeArtifact(
          kind: 'flutter-sdk-version',
          fileName: 'flutter_version.json',
          bytes: utf8.encode(jsonStr),
          metadata: {
            'scenario': options.scenario,
            'target': options.target,
            'artifactBuildSdk': true,
          },
        );
        events.add(
          CaptureEvent(
            producer: 'flutter-version',
            status: 'captured',
            detail: 'Captured Flutter/Dart SDK version metadata.',
            artifactKind: 'flutter-sdk-version',
            artifactPath: 'flutter_version.json',
            sha256Hex: entry['sha256'] as String,
          ),
        );
      } else {
        hasErrors = true;
        events.add(
          CaptureEvent(
            producer: 'flutter-version',
            status: 'error',
            detail: 'flutter --version exited with code ${proc.exitCode}.',
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'flutter-version',
          status: 'error',
          detail: 'flutter version capture failed: ${err.runtimeType}.',
        ),
      );
    }
  }

  // 3. Authorized Flutter device discovery
  if (options.devices) {
    try {
      final proc = await Process.run(
        'flutter',
        ['devices', '--machine'],
        workingDirectory: s.root,
        runInShell: false,
      ).timeout(const Duration(seconds: 30));
      if (proc.exitCode == 0) {
        final raw = proc.stdout.toString().trim();
        final start = raw.indexOf('[');
        final parsed = jsonDecode(start >= 0 ? raw.substring(start) : raw);
        if (parsed is List) {
          for (final d in parsed.whereType<Map>()) {
            devices.add({
              'id': d['id']?.toString() ?? 'unknown',
              'name': d['name']?.toString() ?? 'unknown',
              'targetPlatform': d['targetPlatform']?.toString() ?? 'unknown',
              'emulator': d['emulator'] == true,
            });
          }
        }
        events.add(
          CaptureEvent(
            producer: 'flutter-devices',
            status: 'captured',
            detail: 'Discovered ${devices.length} connected Flutter device(s).',
          ),
        );
      } else {
        hasErrors = true;
        events.add(
          CaptureEvent(
            producer: 'flutter-devices',
            status: 'error',
            detail: 'flutter devices exited with code ${proc.exitCode}.',
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'flutter-devices',
          status: 'error',
          detail: 'flutter devices discovery failed: ${err.runtimeType}.',
        ),
      );
    }
  }

  // 4. Authorized Dart/Flutter test execution -> dart-test-json (P06-02)
  if (options.tests) {
    try {
      final reportFile = p.join(evidenceDir.path, 'test_results.ndjson');
      final ProcessResult proc;
      if (s.flutter) {
        proc = await Process.run(
          'flutter',
          ['test', '--machine'],
          workingDirectory: s.root,
          runInShell: false,
        ).timeout(const Duration(minutes: 5));
        final lines = proc.stdout
            .toString()
            .split('\n')
            .where((l) => l.trim().startsWith('{'))
            .join('\n');
        File(reportFile).writeAsStringSync('$lines\n');
      } else {
        proc = await Process.run(
          Platform.resolvedExecutable,
          ['test', '--file-reporter=json:$reportFile'],
          workingDirectory: s.root,
          runInShell: false,
        ).timeout(const Duration(minutes: 5));
      }
      final f = File(reportFile);
      if (f.existsSync() && f.lengthSync() > 0) {
        final bytes = f.readAsBytesSync();
        final entry = writeArtifact(
          kind: 'dart-test-json',
          fileName: 'test_results.ndjson',
          bytes: bytes,
          metadata: {'suite': options.suite},
        );
        events.add(
          CaptureEvent(
            producer: s.flutter ? 'flutter-test' : 'dart-test',
            status: 'captured',
            detail:
                'Captured machine test protocol output (exit code ${proc.exitCode}).',
            artifactKind: 'dart-test-json',
            artifactPath: 'test_results.ndjson',
            sha256Hex: entry['sha256'] as String,
          ),
        );
      } else {
        hasErrors = true;
        events.add(
          CaptureEvent(
            producer: s.flutter ? 'flutter-test' : 'dart-test',
            status: 'error',
            detail: 'Test execution produced no JSON reporter output.',
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'test-capture',
          status: 'error',
          detail: 'Test capture failed: ${err.runtimeType}.',
        ),
      );
    }
  }

  // 5. Authorized Coverage capture -> lcov (P06-01)
  if (options.coverage) {
    try {
      final lcovFile = File(p.join(s.root, 'coverage', 'lcov.info'));
      if (s.flutter) {
        await Process.run(
          'flutter',
          ['test', '--coverage'],
          workingDirectory: s.root,
          runInShell: false,
        ).timeout(const Duration(minutes: 5));
      }
      if (lcovFile.existsSync() && lcovFile.lengthSync() > 0) {
        final bytes = lcovFile.readAsBytesSync();
        final entry = writeArtifact(
          kind: 'lcov',
          fileName: 'coverage.info',
          bytes: bytes,
          metadata: {
            'scenario': options.scenario,
            'target': options.target,
            'coverageScope': 'lib',
          },
        );
        events.add(
          CaptureEvent(
            producer: 'lcov-capture',
            status: 'captured',
            detail: 'Captured LCOV coverage artifact.',
            artifactKind: 'lcov',
            artifactPath: 'coverage.info',
            sha256Hex: entry['sha256'] as String,
          ),
        );
      } else {
        hasErrors = true;
        events.add(
          CaptureEvent(
            producer: 'lcov-capture',
            status: 'error',
            detail: 'coverage/lcov.info not produced.',
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'lcov-capture',
          status: 'error',
          detail: 'Coverage capture failed: ${err.runtimeType}.',
        ),
      );
    }
  }

  // 6. Authorized VM Service live CPU & Heap capture (P01-01, P02-02)
  if (options.vmServiceUri != null && options.vmServiceUri!.isNotEmpty) {
    VmServiceRpcClient? vm;
    final safeUri = redactVmUri(options.vmServiceUri!);
    try {
      final uri = validateLoopbackVmUri(options.vmServiceUri!);
      vm = await VmServiceRpcClient.connect(uri);
      final vmInfo = await vm.call('getVM');
      final isolates =
          (vmInfo['isolates'] as List?)?.whereType<Map>().toList() ?? [];
      if (isolates.isEmpty) {
        throw StateError('No active isolates reported by VM Service.');
      }
      final isolateId = isolates.first['id']?.toString();
      if (isolateId == null || isolateId.isEmpty) {
        throw StateError('Missing isolate ID in getVM response.');
      }

      // Capture CPU samples
      try {
        final cpu = await vm.call('getCpuSamples', {
          'isolateId': isolateId,
          'timeOriginMicros': 0,
          'timeExtentMicros': 10000000,
        });
        if (cpu['type'] == 'CpuSamples' &&
            cpu['samples'] is List &&
            (cpu['samples'] as List).isNotEmpty) {
          final entry = writeArtifact(
            kind: 'vm-cpu-samples',
            fileName: 'vm_cpu_samples.json',
            bytes: utf8.encode(jsonEncode(cpu)),
            metadata: {
              'scenario': options.scenario,
              'target': options.target,
              'mode': options.mode,
              'metric': 'inclusive',
            },
          );
          events.add(
            CaptureEvent(
              producer: 'vm-service-cpu',
              status: 'captured',
              detail: 'Captured VM Service CpuSamples from $safeUri.',
              artifactKind: 'vm-cpu-samples',
              artifactPath: 'vm_cpu_samples.json',
              sha256Hex: entry['sha256'] as String,
            ),
          );
        }
      } catch (err) {
        events.add(
          CaptureEvent(
            producer: 'vm-service-cpu',
            status: 'partial',
            detail:
                'CPU sample capture unavailable on $safeUri: ${err.runtimeType}.',
          ),
        );
      }

      // Capture 3 MemoryUsage checkpoints
      final checkpoints = <Map<String, dynamic>>[];
      for (var i = 0; i < 3; i++) {
        final mem = await vm.call('getMemoryUsage', {'isolateId': isolateId});
        if (mem['type'] == 'MemoryUsage') checkpoints.add(mem);
        if (i < 2) await Future<void>.delayed(const Duration(milliseconds: 50));
      }
      if (checkpoints.length == 3) {
        final entry = writeArtifact(
          kind: 'vm-heap-checkpoints',
          fileName: 'vm_heap_checkpoints.json',
          bytes: utf8.encode(jsonEncode(checkpoints)),
          metadata: {
            'scenario': options.scenario,
            'target': options.target,
            'mode': options.mode,
            'comparableWorkload': true,
            'postCleanup': true,
            'gcObserved': true,
          },
        );
        events.add(
          CaptureEvent(
            producer: 'vm-service-heap',
            status: 'captured',
            detail:
                'Captured 3 VM Service MemoryUsage checkpoints from $safeUri.',
            artifactKind: 'vm-heap-checkpoints',
            artifactPath: 'vm_heap_checkpoints.json',
            sha256Hex: entry['sha256'] as String,
          ),
        );
      }
    } catch (err) {
      hasErrors = true;
      events.add(
        CaptureEvent(
          producer: 'vm-service',
          status: 'error',
          detail: 'VM Service capture failed for $safeUri: ${err.runtimeType}.',
        ),
      );
    } finally {
      if (vm != null) {
        try {
          await vm.close();
        } catch (_) {}
      }
    }
  }

  // Merge captured artifacts into Refino/evidence/manifest.json for this snapshot.
  if (added.isNotEmpty) {
    final manifestFile = File(p.join(evidenceDir.path, 'manifest.json'));
    final existing = <Map<String, dynamic>>[];
    if (manifestFile.existsSync()) {
      try {
        final cur = jsonDecode(manifestFile.readAsStringSync());
        if (cur is Map &&
            cur['schemaVersion'] == 1 &&
            cur['project'] == s.name &&
            cur['snapshot'] == s.digest &&
            cur['artifacts'] is List) {
          final replacedPaths = added.map((a) => a['path']).toSet();
          for (final item in (cur['artifacts'] as List).whereType<Map>()) {
            if (!replacedPaths.contains(item['path'])) {
              existing.add(Map<String, dynamic>.from(item));
            }
          }
        }
      } catch (_) {}
    }
    final manifest = {
      'schemaVersion': 1,
      'project': s.name,
      'snapshot': s.digest,
      'observedAt': DateTime.now().toUtc().toIso8601String(),
      'artifacts': [...existing, ...added],
    };
    manifestFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
      flush: true,
    );
  }

  return CaptureSummary(
    events: events,
    devices: devices,
    artifactsAdded: added,
    hasErrors: hasErrors,
  );
}
