/// Snapshot-safe local analysis cache, per-scope concurrency lock, and
/// Git changed-file + reverse dependency closure helpers (Alpha 9).
library;

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../commands.dart';
import '../discovery.dart';
import '../engines.dart';
import '../model.dart';
import '../recommendations/recommendation_model.dart';

const _cacheSchemaVersion = 2;
const _maxCacheBytes = 64 * 1024 * 1024;
const _staleLockAge = Duration(minutes: 30);

class CachedAudit {
  final List<RuleOutcome> outcomes;
  final Map<String, dynamic> semanticAnalysis;
  final RecommendationPlan recommendations;
  const CachedAudit({
    required this.outcomes,
    required this.semanticAnalysis,
    required this.recommendations,
  });
}

/// Exclusive per-scope lock file under `Refino/reports/.<scope>.lock`.
class ScopeLock {
  final File _file;
  bool _held = false;
  ScopeLock._(this._file);

  static ScopeLock acquire(String projectRoot, String scope) {
    final refino = Directory(p.join(projectRoot, 'Refino'));
    if (FileSystemEntity.typeSync(refino.path, followLinks: false) ==
        FileSystemEntityType.link) {
      throw StateError('Unsafe Refino output directory (symbolic link).');
    }
    final reports = Directory(p.join(refino.path, 'reports'));
    if (!reports.existsSync()) reports.createSync(recursive: true);
    if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(scope)) {
      throw StateError('Invalid report scope for lock: $scope');
    }
    final lockFile = File(p.join(reports.path, '.$scope.lock'));
    if (lockFile.existsSync()) {
      final age = DateTime.now().difference(lockFile.statSync().modified);
      if (age > _staleLockAge) {
        try {
          lockFile.deleteSync();
        } catch (_) {}
      }
    }
    try {
      lockFile.createSync(exclusive: true);
      lockFile.writeAsStringSync(
        jsonEncode({
          'pid': pid,
          'scope': scope,
          'acquiredUtc': DateTime.now().toUtc().toIso8601String(),
        }),
        flush: true,
      );
      final lock = ScopeLock._(lockFile).._held = true;
      return lock;
    } on FileSystemException {
      throw StateError(
        'Another Refino audit is currently running for scope "$scope" '
        '(lock: ${lockFile.path}). Wait for it to finish or remove a stale lock.',
      );
    }
  }

  void release() {
    if (!_held) return;
    _held = false;
    try {
      if (_file.existsSync()) _file.deleteSync();
    } catch (_) {}
  }
}

/// Compute a strict deterministic cache key covering snapshot, SDK, tool
/// version, scope, selected rules, execution switches, policy, and evidence.
String computeCacheKey(
  Snapshot s,
  RunPlan plan, {
  required String sdk,
  required String evidenceDigest,
}) {
  final payload = {
    'cacheSchema': _cacheSchemaVersion,
    'version': version,
    'schemaVersion': schemaVersion,
    'snapshot': s.digest,
    'sdk': sdk,
    'scope': plan.scope,
    'selected': plan.selected.toList()..sort(),
    'skipSdk': plan.skipSdk || plan.flags.contains('quick'),
    'allowExecution': plan.allowExecution,
    'allowNetwork': plan.allowNetwork,
    'evidenceDigest': evidenceDigest,
    'policyHash': sha256
        .convert(utf8.encode(s.files['refino.yaml'] ?? ''))
        .toString(),
  };
  return sha256.convert(utf8.encode(jsonEncode(payload))).toString();
}

/// Try loading a validated snapshot-safe cached audit bundle. Returns `null`
/// on cache miss, corruption, symlink, oversize, or key mismatch.
CachedAudit? readOutcomeCache(String projectRoot, String cacheKey) {
  try {
    final cacheDir = p.join(projectRoot, 'Refino', 'cache');
    final filePath = p.join(cacheDir, '$cacheKey.json');
    if (FileSystemEntity.typeSync(cacheDir, followLinks: false) !=
            FileSystemEntityType.directory ||
        FileSystemEntity.typeSync(filePath, followLinks: false) !=
            FileSystemEntityType.file) {
      return null;
    }
    final f = File(filePath);
    if (f.lengthSync() > _maxCacheBytes) return null;
    final data = jsonDecode(f.readAsStringSync());
    if (data is! Map ||
        data['cacheSchema'] != _cacheSchemaVersion ||
        data['cacheKey'] != cacheKey ||
        data['outcomes'] is! List ||
        data['semanticAnalysis'] is! Map ||
        data['recommendations'] is! Map) {
      return null;
    }
    final outcomes = <RuleOutcome>[];
    for (final raw in data['outcomes'] as List) {
      if (raw is! Map) return null;
      final findings = <Finding>[];
      for (final rf in (raw['findings'] as List? ?? const [])) {
        if (rf is! Map) return null;
        findings.add(
          Finding(
            rf['rule'] as String,
            rf['path'] as String,
            rf['evidence'] as String,
            rf['recommendation'] as String,
            rf['kind'] as String,
            rf['severity'] as String,
            line: rf['line'] as int?,
            column: rf['column'] as int?,
          ),
        );
      }
      final suppressed = <SuppressedFinding>[];
      for (final rs in (raw['suppressed'] as List? ?? const [])) {
        if (rs is! Map) return null;
        final rf = rs['finding'] as Map;
        suppressed.add(
          SuppressedFinding(
            Finding(
              rf['rule'] as String,
              rf['path'] as String,
              rf['evidence'] as String,
              rf['recommendation'] as String,
              rf['kind'] as String,
              rf['severity'] as String,
              line: rf['line'] as int?,
              column: rf['column'] as int?,
            ),
            reason: rs['reason'] as String,
            owner: rs['owner'] as String,
            expiresUtc: rs['expiresUtc'] as String?,
          ),
        );
      }
      outcomes.add(
        RuleOutcome(
          raw['id'] as String,
          raw['status'] as String,
          raw['detail'] as String,
          findings,
          suppressed,
        ),
      );
    }
    return CachedAudit(
      outcomes: outcomes,
      semanticAnalysis: Map<String, dynamic>.from(
        data['semanticAnalysis'] as Map,
      ),
      recommendations: RecommendationPlan.fromJson(
        Map<String, dynamic>.from(data['recommendations'] as Map),
      ),
    );
  } catch (_) {
    return null;
  }
}

