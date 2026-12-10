import 'dart:convert';
import 'dart:math' as math;

import '../catalog.dart';
import '../commands.dart';
import '../model.dart';
import 'report_view.dart';
import 'workspace_consolidation.dart';

part 'html_assets.dart';

String h(Object? value) => workspaceEscape(value?.toString() ?? 'Not assessed');

String _table(
  List<String> headers,
  Iterable<List<Object?>> rows, {
  String tableClass = '',
}) {
  final cls = tableClass.isEmpty ? '' : ' class="${h(tableClass)}"';
  final b = StringBuffer('<div class="tablewrap"><table$cls><thead><tr>');
  for (final x in headers) b.write('<th scope="col">${h(x)}</th>');
  b.write('</tr></thead><tbody>');
  for (final row in rows) {
    b.write('<tr>');
    for (final x in row) b.write('<td>${h(x)}</td>');
    b.write('</tr>');
  }
  b.write('</tbody></table></div>');
  return b.toString();
}

String _kv(Map<String, dynamic> values) => _table(
  ['Property', 'Value'],
  values.entries.map(
    (e) => [
      e.key,
      e.value is Map || e.value is List ? jsonEncode(e.value) : e.value,
    ],
  ),
);

String _details(String title, String content, {bool open = false}) =>
    '<details${open ? ' open' : ''}><summary>${h(title)}</summary><div class="detail">$content</div></details>';

String _list(Iterable<String> items) =>
    '<ul>${items.map((x) => '<li>${h(x)}</li>').join()}</ul>';

String _sevBadge(String severity) =>
    '<span class="sev sev-${h(severity)}">Severity: ${h(severity)}</span>';

String _kindLabel(String kind) {
  switch (kind) {
    case 'confirmed':
    case 'violation':
      return 'Confirmed violation';
    case 'candidate':
      return 'Review candidate';
    default:
      return 'Observation';
  }
}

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

String _renderTaskCard(WorkspaceReviewTask t) {
  final searchTokens = [
    t.id,
    t.title,
    t.path,
    t.rule,
    t.owner ?? '',
    t.group,
    t.severity,
    ...t.occurrences.map((o) => o.location),
  ].join(' ').toLowerCase();
  final b = StringBuffer(
    '<article class="task searchable" data-search="${h(searchTokens)}">'
    '<div class="taskhead">'
    '<div><small>${h(t.id)} / ${h(t.group)}</small><h3>${h(t.title)}</h3></div>'
    '<span class="chip">${t.occurrences.length} ${t.occurrences.length == 1 ? 'location' : 'locations'}</span>'
    '</div>'
    '<p class="path">${h(t.path)}</p>',
  );
  if (t.owner != null) {
    b.write('<p><strong>Owner:</strong> ${h(t.owner)}</p>');
  }
  b.write(
    '<p class="muted">${_sevBadge(t.severity)}${h(_kindLabel(t.kind))} · ${h(t.rule)}</p>'
    '<p>${h(t.advice)}</p>'
    '<h4>Acceptance and validation</h4>'
    '<p>${h(t.validation)}</p>',
  );
  if (t.example != null) {
    b.write(
      '<h4>Conditional pattern / preview (not an applied patch)</h4>'
      '<pre><code>${h(t.example)}</code></pre>',
    );
  }
  b.write(
    _details(
      'Exact evidence and original IDs (${t.occurrences.length})',
      _table(
        ['Source location', 'Evidence', 'Original recommendation'],
        t.occurrences.map(
          (o) => [o.location, o.evidence, o.recommendationId ?? o.id],
        ),
      ),
    ),
  );
  b.write('</article>');
  return b.toString();
}

class _TreeNode {
  final Map<String, _TreeNode> dirs = {};
  final List<String> files = [];
}

String _renderFileTree(
  List<String> sourcePaths,
  Map<String, int> findingsByFile,
  Map<String, dynamic> roles,
  Map<String, dynamic> fileClasses,
) {
  if (sourcePaths.isEmpty) {
    return '<p class="muted">No Dart source files discovered.</p>';
  }
  final root = _TreeNode();
  for (final path in sourcePaths) {
    final parts = path.split('/');
    var cur = root;
    for (var i = 0; i < parts.length - 1; i++) {
      cur = cur.dirs.putIfAbsent(parts[i], _TreeNode.new);
    }
    cur.files.add(path);
  }

  void writeNode(_TreeNode node, StringBuffer out) {
    out.write('<ul class="tree">');
    for (final dirName in (node.dirs.keys.toList()..sort())) {
      out.write('<li><details open><summary>${h(dirName)}/</summary>');
      writeNode(node.dirs[dirName]!, out);
      out.write('</details></li>');
    }
    for (final fullPath in (node.files..sort())) {
      final base = fullPath.split('/').last;
      final count = findingsByFile[fullPath] ?? 0;
      final role = roles[fullPath];
      final clsList = listOf(fileClasses[fullPath]);
      final meta = <String>[
        '$count ${count == 1 ? 'finding' : 'findings'}',
        if (role is String && role.isNotEmpty) role,
        if (clsList.isNotEmpty)
          '${clsList.length} ${clsList.length == 1 ? 'class' : 'classes'}',
      ].join(' · ');
      out.write(
        '<li class="file-node" data-file="${h(fullPath)}">${h(base)} <span class="muted">${h(meta)}</span></li>',
      );
    }
    out.write('</ul>');
  }

  final out = StringBuffer();
  writeNode(root, out);
  return out.toString();
}

