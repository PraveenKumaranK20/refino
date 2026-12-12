import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'commands.dart';
import 'intelligence/intelligence_models.dart';
import 'labs/labs_coordinator.dart';
import 'model.dart';
import 'reporting/report_view.dart';
import 'reporting/comparison.dart';
import 'reporting/html_renderer.dart';
import 'reporting/pdf_renderer.dart';
import 'reporting/v25_adapter.dart';

String html(String value) => const HtmlEscape().convert(value);
String textSafe(String value) =>
    value.replaceAll(RegExp(r'[\u0000-\u0008\u000b\u000c\u000e-\u001f]'), ' ');
String md(String value) =>
    textSafe(value)
        .replaceAll('`', '\\`')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('\n', ' ');
String ascii(String value) =>
    textSafe(value)
        .replaceAll('\u2192', '->')
        .replaceAll('\u2014', '--')
        .replaceAll('\u2013', '-')
        .replaceAll('\u00d7', 'x')
        .replaceAll('\u2026', '...')
        .replaceAll('\u00b7', '|')
        .replaceAll('\u2018', "'")
        .replaceAll('\u2019', "'")
        .replaceAll('\u201c', '"')
        .replaceAll('\u201d', '"')
        .replaceAll(RegExp(r'[^\x20-\x7e\n\r\t]'), '?');

String renderHtml(AuditReport r, {ReportView? view}) =>
    renderInteractiveHtml(r, view ?? ReportView(r));
String renderPlan(AuditReport r, {ReportView? view}) {
  final v = view ?? ReportView(r);
  final ws = v.workspace;
  final status = objectOf(v.metrics['statusCounts']);
  final evaluated = status['evaluated'] as int? ?? 0;
  final partial = status['partial'] as int? ?? 0;
  final notAssessed = status['not_assessed'] as int? ?? 0;
  final actionable = ws.candidateCount + ws.confirmedCount;

  final out = StringBuffer(
    '# ${md(r.project)} — Engineering improvement plan\n\n'
    'Scope: ${md(r.scope)} | Refino $version | Host Dart ${md(r.sdk)}\n\n'
    'All suggested changes are conditional review items. No application source has been modified.\n',
  );
  out.writeln('\n## Review sequence\n');
  out.writeln(
    '${ws.tasks.length} review batches · $actionable actionable occurrences · ${ws.observations.length} observations. '
    '$evaluated/${r.outcomes.length} fully evaluated; $partial partial; $notAssessed not assessed.',
  );
  if (r.suppressedFindings.isNotEmpty) {
    out.writeln('- Suppressed findings: ${r.suppressedFindings.length}');
  }
  final semantic = objectOf(r.reportFacts['semanticAnalysis']);
  if (semantic.isNotEmpty) {
    out.writeln('- Semantic analysis: ${md(semantic['detail'].toString())}');
  }
  out.writeln(
    '- Comparison: ${md(v.comparison['status'].toString())}: ${md(v.comparison['reason'].toString())}',
  );
  if (v.comparison['status'] == 'comparable_subset') {
    out.writeln(
      '- New: ${v.comparison['new']}; no longer observed: ${v.comparison['noLongerObserved']}; unchanged: ${v.comparison['unchanged']}',
    );
  }
  out.writeln(
    '\nGrouped by rule, file and known owner where available — not presumed common cause.',
  );

  for (final t in ws.tasks) {
    out.writeln('\n## ${t.id} — ${md(t.title)}');
    out.writeln('\n**${md(t.group)} | ${t.rule} | ${t.severity} | ${t.kind}**');
    out.writeln(
      '\nFile: `${md(t.path)}`${t.owner == null ? '' : ' | Owner: `${md(t.owner!)}`'}',
    );
    out.writeln('\n${md(t.advice)}');
    out.writeln('\n**Locations**\n');
    for (final o in t.occurrences) {
      final orig = o.recommendationId == null
          ? ''
          : ' (original ${o.recommendationId})';
      out.writeln('- `${md(o.location)}` — ${md(o.evidence)}$orig');
    }
    out.writeln('\n**Acceptance / validation:** ${md(t.validation)}');
    if (t.example != null) {
      out.writeln('\n**Conditional example, not an applied patch:**');
      out.writeln('```dart\n${t.example}\n```');
    }
  }
  if (ws.tasks.isEmpty) {
    out.writeln(
      '\nNo candidate or confirmed review batches emitted; inspect coverage before concluding quality.',
    );
  }

  if (ws.observations.isNotEmpty) {
    out.writeln('\n## Observations (separate from defects)\n');
    for (final o in ws.observations) {
      final orig = o.recommendationId == null
          ? ''
          : ' (original ${o.recommendationId})';
      out.writeln('- ${o.rule} (`${md(o.location)}`): ${md(o.evidence)}$orig');
    }
  }

  final collection = objectOf(r.reportFacts['evidenceCollection']);
  if (collection.isNotEmpty) {
    out.writeln('\n## Evidence collection\n');
    out.writeln('- Network enabled: ${collection["networkEnabled"]}');
    for (final raw in listOf(collection['events'])) {
      final e = objectOf(raw);
      out.writeln(
        '- ${md(e["collector"].toString())}: ${md(e["status"].toString())} — ${md(e["detail"].toString())}',
      );
    }
  }
  if (r.suppressedFindings.isNotEmpty) {
    out.writeln('\n## Suppressed findings\n');
    for (final sf in r.suppressedFindings) {
      out.writeln(
        '- ${sf.finding.rule} (${md(sf.finding.path)}): owner=${md(sf.owner)}; reason=${md(sf.reason)}${sf.expiresUtc == null ? '' : '; expires=${md(sf.expiresUtc!)}'}',
      );
    }
  }
  out.writeln('\n## Coverage gaps\n');
  for (final o in r.outcomes.where((o) => o.status != 'evaluated')) {
    out.writeln('- ${o.id}: ${o.status} — ${md(o.detail)}');
  }
  return out.toString();
}

