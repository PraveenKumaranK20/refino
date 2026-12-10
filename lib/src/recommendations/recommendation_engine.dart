import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../discovery.dart';
import '../model.dart';
import '../semantic/semantic_engine.dart';
import 'context_engine.dart';
import 'recommendation_model.dart';
import 'solution_registry.dart';
import 'specialized_engine.dart';
import 'structural_engine.dart';

List<String> _strings(dynamic value) =>
    value is List ? value.whereType<String>().toList() : [];
List<String> _unique(Iterable<String> values) =>
    values.where((x) => x.isNotEmpty).toSet().toList();
String _id(String key) =>
    'REC-${sha256.convert(utf8.encode(key)).toString().substring(0, 20)}';
const _severity = {'critical': 4, 'high': 3, 'medium': 2, 'low': 1, 'info': 0};
int _rank(String value) => _severity[value] ?? 0;
String _findingKey(Finding f) => jsonEncode([
  f.rule,
  f.path,
  f.line,
  f.column,
  f.kind,
  f.severity,
  f.evidence,
]);

/// Pure evaluation of an already-collected snapshot and outcomes. Never writes
/// source, executes validation, selects unverified package versions or invokes AI.
RecommendationPlan recommend(
  Snapshot snapshot,
  List<RuleOutcome> outcomes, {
  SemanticScan? semantic,
}) {
  final context = RecommendationContext(snapshot, semantic: semantic),
      groups = <String, List<Finding>>{},
      seen = <String>{};
  final tasks = <EvidenceTask>[];
  final semanticIncoming = <String, Set<String>>{};
  if (semantic != null) {
    for (final ref in semantic.references) {
      final target = semantic.symbols[ref.target]?.path;
      if (target != null && target != ref.path)
        semanticIncoming.putIfAbsent(target, () => {}).add(ref.path);
    }
  }
  if (semantic != null) {
    context.summary['semanticRelationshipStatus'] = semantic.detail;
    final virtual = semantic.extended['virtualDispatchCandidates'];
    if (virtual is List) {
      for (final raw in virtual) {
        final row = mapOf(raw), site = row['site'], targets = row['targets'];
        if (site is! String || targets is! List) continue;
        final split = site.lastIndexOf(':');
        if (split < 1) continue;
        final from = site.substring(0, split);
        if (!semantic.resolvedPaths.contains(from)) continue;
        for (final target in targets.whereType<String>()) {
          final path = semantic.symbols[target]?.path;
          if (path != null && path != from)
            semanticIncoming.putIfAbsent(path, () => {}).add(from);
        }
      }
    }
  }
  for (final o in outcomes) {
    final knowledge = solutionRegistry[o.id];
    if (o.status == 'partial' ||
        o.status == 'not_assessed' ||
        o.status == 'error') {
      tasks.add(
        EvidenceTask(
          o.id,
          knowledge?['title']?.toString() ?? o.id,
          o.status,
          o.detail,
          knowledge?['requiredFacts']?.toString() ??
              'Review rule contract and missing evidence.',
          _strings(knowledge?['validation']),
          _strings(knowledge?['references']),
        ),
      );
    }
    for (final f in o.findings) {
      final key = _findingKey(f);
      if (!seen.add(key)) continue;
      final group = structuralRules.contains(f.rule) ? 'move:${f.path}' : key;
      groups.putIfAbsent(group, () => []).add(f);
    }
  }
  final moves = <String, StructuralProposal>{};
  for (final e in groups.entries) {
    if (e.key.startsWith('move:'))
      moves[e.key] = proposeRelocation(context, e.value.first.path, e.value);
  }
  // Multiple plans can propose the same destination, including case-only
  // conflicts, or involve overlapping directory and file moves. Block rather
  // than inventing a safe combined patch. Compare only structural actions.
  final extra = <String, Set<String>>{},
      targets = <String, List<String>>{},
      bySource = <String, String>{};
  for (final e in moves.entries) {
    targets.putIfAbsent(e.value.to.toLowerCase(), () => []).add(e.key);
    bySource[e.value.from.toLowerCase()] = e.key;
  }
  void flag(String key, String reason) =>
      extra.putIfAbsent(key, () => {}).add(reason);
  for (final group in targets.values.where((x) => x.length > 1)) {
    for (final key in group)
      flag(
        key,
        'Multiple relocation plans propose the same destination; choose a unique target before proceeding.',
      );
  }
  // Detect ancestor overlap without quadratic scanning.
  for (final e in moves.entries) {
    for (final path in [e.value.from, e.value.to]) {
      final parts = path.toLowerCase().split('/');
      for (var i = 1; i < parts.length; i++) {
        final parent = parts.take(i).join('/'), other = bySource[parent];
        if (other != null && other != e.key) {
          flag(
            e.key,
            'Overlaps another directory relocation; coordinate changes and rerun audit.',
          );
          flag(
            other,
            'Overlaps a descendant relocation; coordinate changes and rerun audit.',
          );
        }
      }
    }
    for (final path in e.value.affected) {
      final other = bySource[path.toLowerCase()];
      if (other != null && other != e.key) {
        flag(
          e.key,
          'A known reference is also scheduled for relocation; recompute both previews together.',
        );
        flag(
          other,
          'Another proposed relocation affects this path; recompute previews together.',
        );
      }
    }
  }
  final actions = <Recommendation>[];
  final reviewByPath = <String, List<String>>{};
  for (final e in groups.entries) {
    if (!moves.containsKey(e.key))
      reviewByPath.putIfAbsent(e.value.first.path, () => []).add(_id(e.key));
  }
  for (final entry in groups.entries) {
    final findings = entry.value.toList()
      ..sort((a, b) => _findingKey(a).compareTo(_findingKey(b)));
    final f = findings.first,
        ids = _unique(findings.map((x) => x.rule))..sort(),
        know = ids
            .map((id) => solutionRegistry[id])
            .whereType<Map<String, dynamic>>()
            .toList();
    final severity = findings
        .map((x) => x.severity)
        .reduce((a, b) => _rank(a) >= _rank(b) ? a : b);
    final classification = findings.every((x) => x.kind == 'confirmed')
        ? 'confirmed'
        : findings.every((x) => x.kind == 'observation')
        ? 'observation'
        : 'candidate';
    final move = moves[entry.key];
    final advice = move == null ? specializedAdvice(context, f) : null;
    final conflicts = [...?move?.conflicts, ...?extra[entry.key]];
    final proposal = move == null
        ? (advice?.proposal ?? <String, dynamic>{})
        : <String, dynamic>{
            ...move.toJson(),
            'status': conflicts.isEmpty ? 'review_candidate' : 'blocked',
            'conflicts': _unique(conflicts),
          };
    final affected = _unique([
      f.path,
      ...(move?.affected ?? advice?.affected ?? context.related(f.path)),
      ...?semanticIncoming[f.path],
    ])..sort();
    final prerequisites = _unique([
      ...know.map((k) => 'Review exception: ${k['exceptions']}'),
      ...?advice?.prerequisites,
      ...conflicts,
      if (move != null && (reviewByPath[f.path]?.isNotEmpty ?? false)) 'Review the other findings on this source file first; regenerate the relocation preview after any edits.',
    ]);
    final level = move != null
        ? 'relationship_aware'
        : advice?.level ?? 'rule_based';
    final isEvidence = know.any(
      (k) => _strings(k['evidenceModes']).any((m) => m != 'S' && m != 'C'),
    );
    final risk =
        move != null ||
            f.rule.startsWith('E') ||
            f.rule.startsWith('A') ||
            f.rule.startsWith('P')
        ? 'review_required'
        : 'not_estimated';
    final cause = move != null
        ? 'Recorded naming or placement condition; class responsibility and appropriate destination are not fully resolved.'
        : advice?.proposal['type'] == 'lifecycle_review'
        ? 'Potential missing owner cleanup; resolved ownership and inherited behavior require review.'
        : advice?.proposal['type'] == 'cycle_review'
        ? 'Literal directed cycle in the inventoried import/export graph; runtime impact is not established.'
        : advice?.proposal['type'] == 'dependency_review'
        ? 'Recorded dependency declaration or usage condition; runtime need and compatible resolution require review.'
        : classification == 'confirmed'
        ? 'Recorded detector condition: review evidence; deeper cause is not established.'
        : 'Potential cause only; available evidence does not establish root cause.';
    // No numerical risk/effort estimates: no validated complexity model exists.
    actions.add(
      Recommendation(
        id: _id(entry.key),
        title: move != null
            ? 'Review structural change'
            : know.isEmpty
            ? f.rule
            : know.first['title'].toString(),
        path: f.path,
        severity: severity,
        classification: classification,
        level: level,
        status: conflicts.isNotEmpty
            ? 'blocked'
            : classification == 'observation'
            ? 'investigate'
            : 'review',
        confidence: classification == 'confirmed'
            ? 'detector_confirmed; solution unverified'
            : 'limited; review required',
        risk: risk,
        effort: 'not_estimated',
        rootCause: cause,
        guidance: move != null
            ? 'Review ${move.from} → ${move.to}. ${move.reasons.join(' ')}'
            : advice?.guidance ?? f.recommendation,
        rules: ids,
        evidence: _unique(
          findings.map(
            (x) =>
                '${x.rule} ${x.path}${x.line == null ? '' : ':${x.line}:${x.column ?? 1}'} — ${x.evidence}',
          ),
        ),
        affectedFiles: affected,
        validation: _unique(know.expand((k) => _strings(k['validation']))),
        prerequisites: prerequisites,
        alternatives: _unique([
          ...?(advice?.alternatives),
          if (move != null) 'Keep existing placement/name if justified by explicit project convention; document the exception.',
          ...know.map((k) => 'Catalog guidance: ${k['guidance']}'),
        ]),
        limitations: _unique([
          'No edits or executable patch produced. Suggested changes require review and revalidation.',
          'Affected files include known literal relationships and available resolved reference sites, not a complete runtime or native/build reference graph.',
          if (!snapshot.complete) 'Source inventory incomplete.',
          if (isEvidence) 'Additional evidence may be needed; collection/provenance is not guaranteed.',
          if (move != null) 'Conditional branches, generated sources, parts, public consumers and build references may need separate review.',
        ]),
        references: _unique(know.expand((k) => _strings(k['references']))),
        dependsOn: move == null
            ? const []
            : (_unique(reviewByPath[f.path] ?? const <String>[])..sort()),
        proposal: proposal,
      ),
    );
  }
  // Stable severity-first ordering inside actionable vs blocked/investigate
  // buckets. It is not a claim of optimal scheduling or measured risk.
  int bucket(Recommendation a) => a.status == 'blocked'
      ? 2
      : a.status == 'investigate'
      ? 1
      : 0;
  actions.sort((a, b) {
    var order = bucket(a).compareTo(bucket(b));
    if (order != 0) return order;
    order = _rank(b.severity).compareTo(_rank(a.severity));
    if (order != 0) return order;
    order = (a.classification == 'confirmed' ? 0 : 1).compareTo(
      b.classification == 'confirmed' ? 0 : 1,
    );
    if (order != 0) return order;
    order = a.path.compareTo(b.path);
    return order == 0 ? a.id.compareTo(b.id) : order;
  });
  // Only relocation actions have dependencies on non-relocation reviews.
  // Move them after their prerequisites without changing priority among peers.
  final emitted = <String>{},
      ordered = <Recommendation>[],
      deferred = <Recommendation>[];
  for (final a in actions) {
    if (a.dependsOn.every(emitted.contains)) {
      ordered.add(a);
      emitted.add(a.id);
    } else {
      deferred.add(a);
    }
  }
  for (final a in deferred) {
    ordered.add(a);
    emitted.add(a.id);
  }
  tasks.sort((a, b) => a.ruleId.compareTo(b.ruleId));
  return RecommendationPlan(ordered, tasks, context.summary);
}
