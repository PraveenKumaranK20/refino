import 'dart:convert';
import 'dart:math' as math;

import '../catalog.dart';
import '../commands.dart';
import '../model.dart';
import 'report_view.dart';

part 'html_assets.dart';

const _sectionTab = <String, String>{
  'overview': 'overview',
  'health': 'overview',
  'project': 'overview',
  'inventory': 'overview',
  'findings': 'findings',
  'recommendations': 'findings',
  'roadmap': 'findings',
  'history': 'findings',
  'architecture': 'code',
  'structure': 'code',
  'naming': 'code',
  'dart': 'code',
  'flutter': 'code',
  'code': 'code',
  'state': 'code',
  'unused': 'code',
  'design': 'code',
  'packages': 'platform',
  'plugins': 'platform',
  'android': 'platform',
  'ios': 'platform',
  'network': 'platform',
  'storage': 'platform',
  'security': 'platform',
  'performance': 'platform',
  'memory': 'platform',
  'assets': 'platform',
  'testing': 'platform',
  'release': 'platform',
  'coverage': 'docs',
  'commands': 'docs',
  'references': 'docs',
};

String h(Object? value) => (value?.toString() ?? 'Not assessed')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');

String _table(
  List<String> headers,
  Iterable<List<Object?>> rows, {
  List<String>? rowStatuses,
}) {
  final b = StringBuffer('<div class="table-wrap"><table><thead><tr>');
  for (final x in headers) b.write('<th scope="col">${h(x)}</th>');
  b.write('</tr></thead><tbody>');
  var idx = 0;
  for (final row in rows) {
    final st = rowStatuses != null && idx < rowStatuses.length
        ? ' data-status="${h(rowStatuses[idx])}"'
        : '';
    idx++;
    b.write('<tr$st>');
    for (final x in row) b.write('<td>${h(x)}</td>');
    b.write('</tr>');
  }
  b.write('</tbody></table></div>');
  return b.toString();
}

String _kv(Map<String, dynamic> values) => _table(
  ['Property', 'Observed value'],
  values.entries.map(
    (e) => [
      e.key,
      e.value is Map || e.value is List ? jsonEncode(e.value) : e.value,
    ],
  ),
);

String _metric(String name, Object? value, [String note = '']) {
  final numAttr = value is int ? ' data-count="$value"' : '';
  return '<div class="metric"><span>${h(name)}</span><strong$numAttr>${h(value)}</strong><small>${h(note)}</small></div>';
}

String _radialGauge(
  String title,
  double? pct,
  String displayText,
  String subtitle,
  String gradId,
  String c1,
  String c2,
) {
  final safePct = pct == null ? 0.0 : pct.clamp(0.0, 100.0);
  return '<div class="gauge-card">'
      '<div class="ring-wrap">'
      '<svg viewBox="0 0 64 64" role="img" aria-label="${h(title)}: ${h(displayText)}">'
      '<defs><linearGradient id="$gradId" x1="0%" y1="0%" x2="100%" y2="100%">'
      '<stop offset="0%" stop-color="$c1"/><stop offset="100%" stop-color="$c2"/>'
      '</linearGradient></defs>'
      '<circle class="ring-bg" cx="32" cy="32" r="26"/>'
      '<circle class="ring-fg" cx="32" cy="32" r="26" stroke="url(#$gradId)" data-pct="${safePct.toStringAsFixed(1)}"/>'
      '</svg>'
      '<div class="ring-val">${h(displayText)}</div>'
      '</div>'
      '<div class="gauge-info"><span>${h(title)}</span><small>${h(subtitle)}</small></div>'
      '</div>';
}

String _severityDonut(Map<String, dynamic> counts, int total) {
  const palette = <String, String>{
    'critical': '#f43f5e',
    'high': '#fb923c',
    'medium': '#facc15',
    'low': '#38bdf8',
    'info': '#2dd4bf',
  };
  final radius = 50.0;
  final circumference = 2 * math.pi * radius;
  final b = StringBuffer('<div class="donut-layout"><div class="donut-box">');
  b.write(
    '<svg viewBox="0 0 138 138" role="img" aria-label="Findings by severity">'
    '<circle cx="69" cy="69" r="$radius" fill="none" stroke="rgba(148,163,184,0.16)" stroke-width="17"/>',
  );
  var offset = 0.0;
  final denom = total > 0 ? total : 1;
  for (final key in palette.keys) {
    final v = (counts[key] is num) ? (counts[key] as num).toDouble() : 0.0;
    if (v <= 0) continue;
    final len = circumference * (v / denom);
    b.write(
      '<circle class="donut-seg" cx="69" cy="69" r="$radius" fill="none" '
      'stroke="${palette[key]}" stroke-width="17" '
      'stroke-dasharray="${len.toStringAsFixed(2)} ${(circumference - len).toStringAsFixed(2)}" '
      'stroke-dashoffset="${(-offset).toStringAsFixed(2)}" '
      'data-sev="${h(key)}" data-label="${h(key)}" data-val="${v.round()}"/>',
    );
    offset += len;
  }
  b.write(
    '</svg><div class="donut-center"><b id="donut-val">$total</b><small id="donut-lbl">findings</small></div></div>'
    '<div class="donut-legend">',
  );
  for (final key in palette.keys) {
    final v = (counts[key] is num) ? (counts[key] as num).round() : 0;
    b.write(
      '<div class="legend-row" data-sev="${h(key)}" data-val="$v" title="Click to filter ${h(key)} findings">'
      '<span class="legend-left"><span class="legend-dot" style="background:${palette[key]}"></span>${h(key)}</span>'
      '<b>$v</b></div>',
    );
  }
  b.write('</div></div>');
  return b.toString();
}

