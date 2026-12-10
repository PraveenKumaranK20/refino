/// Read-only planning contracts; never executable patches.
class Recommendation {
  final String id,
      title,
      path,
      severity,
      classification,
      level,
      status,
      confidence,
      risk,
      effort,
      rootCause,
      guidance;
  final List<String> rules,
      evidence,
      affectedFiles,
      validation,
      prerequisites,
      alternatives,
      limitations,
      references,
      dependsOn;
  final Map<String, dynamic> proposal;
  const Recommendation({
    required this.id,
    required this.title,
    required this.path,
    required this.severity,
    required this.classification,
    required this.level,
    required this.status,
    required this.confidence,
    required this.risk,
    required this.effort,
    required this.rootCause,
    required this.guidance,
    required this.rules,
    required this.evidence,
    required this.affectedFiles,
    required this.validation,
    required this.prerequisites,
    required this.alternatives,
    required this.limitations,
    required this.references,
    this.dependsOn = const [],
    this.proposal = const {},
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'path': path,
    'ruleIds': rules,
    'severity': severity,
    'classification': classification,
    'level': level,
    'status': status,
    'confidence': confidence,
    'risk': risk,
    'effort': effort,
    'rootCause': rootCause,
    'guidance': guidance,
    'evidence': evidence,
    'affectedFiles': affectedFiles,
    'validation': validation,
    'prerequisites': prerequisites,
    'alternatives': alternatives,
    'limitations': limitations,
    'references': references,
    'dependsOn': dependsOn,
    'proposal': proposal,
    'fixAvailability': 'review_only',
    'automaticEdits': false,
  };
  static List<String> _strings(Object? v) =>
      v is List ? v.map((e) => e.toString()).toList() : const [];
  factory Recommendation.fromJson(Map<String, dynamic> j) => Recommendation(
    id: j['id'] as String,
    title: j['title'] as String,
    path: j['path'] as String,
    severity: j['severity'] as String,
    classification: j['classification'] as String,
    level: j['level'] as String,
    status: j['status'] as String,
    confidence: j['confidence'] as String,
    risk: j['risk'] as String,
    effort: j['effort'] as String,
    rootCause: j['rootCause'] as String,
    guidance: j['guidance'] as String,
    rules: _strings(j['ruleIds']),
    evidence: _strings(j['evidence']),
    affectedFiles: _strings(j['affectedFiles']),
    validation: _strings(j['validation']),
    prerequisites: _strings(j['prerequisites']),
    alternatives: _strings(j['alternatives']),
    limitations: _strings(j['limitations']),
    references: _strings(j['references']),
    dependsOn: _strings(j['dependsOn']),
    proposal: j['proposal'] is Map
        ? Map<String, dynamic>.from(j['proposal'] as Map)
        : const {},
  );
}

class EvidenceTask {
  final String ruleId, title, status, reason, requiredFacts;
  final List<String> validation, references;
  const EvidenceTask(
    this.ruleId,
    this.title,
    this.status,
    this.reason,
    this.requiredFacts,
    this.validation,
    this.references,
  );
  Map<String, dynamic> toJson() => {
    'ruleId': ruleId,
    'title': title,
    'status': status,
    'reason': reason,
    'requiredFacts': requiredFacts,
    'validation': validation,
    'references': references,
  };
  factory EvidenceTask.fromJson(Map<String, dynamic> j) => EvidenceTask(
    j['ruleId'] as String,
    j['title'] as String,
    j['status'] as String,
    j['reason'] as String,
    j['requiredFacts'] as String,
    Recommendation._strings(j['validation']),
    Recommendation._strings(j['references']),
  );
}

class RecommendationPlan {
  final List<Recommendation> actions;
  final List<EvidenceTask> evidenceTasks;
  final Map<String, dynamic> context;
  const RecommendationPlan(this.actions, this.evidenceTasks, this.context);
  Map<String, dynamic> toJson() => {
    'schemaVersion': 1,
    'context': context,
    'actions': actions.map((x) => x.toJson()).toList(),
    'evidenceTasks': evidenceTasks.map((x) => x.toJson()).toList(),
    'actionCount': actions.length,
    'evidenceTaskCount': evidenceTasks.length,
    'policy': 'Review-only; ordinal ordering, no calibrated confidence or effort prediction. No source edits.',
  };
  factory RecommendationPlan.fromJson(Map<String, dynamic> j) =>
      RecommendationPlan(
        [
          for (final a in (j['actions'] as List? ?? const []))
            Recommendation.fromJson(Map<String, dynamic>.from(a as Map)),
        ],
        [
          for (final t in (j['evidenceTasks'] as List? ?? const []))
            EvidenceTask.fromJson(Map<String, dynamic>.from(t as Map)),
        ],
        j['context'] is Map
            ? Map<String, dynamic>.from(j['context'] as Map)
            : const {},
      );
}
