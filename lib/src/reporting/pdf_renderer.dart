import 'dart:math' as math;

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../catalog.dart';
import '../model.dart';
import '../reporting.dart' show ascii;
import 'report_view.dart';

const _maxPdfActions = 25;
const _maxPdfFindings = 120;

final _navy = PdfColor.fromHex('#0F172A');
final _slate = PdfColor.fromHex('#334155');
final _muted = PdfColor.fromHex('#64748B');
final _border = PdfColor.fromHex('#CBD5E1');
final _surface = PdfColor.fromHex('#F8FAFC');
final _teal = PdfColor.fromHex('#0D9488');
final _tealSoft = PdfColor.fromHex('#CCFBF1');
final _sky = PdfColor.fromHex('#0284C7');
final _indigo = PdfColor.fromHex('#4F46E5');
final _crit = PdfColor.fromHex('#E11D48');
final _high = PdfColor.fromHex('#EA580C');
final _med = PdfColor.fromHex('#CA8A04');
final _low = PdfColor.fromHex('#0284C7');
final _info = PdfColor.fromHex('#0D9488');

PdfColor _sevColor(String sev) {
  switch (sev) {
    case 'critical':
      return _crit;
    case 'high':
      return _high;
    case 'medium':
      return _med;
    case 'low':
      return _low;
    default:
      return _info;
  }
}

String _clip(String raw, [int max = 180]) {
  final clean = ascii(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
  final clipped = clean.length <= max
      ? clean
      : '${clean.substring(0, max - 3)}...';
  return clipped.replaceAllMapped(RegExp(r'[^\s]{44}'), (m) => '${m[0]} ');
}

pw.Widget _sectionTitle(String eyebrow, String title) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 12, bottom: 6),
  child: pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Text(
        ascii(eyebrow).toUpperCase(),
        style: pw.TextStyle(
          fontSize: 7,
          fontWeight: pw.FontWeight.bold,
          color: _teal,
          letterSpacing: 1.1,
        ),
      ),
      pw.SizedBox(height: 1),
      pw.Row(
        children: [
          pw.Text(
            ascii(title),
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(child: pw.Container(height: 0.7, color: _border)),
        ],
      ),
    ],
  ),
);

pw.Widget _kpiCard(String label, String value, String sub, PdfColor accent) =>
    pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.fromLTRB(9, 8, 9, 8),
        decoration: pw.BoxDecoration(
          color: _surface,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: _border, width: 0.6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Container(width: 24, height: 2.5, color: accent),
            pw.SizedBox(height: 5),
            pw.Text(
              ascii(label).toUpperCase(),
              style: pw.TextStyle(
                fontSize: 6.5,
                fontWeight: pw.FontWeight.bold,
                color: _muted,
              ),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              ascii(value),
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
                color: _navy,
              ),
            ),
            pw.Text(
              _clip(sub, 34),
              style: pw.TextStyle(fontSize: 6.8, color: _muted),
            ),
          ],
        ),
      ),
    );

pw.Widget _pill(String label, PdfColor color) => pw.Container(
  padding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
  decoration: pw.BoxDecoration(
    color: color,
    borderRadius: pw.BorderRadius.circular(3),
  ),
  child: pw.Text(
    ascii(label).toUpperCase(),
    style: pw.TextStyle(
      fontSize: 6.2,
      fontWeight: pw.FontWeight.bold,
      color: PdfColors.white,
    ),
  ),
);

