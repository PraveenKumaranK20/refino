import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:crypto/crypto.dart';

import '../engines.dart';
import '../model.dart';
import 'report_view.dart';

/// Read only a regular file in an already verified report directory.
Map<String, dynamic>? readBaseline(String directory) {
  try {
    if (FileSystemEntity.typeSync(directory, followLinks: false) !=
        FileSystemEntityType.directory)
      return null;
    final path = p.join(directory, 'findings.json');
    if (FileSystemEntity.typeSync(path, followLinks: false) !=
        FileSystemEntityType.file)
      return null;
    final f = File(path);
    if (f.lengthSync() > 32 * 1024 * 1024) return null;
    final raw = jsonDecode(f.readAsStringSync());
    return raw is Map ? objectOf(raw) : null;
  } catch (_) {
    return null;
  }
}

Map<String, dynamic> compareReport(
  AuditReport now,
  Map<String, dynamic>? before,
) {
  if (before == null)
    return {
      'status': 'no_baseline',
      'reason': 'No readable previous same-scope report.',
    };
  Map<String, dynamic> incompatible(String reason) => {
    'status': 'not_comparable',
    'reason': reason,
  };
  if (before['schemaVersion'] != schemaVersion ||
      before['refinoVersion'] != version ||
      before['project'] != now.project ||
      before['scope'] != now.scope ||
      before['sdk'] != now.sdk)
    return incompatible('Version, project, SDK or scope differs.');
  final oldFacts = objectOf(before['reportFacts']),
      policy = now.reportFacts['comparisonPolicy'];
  if (policy is! String ||
      oldFacts['comparisonPolicy'] != policy ||
      oldFacts['inventoryComplete'] != true ||
      now.reportFacts['inventoryComplete'] != true)
    return incompatible(
      'Collection policy or inventory completeness differs or is unknown.',
    );
  final oldOutcomes = <String, Map<String, dynamic>>{};
  for (final raw in listOf(before['outcomes'])) {
    final o = objectOf(raw), id = o['ruleId'];
    if (id is! String || oldOutcomes.containsKey(id))
      return incompatible('Invalid baseline outcome identity.');
    oldOutcomes[id] = o;
  }
  if (oldOutcomes.length != now.outcomes.length ||
      now.outcomes.any((o) => !oldOutcomes.containsKey(o.id)))
    return incompatible('Selected rule sets differ.');
  final eligible = {
    for (final o in now.outcomes)
      if (o.status == 'evaluated' &&
          oldOutcomes[o.id]?['status'] == 'evaluated' &&
          oldOutcomes[o.id]?['detail'] == o.detail &&
          !extendedEvidenceIds.contains(o.id))
        o.id,
  };
  if (eligible.isEmpty)
    return incompatible(
      'No common fully evaluated source/configuration rules with matching methods.',
    );
  if (before['outcomes'] is! List || before['findings'] is! List)
    return incompatible('Baseline outcome or finding list absent.');
  final seenPerRule = <String, int>{};
  for (final raw in listOf(before['findings'])) {
    final f = objectOf(raw), id = f['ruleId'];
    if (id is! String || !oldOutcomes.containsKey(id))
      return incompatible('Baseline finding has unknown rule.');
    seenPerRule.update(id, (v) => v + 1, ifAbsent: () => 1);
  }
  for (final e in oldOutcomes.entries) {
    if (e.value['findingCount'] != (seenPerRule[e.key] ?? 0))
      return incompatible('Baseline finding counts disagree with outcomes.');
  }
  final oldCounts = <String, int>{},
      newCounts = <String, int>{},
      oldItems = <String, Map<String, dynamic>>{},
      newItems = <String, Map<String, dynamic>>{};
  for (final raw in listOf(before['findings'])) {
    final f = objectOf(raw);
    if (!eligible.contains(f['ruleId'])) continue;
    final k = f['findingKey'];
    final parts = [
      f['ruleId'],
      f['path'],
      f['classification'],
      f['severity'],
      f['evidence'],
    ];
    if (k is! String ||
        parts.any((v) => v is! String) ||
        sha256.convert(utf8.encode(jsonEncode(parts))).toString() != k)
      return incompatible(
        'Baseline finding identity unavailable or inconsistent.',
      );
    oldCounts.update(k, (v) => v + 1, ifAbsent: () => 1);
    oldItems[k] = f;
  }
  for (final f in now.findings.where((f) => eligible.contains(f.rule))) {
    newCounts.update(f.identity, (v) => v + 1, ifAbsent: () => 1);
    newItems[f.identity] = f.toJson();
  }
  final rows = <Map<String, dynamic>>[];
  var added = 0, absent = 0, existing = 0;
  for (final k in ({...oldCounts.keys, ...newCounts.keys}.toList()..sort())) {
    final a = oldCounts[k] ?? 0, b = newCounts[k] ?? 0, common = a < b ? a : b;
    existing += common;
    added += b - common;
    absent += a - common;
    final f = newItems[k] ?? oldItems[k]!;
    rows.add({
      'findingKey': k,
      'ruleId': f['ruleId'],
      'path': f['path'],
      'classification': f['classification'],
      'new': b - common,
      'noLongerObserved': a - common,
      'unchanged': common,
    });
  }
  return {
    'status': 'comparable_subset',
    'reason': 'Only matched fully evaluated non-external-evidence checks; exact evidence/path identities with multiplicity. No longer observed does not prove a fix; renames or changed evidence can change identity.',
    'baselineCreatedUtc': before['createdUtc'],
    'eligibleRules': eligible.length,
    'excludedRules': now.outcomes.length - eligible.length,
    'new': added,
    'noLongerObserved': absent,
    'unchanged': existing,
    'changes': rows,
    'scoreTrend': 'Not compared: provisional index is not calibrated and eligibility may change.',
  };
}
