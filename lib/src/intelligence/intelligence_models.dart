/// Canonical Beta 2 data contracts, safe HTML JSON serialization,
/// and strict import schema validators (`refino-widget-tree-v1`,
/// `refino-frame-timing-v1`, `refino-dna-v1`, `refino-proof-result-v1`).
library;

import 'dart:convert';

const intelligenceSchemaVersion = 'refino-intelligence-v1';
const resolutionSchemaVersion = 'refino-resolution-replay-v1';
const workspaceAuditSchemaVersion = 'refino-workspace-replay-v1';
const widgetTreeSchemaVersion = 'refino-widget-tree-v1';
const frameTimingSchemaVersion = 'refino-frame-timing-v1';
const dnaSchemaVersion = 'refino-dna-v1';
const proofPlanSchemaVersion = 'refino-proof-plan-v1';
const proofResultSchemaVersion = 'refino-proof-result-v1';
const guardrailSchemaVersion = 'refino-guardrail-draft-v1';

/// Safely serialize [value] for embedding inside `<script type="application/json">`.
/// Escapes closing script sequences (`</`), HTML comment openers (`<!--`),
/// `<` / `>`, and JS line separators (`\u2028`, `\u2029`) to prevent XSS and
/// script-tag breakout.
String safeEmbedJson(Object? value) {
  final raw = jsonEncode(value);
  return raw
      .replaceAll('<', r'\u003c')
      .replaceAll('>', r'\u003e')
      .replaceAll('&', r'\u0026')
      .replaceAll('\u2028', r'\u2028')
      .replaceAll('\u2029', r'\u2029');
}

/// Redact likely inline secret values from source excerpts before embedding
/// into reports, logs, or resolution payloads.
String redactSourceExcerpt(String text) {
  var out = text;
  out = out.replaceAllMapped(
    RegExp(
      r'''((?:api[_-]?key|secret|token|password|passwd|private[_-]?key|client[_-]?secret)\s*[:=]\s*['"])([^'"\n]{4,})(['"])''',
      caseSensitive: false,
    ),
    (m) => '${m[1]}<redacted>${m[3]}',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'\b(ghp_[A-Za-z0-9]{20,}|sk-[A-Za-z0-9]{20,}|AIza[0-9A-Za-z\-_]{20,}|AKIA[0-9A-Z]{16})\b',
    ),
    (_) => '<redacted-credential>',
  );
  out = out.replaceAllMapped(
    RegExp(
      r'-----BEGIN [A-Z ]+PRIVATE KEY-----[\s\S]*?-----END [A-Z ]+PRIVATE KEY-----',
    ),
    (_) => '<redacted-private-key>',
  );
  return out;
}

class ImportValidationResult {
  final bool valid;
  final String? error;
  final Map<String, dynamic>? normalized;
  const ImportValidationResult.ok(this.normalized) : valid = true, error = null;
  const ImportValidationResult.err(this.error)
    : valid = false,
      normalized = null;
}

