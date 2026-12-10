import 'dart:convert';
import 'dart:math' as math;

import '../catalog.dart';
import '../commands.dart';
import '../model.dart';
import 'report_view.dart';

String h(Object? value) => (value?.toString() ?? 'Not assessed')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
String _table(List<String> headers, Iterable<List<Object?>> rows) {
  final b = StringBuffer('<div class="table-wrap"><table><thead><tr>');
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
  ['Metric / property', 'Observed value'],
  values.entries.map(
    (e) => [
      e.key,
      e.value is Map || e.value is List ? jsonEncode(e.value) : e.value,
    ],
  ),
);
String _metric(String name, Object? value, [String note = '']) =>
    '<div class="metric"><span>${h(name)}</span><strong>${h(value)}</strong><small>${h(note)}</small></div>';
String _bars(Map<String, dynamic> values) {
  final nums = values.values.whereType<num>();
  final max = nums.fold<num>(1, (a, b) => a > b ? a : b);
  return '<div class="bars">${values.entries.map((e) {
    final v = e.value is num ? e.value as num : 0;
    final pct = (100 * v / max).clamp(0, 100);
    return '<div class="bar-row"><span>${h(e.key)}</span><div class="track"><div style="width:$pct%"></div></div><b>${h(e.value)}</b></div>';
  }).join()}</div>';
}

String _details(String title, String content, {bool open = false}) =>
    '<details${open ? ' open' : ''}><summary>${h(title)}</summary>$content</details>';
String _list(Iterable<String> items) =>
    '<ul>${items.map((x) => '<li>${h(x)}</li>').join()}</ul>';
String _copy(String label, String text) =>
    '<div class="copy-block"><pre>${h(text)}</pre><button type="button" class="copy" aria-label="${h(label)}">Copy</button></div>';

/// Draw a compact subset of the actual module graph. Every edge is still listed
/// in the full table, including those omitted from this visualization.
String moduleDiagram(List<dynamic> rawNodes, List<dynamic> rawEdges) {
  final edges = rawEdges.map(objectOf).toList(),
      nodes = rawNodes.map(objectOf).where((x) => x['name'] is String).toList();
  if (nodes.isEmpty)
    return '<p class="muted">No module inventory available.</p>';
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
    '<div class="graph"><svg viewBox="0 0 860 470" role="img" aria-label="Literal directed module relationships"><defs><marker id="arrow" markerWidth="7" markerHeight="7" refX="6" refY="3.5" orient="auto"><path d="M0 0L7 3.5L0 7Z" fill="#7894a1"/></marker></defs>',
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
      math.min(72 / (dx.abs() + 0.001), 21 / (dy.abs() + 0.001)),
    );
    final sx = a[0] + dx * t,
        sy = a[1] + dy * t,
        ex = z[0] - dx * t,
        ey = z[1] - dy * t;
    b.write(
      '<line x1="$sx" y1="$sy" x2="$ex" y2="$ey" marker-end="url(#arrow)" stroke="#7894a1" stroke-width="1.5"><title>${h(e['from'])} to ${h(e['to'])}: ${h(e['filePairs'])} pairs</title></line>',
    );
    drawn++;
  }
  for (final n in shown) {
    final name = n['name'] as String,
        a = pos[name]!,
        label = name.length > 22 ? '${name.substring(0, 19)}...' : name;
    b.write(
      '<g><title>${h(name)}</title><rect x="${a[0] - 72}" y="${a[1] - 21}" width="144" height="42" rx="8" fill="#e5f1f1" stroke="#087b78"/><text x="${a[0]}" y="${a[1] - 2}" text-anchor="middle" font-size="10" font-weight="600" fill="#163443">${h(label)}</text><text x="${a[0]}" y="${a[1] + 12}" text-anchor="middle" font-size="9" fill="#536a78">${h(n['dartFiles'])} Dart files</text></g>',
    );
  }
  b.write(
    '</svg><p class="muted">Showing ${shown.length}/${nodes.length} modules and $drawn/${edges.length} directed module edges. Top modules by degree; full names and all edges below.</p></div>',
  );
  return b.toString();
}