Future<List<int>> renderPdf(AuditReport r, {ReportView? view}) =>
    renderExecutivePdf(r, view ?? ReportView(r));

Directory safeDirectory(String path) {
  final kind = FileSystemEntity.typeSync(path, followLinks: false);
  if (kind == FileSystemEntityType.notFound) {
    return Directory(path)..createSync();
  }
  if (kind != FileSystemEntityType.directory)
    throw StateError('Unsafe output path; expected real directory.');
  return Directory(path);
}

void writeCommands(String root) {
  final base = safeDirectory(p.join(root, 'Refino'));
  final file = File(p.join(base.path, 'COMMANDS.md'));
  final kind = FileSystemEntity.typeSync(file.path, followLinks: false);
  if (kind != FileSystemEntityType.notFound &&
      kind != FileSystemEntityType.file)
    throw StateError('Unsafe COMMANDS.md path.');
  final tmp = base.createTempSync('.commands-');
  try {
    final f = File(p.join(tmp.path, 'COMMANDS.md'))
      ..writeAsStringSync(commandReference());
    f.renameSync(file.path);
  } finally {
    tmp.deleteSync(recursive: true);
  }
}

Future<String> publishReport(
  String root,
  AuditReport report, {
  required bool Function() unchanged,
}) async {
  final base = safeDirectory(p.join(root, 'Refino')),
      reports = safeDirectory(p.join(base.path, 'reports')),
      history = safeDirectory(p.join(base.path, 'history'));
  final target = p.join(reports.path, report.scope);
  if (!RegExp(r'^[a-z0-9_-]+$').hasMatch(report.scope))
    throw StateError('Invalid report scope.');
  final kind = FileSystemEntity.typeSync(target, followLinks: false);
  if (kind != FileSystemEntityType.notFound &&
      kind != FileSystemEntityType.directory)
    throw StateError('Unsafe scope output.');
  final view = ReportView(
    report,
    comparison: compareReport(report, readBaseline(target)),
  );
  final staging = reports.createTempSync('.staging-');
  String? backup;
  try {
    File(p.join(staging.path, 'findings.json')).writeAsStringSync(
      const JsonEncoder.withIndent('  ')
          .convert({...report.toJson(), 'reportView': view.toJson()}),
      flush: true,
    );
    if (report.recommendations != null) {
      File(p.join(staging.path, 'recommendations.json')).writeAsStringSync(
        const JsonEncoder.withIndent('  ')
            .convert(report.recommendations!.toJson()),
        flush: true,
      );
    }
    File(p.join(staging.path, 'index.html'))
        .writeAsStringSync(renderHtml(report, view: view), flush: true);
    File(p.join(staging.path, 'improvement_plan.md'))
        .writeAsStringSync(renderPlan(report, view: view), flush: true);
    File(p.join(staging.path, '${report.scope}.pdf'))
        .writeAsBytesSync(await renderPdf(report, view: view), flush: true);

    // Beta 2 companion JSON artifacts (always atomic alongside index.html).
    final v25Audit = buildV25AuditPayload(report, view);
    final v25Resolutions = buildV25ResolutionPayload(report, view, v25Audit);
    final intelligenceExport = {
      'schema': 'refino-intelligence-v1',
      'project': report.project,
      'scope': report.scope,
      'snapshot': report.snapshot,
      'createdUtc': report.created.toUtc().toIso8601String(),
      'intelligence': objectOf(report.reportFacts['intelligence']),
      'widgetTree': objectOf(report.reportFacts['widgetTree']),
      'engineRuntime': objectOf(report.reportFacts['engineRuntime']),
      'labs': objectOf(report.reportFacts['labs']),
    };
    final dnaExport = buildApplicationDna(
      report: report,
      view: view,
      intelligence: objectOf(report.reportFacts['intelligence']),
    );
    final coverageExport = {
      'schema': 'refino-coverage-v1',
      'project': report.project,
      'scope': report.scope,
      'snapshot': report.snapshot,
      'counts': v25Audit['coverageCounts'],
      'conformance': v25Audit['conformance'],
      'rules': v25Audit['coverage'],
    };
    const encoder = JsonEncoder.withIndent('  ');
    File(p.join(staging.path, 'intelligence.json'))
        .writeAsStringSync(encoder.convert(intelligenceExport), flush: true);
    File(p.join(staging.path, 'resolutions.json'))
        .writeAsStringSync(encoder.convert(v25Resolutions), flush: true);
    File(p.join(staging.path, 'application_dna.json'))
        .writeAsStringSync(encoder.convert(dnaExport), flush: true);
    File(p.join(staging.path, 'coverage.json'))
        .writeAsStringSync(encoder.convert(coverageExport), flush: true);

    validateStaging(staging, report, view);
    if (!unchanged())
      throw StateError(
        'Project snapshot changed during audit. Previous report retained; rerun.',
      );
    writeCommands(root);
    if (kind == FileSystemEntityType.directory) {
      final stamp = DateTime.now().toUtc().microsecondsSinceEpoch;
      backup = p.join(history.path, '${report.scope}-$stamp');
      Directory(target).renameSync(backup);
    }
    try {
      staging.renameSync(target);
    } catch (_) {
      if (backup != null && !Directory(target).existsSync())
        Directory(backup).renameSync(target);
      rethrow;
    }
    return p.join(target, 'index.html');
  } finally {
    if (staging.existsSync()) staging.deleteSync(recursive: true);
  }
}

