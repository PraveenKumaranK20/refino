/// Refino workspace presentation & consolidation component (Option C).
///
/// Groups review work by compatible rule, file, known owner, remediation
/// family, classification, and severity without claiming proven common cause
/// or silently discarding distinct occurrence identities.
library;

import 'dart:convert';

import '../catalog.dart';
import '../commands.dart';
import '../model.dart';
import '../recommendations/recommendation_model.dart';

class WorkspaceOccurrence {
  final String id, rule, path, location, kind, severity, evidence;
  final String? owner, remediationKey, recommendationId;
  final String? fingerprint, resource, cleanupCall;
  const WorkspaceOccurrence({
    required this.id,
    required this.rule,
    required this.path,
    required this.location,
    required this.kind,
    required this.severity,
    required this.evidence,
    this.owner,
    this.remediationKey,
    this.recommendationId,
    this.fingerprint,
    this.resource,
    this.cleanupCall,
  });

  Map<String, Object?> toJson() => {
    'id': id,
    if (fingerprint != null) 'fingerprint': fingerprint,
    'rule': rule,
    'path': path,
    'location': location,
    'kind': kind,
    'severity': severity,
    'evidence': evidence,
    'owner': owner,
    'remediationKey': remediationKey,
    'recommendationId': recommendationId,
    if (resource != null) 'resource': resource,
  };
}

class WorkspaceBatch {
  final String key;
  final List<WorkspaceOccurrence> occurrences;
  WorkspaceBatch(this.key, Iterable<WorkspaceOccurrence> values)
    : occurrences = List.unmodifiable(values);
  Map<String, Object?> toJson() => {
    'key': key,
    'rule': occurrences.first.rule,
    'path': occurrences.first.path,
    'owner': occurrences.first.owner,
    'kind': occurrences.first.kind,
    'severity': occurrences.first.severity,
    'grouping': 'Shared rule/file/owner/remediation; not common-cause proof.',
    'occurrences': occurrences.map((o) => o.toJson()).toList(),
  };
}

class WorkspaceResult {
  final List<WorkspaceBatch> batches;
  final List<WorkspaceOccurrence> other;
  final int originalCount;
  WorkspaceResult(
    Iterable<WorkspaceBatch> batches,
    Iterable<WorkspaceOccurrence> other,
    this.originalCount,
  ) : batches = List.unmodifiable(batches),
      other = List.unmodifiable(other);
  Map<String, Object?> toJson() => {
    'originalCount': originalCount,
    'batchCount': batches.length,
    'batches': batches.map((b) => b.toJson()).toList(),
    'other': other.map((o) => o.toJson()).toList(),
  };
}

/// `remediationKey` must be supplied from a compatible remediation family.
/// Unknown remediation, path, or rule is kept as an individual review item.
/// Classification/severity differences never merge. Input occurrences remain intact.
WorkspaceResult consolidateWorkspace(Iterable<WorkspaceOccurrence> input) {
  final groups = <String, List<WorkspaceOccurrence>>{};
  final other = <WorkspaceOccurrence>[];
  final seen = <String>{};
  var count = 0;
  for (final o in input) {
    count++;
    if (o.id.trim().isEmpty || !seen.add(o.id)) {
      throw ArgumentError('Missing or duplicate occurrence identity');
    }
    if (!(const {'candidate', 'confirmed', 'violation'}).contains(o.kind)) {
      other.add(o);
      continue;
    }
    final compatible =
        o.rule.trim().isNotEmpty &&
        o.path.trim().isNotEmpty &&
        (o.remediationKey?.trim().isNotEmpty ?? false);
    // JSON array encoding avoids delimiter/key collisions.
    final key = compatible
        ? jsonEncode([
            o.rule,
            o.path,
            o.owner ?? '',
            o.remediationKey,
            o.kind,
            o.severity,
          ])
        : jsonEncode(['individual', o.id]);
    groups.putIfAbsent(key, () => []).add(o);
  }
  final keys = groups.keys.toList()..sort();
  final batches = keys.map((k) {
    final values = groups[k]!..sort((a, b) => a.id.compareTo(b.id));
    return WorkspaceBatch(k, values);
  }).toList();
  other.sort((a, b) => a.id.compareTo(b.id));
  final retained =
      batches.fold<int>(0, (n, b) => n + b.occurrences.length) + other.length;
  if (retained != count) throw StateError('Occurrence conservation failed');
  return WorkspaceResult(batches, other, count);
}

