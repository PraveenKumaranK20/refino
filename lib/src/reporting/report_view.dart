import '../catalog.dart';
import '../model.dart';
import 'workspace_consolidation.dart';

const divisions = {
  'D': 'Dart Language & Runtime',
  'F': 'Flutter Framework & Engine',
  'A': 'Architecture & Software Engineering',
  'E': 'Packages, Plugins & Native',
  'Q': 'Application Experience & Quality',
  'P': 'Performance & Production',
};
const weights = {'critical': 4, 'high': 3, 'medium': 2, 'low': 1, 'info': 0};

/// Only fully evaluated confirmed-type rule contracts enter this provisional
/// index. Partial results, heuristics, observations and missing data never pass.
Map<String, dynamic> metricsFor(List<RuleOutcome> outcomes) {
  final statuses = {
    for (final s in [
      'evaluated',
      'partial',
      'not_assessed',
      'not_applicable',
      'error',
    ])
      s: 0,
  };
  final severity = {for (final s in weights.keys) s: 0};
  final kinds = {'confirmed': 0, 'candidate': 0, 'observation': 0};
  var passWeight = 0,
      eligibleWeight = 0,
      scored = 0,
      passed = 0,
      failed = 0,
      suppressedCount = 0;
  for (final o in outcomes) {
    statuses.update(o.status, (v) => v + 1, ifAbsent: () => 1);
    suppressedCount += o.suppressed.length;
    for (final f in o.findings) {
      severity.update(f.severity, (v) => v + 1, ifAbsent: () => 1);
      kinds.update(f.kind, (v) => v + 1, ifAbsent: () => 1);
    }
    final rule = byId[o.id];
    if (o.status != 'evaluated' || rule?['classification'] != 'confirmed')
      continue;
    final w = weights[rule?['defaultSeverity']] ?? 0;
    if (w == 0) continue;
    final hasViolation = o.findings.any((f) => f.kind == 'confirmed');
    // Suppressed findings never earn pass credit in bounded conformance.
    if (!hasViolation && (o.findings.isNotEmpty || o.suppressed.isNotEmpty)) {
      continue;
    }
    scored++;
    eligibleWeight += w;
    if (hasViolation) {
      failed++;
    } else {
      passed++;
      passWeight += w;
    }
  }
  final applicable = outcomes.length - statuses['not_applicable']!;
  double? ratio(int x, int y) => y == 0 ? null : (1000 * x / y).round() / 10;
  return {
    'selected': outcomes.length,
    'statusCounts': statuses,
    'severityCounts': severity,
    'classificationCounts': kinds,
    'applicableOrUnknown': applicable,
    'fullyEvaluatedPercent': ratio(statuses['evaluated']!, applicable),
    'findingCount': severity.values.fold<int>(0, (a, b) => a + b),
    'suppressedCount': suppressedCount,
    'confirmedCritical': outcomes
        .expand((o) => o.findings)
        .where((f) => f.kind == 'confirmed' && f.severity == 'critical')
        .length,
    'boundedConformance': {
      'value': ratio(passWeight, eligibleWeight),
      'eligibleRules': scored,
      'passedRules': passed,
      'failedRules': failed,
      'excludedRules': outcomes.length - scored,
      'passWeight': passWeight,
      'eligibleWeight': eligibleWeight,
      'policy': 'bounded-conformance-v1',
      'weights': weights,
      'note': 'Provisional weighted rule-level index, not a validated application health score. Evaluated confirmed-type rules only; each eligible rule contributes once. No pass credit for partial, candidate-only, observation or missing evidence. A confirmed finding fails that rule. Critical issues shown separately.',
    },
  };
}

/// Domain summaries overlap intentionally; totals must not be summed.
class ReportSection {
  final String id, title, note;
  final List<String> tags;
  const ReportSection(this.id, this.title, this.note, [this.tags = const []]);
}