String renderInteractiveHtml(AuditReport r, ReportView view) {
  final facts = r.reportFacts,
      metrics = view.metrics,
      score = objectOf(metrics['boundedConformance']),
      status = objectOf(metrics['statusCounts']),
      plan = r.recommendations;
  final b = StringBuffer(
    '''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:; base-uri 'none'; form-action 'none'; connect-src 'none'; object-src 'none'"><title>Refino engineering report</title><style>$reportCss</style></head><body><a class="skip" href="#overview">Skip to report</a><header><div><b>refino.</b><span>Engineering intelligence / Standard audit</span></div><div class="header-meta">${h(r.project)}<small>${h(version)} · ${h(r.scope)}</small></div></header><div class="layout"><aside><div class="nav-label">REPORT CONTENTS</div><nav aria-label="Report sections">''',
  );
  for (final s in view.visibleSections)
    b.write('<a href="#${s.id}">${h(s.title)}</a>');
  b.write('</nav><p class="muted">Local report · read only</p></aside><main>');
  for (final s in view.visibleSections) {
    b.write(
      '<section id="${s.id}"><div class="eyebrow">${(view.visibleSections.indexOf(s) + 1).toString().padLeft(2, '0')} / ENGINEERING ASSESSMENT</div><h2>${h(s.title)}</h2><p class="muted">${h(s.note)}</p>',
    );
    switch (s.id) {
      case 'overview':
        b.write(
          '<h1>${h(r.project)}</h1><p>${h(r.created.toUtc().toIso8601String())} · Host Dart ${h(r.sdk)} · ${h(r.scope)}</p><p class="notice">Development alpha. No AI used. This report is bounded by the evidence and implementation; unassessed checks are not passes. No calibrated application health score.</p><div class="grid">${_metric('Bounded conformance', score['value'] == null ? 'N/A' : '${score['value']} / 100', '${score['eligibleRules']} eligible rules')}${_metric('Fully evaluated coverage', metrics['fullyEvaluatedPercent'] == null ? 'N/A' : '${metrics['fullyEvaluatedPercent']}%', 'Of applicable or unknown rules')}${_metric('Emitted findings', r.findings.length)}${_metric('Confirmed critical', metrics['confirmedCritical'])}${_metric('Recommendations', plan?.actions.length ?? 0)}${_metric('Dart files', r.sourceCount)}</div><div class="columns"><div class="panel"><h3>Findings by severity</h3>${_bars(objectOf(metrics['severityCounts']))}</div><div class="panel"><h3>Assessment statuses</h3>${_bars(status)}</div></div>',
        );
        b.write('<h3>Important limitations</h3>${_list(r.limitations)}');
        break;
      case 'project':
        b.write(
          _kv({
            'project': r.project,
            'scope': r.scope,
            'hostDartSdk': r.sdk,
            'snapshot': r.snapshot,
            'createdUtc': r.created.toUtc().toIso8601String(),
            ...objectOf(facts['environment']),
          }),
        );
        break;
      case 'inventory':
        b.write(
          _kv(
            objectOf(facts['inventory']).isEmpty
                ? r.inventory
                : objectOf(facts['inventory']),
          ),
        );
        final semInventory = objectOf(facts['semanticAnalysis']);
        if (semInventory.isNotEmpty)
          b.write(
            '<h3>Resolved semantic inventory</h3>${_kv({for (final e in semInventory.entries)
              if (e.value is! List && e.value is! Map) e.key: e.value})}',
          );
        break;
      case 'health':
        b.write(
          '<div class="notice">${h(score['note'])}</div>${_kv(score)}<h3>Engineering divisions</h3>${_table(['Division', 'Evaluated / selected', 'Partial', 'Findings', 'Index / 100', 'Eligible scored rules'], view.divisionMetrics.values.map((v) {
            final m = objectOf(v), c = objectOf(m['statusCounts']), sc = objectOf(m['boundedConformance']);
            return [m['title'], '${c['evaluated']} / ${m['selected']}', c['partial'], m['findingCount'], sc['value'], sc['eligibleRules']];
          }))}',
        );
        break;
      case 'architecture':
        if (plan != null)
          b.write('<h3>Detected layout candidate</h3>${_kv(plan.context)}');
        b.write(
          '<h3>Module relationships</h3><p>${h(facts['relationshipLimit'])}</p>${moduleDiagram(listOf(facts['modules']), listOf(facts['moduleEdges']))}',
        );
        b.write(
          _details(
            'All module edges',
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
            'Module inventory',
            _table(
              ['Module', 'Dart files'],
              listOf(facts['modules']).map((v) {
                final e = objectOf(v);
                return [e['name'], e['dartFiles']];
              }),
            ),
          ),
        );
        final sem = objectOf(facts['semanticAnalysis']);
        if (sem.isNotEmpty) {
          final symbols = {
            for (final raw in listOf(sem['symbols']))
              if (raw is Map) raw['id']: raw,
          };
          String symbolLabel(dynamic id) {
            final raw = symbols[id];
            return raw == null
                ? 'Unindexed local target'
                : '${raw['path']}:${raw['name']}';
          }

          b.write('<h3>Resolved relationships</h3><p>${h(sem['detail'])}</p>');
          b.write(
            _details(
              'Resolved cross-file references (file pairs)',
              _table(
                ['Referencing file', 'Declaration file'],
                listOf(sem['referenceFilePairs']).map((v) {
                  final e = objectOf(v);
                  return [e['from'], e['to']];
                }),
              ),
            ),
          );
          b.write(
            _details(
              'Static call sites (first 500; full JSON)',
              _table(
                ['Caller', 'Target', 'Call site'],
                listOf(sem['localCalls']).take(500).map((v) {
                  final e = objectOf(v);
                  return [
                    symbolLabel(e['from']),
                    symbolLabel(e['to']),
                    '${e['path']} @ ${e['offset']}',
                  ];
                }),
              ),
            ),
          );
          b.write(
            _details(
              'Local inheritance (first 500; full JSON)',
              _table(
                ['Subtype', 'Supertype'],
                listOf(sem['localInheritance']).take(500).map((v) {
                  final e = objectOf(v);
                  return [
                    symbolLabel(e['subtype']),
                    symbolLabel(e['supertype']),
                  ];
                }),
              ),
            ),
          );
          b.write(
            _details(
              'Resolved primary role candidates',
              _kv(objectOf(sem['primaryRoleCandidates'])),
            ),
          );
          b.write(
            _details(
              'Local virtual dispatch candidates (first 500; full bounded JSON)',
              _table(
                ['Call site', 'Possible local targets'],
                listOf(sem['virtualDispatchCandidates']).take(500).map((v) {
                  final e = objectOf(v);
                  return [
                    e['site'],
                    listOf(e['targets']).map(symbolLabel).join(' · '),
                  ];
                }),
              ),
            ),
          );
          b.write(
            _details(
              'Modeled flow coverage (first 300 functions; bounded JSON)',
              _table(
                ['Function', 'Paths', 'Edges', 'Incomplete'],
                listOf(sem['flowGraphs']).take(300).map((v) {
                  final e = objectOf(v);
                  return [
                    symbolLabel(e['function']),
                    e['modeledExitCount'],
                    listOf(e['edges']).length,
                    e['incomplete'],
                  ];
                }),
              ),
            ),
          );
          b.write(
            _details(
              'Resolved framework role inventory',
              _kv(objectOf(sem['resolvedFrameworkRoles'])),
            ),
          );
          b.write(
            '<p class="muted">${h(sem['extendedLimitations'] ?? 'Extended semantic analysis not collected.')}</p>',
          );
        }
        break;
      case 'structure':
        b.write(
          '<h3>Existing vs proposed paths</h3><p>Review only. Blocked actions are not approved moves.</p>',
        );
        if (view.relocations.isEmpty)
          b.write('<p class="muted">No structured relocation proposals.</p>');
        for (final a in view.relocations)
          b.write(
            '<div class="panel relocation"><div><small>EXISTING</small><pre>${h(a['from'])}</pre></div><div><small>PROPOSED · ${h(a['status'])}</small><pre>${h(a['to'])}</pre></div><p>Action ${h(a['actionId'])} · ${h(listOf(a['affectedFiles']).length)} known affected files</p>${_details('Affected files & prerequisites', _list([...listOf(a['affectedFiles']), ...listOf(a['conflicts'])].map((x) => x.toString())))}</div>',
          );
        b.write(
          _details(
            'Observed Dart source tree (paths)',
            '<pre>${h(listOf(facts['sourcePaths']).join('\n'))}</pre>',
          ),
        );
        break;
      case 'packages':
        final resolvedPackages = objectOf(
          objectOf(facts['semanticAnalysis'])['resolvedPackageReferenceFiles'],
        );
        if (resolvedPackages.isNotEmpty)
          b.write(
            _details(
              'Resolved package references',
              _table(
                ['Package', 'Referencing files'],
                resolvedPackages.entries.map(
                  (e) => [e.key, listOf(e.value).length],
                ),
              ),
            ),
          );
        b.write(
          '<p>Lockfile state: ${h(facts['lockfileState'])}. No live upgrades, vulnerability or plugin identity claimed by this inventory.</p><label for="package-search">Filter packages</label><input id="package-search" type="search" placeholder="Name, version, usage..."><div id="package-table">${_table(['Package', 'Relationship', 'Locked version', 'Source', 'Literal import files', 'Usage note'], listOf(facts['packages']).map((v) {
            final e = objectOf(v);
            return [e['name'], e['relationship'], e['lockedVersion'], e['source'], e['literalImportFiles'], e['usageNote']];
          }))}</div>',
        );
        break;
      case 'findings':
        b.write(
          '<div class="filters"><label>Search<input id="q" type="search" placeholder="Rule, path, evidence..."></label><label>Severity<select id="severity"><option value="">All</option>${severities.keys.map((x) => '<option>${h(x)}</option>').join()}</select></label><label>Classification<select id="kind"><option value="">All</option><option>confirmed</option><option>candidate</option><option>observation</option></select></label><label>Domain<select id="domain"><option value="">All</option>${(domains.toList()..sort()).map((x) => '<option>${h(x)}</option>').join()}</select></label><label>Sort<select id="sort"><option value="severity">Severity</option><option value="path">File path</option><option value="rule">Rule</option></select></label><button id="reset" type="button">Reset</button></div><p id="visible" aria-live="polite"></p><div id="finding-list">',
        );
        var i = 0;
        for (final f in r.findings) {
          final rule = byId[f.rule];
          b.write(
            '<article id="finding-${i++}" class="finding" data-severity="${h(f.severity)}" data-kind="${h(f.kind)}" data-domain="${h(tagsFor(f.rule).join(' '))}" data-rule="${h(f.rule)}" data-path="${h(f.path)}"><h3>${h(rule?['title'] ?? f.rule)}</h3><p class="meta">${h(f.rule)} · ${h(f.path)}${f.line == null ? '' : ':${f.line}:${f.column ?? 1}'}</p><span class="tag ${h(f.severity)}">${h(f.severity)}</span> <span class="tag">${h(f.kind)}</span><p><b>Evidence:</b> ${h(f.evidence)}</p>${_details('Recommendation and identity', '<p>${h(f.recommendation)}</p><p class="meta">${h(f.identity)}</p>${_copy('Copy source location', '${f.path}${f.line == null ? '' : ':${f.line}'}')}')}</article>',
          );
        }
        b.write('</div>');
        if (r.findings.isEmpty)
          b.write(
            '<p>No findings emitted by the executed checks. Review coverage before drawing conclusions.</p>',
          );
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
          '<p><b>Prioritized improvement plan</b> — proposals are review-only, not executable patches.</p><label for="action-search">Search recommendations</label><input id="action-search" type="search" placeholder="Action, rule, file..."><div id="action-list">',
        );
        for (final a in plan?.actions ?? []) {
          b.write(
            '<article class="action"><h3>${h(a.id)} · ${h(a.title)}</h3><p class="meta">${h(a.path)} · ${h(a.rules.join(', '))}</p><p><span class="tag ${h(a.severity)}">${h(a.severity)}</span> <span class="tag">${h(a.status)}</span> ${h(a.level)}</p><p>${h(a.guidance)}</p><p><b>Root cause:</b> ${h(a.rootCause)}</p><p>Confidence: ${h(a.confidence)} · Risk: ${h(a.risk)} · Effort: ${h(a.effort)}</p>',
          );
          for (final entry in <String, List<String>>{
            'Evidence': a.evidence,
            'Known affected files': a.affectedFiles,
            'Prerequisites / conflicts': a.prerequisites,
            'Alternatives': a.alternatives,
            'Validation': a.validation,
            'Limitations': a.limitations,
            'References': a.references,
            'Dependencies': a.dependsOn,
          }.entries) {
            if (entry.value.isNotEmpty)
              b.write(_details(entry.key, _list(entry.value)));
          }
          if (a.proposal.isNotEmpty)
            b.write(
              _details(
                'Structured preview',
                _copy(
                  'Copy structured preview',
                  const JsonEncoder.withIndent('  ').convert(a.proposal),
                ),
                open: true,
              ),
            );
          b.write('</article>');
        }
        b.write('</div>');
        if (plan == null || plan.actions.isEmpty)
          b.write('<p>No structured recommendations attached.</p>');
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
        b.write('<h3>Evidence and coverage tasks</h3>');
        for (final t in plan?.evidenceTasks ?? [])
          b.write(
            _details(
              '${t.ruleId} · ${t.title} · ${t.status}',
              '<p>${h(t.reason)}</p><p><b>Required facts:</b> ${h(t.requiredFacts)}</p>${_list([...t.validation, ...t.references])}',
            ),
          );
        break;
      case 'history':
        final c = view.comparison;
        b.write(
          _kv({
            for (final e in c.entries)
              if (e.key != 'changes') e.key: e.value,
          }),
        );
        if (c['status'] == 'comparable_subset') {
          b.write(
            '<div class="grid">${_metric('New', c['new'])}${_metric('No longer observed', c['noLongerObserved'], 'Not proof of a fix')}${_metric('Unchanged', c['unchanged'])}</div>${_details('Finding identity comparison', _table(['Rule', 'Path', 'New', 'No longer observed', 'Unchanged'], listOf(c['changes']).map((x) {
              final v = objectOf(x);
              return [v['ruleId'], v['path'], v['new'], v['noLongerObserved'], v['unchanged']];
            })))}',
          );
        }
        break;
      case 'coverage':
        final collection = objectOf(facts['evidenceCollection']);
        if (collection.isNotEmpty) {
          b.write(
            '<h3>Evidence collection</h3><p>${h(collection['note'])}</p>${_kv({'networkEnabled': collection['networkEnabled'], 'recordCounts': collection['recordCounts'], 'omittedEvents': collection['omittedEvents'], 'hasErrors': collection['hasErrors']})}${_table(['Collector', 'Status', 'Package', 'Rules', 'Detail', 'Observed UTC / offset', 'SHA-256', 'Dependency SHA-256'], listOf(collection['events']).map((raw) {
              final e = objectOf(raw);
              return [e['collector'], e['status'], e['package'], listOf(e['rules']).join(', '), e['detail'], e['observedAt'], e['sha256'], e['dependencySha256']];
            }))}<h3>Collected observations (before rule policy validation)</h3>${_table(['Rule', 'Package / function', 'Observations'], listOf(collection['measurements']).map((raw) {
              final e = objectOf(raw);
              return [e['ruleId'], e['package'] ?? e['symbol'], e['observations']];
            }))}',
          );
        }
        b.write(
          '<label for="coverage-search">Search rule coverage</label><input id="coverage-search" type="search" placeholder="Rule, status, limitation..."><div id="coverage-table">${_table(['Rule', 'Title', 'Status', 'Scope / limitation', 'Findings'], r.outcomes.map((o) => [o.id, byId[o.id]?['title'], o.status, o.detail, o.findings.length]))}</div>',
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
          '<label for="command-search">Search commands</label><input id="command-search" type="search" placeholder="architecture, packages..."><div id="command-list">',
        );
        for (final c in commands)
          b.write('<div class="command">${_copy('Copy command', c)}</div>');
        b.write(
          '</div>${_details('Full command reference', '<pre>${h(ref)}</pre>')}',
        );
        break;
      case 'references':
        b.write(
          view.references.isEmpty
              ? '<p>No references attached to this audit.</p>'
              : _list(view.references),
        );
        break;
    }
    if (s.tags.isNotEmpty) {
      final m = view.sectionSummaries.firstWhere((x) => x['id'] == s.id),
          stats = objectOf(m['metrics']),
          ids = listOf(m['ruleIds']).toSet();
      b.write('<h3>Selected checks in this domain</h3>');
      if (ids.isEmpty) {
        b.write('<p class="muted">Not selected for this audit.</p>');
      } else {
        b.write(
          '<div class="grid">${_metric('Selected rules', stats['selected'])}${_metric('Emitted findings', stats['findingCount'])}${_metric('Fully evaluated', objectOf(stats['statusCounts'])['evaluated'])}</div>',
        );
        b.write(
          _details(
            'Rule outcomes',
            _table(
              ['Rule', 'Status', 'Scope / limitation', 'Findings'],
              r.outcomes
                  .where((o) => ids.contains(o.id))
                  .map((o) => [o.id, o.status, o.detail, o.findings.length]),
            ),
          ),
        );
        b.write(
          '<p><a class="domain-link" href="#findings" data-domain="${h(s.tags.first)}">Explore ${h(s.tags.first)} findings</a> · Domain views overlap; secondary tags are listed in rule coverage.</p>',
        );
      }
    }
    b.write('</section>');
  }
  b.write(
    '<footer>Refino development alpha · No source edits · Report paths and project names may contain confidential metadata. Do not share reports without review.</footer></main></div><script>$reportJs</script></body></html>',
  );
  return b.toString();
}

