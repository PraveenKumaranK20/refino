import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'commands.dart';
import 'model.dart';
import 'catalog.dart';
import 'reporting/report_view.dart';
import 'reporting/comparison.dart';
import 'reporting/html_renderer.dart';
import 'reporting/pdf_renderer.dart';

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
  final out = StringBuffer(
    '# Refino improvement plan\n\nProject: ${md(r.project)} | ${md(r.scope)} | $version\n\nDevelopment alpha. Candidates require review; no automatic edits.\n',
  );
  out.writeln('\n## Audit summary\n');
  out.writeln('- Emitted findings: ${r.findings.length}');
  if (r.suppressedFindings.isNotEmpty) {
    out.writeln('- Suppressed findings: ${r.suppressedFindings.length}');
  }
  final semantic = objectOf(r.reportFacts['semanticAnalysis']);
  if (semantic.isNotEmpty) {
    out.writeln('- Semantic analysis: ${md(semantic['detail'].toString())}');
    out.writeln(
      '- Indexed local symbols: ${semantic['localSymbols']}; local reference sites: ${semantic['localReferenceSites']}; static call sites: ${semantic['staticCallSites']}',
    );
    if (semantic.containsKey('flowFunctions'))
      out.writeln(
        '- Modeled flow functions: ${semantic['flowFunctions']}; incomplete: ${semantic['incompleteFlowFunctions']}; candidate dispatch sites: ${semantic['virtualDispatchSites']}.',
      );
  }
  out.writeln(
    '- Fully evaluated coverage: ${v.metrics['fullyEvaluatedPercent'] ?? 'Not assessed'}',
  );
  final score = objectOf(v.metrics['boundedConformance']);
  out.writeln(
    '- Provisional bounded conformance: ${score['value'] ?? 'Not assessed'} (${score['eligibleRules']} eligible rules)',
  );
  out.writeln('- ${md(score['note'].toString())}');
  out.writeln(
    '- Comparison: ${md(v.comparison['status'].toString())}: ${md(v.comparison['reason'].toString())}',
  );
  if (v.comparison['status'] == 'comparable_subset')
    out.writeln(
      '- New: ${v.comparison['new']}; no longer observed: ${v.comparison['noLongerObserved']}; unchanged: ${v.comparison['unchanged']}',
    );
  final plan = r.recommendations;
  if (plan != null) {
    out.writeln(
      '\nReview-only action plan. Confirm ownership and evidence before implementing any proposal.',
    );
    for (final a in plan.actions) {
      out.writeln('\n## ${a.id} — ${md(a.title)}');
      out.writeln('\n- Rules: ${a.rules.join(', ')}');
      out.writeln('- Path: ${md(a.path)}');
      out.writeln(
        '- Classification: ${a.classification}; severity: ${a.severity}; status: ${a.status}; level: ${a.level}',
      );
      out.writeln('- Root cause: ${md(a.rootCause)}');
      out.writeln(
        '- Confidence: ${md(a.confidence)}; risk: ${a.risk}; effort: ${a.effort}',
      );
      out.writeln('- Recommendation: ${md(a.guidance)}');
      for (final section in <String, List<String>>{
        'Evidence': a.evidence,
        'Known affected files': a.affectedFiles,
        'Prerequisites / conflicts': a.prerequisites,
        'Alternatives': a.alternatives,
        'Validation': a.validation,
        'Limitations': a.limitations,
        'References': a.references,
        'Dependencies': a.dependsOn,
      }.entries) {
        if (section.value.isEmpty) continue;
        out.writeln('\n**${section.key}**\n');
        for (final v in section.value) out.writeln('- ${md(v)}');
      }
      if (a.proposal.isNotEmpty) {
        out.writeln('\n**Structured preview (review only)**\n');
        for (final item in a.proposal.entries)
          out.writeln('- ${md(item.key)}: ${md(jsonEncode(item.value))}');
      }
    }
    if (plan.actions.isEmpty)
      out.writeln(
        '\nNo recommendations for emitted findings; inspect rule coverage.',
      );
    out.writeln('\n## Evidence and coverage tasks\n');
    for (final t in plan.evidenceTasks) {
      out.writeln('\n### ${t.ruleId} — ${md(t.title)}');
      out.writeln('- Status: ${t.status} — ${md(t.reason)}');
      out.writeln('- Required facts: ${md(t.requiredFacts)}');
      for (final v in t.validation) out.writeln('- Validation: ${md(v)}');
      for (final v in t.references) out.writeln('- Reference: ${md(v)}');
    }
  } else {
    final findings = r.findings.toList()
      ..sort(
        (a, b) => (severities[b.severity] ?? 0).compareTo(
          severities[a.severity] ?? 0,
        ),
      );
    for (final f in findings) {
      final title = md((byId[f.rule]?['title'] ?? '').toString());
      final location = md(f.path) + (f.line == null ? '' : ':${f.line}');
      out.writeln('\n## ${f.rule} — $title');
      out.writeln('\n- Location: `$location`');
      out.writeln('- Classification: ${f.kind} / ${f.severity}');
      out.writeln('- Evidence: ${md(f.evidence)}');
      out.writeln('- Recommendation: ${md(f.recommendation)}');
      out.writeln(
        '- Validation: Review affected callers and run appropriate analyzer/test checks after approval.',
      );
    }
    if (findings.isEmpty)
      out.writeln(
        '\nNo findings emitted; inspect coverage before concluding quality.',
      );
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
  for (final o in r.outcomes.where((o) => o.status != 'evaluated'))
    out.writeln('- ${o.id}: ${o.status} — ${md(o.detail)}');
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

/// Publication-time structural checks; not a PDF layout or browser certification.
void validateStaging(Directory staging, AuditReport r, ReportView view) {
  final files = [
    'findings.json',
    'index.html',
    'improvement_plan.md',
    '${r.scope}.pdf',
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
  final pdf = File(p.join(staging.path, '${r.scope}.pdf')).openSync();
  try {
    if (ascii(String.fromCharCodes(pdf.readSync(5))) != '%PDF-')
      throw StateError('Invalid PDF signature.');
  } finally {
    pdf.closeSync();
  }
  final rendered = File(p.join(staging.path, 'index.html')).readAsStringSync();
  for (final s in view.visibleSections) {
    if (!rendered.contains('<section id="${s.id}">'))
      throw StateError('Missing HTML section: ${s.id}');
  }
}
