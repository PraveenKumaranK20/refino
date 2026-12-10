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
}