const reportCss = r'''
:root{color-scheme:light;--ink:#163443;--muted:#536a78;--accent:#087b78;--line:#dce5e8;--paper:#fff;--bg:#f5f8fa}*{box-sizing:border-box}html{scroll-behavior:smooth;scroll-padding-top:14px}body{margin:0;color:var(--ink);background:var(--bg);font:14px/1.55 system-ui,sans-serif}header{padding:20px 32px;background:var(--ink);color:#fff;display:flex;align-items:center;justify-content:space-between;gap:16px}header b{font-size:32px;letter-spacing:-1px;display:block}header span,header small{font-size:12px;color:#c5dddf;display:block}.header-meta{text-align:right;font-weight:600;overflow-wrap:anywhere}.layout{display:grid;grid-template-columns:244px minmax(0,1fr);max-width:1600px;margin:auto}aside{border-right:1px solid var(--line);padding:20px 12px;background:white;position:sticky;top:0;align-self:start;max-height:100vh;overflow:auto}.nav-label,.eyebrow{font-size:10px;font-weight:700;color:var(--accent);letter-spacing:1.3px}nav{display:grid;gap:2px;margin-top:12px}nav a{padding:7px 10px;color:var(--ink);border-radius:5px;text-decoration:none;font-size:12px}nav a:hover,nav a:focus{background:#e7f1f1;color:var(--accent)}main{min-width:0;padding:26px 30px 48px}section{margin:0 0 28px;padding:24px;background:white;border:1px solid var(--line);border-radius:12px;overflow-wrap:anywhere}h1{font-size:34px;margin:5px 0;letter-spacing:-1px}h2{font-size:24px;margin:4px 0 6px;letter-spacing:-.4px}h3{font-size:16px;margin:16px 0 8px}p{margin:8px 0}.muted,small{color:var(--muted);font-size:12px}.notice{padding:12px 16px;border-left:3px solid var(--accent);background:#eff6f6}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(142px,1fr));gap:12px;margin:16px 0}.metric,.panel,article{border:1px solid var(--line);border-radius:9px;background:#fff;padding:14px;min-width:0}.metric span,.metric small{display:block;font-size:12px;color:var(--muted)}.metric strong{display:block;font-size:27px;line-height:1.3;margin:6px 0;font-variant-numeric:tabular-nums}.columns{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px}.bar-row{display:grid;grid-template-columns:minmax(72px,1fr) 2fr 35px;gap:10px;align-items:center;margin:9px 0;font-size:12px}.track{height:8px;background:#e5ecef;border-radius:6px;overflow:hidden}.track div{background:var(--accent);height:100%;border-radius:6px}.bar-row b{text-align:right}.table-wrap{overflow-x:auto;margin:12px 0}table{border-collapse:collapse;width:100%;font-size:12px;text-align:left}th,td{padding:9px 10px;vertical-align:top;border-bottom:1px solid var(--line)}th{background:#edf3f5;font-weight:650}td{overflow-wrap:anywhere}tbody tr:nth-child(even){background:#f9fbfc}article{margin:10px 0}article h3{margin-top:0}.meta,pre{font:12px/1.6 ui-monospace,Consolas,monospace;white-space:pre-wrap;overflow-wrap:anywhere}.meta{color:var(--muted)}pre{margin:6px 0;padding:10px;background:#f3f7f8;border-radius:5px}.tag{display:inline-block;border:1px solid var(--line);padding:2px 7px;border-radius:4px;font-size:11px}.critical,.high{color:#a33232}.medium{color:#825300}details{margin:12px 0}summary{cursor:pointer;font-weight:600;color:var(--accent)}.filters{display:flex;align-items:end;flex-wrap:wrap;gap:10px;margin:12px 0}label{font-size:12px;font-weight:600;display:block}input,select,button{font:inherit;color:var(--ink);padding:8px;border:1px solid #b6c5ca;border-radius:6px;background:white}input,select{display:block;max-width:100%;margin-top:4px}input[type=search]{width:min(100%,350px)}button{cursor:pointer;font-weight:600;font-size:12px}button:hover{background:#edf5f5}a{color:var(--accent)}:focus-visible{outline:2px solid var(--accent);outline-offset:2px}.copy-block{display:flex;gap:8px;align-items:start}.copy-block pre{flex:1;min-width:0}.copy-block button{margin-top:6px}.relocation{display:grid;grid-template-columns:1fr 1fr;gap:10px;margin:10px 0}.relocation p,.relocation details{grid-column:1/-1}.graph svg{width:100%;height:auto;display:block;background:#f7fafb;border:1px solid var(--line);border-radius:8px}.skip{position:absolute;left:-9999px}.skip:focus{left:8px;top:8px;background:white;padding:8px;z-index:10}footer{color:var(--muted);font-size:12px}[hidden]{display:none!important}@media(max-width:850px){.layout{display:block}aside{position:static;max-height:210px;border-right:0;border-bottom:1px solid var(--line)}nav{grid-template-columns:repeat(2,minmax(0,1fr))}main{padding:16px}header{padding:16px}section{padding:16px}.columns,.relocation{grid-template-columns:1fr}.grid{grid-template-columns:repeat(auto-fit,minmax(125px,1fr))}}@media print{header{background:white;color:var(--ink)}header span,header small{color:var(--muted)}aside,.filters,button,.skip{display:none}main{padding:0}.layout{display:block}section{border:0;padding:0}article{break-inside:avoid}}
''';
const reportJs = r'''
(()=>{'use strict';const $=id=>document.getElementById(id);const q=$('q'),s=$('severity'),k=$('kind'),d=$('domain'),sort=$('sort'),list=$('finding-list');const items=Array.from(list.querySelectorAll('.finding'));const rank={critical:4,high:3,medium:2,low:1,info:0};function filter(){const term=q.value.toLowerCase();let n=0;const order=items.slice().sort((a,b)=>{if(sort.value==='path')return a.dataset.path.localeCompare(b.dataset.path);if(sort.value==='rule')return a.dataset.rule.localeCompare(b.dataset.rule);return (rank[b.dataset.severity]??-1)-(rank[a.dataset.severity]??-1)||a.dataset.path.localeCompare(b.dataset.path);});for(const item of order){const show=(!term||item.textContent.toLowerCase().includes(term))&&(!s.value||item.dataset.severity===s.value)&&(!k.value||item.dataset.kind===k.value)&&(!d.value||item.dataset.domain.split(' ').includes(d.value));item.hidden=!show;if(show)n++;list.appendChild(item);}$('visible').textContent=n+' of '+items.length+' findings shown';}for(const el of [q,s,k,d,sort])el.addEventListener('input',filter);$('reset').addEventListener('click',()=>{q.value=s.value=k.value=d.value='';sort.value='severity';filter();});for(const link of document.querySelectorAll('.domain-link'))link.addEventListener('click',()=>{q.value=s.value=k.value='';d.value=link.dataset.domain;filter();});filter();function wire(id,selector){const input=$(id);if(!input)return;const elements=Array.from(document.querySelectorAll(selector));input.addEventListener('input',()=>{const t=input.value.toLowerCase();for(const el of elements)el.hidden=!el.textContent.toLowerCase().includes(t);});}wire('package-search','#package-table tbody tr');wire('coverage-search','#coverage-table tbody tr');wire('action-search','#action-list .action');wire('command-search','#command-list .command');for(const btn of document.querySelectorAll('.copy'))btn.addEventListener('click',async()=>{const text=btn.parentElement.querySelector('pre').textContent;try{if(!navigator.clipboard)throw Error('Clipboard unavailable');await navigator.clipboard.writeText(text);btn.textContent='Copied';}catch(_){const a=document.createElement('textarea');a.value=text;a.setAttribute('readonly','');a.style.position='fixed';a.style.opacity='0';document.body.appendChild(a);a.select();let ok=false;try{ok=document.execCommand('copy');}catch(_){}a.remove();btn.textContent=ok?'Copied':'Select text to copy';}});})();
''';