/// Escape arbitrary project text before rendering it into HTML text/attributes.
String workspaceEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

class WorkspaceReviewTask {
  final String id;
  final String group;
  final int groupOrder;
  final String title;
  final String path;
  final String? owner;
  final String rule;
  final String kind;
  final String severity;
  final String advice;
  final String validation;
  final String? example;
  final String grouping;
  final List<WorkspaceOccurrence> occurrences;

  const WorkspaceReviewTask({
    required this.id,
    required this.group,
    required this.groupOrder,
    required this.title,
    required this.path,
    required this.owner,
    required this.rule,
    required this.kind,
    required this.severity,
    required this.advice,
    required this.validation,
    required this.example,
    required this.grouping,
    required this.occurrences,
  });

  bool get isUiOrPerformance =>
      group == 'Performance' || group == 'UI & design';

  Map<String, dynamic> toJson() => {
    'id': id,
    'group': group,
    'groupOrder': groupOrder,
    'title': title,
    'path': path,
    if (owner != null) 'owner': owner,
    'rule': rule,
    'kind': kind,
    'severity': severity,
    'locationCount': occurrences.length,
    'locations': occurrences.map((o) => o.location).toList(),
    'advice': advice,
    'validation': validation,
    if (example != null) 'example': example,
    'grouping': grouping,
    'occurrences': occurrences.map((o) => o.toJson()).toList(),
  };
}

class ReviewAreaSummary {
  final String area;
  final int locations;
  final int batches;
  final int suggestedOrder;
  const ReviewAreaSummary({
    required this.area,
    required this.locations,
    required this.batches,
    required this.suggestedOrder,
  });

  Map<String, dynamic> toJson() => {
    'area': area,
    'locations': locations,
    'batches': batches,
    'suggestedOrder': suggestedOrder,
  };
}

class WorkspaceModel {
  final WorkspaceResult consolidated;
  final List<WorkspaceReviewTask> tasks;
  final List<WorkspaceOccurrence> observations;
  final List<ReviewAreaSummary> reviewAreas;
  final int candidateCount;
  final int confirmedCount;
  final int distinctIssueTypes;

  const WorkspaceModel({
    required this.consolidated,
    required this.tasks,
    required this.observations,
    required this.reviewAreas,
    required this.candidateCount,
    required this.confirmedCount,
    required this.distinctIssueTypes,
  });

  Map<String, dynamic> toJson() => {
    'originalCount': consolidated.originalCount,
    'candidateCount': candidateCount,
    'confirmedCount': confirmedCount,
    'observationCount': observations.length,
    'batchCount': tasks.length,
    'distinctIssueTypes': distinctIssueTypes,
    'reviewAreas': reviewAreas.map((a) => a.toJson()).toList(),
    'tasks': tasks.map((t) => t.toJson()).toList(),
    'observations': observations.map((o) => o.toJson()).toList(),
  };
}