/// Animated 6-division hexagonal SVG radar chart showing assessed signal across divisions.
String _divisionRadar(Map<String, dynamic> divisionMetrics) {
  const shortLabels = <String, String>{
    'D': 'Dart',
    'F': 'Flutter',
    'A': 'Arch',
    'E': 'Packages',
    'Q': 'Quality',
    'P': 'Perf/Prod',
  };
  final keys = ['D', 'F', 'A', 'E', 'Q', 'P'];
  const cx = 135.0, cy = 125.0, maxR = 84.0;
  final b = StringBuffer(
    '<div class="radar-wrap">'
    '<svg viewBox="0 0 270 250" role="img" aria-label="6-Division engineering coverage radar">'
    '<defs><linearGradient id="radarFill" x1="0%" y1="0%" x2="100%" y2="100%">'
    '<stop offset="0%" stop-color="rgba(45,212,191,0.42)"/>'
    '<stop offset="100%" stop-color="rgba(129,140,248,0.34)"/>'
    '</linearGradient></defs>',
  );
  // Concentric guide webs
  for (final ring in [0.33, 0.66, 1.0]) {
    final pts = <String>[];
    for (var i = 0; i < 6; i++) {
      final a = -math.pi / 2 + i * math.pi / 3;
      pts.add(
        '${(cx + maxR * ring * math.cos(a)).toStringAsFixed(1)},${(cy + maxR * ring * math.sin(a)).toStringAsFixed(1)}',
      );
    }
    b.write(
      '<polygon points="${pts.join(' ')}" fill="none" stroke="rgba(148,163,184,0.22)" stroke-width="1"/>',
    );
  }
  final polyPts = <String>[];
  final dots = StringBuffer();
  final labels = StringBuffer();
  for (var i = 0; i < 6; i++) {
    final k = keys[i];
    final a = -math.pi / 2 + i * math.pi / 3;
    final ax = cx + maxR * math.cos(a), ay = cy + maxR * math.sin(a);
    b.write(
      '<line x1="$cx" y1="$cy" x2="${ax.toStringAsFixed(1)}" y2="${ay.toStringAsFixed(1)}" stroke="rgba(148,163,184,0.2)" stroke-width="1"/>',
    );
    final m = objectOf(divisionMetrics[k]);
    final c = objectOf(m['statusCounts']);
    final sel = (m['selected'] is int && (m['selected'] as int) > 0)
        ? m['selected'] as int
        : 1;
    final assessed =
        (c['evaluated'] as int? ?? 0) + (c['partial'] as int? ?? 0);
    final ratio = (assessed / sel).clamp(0.12, 1.0);
    final px = cx + maxR * ratio * math.cos(a),
        py = cy + maxR * ratio * math.sin(a);
    polyPts.add('${px.toStringAsFixed(1)},${py.toStringAsFixed(1)}');
    final info =
        '${m['title'] ?? shortLabels[k]}: $assessed/$sel assessed · ${m['findingCount'] ?? 0} findings';
    dots.write(
      '<circle class="radar-dot" cx="${px.toStringAsFixed(1)}" cy="${py.toStringAsFixed(1)}" r="4.5" '
      'fill="#2dd4bf" stroke="#060a14" stroke-width="1.5" data-info="${h(info)}"><title>${h(info)}</title></circle>',
    );
    final lx = cx + (maxR + 22) * math.cos(a),
        ly = cy + (maxR + 18) * math.sin(a) + 3;
    labels.write(
      '<text x="${lx.toStringAsFixed(1)}" y="${ly.toStringAsFixed(1)}" text-anchor="middle" '
      'font-size="10.5" font-weight="700" fill="currentColor">${h(shortLabels[k])}</text>',
    );
  }
  b.write(
    '<polygon class="radar-poly" points="${polyPts.join(' ')}" fill="url(#radarFill)" stroke="#2dd4bf" stroke-width="2"/>',
  );
  b.write(dots.toString());
  b.write(labels.toString());
  b.write(
    '</svg><div id="radar-readout" class="radar-readout">Hover any division vertex for assessed coverage &amp; findings.</div></div>',
  );
  return b.toString();
}

String _bars(Map<String, dynamic> values, {String barClass = ''}) {
  final nums = values.values.whereType<num>();
  final max = nums.fold<num>(1, (a, b) => a > b ? a : b);
  final cls = barClass.isEmpty ? '' : ' class="$barClass"';
  return '<div class="bars">${values.entries.map((e) {
    final v = e.value is num ? e.value as num : 0;
    final pct = (100 * v / max).clamp(0, 100);
    return '<div class="bar-row"><span title="${h(e.key)}">${h(e.key)}</span><div class="track"><div$cls style="width:${pct.toStringAsFixed(1)}%"></div></div><b>${h(e.value)}</b></div>';
  }).join()}</div>';
}

