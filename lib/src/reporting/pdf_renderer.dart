import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../model.dart';
import '../reporting.dart' show ascii;
import 'brand_assets.dart';
import 'report_view.dart';

// Safety ceiling only for extreme synthetic stress tests (e.g. 10k occurrences);
// normal project reports render every batch and every exact location without truncation.
const _maxPdfBatches = 500;
const _maxPdfLocationsPerBatch = 100;

final _primary = PdfColor.fromHex('#02569B');
final _active = PdfColor.fromHex('#027DFD');
final _accent = PdfColor.fromHex('#13B9FD');
final _bg = PdfColor.fromHex('#F5F8FC');
final _heroBg = PdfColor.fromHex('#E8F4FF');
final _ink = PdfColor.fromHex('#16314B');
final _muted = PdfColor.fromHex('#53677D');
final _border = PdfColor.fromHex('#DCE5EF');
final _slateBar = PdfColor.fromHex('#CBD5E1');
final _critColor = PdfColor.fromHex('#9F1239');
final _highColor = PdfColor.fromHex('#9A3412');

PdfColor _sevColor(String sev) {
  switch (sev) {
    case 'critical':
      return _critColor;
    case 'high':
      return _highColor;
    case 'medium':
      return _primary;
    case 'low':
      return _active;
    default:
      return _muted;
  }
}

String _safe(String raw, [int max = 420]) {
  final clean = ascii(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
  final clipped = clean.length <= max
      ? clean
      : '${clean.substring(0, max - 3)}...';
  return clipped.replaceAllMapped(RegExp(r'[^\s]{54}'), (m) => '${m[0]} ');
}

pw.Widget _heading(String title) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 12, bottom: 5),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        ascii(title),
        style: pw.TextStyle(
          fontSize: 13,
          fontWeight: pw.FontWeight.bold,
          color: _primary,
        ),
      ),
      pw.SizedBox(height: 2),
      pw.Container(height: 0.8, color: _border),
    ],
  ),
);

pw.Widget _metricBox(String label, String value, String note) => pw.Expanded(
  child: pw.Container(
    padding: const pw.EdgeInsets.fromLTRB(9, 8, 9, 8),
    decoration: pw.BoxDecoration(
      color: PdfColors.white,
      border: pw.Border.all(color: _border, width: 0.7),
      borderRadius: pw.BorderRadius.circular(5),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          ascii(label),
          style: pw.TextStyle(
            fontSize: 7,
            fontWeight: pw.FontWeight.bold,
            color: _muted,
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          ascii(value),
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: _primary,
          ),
        ),
        pw.Text(
          _safe(note, 34),
          style: pw.TextStyle(fontSize: 6.8, color: _muted),
        ),
      ],
    ),
  ),
);

pw.Widget _table(List<String> headers, List<List<String>> rows) => pw.Table(
  border: pw.TableBorder.all(color: _border, width: 0.5),
  children: [
    pw.TableRow(
      decoration: pw.BoxDecoration(color: _heroBg),
      children: [
        for (final col in headers)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: pw.Text(
              ascii(col),
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              ),
            ),
          ),
      ],
    ),
    for (var i = 0; i < rows.length; i++)
      pw.TableRow(
        decoration: pw.BoxDecoration(color: i.isEven ? PdfColors.white : _bg),
        children: [
          for (final cell in rows[i])
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 4,
              ),
              child: pw.Text(
                _safe(cell, 160),
                style: pw.TextStyle(fontSize: 7.3, color: _ink),
              ),
            ),
        ],
      ),
  ],
);

