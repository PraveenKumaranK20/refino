import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:path/path.dart' as p;

import 'discovery.dart';

class DiagnosticFact {
  final String path, code, severity;
  final int line, column;
  final bool official;
  const DiagnosticFact(
    this.path,
    this.code,
    this.severity,
    this.line,
    this.column,
    this.official,
  );
}

class DiagnosticScan {
  final List<DiagnosticFact> facts;
  final String detail;
  final bool complete, official;
  const DiagnosticScan(this.facts, this.detail, this.complete, this.official);
}

// No analyzer plugins are launched by this adapter. Only the embedded analyzer
// is used. Its language version and lint registry can differ from the host SDK.
Future<DiagnosticScan> embeddedDiagnostics(Snapshot s) async {
  if (!s.packageConfigPresent)
    return const DiagnosticScan(
      [],
      'No local package configuration; run pub get before semantic analysis.',
      false,
      false,
    );
  if (s.manifest['resolution'] == 'workspace' ||
      s.manifest.containsKey('workspace'))
    return const DiagnosticScan(
      [],
      'Workspace semantic analysis deferred.',
      false,
      false,
    );
  final facts = <DiagnosticFact>[];
  AnalysisContextCollection? collection;
  var skipped = 0;
  try {
    collection = AnalysisContextCollection(includedPaths: [s.root]);
    final allowed = s.units
        .where((u) => u.handwritten)
        .map((u) => p.normalize(p.join(s.root, u.path)))
        .toSet();
    for (final context in collection.contexts) {
      final paths =
          context.contextRoot
              .analyzedFiles()
              .where((f) => allowed.contains(p.normalize(f)))
              .toList()
            ..sort();
      for (final path in paths) {
        try {
          final result = await context.currentSession.getErrors(path);
          if (result is! ErrorsResult) {
            skipped++;
            continue;
          }
          final rel = slash(p.relative(path, from: s.root));
          for (final e in result.diagnostics) {
            final loc = result.lineInfo.getLocation(e.offset);
            final code = e.diagnosticCode.lowerCaseName;
            if (!RegExp(r'^[a-z0-9_]+$').hasMatch(code)) continue;
            facts.add(
              DiagnosticFact(
                rel,
                code,
                e.severity.name.toLowerCase(),
                loc.lineNumber,
                loc.columnNumber,
                false,
              ),
            );
          }
        } catch (_) {
          skipped++;
        }
      }
    }
  } catch (_) {
    return DiagnosticScan(
      facts,
      'Embedded analyzer failed; no host SDK equivalence claimed.',
      false,
      false,
    );
  } finally {
    if (collection != null) {
      try {
        await collection.dispose();
      } catch (_) {}
    }
  }
  return DiagnosticScan(
    facts,
    'Embedded analyzer diagnostics; host SDK severity/options and lint/plugin equivalence not established. Failed units: $skipped.',
    false,
    false,
  );
}

// The caller must explicitly authorize external SDK execution. No shell,
// project builds, tests, pub upgrade, or network calls are made by Refino.
Future<DiagnosticScan> officialDiagnostics(Snapshot s) async {
  if (!s.packageConfigPresent)
    return const DiagnosticScan(
      [],
      'No local package configuration; run pub get first.',
      false,
      true,
    );
  final out = <String>[], err = <String>[];
  var bytes = 0, truncated = false;
  Process? process;
  try {
    process = await Process.start(
      Platform.resolvedExecutable,
      ['analyze', '--format=machine', s.root],
      workingDirectory: s.root,
      runInShell: false,
    );
    Future<void> consume(Stream<List<int>> stream, List<String> target) async {
      await for (final line
          in stream
              .transform(const Utf8Decoder(allowMalformed: true))
              .transform(const LineSplitter())) {
        bytes += line.length;
        if (bytes < 8 * 1024 * 1024) {
          target.add(line);
        } else {
          truncated = true;
        }
      }
    }

    final done = Future.wait([
      consume(process.stdout, out),
      consume(process.stderr, err),
    ]);
    final exit = await process.exitCode.timeout(
      const Duration(minutes: 5),
      onTimeout: () {
        process?.kill();
        return -1;
      },
    );
    await done.timeout(const Duration(seconds: 15));
    final facts = <DiagnosticFact>[],
        allowed = s.units
            .where((u) => u.handwritten)
            .map((u) => u.path)
            .toSet(),
        seen = <String>{};
    var malformed = 0;
    for (final line in [...out, ...err]) {
      if (!RegExp(r'^(ERROR|WARNING|INFO)\|').hasMatch(line)) continue;
      final parts = splitMachine(line);
      if (parts.length < 8) {
        malformed++;
        continue;
      }
      final raw = parts[3],
          path = slash(
            p.relative(
              p.isAbsolute(raw) ? raw : p.join(s.root, raw),
              from: s.root,
            ),
          );
      final code = parts[2].toLowerCase(),
          l = int.tryParse(parts[4]),
          c = int.tryParse(parts[5]);
      if (!allowed.contains(path)) continue;
      if (l == null || c == null || !RegExp(r'^[a-z0-9_]+$').hasMatch(code)) {
        malformed++;
        continue;
      }
      final key = '$path:$l:$c:$code';
      if (!seen.add(key)) continue;
      facts.add(DiagnosticFact(path, code, parts[0].toLowerCase(), l, c, true));
    }
    final ok =
        !truncated &&
        malformed == 0 &&
        (exit == 0 ||
            ((exit == 1 || exit == 2 || exit == 3) && facts.isNotEmpty));
    return DiagnosticScan(
      facts,
      'Host SDK machine diagnostics; exit $exit; malformed records $malformed; output truncated $truncated. Raw diagnostic text omitted for privacy.',
      ok,
      true,
    );
  } catch (_) {
    process?.kill();
    return const DiagnosticScan(
      [],
      'Host SDK analyzer execution failed or timed out.',
      false,
      true,
    );
  }
}

List<String> splitMachine(String value) {
  final out = <String>[];
  var buf = StringBuffer();
  for (var i = 0; i < value.length; i++) {
    final ch = value[i];
    if (ch == '\\' &&
        i + 1 < value.length &&
        (value[i + 1] == '|' || value[i + 1] == '\\')) {
      buf.write(value[++i]);
      continue;
    }
    if (ch == '|') {
      out.add(buf.toString());
      buf = StringBuffer();
    } else {
      buf.write(ch);
    }
  }
  out.add(buf.toString());
  return out;
}