({String area, int order}) _classifyReviewArea(String ruleId) {
  const lifecycle = {
    'F03-01',
    'F03-02',
    'F03-03',
    'F04-02',
    'F08-01',
    'D06-02',
    'P02-01',
  };
  const asyncSafety = {
    'F09-02',
    'D05-01',
    'D05-02',
    'D06-01',
    'F02-01',
    'F02-02',
  };
  const security = {'Q08-01', 'Q08-02', 'E05-01', 'E05-02', 'P07-01', 'P07-02'};
  const nullType = {'D01-01', 'D01-02', 'D02-01', 'D02-02', 'D03-01', 'D03-02'};
  const performance = {
    'P01-01',
    'P01-02',
    'P02-02',
    'P03-01',
    'P03-02',
    'P04-01',
    'P04-02',
    'P05-01',
    'P05-02',
    'D04-01',
    'D04-02',
    'F07-01',
    'F07-02',
  };
  const uiDesign = {
    'F05-01',
    'F05-02',
    'F06-01',
    'F08-02',
    'Q01-01',
    'Q01-02',
    'Q02-01',
    'Q02-02',
    'Q03-01',
    'Q03-02',
    'Q04-01',
    'Q04-02',
    'Q10-01',
    'Q10-02',
  };
  const namingStructure = {
    'A04-01',
    'A04-02',
    'A05-01',
    'A05-02',
    'A08-01',
    'A08-02',
    'D09-01',
  };
  const architecture = {
    'A01-01',
    'A01-02',
    'A01-03',
    'A02-01',
    'A02-02',
    'A03-01',
    'A03-02',
    'A06-01',
    'A06-02',
    'A07-01',
    'A07-02',
    'A09-01',
    'A09-02',
    'A10-01',
    'A10-02',
  };
  if (lifecycle.contains(ruleId)) return (area: 'Resource lifecycle', order: 1);
  if (asyncSafety.contains(ruleId))
    return (area: 'Asynchronous safety', order: 2);
  if (security.contains(ruleId)) return (area: 'Security & privacy', order: 3);
  if (nullType.contains(ruleId)) return (area: 'Null & type safety', order: 4);
  if (performance.contains(ruleId)) return (area: 'Performance', order: 5);
  if (uiDesign.contains(ruleId)) return (area: 'UI & design', order: 6);
  if (architecture.contains(ruleId)) return (area: 'Architecture', order: 7);
  if (namingStructure.contains(ruleId))
    return (area: 'Naming & structure', order: 8);
  if (ruleId.startsWith('E')) return (area: 'Packages & native', order: 9);
  return (area: 'Code & quality', order: 10);
}

/// Only rules with a well-defined compatible remediation family receive a
/// grouping key; unknown/generic rules return `null` to stay individual items.
String? _remediationFamilyFor(String ruleId, Recommendation? rec) {
  const knownFamilies = {
    'F03-01',
    'F03-02',
    'F03-03',
    'F04-02',
    'F08-01',
    'F09-02',
    'D02-01',
    'D02-02',
    'D04-01',
    'D04-02',
    'D05-01',
    'D05-02',
    'D06-02',
    'D09-01',
    'A04-01',
    'A04-02',
    'A05-01',
    'A05-02',
    'A08-01',
    'A09-01',
    'P02-01',
    'P03-01',
    'Q01-01',
    'Q06-01',
    'Q08-01',
    'Q08-02',
    'Q09-01',
    'E01-01',
  };
  if (knownFamilies.contains(ruleId)) return ruleId;
  final proposalType = rec?.proposal['type'];
  if (proposalType is String && proposalType.trim().isNotEmpty) {
    return '$ruleId:$proposalType';
  }
  return null;
}

String _taskTitle(String ruleId, WorkspaceBatch batch) {
  switch (ruleId) {
    case 'F03-01':
    case 'F08-01':
      return 'Review controller cleanup';
    case 'F03-02':
      return 'Review stream subscription cancellation';
    case 'F03-03':
      return 'Review controller allocation in build';
    case 'F09-02':
      return 'Review setState after await';
    case 'D05-01':
      return 'Review discarded Future';
    case 'D02-01':
      return 'Review explicit null assertions (!)';
    case 'D02-02':
      return 'Review unchecked boundary cast';
    case 'D04-01':
      return 'Review linear lookup inside loop';
    case 'P03-01':
      return 'Review eager list creation';
    case 'A04-01':
      return 'Review filename and primary class alignment';
    case 'Q09-01':
      return 'Review empty catch block';
    case 'Q08-01':
    case 'Q08-02':
      return 'Review security & transport boundary';
    default:
      final raw = byId[ruleId]?['title']?.toString();
      return raw == null || raw.isEmpty ? 'Review $ruleId' : 'Review $raw';
  }
}

