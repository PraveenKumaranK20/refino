/// M3 Universal Resolution Intelligence Engine.
///
/// Deterministic, read-only resolution generator combining the 124-rule
/// solution registry, contextual rule guidance, 18 conditional topic playbooks,
/// real snapshot-matched redacted source spans (when authorized source is
/// provided), and evidence-gap plans. Never fabricates code or applies edits.
library;

import 'dart:convert';

import '../discovery.dart';
import '../intelligence/intelligence_models.dart';
import 'resolution_knowledge.dart';
import 'solution_registry.dart';

class ResolutionEngine {
  final Map<String, dynamic> registry, contextual;
  final List<dynamic> playbooks;

  ResolutionEngine(this.registry, this.contextual, this.playbooks);

  factory ResolutionEngine.standard() => ResolutionEngine(
    {'rules': solutionRegistry},
    Map<String, dynamic>.from(jsonDecode(contextualResolutionJson) as Map),
    List<dynamic>.from(jsonDecode(topicPlaybooksJson) as List),
  );

  static Map<String, dynamic> map(dynamic v) =>
      v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<dynamic> list(dynamic v) => v is List ? v : const [];
  static List<String> unique(Iterable<dynamic> v) =>
      v.whereType<String>().where((s) => s.isNotEmpty).toSet().toList()..sort();

  /// Extract a bounded, redacted source excerpt around [line] from [snapshot]
  /// if and only if the file is an authorized handwritten unit in [snapshot].
  static String? extractRedactedSpan(
    Snapshot? snapshot,
    String path,
    int? line,
  ) {
    if (snapshot == null || line == null || line <= 0) return null;
    for (final u in snapshot.units) {
      if (u.path != path) continue;
      final lines = u.text.split('\n');
      if (line > lines.length) return null;
      final start = (line - 2).clamp(1, lines.length);
      final end = (line + 2).clamp(1, lines.length);
      final excerpt = [
        for (var i = start; i <= end; i++)
          '${i.toString().padLeft(4)} | ${lines[i - 1]}',
      ].join('\n');
      return redactSourceExcerpt(excerpt);
    }
    return null;
  }