/// Publication-time structural checks for v2.5 HTML, PDF, and companion JSONs.
void validateStaging(Directory staging, AuditReport r, ReportView view) {
  final files = [
    'findings.json',
    'index.html',
    'improvement_plan.md',
    '${r.scope}.pdf',
    'intelligence.json',
    'resolutions.json',
    'application_dna.json',
    'coverage.json',
    if (r.recommendations != null) 'recommendations.json',
  ];
  for (final name in files) {
    final f = File(p.join(staging.path, name));
    if (FileSystemEntity.typeSync(f.path, followLinks: false) !=
            FileSystemEntityType.file ||
        f.lengthSync() == 0)
      throw StateError('Incomplete staged report: $name');
  }
  final data = objectOf(
    jsonDecode(File(p.join(staging.path, 'findings.json')).readAsStringSync()),
  );
  if (jsonEncode(data) !=
      jsonEncode({...r.toJson(), 'reportView': view.toJson()}))
    throw StateError('Report data mismatch.');
  if (r.recommendations != null) {
    final actual = jsonDecode(
      File(p.join(staging.path, 'recommendations.json')).readAsStringSync(),
    );
    if (jsonEncode(actual) != jsonEncode(r.recommendations!.toJson()))
      throw StateError('Recommendation export mismatch.');
  }
  // Verify companion Beta 2 JSON artifacts parse cleanly.
  for (final name in [
    'intelligence.json',
    'resolutions.json',
    'application_dna.json',
    'coverage.json',
  ]) {
    final parsed = jsonDecode(
      File(p.join(staging.path, name)).readAsStringSync(),
    );
    if (parsed is! Map) throw StateError('Invalid JSON object in $name.');
  }
  final pdf = File(p.join(staging.path, '${r.scope}.pdf')).openSync();
  try {
    if (ascii(String.fromCharCodes(pdf.readSync(5))) != '%PDF-')
      throw StateError('Invalid PDF signature.');
  } finally {
    pdf.closeSync();
  }
  final rendered = File(p.join(staging.path, 'index.html')).readAsStringSync();
  if (!rendered.contains("connect-src 'none'")) {
    throw StateError('Missing strict offline CSP header in index.html.');
  }
  final auditMatch = RegExp(
    r'<script id="audit-data" type="application/json">(.*?)</script>',
    dotAll: true,
  ).firstMatch(rendered);
  final resMatch = RegExp(
    r'<script id="resolution-data" type="application/json">(.*?)</script>',
    dotAll: true,
  ).firstMatch(rendered);
  if (auditMatch == null || resMatch == null) {
    throw StateError('Missing embedded v2.5 JSON payloads in index.html.');
  }
  final embeddedAudit = objectOf(jsonDecode(auditMatch.group(1)!));
  final embeddedRes = objectOf(jsonDecode(resMatch.group(1)!));
  if (embeddedAudit['schema'] != workspaceAuditSchemaVersion ||
      objectOf(embeddedAudit['environment'])['snapshot'] != r.snapshot) {
    throw StateError('Embedded audit-data snapshot or schema mismatch.');
  }
  if (embeddedRes['schema'] != resolutionSchemaVersion ||
      embeddedRes['snapshot'] != r.snapshot) {
    throw StateError('Embedded resolution-data snapshot or schema mismatch.');
  }
  for (final viewId in const [
    'overview',
    'application',
    'labs',
    'widgettree',
    'engineintel',
    'studio',
    'coverage',
  ]) {
    if (!rendered.contains(viewId)) {
      throw StateError('Missing v2.5 dynamic view destination: $viewId');
    }
  }
}
