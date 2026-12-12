/// M4 Flutter & Dart Engine Runtime Intelligence.
///
/// Reports factual host/captured SDK & engine metadata, isolate/async/memory
/// static signals, and validated profile-mode frame timing evidence when
/// supplied. Never infers live renderer, dropped frames, or device metrics
/// without valid captured evidence.
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../discovery.dart';

Map<String, dynamic> collectEngineIntelligence(
  Snapshot s, {
  Map<String, dynamic>? evidenceCollection,
}) {
  // Check if authorized --capture-flutter-sdk wrote Refino/evidence/flutter_version.json.
  String? flutterVersion, engineRevision, channel;
  final fvFile = File(
    p.join(s.root, 'Refino', 'evidence', 'flutter_version.json'),
  );
  if (FileSystemEntity.typeSync(fvFile.path, followLinks: false) ==
      FileSystemEntityType.file) {
    try {
      final raw = jsonDecode(fvFile.readAsStringSync());
      if (raw is Map) {
        flutterVersion = raw['frameworkVersion']?.toString();
        engineRevision = raw['engineRevision']?.toString();
        channel = raw['channel']?.toString();
      }
    } catch (_) {}
  }

  // Scan source units for isolate / compute / FFI / async runtime signals.
  var isolateSpawns = 0, computeCalls = 0, ffiImports = 0, asyncFunctions = 0;
  for (final u in s.source) {
    if (!u.production) continue;
    final txt = u.text;
    if (txt.contains("dart:ffi")) ffiImports++;
    isolateSpawns += RegExp(r'\bIsolate\.(spawn|run)\b').allMatches(txt).length;
    computeCalls += RegExp(r'\bcompute\s*[<(]').allMatches(txt).length;
    asyncFunctions += RegExp(r'\)\s*async\b').allMatches(txt).length;
  }

  final measurements =
      (evidenceCollection?['measurements'] as List? ?? const []);
  final hasFrameEvidence = measurements.any(
    (m) => m is Map && (m['ruleId'] == 'P03-02' || m['ruleId'] == 'F07-02'),
  );
  final hasCpuEvidence = measurements.any(
    (m) => m is Map && m['ruleId'] == 'P01-01',
  );
  final hasMemoryEvidence = measurements.any(
    (m) => m is Map && m['ruleId'] == 'P02-02',
  );

  return {
    'hostDartSdk': Platform.version.split(' ').first,
    'hostOs': Platform.operatingSystem,
    'flutterVersionCaptured': flutterVersion,
    'engineRevisionCaptured': engineRevision,
    'flutterChannelCaptured': channel,
    'flutterSdk': {
      'version': flutterVersion,
      'engineRevision': engineRevision,
      'channel': channel,
    },
    'rendererStatus': 'Not captured statically (Impeller/Skia/CanvasKit/Wasm require live runtime profile evidence).',
    'runtimeSignals': {
      'asyncFunctions': asyncFunctions,
      'isolateSpawnOrRunCalls': isolateSpawns,
      'computeCalls': computeCalls,
      'dartFfiFiles': ffiImports,
    },
    'measuredEvidence': {
      'frameTimingCaptured': hasFrameEvidence,
      'cpuSamplesCaptured': hasCpuEvidence,
      'memoryCheckpointsCaptured': hasMemoryEvidence,
    },
    'note': 'Static audit reports SDK/runtime signals only. Frame budgets (1000/refreshHz ms), p95 UI/raster durations, CPU hotspots and heap growth require explicit profile-mode or VM Service capture.',
  };
}