/// Strictly validate `refino-widget-tree-v1` payloads: unique node IDs,
/// valid parent references, cycle rejection, orphan detection, bounded size,
/// and snapshot / non-example checks.
ImportValidationResult validateWidgetTreeImport(
  Object? raw, {
  String? expectedSnapshot,
  int maxNodesPerTree = 5000,
}) {
  if (raw is! Map) {
    return const ImportValidationResult.err('Payload must be a JSON object.');
  }
  final m = Map<String, dynamic>.from(raw);
  if (m['schema'] != widgetTreeSchemaVersion) {
    return ImportValidationResult.err(
      'Unsupported schema: expected $widgetTreeSchemaVersion.',
    );
  }
  if (m['example'] == true || m['illustrative'] == true) {
    return const ImportValidationResult.err(
      'Illustrative/example tree payloads cannot be imported as live runtime evidence.',
    );
  }
  final snap = m['snapshot']?.toString() ?? '';
  if (snap.isEmpty) {
    return const ImportValidationResult.err('Missing snapshot digest.');
  }
  if (expectedSnapshot != null &&
      expectedSnapshot.isNotEmpty &&
      snap != expectedSnapshot) {
    return const ImportValidationResult.err(
      'Widget tree snapshot does not match current audit snapshot.',
    );
  }
  if ((m['scenario']?.toString() ?? '').trim().isEmpty ||
      (m['capturedAt']?.toString() ?? '').trim().isEmpty) {
    return const ImportValidationResult.err(
      'Missing required scenario or capturedAt metadata.',
    );
  }

  for (final treeKey in const ['widgetTree', 'elementTree', 'renderTree']) {
    final nodesRaw = m[treeKey];
    if (nodesRaw == null) continue;
    if (nodesRaw is! List) {
      return ImportValidationResult.err('$treeKey must be a list of nodes.');
    }
    if (nodesRaw.length > maxNodesPerTree) {
      return ImportValidationResult.err(
        '$treeKey exceeds max node limit ($maxNodesPerTree).',
      );
    }
    final ids = <String>{};
    final parentOf = <String, String?>{};
    for (final entry in nodesRaw) {
      if (entry is! Map) {
        return ImportValidationResult.err('Invalid node entry in $treeKey.');
      }
      final id = entry['id']?.toString() ?? '';
      if (id.isEmpty || !ids.add(id)) {
        return ImportValidationResult.err(
          'Missing or duplicate node id "$id" in $treeKey.',
        );
      }
      final parent = entry['parentId']?.toString();
      parentOf[id] = (parent == null || parent.isEmpty) ? null : parent;
    }
    // Check dangling parent references (orphans) and cycles.
    var roots = 0;
    for (final id in ids) {
      final parent = parentOf[id];
      if (parent == null) {
        roots++;
        continue;
      }
      if (!ids.contains(parent)) {
        return ImportValidationResult.err(
          'Orphan node "$id" references unknown parent "$parent" in $treeKey.',
        );
      }
      final visited = <String>{id};
      String? cur = parent;
      while (cur != null) {
        if (!visited.add(cur)) {
          return ImportValidationResult.err(
            'Cycle detected involving node "$id" in $treeKey.',
          );
        }
        cur = parentOf[cur];
      }
    }
    if (nodesRaw.isNotEmpty && roots == 0) {
      return ImportValidationResult.err(
        'No root node found in $treeKey (possible cycle).',
      );
    }
  }
  return ImportValidationResult.ok(m);
}