/// Vector Severity Donut Chart drawn with crisp polyline wedges.
pw.Widget _vectorSeverityDonut(Map<String, dynamic> counts, int total) {
  final order = ['critical', 'high', 'medium', 'low', 'info'];
  final denom = total > 0 ? total.toDouble() : 1.0;

  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _surface,
      borderRadius: pw.BorderRadius.circular(7),
      border: pw.Border.all(color: _border, width: 0.6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          'SEVERITY DISTRIBUTION',
          style: pw.TextStyle(
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
            color: _slate,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Stack(
              alignment: pw.Alignment.center,
              children: [
                pw.CustomPaint(
                  size: const PdfPoint(92, 92),
                  painter: (PdfGraphics canvas, PdfPoint size) {
                    final cx = size.x / 2, cy = size.y / 2;
                    final rOut = 42.0, rIn = 25.0;
                    void drawRing(double startA, double endA, PdfColor color) {
                      final steps = math.max(
                        6,
                        ((endA - startA).abs() * 18).ceil(),
                      );
                      canvas.setFillColor(color);
                      for (var i = 0; i <= steps; i++) {
                        final a = startA + (endA - startA) * i / steps;
                        final x = cx + rOut * math.cos(a);
                        final y = cy + rOut * math.sin(a);
                        if (i == 0) {
                          canvas.moveTo(x, y);
                        } else {
                          canvas.lineTo(x, y);
                        }
                      }
                      for (var i = steps; i >= 0; i--) {
                        final a = startA + (endA - startA) * i / steps;
                        canvas.lineTo(
                          cx + rIn * math.cos(a),
                          cy + rIn * math.sin(a),
                        );
                      }
                      canvas.closePath();
                      canvas.fillPath();
                    }

                    if (total == 0) {
                      drawRing(0, 2 * math.pi, _border);
                      return;
                    }
                    var angle = math.pi / 2;
                    for (final k in order) {
                      final v = (counts[k] is num)
                          ? (counts[k] as num).toDouble()
                          : 0.0;
                      if (v <= 0) continue;
                      final sweep = 2 * math.pi * (v / denom);
                      drawRing(angle, angle - sweep, _sevColor(k));
                      angle -= sweep;
                    }
                  },
                ),
                pw.Column(
                  mainAxisSize: pw.MainAxisSize.min,
                  children: [
                    pw.Text(
                      '$total',
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                        color: _navy,
                      ),
                    ),
                    pw.Text(
                      'TOTAL',
                      style: pw.TextStyle(fontSize: 5.5, color: _muted),
                    ),
                  ],
                ),
              ],
            ),
            pw.SizedBox(width: 12),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final k in order)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 4),
                      child: pw.Row(
                        children: [
                          pw.Container(
                            width: 7,
                            height: 7,
                            decoration: pw.BoxDecoration(
                              color: _sevColor(k),
                              borderRadius: pw.BorderRadius.circular(2),
                            ),
                          ),
                          pw.SizedBox(width: 5),
                          pw.Expanded(
                            child: pw.Text(
                              k.toUpperCase(),
                              style: pw.TextStyle(fontSize: 7, color: _slate),
                            ),
                          ),
                          pw.Text(
                            '${counts[k] ?? 0}',
                            style: pw.TextStyle(
                              fontSize: 7.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Vector 6-Division Hexagonal Radar Chart showing assessed rule coverage.
pw.Widget _vectorDivisionRadar(Map<String, dynamic> divisionMetrics) {
  final keys = ['D', 'F', 'A', 'E', 'Q', 'P'];
  const labels = ['Dart', 'Flutter', 'Arch', 'Pkgs', 'Quality', 'Perf'];
  final ratios = <double>[];
  for (final k in keys) {
    final m = objectOf(divisionMetrics[k]);
    final c = objectOf(m['statusCounts']);
    final sel = (m['selected'] is int && (m['selected'] as int) > 0)
        ? m['selected'] as int
        : 1;
    final assessed =
        (c['evaluated'] as int? ?? 0) + (c['partial'] as int? ?? 0);
    ratios.add((assessed / sel).clamp(0.14, 1.0));
  }

  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _surface,
      borderRadius: pw.BorderRadius.circular(7),
      border: pw.Border.all(color: _border, width: 0.6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '6-DIVISION ASSESSED RADAR',
          style: pw.TextStyle(
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
            color: _slate,
          ),
        ),
        pw.SizedBox(height: 6),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.CustomPaint(
              size: const PdfPoint(94, 94),
              painter: (PdfGraphics canvas, PdfPoint size) {
                final cx = size.x / 2, cy = size.y / 2, maxR = 40.0;
                // Concentric hex guides
                canvas
                  ..setStrokeColor(_border)
                  ..setLineWidth(0.5);
                for (final ring in [0.33, 0.66, 1.0]) {
                  for (var i = 0; i < 6; i++) {
                    final a = math.pi / 2 - i * math.pi / 3;
                    final x = cx + maxR * ring * math.cos(a);
                    final y = cy + maxR * ring * math.sin(a);
                    if (i == 0) {
                      canvas.moveTo(x, y);
                    } else {
                      canvas.lineTo(x, y);
                    }
                  }
                  canvas
                    ..closePath()
                    ..strokePath();
                }
                // Axes
                for (var i = 0; i < 6; i++) {
                  final a = math.pi / 2 - i * math.pi / 3;
                  canvas
                    ..moveTo(cx, cy)
                    ..lineTo(cx + maxR * math.cos(a), cy + maxR * math.sin(a))
                    ..strokePath();
                }
                // Data polygon fill + stroke
                canvas.setFillColor(_tealSoft);
                for (var i = 0; i < 6; i++) {
                  final a = math.pi / 2 - i * math.pi / 3;
                  final x = cx + maxR * ratios[i] * math.cos(a);
                  final y = cy + maxR * ratios[i] * math.sin(a);
                  if (i == 0) {
                    canvas.moveTo(x, y);
                  } else {
                    canvas.lineTo(x, y);
                  }
                }
                canvas
                  ..closePath()
                  ..fillPath();

                canvas
                  ..setStrokeColor(_teal)
                  ..setLineWidth(1.4);
                for (var i = 0; i < 6; i++) {
                  final a = math.pi / 2 - i * math.pi / 3;
                  final x = cx + maxR * ratios[i] * math.cos(a);
                  final y = cy + maxR * ratios[i] * math.sin(a);
                  if (i == 0) {
                    canvas.moveTo(x, y);
                  } else {
                    canvas.lineTo(x, y);
                  }
                }
                canvas
                  ..closePath()
                  ..strokePath();
              },
            ),
            pw.SizedBox(width: 10),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (var i = 0; i < 6; i++)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 3),
                      child: pw.Row(
                        children: [
                          pw.Expanded(
                            child: pw.Text(
                              labels[i],
                              style: pw.TextStyle(fontSize: 6.8, color: _slate),
                            ),
                          ),
                          pw.Text(
                            '${(ratios[i] * 100).round()}% | ${objectOf(divisionMetrics[keys[i]])['findingCount'] ?? 0} fnd',
                            style: pw.TextStyle(
                              fontSize: 6.8,
                              fontWeight: pw.FontWeight.bold,
                              color: _navy,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

pw.Widget _compactBarCard(
  String title,
  List<MapEntry<String, int>> entries,
  PdfColor barColor,
  String emptyText,
) {
  final maxVal = entries.isEmpty || entries.first.value <= 0
      ? 1
      : entries.first.value;
  return pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _surface,
      borderRadius: pw.BorderRadius.circular(7),
      border: pw.Border.all(color: _border, width: 0.6),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          ascii(title).toUpperCase(),
          style: pw.TextStyle(
            fontSize: 7.5,
            fontWeight: pw.FontWeight.bold,
            color: _slate,
          ),
        ),
        pw.SizedBox(height: 7),
        if (entries.isEmpty)
          pw.Text(
            ascii(emptyText),
            style: pw.TextStyle(fontSize: 7.5, color: _muted),
          )
        else
          for (final e in entries)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4.5),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 96,
                    child: pw.Text(
                      _clip(
                        e.key.length > 22
                            ? '...${e.key.substring(e.key.length - 19)}'
                            : e.key,
                        24,
                      ),
                      style: pw.TextStyle(fontSize: 6.8, color: _slate),
                    ),
                  ),
                  pw.SizedBox(width: 4),
                  pw.Expanded(
                    child: pw.Container(
                      height: 6,
                      decoration: pw.BoxDecoration(
                        color: PdfColors.grey200,
                        borderRadius: pw.BorderRadius.circular(3),
                      ),
                      alignment: pw.Alignment.centerLeft,
                      child: pw.Container(
                        width: (102 * e.value / maxVal).clamp(4.0, 102.0),
                        height: 6,
                        decoration: pw.BoxDecoration(
                          color: barColor,
                          borderRadius: pw.BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  pw.SizedBox(
                    width: 18,
                    child: pw.Text(
                      '${e.value}',
                      textAlign: pw.TextAlign.right,
                      style: pw.TextStyle(
                        fontSize: 7,
                        fontWeight: pw.FontWeight.bold,
                        color: _navy,
                      ),
                    ),
                  ),
                ],
              ),
            ),
      ],
    ),
  );
}

Future<List<int>> renderExecutivePdf(AuditReport r, ReportView v) async {
  final doc = pw.Document(
    title: 'Refino Engineering Audit - ${ascii(r.project)}',
    author: 'Refino',
  );
  final metrics = v.metrics,
      score = objectOf(metrics['boundedConformance']),
      status = objectOf(metrics['statusCounts']),
      sevCounts = objectOf(metrics['severityCounts']),
      sem = objectOf(r.reportFacts['semanticAnalysis']),
      plan = r.recommendations;

  final resolvedCount = (sem['resolvedUnits'] is int)
      ? sem['resolvedUnits'] as int
      : 0;
  final semText = r.sourceCount > 0
      ? '${(100 * resolvedCount / r.sourceCount).round()}%'
      : 'N/A';

  // Hotspot files & top triggered rules
  final byFile = <String, int>{};
  final byRule = <String, int>{};
  for (final f in r.findings) {
    byFile.update(f.path, (x) => x + 1, ifAbsent: () => 1);
    byRule.update(f.rule, (x) => x + 1, ifAbsent: () => 1);
  }
  final topFiles =
      (byFile.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(5)
          .toList();
  final topRules =
      (byRule.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(5)
          .toList();

  final children = <pw.Widget>[
    // Executive Cover Banner
    pw.Container(
      decoration: pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.circular(9),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            height: 4,
            decoration: pw.BoxDecoration(
              color: _teal,
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(9),
                topRight: pw.Radius.circular(9),
              ),
            ),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(18, 14, 18, 14),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'refino.',
                      style: pw.TextStyle(
                        fontSize: 22,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Text(
                      'ENGINEERING INTELLIGENCE ASSESSMENT',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: _tealSoft,
                        letterSpacing: 1.2,
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      _clip(r.project, 48),
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'Scope: ${ascii(r.scope)}',
                      style: const pw.TextStyle(
                        fontSize: 8,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.Text(
                      'Refino $version | Dart ${ascii(r.sdk)}',
                      style: pw.TextStyle(fontSize: 7.5, color: _tealSoft),
                    ),
                    pw.Text(
                      'UTC: ${r.created.toUtc().toIso8601String().substring(0, 19)}Z',
                      style: pw.TextStyle(fontSize: 7, color: _border),
                    ),
                    pw.Text(
                      'Snapshot: ${ascii(r.snapshot.length > 14 ? r.snapshot.substring(0, 14) : r.snapshot)}',
                      style: pw.TextStyle(fontSize: 7, color: _border),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    ),
    pw.SizedBox(height: 10),
    // 4-Column Executive KPI Row
    pw.Row(
      children: [
        _kpiCard(
          'Findings',
          '${r.findings.length}',
          '${metrics['confirmedCritical']} confirmed critical',
          _crit,
        ),
        pw.SizedBox(width: 8),
        _kpiCard(
          'Conformance',
          score['value'] == null ? 'N/A' : '${score['value']}/100',
          '${score['eligibleRules']} eligible rules',
          _teal,
        ),
        pw.SizedBox(width: 8),
        _kpiCard(
          'Evaluated',
          metrics['fullyEvaluatedPercent'] == null
              ? 'N/A'
              : '${metrics['fullyEvaluatedPercent']}%',
          '${status['evaluated'] ?? 0} eval / ${status['partial'] ?? 0} partial',
          _sky,
        ),
        pw.SizedBox(width: 8),
        _kpiCard(
          'Semantic Index',
          semText,
          '$resolvedCount/${r.sourceCount} Dart files',
          _indigo,
        ),
      ],
    ),
    pw.SizedBox(height: 10),
    // Side-by-Side Vector Charts (Severity Donut + 6-Division Radar)
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(child: _vectorSeverityDonut(sevCounts, r.findings.length)),
        pw.SizedBox(width: 10),
        pw.Expanded(child: _vectorDivisionRadar(v.divisionMetrics)),
      ],
    ),
    pw.SizedBox(height: 10),
    // Side-by-Side Hotspot Files & Top Triggered Rules
    pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: _compactBarCard(
            'Top Hotspot Files',
            topFiles,
            _high,
            'No file hotspots detected.',
          ),
        ),
        pw.SizedBox(width: 10),
        pw.Expanded(
          child: _compactBarCard(
            'Top Triggered Rules',
            topRules,
            _indigo,
            'No rules triggered.',
          ),
        ),
      ],
    ),
    pw.SizedBox(height: 8),
    // Transparency Notice Box
    pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: pw.BoxDecoration(
        color: _tealSoft,
        border: pw.Border(left: pw.BorderSide(color: _teal, width: 3)),
      ),
      child: pw.Text(
        'Deterministic Phase 1 audit (zero AI, read-only). Unassessed checks are never treated as passes, and no calibrated application health score is emitted. Open index.html for interactive graphs and filters.',
        style: pw.TextStyle(fontSize: 7.3, color: _navy),
      ),
    ),

    // Section 1: 6-Division Engineering Scorecard
    _sectionTitle('01 / Engineering Divisions', 'Division Scorecard'),
    pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.4),
      columnWidths: const {
        0: pw.FlexColumnWidth(3.2),
        1: pw.FlexColumnWidth(1.2),
        2: pw.FlexColumnWidth(1.0),
        3: pw.FlexColumnWidth(1.0),
        4: pw.FlexColumnWidth(1.2),
      },
      children: [
        pw.TableRow(
          decoration: pw.BoxDecoration(color: _navy),
          children: [
            for (final col in [
              'Division',
              'Eval / Sel',
              'Partial',
              'Findings',
              'Index',
            ])
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 4,
                ),
                child: pw.Text(
                  col,
                  style: pw.TextStyle(
                    fontSize: 7,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
          ],
        ),
        ...v.divisionMetrics.values.toList().asMap().entries.map((entry) {
          final x = objectOf(entry.value),
              c = objectOf(x['statusCounts']),
              sc = objectOf(x['boundedConformance']);
          return pw.TableRow(
            decoration: pw.BoxDecoration(
              color: entry.key.isEven ? PdfColors.white : _surface,
            ),
            children: [
              for (final cell in [
                _clip(x['title'].toString(), 40),
                '${c['evaluated']} / ${x['selected']}',
                '${c['partial']}',
                '${x['findingCount']}',
                sc['value'] == null ? 'N/A' : '${sc['value']}/100',
              ])
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: pw.Text(
                    cell,
                    style: pw.TextStyle(fontSize: 7.2, color: _navy),
                  ),
                ),
            ],
          );
        }),
      ],
    ),

    // Section 2: Compact Top Priority Action Plan
    if (plan != null && plan.actions.isNotEmpty) ...[
      _sectionTitle(
        '02 / Action Plan',
        'Top Priority Fixes (${plan.actions.length} total)',
      ),
      for (final a in plan.actions.take(_maxPdfActions))
        pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 6),
          padding: const pw.EdgeInsets.fromLTRB(9, 7, 9, 7),
          decoration: pw.BoxDecoration(
            color: _surface,
            border: pw.Border(
              left: pw.BorderSide(color: _sevColor(a.severity), width: 3),
              top: pw.BorderSide(color: _border, width: 0.4),
              right: pw.BorderSide(color: _border, width: 0.4),
              bottom: pw.BorderSide(color: _border, width: 0.4),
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
                      '${ascii(a.id)}  ${_clip(a.title, 64)}',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _navy,
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 6),
                  _pill(a.severity, _sevColor(a.severity)),
                ],
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                '${_clip(a.path, 72)}  |  Rules: ${ascii(a.rules.join(', '))}  |  Risk: ${ascii(a.risk)}  |  Effort: ${ascii(a.effort)}',
                style: pw.TextStyle(fontSize: 6.7, color: _muted),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                _clip(a.guidance, 210),
                style: pw.TextStyle(fontSize: 7.5, color: _slate),
              ),
            ],
          ),
        ),
      if (plan.actions.length > _maxPdfActions)
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 6),
          child: pw.Text(
            'Showing top $_maxPdfActions of ${plan.actions.length} prioritized actions. Open index.html or recommendations.json for the complete roadmap.',
            style: pw.TextStyle(
              fontSize: 7.2,
              fontStyle: pw.FontStyle.italic,
              color: _muted,
            ),
          ),
        ),
    ],

    // Section 3: Compact Findings Ledger
    _sectionTitle(
      '03 / Findings Ledger',
      'Emitted Findings (${r.findings.length} total)',
    ),
    if (r.findings.isEmpty)
      pw.Text(
        'No findings emitted by executed checks. Inspect coverage in index.html before concluding quality.',
        style: pw.TextStyle(fontSize: 8, color: _slate),
      )
    else ...[
      pw.Table(
        border: pw.TableBorder.all(color: _border, width: 0.4),
        columnWidths: const {
          0: pw.FlexColumnWidth(0.95),
          1: pw.FlexColumnWidth(0.9),
          2: pw.FlexColumnWidth(2.2),
          3: pw.FlexColumnWidth(3.4),
        },
        children: [
          pw.TableRow(
            decoration: pw.BoxDecoration(color: _navy),
            children: [
              for (final col in ['Rule', 'Severity', 'Location', 'Evidence'])
                pw.Padding(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 4,
                  ),
                  child: pw.Text(
                    col,
                    style: pw.TextStyle(
                      fontSize: 6.8,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                ),
            ],
          ),
          ...r.findings.take(_maxPdfFindings).toList().asMap().entries.map((
            entry,
          ) {
            final f = entry.value;
            final loc = '${f.path}${f.line == null ? '' : ':${f.line}'}';
            return pw.TableRow(
              decoration: pw.BoxDecoration(
                color: entry.key.isEven ? PdfColors.white : _surface,
              ),
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    ascii(f.rule),
                    style: pw.TextStyle(
                      fontSize: 6.8,
                      fontWeight: pw.FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: _pill(f.severity, _sevColor(f.severity)),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    _clip(loc, 44),
                    style: pw.TextStyle(fontSize: 6.6, color: _slate),
                  ),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.all(4),
                  child: pw.Text(
                    _clip(
                      '${byId[f.rule]?['title'] ?? ''}: ${f.evidence}',
                      120,
                    ),
                    style: pw.TextStyle(fontSize: 6.6, color: _navy),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
      if (r.findings.length > _maxPdfFindings)
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 5),
          child: pw.Text(
            'PDF compact cap: showing first $_maxPdfFindings of ${r.findings.length} findings. Open index.html or findings.json for all findings.',
            style: pw.TextStyle(
              fontSize: 7.2,
              fontStyle: pw.FontStyle.italic,
              color: _muted,
            ),
          ),
        ),
    ],

    // Suppressed Findings (only if present)
    if (r.suppressedFindings.isNotEmpty) ...[
      _sectionTitle(
        '04 / Suppressions',
        'Suppressed Findings (${r.suppressedFindings.length})',
      ),
      for (final sf in r.suppressedFindings.take(40))
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.Text(
            '- ${ascii(sf.finding.rule)} (${_clip(sf.finding.path, 40)}) | owner: ${ascii(sf.owner)} | ${_clip(sf.reason, 90)}${sf.expiresUtc == null ? '' : ' | exp: ${ascii(sf.expiresUtc!)}'}',
            style: pw.TextStyle(fontSize: 7.2, color: _slate),
          ),
        ),
    ],

    // Project, Comparison & Limitations Summary
    _sectionTitle('Summary', 'Project Profile, Comparison & Key Limitations'),
    pw.Container(
      padding: const pw.EdgeInsets.all(9),
      decoration: pw.BoxDecoration(
        color: _surface,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: _border, width: 0.5),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Project type: ${ascii(r.inventory['projectType']?.toString() ?? 'Dart')}  |  Source files: ${r.sourceCount}  |  Modules: ${listOf(r.reportFacts['modules']).length}  |  Module edges: ${listOf(r.reportFacts['moduleEdges']).length}',
            style: pw.TextStyle(
              fontSize: 7.5,
              fontWeight: pw.FontWeight.bold,
              color: _navy,
            ),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            'Baseline comparison: ${ascii(v.comparison['status'].toString())} - ${_clip(v.comparison['reason'].toString(), 140)}',
            style: pw.TextStyle(fontSize: 7.2, color: _slate),
          ),
          if (v.comparison['status'] == 'comparable_subset')
            pw.Text(
              'Delta -> New: ${v.comparison['new']}  |  No longer observed: ${v.comparison['noLongerObserved']}  |  Unchanged: ${v.comparison['unchanged']}',
              style: pw.TextStyle(
                fontSize: 7.2,
                fontWeight: pw.FontWeight.bold,
                color: _teal,
              ),
            ),
          pw.SizedBox(height: 5),
          for (final l in r.limitations.take(6))
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 2),
              child: pw.Text(
                '- ${_clip(l, 150)}',
                style: pw.TextStyle(fontSize: 6.9, color: _muted),
              ),
            ),
        ],
      ),
    ),

    // Quick CLI Reference
    _sectionTitle('CLI Reference', 'Essential Refino Commands'),
    pw.Table(
      border: pw.TableBorder.all(color: _border, width: 0.4),
      columnWidths: const {
        0: pw.FlexColumnWidth(2.4),
        1: pw.FlexColumnWidth(3.2),
      },
      children: [
        for (final row in const [
          [
            'dart run refino',
            'Full 124-rule audit + HTML, PDF, JSON & Markdown',
          ],
          ['dart run refino --quick', 'Fast P0 source & config scan'],
          [
            'dart run refino --architecture --naming',
            'Focused combined domain assessment',
          ],
          [
            'dart run refino --changed',
            'Audit Git-changed files & reverse importers',
          ],
          [
            'dart run refino --packages --security --allow-network',
            'Opt-in live pub.dev + OSV advisory check',
          ],
          [
            'dart run refino --compare / --validate',
            'Diff against history or verify SHA-256 evidence',
          ],
        ])
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 3.5,
                ),
                child: pw.Text(
                  row[0],
                  style: pw.TextStyle(
                    fontSize: 6.9,
                    fontWeight: pw.FontWeight.bold,
                    color: _navy,
                  ),
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 3.5,
                ),
                child: pw.Text(
                  row[1],
                  style: pw.TextStyle(fontSize: 6.9, color: _slate),
                ),
              ),
            ],
          ),
      ],
    ),
  ];

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(30, 32, 30, 32),
      maxPages: 250,
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox.shrink()
          : pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 8),
              padding: const pw.EdgeInsets.only(bottom: 4),
              decoration: pw.BoxDecoration(
                border: pw.Border(
                  bottom: pw.BorderSide(color: _border, width: 0.5),
                ),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'refino.  |  ${_clip(r.project, 36)}',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontWeight: pw.FontWeight.bold,
                      color: _navy,
                    ),
                  ),
                  pw.Text(
                    '${ascii(r.scope).toUpperCase()}  |  $version',
                    style: pw.TextStyle(fontSize: 7, color: _muted),
                  ),
                ],
              ),
            ),
      footer: (ctx) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 8),
        padding: const pw.EdgeInsets.only(top: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _border, width: 0.5)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Refino - Engineer Better. (Offline Deterministic Phase 1 Audit)',
              style: pw.TextStyle(fontSize: 6.8, color: _muted),
            ),
            pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: pw.TextStyle(
                fontSize: 7,
                fontWeight: pw.FontWeight.bold,
                color: _slate,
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