String _domainSectionPanel(
  AuditReport r,
  ReportView view,
  String sectionId,
  String heading,
) {
  final visible = view.visibleSections.any((s) => s.id == sectionId);
  if (!visible) return '';
  final m = view.sectionSummaries.firstWhere((x) => x['id'] == sectionId);
  final ids = listOf(m['ruleIds']).toSet();
  final rows = r.outcomes
      .where((o) => ids.contains(o.id))
      .map((o) => [o.id, o.status, o.detail, o.findings.length])
      .toList();
  return '<section id="$sectionId">'
      '${_details('$heading (${rows.length} rules)', _table(['Rule', 'Status', 'Scope / limitation', 'Findings'], rows))}'
      '</section>';
}

String renderInteractiveHtml(AuditReport r, ReportView view) {
  final facts = r.reportFacts,
      metrics = view.metrics,
      score = objectOf(metrics['boundedConformance']),
      status = objectOf(metrics['statusCounts']),
      inv = objectOf(facts['inventory']).isEmpty
          ? r.inventory
          : objectOf(facts['inventory']),
      env = objectOf(facts['environment']),
      sem = objectOf(facts['semanticAnalysis']),
      plan = r.recommendations,
      ws = view.workspace;

  final visibleIds = view.visibleSections.map((s) => s.id).toSet();
  final evaluated = status['evaluated'] as int? ?? 0;
  final partial = status['partial'] as int? ?? 0;
  final notAssessed = status['not_assessed'] as int? ?? 0;
  final notApplicable = status['not_applicable'] as int? ?? 0;
  final errors = status['error'] as int? ?? 0;
  final totalRules = r.outcomes.isEmpty ? 1 : r.outcomes.length;
  final evalPct = (100.0 * evaluated / totalRules);
  final partialPct = (100.0 * partial / totalRules);
  final restPct = (100.0 - evalPct - partialPct).clamp(0.0, 100.0);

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

  final findingsByFile = <String, int>{};
  for (final f in r.findings) {
    findingsByFile.update(f.path, (v) => v + 1, ifAbsent: () => 1);
  }
  final sourcePaths = listOf(facts['sourcePaths'])
      .map((e) => e.toString())
      .toList();
  final roles = objectOf(sem['primaryRoleCandidates']);
  final fileClasses = objectOf(facts['fileClasses']);
  final packages = listOf(facts['packages']).map(objectOf).toList();
  final directPackages = packages
      .where(
        (p) =>
            p['relationship'] == 'direct' || p['relationship'] == 'development',
      )
      .toList();
  final directCount = packages
      .where((p) => p['relationship'] == 'direct')
      .length;
  final devCount = packages
      .where((p) => p['relationship'] == 'development')
      .length;

  final codeTasks = ws.tasks.where((t) => !t.isUiOrPerformance).toList();
  final uiPerfTasks = ws.tasks.where((t) => t.isUiOrPerformance).toList();
  final totalActionable = ws.candidateCount + ws.confirmedCount;

  // Flat 3-polygon Flutter/Dart blue brand mark (no gradients, no animations).
  const brandSvg =
      '<svg class="mark" viewBox="0 0 32 32" aria-hidden="true">'
      '<polygon points="4,16 18,2 28,2 14,16" fill="#13b9fd"/>'
      '<polygon points="14,16 28,2 28,12 19,21" fill="#027dfd"/>'
      '<polygon points="14,16 19,21 28,30 18,30" fill="#02569b"/>'
      '</svg>';

  final b = StringBuffer(
    '''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; connect-src 'none'; object-src 'none'"><title>Refino | ${h(r.project)} Engineering Workspace</title><style>$reportCss</style></head><body><a class="skip" href="#main-content">Skip to workspace</a><header><div class="brand">$brandSvg<b>refino.</b><span class="header-note">Engineering workspace</span></div><span class="header-note">${h(r.project)} · ${h(r.scope)} · ${h(version)}</span></header><div class="layout"><aside><small>ENGINEERING WORKSPACE</small><nav aria-label="Primary"><button type="button" data-go="overview">Overview</button><button type="button" data-go="architecture">Architecture</button><button type="button" data-go="files">Files &amp; Folders</button><button type="button" data-go="code">Code Review <span class="nav-pill">${codeTasks.length}</span></button><button type="button" data-go="packages">Packages</button><button type="button" data-go="native">Native Integration</button><button type="button" data-go="ui">UI &amp; Performance</button><button type="button" data-go="plan">Improvement Plan <span class="nav-pill">${ws.tasks.length}</span></button></nav><small>TECHNICAL DETAILS</small><nav aria-label="Secondary"><button type="button" data-go="coverage">Coverage &amp; Evidence</button><button type="button" data-go="history">Audit History</button><button type="button" data-go="commands">Commands &amp; References</button></nav></aside><main id="main-content">''',
  );

  // =========================================================================
  // 1. OVERVIEW
  // =========================================================================
  b.write('<div class="view" id="view-overview">');
  if (visibleIds.contains('overview')) {
    b.write(
      '<section id="overview">'
      '<div class="hero">'
      '<div class="eyebrow">APPLICATION REVIEW / ${h(r.project.toUpperCase())}</div>'
      '<h1>${h(r.project)} engineering review</h1>'
      '<p>${h(projectType)} · Refino ${h(version)} · Host Dart ${h(r.sdk)} · audit captured ${h(createdDate)}</p>'
      '<p>Assessment scope: $evaluated of ${r.outcomes.length} rules fully evaluated ($partial partial, $notAssessed not assessed${notApplicable > 0 ? ', $notApplicable not applicable' : ''}${errors > 0 ? ', $errors errors' : ''}). Read-only deterministic Phase 1 audit; no AI and no automatic source modifications.</p>'
      '</div>'
      '<div class="metrics">'
      '<div><small>Review candidates &amp; confirmed</small><strong>$totalActionable</strong><span>${ws.distinctIssueTypes} issue ${ws.distinctIssueTypes == 1 ? 'type' : 'types'}${ws.confirmedCount > 0 ? ' (${ws.confirmedCount} confirmed)' : ''}</span></div>'
      '<div><small>Review batches</small><strong>${ws.tasks.length}</strong><span>Grouped by rule, file and known owner</span></div>'
      '<div><small>Observations</small><strong>${ws.observations.length}</strong><span>Separate from defects</span></div>'
      '<div><small>Source files</small><strong>${r.sourceCount}</strong><span>$resolvedUnits resolved units</span></div>'
      '</div>'
      '<div class="panel"><h2>Start here</h2>'
      '<p>Review lifecycle, asynchronous correctness and security before optional optimizations. All suggested changes are conditional, not proven defects.</p>'
      '${ws.reviewAreas.isEmpty ? '<p class="muted">No candidate or confirmed findings emitted in this scope. Review assessment coverage before drawing conclusions.</p>' : _table(['Review area', 'Locations', 'Batches', 'Suggested order'], ws.reviewAreas.map((a) => [a.area, a.locations, a.batches, a.suggestedOrder]))}'
      '<button type="button" data-go="plan">Open improvement plan</button></div>'
      '</section>',
    );
  }
  if (visibleIds.contains('project') || visibleIds.contains('inventory')) {
    final ctx = plan?.context ?? const <String, dynamic>{};
    final layoutCand =
        ctx['layoutCandidate']?.toString() ?? 'Observed Dart layout';
    final featureCount = listOf(ctx['featureFolders']).length;
    final layerCount = listOf(ctx['layerFolders']).length;
    final linesCount = inv['physicalDartLines'] ?? 0;
    final classCount = inv['classes'] ?? 0;
    final methodCount = inv['methods'] ?? 0;
    final fnCount = inv['functionDeclarations'] ?? 0;
    b.write(
      '<div class="panel"><h2>What we understand</h2>'
      '<div class="twocol">'
      '<p>Architecture candidate: ${h(layoutCand)}. ${featureCount > 0 ? '$featureCount feature folder(s)' : '$layerCount top-level layer folder(s)'} and ${listOf(facts['modules']).length} module(s) were observed.</p>'
      '<p>$linesCount physical Dart lines; $classCount classes, $methodCount methods, $fnCount function declarations. Counts describe inventory, not code quality.</p>'
      '</div>'
      '<button type="button" data-go="architecture">Explore architecture</button>'
      '${visibleIds.contains('project') ? '<section id="project">${_details('Project environment & snapshot metadata', _kv({'project': r.project, 'scope': r.scope, 'hostDartSdk': r.sdk, 'snapshot': r.snapshot, 'createdUtc': r.created.toUtc().toIso8601String(), ...env}))}</section>' : ''}'
      '${visibleIds.contains('inventory') ? '<section id="inventory">${_details('Source & resolved semantic inventory', '${_kv(inv)}${sem.isNotEmpty ? '<h3>Resolved semantic inventory</h3>${_kv({for (final e in sem.entries)
                    if (e.value is! List && e.value is! Map) e.key: e.value})}' : ''}')}</section>' : ''}'
      '</div>',
    );
  }
  if (visibleIds.contains('health')) {
    b.write(
      '<section id="health"><div class="panel">'
      '<h2>Assessment confidence</h2>'
      '<div class="coveragebar" role="img" aria-label="Coverage: $evaluated evaluated, $partial partial, $notAssessed not assessed">'
      '<i style="width:${evalPct.toStringAsFixed(2)}%"></i>'
      '<i style="width:${partialPct.toStringAsFixed(2)}%"></i>'
      '<i style="width:${restPct.toStringAsFixed(2)}%"></i>'
      '</div>'
      '${_table(['Fully evaluated', 'Partial', 'Not assessed', 'Not applicable', 'Errors'], [
        [evaluated, partial, notAssessed, notApplicable, errors],
      ])}'
      '<p>Only $evaluated/${r.outcomes.length} contracts fully evaluated (${evalPct.toStringAsFixed(1)}%). No overall health score is shown on the overview. File resolution ($resolvedUnits/${r.sourceCount} units) is not full engineering coverage.${flowTotal > 0 ? ' $flowIncomplete of $flowTotal modeled flow functions were incomplete.' : ''}</p>'
      '<button type="button" data-go="coverage">See coverage and missing evidence</button>'
      '</div></section>',
    );
  }
  b.write('</div>');

  // =========================================================================
  // 2. ARCHITECTURE
  // =========================================================================
  b.write(
    '<div class="view" id="view-architecture" hidden><h1>Architecture</h1>',
  );
  if (visibleIds.contains('architecture')) {
    final ctx = plan?.context ?? const <String, dynamic>{};
    final layoutCand = ctx['layoutCandidate']?.toString() ?? 'unclassified';
    final modules = listOf(facts['modules']).map(objectOf).toList();
    final modEdges = listOf(facts['moduleEdges']).map(objectOf).toList();
    final fileEdges = listOf(facts['localFileEdges']).map(objectOf).toList();
    final inhList = listOf(sem['localInheritance']).map(objectOf).toList();
    final symbols = {
      for (final raw in listOf(sem['symbols']))
        if (raw is Map) raw['id']: raw,
    };
    String symLabel(dynamic id) {
      final raw = symbols[id];
      return raw == null ? 'Unindexed target' : '${raw['path']}:${raw['name']}';
    }

    final archEvidence = <List<Object?>>[
      [
        '${listOf(ctx['featureFolders']).length} feature folders',
        'Feature organization candidate ($layoutCand)',
      ],
      [
        '${modules.length} modules',
        'Observed top-level/feature directory groupings',
      ],
      [
        '${roles.length} resolved role files',
        'Framework/architectural role hints (not confirmed compliance)',
      ],
      [
        '${modEdges.length} module relationships',
        'Literal import/export dependencies, not runtime calls',
      ],
      if (inhList.isNotEmpty)
        [
          '${inhList.length} local subtype relations',
          'Resolved local inheritance links',
        ],
    ];

    final cycleActions = (plan?.actions ?? const [])
        .where((a) => a.rules.contains('A01-03'))
        .toList();

    b.write(
      '<section id="architecture">'
      '<div class="panel"><h2>Architecture interpretation</h2>'
      '<p>${h(layoutCand)} is a structural candidate, not a verified compliance assessment. The audit observed ${modules.length} module(s) across ${r.sourceCount} Dart file(s); it does not prove runtime layer boundaries.</p>'
      '${_table(['Evidence', 'Interpretation'], archEvidence)}'
      '<p>Strengthen module boundaries only where concrete dependencies create maintenance or testing problems. Do not force an unrequested architecture pattern.</p></div>'
      '<div class="panel"><h2>Dependency review</h2>',
    );
    if (cycleActions.isNotEmpty) {
      final repCycle = listOf(
        cycleActions.first.proposal['representativeCycle'],
      ).map((e) => e.toString()).toList();
      b.write(
        '<p>A01-03: circular literal import/export group observed (${cycleActions.length} finding(s)). Conditional imports may contribute; a cycle alone is not automatically a defect.</p>',
      );
      if (repCycle.isNotEmpty) {
        final formatted = repCycle
            .asMap()
            .entries
            .map((e) => '${e.key == 0 ? '' : '    → '}${e.value}')
            .join('\n');
        b.write('<pre><code>${h(formatted)}</code></pre>');
      }
    } else {
      b.write(
        '<p>No literal circular import group emitted in this audit scope. Literal import/export relationships remain bounded static evidence.</p>',
      );
    }
    b.write(
      '${_details('All ${modEdges.length} module relationships', _table(['From', 'To', 'File pairs'], modEdges.map((e) => [e['from'], e['to'], e['filePairs']])))}'
      '${fileEdges.isNotEmpty ? _details('${fileEdges.length} literal file relationships', _table(['From', 'To'], fileEdges.map((e) => [e['from'], e['to']]))) : ''}'
      '${sem.isNotEmpty ? _details('Exported static call sites (first 300)', _table(['Caller', 'Target', 'Site'], listOf(sem['localCalls']).take(300).map((v) {
              final e = objectOf(v);
              return [symLabel(e['from']), symLabel(e['to']), '${e['path']} @ ${e['offset']}'];
            }))) : ''}'
      '${inhList.isNotEmpty ? _details('Local inheritance (${inhList.length})', _table(['Subtype', 'Supertype'], inhList.take(300).map((e) => [symLabel(e['subtype']), symLabel(e['supertype'])]))) : ''}'
      '</div>'
      '<div class="panel"><h2>Modules &amp; roles</h2>'
      '${_table(['Module', 'Dart files'], modules.map((m) => [m['name'], m['dartFiles']]))}'
      '${roles.isNotEmpty ? _details('Resolved role candidates (${roles.length})', _table(['File', 'Role'], roles.entries.map((e) => [e.key, e.value]))) : ''}'
      '</div></section>',
    );
  }
  b.write(_domainSectionPanel(r, view, 'state', 'State management rules'));
  b.write('</div>');

  // =========================================================================
  // 3. FILES & FOLDERS
  // =========================================================================
  b.write(
    '<div class="view" id="view-files" hidden><h1>Files &amp; Folders</h1>',
  );
  if (visibleIds.contains('structure')) {
    b.write(
      '<section id="structure"><div class="panel">'
      '<h2>Project source explorer</h2>'
      '<p class="muted">Live file tree with per-file finding counts, resolved roles, and declared class counts.</p>'
      '<input id="tree-search" type="search" placeholder="Filter by full file path" aria-label="Filter project files">'
      '${_renderFileTree(sourcePaths, findingsByFile, roles, fileClasses)}',
    );
    if (view.relocations.isNotEmpty) {
      b.write(
        '<h3>Review-only relocation proposals (${view.relocations.length})</h3>'
        '${_table(['Action', 'Status', 'Existing path', 'Proposed path', 'Affected files'], view.relocations.map((a) => [a['actionId'], a['status'], a['from'], a['to'], listOf(a['affectedFiles']).length]))}',
      );
    }
    b.write('</div></section>');
  }
  b.write(_domainSectionPanel(r, view, 'naming', 'Naming rules'));
  b.write(
    _domainSectionPanel(r, view, 'unused', 'Unused code & resource rules'),
  );
  b.write('</div>');

  // =========================================================================
  // 4. CODE REVIEW
  // =========================================================================
  b.write('<div class="view" id="view-code" hidden><h1>Code Review</h1>');
  if (visibleIds.contains('findings')) {
    b.write(
      '<section id="findings">'
      '<div class="panel"><h2>Code review</h2>'
      '<p>Review individual source locations in consolidated batches (${codeTasks.length} code review batches; ${uiPerfTasks.length} UI &amp; performance batches shown separately). Grouping combines shared rule, file, known owner and remediation family — not presumed common cause.</p>'
      '<button type="button" data-go="plan">Open all ${ws.tasks.length} review batches</button></div>',
    );
    if (codeTasks.isEmpty) {
      b.write(
        '<div class="panel"><p class="muted">No code-review candidate or confirmed findings emitted in this scope.</p></div>',
      );
    } else {
      for (final t in codeTasks) {
        b.write(_renderTaskCard(t));
      }
    }
    if (r.suppressedFindings.isNotEmpty) {
      b.write(
        '<div class="panel">'
        '${_details('Suppressed findings (${r.suppressedFindings.length}; excluded from pass credit)', _table(['Rule', 'Path', 'Owner', 'Reason', 'Expires UTC'], r.suppressedFindings.map((sf) => [sf.finding.rule, sf.finding.path, sf.owner, sf.reason, sf.expiresUtc ?? 'none'])), open: true)}'
        '</div>',
      );
    }
    b.write('</section>');
  }
  b.write(_domainSectionPanel(r, view, 'dart', 'Dart language rules'));
  b.write(_domainSectionPanel(r, view, 'flutter', 'Flutter framework rules'));
  b.write(
    _domainSectionPanel(r, view, 'code', 'Code quality & complexity rules'),
  );
  b.write('</div>');

  // =========================================================================
  // 5. PACKAGES
  // =========================================================================
  b.write('<div class="view" id="view-packages" hidden><h1>Packages</h1>');
  if (visibleIds.contains('packages')) {
    final collection = objectOf(facts['evidenceCollection']);
    final netOn = collection['networkEnabled'] == true;
    final resolvedPkgs = objectOf(sem['resolvedPackageReferenceFiles']);
    b.write(
      '<section id="packages">'
      '<div class="panel"><h2>Direct and development dependencies</h2>'
      '<p>$directCount direct and $devCount development dependencies; ${packages.length} total lockfile/referenced entries (lockfile state: ${h(facts['lockfileState'])}). Literal reference counts are not runtime usage.</p>'
      '${directPackages.isEmpty ? '<p class="muted">No direct or development dependencies recorded.</p>' : _table(['Package', 'Role', 'Version', 'Import files', 'Usage note'], directPackages.map((e) => [e['name'], e['relationship'], e['lockedVersion'] ?? 'sdk/unpinned', e['literalImportFiles'], e['usageNote']]))}'
      '<p class="muted">${netOn ? 'Opt-in public registry/OSV queries were enabled; inspect Coverage & Evidence for exact query results.' : 'Registry and security queries were disabled. Latest versions, upgrade compatibility, vulnerabilities and licensing remain unassessed (unknown).'}</p>'
      '</div>'
      '<div class="panel"><h2>Transitive / technical inventory</h2>'
      '<input id="package-search" type="search" placeholder="Filter locked packages by name, version or source" aria-label="Filter packages">'
      '${_details('All ${packages.length} locked & referenced package records', '<div id="package-table">${_table(['Package', 'Relationship', 'Locked version', 'Source', 'Import files', 'Usage note'], packages.map((e) => [e['name'], e['relationship'], e['lockedVersion'] ?? 'unknown', e['source'] ?? 'unknown', e['literalImportFiles'], e['usageNote']]))}</div>')}'
      '${resolvedPkgs.isNotEmpty ? _details('Resolved package reference counts (${resolvedPkgs.length})', _table(['Package', 'Referencing files'], resolvedPkgs.entries.map((e) => [e.key, listOf(e.value).length]))) : ''}'
      '</div></section>',
    );
  } else {
    b.write(
      '<div class="panel"><p class="muted">Packages domain was not selected for this focused audit scope.</p></div>',
    );
  }
  b.write('</div>');

  // =========================================================================
  // 6. NATIVE INTEGRATION
  // =========================================================================
  b.write(
    '<div class="view" id="view-native" hidden><h1>Native Integration</h1>',
  );
  final platforms = [
    [
      'Android',
      env['androidDirectory'] == true ? 'android/' : 'Not present',
      env['androidDirectory'] == true
          ? 'Bounded structural check; no native build or device run'
          : 'Not applicable',
    ],
    [
      'iOS',
      env['iosDirectory'] == true ? 'ios/' : 'Not present',
      env['iosDirectory'] == true
          ? 'Bounded structural check; no native build or device run'
          : 'Not applicable',
    ],
    [
      'Web',
      env['webDirectory'] == true ? 'web/' : 'Not present',
      env['webDirectory'] == true
          ? 'Folder observed; browser runtime not executed'
          : 'Not present',
    ],
    [
      'macOS',
      env['macosDirectory'] == true ? 'macos/' : 'Not present',
      env['macosDirectory'] == true
          ? 'Folder observed; native build not executed'
          : 'Not present',
    ],
    [
      'Windows',
      env['windowsDirectory'] == true ? 'windows/' : 'Not present',
      env['windowsDirectory'] == true
          ? 'Folder observed; native build not executed'
          : 'Not present',
    ],
    [
      'Linux',
      env['linuxDirectory'] == true ? 'linux/' : 'Not present',
      env['linuxDirectory'] == true
          ? 'Folder observed; native build not executed'
          : 'Not present',
    ],
  ];
  b.write(
    '<div class="panel"><h2>Platform availability</h2>'
    '${_table(['Platform', 'Observed folder', 'Assessment'], platforms)}'
    '<p class="muted">Native lifecycle and platform-channel checks are bounded structural checks. No native build or device session was initiated automatically.</p></div>'
    '<div class="panel"><h2>Native engineering evidence</h2>'
    '${_domainSectionPanel(r, view, 'android', 'Android rules')}'
    '${_domainSectionPanel(r, view, 'ios', 'iOS rules')}'
    '${_domainSectionPanel(r, view, 'plugins', 'Plugin & platform channel rules')}'
    '</div></div>',
  );

  // =========================================================================
  // 7. UI & PERFORMANCE
  // =========================================================================
  b.write(
    '<div class="view" id="view-ui" hidden><h1>UI &amp; Performance</h1>',
  );
  final widgetCount =
      sem['widgetSubtypeCandidates'] ??
      inv['directWidgetSubclassCandidates'] ??
      0;
  b.write(
    '<div class="panel"><h2>UI and runtime assessment</h2>'
    '<p>$widgetCount widget subtype candidate(s) observed. Static analysis does not establish rendered design consistency, visual contrast, accessibility, frame timing, CPU or memory performance without supplied runtime evidence.</p>'
    '${_table(['Area', 'Status'], [
      ['Static UI & performance candidates', '${uiPerfTasks.length} review batches'],
      ['Frame timing & jank (F07-02 / P03-02)', r.outcomes.where((o) => o.id == 'P03-02').map((o) => o.status).firstOrNull ?? 'not_assessed'],
      ['CPU & memory profiling (P01-01 / P02-02)', r.outcomes.where((o) => o.id == 'P01-01').map((o) => o.status).firstOrNull ?? 'not_assessed'],
      ['Accessibility & contrast (Q02-02 / Q04-02)', r.outcomes.where((o) => o.id == 'Q04-02').map((o) => o.status).firstOrNull ?? 'not_assessed'],
    ])}'
    '${_domainSectionPanel(r, view, 'design', 'UI/UX & accessibility rules')}'
    '${_domainSectionPanel(r, view, 'performance', 'Performance rules')}'
    '${_domainSectionPanel(r, view, 'memory', 'Memory & lifecycle rules')}'
    '${_domainSectionPanel(r, view, 'network', 'Networking rules')}'
    '${_domainSectionPanel(r, view, 'storage', 'Storage rules')}'
    '${_domainSectionPanel(r, view, 'security', 'Security rules')}'
    '${_domainSectionPanel(r, view, 'testing', 'Testing & coverage rules')}'
    '${_domainSectionPanel(r, view, 'build', 'Build & CI rules')}'
    '${_domainSectionPanel(r, view, 'release', 'Release readiness rules')}'
    '</div>',
  );
  for (final t in uiPerfTasks) {
    b.write(_renderTaskCard(t));
  }
  b.write('</div>');

  // =========================================================================
  // 8. IMPROVEMENT PLAN
  // =========================================================================
  b.write('<div class="view" id="view-plan" hidden><h1>Improvement Plan</h1>');
  if (visibleIds.contains('recommendations')) {
    b.write(
      '<section id="recommendations">'
      '<div class="panel"><h2>Prioritized improvement plan</h2>'
      '<p>${ws.tasks.length} review batches for $totalActionable actionable occurrence(s). Batches are not proven shared root causes. ${ws.observations.length} observation(s) are listed separately. Confirm ownership before making code changes; zero automatic edits are performed.</p>'
      '<input id="task-search" type="search" placeholder="Search by file, rule, task ID, owner or issue" aria-label="Search review batches">'
      '<div id="task-count" class="muted"></div></div>',
    );
    if (ws.tasks.isEmpty) {
      b.write(
        '<div class="panel"><p class="muted">No actionable review batches in this scope. Inspect Coverage &amp; Evidence for unassessed rules.</p></div>',
      );
    } else {
      for (final t in ws.tasks) {
        b.write(_renderTaskCard(t));
      }
    }
    if (ws.observations.isNotEmpty) {
      b.write(
        '<div class="panel"><h2>Observations (separate from defects)</h2>'
        '${_table(['Rule', 'Path', 'Evidence'], ws.observations.map((o) => [o.rule, o.path, o.evidence]))}'
        '</div>',
      );
    }
    b.write('</section>');
  }
  if (visibleIds.contains('roadmap')) {
    b.write(
      '<section id="roadmap"><div class="panel"><h2>Execution sequence &amp; missing-evidence tasks</h2>'
      '${ws.tasks.isEmpty ? '<p class="muted">No queued batches.</p>' : _table(['Order', 'Task', 'Area', 'Severity', 'Locations', 'File'], ws.tasks.asMap().entries.map((e) => [e.key + 1, '${e.value.id}: ${e.value.title}', e.value.group, e.value.severity, e.value.occurrences.length, e.value.path]))}'
      '${_details('Evidence & coverage tasks (${plan?.evidenceTasks.length ?? 0})', _table(['Rule', 'Title', 'Status', 'Required facts'], (plan?.evidenceTasks ?? const []).map((t) => [t.ruleId, t.title, t.status, t.requiredFacts])))}'
      '</div></section>',
    );
  }
  b.write('</div>');

  // =========================================================================
  // 9. COVERAGE & EVIDENCE (SECONDARY)
  // =========================================================================
  b.write(
    '<div class="view" id="view-coverage" hidden><h1>Coverage &amp; Evidence</h1>',
  );
  if (visibleIds.contains('coverage')) {
    final collection = objectOf(facts['evidenceCollection']);
    b.write(
      '<section id="coverage">'
      '<div class="panel"><h2>Coverage and evidence</h2>'
      '<p>$evaluated fully evaluated · $partial partial · $notAssessed not assessed${notApplicable > 0 ? ' · $notApplicable not applicable' : ''}${errors > 0 ? ' · $errors error' : ''}. Provisional bounded conformance (${score['value'] ?? 'N/A'} across ${score['eligibleRules']} eligible rules) is intentionally excluded from the primary overview so low-denominator scores cannot be mistaken for overall application health.</p>'
      '<input id="rule-search" type="search" placeholder="Find rule ID, title, status or limitation" aria-label="Filter rules">'
      '<div id="rule-count" class="muted">${r.outcomes.length} rules shown</div>'
      '${_table(['Rule', 'Title', 'Status', 'Scope / limitation', 'Findings'], r.outcomes.map((o) => [o.id, byId[o.id]?['title'], o.status, o.detail, o.findings.length]), tableClass: 'rules')}'
      '</div>',
    );
    if (collection.isNotEmpty) {
      b.write(
        '<div class="panel"><h2>Collectors</h2>'
        '<p class="muted">${h(collection['note'])}</p>'
        '${_table(['Collector', 'Status', 'Package', 'Rules', 'Detail'], listOf(collection['events']).map((raw) {
          final e = objectOf(raw);
          return [e['collector'], e['status'], e['package'] ?? '', listOf(e['rules']).join(', '), e['detail']];
        }))}'
        '${listOf(collection['measurements']).isNotEmpty ? _details('Collected numeric observations (${listOf(collection['measurements']).length})', _table(['Rule', 'Subject', 'Observations'], listOf(collection['measurements']).map((raw) {
                final e = objectOf(raw);
                return [e['ruleId'], e['package'] ?? e['symbol'] ?? '', jsonEncode(e['observations'])];
              }))) : ''}'
        '</div>',
      );
    }
    if (r.limitations.isNotEmpty) {
      b.write(
        '<div class="panel"><h2>Audit limitations</h2>${_list(r.limitations)}</div>',
      );
    }
    b.write('</section>');
  }
  b.write('</div>');

  // =========================================================================
  // 10. AUDIT HISTORY (SECONDARY)
  // =========================================================================
  b.write('<div class="view" id="view-history" hidden><h1>Audit History</h1>');
  if (visibleIds.contains('history')) {
    final c = view.comparison;
    b.write(
      '<section id="history"><div class="panel"><h2>Audit comparison</h2>',
    );
    if (c['status'] == 'comparable_subset') {
      b.write(
        '<p>Compared ${c['eligibleRules']} eligible source/configuration rule(s) (${c['excludedRules']} excluded). Zero new or no-longer-observed findings in a small subset does not establish overall improvement.</p>'
        '<div class="metrics">'
        '<div><small>New</small><strong>${c['new']}</strong><span>Observed now</span></div>'
        '<div><small>No longer observed</small><strong>${c['noLongerObserved']}</strong><span>Not proof of a fix</span></div>'
        '<div><small>Unchanged</small><strong>${c['unchanged']}</strong><span>Matching identity</span></div>'
        '<div><small>Eligible rules</small><strong>${c['eligibleRules']}</strong><span>Excluded: ${c['excludedRules']}</span></div>'
        '</div>'
        '${_details('Finding identity comparison', _table(['Rule', 'Path', 'New', 'No longer observed', 'Unchanged'], listOf(c['changes']).map((x) {
          final v = objectOf(x);
          return [v['ruleId'], v['path'], v['new'], v['noLongerObserved'], v['unchanged']];
        })))}',
      );
    } else {
      b.write('<p class="muted">${h(c['reason'])}</p>');
    }
    b.write(
      _kv({
        for (final e in c.entries)
          if (e.key != 'changes') e.key: e.value,
      }),
    );
    b.write('</div></section>');
  }
  b.write('</div>');

  // =========================================================================
  // 11. COMMANDS & REFERENCES (SECONDARY)
  // =========================================================================
  b.write(
    '<div class="view" id="view-commands" hidden><h1>Commands &amp; References</h1>',
  );
  if (visibleIds.contains('commands')) {
    final ref = commandReference();
    final cmds = RegExp(r'`(dart run refino[^`\n]*)`')
        .allMatches(ref)
        .map((m) => m[1]!)
        .toSet()
        .toList();
    b.write(
      '<section id="commands"><div class="panel"><h2>Commands</h2>'
      '<p>Run from any Dart or Flutter project with Refino in <code>dev_dependencies</code>. Network and runtime capture flags remain strictly opt-in.</p>'
      '<input id="command-search" type="search" placeholder="Filter commands (architecture, packages, capture...)" aria-label="Filter commands">'
      '<div id="command-table">${_table(['Command'], cmds.map((c) => [c]))}</div>'
      '${_details('Full command reference', '<pre>${h(ref)}</pre>')}'
      '</div></section>',
    );
  }
  if (visibleIds.contains('references')) {
    b.write(
      '<section id="references"><div class="panel"><h2>Technical references</h2>'
      '${view.references.isEmpty ? '<p class="muted">No references attached to this audit.</p>' : _list(view.references)}'
      '</div></section>',
    );
  }
  b.write('</div>');

  b.write(
    '<footer>Refino · Engineer Better. · Offline deterministic Phase 1 engineering workspace · No source edits</footer>'
    '</main></div><script>$reportJs</script></body></html>',
  );
  return b.toString();
}