String _hotspotBars(
  List<MapEntry<String, int>> entries, {
  required String barClass,
  required String emptyMessage,
}) {
  if (entries.isEmpty) return '<p class="muted">${h(emptyMessage)}</p>';
  final max = entries.first.value > 0 ? entries.first.value : 1;
  final b = StringBuffer('<div class="bars">');
  for (final e in entries) {
    final pct = (100 * e.value / max).clamp(6, 100);
    final label = e.key.length > 26
        ? '...${e.key.substring(e.key.length - 23)}'
        : e.key;
    b.write(
      '<div class="bar-row clickable" data-jump-query="${h(e.key)}" data-jump-section="findings" title="Click to filter findings for ${h(e.key)}">'
      '<span>${h(label)}</span>'
      '<div class="track"><div class="$barClass" style="width:${pct.toStringAsFixed(1)}%"></div></div>'
      '<b>${e.value}</b></div>',
    );
  }
  b.write('</div>');
  return b.toString();
}

String _details(String title, String content, {bool open = false}) =>
    '<details${open ? ' open' : ''}><summary>${h(title)}</summary>$content</details>';

String _list(Iterable<String> items) =>
    '<ul>${items.map((x) => '<li>${h(x)}</li>').join()}</ul>';

String _copy(String label, String text) =>
    '<div class="copy-block"><pre>${h(text)}</pre><button type="button" class="copy" aria-label="${h(label)}">Copy</button></div>';

/// Draw an interactive glowing radial module relationship graph.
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
  final shown = nodes.take(14).toList(), pos = <String, List<double>>{};
  for (var i = 0; i < shown.length; i++) {
    final angle = -math.pi / 2 + 2 * math.pi * i / shown.length;
    pos[shown[i]['name'] as String] = [
      460 + 300 * math.cos(angle),
      235 + 170 * math.sin(angle),
    ];
  }
  final b = StringBuffer(
    '<div class="graph">'
    '<svg viewBox="0 0 920 470" role="img" aria-label="Literal directed module relationships">'
    '<defs>'
    '<linearGradient id="nodeGrad" x1="0%" y1="0%" x2="100%" y2="100%">'
    '<stop offset="0%" stop-color="rgba(45,212,191,0.22)"/>'
    '<stop offset="100%" stop-color="rgba(56,189,248,0.16)"/>'
    '</linearGradient>'
    '<marker id="arrow" markerWidth="8" markerHeight="8" refX="7" refY="4" orient="auto">'
    '<path d="M0 1L7 4L0 7Z" fill="#38bdf8"/></marker>'
    '</defs>',
  );
  var drawn = 0;
  for (final e in edges) {
    final a = pos[e['from']], z = pos[e['to']];
    if (a == null || z == null || e['from'] == e['to']) continue;
    final dx = z[0] - a[0],
        dy = z[1] - a[1],
        len = math.sqrt(dx * dx + dy * dy);
    if (len == 0) continue;
    final t = math.min(
      1.0,
      math.min(76 / (dx.abs() + 0.001), 22 / (dy.abs() + 0.001)),
    );
    final sx = a[0] + dx * t,
        sy = a[1] + dy * t,
        ex = z[0] - dx * t,
        ey = z[1] - dy * t;
    b.write(
      '<line class="edge-line" data-from="${h(e['from'])}" data-to="${h(e['to'])}" '
      'x1="${sx.toStringAsFixed(1)}" y1="${sy.toStringAsFixed(1)}" '
      'x2="${ex.toStringAsFixed(1)}" y2="${ey.toStringAsFixed(1)}" '
      'marker-end="url(#arrow)" stroke="rgba(56,189,248,0.52)" stroke-width="1.5">'
      '<title>${h(e['from'])} to ${h(e['to'])}: ${h(e['filePairs'])} pairs</title></line>',
    );
    drawn++;
  }
  for (final n in shown) {
    final name = n['name'] as String,
        a = pos[name]!,
        label = name.length > 22 ? '${name.substring(0, 19)}...' : name;
    b.write(
      '<g class="mod-node" data-mod="${h(name)}"><title>${h(name)}</title>'
      '<rect x="${(a[0] - 76).toStringAsFixed(1)}" y="${(a[1] - 21).toStringAsFixed(1)}" '
      'width="152" height="42" rx="10" fill="url(#nodeGrad)" stroke="#2dd4bf" stroke-width="1.3"/>'
      '<text x="${a[0].toStringAsFixed(1)}" y="${(a[1] - 2).toStringAsFixed(1)}" '
      'text-anchor="middle" font-size="10.5" font-weight="700" fill="currentColor">${h(label)}</text>'
      '<text x="${a[0].toStringAsFixed(1)}" y="${(a[1] + 12).toStringAsFixed(1)}" '
      'text-anchor="middle" font-size="9.5" fill="#94a3b8">${h(n['dartFiles'])} Dart files</text>'
      '</g>',
    );
  }
  b.write(
    '</svg>'
    '<div class="graph-inspector">Hover or click any module node to trace incoming and outgoing dependencies.</div>'
    '<p class="muted">Showing ${shown.length}/${nodes.length} modules and $drawn/${edges.length} directed module edges.</p>'
    '</div>',
  );
  return b.toString();
}