String _taskAdvice(String ruleId, WorkspaceBatch batch, Recommendation? rec) {
  switch (ruleId) {
    case 'F03-01':
    case 'F08-01':
      return 'Confirm each controller is locally owned and not cleaned up via a helper, inherited lifecycle or transfer. Insert only missing cleanup calls into the existing dispose method; preserve superclass contract.';
    case 'F03-03':
      return 'Determine whether this controller is needed across rebuilds. If owned across rebuilds, initialize it at the State lifecycle boundary and dispose it once. If supplied externally, leave cleanup with its owner.';
    case 'F09-02':
      return 'Inspect every continuation at these sites. After the last suspension, guard the same State with mounted or cancel work; preserve error and loading behavior.';
    case 'D05-01':
      return 'Decide whether this asynchronous call should be awaited, have errors handled, or be explicitly marked unawaited if fire-and-forget is intentional.';
    case 'D02-01':
      return 'Verify whether non-null invariants are guaranteed before each assertion. Prefer local null checks, pattern matching or non-nullable types where runtime null values remain possible.';
    case 'D02-02':
      return 'Validate the decoded payload type before casting or accessing fields, handling malformed or unexpected input safely.';
    case 'P03-01':
      return 'Determine item-count bounds and scroll constraints. For large or unbounded dynamic lists, consider ListView.builder or SliverList.builder. Keep small fixed lists if simpler; preserve keys, state and layout.';
    case 'A04-01':
      return 'Align the file name and primary public class name only if team conventions prefer a match and all callers/imports can be updated safely.';
    default:
      return rec?.guidance ?? batch.occurrences.first.evidence;
  }
}

String _taskValidation(String ruleId, Recommendation? rec) {
  switch (ruleId) {
    case 'F03-01':
    case 'F08-01':
      return 'Widget-test repeated opening and removal; check each owned resource is released once.';
    case 'F03-03':
      return 'Rebuild and navigate away repeatedly; verify scroll/controller state and resource lifecycle.';
    case 'F09-02':
      return 'Widget-test route removal while the async operation is pending. Confirm no setState after disposal.';
    case 'D05-01':
      return 'Add tests covering both completion and failure paths of the asynchronous call.';
    case 'D02-01':
      return 'Run unit or widget tests with missing/null edge cases and re-run dart analyze.';
    case 'P03-01':
      return 'Compare behavior and profile representative large data sets before and after.';
    default:
      if (rec != null && rec.validation.isNotEmpty) {
        return rec.validation.first;
      }
      return 'Review affected references and re-run analyzer and tests after any approved change.';
  }
}

String? _taskExample(String ruleId, WorkspaceBatch batch) {
  if (const {
    'F03-01',
    'F03-02',
    'F04-02',
    'F08-01',
    'D06-02',
    'P02-01',
  }.contains(ruleId)) {
    final calls = batch.occurrences
        .map((o) => o.cleanupCall)
        .whereType<String>()
        .toList();
    if (calls.isNotEmpty) {
      return '// Insert only after verifying ownership and existing cleanup:\n${calls.join('\n')}';
    }
  }
  switch (ruleId) {
    case 'F03-03':
      return '// Illustrative only: for a State-owned controller\n'
          'final _controller = ScrollController();\n'
          '// Use _controller in build; dispose it in existing dispose().';
    case 'F09-02':
      return '// Illustrative only: in a void async State method\n'
          'await load();\n'
          'if (!mounted) return;\n'
          'setState(() { /* update state */ });';
    case 'D05-01':
      return '// Illustrative only: choose await or explicit unawaited\n'
          'await operation();\n'
          '// or, if intentional fire-and-forget with error handling:\n'
          'unawaited(operation().catchError(handleError));';
    case 'D02-01':
      return '// Illustrative only: prefer safe local promotion\n'
          'final value = nullableValue;\n'
          'if (value == null) return;';
    case 'P03-01':
      return '// Illustrative only; verify constraints and item identity\n'
          'ListView.builder(\n'
          '  itemCount: items.length,\n'
          '  itemBuilder: (context, index) => buildItem(items[index]),\n'
          ');';
    default:
      return null;
  }
}