/// Atomically persist verified outcomes, semantic summary, and recommendations
/// to `Refino/cache/<cacheKey>.json`. Never caches error outcomes.
void writeOutcomeCache(
  String projectRoot,
  String cacheKey, {
  required List<RuleOutcome> outcomes,
  required Map<String, dynamic> semanticAnalysis,
  required RecommendationPlan recommendations,
}) {
  if (outcomes.any((o) => o.status == 'error')) return;
  try {
    final refino = Directory(p.join(projectRoot, 'Refino'));
    if (FileSystemEntity.typeSync(refino.path, followLinks: false) ==
        FileSystemEntityType.link) {
      return;
    }
    final cacheDir = Directory(p.join(refino.path, 'cache'));
    if (!cacheDir.existsSync()) cacheDir.createSync(recursive: true);
    if (FileSystemEntity.typeSync(cacheDir.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return;
    }
    // Bound cache directory size to at most 20 recent snapshots.
    final existing =
        cacheDir
            .listSync(followLinks: false)
            .whereType<File>()
            .where((f) => f.path.endsWith('.json'))
            .toList()
          ..sort(
            (a, b) => b.statSync().modified.compareTo(a.statSync().modified),
          );
    for (final old in existing.skip(19)) {
      try {
        old.deleteSync();
      } catch (_) {}
    }

    final payload = {
      'cacheSchema': _cacheSchemaVersion,
      'cacheKey': cacheKey,
      'createdUtc': DateTime.now().toUtc().toIso8601String(),
      'semanticAnalysis': semanticAnalysis,
      'recommendations': recommendations.toJson(),
      'outcomes': [
        for (final o in outcomes)
          {
            'id': o.id,
            'status': o.status,
            'detail': o.detail,
            'findings': [
              for (final f in o.findings)
                {
                  'rule': f.rule,
                  'path': f.path,
                  'evidence': f.evidence,
                  'recommendation': f.recommendation,
                  'kind': f.kind,
                  'severity': f.severity,
                  if (f.line != null) 'line': f.line,
                  if (f.column != null) 'column': f.column,
                },
            ],
            'suppressed': [
              for (final sf in o.suppressed)
                {
                  'finding': {
                    'rule': sf.finding.rule,
                    'path': sf.finding.path,
                    'evidence': sf.finding.evidence,
                    'recommendation': sf.finding.recommendation,
                    'kind': sf.finding.kind,
                    'severity': sf.finding.severity,
                    if (sf.finding.line != null) 'line': sf.finding.line,
                    if (sf.finding.column != null) 'column': sf.finding.column,
                  },
                  'reason': sf.reason,
                  'owner': sf.owner,
                  if (sf.expiresUtc != null) 'expiresUtc': sf.expiresUtc,
                },
            ],
          },
      ],
    };
    final tmp = File(p.join(cacheDir.path, '.$cacheKey.$pid.tmp'));
    tmp.writeAsStringSync(jsonEncode(payload), flush: true);
    tmp.renameSync(p.join(cacheDir.path, '$cacheKey.json'));
  } catch (_) {}
}

/// Compute changed files relative to Git [baseline] (default `HEAD`) plus
/// reverse import closure of local Dart files affected by those changes.
Future<Set<String>> changedFilesClosure(
  Snapshot s, {
  String baseline = 'HEAD',
}) async {
  if (!RegExp(r'^[A-Za-z0-9_./~^-]{1,128}$').hasMatch(baseline)) {
    throw StateError('Invalid --baseline Git reference.');
  }
  final diff = await Process.run(
    'git',
    ['diff', '--name-only', baseline],
    workingDirectory: s.root,
    runInShell: false,
  ).timeout(const Duration(seconds: 15));
  if (diff.exitCode != 0) {
    throw StateError(
      'Unable to compute --changed file set against Git baseline "$baseline".',
    );
  }
  final untracked = await Process.run(
    'git',
    ['ls-files', '--others', '--exclude-standard'],
    workingDirectory: s.root,
    runInShell: false,
  ).timeout(const Duration(seconds: 15));

  final seeds = <String>{
    for (final line in diff.stdout.toString().split('\n'))
      if (line.trim().isNotEmpty) slash(line.trim()),
    if (untracked.exitCode == 0)
      for (final line in untracked.stdout.toString().split('\n'))
        if (line.trim().isNotEmpty) slash(line.trim()),
  };

  // Reverse import closure so files importing changed files are also reviewed.
  final reverse = <String, Set<String>>{};
  for (final edge in importEdges(s)) {
    final target = localTarget(s, edge);
    if (target != null) {
      reverse.putIfAbsent(target, () => {}).add(edge.source.path);
    }
  }
  final closure = <String>{...seeds};
  final queue = seeds.toList();
  for (var i = 0; i < queue.length && closure.length < 10000; i++) {
    for (final dep in reverse[queue[i]] ?? const <String>{}) {
      if (closure.add(dep)) queue.add(dep);
    }
  }
  return closure;
}
