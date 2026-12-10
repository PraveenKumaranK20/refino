import 'package:analyzer/dart/ast/ast.dart';
import 'package:path/path.dart' as p;

import '../discovery.dart';
import '../engines.dart';
import '../semantic/semantic_engine.dart';

/// Snapshot-scoped, literal relationship index, not a resolved call graph.
class RecommendationContext {
  final Snapshot snapshot;
  final SemanticScan? semantic;
  final Map<String, SourceUnit> units;
  final Map<String, Set<String>> incoming = {}, outgoing = {};
  final Map<String, List<ImportEdge>> incomingEdges = {}, sourceEdges = {};
  final Map<String, Set<String>> casePaths = {}, packageUsers = {};
  final Map<String, List<String>> cycles = {};
  late final Map<String, dynamic> summary;
  RecommendationContext(this.snapshot, {this.semantic})
    : units = {for (final u in snapshot.units) u.path: u} {
    final s = snapshot;
    for (final path in {...s.entries, ...s.directories}) {
      casePaths.putIfAbsent(path.toLowerCase(), () => {}).add(path);
    }
    for (final edge in importEdges(s)) {
      sourceEdges.putIfAbsent(edge.source.path, () => []).add(edge);
      final pkg = packageOf(edge.uri);
      if (pkg != null)
        packageUsers.putIfAbsent(pkg, () => {}).add(edge.source.path);
      final t = localTarget(s, edge);
      if (t == null) continue;
      outgoing.putIfAbsent(edge.source.path, () => {}).add(t);
      incoming.putIfAbsent(t, () => {}).add(edge.source.path);
      incomingEdges.putIfAbsent(t, () => []).add(edge);
    }
    if (semantic != null) {
      for (final entry in semantic!.packageReferences.entries) {
        packageUsers.putIfAbsent(entry.key, () => {}).addAll(entry.value);
      }
    }
    for (final component in stronglyConnected(outgoing)) {
      if (component.length > 1 ||
          outgoing[component.single]?.contains(component.single) == true) {
        // Only the representative path is used by the current detector.
        cycles[component.first] = component;
      }
    }
    final featureFolders =
        s.directories
            .where((d) => RegExp(r'^lib/features/[^/]+$').hasMatch(d))
            .toList()
          ..sort();
    final layerFolders =
        s.directories
            .where(
              (d) => RegExp(
                r'^lib/(data|domain|presentation|screens|controllers|services|models|repositories|widgets)$',
              ).hasMatch(d),
            )
            .toList()
          ..sort();
    summary = {
      'projectType': s.flutter ? 'Flutter' : 'Dart',
      'layoutCandidate': featureFolders.isNotEmpty && layerFolders.isNotEmpty
          ? 'mixed feature/layer folders'
          : featureFolders.isNotEmpty
          ? 'feature-first folder candidate'
          : layerFolders.isNotEmpty
          ? 'layer-oriented folder candidate'
          : 'custom or unknown',
      'featureFolders': featureFolders,
      'layerFolders': layerFolders,
      'sourceInventoryComplete': s.complete,
      'relationshipType': 'literal import/export, including conditional alternatives; resolved reference and candidate dispatch information used separately where available',
      'knownStatePackages':
          s.deps.keys
              .where(
                {
                  'get',
                  'bloc',
                  'flutter_bloc',
                  'provider',
                  'riverpod',
                  'flutter_riverpod',
                  'mobx',
                  'flutter_mobx',
                }.contains,
              )
              .toList()
            ..sort(),
      'partLibrariesPresent': s.units.any(hasParts),
      'sourceSnapshot': s.digest,
    };
  }
  static bool hasParts(SourceUnit u) =>
      u.unit.directives.any((d) => d is PartDirective || d is PartOfDirective);
  List<String> related(String path) =>
      ({path, ...?incoming[path], ...?outgoing[path]}.toList()..sort());
  bool hasCollision(String old, String target) =>
      (casePaths[target.toLowerCase()] ?? <String>{}).any((x) => x != old);
  List<String> directImporters(String path) =>
      (incoming[path] ?? <String>{}).toList()..sort();
  bool safeTarget(String path) =>
      !path.startsWith('/') &&
      !path.contains('\\') &&
      !path.contains(':') &&
      !path
          .split('/')
          .any(
            (v) =>
                v.isEmpty ||
                v == '.' ||
                v == '..' ||
                !RegExp(r'^[A-Za-z0-9_.-]+$').hasMatch(v),
          ) &&
      p.posix.normalize(path) == path;

  /// Representative actual cycle, found by BFS from representative neighbors.
  /// Bounded at 10k visited nodes; never report sorted component as a path.
  List<String> representativeCycle(String start) {
    final component = cycles[start];
    if (component == null) return [];
    final allowed = component.toSet();
    final queue = <String>[start],
        parents = <String, String>{},
        seen = <String>{start};
    for (var i = 0; i < queue.length && i < 10000; i++) {
      final node = queue[i];
      final next =
          (outgoing[node] ?? <String>{}).where(allowed.contains).toList()
            ..sort();
      for (final n in next) {
        if (n == start) {
          final reversed = <String>[node];
          var current = node;
          while (current != start) {
            current = parents[current]!;
            reversed.add(current);
          }
          return [...reversed.reversed, start];
        }
        if (seen.add(n)) {
          parents[n] = node;
          queue.add(n);
        }
      }
    }
    return [];
  }
}