const sections = <ReportSection>[
  ReportSection(
    'overview',
    'Executive summary',
    'Overall findings, conformance and limitations.',
  ),
  ReportSection(
    'project',
    'Project overview',
    'Observed project environment; platform folders do not establish platform compatibility.',
  ),
  ReportSection(
    'inventory',
    'Engineering inventory',
    'Physical source lines, syntactic counts and separately labeled resolved semantic inventory when available.',
  ),
  ReportSection(
    'health',
    'Engineering health & coverage',
    'Provisional index and assessed scope, not a production certification.',
  ),
  ReportSection(
    'architecture',
    'Architecture analysis',
    'Literal import/export relationships and architecture candidates.',
    ['architecture'],
  ),
  ReportSection(
    'structure',
    'Project structure',
    'Observed Dart paths and review-only relocation proposals.',
    ['structure'],
  ),
  ReportSection(
    'naming',
    'Naming conventions',
    'File and identifier convention findings.',
    ['naming'],
  ),
  ReportSection(
    'dart',
    'Dart intelligence',
    'Dart language and runtime-related checks.',
    ['dart'],
  ),
  ReportSection(
    'flutter',
    'Flutter intelligence',
    'Framework and lifecycle checks.',
    ['flutter'],
  ),
  ReportSection(
    'code',
    'Code quality',
    'Complexity, duplication and maintainability.',
    ['code', 'duplicates'],
  ),
  ReportSection(
    'state',
    'State management',
    'State-management implementation candidates.',
    ['state'],
  ),
  ReportSection(
    'packages',
    'Packages & dependencies',
    'Declared and lockfile package inventory; no live registry lookup.',
    ['packages', 'compatibility'],
  ),
  ReportSection(
    'plugins',
    'Plugins & native methods',
    'Plugin and platform channel checks; plugin inventory is not independently resolved.',
    ['plugins', 'native'],
  ),
  ReportSection(
    'android',
    'Android engineering',
    'Android configuration and permission evidence.',
    ['android'],
  ),
  ReportSection(
    'ios',
    'iOS engineering',
    'iOS configuration and purpose-description evidence.',
    ['ios'],
  ),
  ReportSection(
    'unused',
    'Unused resources',
    'Candidates are not proof that removal is safe.',
    ['unused', 'assets'],
  ),
  ReportSection(
    'design',
    'UI/UX & design system',
    'Static design and accessibility evidence; no rendered UI audit.',
    ['design', 'accessibility'],
  ),
  ReportSection(
    'performance',
    'Performance',
    'Static risks and supplied measurements only.',
    ['performance'],
  ),
  ReportSection(
    'memory',
    'Memory management',
    'Lifecycle risks and supplied evidence; no inferred memory leak.',
    ['memory'],
  ),
  ReportSection(
    'security',
    'Security & privacy',
    'Supported security checks, not a penetration test.',
    ['security', 'permissions'],
  ),
  ReportSection(
    'network',
    'API & networking',
    'Network policy and implementation checks.',
    ['network'],
  ),
  ReportSection(
    'storage',
    'Storage & data',
    'Storage and data-handling checks.',
    ['storage'],
  ),
  ReportSection(
    'testing',
    'Testing & coverage',
    'Test inventory and supplied results; no tests launched.',
    ['testing'],
  ),
  ReportSection(
    'build',
    'Build & compatibility',
    'Configuration and artifact evidence; no builds launched.',
    ['compatibility', 'size'],
  ),
  ReportSection(
    'release',
    'Production readiness',
    'Release evidence and configured policies.',
    ['release-check'],
  ),
  ReportSection(
    'findings',
    'Detailed findings',
    'Unique emitted findings; filter by severity, category or classification.',
  ),
  ReportSection(
    'recommendations',
    'Recommendations',
    'Review-only actions and structured proposals.',
  ),
  ReportSection(
    'roadmap',
    'Improvement roadmap',
    'Ordered actions and evidence tasks; no fabricated effort estimates.',
  ),
  ReportSection(
    'history',
    'Audit comparison',
    'Conservative comparison of comparable bounded checks.',
  ),
  ReportSection(
    'coverage',
    'Assessment coverage',
    'Each selected contract has an explicit status and limitation.',
  ),
  ReportSection(
    'commands',
    'Commands reference',
    'Commands generated from the installed registry.',
  ),
  ReportSection(
    'references',
    'Technical references',
    'References carried by the recommendation registry; not refreshed online.',
  ),
];
List<dynamic> listOf(dynamic value) => value is List ? value : const [];
Map<String, dynamic> objectOf(dynamic value) => value is Map
    ? {
        for (final e in value.entries)
          if (e.key is String) (e.key as String): e.value,
      }
    : {};
List<String> tagsFor(String rule) =>
    listOf(byId[rule]?['commandTags']).whereType<String>().toList();

class ReportView {
  final AuditReport report;
  final Map<String, dynamic> comparison;
  late final Map<String, dynamic> metrics = metricsFor(report.outcomes);
  late final Map<String, dynamic> divisionMetrics = {
    for (final d in divisions.entries)
      d.key: {
        'title': d.value,
        ...metricsFor(
          report.outcomes.where((o) => o.id.startsWith(d.key)).toList(),
        ),
      },
  };
  late final List<ReportSection> visibleSections = sections.where((s) {
    final requested = listOf(report.reportFacts['requestedDomains']);
    return requested.isEmpty ||
        s.tags.isEmpty ||
        s.tags.any(requested.contains);
  }).toList();
  late final List<Map<String, dynamic>> sectionSummaries = [
    for (final s in visibleSections) _section(s),
  ];
  late final WorkspaceModel workspace = buildWorkspaceModel(report);
  ReportView(
    this.report, {
    this.comparison = const {
      'status': 'no_baseline',
      'reason': 'No compatible previous report was supplied.',
    },
  });
  Map<String, dynamic> _section(ReportSection s) {
    final relevant = s.tags.isEmpty
        ? <RuleOutcome>[]
        : report.outcomes
              .where((o) => tagsFor(o.id).any(s.tags.contains))
              .toList();
    return {
      'id': s.id,
      'title': s.title,
      'note': s.note,
      'tags': s.tags,
      if (s.tags.isNotEmpty) 'metrics': metricsFor(relevant),
      if (s.tags.isNotEmpty) 'ruleIds': relevant.map((x) => x.id).toList(),
    };
  }

  List<Map<String, dynamic>> get relocations => [
    for (final a in report.recommendations?.actions ?? [])
      if (a.proposal['type'] == 'relocation_preview')
        {
          'actionId': a.id,
          'status': a.status,
          'from': a.proposal['from'],
          'to': a.proposal['to'],
          'affectedFiles': a.affectedFiles,
          'conflicts': a.prerequisites,
        },
  ];
  List<String> get references {
    final refs = <String>{};
    for (final a in report.recommendations?.actions ?? [])
      refs.addAll(a.references);
    for (final t in report.recommendations?.evidenceTasks ?? [])
      refs.addAll(t.references);
    return refs.toList()..sort();
  }

  Map<String, dynamic> toJson() => {
    'viewVersion': 1,
    'metrics': metrics,
    'divisionMetrics': divisionMetrics,
    'sections': sectionSummaries,
    'workspace': workspace.toJson(),
    'relocations': relocations,
    'comparison': comparison,
    'references': references,
    'notes': [
      'Domain summaries overlap; do not sum them.',
      'Missing or partial evidence is not a pass.',
      'Report facts are bounded snapshot metadata; no raw source is included.',
    ],
  };
}