  /// Generate a deterministic resolution bundle from a `refino-workspace-replay-v1`
  /// audit payload (100% compatible with v2.5 `resolution-data` and v2.3 replay tests).
  Map<String, dynamic> generate(
    Map<String, dynamic> audit, {
    Snapshot? snapshot,
  }) {
    if (audit['schema'] != workspaceAuditSchemaVersion) {
      throw const FormatException('Unsupported audit schema');
    }
    final rules = map(registry['rules']);
    final findings = {
      for (final f in list(audit['findings']).map(map)) f['id']: f,
    };
    final recommendations = {
      for (final r in list(audit['originalRecommendations']).map(map))
        r['id']: r,
    };
    final covered = <String>{};
    final records = <Map<String, dynamic>>[];

    Map<String, dynamic> fromFinding(
      Map<String, dynamic> item,
      List<Map<String, dynamic>> fs,
      bool observation,
    ) {
      final rule = item['rule'] as String;
      final knowledge = map(rules[rule]);
      final specific = contextual.containsKey(rule)
          ? map(contextual[rule])
          : <String, dynamic>{};
      final original = fs
          .map((f) => recommendations[f['actionId']])
          .whereType<Map<String, dynamic>>()
          .toList();
      List<String> sections(String key) =>
          unique(original.expand((r) => list((r['sections'] as Map?)?[key])));
      final candidate = fs.every((f) => f['kind'] == 'candidate');
      final confirmed = fs.any(
        (f) => f['kind'] == 'confirmed' || f['kind'] == 'violation',
      );
      final sourceLocations = unique(fs.map((f) => f['location']));
      final resources = unique(fs.map((f) => f['resource']));
      final owner = item['owner']?.toString() ?? '';
      var preview = item['example']?.toString() ?? '';
      if (rule == 'F03-01' &&
          owner.isNotEmpty &&
          fs.every((f) => f['owner'] == owner) &&
          resources.length == fs.length &&
          resources.every(
            (n) => RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(n),
          )) {
        preview =
            '// Only after verifying ownership and existing cleanup in $owner:\n'
            '${fs.map((f) => "${f['resource']}.dispose();").join('\n')}';
      }
      int? firstLine;
      if (sourceLocations.isNotEmpty) {
        final parts = sourceLocations.first.split(':');
        if (parts.length >= 2) firstLine = int.tryParse(parts[1]);
      }
      final currentCode = extractRedactedSpan(
        snapshot,
        item['path']?.toString() ?? '',
        firstLine,
      );
      final steps = <dynamic>[
        if (sourceLocations.isNotEmpty)
          'Inspect ${sourceLocations.length} recorded location(s) in ${item['path']}${owner.isEmpty ? '' : ' ($owner)'}.',
        ...list(
          specific['steps'] ??
              [
                'Inspect the exact evidence and verify applicability.',
                knowledge['guidance'] ??
                    'Follow project engineering standards.',
                'Validate the proposed change before acceptance.',
              ],
        ),
      ];
      return {
        'id': item['id'],
        'type': observation ? 'observation' : 'review',
        'rule': rule,
        'title': item['title'],
        'status': observation
            ? 'Investigation required'
            : confirmed
            ? 'Action recommended (confirmed)'
            : candidate
            ? 'Conditional resolution'
            : 'Manual review required',
        'classification': observation
            ? 'observation'
            : confirmed
            ? 'confirmed'
            : candidate
            ? 'candidate'
            : 'review',
        'severity': item['severity'],
        'path': item['path'],
        'owner': owner,
        'locations': sourceLocations,
        'resources': resources,
        'findingIds': unique(fs.map((f) => f['id'])),
        'evidence': fs
            .map((f) => {'location': f['location'], 'text': f['evidence']})
            .toList(),
        'currentCode': currentCode,
        'rootCause': confirmed
            ? 'Static violation observed at recorded source location; confirm surrounding context.'
            : 'Not established by static evidence alone; verify ownership and runtime invariants.',
        'impact': specific['impact'] ?? 'Review the recorded condition against the applicable contract; actual runtime impact is unverified.',
        'guidance':
            item['advice'] ??
            specific['decision'] ??
            knowledge['guidance'] ??
            'Review evidence and apply project-appropriate remediation.',
        'requiredEvidence': knowledge['requiredFacts'] ?? '',
        'exceptions': knowledge['exceptions'] ?? '',
        'steps': steps,
        'prerequisites': sections('Prerequisites'),
        'alternatives': sections('Alternatives'),
        'affectedFiles': unique([item['path'], ...sections('Affected files')]),
        'preview': preview.isEmpty ? null : preview,
        'previewKind': preview.isEmpty ? 'none' : 'conditional',
        'validation':
            specific['validation'] ??
            item['validation'] ??
            list(knowledge['validation']).join(' '),
        'commands': specific['commands'] ?? const [],
        'rollback':
            'Revert the targeted diff with `git checkout -- ${item['path']}` and re-run `dart analyze` and tests.',
        'references': unique([
          ...list(knowledge['references']),
          ...sections('References'),
        ]),
        'limitations': currentCode == null
            ? 'Source text not attached; no validated patch. Known relationships are not a complete impact graph.'
            : 'Excerpt is snapshot-matched and redacted; proposed pattern is conditional until verified in isolation.',
        'automaticEdits': false,
      };
    }

    for (final item in list(audit['tasks']).map(map)) {
      final fs = list(item['findings'])
          .map(
            (id) =>
                findings[id] ?? (throw FormatException('Missing finding $id')),
          )
          .toList();
      if (fs.isEmpty || fs.any((f) => f['rule'] != item['rule'])) {
        throw const FormatException('Invalid review batch');
      }
      for (final f in fs) {
        if (!covered.add(f['id'] as String)) {
          throw const FormatException('Duplicate finding');
        }
      }
      records.add(fromFinding(item, fs, false));
    }
    for (final item in list(audit['observations']).map(map)) {
      if (!covered.add(item['id'] as String)) {
        throw const FormatException('Duplicate observation');
      }
      records.add(fromFinding(item, [item], true));
    }
    if (covered.length != findings.length) {
      throw const FormatException('Unmapped finding');
    }

    for (final row in list(audit['coverage']).map(map)) {
      if (!const ['partial', 'not_assessed', 'error'].contains(row['Status'])) {
        continue;
      }
      final rule = row['Rule'] as String;
      final k = map(rules[rule]);
      records.add({
        'id': 'GAP-$rule',
        'type': 'gap',
        'rule': rule,
        'title': row['Title'],
        'status': 'Additional evidence required',
        'assessmentStatus': row['Status'],
        'classification': 'assessment gap',
        'severity': 'not estimated',
        'path': '',
        'owner': '',
        'locations': const [],
        'resources': const [],
        'findingIds': const [],
        'evidence': [
          {'location': 'Assessment scope', 'text': row['Scope / limitation']},
        ],
        'currentCode': null,
        'rootCause': 'Not applicable: incomplete assessment, not a defect.',
        'impact': 'This check cannot support a complete conclusion until its missing evidence is collected.',
        'guidance': k['guidance'] ?? 'Supply required evidence to evaluate.',
        'requiredEvidence': k['requiredFacts'] ?? '',
        'exceptions': k['exceptions'] ?? '',
        'steps': [
          'Collect the required facts and establish applicability.',
          'Evaluate the rule predicate: ${k['predicate'] ?? rule}',
          'If a problem is verified, consider: ${k['guidance'] ?? 'project-appropriate remediation'}',
          'Re-run the affected assessment and record the result.',
        ],
        'prerequisites': const [],
        'alternatives': const [],
        'affectedFiles': const [],
        'preview': null,
        'previewKind': 'none',
        'validation': list(k['validation']).join(' '),
        'commands': const [],
        'rollback':
            'Not applicable (evidence collection does not modify app source).',
        'references': unique(list(k['references'])),
        'limitations': 'Guidance is conditional; this is not an application defect or an instruction to change code.',
        'automaticEdits': false,
      });
    }

    return {
      'schema': resolutionSchemaVersion,
      'snapshot': map(audit['environment'])['snapshot'],
      'records': records,
      'playbooks': playbooks,
      'policy': 'Read-only; no automatic edits, no validated patch, no execution of validation commands.',
    };
  }
}

/// Convenience helper: convert an `AuditReport` + `ReportView` into the live
/// v2.5-compatible resolution bundle using [ResolutionEngine.standard].
Map<String, dynamic> buildLiveResolutionBundle(
  Map<String, dynamic> v25AuditPayload, {
  Snapshot? snapshot,
}) {
  return ResolutionEngine.standard().generate(
    v25AuditPayload,
    snapshot: snapshot,
  );
}
