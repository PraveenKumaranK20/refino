import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'catalog.dart';
import 'recommendations/recommendation_model.dart';

const version = '0.1.0-beta.1';
const schemaVersion = 2;

class Finding {
  final String rule, path, evidence, recommendation, kind, severity;
  final int? line, column;
  const Finding(
    this.rule,
    this.path,
    this.evidence,
    this.recommendation,
    this.kind,
    this.severity, {
    this.line,
    this.column,
  });
  // A multiset identity: line shifts alone do not change the key.
  String get identity => sha256
      .convert(utf8.encode(jsonEncode([rule, path, kind, severity, evidence])))
      .toString();
  Map<String, dynamic> toJson() => {
    'findingKey': identity,
    'ruleId': rule,
    'title': byId[rule]?['title'] ?? rule,
    'path': path,
    if (line != null) 'line': line,
    if (column != null) 'column': column,
    'classification': kind,
    'severity': severity,
    'evidence': evidence,
    'recommendation': recommendation,
    'validation': 'Review evidence and affected references; rerun applicable analyzer, tests or device checks after approved changes.',
    'rootCauseStatus':
        'Not independently established beyond recorded evidence.',
  };
}

class SuppressedFinding {
  final Finding finding;
  final String reason, owner;
  final String? expiresUtc;
  const SuppressedFinding(
    this.finding, {
    required this.reason,
    required this.owner,
    this.expiresUtc,
  });
  Map<String, dynamic> toJson() => {
    ...finding.toJson(),
    'suppressed': true,
    'suppressionReason': reason,
    'suppressionOwner': owner,
    if (expiresUtc != null) 'suppressionExpiresUtc': expiresUtc,
  };
}

class RuleOutcome {
  final String id, status, detail;
  final List<Finding> findings;
  final List<SuppressedFinding> suppressed;
  const RuleOutcome(
    this.id,
    this.status,
    this.detail, [
    this.findings = const [],
    this.suppressed = const [],
  ]);
  Map<String, dynamic> toJson() => {
    'ruleId': id,
    'title': byId[id]?['title'],
    'status': status,
    'detail': detail,
    'findingCount': findings.length,
    if (suppressed.isNotEmpty) 'suppressedCount': suppressed.length,
  };
}

class AuditReport {
  final String project, scope, sdk, snapshot;
  final DateTime created;
  final int sourceCount;
  final List<String> limitations;
  final List<RuleOutcome> outcomes;
  final Map<String, dynamic> inventory;
  final RecommendationPlan? recommendations;
  final Map<String, dynamic> reportFacts;
  const AuditReport({
    required this.project,
    required this.scope,
    required this.sdk,
    required this.snapshot,
    required this.created,
    required this.sourceCount,
    required this.limitations,
    required this.outcomes,
    required this.inventory,
    this.recommendations,
    this.reportFacts = const {},
  });
  List<Finding> get findings => outcomes.expand((o) => o.findings).toList();
  List<SuppressedFinding> get suppressedFindings =>
      outcomes.expand((o) => o.suppressed).toList();
  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'refinoVersion': version,
    'project': project,
    'scope': scope,
    'sdk': sdk,
    'snapshot': snapshot,
    'createdUtc': created.toUtc().toIso8601String(),
    'mode': 'standard',
    'sourceCount': sourceCount,
    'coverage': {
      'selected': outcomes.length,
      'evaluated': outcomes.where((o) => o.status == 'evaluated').length,
      'partial': outcomes.where((o) => o.status == 'partial').length,
      'notAssessed': outcomes.where((o) => o.status == 'not_assessed').length,
      'notApplicable': outcomes
          .where((o) => o.status == 'not_applicable')
          .length,
      'error': outcomes.where((o) => o.status == 'error').length,
      if (suppressedFindings.isNotEmpty)
        'suppressedFindings': suppressedFindings.length,
    },
    'healthScore': null,
    'healthScoreReason':
        'Not calibrated in alpha; unknown checks are not passes.',
    'limitations': limitations,
    'inventory': inventory,
    'reportFacts': reportFacts,
    'outcomes': outcomes.map((o) => o.toJson()).toList(),
    'findings': findings.map((f) => f.toJson()).toList(),
    if (suppressedFindings.isNotEmpty)
      'suppressedFindings': suppressedFindings.map((s) => s.toJson()).toList(),
    if (recommendations != null)
      'recommendationPlan': recommendations!.toJson(),
  };
}
