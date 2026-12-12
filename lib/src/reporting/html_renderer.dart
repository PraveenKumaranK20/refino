/// Refino Beta 2 interactive HTML renderer.
///
/// Renders the frozen Refino v2.5 Master Engineering Review workspace
/// dynamically from any Dart or Flutter [AuditReport] and [ReportView] using
/// safe script-tag JSON embedding (`safeEmbedJson`) and strict offline CSP.
library;

import 'dart:math' as math;

import '../intelligence/intelligence_models.dart';
import '../model.dart';
import 'report_view.dart';
import 'v25_adapter.dart';
import 'v25_template.dart';
import 'workspace_consolidation.dart';

String h(Object? value) => workspaceEscape(value?.toString() ?? 'Not assessed');

/// Draw a compact, static, XSS-escaped SVG diagram of literal module relationships.
String moduleDiagram(List<dynamic> rawNodes, List<dynamic> rawEdges) {
  final edges = rawEdges.map(objectOf).toList(),
      nodes = rawNodes.map(objectOf).where((x) => x['name'] is String).toList();
  if (nodes.isEmpty) {
    return '<p class="muted">No module inventory available.</p>';
  }
  final degree = <String, int>{};
  for (final e in edges) {
    for (final k in ['from', 'to']) {
      final n = e[k];
      if (n is String) degree.update(n, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  nodes.sort((a, b) {
    final c = (degree[b['name']] ?? 0).compareTo(degree[a['name']] ?? 0);
    return c != 0 ? c : a['name'].toString().compareTo(b['name'].toString());
  });
  final shown = nodes.take(12).toList(), pos = <String, List<double>>{};
  for (var i = 0; i < shown.length; i++) {
    final angle = -math.pi / 2 + 2 * math.pi * i / shown.length;
    pos[shown[i]['name'] as String] = [
      430 + 260 * math.cos(angle),
      235 + 172 * math.sin(angle),
    ];
  }
  final b = StringBuffer(
    '<div class="tablewrap"><svg viewBox="0 0 860 470" style="width:100%;height:auto;display:block" role="img" aria-label="Literal directed module relationships">'
    '<defs><marker id="arrow" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0 0L7 3.5L0 7Z" fill="#02569b"/></marker></defs>',
  );
  for (final e in edges) {
    final a = pos[e['from']], z = pos[e['to']];
    if (a == null || z == null || e['from'] == e['to']) continue;
    final dx = z[0] - a[0],
        dy = z[1] - a[1],
        len = math.sqrt(dx * dx + dy * dy);
    if (len == 0) continue;
    final t = math.min(
      1.0,
      math.min(72 / (dx.abs() + 0.001), 21 / (dy.abs() + 0.001)),
    );
    b.write(
      '<line x1="${(a[0] + dx * t).toStringAsFixed(1)}" y1="${(a[1] + dy * t).toStringAsFixed(1)}" '
      'x2="${(z[0] - dx * t).toStringAsFixed(1)}" y2="${(z[1] - dy * t).toStringAsFixed(1)}" '
      'marker-end="url(#arrow)" stroke="#6c92b4" stroke-width="1.4">'
      '<title>${h(e['from'])} to ${h(e['to'])}: ${h(e['filePairs'])} pairs</title></line>',
    );
  }
  for (final n in shown) {
    final name = n['name'] as String,
        a = pos[name]!,
        label = name.length > 22 ? '${name.substring(0, 19)}...' : name;
    b.write(
      '<g><title>${h(name)}</title>'
      '<rect x="${(a[0] - 72).toStringAsFixed(1)}" y="${(a[1] - 21).toStringAsFixed(1)}" width="144" height="42" rx="8" fill="#edf6ff" stroke="#027dfd"/>'
      '<text x="${a[0].toStringAsFixed(1)}" y="${(a[1] - 2).toStringAsFixed(1)}" text-anchor="middle" font-size="10" font-weight="600" fill="#02569b">${h(label)}</text>'
      '<text x="${a[0].toStringAsFixed(1)}" y="${(a[1] + 12).toStringAsFixed(1)}" text-anchor="middle" font-size="9" fill="#52687e">${h(n['dartFiles'])} Dart files</text></g>',
    );
  }
  b.write('</svg></div>');
  return b.toString();
}

/// Render the dynamic, offline-first Refino v2.5 Master Engineering Review HTML.
String renderInteractiveHtml(AuditReport r, ReportView view) {
  final auditPayload = buildV25AuditPayload(r, view);
  final resolutionPayload = buildV25ResolutionPayload(r, view, auditPayload);
  final auditJson = safeEmbedJson(auditPayload);
  final resolutionJson = safeEmbedJson(resolutionPayload);
  return '$v25TemplatePrefix$auditJson$v25TemplateMiddle$resolutionJson$v25TemplateSuffix';
}