String renderInteractiveHtml(AuditReport r, ReportView view) {
  final facts = r.reportFacts,
      metrics = view.metrics,
      score = objectOf(metrics['boundedConformance']),
      status = objectOf(metrics['statusCounts']),
      sevCounts = objectOf(metrics['severityCounts']),
      semFact = objectOf(facts['semanticAnalysis']),
      plan = r.recommendations;

  final resolvedCount = (semFact['resolvedUnits'] is int)
      ? semFact['resolvedUnits'] as int
      : (semFact['resolvedPaths'] is List
            ? (semFact['resolvedPaths'] as List).length
            : 0);
  final semPct = r.sourceCount > 0
      ? (100.0 * resolvedCount / r.sourceCount).clamp(0.0, 100.0)
      : null;

  // Compute Top 6 Hotspot Files and Top 6 Triggered Rules for visual charts.
  final byFile = <String, int>{};
  final byRule = <String, int>{};
  for (final f in r.findings) {
    byFile.update(f.path, (v) => v + 1, ifAbsent: () => 1);
    byRule.update(f.rule, (v) => v + 1, ifAbsent: () => 1);
  }
  final topFiles =
      (byFile.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(6)
          .toList();
  final topRules =
      (byRule.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .take(6)
          .toList();

  final b = StringBuffer(
    '''<!doctype html><html lang="en" data-theme="dark"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; connect-src 'none'; object-src 'none'"><title>Refino Engineering Report — ${h(r.project)}</title><style>$reportCss</style></head><body><div id="scroll-progress"></div><a class="skip" href="#overview">Skip to report</a><header class="topbar"><div class="topbar-row"><div class="brand"><span class="brand-logo">refino.</span><span class="brand-pill"><span class="pulse-dot"></span>Offline Intelligence</span></div><div class="topbar-right"><div class="header-meta">${h(r.project)}<small>${h(version)} · ${h(r.scope)} · Dart ${h(r.sdk)}</small></div><button id="theme-toggle" type="button" class="btn-ghost" aria-label="Toggle color theme">Light Mode</button></div></div><div class="tabbar-wrap"><nav class="tabbar" aria-label="Workspace views"><button type="button" class="tab-btn active" data-tab="overview">Overview &amp; Charts</button><button type="button" class="tab-btn" data-tab="findings">Findings &amp; Fixes <span class="tab-count">${r.findings.length}</span></button><button type="button" class="tab-btn" data-tab="code">Architecture &amp; Code</button><button type="button" class="tab-btn" data-tab="platform">Packages &amp; Security</button><button type="button" class="tab-btn" data-tab="docs">Coverage &amp; CLI <span class="tab-count">${r.outcomes.length}</span></button><button type="button" class="tab-btn" data-tab="all">All Sections</button></nav></div></header><div class="layout"><aside class="sidebar"><div class="nav-label">SECTIONS</div><input id="nav-search" type="search" placeholder="Jump to section..." aria-label="Filter sections"><nav aria-label="Report sections">''',
  );
  for (final s in view.visibleSections) {
    String badge = '';
    if (s.id == 'findings') {
      badge = '<span class="nav-badge">${r.findings.length}</span>';
    } else if (s.id == 'recommendations') {
      badge = '<span class="nav-badge">${plan?.actions.length ?? 0}</span>';
    } else if (s.id == 'coverage') {
      badge = '<span class="nav-badge">${r.outcomes.length}</span>';
    }
    b.write('<a href="#${s.id}"><span>${h(s.title)}</span>$badge</a>');
  }
  b.write(
    '</nav><p class="muted" style="margin:12px 6px 0;font-size:11px">100% local · Zero AI · Read-only</p></aside><main>',
  );

  for (var secIndex = 0; secIndex < view.visibleSections.length; secIndex++) {
    final s = view.visibleSections[secIndex];
    final tabKey = _sectionTab[s.id] ?? 'overview';
    b.write(
      '<section id="${s.id}"><div class="sec-head"><div><div class="eyebrow">${(secIndex + 1).toString().padLeft(2, '0')} / ${tabKey.toUpperCase()}</div><h2>${h(s.title)}</h2></div><span class="muted">${h(s.note)}</span></div>',
    );
    switch (s.id) {
      case 'overview':
        final confVal = score['value'] is num
            ? (score['value'] as num).toDouble()
            : null;
        final covVal = metrics['fullyEvaluatedPercent'] is num
            ? (metrics['fullyEvaluatedPercent'] as num).toDouble()
            : null;
        b.write(
          '<div class="hero-banner">'
          '<div><h1>${h(r.project)}</h1>'
          '<div class="hero-meta-row">'
          '<span class="chip accent">Scope: ${h(r.scope)}</span>'
          '<span class="chip">Dart ${h(r.sdk)}</span>'
          '<span class="chip">Refino ${h(version)}</span>'
          '<span class="chip">${h(r.created.toUtc().toIso8601String().substring(0, 19))}Z</span>'
          '</div>'
          '<p class="muted" style="margin:4px 0 0">Deterministic static &amp; semantic audit. Click any chart slice, bar, or card below to drill directly into findings.</p>'
          '</div>'
          '</div>'
          '<div class="gauge-grid">'
          '${_radialGauge('Bounded Conformance', confVal, confVal == null ? 'N/A' : '${confVal.toStringAsFixed(0)}%', '${score['eligibleRules']} eligible rules', 'gradConf', '#2dd4bf', '#38bdf8')}'
          '${_radialGauge('Evaluated Coverage', covVal, covVal == null ? 'N/A' : '${covVal.toStringAsFixed(0)}%', '${status['evaluated'] ?? 0} evaluated / ${metrics['applicableOrUnknown']} applicable', 'gradCov', '#38bdf8', '#818cf8')}'
          '${_radialGauge('Semantic Resolution', semPct, semPct == null ? 'N/A' : '${semPct.toStringAsFixed(0)}%', '$resolvedCount / ${r.sourceCount} Dart files resolved', 'gradSem', '#34d399', '#2dd4bf')}'
          '</div>'
          '<div class="grid">'
          '${_metric('Findings', r.findings.length, 'Total emitted')}'
          '${_metric('Critical', metrics['confirmedCritical'], 'Confirmed critical')}'
          '${_metric('Action Plan', plan?.actions.length ?? 0, 'Prioritized fixes')}'
          '${_metric('Dart Files', r.sourceCount, 'Analyzed units')}'
          '${_metric('Suppressed', r.suppressedFindings.length, 'Excluded from pass')}'
          '${_metric('Contracts', r.outcomes.length, 'Selected rules')}'
          '</div>'
          '<div class="bento-2">'
          '<div class="panel"><h3>Severity Breakdown (Click to Filter)</h3>${_severityDonut(sevCounts, r.findings.length)}</div>'
          '<div class="panel"><h3>6-Division Engineering Radar</h3>${_divisionRadar(view.divisionMetrics)}</div>'
          '</div>'
          '<div class="bento-3">'
          '<div class="panel"><h3>Top Hotspot Files (Click to Inspect)</h3>${_hotspotBars(topFiles, barClass: 'hot', emptyMessage: 'No file hotspots detected.')}</div>'
          '<div class="panel"><h3>Top Triggered Rules (Click to Inspect)</h3>${_hotspotBars(topRules, barClass: 'purple', emptyMessage: 'No rules triggered.')}</div>'
          '<div class="panel"><h3>Assessment Status Distribution</h3>${_bars(status)}</div>'
          '</div>',
        );
        // "Start Here — Top Priority Fixes" executive spotlight
        final topActions = (plan?.actions ?? const []).take(4).toList();
        if (topActions.isNotEmpty) {
          b.write(
            '<h3>Start Here — Top Priority Fixes</h3><div class="spotlight-grid">',
          );
          for (final a in topActions) {
            final summary = a.guidance.length > 120
                ? '${a.guidance.substring(0, 117)}...'
                : a.guidance;
            b.write(
              '<div class="spot-card sev-${h(a.severity)}">'
              '<div>'
              '<span class="tag ${h(a.severity)}">${h(a.severity)}</span>'
              '<span class="tag">${h(a.rules.join(', '))}</span>'
              '<p class="spot-title">${h(a.title)}</p>'
              '<div class="spot-path">${h(a.path)}</div>'
              '<p class="spot-desc">${h(summary)}</p>'
              '</div>'
              '<button type="button" class="spot-btn" data-jump-query="${h(a.id)}" data-jump-section="recommendations">Inspect Fix &#8594;</button>'
              '</div>',
            );
          }
          b.write('</div>');
        }
        b.write(
          _details(
            'Audit limitations & transparency (${r.limitations.length})',
            _list(r.limitations),
          ),
        );
        break;
      case 'project':
        b.write(
          _details(
            'Environment & snapshot metadata',
            _kv({
              'project': r.project,
              'scope': r.scope,
              'hostDartSdk': r.sdk,
              'snapshot': r.snapshot,
              'createdUtc': r.created.toUtc().toIso8601String(),
              ...objectOf(facts['environment']),
            }),
            open: true,
          ),
        );
        break;
      case 'inventory':
        b.write(
          _details(
            'Project source & dependency inventory',
            _kv(
              objectOf(facts['inventory']).isEmpty
                  ? r.inventory
                  : objectOf(facts['inventory']),
            ),
            open: true,
          ),
        );
        if (semFact.isNotEmpty) {
          b.write(
            _details(
              'Resolved semantic inventory',
              '<h3>Resolved semantic inventory</h3>${_kv({for (final e in semFact.entries)
                if (e.value is! List && e.value is! Map) e.key: e.value})}',
            ),
          );
        }
        break;
      case 'health':
        b.write(
          '<div class="notice">${h(score['note'])}</div><div class="div-grid">',
        );
        for (final v in view.divisionMetrics.values) {
          final m = objectOf(v),
              c = objectOf(m['statusCounts']),
              sc = objectOf(m['boundedConformance']),
              selected = (m['selected'] is int) ? m['selected'] as int : 0,
              assessed =
                  ((c['evaluated'] as int? ?? 0) + (c['partial'] as int? ?? 0));
          final pct = selected > 0
              ? (100.0 * assessed / selected).clamp(0.0, 100.0)
              : 0.0;
          b.write(
            '<div class="div-card"><h4>${h(m['title'])}</h4>'
            '<p class="meta">Evaluated ${c['evaluated']} · Partial ${c['partial']} · Findings ${m['findingCount']} · Index ${sc['value'] ?? 'N/A'}</p>'
            '<div class="track"><div style="width:${pct.toStringAsFixed(1)}%"></div></div>'
            '</div>',
          );
        }
        b.write('</div>');
        b.write(
          _details(
            'Division breakdown table & conformance policy',
            '${_table(['Division', 'Evaluated / selected', 'Partial', 'Findings', 'Index / 100', 'Eligible'], view.divisionMetrics.values.map((v) {
              final m = objectOf(v), c = objectOf(m['statusCounts']), sc = objectOf(m['boundedConformance']);
              return [m['title'], '${c['evaluated']} / ${m['selected']}', c['partial'], m['findingCount'], sc['value'], sc['eligibleRules']];
            }))}${_kv(score)}',
          ),
        );
        break;
      case 'architecture':
        b.write(
          moduleDiagram(listOf(facts['modules']), listOf(facts['moduleEdges'])),
        );
        if (plan != null) {
          b.write(_details('Detected layout candidate', _kv(plan.context)));
        }
        b.write(
          _details(
            'All module edges (${listOf(facts['moduleEdges']).length})',
            _table(
              ['From', 'To', 'Distinct file pairs'],
              listOf(facts['moduleEdges']).map((v) {
                final e = objectOf(v);
                return [e['from'], e['to'], e['filePairs']];
              }),
            ),
          ),
        );
        b.write(
          _details(
            'Module inventory (${listOf(facts['modules']).length})',
            _table(
              ['Module', 'Dart files'],
              listOf(facts['modules']).map((v) {
                final e = objectOf(v);
                return [e['name'], e['dartFiles']];
              }),
            ),
          ),
        );
        if (semFact.isNotEmpty) {
          final symbols = {
            for (final raw in listOf(semFact['symbols']))
              if (raw is Map) raw['id']: raw,
          };
          String symbolLabel(dynamic id) {
            final raw = symbols[id];
            return raw == null
                ? 'Unindexed local target'
                : '${raw['path']}:${raw['name']}';
          }

          b.write(
            _details(
              'Resolved semantic call, inheritance & flow graphs',
              '<p class="muted">${h(semFact['detail'])}</p>'
                  '${_details('Cross-file references (${listOf(semFact['referenceFilePairs']).length})', _table(['From', 'To'], listOf(semFact['referenceFilePairs']).map((v) {
                    final e = objectOf(v);
                    return [e['from'], e['to']];
                  })))}'
                  '${_details('Static call sites (first 250)', _table(['Caller', 'Target', 'Site'], listOf(semFact['localCalls']).take(250).map((v) {
                    final e = objectOf(v);
                    return [symbolLabel(e['from']), symbolLabel(e['to']), '${e['path']} @ ${e['offset']}'];
                  })))}'
                  '${_details('Local inheritance (first 250)', _table(['Subtype', 'Supertype'], listOf(semFact['localInheritance']).take(250).map((v) {
                    final e = objectOf(v);
                    return [symbolLabel(e['subtype']), symbolLabel(e['supertype'])];
                  })))}'
                  '${_details('Framework roles & flow coverage', '${_kv(objectOf(semFact['resolvedFrameworkRoles']))}${_kv(objectOf(semFact['primaryRoleCandidates']))}')}',
            ),
          );
        }
        break;
      case 'structure':
        if (view.relocations.isEmpty) {
          b.write('<p class="muted">No relocation proposals needed.</p>');
        }
        for (final a in view.relocations) {
          b.write(
            '<div class="panel relocation"><div><small class="muted">EXISTING</small><pre>${h(a['from'])}</pre></div><div><small class="muted">PROPOSED · ${h(a['status'])}</small><pre>${h(a['to'])}</pre></div><p class="meta">Action ${h(a['actionId'])} · ${h(listOf(a['affectedFiles']).length)} affected files</p></div>',
          );
        }
        b.write(
          _details(
            'Observed Dart source tree (${listOf(facts['sourcePaths']).length} files)',
            '<pre>${h(listOf(facts['sourcePaths']).join('\n'))}</pre>',
          ),
        );
        break;
      case 'packages':
        b.write(
          '<p class="muted">Lockfile state: ${h(facts['lockfileState'])}.</p>'
          '<label for="package-search">Filter packages</label>'
          '<input id="package-search" type="search" placeholder="Name, version, usage...">'
          '<div id="package-table">${_table(['Package', 'Relationship', 'Locked version', 'Source', 'Import files', 'Usage note'], listOf(facts['packages']).map((v) {
            final e = objectOf(v);
            return [e['name'], e['relationship'], e['lockedVersion'], e['source'], e['literalImportFiles'], e['usageNote']];
          }))}</div>',
        );
        final resolvedPackages = objectOf(
          semFact['resolvedPackageReferenceFiles'],
        );
        if (resolvedPackages.isNotEmpty) {
          b.write(
            _details(
              'Resolved package references (${resolvedPackages.length})',
              _table(
                ['Package', 'Referencing files'],
                resolvedPackages.entries.map(
                  (e) => [e.key, listOf(e.value).length],
                ),
              ),
            ),
          );
        }
        break;
      case 'findings':
        b.write(
          '<div class="quick-chips">'
          '<button type="button" class="sev-chip active" data-sev="">All (${r.findings.length})</button>'
          '${severities.keys.map((k) => '<button type="button" class="sev-chip" data-sev="${h(k)}">${h(k)} (${sevCounts[k] ?? 0})</button>').join()}'
          '</div>'
          '<div class="filters">'
          '<label>Search<input id="q" type="search" placeholder="Rule, path, evidence..."></label>'
          '<label>Severity<select id="severity"><option value="">All</option>${severities.keys.map((x) => '<option>${h(x)}</option>').join()}</select></label>'
          '<label>Type<select id="kind"><option value="">All</option><option>confirmed</option><option>candidate</option><option>observation</option></select></label>'
          '<label>Domain<select id="domain"><option value="">All</option>${(domains.toList()..sort()).map((x) => '<option>${h(x)}</option>').join()}</select></label>'
          '<label>Sort<select id="sort"><option value="severity">Severity</option><option value="path">File path</option><option value="rule">Rule</option></select></label>'
          '<button id="reset" type="button" class="btn-primary">Reset</button>'
          '</div>'
          '<div class="toolbar-row">'
          '<p id="visible" class="chip accent" aria-live="polite"></p>'
          '<button id="toggle-all-findings" type="button" class="btn-ghost">Expand All Details</button>'
          '</div>'
          '<div id="finding-list">',
        );
        var i = 0;
        for (final f in r.findings) {
          final rule = byId[f.rule];
          final loc = '${f.path}${f.line == null ? '' : ':${f.line}'}';
          final locFull =
              '${f.path}${f.line == null ? '' : ':${f.line}:${f.column ?? 1}'}';
          b.write(
            '<article id="finding-${i++}" class="finding" data-severity="${h(f.severity)}" data-kind="${h(f.kind)}" data-domain="${h(tagsFor(f.rule).join(' '))}" data-rule="${h(f.rule)}" data-path="${h(f.path)}">'
            '<div class="finding-head">'
            '<div><h3>${h(rule?['title'] ?? f.rule)}</h3><p class="meta">${h(f.rule)} · ${h(locFull)}</p></div>'
            '<div><span class="tag ${h(f.severity)}">${h(f.severity)}</span><span class="tag">${h(f.kind)}</span></div>'
            '</div>'
            '<div class="evidence-box"><b>Evidence:</b> ${h(f.evidence)}</div>'
            '${_details('How to fix & copy location', '<p>${h(f.recommendation)}</p><p class="meta">Identity: ${h(f.identity)}</p>${_copy('Copy source location', loc)}')}'
            '</article>',
          );
        }
        b.write('</div>');
        if (r.findings.isEmpty) {
          b.write(
            '<p class="muted">No findings emitted by executed checks.</p>',
          );
        }
        if (r.suppressedFindings.isNotEmpty) {
          b.write(
            _details(
              'Suppressed findings (${r.suppressedFindings.length}; excluded from pass credit)',
              _table(
                ['Rule', 'Path', 'Owner', 'Reason', 'Expires UTC'],
                r.suppressedFindings.map(
                  (sf) => [
                    sf.finding.rule,
                    sf.finding.path,
                    sf.owner,
                    sf.reason,
                    sf.expiresUtc ?? 'none',
                  ],
                ),
              ),
            ),
          );
        }
        break;
      case 'recommendations':
        b.write(
          '<p class="muted"><b>Prioritized improvement plan</b> — step-by-step review-only recommendations.</p>'
          '<label for="action-search">Filter recommendations</label>'
          '<input id="action-search" type="search" placeholder="Action ID, rule, file...">'
          '<div id="action-list" class="timeline">',
        );
        for (final a in plan?.actions ?? []) {
          b.write(
            '<div class="timeline-item"><span class="timeline-dot"></span>'
            '<article class="action">'
            '<div class="finding-head">'
            '<div><h3>${h(a.id)} · ${h(a.title)}</h3><p class="meta">${h(a.path)} · ${h(a.rules.join(', '))}</p></div>'
            '<div><span class="tag ${h(a.severity)}">${h(a.severity)}</span><span class="tag">${h(a.status)}</span></div>'
            '</div>'
            '<p style="margin:6px 0">${h(a.guidance)}</p>'
            '<div class="hero-meta-row">'
            '<span class="chip">Confidence: ${h(a.confidence)}</span>'
            '<span class="chip">Risk: ${h(a.risk)}</span>'
            '<span class="chip">Effort: ${h(a.effort)}</span>'
            '</div>',
          );
          final extra = StringBuffer(
            '<div class="evidence-box"><b>Root cause:</b> ${h(a.rootCause)}</div>',
          );
          for (final entry in <String, List<String>>{
            'Evidence': a.evidence,
            'Affected files': a.affectedFiles,
            'Prerequisites': a.prerequisites,
            'Alternatives': a.alternatives,
            'Validation': a.validation,
            'Limitations': a.limitations,
            'References': a.references,
            'Dependencies': a.dependsOn,
          }.entries) {
            if (entry.value.isNotEmpty) {
              extra.write('<p><b>${h(entry.key)}</b></p>${_list(entry.value)}');
            }
          }
          if (a.proposal.isNotEmpty) {
            extra.write(
              _copy(
                'Copy structured preview',
                const JsonEncoder.withIndent('  ').convert(a.proposal),
              ),
            );
          }
          b.write(
            _details('Full root cause, validation & preview', extra.toString()),
          );
          b.write('</article></div>');
        }
        b.write('</div>');
        if (plan == null || plan.actions.isEmpty) {
          b.write(
            '<p class="muted">No structured recommendations attached.</p>',
          );
        }
        break;
      case 'roadmap':
        b.write(
          _table(
            ['Order', 'Action', 'Severity', 'Status', 'Prerequisites'],
            (plan?.actions ?? []).asMap().entries.map(
              (x) => [
                x.key + 1,
                '${x.value.id}: ${x.value.title}',
                x.value.severity,
                x.value.status,
                x.value.dependsOn.join(', '),
              ],
            ),
          ),
        );
        b.write(
          _details(
            'Evidence & coverage tasks (${plan?.evidenceTasks.length ?? 0})',
            _table(
              ['Rule', 'Title', 'Status', 'Required facts'],
              (plan?.evidenceTasks ?? []).map(
                (t) => [t.ruleId, t.title, t.status, t.requiredFacts],
              ),
            ),
          ),
        );
        break;
      case 'history':
        final c = view.comparison;
        if (c['status'] == 'comparable_subset') {
          b.write(
            '<div class="grid">${_metric('New', c['new'])}${_metric('No longer observed', c['noLongerObserved'], 'Not proof of a fix')}${_metric('Unchanged', c['unchanged'])}</div>'
            '${_details('Finding identity comparison', _table(['Rule', 'Path', 'New', 'No longer observed', 'Unchanged'], listOf(c['changes']).map((x) {
              final v = objectOf(x);
              return [v['ruleId'], v['path'], v['new'], v['noLongerObserved'], v['unchanged']];
            })))}',
          );
        }
        b.write(
          _details(
            'Comparison status: ${c['status']}',
            _kv({
              for (final e in c.entries)
                if (e.key != 'changes') e.key: e.value,
            }),
          ),
        );
        break;
      case 'coverage':
        final collection = objectOf(facts['evidenceCollection']);
        if (collection.isNotEmpty) {
          b.write(
            _details(
              'Evidence collection ledger (${listOf(collection['events']).length} events)',
              '<p class="muted">${h(collection['note'])}</p>'
                  '${_kv({'networkEnabled': collection['networkEnabled'], 'recordCounts': collection['recordCounts'], 'hasErrors': collection['hasErrors']})}'
                  '${_table(['Collector', 'Status', 'Package', 'Rules', 'Detail'], listOf(collection['events']).map((raw) {
                    final e = objectOf(raw);
                    return [e['collector'], e['status'], e['package'], listOf(e['rules']).join(', '), e['detail']];
                  }))}',
            ),
          );
        }
        b.write(
          '<div class="quick-chips">'
          '<button type="button" class="sev-chip active" data-cov="">All (${r.outcomes.length})</button>'
          '${['evaluated', 'partial', 'not_assessed', 'not_applicable', 'error'].map((st) => '<button type="button" class="sev-chip" data-cov="$st">${h(st)} (${status[st] ?? 0})</button>').join()}'
          '</div>'
          '<label for="coverage-search">Search 124 rules</label>'
          '<input id="coverage-search" type="search" placeholder="Rule ID, title, status...">'
          '<div id="coverage-table">${_table(['Rule', 'Title', 'Status', 'Scope / limitation', 'Findings'], r.outcomes.map((o) => [o.id, byId[o.id]?['title'], o.status, o.detail, o.findings.length]), rowStatuses: r.outcomes.map((o) => o.status).toList())}</div>',
        );
        break;
      case 'commands':
        final ref = commandReference(),
            commands = RegExp(r'`(dart run refino[^`\n]*)`')
                .allMatches(ref)
                .map((m) => m[1]!)
                .toSet()
                .toList();
        b.write(
          '<label for="command-search">Search commands</label>'
          '<input id="command-search" type="search" placeholder="architecture, packages, capture...">'
          '<div id="command-list" class="command-grid">',
        );
        for (final c in commands) {
          b.write('<div class="command">${_copy('Copy command', c)}</div>');
        }
        b.write(
          '</div>${_details('Full command reference', '<pre>${h(ref)}</pre>')}',
        );
        break;
      case 'references':
        b.write(
          view.references.isEmpty
              ? '<p class="muted">No references attached.</p>'
              : _details(
                  'Technical references (${view.references.length})',
                  _list(view.references),
                  open: true,
                ),
        );
        break;
    }
    if (s.tags.isNotEmpty) {
      final m = view.sectionSummaries.firstWhere((x) => x['id'] == s.id),
          stats = objectOf(m['metrics']),
          ids = listOf(m['ruleIds']).toSet();
      if (ids.isNotEmpty) {
        b.write(
          '<div class="grid">${_metric('Selected rules', stats['selected'])}${_metric('Findings', stats['findingCount'])}${_metric('Evaluated', objectOf(stats['statusCounts'])['evaluated'])}</div>'
          '${_details('Rule outcomes (${ids.length})', _table(['Rule', 'Status', 'Scope / limitation', 'Findings'], r.outcomes.where((o) => ids.contains(o.id)).map((o) => [o.id, o.status, o.detail, o.findings.length])))}',
        );
      }
    }
    b.write('</section>');
  }
  b.write(
    '</main></div>'
    '<div id="toast" role="status" aria-live="polite"></div>'
    '<button id="back-top" type="button" aria-label="Back to top" title="Back to top">&#8593;</button>'
    '<script>$reportJs</script></body></html>',
  );
  return b.toString();
}