String _projectPrefix(String projectName) {
  final cleaned = projectName
      .replaceAll(RegExp(r'[^A-Za-z0-9]'), '')
      .toUpperCase();
  if (cleaned.isEmpty) return 'TASK';
  return cleaned.length <= 6 ? cleaned : cleaned.substring(0, 6);
}

int _firstLineOf(WorkspaceOccurrence o) {
  final parts = o.location.split(':');
  if (parts.length >= 2) return int.tryParse(parts[1]) ?? 0;
  return 0;
}

/// Build the complete dynamic Option C workspace model directly from any
/// `AuditReport` and its `RecommendationPlan` (zero hardcoded project data).
WorkspaceModel buildWorkspaceModel(AuditReport report) {
  final actions = report.recommendations?.actions ?? const <Recommendation>[];
  // Index recommendations by rule+path+evidence/location for exact matching.
  final recsByRulePath = <String, List<Recommendation>>{};
  for (final a in actions) {
    for (final rule in a.rules) {
      recsByRulePath.putIfAbsent('$rule|${a.path}', () => []).add(a);
    }
  }

  final occurrences = <WorkspaceOccurrence>[];
  final usedRecs = <String>{};
  var idx = 0;
  for (final f in report.findings) {
    idx++;
    final loc = f.line == null
        ? f.path
        : '${f.path}:${f.line}${f.column == null ? '' : ':${f.column}'}';
    final candidates = recsByRulePath['${f.rule}|${f.path}'] ?? const [];
    Recommendation? matched;
    // Prefer exact evidence match first, then unused recommendation for rule+path.
    for (final a in candidates) {
      if (a.evidence.any((e) => e.contains(f.evidence)) &&
          !usedRecs.contains(a.id)) {
        matched = a;
        break;
      }
    }
    matched ??= candidates.cast<Recommendation?>().firstWhere(
      (a) => a != null && !usedRecs.contains(a.id),
      orElse: () => candidates.isEmpty ? null : candidates.first,
    );
    if (matched != null) usedRecs.add(matched.id);

    final proposal = matched?.proposal ?? const <String, dynamic>{};
    final owner = proposal['owner'] is String
        ? (proposal['owner'] as String).trim()
        : null;
    final resource = proposal['resource'] is String
        ? (proposal['resource'] as String).trim()
        : null;
    final cleanupCall = proposal['cleanupCall'] is String
        ? (proposal['cleanupCall'] as String).trim()
        : null;
    final occId = '${f.identity}#$idx';
    occurrences.add(
      WorkspaceOccurrence(
        id: occId,
        fingerprint: f.identity,
        rule: f.rule,
        path: f.path,
        location: loc,
        kind: f.kind,
        severity: f.severity,
        evidence: f.evidence,
        owner: owner != null && owner.isNotEmpty ? owner : null,
        remediationKey: _remediationFamilyFor(f.rule, matched),
        recommendationId: matched?.id,
        resource: resource != null && resource.isNotEmpty ? resource : null,
        cleanupCall: cleanupCall != null && cleanupCall.isNotEmpty
            ? cleanupCall
            : null,
      ),
    );
  }

  final consolidated = consolidateWorkspace(occurrences);

  // Order batches by engineering risk/area priority, then severity, then path, then line.
  final sortedBatches = consolidated.batches.toList()
    ..sort((a, b) {
      final fa = a.occurrences.first, fb = b.occurrences.first;
      final ga = _classifyReviewArea(fa.rule).order;
      final gb = _classifyReviewArea(fb.rule).order;
      if (ga != gb) return ga.compareTo(gb);
      final sa = severities[fb.severity] ?? 0;
      final sb = severities[fa.severity] ?? 0;
      if (sa != sb) return sa.compareTo(sb);
      final rc = fa.rule.compareTo(fb.rule);
      if (rc != 0) return rc;
      final pc = fa.path.compareTo(fb.path);
      if (pc != 0) return pc;
      return _firstLineOf(fa).compareTo(_firstLineOf(fb));
    });

  final prefix = _projectPrefix(report.project);
  final tasks = <WorkspaceReviewTask>[];
  final areaCounts = <String, ({int order, int locs, int batches})>{};
  final issueTypes = <String>{};
  var candidateCount = 0;
  var confirmedCount = 0;

  for (var i = 0; i < sortedBatches.length; i++) {
    final batch = sortedBatches[i];
    final first = batch.occurrences.first;
    final sortedOccs = batch.occurrences.toList()
      ..sort((a, b) {
        final lc = _firstLineOf(a).compareTo(_firstLineOf(b));
        return lc != 0 ? lc : a.location.compareTo(b.location);
      });
    final sortedBatch = WorkspaceBatch(batch.key, sortedOccs);
    final areaInfo = _classifyReviewArea(first.rule);
    final recList = recsByRulePath['${first.rule}|${first.path}'] ?? const [];
    final rec = recList.isEmpty ? null : recList.first;
    final taskId = '$prefix-${(i + 1).toString().padLeft(2, '0')}';

    for (final o in sortedOccs) {
      issueTypes.add(o.rule);
      if (o.kind == 'confirmed' || o.kind == 'violation') {
        confirmedCount++;
      } else {
        candidateCount++;
      }
    }
    areaCounts.update(
      areaInfo.area,
      (v) => (
        order: v.order,
        locs: v.locs + sortedOccs.length,
        batches: v.batches + 1,
      ),
      ifAbsent: () =>
          (order: areaInfo.order, locs: sortedOccs.length, batches: 1),
    );

    tasks.add(
      WorkspaceReviewTask(
        id: taskId,
        group: areaInfo.area,
        groupOrder: areaInfo.order,
        title: _taskTitle(first.rule, sortedBatch),
        path: first.path,
        owner: first.owner,
        rule: first.rule,
        kind: first.kind,
        severity: first.severity,
        advice: _taskAdvice(first.rule, sortedBatch, rec),
        validation: _taskValidation(first.rule, rec),
        example: _taskExample(first.rule, sortedBatch),
        grouping:
            'Shared rule, file${first.owner == null ? '' : ', owner'} and remediation family; not common-cause proof.',
        occurrences: sortedOccs,
      ),
    );
  }

  final sortedAreas = areaCounts.entries.toList()
    ..sort((a, b) => a.value.order.compareTo(b.value.order));
  final reviewAreas = [
    for (var i = 0; i < sortedAreas.length; i++)
      ReviewAreaSummary(
        area: sortedAreas[i].key,
        locations: sortedAreas[i].value.locs,
        batches: sortedAreas[i].value.batches,
        suggestedOrder: i + 1,
      ),
  ];

  return WorkspaceModel(
    consolidated: consolidated,
    tasks: tasks,
    observations: consolidated.other,
    reviewAreas: reviewAreas,
    candidateCount: candidateCount,
    confirmedCount: confirmedCount,
    distinctIssueTypes: issueTypes.length,
  );
}