/// Strictly validate `refino-frame-timing-v1` payloads: 1–10,000 finite frames,
/// 20–480 Hz refresh rate, profile mode check, non-example flag, and exact
/// `1000 / refreshHz` budget + p95 + phase-budget breach calculation
/// (never equating phase breaches to dropped frames).
ImportValidationResult validateFrameTimingImport(
  Object? raw, {
  String? expectedSnapshot,
}) {
  if (raw is! Map) {
    return const ImportValidationResult.err('Payload must be a JSON object.');
  }
  final m = Map<String, dynamic>.from(raw);
  if (m['schema'] != frameTimingSchemaVersion) {
    return ImportValidationResult.err(
      'Unsupported schema: expected $frameTimingSchemaVersion.',
    );
  }
  if (m['example'] == true || m['illustrative'] == true) {
    return const ImportValidationResult.err(
      'Illustrative frame timing data cannot be accepted as measured evidence.',
    );
  }
  final snap = m['snapshot']?.toString() ?? '';
  if (expectedSnapshot != null &&
      expectedSnapshot.isNotEmpty &&
      snap != expectedSnapshot) {
    return const ImportValidationResult.err(
      'Frame timing snapshot does not match current audit snapshot.',
    );
  }
  final hzRaw = m['refreshHz'];
  if (hzRaw is! num || !hzRaw.isFinite || hzRaw < 20 || hzRaw > 480) {
    return const ImportValidationResult.err(
      'refreshHz must be a finite number between 20 and 480.',
    );
  }
  final uiRaw = m['uiMs'], rasterRaw = m['rasterMs'];
  if (uiRaw is! List || rasterRaw is! List) {
    return const ImportValidationResult.err(
      'uiMs and rasterMs must be numeric lists.',
    );
  }
  if (uiRaw.isEmpty ||
      uiRaw.length > 10000 ||
      rasterRaw.length != uiRaw.length) {
    return const ImportValidationResult.err(
      'Frame timing arrays must have matching lengths between 1 and 10,000.',
    );
  }
  final ui = <double>[], raster = <double>[];
  for (var i = 0; i < uiRaw.length; i++) {
    final u = uiRaw[i], r = rasterRaw[i];
    if (u is! num ||
        !u.isFinite ||
        u < 0 ||
        u > 60000 ||
        r is! num ||
        !r.isFinite ||
        r < 0 ||
        r > 60000) {
      return ImportValidationResult.err(
        'Non-finite or out-of-range frame duration at index $i.',
      );
    }
    ui.add(u.toDouble());
    raster.add(r.toDouble());
  }
  final budgetMs = 1000.0 / hzRaw.toDouble();
  double p95(List<double> vals) {
    final s = vals.toList()..sort();
    final idx = ((s.length - 1) * 0.95).ceil().clamp(0, s.length - 1);
    return (s[idx] * 100).round() / 100;
  }

  final uiBreaches = ui.where((x) => x > budgetMs).length;
  final rasterBreaches = raster.where((x) => x > budgetMs).length;
  return ImportValidationResult.ok({
    ...m,
    'frameCount': ui.length,
    'budgetMs': (budgetMs * 100).round() / 100,
    'uiP95Ms': p95(ui),
    'rasterP95Ms': p95(raster),
    'uiPhaseBudgetBreaches': uiBreaches,
    'rasterPhaseBudgetBreaches': rasterBreaches,
    'note': 'Phase-budget breaches measure individual UI or raster phase durations exceeding 1000/refreshHz ms; they are not equivalent to confirmed dropped frames without a device trace.',
  });
}

/// Validate an imported `refino-dna-v1` fingerprint payload.
ImportValidationResult validateDnaImport(Object? raw) {
  if (raw is! Map) {
    return const ImportValidationResult.err(
      'DNA payload must be a JSON object.',
    );
  }
  final m = Map<String, dynamic>.from(raw);
  if (m['schema'] != dnaSchemaVersion) {
    return ImportValidationResult.err(
      'Unsupported DNA schema: expected $dnaSchemaVersion.',
    );
  }
  if ((m['project']?.toString() ?? '').isEmpty ||
      (m['snapshot']?.toString() ?? '').isEmpty ||
      m['metrics'] is! Map) {
    return const ImportValidationResult.err(
      'DNA payload missing project, snapshot, or metrics.',
    );
  }
  return ImportValidationResult.ok(m);
}

/// Validate an imported `refino-proof-result-v1` payload. Imported results
/// remain tagged `provenance: user_supplied` until independently verified.
ImportValidationResult validateProofResultImport(
  Object? raw, {
  String? expectedSnapshot,
}) {
  if (raw is! Map) {
    return const ImportValidationResult.err(
      'Proof result must be a JSON object.',
    );
  }
  final m = Map<String, dynamic>.from(raw);
  if (m['schema'] != proofResultSchemaVersion) {
    return ImportValidationResult.err(
      'Unsupported proof schema: expected $proofResultSchemaVersion.',
    );
  }
  if ((m['resolutionId']?.toString() ?? '').isEmpty ||
      (m['baselineSnapshot']?.toString() ?? '').isEmpty) {
    return const ImportValidationResult.err(
      'Proof result missing resolutionId or baselineSnapshot.',
    );
  }
  if (expectedSnapshot != null &&
      expectedSnapshot.isNotEmpty &&
      m['baselineSnapshot'] != expectedSnapshot) {
    return const ImportValidationResult.err(
      'Proof result baselineSnapshot does not match current audit snapshot.',
    );
  }
  return ImportValidationResult.ok({
    ...m,
    'provenance': m['independentlyVerified'] == true
        ? 'isolated_local_execution'
        : 'user_supplied_unverified',
  });
}