Future<List<int>> renderExecutivePdf(AuditReport r, ReportView v) async {
  final doc = pw.Document(
    title: 'Refino Engineering Assessment - ${ascii(r.project)}',
    author: 'Refino',
  );
  final facts = r.reportFacts,
      status = objectOf(v.metrics['statusCounts']),
      inv = objectOf(facts['inventory']).isEmpty
          ? r.inventory
          : objectOf(facts['inventory']),
      env = objectOf(facts['environment']),
      sem = objectOf(facts['semanticAnalysis']),
      plan = r.recommendations,
      ws = v.workspace;

  final evaluated = status['evaluated'] as int? ?? 0;
  final partial = status['partial'] as int? ?? 0;
  final notAssessed = status['not_assessed'] as int? ?? 0;
  final notApplicable = status['not_applicable'] as int? ?? 0;
  final totalRules = r.outcomes.isEmpty ? 1 : r.outcomes.length;
  final evalW = (490.0 * evaluated / totalRules).clamp(0.0, 490.0);
  final partialW = (490.0 * partial / totalRules).clamp(0.0, 490.0 - evalW);
  final restW = (490.0 - evalW - partialW).clamp(0.0, 490.0);

  final resolvedUnits = (sem['resolvedUnits'] is int)
      ? sem['resolvedUnits'] as int
      : 0;
  final flowTotal = sem['flowFunctions'] as int? ?? 0;
  final flowIncomplete = sem['incompleteFlowFunctions'] as int? ?? 0;
  final projectType =
      env['projectType']?.toString() ??
      r.inventory['projectType']?.toString() ??
      'Dart';
  final createdDate = r.created.toUtc().toIso8601String().substring(0, 10);
  final actionable = ws.candidateCount + ws.confirmedCount;

  final packages = listOf(facts['packages']).map(objectOf).toList();
  final directPkgs = packages
      .where(
        (p) =>
            p['relationship'] == 'direct' || p['relationship'] == 'development',
      )
      .toList();

  final brandMarkImage = pw.MemoryImage(refinoMarkPngBytes);
  final children = <pw.Widget>[
    // Official Refino Hero Banner
    pw.Container(
      padding: const pw.EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: pw.BoxDecoration(
        color: _heroBg,
        border: pw.Border(left: pw.BorderSide(color: _active, width: 4)),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.only(right: 12, top: 2),
            child: pw.Image(brandMarkImage, width: 26, height: 32),
          ),
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'REFINO ENGINEERING ASSESSMENT / ${ascii(r.project).toUpperCase()}',
                  style: pw.TextStyle(
                    fontSize: 7.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                    letterSpacing: 1.0,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  '${_safe(r.project, 44)} engineering review',
                  style: pw.TextStyle(
                    fontSize: 17,
                    fontWeight: pw.FontWeight.bold,
                    color: _ink,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  '$projectType | Scope: ${ascii(r.scope)} | Refino $version | Host Dart ${ascii(r.sdk)} | $createdDate',
                  style: pw.TextStyle(fontSize: 8, color: _muted),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Assessment coverage: $evaluated of ${r.outcomes.length} rules fully evaluated ($partial partial, $notAssessed not assessed${notApplicable > 0 ? ', $notApplicable not applicable' : ''}). Deterministic Phase 1 audit; no AI and no automatic source modifications.',
                  style: pw.TextStyle(fontSize: 8, color: _ink),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    pw.SizedBox(height: 10),
    // 4 Metric Cards
    pw.Row(
      children: [
        _metricBox(
          'Review candidates',
          '$actionable',
          '${ws.distinctIssueTypes} issue types',
        ),
        pw.SizedBox(width: 8),
        _metricBox(
          'Review batches',
          '${ws.tasks.length}',
          'Rule, file & known owner',
        ),
        pw.SizedBox(width: 8),
        _metricBox(
          'Observations',
          '${ws.observations.length}',
          'Separate from defects',
        ),
        pw.SizedBox(width: 8),
        _metricBox(
          'Source files',
          '${r.sourceCount}',
          '$resolvedUnits resolved units',
        ),
      ],
    ),
    pw.SizedBox(height: 8),
    // Coverage Bar & Confidence Note
    pw.Text(
      'Assessment confidence (no overall health score promoted)',
      style: pw.TextStyle(
        fontSize: 8.5,
        fontWeight: pw.FontWeight.bold,
        color: _primary,
      ),
    ),
    pw.SizedBox(height: 4),
    pw.Row(
      children: [
        if (evalW > 0) pw.Container(width: evalW, height: 7, color: _primary),
        if (partialW > 0)
          pw.Container(width: partialW, height: 7, color: _accent),
        if (restW > 0) pw.Container(width: restW, height: 7, color: _slateBar),
      ],
    ),
    pw.SizedBox(height: 4),
    pw.Text(
      'Evaluated: $evaluated | Partial: $partial | Not assessed: $notAssessed | Resolved units: $resolvedUnits/${r.sourceCount}${flowTotal > 0 ? ' | Incomplete flow functions: $flowIncomplete/$flowTotal' : ''}',
      style: pw.TextStyle(fontSize: 7.5, color: _muted),
    ),

    // Start Here — Review Areas
    _heading('Start here - review sequence'),
    if (ws.reviewAreas.isEmpty)
      pw.Text(
        'No candidate or confirmed findings emitted in this scope.',
        style: pw.TextStyle(fontSize: 8, color: _muted),
      )
    else
      _table(
        ['Review area', 'Locations', 'Batches', 'Suggested order'],
        ws.reviewAreas
            .map(
              (a) => [
                a.area,
                '${a.locations}',
                '${a.batches}',
                '${a.suggestedOrder}',
              ],
            )
            .toList(),
      ),

    // Application Understanding
    _heading('What we understand'),
    pw.Text(
      'Architecture candidate: ${_safe(plan?.context['layoutCandidate']?.toString() ?? 'Observed Dart layout', 80)}. Modules: ${listOf(facts['modules']).length}; literal module relationships: ${listOf(facts['moduleEdges']).length}. Physical Dart lines: ${inv['physicalDartLines'] ?? 0}; classes: ${inv['classes'] ?? 0}; methods: ${inv['methods'] ?? 0}; functions: ${inv['functionDeclarations'] ?? 0}.',
      style: pw.TextStyle(fontSize: 8, color: _ink),
    ),

    // All Review Batches (complete locations & paths, no silent truncation)
    _heading(
      'Consolidated review batches (${ws.tasks.length} batches, $actionable locations)',
    ),
    if (ws.tasks.isEmpty)
      pw.Text(
        'No review batches generated for this audit scope.',
        style: pw.TextStyle(fontSize: 8, color: _muted),
      )
    else ...[
      for (final t in ws.tasks.take(_maxPdfBatches))
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 7),
          padding: const pw.EdgeInsets.fromLTRB(9, 7, 9, 7),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            border: pw.Border(
              left: pw.BorderSide(color: _sevColor(t.severity), width: 3),
              top: pw.BorderSide(color: _border, width: 0.5),
              right: pw.BorderSide(color: _border, width: 0.5),
              bottom: pw.BorderSide(color: _border, width: 0.5),
            ),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      '${ascii(t.id)} - ${_safe(t.title, 70)}',
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: _ink,
                      ),
                    ),
                  ),
                  pw.Text(
                    '${t.occurrences.length} ${t.occurrences.length == 1 ? 'location' : 'locations'}',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _primary,
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                'Area: ${ascii(t.group)} | Rule: ${ascii(t.rule)} | Severity: ${ascii(t.severity).toUpperCase()} | ${ascii(t.kind)}${t.owner == null ? '' : ' | Owner: ${ascii(t.owner!)}'}',
                style: pw.TextStyle(
                  fontSize: 7.2,
                  color: _sevColor(t.severity),
                ),
              ),
              pw.Text(
                'File: ${_safe(t.path, 120)}',
                style: pw.TextStyle(
                  fontSize: 7.5,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _safe(t.advice, 340),
                style: pw.TextStyle(fontSize: 7.8, color: _ink),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                'Locations:',
                style: pw.TextStyle(
                  fontSize: 7.2,
                  fontWeight: pw.FontWeight.bold,
                  color: _primary,
                ),
              ),
              for (final o in t.occurrences.take(_maxPdfLocationsPerBatch))
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 6, top: 1.5),
                  child: pw.Text(
                    '- ${_safe(o.location, 100)} : ${_safe(o.evidence, 180)} (${ascii(o.recommendationId ?? o.id)})',
                    style: pw.TextStyle(fontSize: 7, color: _muted),
                  ),
                ),
              if (t.occurrences.length > _maxPdfLocationsPerBatch)
                pw.Text(
                  '  ... plus ${t.occurrences.length - _maxPdfLocationsPerBatch} additional location(s) in findings.json and index.html.',
                  style: pw.TextStyle(fontSize: 6.8, color: _muted),
                ),
              pw.SizedBox(height: 3),
              pw.Text(
                'Acceptance / validation: ${_safe(t.validation, 220)}',
                style: pw.TextStyle(fontSize: 7.2, color: _ink),
              ),
            ],
          ),
        ),
      if (ws.tasks.length > _maxPdfBatches)
        pw.Text(
          'Explicit PDF safety cap reached: rendered $_maxPdfBatches of ${ws.tasks.length} batches. Complete list is in findings.json and index.html.',
          style: pw.TextStyle(fontSize: 7.5, color: _muted),
        ),
    ],

    // Observations (separate from defects)
    if (ws.observations.isNotEmpty) ...[
      _heading('Observations (separate from defects)'),
      _table([
        'Rule',
        'Path',
        'Evidence',
      ], ws.observations.map((o) => [o.rule, o.path, o.evidence]).toList()),
    ],

    // Suppressed findings
    if (r.suppressedFindings.isNotEmpty) ...[
      _heading('Suppressed findings (${r.suppressedFindings.length})'),
      _table(
        ['Rule', 'Path', 'Owner', 'Reason'],
        r.suppressedFindings
            .take(50)
            .map(
              (sf) => [sf.finding.rule, sf.finding.path, sf.owner, sf.reason],
            )
            .toList(),
      ),
    ],

    // Direct & Dev Dependencies
    if (directPkgs.isNotEmpty) ...[
      _heading(
        'Direct and development dependencies (${directPkgs.length} of ${packages.length} locked)',
      ),
      _table(
        ['Package', 'Role', 'Version', 'Import files'],
        directPkgs
            .map(
              (p) => [
                p['name'].toString(),
                p['relationship'].toString(),
                (p['lockedVersion'] ?? 'sdk/unpinned').toString(),
                '${p['literalImportFiles']}',
              ],
            )
            .toList(),
      ),
    ],

    // Audit comparison & limitations
    _heading('Audit comparison & limitations'),
    pw.Text(
      'Comparison status: ${ascii(v.comparison['status'].toString())} - ${_safe(v.comparison['reason'].toString(), 200)}',
      style: pw.TextStyle(fontSize: 7.6, color: _ink),
    ),
    if (v.comparison['status'] == 'comparable_subset')
      pw.Text(
        'New: ${v.comparison['new']} | No longer observed: ${v.comparison['noLongerObserved']} | Unchanged: ${v.comparison['unchanged']}',
        style: pw.TextStyle(
          fontSize: 7.6,
          fontWeight: pw.FontWeight.bold,
          color: _primary,
        ),
      ),
    pw.SizedBox(height: 4),
    for (final l in r.limitations)
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 2),
        child: pw.Text(
          '- ${_safe(l, 180)}',
          style: pw.TextStyle(fontSize: 7.2, color: _muted),
        ),
      ),
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(32, 34, 32, 34),
      maxPages: 400,
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox.shrink()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.only(bottom: 4),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: _border, width: 0.6),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'refino. | ${_safe(r.project, 36)} Engineering Assessment',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _primary,
                    ),
                  ),
                  pw.Text(
                    '${ascii(r.scope)} | $version',
                    style: pw.TextStyle(fontSize: 7.2, color: _muted),
                  ),
                ],
              ),
            ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.only(top: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _border, width: 0.6)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Refino - Engineer Better. (Offline Phase 1 Engineering Workspace)',
              style: pw.TextStyle(fontSize: 7, color: _muted),
            ),
            pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: pw.TextStyle(
                fontSize: 7.2,
                fontWeight: pw.FontWeight.bold,
                color: _primary,
              ),
            ),
          ],
        ),
      ),
      build: (_) => children,
    ),
  );
  return doc.save();
}
