import 'package:path/path.dart' as p;

import '../discovery.dart';
import '../engines.dart';
import '../model.dart';
import 'context_engine.dart';

const fileMoveRules = {'D09-01', 'A04-01', 'A04-02', 'A05-01'};
const structuralRules = {...fileMoveRules, 'A05-02'};

class StructuralProposal {
  final String from, to, status;
  final List<String> reasons, affected, conflicts;
  final List<Map<String, dynamic>> references;
  const StructuralProposal(
    this.from,
    this.to,
    this.status,
    this.reasons,
    this.affected,
    this.conflicts,
    this.references,
  );
  Map<String, dynamic> toJson() => {
    'type': 'relocation_preview',
    'from': from,
    'to': to,
    'status': status,
    'before': from,
    'after': to,
    'reasons': reasons,
    'affectedFiles': affected,
    'conflicts': conflicts,
    'literalReferencePreviews': references,
    'caseOnly': from != to && from.toLowerCase() == to.toLowerCase(),
    'notes': 'Paths are candidates only. No edits, patches or file operations are performed.',
  };
}

String? normalizedName(String input) {
  final result = snake(input)
      .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
      .replaceAll(RegExp('_+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  if (!RegExp(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$').hasMatch(result)) return null;
  // Cross-platform reserved device names.
  if (RegExp(r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$').hasMatch(result))
    return null;
  return result;
}

/// Merge related filename and placement findings for the same source file.
/// Prefer a single proposed destination, never blindly execute either change.
StructuralProposal proposeRelocation(
  RecommendationContext c,
  String path,
  List<Finding> findings,
) {
  final s = c.snapshot,
      ids = findings.map((f) => f.rule).toSet(),
      reasons = <String>[],
      conflicts = <String>[];
  final u = c.units[path];
  final isFolder = ids.contains('A05-02');
  var parent = p.posix.dirname(path),
      base = isFolder
          ? p.posix.basename(path)
          : p.posix.basenameWithoutExtension(path);
  if (isFolder) {
    final name = normalizedName(base);
    if (name == null) {
      conflicts.add('No unambiguous cross-platform folder name.');
    } else {
      base = name;
      reasons.add('Normalize configured folder casing.');
    }
  } else {
    if (u == null || !u.handwritten || !u.parseOk) {
      conflicts.add('Source is unavailable, generated or not parseable.');
    }
    if (ids.contains('D09-01')) {
      final name = normalizedName(base);
      if (name == null) {
        conflicts.add('No valid normalized filename.');
      } else {
        base = name;
        reasons.add('Normalize Dart filename convention.');
      }
    }
    final primary = u == null ? null : primaryClass(u);
    if (ids.contains('A04-01') || ids.contains('A05-01')) {
      final proposed = primary == null ? null : normalizedName(primary);
      if (proposed == null) {
        conflicts.add('No unambiguous primary class name.');
      } else {
        base = proposed;
        reasons.add(
          'Primary public class $primary suggests a more descriptive filename; verify project conventions.',
        );
      }
    }
    if (ids.contains('A04-02')) {
      final resolvedRole = c.semantic?.primaryRoles[path];
      final inferredRole = primary == null ? null : roleFor(primary);
      if (resolvedRole != null &&
          inferredRole != null &&
          resolvedRole != inferredRole &&
          !(resolvedRole == 'widget' && inferredRole == 'screen')) {
        conflicts.add(
          'Resolved framework role and class suffix disagree; determine intended responsibility before relocating.',
        );
      }
      final role = resolvedRole == 'widget' && inferredRole == 'screen'
          ? 'screen'
          : resolvedRole ?? inferredRole;
      if (role == null) {
        conflicts.add('No supported role classification.');
      } else {
        final targetFolder = p.posix.join(
          p.posix.dirname(parent),
          role == 'repository' ? 'repositories' : '${role}s',
        );
        if (!s.directories.contains(targetFolder)) {
          conflicts.add('Expected sibling role folder does not exist.');
        } else {
          parent = targetFolder;
          reasons.add(
            resolvedRole == null
                ? 'Existing sibling role folder matches the class suffix; semantic responsibility still needs review.'
                : 'Existing sibling folder matches resolved framework role; business responsibility and project conventions still require review.',
          );
        }
      }
    }
  }
  final dest = p.posix.join(parent, isFolder ? base : '$base.dart');
  if (!c.safeTarget(dest) || !c.safeTarget(path))
    conflicts.add('Unsupported or unsafe project-relative path.');
  if (dest == path) conflicts.add('No distinct destination could be derived.');
  if (c.hasCollision(path, dest))
    conflicts.add(
      'Destination conflicts with an existing file/directory, including case-insensitive names.',
    );
  if (!s.complete)
    conflicts.add(
      'Inventory incomplete; references and collision checks may be missing.',
    );
  if (isFolder) {
    // Directory moves require descendant/part/build reference rewriting, outside this preview.
    conflicts.add(
      'Directory-wide relocation is a manual-review operation; descendant and build references are not rewritten.',
    );
  } else if (u != null && RecommendationContext.hasParts(u)) {
    conflicts.add(
      'Part/part-of library detected; generated and library references require manual review.',
    );
  }
  final affected = <String>{path};
  final refs = <Map<String, dynamic>>[];
  if (isFolder) {
    for (final item in s.units.where((x) => x.path.startsWith('$path/'))) {
      affected.add(item.path);
      affected.addAll(c.directImporters(item.path));
    }
  } else {
    final edgeKeys = <String>{};
    final edges = [...?c.incomingEdges[path], ...?c.sourceEdges[path]];
    for (final edge in edges) {
      final source = edge.source.path, target = localTarget(s, edge);
      if (target == null) continue;
      final key = '$source:${edge.offset}:$target';
      if (!edgeKeys.add(key)) continue;
      if (edge.source.handwritten == false)
        conflicts.add(
          'Generated import/export reference exists; regenerate instead of editing generated code.',
        );
      final newSource = source == path ? dest : source,
          newTarget = target == path ? dest : target;
      final String? replacement;
      if (edge.uri.startsWith('package:')) {
        replacement = newTarget.startsWith('lib/')
            ? 'package:${s.name}/${newTarget.substring(4)}'
            : null;
      } else {
        replacement = p.posix.relative(
          newTarget,
          from: p.posix.dirname(newSource),
        );
      }
      affected.add(source);
      // Only structured paths; no source text or arbitrary URI content emitted.
      if (replacement == null) {
        conflicts.add(
          'Package reference would leave lib/; review library visibility.',
        );
        continue;
      }
      if (replacement != edge.uri)
        refs.add({
          'file': source,
          'line': edge.source.line(edge.offset),
          'targetBefore': target,
          'targetAfter': newTarget,
          'suggestedUri': replacement,
          'kind': 'literal import/export or conditional branch',
        });
    }
  }
  return StructuralProposal(
    path,
    dest,
    conflicts.isEmpty ? 'review_candidate' : 'blocked',
    reasons,
    affected.toList()..sort(),
    conflicts.toSet().toList()..sort(),
    refs,
  );
}
