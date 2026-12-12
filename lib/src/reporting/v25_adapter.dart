/// Beta 2 v2.5 Report Data Adapter.
///
/// Maps any live [AuditReport] + [ReportView] (along with Beta 2 intelligence,
/// widget tree, engine runtime, and Labs bundles) into the exact JSON payloads
/// consumed by the frozen Refino v2.5 Master Engineering Review workspace:
/// - `audit-data` (`refino-workspace-replay-v1` + Beta 2 live extensions)
/// - `resolution-data` (`refino-resolution-replay-v1`)
library;

import 'dart:convert';

import '../catalog.dart';
import '../intelligence/intelligence_models.dart';
import '../model.dart';
import '../recommendations/recommendation_model.dart';
import '../recommendations/resolution_engine.dart';
import 'report_view.dart';
import 'workspace_consolidation.dart';

String _str(dynamic value, [String fallback = 'Not recorded']) {
  if (value == null) return fallback;
  if (value is bool) return value ? 'true' : 'false';
  final s = value.toString().trim();
  return s.isEmpty ? fallback : s;
}

String _numStr(dynamic value, [String fallback = '0']) {
  if (value == null) return fallback;
  return value.toString();
}

/// Build the dynamic `audit-data` JSON payload consumed by the v2.5 workspace.
Map<String, dynamic> buildV25AuditPayload(AuditReport r, ReportView view) {
  final facts = r.reportFacts;
  final env = objectOf(facts['environment']);
  final inv = objectOf(facts['inventory']);
  final sem = objectOf(facts['semanticAnalysis']);
  final ext = objectOf(sem['extended']);
  final ctx = r.recommendations?.context ?? const <String, dynamic>{};
  final ws = view.workspace;
  final statusCounts = objectOf(view.metrics['statusCounts']);
  final conformance = objectOf(view.metrics['boundedConformance']);
  final paths = listOf(facts['sourcePaths']).whereType<String>().toList();

  // Map primary/semantic roles per file path as JSON array strings matching v2.5.
  final roles = <String, String>{};
  final rawRoles = objectOf(sem['primaryRoles']);
  final fileRoles = objectOf(sem['fileRoles']);
  for (final e in fileRoles.entries) {
    final list = listOf(e.value).whereType<String>().toList();
    if (list.isNotEmpty) roles[e.key] = jsonEncode(list);
  }
  for (final e in rawRoles.entries) {
    if (!roles.containsKey(e.key) && e.value is String) {
      roles[e.key] = jsonEncode([e.value]);
    }
  }

  // Packages table matching exact v2.5 column keys.
  final packages = <Map<String, dynamic>>[
    for (final raw in listOf(facts['packages']))
      if (raw is Map)
        {
          'Package': _str(raw['name'], ''),
          'Relationship': _str(raw['relationship'], 'lockfile only'),
          'Locked version': _str(raw['lockedVersion'], 'Not locked'),
          'Source': _str(raw['source'], 'unknown'),
          'Import files': _numStr(raw['literalImportFiles']),
          'Usage note': _str(raw['usageNote'], ''),
        },
  ];

  // Action lookup from original recommendations by finding key / rule+path.
  final originalRecommendations = <Map<String, dynamic>>[
    for (final a in r.recommendations?.actions ?? const <Recommendation>[])
      {
        'id': a.id,
        'title': a.title,
        'path': a.path,
        'rule': a.rules.isEmpty ? '' : a.rules.first,
        'advice': a.guidance,
        'detail': a.guidance,
        'sections': {
          'Prerequisites': a.prerequisites,
          'Alternatives': a.alternatives,
          'Affected files': a.affectedFiles,
          'Validation': a.validation,
          'References': a.references,
        },
        'preview': a.proposal['snippet']?.toString() ?? '',
      },
  ];

  // Unified findings list + observations list preserving exact workspace IDs.
  final findingById = <String, Map<String, dynamic>>{};
  final findings = <Map<String, dynamic>>[];
  final tasks = <Map<String, dynamic>>[];

  void addOcc(WorkspaceOccurrence o) {
    if (findingById.containsKey(o.id)) return;
    final rec = {
      'id': o.id,
      'fingerprint': o.fingerprint ?? o.id,
      'rule': o.rule,
      'kind': o.kind,
      'severity': o.severity,
      'path': o.path,
      'location': o.location,
      'title': (byId[o.rule]?['title'] as String?) ?? o.rule,
      'evidence': o.evidence,
      'actionId': o.recommendationId,
      'owner': o.owner,
      'resource': o.resource,
    };
    findingById[o.id] = rec;
    findings.add(rec);
  }

  for (final t in ws.tasks) {
    for (final o in t.occurrences) addOcc(o);
    tasks.add({
      'id': t.id,
      'group': t.group,
      'title': t.title,
      'path': t.path,
      'owner': t.owner,
      'rule': t.rule,
      'kind': t.kind,
      'severity': t.severity,
      'findings': t.occurrences.map((o) => o.id).toList(),
      'locations': t.occurrences.map((o) => o.location).toList(),
      'advice': t.advice,
      'validation': t.validation,
      'example': t.example,
      'confidence': t.kind == 'confirmed'
          ? 'Confirmed static finding; verify context before changing.'
          : 'Review required; not a confirmed defect.',
      'grouping': t.grouping,
    });
  }

  final observations = <Map<String, dynamic>>[];
  for (final o in ws.observations) {
    addOcc(o);
    observations.add(findingById[o.id]!);
  }

  // Coverage rows for all selected rule outcomes.
  final coverage = <Map<String, dynamic>>[
    for (final o in r.outcomes)
      {
        'Rule': o.id,
        'Title': (byId[o.id]?['title'] as String?) ?? o.id,
        'Status': o.status,
        'Scope / limitation': o.detail,
        'Findings': o.findings.length.toString(),
      },
  ];

  // Sections tables matching v2.5 lookup expectations (`From|To`, `Module`, `Caller`, etc.).
  final moduleRows = <List<String>>[
    ['Module', 'Dart files'],
    for (final raw in listOf(facts['modules']))
      if (raw is Map) [_str(raw['name'], ''), _numStr(raw['dartFiles'])],
  ];
  final moduleEdges = <List<String>>[
    ['From', 'To', 'Distinct file pairs'],
    for (final raw in listOf(facts['moduleEdges']))
      if (raw is Map)
        [_str(raw['from'], ''), _str(raw['to'], ''), _numStr(raw['filePairs'])],
  ];
  final fileEdges = <List<String>>[
    ['From', 'To'],
    for (final raw in listOf(facts['localFileEdges']))
      if (raw is Map) [_str(raw['from'], ''), _str(raw['to'], '')],
  ];
  final callRows = <List<String>>[
    ['Caller', 'Target', 'Site'],
    for (final raw in listOf(sem['sampleCalls']).take(250))
      if (raw is Map)
        [
          _str(raw['caller'], ''),
          _str(raw['target'], ''),
          _str(raw['site'], ''),
        ],
  ];
  final inheritRows = <List<String>>[
    ['Subtype', 'Supertype'],
    for (final raw in listOf(sem['inheritance']).take(200))
      if (raw is Map) [_str(raw['subtype'], ''), _str(raw['supertype'], '')],
  ];

  List<List<String>> ruleTableFor(List<String> tags) {
    final rows = <List<String>>[
      ['Rule', 'Status', 'Scope / limitation', 'Findings'],
    ];
    for (final o in r.outcomes) {
      if (tags.isEmpty || tagsFor(o.id).any(tags.contains)) {
        rows.add([o.id, o.status, o.detail, o.findings.length.toString()]);
      }
    }
    return rows;
  }

  final pkgRefs = <List<String>>[
    ['Package', 'Referencing files'],
    for (final e in objectOf(sem['packageReferences']).entries)
      [
        e.key,
        (e.value is List ? (e.value as List).length : e.value).toString(),
      ],
  ];

  final featureFolders = listOf(ctx['featureFolders'])
      .whereType<String>()
      .toList();
  final layerFolders = listOf(ctx['layerFolders']).whereType<String>().toList();
  final knownStatePackages = listOf(ctx['statePackages'])
      .whereType<String>()
      .toList();
  final layoutCandidate = _str(
    ctx['layoutCandidate'],
    featureFolders.isNotEmpty
        ? 'feature-first folder candidate'
        : layerFolders.isNotEmpty
        ? 'layer-first folder candidate'
        : 'standard Dart package layout',
  );

  final archProps = <List<String>>[
    ['Property', 'Observed value'],
    ['projectType', _str(env['projectType'], 'Dart')],
    ['layoutCandidate', layoutCandidate],
    ['featureFolders', jsonEncode(featureFolders)],
    ['layerFolders', jsonEncode(layerFolders)],
    ['sourceInventoryComplete', _str(facts['inventoryComplete'], 'true')],
    [
      'relationshipType',
      _str(facts['relationshipLimit'], 'literal import/export'),
    ],
    ['knownStatePackages', jsonEncode(knownStatePackages)],
    ['partLibrariesPresent', _str(ctx['partLibrariesPresent'], 'false')],
    ['sourceSnapshot', r.snapshot],
    ['semanticRelationshipStatus', _str(sem['status'], 'not_assessed')],
  ];

  final comp = view.comparison;
  final historyProps = <List<String>>[
    ['Property', 'Observed value'],
    for (final e in comp.entries) [e.key, _str(e.value, '')],
  ];

  final pkgPrimaryTable = <List<String>>[
    [
      'Package',
      'Relationship',
      'Locked version',
      'Source',
      'Import files',
      'Usage note',
    ],
    for (final p in packages)
      [
        p['Package'].toString(),
        p['Relationship'].toString(),
        p['Locked version'].toString(),
        p['Source'].toString(),
        p['Import files'].toString(),
        p['Usage note'].toString(),
      ],
  ];

  final sectionsMap = <String, List<List<List<String>>>>{
    'architecture': [
      archProps,
      moduleEdges,
      moduleRows,
      fileEdges,
      callRows,
      inheritRows,
      ruleTableFor(['architecture']),
    ],
    'packages': [
      pkgPrimaryTable,
      pkgRefs,
      ruleTableFor(['packages', 'plugins']),
    ],
    'security': [
      ruleTableFor(['security']),
    ],
    'history': [
      [
        ['Rule', 'Path', 'New', 'No longer observed', 'Unchanged'],
      ],
      historyProps,
    ],
    for (final s in sections)
      if (s.tags.isNotEmpty &&
          s.id != 'architecture' &&
          s.id != 'packages' &&
          s.id != 'security')
        s.id: [ruleTableFor(s.tags)],
  };

  final rawIntel = objectOf(facts['intelligence']);
  final sdkYaml = objectOf(rawIntel['sdkAndYaml']);
  final apiServices = objectOf(rawIntel['apiServices']);
  final dbStorage = objectOf(rawIntel['databaseStorage']);
  final gitInfo = objectOf(rawIntel['git']);
  final ciCdInfo = objectOf(rawIntel['ciCd']);
  final intelligence = rawIntel.isEmpty
      ? const <String, dynamic>{}
      : {
          ...rawIntel,
          'yaml': {
            'version': sdkYaml['appVersion'],
            'description': sdkYaml['description'],
            'dependencyOverrides': sdkYaml['dependencyOverrides'] ?? const [],
            'assets': sdkYaml['declaredAssets'] ?? const [],
            'fonts': sdkYaml['declaredFontFamilies'] ?? const [],
            'analysisOptionsPresent': listOf(sdkYaml['yamlFilesPresent'])
                .contains('analysis_options.yaml'),
            'buildYamlPresent': listOf(sdkYaml['yamlFilesPresent'])
                .contains('build.yaml'),
            'l10nYamlPresent': listOf(sdkYaml['yamlFilesPresent'])
                .contains('l10n.yaml'),
            'refinoYamlPresent': listOf(sdkYaml['yamlFilesPresent'])
                .contains('refino.yaml'),
          },
          'sdk': {
            'flutterVersion': sdkYaml['flutterVersion'],
            'androidMinSdk': sdkYaml['androidMinSdk'],
            'iosDeploymentTarget': sdkYaml['iosDeploymentTarget'],
          },
          'api': {
            'httpClients': apiServices['httpClients'] ?? const [],
            'endpoints': [
              for (final ep in listOf(apiServices['endpointCandidates']))
                {
                  'method': 'HTTP',
                  'endpoint': ep.toString(),
                  'path': '',
                  'line': '',
                },
            ],
            'signals': apiServices['signals'] ?? const [],
          },
          'database': dbStorage,
          'git': {
            ...gitInfo,
            'repositoryPresent':
                gitInfo['available'] == true ||
                gitInfo['present'] == true ||
                gitInfo['repositoryPresent'] == true,
            'headCommit': gitInfo['headShort'] ?? gitInfo['headCommit'],
            'ciWorkflows': [
              for (final w in listOf(ciCdInfo['workflows']))
                if (w is Map && w['path'] is String)
                  w['path']
                else if (w is String)
                  w,
            ],
          },
        };
  final widgetTree = objectOf(facts['widgetTree']);
  final engineRuntime = objectOf(facts['engineRuntime']);
  final labs = objectOf(facts['labs']);

  return {
    'schema': workspaceAuditSchemaVersion,
    'productionMode': true,
    'source': 'Refino $version live static audit (${r.scope})',
    'refinoVersion': version,
    'environment': {
      'project': r.project,
      'scope': r.scope,
      'hostDartSdk': r.sdk,
      'snapshot': r.snapshot,
      'createdUtc': r.created.toUtc().toIso8601String(),
      'projectType': _str(env['projectType'], 'Dart'),
      'dartSdkConstraint': _str(env['dartSdkConstraint']),
      'flutterSdkConstraint': _str(env['flutterSdkConstraint']),
      'androidDirectory': _str(env['androidDirectory'], 'false'),
      'iosDirectory': _str(env['iosDirectory'], 'false'),
      'webDirectory': _str(env['webDirectory'], 'false'),
      'windowsDirectory': _str(env['windowsDirectory'], 'false'),
      'linuxDirectory': _str(env['linuxDirectory'], 'false'),
      'macosDirectory': _str(env['macosDirectory'], 'false'),
      'packageConfigPresent': _str(env['packageConfigPresent'], 'false'),
    },
    'inventory': {
      'dartFiles': _numStr(inv['dartFiles'], r.sourceCount.toString()),
      'physicalDartLines': _numStr(inv['physicalDartLines']),
      'parsedHandwrittenFiles': _numStr(inv['parsedHandwrittenFiles']),
      'generatedNameCandidates': _numStr(inv['generatedNameCandidates']),
      'parseFailedFiles': _numStr(inv['parseFailedFiles']),
      'directories': _numStr(inv['directories']),
      'classes': _numStr(inv['classes']),
      'methods': _numStr(inv['methods']),
      'functionDeclarations': _numStr(inv['functionDeclarations']),
      'directWidgetSubclassCandidates': _numStr(
        inv['directWidgetSubclassCandidates'],
      ),
      'testDartFiles': _numStr(inv['testDartFiles']),
      'declaredDirectPackages': _numStr(inv['declaredDirectPackages']),
      'declaredDevPackages': _numStr(inv['declaredDevPackages']),
      'lockfilePackages': _numStr(inv['lockfilePackages']),
    },
    'semantic': {
      'status': _str(sem['status'], 'not_assessed'),
      'detail': _str(
        sem['detail'],
        'Semantic analysis not run for this scope.',
      ),
      'resolvedUnits': _numStr(sem['resolvedUnits']),
      'localSymbols': _numStr(sem['localSymbols']),
      'localReferenceSites': _numStr(sem['localReferenceSites']),
      'unresolvedIdentifierSites': _numStr(sem['unresolvedIdentifierSites']),
      'typedIdentifierSites': _numStr(sem['typedIdentifierSites']),
      'widgetSubtypeCandidates': _numStr(sem['widgetSubtypeCandidates']),
      'staticCallSites': _numStr(sem['staticCallSites']),
      'inheritanceRelations': _numStr(sem['inheritanceRelations']),
      'truncated': _str(sem['truncated'], 'false'),
      'semanticFindingCount': _numStr(sem['semanticFindingCount']),
      'extendedStatus': _str(
        ext['extendedStatus'],
        _str(sem['status'], 'not_assessed'),
      ),
      'flowFunctions': _numStr(ext['flowFunctions']),
      'modeledFlowPaths': _numStr(ext['modeledFlowPaths']),
      'flowEdgeRecords': _numStr(ext['flowEdgeRecords']),
      'incompleteFlowFunctions': _numStr(ext['incompleteFlowFunctions']),
      'unreachableStatementCandidates': _numStr(
        ext['unreachableStatementCandidates'],
      ),
      'ownershipEscapeReviews': _numStr(ext['ownershipEscapeReviews']),
      'virtualDispatchSites': _numStr(ext['virtualDispatchSites']),
      'stateMutationOwners': _numStr(ext['stateMutationOwners']),
      'limitations': _str(
        sem['limitations'],
        'Static and local relationships only; no whole-program runtime proof.',
      ),
    },
    'architecture': {
      'projectType': _str(env['projectType'], 'Dart'),
      'layoutCandidate': layoutCandidate,
      'featureFolders': jsonEncode(featureFolders),
      'layerFolders': jsonEncode(layerFolders),
      'sourceInventoryComplete': _str(facts['inventoryComplete'], 'true'),
      'relationshipType': _str(
        facts['relationshipLimit'],
        'literal import/export',
      ),
      'knownStatePackages': jsonEncode(knownStatePackages),
      'partLibrariesPresent': _str(ctx['partLibrariesPresent'], 'false'),
      'sourceSnapshot': r.snapshot,
      'semanticRelationshipStatus': _str(sem['status'], 'not_assessed'),
    },
    'roles': roles,
    'paths': paths,
    'packages': packages,
    'findings': findings,
    'originalRecommendations': originalRecommendations,
    'tasks': tasks,
    'observations': observations,
    'coverage': coverage,
    'coverageCounts': {
      'evaluated': statusCounts['evaluated'] ?? 0,
      'partial': statusCounts['partial'] ?? 0,
      'not_assessed': statusCounts['not_assessed'] ?? 0,
      'not_applicable': statusCounts['not_applicable'] ?? 0,
      'error': statusCounts['error'] ?? 0,
    },
    'conformance': conformance,
    'sections': sectionsMap,
    'sourceHashes': {
      'snapshot': r.snapshot,
      'comparisonPolicy': _str(facts['comparisonPolicy'], ''),
    },
    'requestedDomains': listOf(facts['requestedDomains']),
    'visibleSections': [
      for (final s in view.visibleSections) {'id': s.id, 'title': s.title},
    ],
    'suppressedFindings': [for (final sf in r.suppressedFindings) sf.toJson()],
    'comparison': comp,
    'relocations': view.relocations,
    if (intelligence.isNotEmpty) 'intelligence': intelligence,
    if (widgetTree.isNotEmpty) 'widgetTree': widgetTree,
    if (engineRuntime.isNotEmpty) 'engineRuntime': engineRuntime,
    if (labs.isNotEmpty) 'labs': labs,
  };
}

/// Build or reuse the live `resolution-data` JSON payload consumed by v2.5.
Map<String, dynamic> buildV25ResolutionPayload(
  AuditReport r,
  ReportView view,
  Map<String, dynamic> auditPayload,
) {
  final precomputed = objectOf(r.reportFacts['resolutions']);
  if (precomputed['schema'] == resolutionSchemaVersion &&
      precomputed['records'] is List) {
    return precomputed;
  }
  return buildLiveResolutionBundle(auditPayload);
}
