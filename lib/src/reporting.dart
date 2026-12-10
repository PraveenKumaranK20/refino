import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'commands.dart';
import 'model.dart';
import 'catalog.dart';
import 'reporting/report_view.dart';
import 'reporting/comparison.dart';
import 'reporting/html_renderer.dart';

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

const _maxPdfDetailedItems = 400;

Future<List<int>> renderPdf(AuditReport r, {ReportView? view}) async {
  final v = view ?? ReportView(r);
  final doc = pw.Document(title: 'Refino Engineering Audit', author: 'Refino');
  final accent = PdfColor.fromHex('#087B78'),
      dark = PdfColor.fromHex('#163443'),
      muted = PdfColor.fromHex('#536A78');
  pw.Widget heading(String s) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 10, bottom: 5),
    child: pw.Text(
      ascii(s),
      style: pw.TextStyle(
        fontSize: 14,
        fontWeight: pw.FontWeight.bold,
        color: dark,
      ),
    ),
  );
  pw.Widget body(String s, {double size = 10}) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Text(
      ascii(s),
      style: pw.TextStyle(fontSize: size, color: dark),
    ),
  );
  // Each line is a separate flowing item; no single huge unbreakable table row.
  final children = <pw.Widget>[
    pw.Container(
      padding: const pw.EdgeInsets.all(20),
      color: dark,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'refino.',
            style: pw.TextStyle(
              fontSize: 34,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white,
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'COMPLETE ENGINEERING ASSESSMENT',
            style: pw.TextStyle(
              fontSize: 15,
              color: PdfColors.white,
              fontWeight: pw.FontWeight.bold,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Standard audit | Development alpha | $version',
            style: pw.TextStyle(fontSize: 10, color: PdfColors.white),
          ),
        ],
      ),
    ),
    heading('Executive summary'),
  ];
  void addChunks(String label, String value) {
    final raw = ascii(value);
    if (raw.isEmpty) {
      children.add(body('$label: (empty)', size: 9));
      return;
    }
    // Limit each unbreakable Text widget and break very long tokens for wrapping.
    for (var i = 0; i < raw.length; i += 350) {
      final part = raw
          .substring(i, (i + 350).clamp(0, raw.length).toInt())
          .replaceAllMapped(RegExp(r'[^\s]{65}'), (m) => '${m[0]} ');
      children.add(body('${i == 0 ? '$label: ' : ''}$part', size: 9));
    }
  }

  final metrics = v.metrics, score = objectOf(metrics['boundedConformance']);
  addChunks('Project', r.project);
  addChunks('Scope', r.scope);
  addChunks('Host Dart SDK', r.sdk);
  addChunks('Created UTC', r.created.toUtc().toIso8601String());
  addChunks('Snapshot', r.snapshot);
  children.add(
    body('No AI. No calibrated health score. Unknown checks are not passes.'),
  );
  addChunks('Findings', r.findings.length.toString());
  if (r.suppressedFindings.isNotEmpty) {
    addChunks('Suppressed findings', r.suppressedFindings.length.toString());
  }
  addChunks('Confirmed critical', metrics['confirmedCritical'].toString());
  addChunks(
    'Fully evaluated coverage',
    '${metrics['fullyEvaluatedPercent'] ?? 'Not assessed'}',
  );
  addChunks(
    'Provisional bounded conformance',
    '${score['value'] ?? 'Not assessed'} / 100; ${score['eligibleRules']} eligible rules',
  );
  addChunks('Method', score['note'].toString());
  void addBars(String title, Map<String, dynamic> counts) {
    children.add(heading(title));
    final max = counts.values.whereType<num>().fold<num>(
      1,
      (a, b) => a > b ? a : b,
    );
    for (final e in counts.entries) {
      final n = e.value is num ? e.value as num : 0;
      children.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 5),
          child: pw.Row(
            children: [
              pw.SizedBox(
                width: 105,
                child: pw.Text(
                  ascii(e.key),
                  style: pw.TextStyle(fontSize: 9, color: muted),
                ),
              ),
              pw.Container(
                width: 180,
                height: 8,
                color: PdfColors.grey200,
                alignment: pw.Alignment.centerLeft,
                child: pw.Container(
                  width: (180 * n / max).toDouble(),
                  height: 8,
                  color: accent,
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Text(n.toString(), style: pw.TextStyle(fontSize: 9)),
            ],
          ),
        ),
      );
    }
  }

  addBars('Findings by severity', objectOf(metrics['severityCounts']));
  addBars('Assessment status distribution', objectOf(metrics['statusCounts']));
  children.add(heading('Report contents / section guide'));
  for (var i = 0; i < v.visibleSections.length; i++) {
    children.add(
      body(
        '${(i + 1).toString().padLeft(2, '0')}  ${v.visibleSections[i].title}',
        size: 9,
      ),
    );
  }
  children.add(heading('Project and engineering inventory'));
  final semantic = objectOf(r.reportFacts['semanticAnalysis']);
  if (semantic.isNotEmpty) {
    children.add(heading('Resolved semantic analysis'));
    for (final e in semantic.entries) {
      if (e.value is! List && e.value is! Map)
        addChunks(e.key, e.value.toString());
    }
    addChunks(
      'Detailed graphs',
      'Project-local symbol, reference, call, inheritance, bounded flow and candidate dispatch records are available in findings.json.',
    );
  }
  for (final e in {
    ...r.inventory,
    ...objectOf(r.reportFacts['environment']),
    ...objectOf(r.reportFacts['inventory']),
  }.entries)
    addChunks(e.key, jsonEncode(e.value));
  final collection = objectOf(r.reportFacts['evidenceCollection']);
  if (collection.isNotEmpty) {
    children.add(heading('Evidence collection'));
    addChunks('Network enabled', collection['networkEnabled'].toString());
    addChunks('Record counts', jsonEncode(collection['recordCounts']));
    addChunks('Ledger omitted events', collection['omittedEvents'].toString());
    addChunks('Collection limitations', collection['note'].toString());
    for (final raw in listOf(collection['events']))
      addChunks('Collection event', jsonEncode(raw));
    children.add(heading('Collected observations (before policy validation)'));
    for (final raw in listOf(collection['measurements']))
      addChunks('Observation', jsonEncode(raw));
  }
  children.add(heading('Engineering divisions'));
  for (final m in v.divisionMetrics.values) {
    final x = objectOf(m),
        c = objectOf(x['statusCounts']),
        s = objectOf(x['boundedConformance']);
    addChunks(
      x['title'].toString(),
      '${c['evaluated']} / ${x['selected']} fully evaluated; ${x['findingCount']} findings; bounded index ${s['value'] ?? 'N/A'} (${s['eligibleRules']} eligible)',
    );
  }
  if (v.visibleSections.any((s) => s.id == 'architecture')) {
    children.add(heading('Architecture and module relationships'));
    for (final e in (r.recommendations?.context ?? <String, dynamic>{}).entries)
      addChunks(e.key, jsonEncode(e.value));
    addChunks(
      'Relationship limitations',
      r.reportFacts['relationshipLimit']?.toString() ??
          'No graph evidence supplied.',
    );
    for (final n in listOf(r.reportFacts['modules'])) {
      final x = objectOf(n);
      addChunks('Module', '${x['name']} | ${x['dartFiles']} Dart files');
    }
    for (final raw in listOf(r.reportFacts['moduleEdges'])) {
      final e = objectOf(raw);
      addChunks(
        'Module edge',
        '${e['from']} -> ${e['to']} | ${e['filePairs']} distinct file pairs',
      );
    }
  }
  if (v.visibleSections.any((s) => s.id == 'structure')) {
    children.add(heading('Project structure and relocation previews'));
    for (final raw in listOf(r.reportFacts['sourcePaths']))
      addChunks('Observed path', raw.toString());
    for (final a in v.relocations) {
      addChunks('Existing', a['from'].toString());
      addChunks('Proposed (${a['status']})', a['to'].toString());
      addChunks('Action / affected files', jsonEncode(a));
    }
  }
  if (v.visibleSections.any((s) => s.id == 'packages')) {
    children.add(heading('Package and dependency inventory'));
    addChunks(
      'Lockfile state',
      r.reportFacts['lockfileState']?.toString() ?? 'Not assessed',
    );
    for (final raw in listOf(r.reportFacts['packages'])) {
      final e = objectOf(raw);
      addChunks(
        e['name'].toString(),
        '${e['relationship']} | locked ${e['lockedVersion'] ?? 'unknown'} | ${e['source'] ?? 'unknown source'} | ${e['literalImportFiles']} referencing files. ${e['usageNote']}',
      );
    }
  }
  children.add(heading('Engineering domain assessments'));
  children.add(
    body(
      'Domain summaries overlap. Detailed findings and complete selected-rule outcomes follow.',
    ),
  );
  for (final s in v.sectionSummaries.where(
    (x) => listOf(x['tags']).isNotEmpty,
  )) {
    final m = objectOf(s['metrics']);
    children.add(heading(s['title'].toString()));
    addChunks('Scope', s['note'].toString());
    if (m['selected'] == 0) {
      children.add(body('Not selected for this audit.'));
    } else {
      addChunks(
        'Assessment',
        '${m['selected']} selected; ${m['findingCount']} findings; ${jsonEncode(m['statusCounts'])}',
      );
      addChunks('Rule IDs', listOf(s['ruleIds']).join(', '));
    }
  }
  children.add(heading('Detailed findings and recommendations'));
  if (r.findings.isEmpty)
    children.add(
      body('No findings emitted. Review coverage before drawing conclusions.'),
    );
  for (final f in r.findings.take(_maxPdfDetailedItems)) {
    addChunks('Finding', '${f.rule} | ${byId[f.rule]?['title'] ?? ''}');
    addChunks(
      'Location',
      '${f.kind} / ${f.severity} | ${f.path}${f.line == null ? '' : ':${f.line}'}',
    );
    addChunks('Identity', f.identity);
    addChunks('Evidence', f.evidence);
    addChunks('Recommendation', f.recommendation);
    children.add(pw.Divider(color: PdfColors.grey300));
  }
  if (r.findings.length > _maxPdfDetailedItems) {
    addChunks(
      'PDF pagination cap',
      'Showing first $_maxPdfDetailedItems of ${r.findings.length} findings to keep PDF rendering bounded. See findings.json and index.html for the complete list.',
    );
  }
  if (r.suppressedFindings.isNotEmpty) {
    children.add(heading('Suppressed findings'));
    for (final sf in r.suppressedFindings.take(_maxPdfDetailedItems)) {
      addChunks(
        'Suppressed',
        '${sf.finding.rule} | ${sf.finding.path} | owner=${sf.owner} | reason=${sf.reason}${sf.expiresUtc == null ? '' : ' | expires=${sf.expiresUtc}'}',
      );
    }
  }
  final plan = r.recommendations;
  if (plan != null) {
    children.add(heading('Prioritized improvement plan'));
    children.add(
      body(
        'Review only: no executable patches, automatic edits or calibrated effort estimates.',
      ),
    );
    for (final a in plan.actions.take(_maxPdfDetailedItems)) {
      addChunks('Action', '${a.id} | ${a.title}');
      addChunks('Rules', a.rules.join(', '));
      addChunks('Status', '${a.status} / ${a.severity} / ${a.level}');
      addChunks('Recommendation', a.guidance);
      addChunks('Root cause', a.rootCause);
      addChunks('Confidence', a.confidence);
      addChunks('Risk / effort', '${a.risk} / ${a.effort}');
      for (final section in <String, List<String>>{
        'Evidence': a.evidence,
        'Affected': a.affectedFiles,
        'Prerequisite / conflict': a.prerequisites,
        'Alternative': a.alternatives,
        'Validation': a.validation,
        'Limitation': a.limitations,
        'Reference': a.references,
        'Dependency': a.dependsOn,
      }.entries) {
        for (final v in section.value) addChunks(section.key, v);
      }
      for (final item in a.proposal.entries)
        addChunks(item.key, jsonEncode(item.value));
      children.add(pw.Divider(color: PdfColors.grey300));
    }
    if (plan.actions.length > _maxPdfDetailedItems) {
      addChunks(
        'PDF pagination cap',
        'Showing first $_maxPdfDetailedItems of ${plan.actions.length} actions. See recommendations.json and index.html for all actions.',
      );
    }
    children.add(heading('Evidence and coverage tasks'));
    for (final t in plan.evidenceTasks) {
      addChunks('Evidence task', '${t.ruleId} | ${t.title}');
      addChunks(t.status, t.reason);
      addChunks('Required facts', t.requiredFacts);
      for (final v in t.validation) addChunks('Validation', v);
      for (final v in t.references) addChunks('Reference', v);
    }
  }
  children.add(heading('Audit comparison'));
  for (final e in v.comparison.entries) {
    if (e.key != 'changes') addChunks(e.key, jsonEncode(e.value));
  }
  for (final e in listOf(v.comparison['changes']))
    addChunks('Finding comparison', jsonEncode(e));
  children.add(heading('Assessment coverage and limitations'));
  for (final o in r.outcomes)
    addChunks(
      o.id,
      '${o.status} | ${o.findings.length} finding(s): ${o.detail}',
    );
  for (final l in r.limitations) addChunks('Limitation', l);
  children.add(heading('Command reference'));
  for (final line in commandReference().split('\n')) {
    if (line.trim().isNotEmpty) addChunks(' ', line);
  }
  children.add(heading('Technical references'));
  for (final ref in v.references) addChunks('Reference', ref);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(38, 42, 38, 42),
      maxPages: 2000,
      header: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(bottom: 8),
        child: pw.Text(
          'REFINO | STANDARD AUDIT',
          style: pw.TextStyle(fontSize: 8, color: muted),
        ),
      ),
      footer: (ctx) => pw.Container(
        alignment: pw.Alignment.centerRight,
        margin: const pw.EdgeInsets.only(top: 8),
        child: pw.Text(
          '${ctx.pageNumber} / ${ctx.pagesCount}',
          style: pw.TextStyle(fontSize: 8, color: muted),
        ),
      ),
      build: (_) => children,
    ),
  );
  return doc.save();
}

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
