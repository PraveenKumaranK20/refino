import 'package:analyzer/dart/ast/ast.dart';

import '../discovery.dart';
import '../engines.dart';
import '../model.dart';
import 'context_engine.dart';

class ContextualAdvice {
  final String level, guidance;
  final Map<String, dynamic> proposal;
  final List<String> affected, alternatives, prerequisites;
  const ContextualAdvice(
    this.level,
    this.guidance, {
    this.proposal = const {},
    this.affected = const [],
    this.alternatives = const [],
    this.prerequisites = const [],
  });
}

const resourceRules = {
  'F03-01',
  'F03-02',
  'F04-02',
  'F08-01',
  'D06-02',
  'P02-01',
};
final _identifier = RegExp(r'^[a-zA-Z_$][a-zA-Z0-9_$]*$');

ContextualAdvice? specializedAdvice(RecommendationContext c, Finding f) {
  final s = c.snapshot, u = c.units[f.path];
  if (resourceRules.contains(f.rule) &&
      u != null &&
      u.parseOk &&
      f.line != null) {
    final matches =
        <
          ({ClassDeclaration owner, VariableDeclaration field, String method})
        >[];
    for (final owner in u.unit.declarations.whereType<ClassDeclaration>()) {
      for (final v in fields(owner)) {
        if (u.line(v.offset) != f.line ||
            (f.column != null && u.column(v.offset) != f.column))
          continue;
        final init = v.initializer, type = simpleType(init);
        String? cleanup;
        if (f.rule == 'F03-01' &&
            {
              'TextEditingController',
              'FocusNode',
              'ScrollController',
              'PageController',
              'AnimationController',
            }.contains(type))
          cleanup = 'dispose';
        if (f.rule == 'F03-02' &&
            init is MethodInvocation &&
            init.methodName.name == 'listen')
          cleanup = 'cancel';
        if (f.rule == 'F04-02' && type == 'AppLifecycleListener')
          cleanup = 'dispose';
        if (f.rule == 'F08-01' && type == 'AnimationController')
          cleanup = 'dispose';
        if (f.rule == 'D06-02' && type == 'ReceivePort') cleanup = 'close';
        if (f.rule == 'P02-01' && type == 'Timer') cleanup = 'cancel';
        if (cleanup != null &&
            _identifier.hasMatch(v.name.lexeme) &&
            _identifier.hasMatch(className(owner)))
          matches.add((owner: owner, field: v, method: cleanup));
      }
    }
    if (matches.length == 1) {
      final m = matches.single,
          name = m.field.name.lexeme,
          owner = className(m.owner);
      final existing = methods(m.owner)
          .where((x) => {'dispose', 'close', 'onClose'}.contains(x.name.lexeme))
          .map((x) => x.name.lexeme)
          .toList();
      return ContextualAdvice(
        'parameterized',
        'Review ownership of $name in $owner. If owned, release it exactly once at the correct lifecycle boundary.',
        affected: [f.path],
        prerequisites: [
          'Confirm resolved type, exclusive ownership, inherited cleanup, late initialization and correct lifecycle contract.',
        ],
        alternatives: [
          'If the object is borrowed, keep cleanup with its actual owner.',
          'If cleanup already delegates to a helper, verify it rather than adding a second release.',
        ],
        proposal: {
          'type': 'lifecycle_review',
          'owner': owner,
          'resource': name,
          'cleanupCall': '$name.${m.method}();',
          'existingCleanupMethods': existing,
          'before': 'A cleanup gap candidate was detected; existing conditional or delegated cleanup may be present. No full ownership proof.',
          'after': f.rule == 'F03-02'
              ? 'Cancel the subscription at its verified ownership boundary; handle asynchronous cancellation and late callbacks.'
              : 'Add the suggested cleanup call only at the verified ownership boundary; preserve superclass requirements.',
          'exampleOnly': true,
        },
      );
    }
  }
  if (f.rule == 'A01-03') {
    final cycle = c.representativeCycle(f.path);
    if (cycle.isNotEmpty)
      return ContextualAdvice(
        'relationship_aware',
        'Review this actual literal import/export cycle. Identify the smallest dependency edge that is harmful; an import cycle alone does not prove runtime failure.',
        affected: c.cycles[f.path] ?? cycle.toSet().toList(),
        alternatives: [
          'Keep an intentional harmless cycle if supported by tests.',
          'Extract a shared contract into an existing appropriate module when that removes the dependency.',
        ],
        prerequisites: [
          'Verify actual target branch and resolved dependency semantics before refactoring.',
        ],
        proposal: {
          'type': 'cycle_review',
          'representativeCycle': cycle,
          'conditionalEdgesUnioned': true,
        },
      );
  }
  if (f.rule == 'A06-02') {
    final owners = (c.incoming[f.path] ?? <String>{})
        .map(featureOf)
        .whereType<String>()
        .toSet();
    final outgoing = (c.outgoing[f.path] ?? <String>{})
        .map(featureOf)
        .whereType<String>()
        .toSet();
    if (owners.length == 1 && outgoing.contains(owners.single))
      return ContextualAdvice(
        'context_aware',
        'Review whether this shared file belongs to feature ${owners.single}. Do not move until all consumers and intended public API are confirmed.',
        affected: c.related(f.path),
        proposal: {
          'type': 'ownership_review',
          'candidateFeature': owners.single,
          'knownConsumers': c.directImporters(f.path),
        },
        alternatives: [
          'Keep it shared and remove the feature-specific dependency if cross-feature use is intended.',
        ],
      );
  }
  if (f.rule == 'E01-01') {
    final relevant = (c.sourceEdges[f.path] ?? <ImportEdge>[])
        .where(
          (edge) =>
              f.line == edge.source.line(edge.offset) &&
              (f.column == null || f.column == edge.source.column(edge.offset)),
        )
        .map((edge) => packageOf(edge.uri))
        .whereType<String>()
        .where((name) => name != s.name && !s.deps.containsKey(name))
        .toSet();
    if (relevant.length == 1) {
      final name = relevant.single;
      return ContextualAdvice(
        'context_aware',
        'If the $name production import is intentional, declare it as a direct production dependency with a compatible version constraint. Otherwise remove the unintended reference.',
        affected: {'pubspec.yaml', ...?c.packageUsers[name]}.toList()..sort(),
        proposal: {
          'type': 'dependency_review',
          'package': name,
          'currentlyDevDependency': s.devDeps.containsKey(name),
          'localResolutionEntry': s.packageNames.contains(name),
          'proposedSection': 'dependencies',
          'version': 'not selected; solver and compatible metadata required',
        },
        alternatives: [
          'Relocate genuinely development-only code outside production sources.',
        ],
        prerequisites: [
          'Confirm package identity and approved source; resolve compatible constraints.',
        ],
      );
    }
  }
  if ({'E02-01', 'E02-02', 'E01-03'}.contains(f.rule)) {
    // Match only a strict name in the detector's own evidence format and validate against manifest facts.
    final pattern = f.rule == 'E02-01'
        ? r'^No literal Dart import/export reference for review-enabled dependency ([a-z][a-z0-9_]*)\.$'
        : f.rule == 'E02-02'
        ? r'^Configured dev-only package ([a-z][a-z0-9_]*) is declared in production dependencies;'
        : r'^Dependency override declared for ([a-z][a-z0-9_]*)\.$';
    final name = RegExp(pattern).firstMatch(f.evidence)?.group(1);
    if (name != null &&
        (s.deps.containsKey(name) ||
            s.devDeps.containsKey(name) ||
            f.rule == 'E01-03')) {
      final users = (c.packageUsers[name] ?? <String>{}).toList()..sort();
      return ContextualAdvice(
        'context_aware',
        f.recommendation,
        affected: {f.path, 'pubspec.yaml', ...users}.toList()..sort(),
        proposal: {
          'type': 'dependency_review',
          'package': name,
          'observedLiteralUsers': users,
          'decision': f.rule == 'E02-01'
              ? 'review_removal'
              : f.rule == 'E02-02'
              ? 'review_dev_dependency'
              : 'review_override',
          'automaticRemoval': false,
        },
        prerequisites: [
          'Check native registration, generators, dynamic use, build hooks, assets and transitive constraints.',
        ],
      );
    }
  }
  if (f.rule == 'P05-01') {
    final raw = RegExp(
      r'^Declared local asset path absent from snapshot: (.+)\.$',
    ).firstMatch(f.evidence)?.group(1);
    if (raw != null && c.safeTarget(raw) && !s.exists(raw)) {
      final candidates =
          s.entries.where((x) => x.toLowerCase() == raw.toLowerCase()).toList()
            ..sort();
      return ContextualAdvice(
        'context_aware',
        'Verify the declared asset path and generation requirements before editing pubspec.yaml.',
        affected: ['pubspec.yaml', ...candidates],
        proposal: {
          'type': 'asset_review',
          'missingPath': raw,
          'caseInsensitiveMatches': candidates,
        },
        alternatives: [
          'Correct the declaration if the case or path is wrong.',
          'Restore or generate the intended asset if it is genuinely missing.',
        ],
      );
    }
  }
  return null;
}
