import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:xml/xml.dart';
import 'package:yaml/yaml.dart';

import 'catalog.dart';
import 'diagnostics.dart';
import 'discovery.dart';
import 'model.dart';
import 'native_analyzer.dart';
import 'semantic/semantic_engine.dart';

part 'extended_static.dart';
part 'extended_evidence.dart';

// Implemented is not synonymous with verified. These IDs have executable
// bounded checks; partial IDs explicitly do not satisfy the whole catalog contract.
const implementedIds = {
  ...extendedStaticIds,
  ...extendedEvidenceIds,
  'D01-01',
  'D01-02',
  'D03-01',
  'D03-02',
  'D05-01',
  'D05-02',
  'D09-01',
  'D09-02',
  'D10-01',
  'D10-02',
  'F01-01',
  'F03-01',
  'F03-03',
  'F09-01',
  'F10-01',
  'A01-01',
  'A01-03',
  'A04-01',
  'A04-02',
  'A05-01',
  'A05-02',
  'A06-01',
  'A07-01',
  'A07-02',
  'A08-01',
  'A09-01',
  'E01-01',
  'E01-03',
  'E02-01',
  'E07-01',
  'E08-01',
  'Q01-01',
  'Q04-01',
  'Q06-01',
  'Q08-01',
  'Q09-01',
  'Q10-01',
  'P02-01',
  'P05-01',
  'P06-03',
  'P10-02',
};
const diagnosticIds = {
  'D01-01',
  'D01-02',
  'D03-01',
  'D03-02',
  'D05-01',
  'D05-02',
  'D09-02',
  'F01-01',
  'F09-01',
  'A08-01',
};
const flutterIds = {
  'F01-01',
  'F03-01',
  'F03-03',
  'F09-01',
  'F10-01',
  'Q01-01',
  'Q04-01',
  'E07-01',
  'E08-01',
};
const partialIds = {
  ...extendedStaticIds,
  ...extendedEvidenceIds,
  'D01-01',
  'D01-02',
  'D03-01',
  'D03-02',
  'D05-01',
  'D05-02',
  'D09-02',
  'D10-02',
  'F01-01',
  'F03-01',
  'F03-03',
  'F09-01',
  'F10-01',
  'A01-01',
  'A01-03',
  'A04-01',
  'A04-02',
  'A05-01',
  'A06-01',
  'A07-01',
  'A07-02',
  'A08-01',
  'A09-01',
  'E01-01',
  'E02-01',
  'E07-01',
  'E08-01',
  'Q01-01',
  'Q04-01',
  'Q06-01',
  'Q08-01',
  'Q09-01',
  'P02-01',
  'P05-01',
  'P06-03',
};

class Evaluation {
  final Snapshot s;
  final Set<String> selected;
  final SemanticScan? semantics;
  final Map<String, List<Finding>> _findings = {};
  final Map<String, String> _statuses = {}, _details = {};
  final Set<String> _dedup = {};
  int _total = 0;
  bool _semanticEmission = false;
  Evaluation(this.s, this.selected, {this.semantics});
  bool wants(String id) => selected.contains(id);
  void set(String id, String status, String detail) {
    if (wants(id)) {
      _statuses[id] = status;
      _details[id] = detail;
    }
  }

  void emit(
    String id,
    String path,
    String evidence, {
    SourceUnit? source,
    int? offset,
    String? kind,
    String? severity,
    String? recommendation,
    int? line,
    int? column,
  }) {
    if (!wants(id)) return;
    // Suppress superseded syntax heuristics only for indexed units. All
    // unresolved units retain legacy checks. Semantic issues bypass this gate.
    if (source != null &&
        semantics?.replaces(id, path) == true &&
        !_semanticEmission)
      return;
    final key = '$id:$path:${offset ?? line ?? 0}:${column ?? 0}:$evidence';
    if (!_dedup.add(key)) return;
    final list = _findings.putIfAbsent(id, () => []);
    if (list.length >= 1000 || _total >= 5000) {
      set(
        id,
        'partial',
        'Finding cap reached (1000 per rule, 5000 total); output truncated.',
      );
      return;
    }
    _total++;
    final k = kind ?? (byId[id]?['classification'] as String? ?? 'candidate');
    final sev = severity ?? (k == 'observation' ? 'info' : 'medium');
    list.add(
      Finding(
        id,
        path,
        evidence,
        recommendation ??
            (byId[id]?['recommendation'] as String? ??
                'Review evidence and validate.'),
        k,
        sev,
        line:
            line ??
            (source != null && offset != null ? source.line(offset) : null),
        column:
            column ??
            (source != null && offset != null ? source.column(offset) : null),
      ),
    );
  }

  void run(
    String id,
    String detail,
    void Function() action, {
    bool applicable = true,
    bool partial = false,
  }) {
    if (!wants(id)) return;
    if (!applicable) {
      set(id, 'not_applicable', detail);
      return;
    }
    set(
      id,
      partial || partialIds.contains(id) || !s.complete
          ? 'partial'
          : 'evaluated',
      detail,
    );
    try {
      action();
    } catch (_) {
      set(id, 'error', 'Collector/rule failed; no pass inferred.');
    }
  }

  List<RuleOutcome> finish() {
    final suppressions = _parseSuppressions(s.policy['suppressions']);
    return [
      for (final id in (selected.toList()..sort()))
        () {
          final rawFindings = _findings[id] ?? const <Finding>[];
          final active = <Finding>[];
          final suppressed = <SuppressedFinding>[];
          for (final f in rawFindings) {
            final match = _matchSuppression(suppressions, f);
            if (match != null) {
              suppressed.add(
                SuppressedFinding(
                  f,
                  reason: match.reason,
                  owner: match.owner,
                  expiresUtc: match.expiresUtc,
                ),
              );
            } else {
              active.add(f);
            }
          }
          return RuleOutcome(
            id,
            _statuses[id] ?? 'not_assessed',
            _details[id] ??
                (implementedIds.contains(id)
                    ? 'Prerequisite evidence unavailable.'
                    : 'Specified in catalog; executable rule not implemented in this alpha.'),
            active,
            suppressed,
          );
        }(),
    ];
  }
}

class _SuppressionRule {
  final String ruleId, reason, owner;
  final String? path, expiresUtc;
  const _SuppressionRule({
    required this.ruleId,
    required this.reason,
    required this.owner,
    this.path,
    this.expiresUtc,
  });
}

List<_SuppressionRule> _parseSuppressions(dynamic raw) {
  if (raw is! List) return const [];
  final now = DateTime.now().toUtc();
  final out = <_SuppressionRule>[];
  for (final item in raw) {
    final m = mapOf(item);
    final ruleId = m['ruleId'], reason = m['reason'], owner = m['owner'];
    final path = m['path'], expires = m['expiresUtc'];
    if (ruleId is! String ||
        ruleId.trim().isEmpty ||
        reason is! String ||
        reason.trim().isEmpty ||
        owner is! String ||
        owner.trim().isEmpty) {
      continue;
    }
    if (expires is String && expires.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(expires);
      if (parsed == null || parsed.toUtc().isBefore(now)) continue;
    }
    out.add(
      _SuppressionRule(
        ruleId: ruleId.trim(),
        reason: reason.trim(),
        owner: owner.trim(),
        path: path is String && path.trim().isNotEmpty
            ? slash(path.trim())
            : null,
        expiresUtc: expires is String && expires.trim().isNotEmpty
            ? expires.trim()
            : null,
      ),
    );
  }
  return out;
}

_SuppressionRule? _matchSuppression(List<_SuppressionRule> rules, Finding f) {
  for (final r in rules) {
    if (r.ruleId != f.rule) continue;
    if (r.path != null) {
      final pattern = r.path!;
      if (pattern.endsWith('/')) {
        if (!f.path.startsWith(pattern)) continue;
      } else if (f.path != pattern) {
        continue;
      }
    }
    return r;
  }
  return null;
}

Future<List<RuleOutcome>> evaluate(
  Snapshot s,
  Set<String> selected, {
  bool allowExecution = false,
  bool skipDiagnostics = false,
  Map<String, List<Map<String, dynamic>>> collectedEvidence = const {},
  SemanticScan? semanticScan,
}) async {
  final sem =
      semanticScan ??
      await scanSemantics(
        s,
        enabled: !skipDiagnostics && selected.any(semanticIds.contains),
      );
  final e = Evaluation(s, selected, semantics: sem);
  if (selected.any(diagnosticIds.contains)) {
    final d = skipDiagnostics
        ? const DiagnosticScan(
            [],
            'Diagnostics explicitly skipped.',
            false,
            false,
          )
        : allowExecution
        ? await officialDiagnostics(s)
        : sem.embeddedDiagnostics ?? await embeddedDiagnostics(s);
    for (final id in diagnosticIds.where(selected.contains)) {
      if (flutterIds.contains(id) && !s.flutter) {
        e.set(id, 'not_applicable', 'Flutter dependency not detected.');
        continue;
      }
      e.set(
        id,
        skipDiagnostics || !s.packageConfigPresent ? 'not_assessed' : 'partial',
        '${d.detail} Absence of an enabled lint is not a pass.',
      );
    }
    for (final f in d.facts) {
      final id = diagnosticRule(f.code);
      final target = id != null && selected.contains(id) ? id : 'D01-01';
      if (!selected.contains(target) ||
          flutterIds.contains(target) && !s.flutter)
        continue;
      if (target == 'D01-01' && f.severity == 'info') continue;
      e.emit(
        target,
        f.path,
        'Analyzer diagnostic ${f.code}; severity ${f.severity}.',
        line: f.line,
        column: f.column,
        kind: f.official ? 'confirmed' : 'candidate',
        severity: f.severity == 'error'
            ? 'high'
            : f.severity == 'warning'
            ? 'medium'
            : 'low',
        recommendation:
            'Review analyzer diagnostic ${f.code} at this location; rerun host SDK analysis after correction.',
      );
    }
  }
  languageEngine(e);
  structureEngine(e);
  ecosystemEngine(e);
  flutterEngine(e);
  qualityEngine(e);
  productionEngine(e);
  extendedStatic(e);
  extendedEvidence(e, collected: collectedEvidence);
  if (sem.resolvedPaths.isNotEmpty) {
    final units = {for (final u in s.units) u.path: u};
    e._semanticEmission = true;
    for (final issue in sem.issues) {
      if (!selected.contains(issue.rule) ||
          e._statuses[issue.rule] == 'not_applicable')
        continue;
      final unit = units[issue.path];
      if (unit == null && issue.path != 'pubspec.yaml') continue;
      // Keep distinct semantic evidence; deduplicate against an existing
      // finding at the identical rule/location (e.g. analyzer lint).
      final line = unit?.line(issue.offset), col = unit?.column(issue.offset);
      final prior = e._findings[issue.rule];
      if (prior != null) {
        final at = prior.indexWhere(
          (f) => f.path == issue.path && f.line == line && f.column == col,
        );
        if (at >= 0) {
          if (prior[at].kind == 'confirmed') continue;
          prior.removeAt(at);
          e._total--;
        }
      }

      e.emit(
        issue.rule,
        issue.path,
        issue.evidence,
        source: unit,
        offset: unit == null ? null : issue.offset,
        kind: 'candidate',
        severity: 'medium',
        recommendation: issue.recommendation,
      );
    }
    e._semanticEmission = false;
    for (final id in semanticIds.where(selected.contains)) {
      final eng = mapOf(s.policy['engineering']);
      bool hasPolicy(String key) {
        final v = eng[key] ?? s.policy[key];
        return v is List && v.whereType<String>().isNotEmpty;
      }

      final semanticOptIn =
          (id == 'Q07-01' &&
              hasPolicy('semantic_taint_sources') &&
              hasPolicy('semantic_taint_sinks')) ||
          (id == 'A03-01' && hasPolicy('semantic_persistence_calls')) ||
          (id == 'A10-02' && hasPolicy('semantic_business_calls'));
      if (e._statuses[id] == 'error' ||
          e._statuses[id] == 'not_applicable' ||
          (e._statuses[id] == 'not_assessed' &&
              !semanticOptIn &&
              !sem.issues.any((x) => x.rule == id)))
        continue;
      e.set(
        id,
        'partial',
        '${e._details[id] ?? "Bounded semantic check."} ${sem.detail} ${sem.truncated ? "Index cap reached; legacy syntax checks retained." : "Resolved units use bounded semantic routes where supported; other units retain syntax checks."} No all-path proof.',
      );
    }
  }
  return e.finish();
}

String? diagnosticRule(String code) {
  if (code.contains('deprecated_member_use')) return 'D01-02';
  if (code == 'hash_and_equals') return 'D03-01';
  if (code == 'must_be_immutable') return 'D03-02';
  if (code == 'unawaited_futures') return 'D05-01';
  if (code == 'use_build_context_synchronously') return 'D05-02';
  if ({
    'camel_case_types',
    'non_constant_identifier_names',
    'constant_identifier_names',
    'library_prefixes',
  }.contains(code))
    return 'D09-02';
  if (code == 'must_call_super') return 'F01-01';
  if (code == 'prefer_const_constructors') return 'F09-01';
  if (code == 'unused_element') return 'A08-01';
  return null;
}

const _snakePattern = r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)*$';
void languageEngine(Evaluation e) {
  final s = e.s;
  e.run('D09-01', 'Handwritten Dart basenames; generated suffixes excluded. Default lower_case_with_underscores.', () {
    for (final u in s.units.where((u) => u.handwritten)) {
      final base = p.basenameWithoutExtension(u.path);
      if (!RegExp(_snakePattern).hasMatch(base)) {
        final proposed = snake(base).replaceAll(RegExp(r'[^a-z0-9_]+'), '_');
        e.emit(
          'D09-01',
          u.path,
          'Filename does not match lower_case_with_underscores.',
          line: 1,
          kind: 'confirmed',
          severity: 'low',
          recommendation:
              'Review rename to $proposed.dart; update imports, exports, parts and references; check collisions and rerun analyzer.',
        );
      }
    }
  });
  final constraint = mapOf(s.manifest['environment'])['sdk'];
  if (constraint is! String) {
    e.set('D10-01', 'not_assessed', 'No valid SDK constraint supplied.');
  } else {
    e.run(
      'D10-01',
      'Actual Dart runtime compared to declared SDK constraint.',
      () {
        final actual = Version.parse(Platform.version.split(' ').first);
        final range = VersionConstraint.parse(constraint);
        if (!range.allows(actual))
          e.emit(
            'D10-01',
            'pubspec.yaml',
            'Running Dart SDK is outside the declared SDK constraint.',
            kind: 'confirmed',
            severity: 'high',
          );
      },
    );
  }
  if (!s.packageConfigPresent ||
      s.manifest.containsKey('workspace') ||
      s.manifest['resolution'] == 'workspace') {
    e.set(
      'D10-02',
      'not_assessed',
      'No supported local package resolution context.',
    );
  } else {
    e.run('D10-02', 'Local package_config inventory only; staleness not proven.', () {
      for (final name in {...s.deps.keys, ...s.devDeps.keys}) {
        if (!s.packageNames.contains(name))
          e.emit(
            'D10-02',
            'pubspec.yaml',
            'Declared dependency $name is absent from local package configuration.',
            kind: 'candidate',
            severity: 'medium',
            recommendation: 'Run an approved pub get and review resolution before concluding that the dependency is missing.',
          );
      }
    });
  }
}

class ImportEdge {
  final SourceUnit source;
  final String uri;
  final int offset;
  const ImportEdge(this.source, this.uri, this.offset);
}

List<ImportEdge> importEdges(Snapshot s) {
  final edges = <ImportEdge>[];
  for (final u in s.units.where((u) => u.parseOk)) {
    for (final d in u.unit.directives) {
      if (d is ImportDirective) {
        final uri = d.uri.stringValue;
        if (uri != null) edges.add(ImportEdge(u, uri, d.offset));
        for (final c in d.configurations) {
          final v = c.uri.stringValue;
          if (v != null) edges.add(ImportEdge(u, v, c.offset));
        }
      }
      if (d is ExportDirective) {
        final uri = d.uri.stringValue;
        if (uri != null) edges.add(ImportEdge(u, uri, d.offset));
        for (final c in d.configurations) {
          final v = c.uri.stringValue;
          if (v != null) edges.add(ImportEdge(u, v, c.offset));
        }
      }
    }
  }
  return edges;
}

String? packageOf(String uri) {
  final m = RegExp(r'^package:([a-z][a-z0-9_]*)/').firstMatch(uri);
  return m?.group(1);
}

String? localTarget(Snapshot s, ImportEdge edge) {
  final u = Uri.tryParse(edge.uri);
  if (u == null || u.hasQuery || u.hasFragment) return null;
  String raw;
  if (u.scheme == 'package') {
    if (packageOf(edge.uri) != s.name) return null;
    raw = 'lib/${u.pathSegments.skip(1).join('/')}';
  } else if (!u.hasScheme && !u.hasAuthority && !u.path.startsWith('/')) {
    raw = p.posix.normalize(
      p.posix.join(p.posix.dirname(edge.source.path), u.path),
    );
  } else {
    return null;
  }
  if (raw.startsWith('../') || !s.files.containsKey(raw)) return null;
  return raw;
}

String? primaryClass(SourceUnit u) {
  final declarations = u.unit.declarations;
  final classes = declarations
      .whereType<ClassDeclaration>()
      .where((c) => !className(c).startsWith('_'))
      .toList();
  if (classes.length != 1 ||
      declarations.any(
        (d) =>
            d is FunctionDeclaration ||
            d is EnumDeclaration ||
            d is ExtensionDeclaration ||
            d is MixinDeclaration ||
            d is TopLevelVariableDeclaration ||
            d is TypeAlias,
      ))
    return null;
  if (u.unit.directives.any(
    (d) => d is PartOfDirective || d is PartDirective || d is ExportDirective,
  ))
    return null;
  return className(classes.single);
}

String? roleFor(String name) {
  final n = name.toLowerCase();
  for (final role in [
    'repository',
    'controller',
    'validator',
    'formatter',
    'service',
    'screen',
    'widget',
    'model',
    'provider',
    'bloc',
    'cubit',
    'viewmodel',
  ]) {
    if (n.endsWith(role)) return role;
  }
  return null;
}

int? policyInt(Snapshot s, String key) {
  final v = mapOf(s.policy['thresholds'])[key];
  return v is int && v > 0 ? v : null;
}

void structureEngine(Evaluation e) {
  final s = e.s, edges = importEdges(e.s);
  e.run('A04-01', 'Single public class; syntactic filename candidate only; no refactoring performed.', () {
    for (final u in s.source.where((u) => u.production)) {
      final name = primaryClass(u);
      if (name == null) continue;
      final expected = snake(name), base = p.basenameWithoutExtension(u.path);
      if (base != expected &&
          !base.endsWith('_test') &&
          !base.startsWith('${expected}_'))
        e.emit(
          'A04-01',
          u.path,
          'One primary public class ($name) has a different basename.',
          source: u,
          offset: 0,
          kind: 'candidate',
          severity: 'low',
          recommendation:
              'Consider ${p.posix.join(p.posix.dirname(u.path), '$expected.dart')} if consistent with existing module conventions. Review references and filename collisions before moving.',
        );
    }
  });
  e.run('A05-01', 'Generic names and single primary class, not aggregators or multi-role utilities.', () {
    for (final u in s.source) {
      if (!{
        'common',
        'utils',
        'utility',
        'helper',
        'helpers',
        'misc',
        'data',
        'manager',
      }.contains(p.basenameWithoutExtension(u.path)))
        continue;
      final name = primaryClass(u);
      if (name != null && roleFor(name) != null)
        e.emit(
          'A05-01',
          u.path,
          'Generic basename; class name indicates ${roleFor(name)} responsibility.',
          kind: 'candidate',
          severity: 'low',
          recommendation:
              'Consider ${snake(name)}.dart; verify the class responsibility and existing conventions.',
        );
    }
  });
  e.run('A04-02', 'Role inferred from class suffix; suggest only when a matching sibling folder exists.', () {
    for (final u in s.source.where((u) => u.production)) {
      final name = primaryClass(u);
      final role = name == null ? null : roleFor(name);
      if (role == null) continue;
      final parts = u.path.split('/');
      if (parts.length < 3) continue;
      final folder = parts[parts.length - 2],
          expected = role == 'repository' ? 'repositories' : '${role}s';
      if (folder == expected || folder == role) continue;
      if (!{
        'widgets',
        'screens',
        'services',
        'repositories',
        'controllers',
        'models',
        'validators',
        'formatters',
        'providers',
        'blocs',
        'cubits',
        'viewmodels',
      }.contains(folder))
        continue;
      final dest = p.posix.join(
        p.posix.dirname(p.posix.dirname(u.path)),
        expected,
      );
      if (s.directories.contains(dest))
        e.emit(
          'A04-02',
          u.path,
          'Class suffix suggests $role; current folder is $folder and sibling $expected exists.',
          kind: 'candidate',
          severity: 'low',
          recommendation:
              'Review whether ${p.posix.join(dest, p.basename(u.path))} better fits the existing module. Do not move solely on this heuristic.',
        );
    }
  });
  if (s.policy['snake_case_folders'] != true) {
    e.set(
      'A05-02',
      'not_assessed',
      'Enable explicit snake_case_folders policy to evaluate folder casing.',
    );
  } else {
    e.run(
      'A05-02',
      'Explicit policy for lib/ and test/ folder components.',
      () {
        for (final d in s.directories.where(
          (d) => d.startsWith('lib/') || d.startsWith('test/'),
        )) {
          if (!RegExp(_snakePattern).hasMatch(p.basename(d)))
            e.emit(
              'A05-02',
              d,
              'Folder violates configured snake_case policy.',
              kind: 'confirmed',
              severity: 'low',
            );
        }
      },
    );
  }
  // Build a literal import/export graph. Conditional branches are unioned, so
  // cycle findings are observations rather than proven runtime cycles.
  final graph = <String, Set<String>>{};
  for (final edge in edges) {
    final t = localTarget(s, edge);
    if (t != null) graph.putIfAbsent(edge.source.path, () => {}).add(t);
  }
  e.run('A01-03', 'Literal local import/export graph; conditional imports unioned; parts not graph edges.', () {
    for (final cycle in stronglyConnected(graph)) {
      if (cycle.length > 1 ||
          graph[cycle.single]?.contains(cycle.single) == true)
        e.emit(
          'A01-03',
          cycle.first,
          'Potential library cycle involving ${cycle.length} file(s): ${cycle.take(8).join(', ')}.',
          kind: 'observation',
          severity: 'info',
        );
    }
  });
  final boundaries = s.policy['forbidden_imports'];
  if (boundaries is! List) {
    e.set(
      'A01-01',
      'not_assessed',
      'No explicit forbidden_imports prefix policy configured.',
    );
  } else {
    e.run('A01-01', 'Configured path prefix boundaries and literal local edges; not semantic call graph.', () {
      for (final edge in edges) {
        final t = localTarget(s, edge);
        if (t == null) continue;
        for (final entry in boundaries) {
          final m = mapOf(entry), from = m['from'], to = m['to'];
          if (from is String &&
              to is String &&
              edge.source.path.startsWith(from) &&
              t.startsWith(to))
            e.emit(
              'A01-01',
              edge.source.path,
              'Configured import boundary crossed: $from -> $to.',
              source: edge.source,
              offset: edge.offset,
              kind: 'candidate',
              severity: 'medium',
            );
        }
      }
    });
  }
  final depBudget = policyInt(s, 'outgoing_dependencies');
  if (depBudget == null) {
    e.set(
      'A07-02',
      'not_assessed',
      'No outgoing_dependencies threshold configured.',
    );
  } else {
    e.run('A07-02', 'Unique literal import/export URI count, not resolved coupling.', () {
      final count = <String, Set<String>>{};
      for (final edge in edges) {
        if (edge.source.handwritten)
          count.putIfAbsent(edge.source.path, () => {}).add(edge.uri);
      }
      for (final x in count.entries) {
        if (x.value.length > depBudget)
          e.emit(
            'A07-02',
            x.key,
            '${x.value.length} distinct import/export URIs exceeds policy $depBudget.',
            kind: 'candidate',
            severity: 'low',
          );
      }
    });
  }
  e.run('A06-01', 'Multiple role-suffixed public classes in one file; no semantic responsibility proof.', () {
    for (final u in s.source.where((u) => u.production)) {
      final roles = u.unit.declarations
          .whereType<ClassDeclaration>()
          .map((c) => roleFor(className(c)))
          .whereType<String>()
          .toSet();
      if (roles.length >= 3)
        e.emit(
          'A06-01',
          u.path,
          'Multiple named class role groups: ${(roles.toList()..sort()).join(', ')}.',
          kind: 'candidate',
          severity: 'low',
          recommendation: 'Review whether these responsibilities should be separated; preserve cohesive classes and public interfaces.',
        );
    }
  });
  final complexity = policyInt(s, 'cyclomatic_complexity'),
      loc = policyInt(s, 'method_lines');
  for (final id in ['A07-01', 'P10-02']) {
    final budget = id == 'A07-01' ? complexity : loc;
    if (budget == null) {
      e.set(
        id,
        'not_assessed',
        'No explicit ${id == 'A07-01' ? 'cyclomatic_complexity' : 'method_lines'} threshold configured.',
      );
      continue;
    }
    e.run(
      id,
      id == 'A07-01'
          ? 'Metric: 1 + if/for/while/do/catch/conditional and &&/||; no switch or nested function branches.'
          : 'Metric: unique physical lines with body tokens (comments omitted).',
      () {
        for (final u in s.source.where((u) => u.production)) {
          u.unit.accept(
            _FunctionChecks((body) {
              final v = id == 'A07-01'
                  ? branchCount(body)
                  : tokenLines(u, body);
              if (v > budget)
                e.emit(
                  id,
                  u.path,
                  'Measured ${id == 'A07-01' ? 'bounded complexity' : 'body token lines'} $v exceeds configured budget $budget.',
                  source: u,
                  offset: body.offset,
                  kind: 'confirmed',
                  severity: 'low',
                );
            }),
          );
        }
      },
    );
  }
  e.run('A09-01', 'Exact repeated method/function body tokens, minimum 60; hash only; no near-clone claim.', () {
    final buckets = <String, List<({SourceUnit u, int offset})>>{};
    for (final u in s.source.where((u) => u.production)) {
      u.unit.accept(
        _FunctionChecks((body) {
          final tokens = tokenValues(body);
          if (tokens.length < 60) return;
          final key = sha256
              .convert(utf8.encode(jsonEncode(tokens)))
              .toString();
          buckets.putIfAbsent(key, () => []).add((u: u, offset: body.offset));
        }),
      );
    }
    for (final group in buckets.values) {
      if (group.length < 2) continue;
      for (final entry in group.skip(1)) {
        e.emit(
          'A09-01',
          entry.u.path,
          'Exact repeated body tokens; another occurrence at ${group.first.u.path}:${group.first.u.line(group.first.offset)}.',
          source: entry.u,
          offset: entry.offset,
          kind: 'candidate',
          severity: 'low',
        );
      }
    }
  });
}

// Iterative graph traversal avoids recursion overflow on large projects.
List<List<String>> stronglyConnected(Map<String, Set<String>> graph) {
  final nodes = <String>{...graph.keys, ...graph.values.expand((x) => x)};
  final seen = <String>{}, order = <String>[];
  for (final start in nodes) {
    if (!seen.add(start)) continue;
    final stack = <({String node, Iterator<String> it})>[
      (node: start, it: (graph[start] ?? <String>{}).iterator),
    ];
    while (stack.isNotEmpty) {
      final top = stack.last;
      if (top.it.moveNext()) {
        final next = top.it.current;
        if (seen.add(next))
          stack.add((node: next, it: (graph[next] ?? <String>{}).iterator));
      } else {
        order.add(top.node);
        stack.removeLast();
      }
    }
  }
  final rev = <String, Set<String>>{};
  for (final x in graph.entries) {
    for (final target in x.value) {
      rev.putIfAbsent(target, () => {}).add(x.key);
    }
  }
  seen.clear();
  final result = <List<String>>[];
  for (final start in order.reversed) {
    if (!seen.add(start)) continue;
    final comp = <String>[], stack = [start];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      comp.add(node);
      for (final n in rev[node] ?? <String>{}) {
        if (seen.add(n)) stack.add(n);
      }
    }
    result.add(comp..sort());
  }
  return result;
}

class _FunctionChecks extends RecursiveAstVisitor<void> {
  final void Function(FunctionBody) fn;
  _FunctionChecks(this.fn);
  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    fn(n.body);
    super.visitMethodDeclaration(n);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {
    fn(n.functionExpression.body);
    super.visitFunctionDeclaration(n);
  }
}

class _Branches extends RecursiveAstVisitor<void> {
  int count = 1;
  @override
  void visitIfStatement(IfStatement n) {
    count++;
    super.visitIfStatement(n);
  }

  @override
  void visitForStatement(ForStatement n) {
    count++;
    super.visitForStatement(n);
  }

  @override
  void visitWhileStatement(WhileStatement n) {
    count++;
    super.visitWhileStatement(n);
  }

  @override
  void visitDoStatement(DoStatement n) {
    count++;
    super.visitDoStatement(n);
  }

  @override
  void visitCatchClause(CatchClause n) {
    count++;
    super.visitCatchClause(n);
  }

  @override
  void visitConditionalExpression(ConditionalExpression n) {
    count++;
    super.visitConditionalExpression(n);
  }

  @override
  void visitSwitchCase(SwitchCase n) {
    count++;
    super.visitSwitchCase(n);
  }

  @override
  void visitSwitchPatternCase(SwitchPatternCase n) {
    count++;
    super.visitSwitchPatternCase(n);
  }

  @override
  void visitSwitchExpressionCase(SwitchExpressionCase n) {
    count++;
    super.visitSwitchExpressionCase(n);
  }

  @override
  void visitBinaryExpression(BinaryExpression n) {
    if (n.operator.lexeme == '&&' ||
        n.operator.lexeme == '||' ||
        n.operator.lexeme == '??')
      count++;
    super.visitBinaryExpression(n);
  }

  @override
  void visitFunctionExpression(FunctionExpression n) {} // nested function excluded
  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {}
}

int branchCount(FunctionBody body) {
  final v = _Branches();
  body.accept(v);
  return v.count;
}

List<String> tokenValues(AstNode node) {
  final out = <String>[];
  var t = node.beginToken;
  final last = node.endToken;
  while (t.offset <= last.offset) {
    out.add(t.lexeme);
    if (identical(t, last)) break;
    final next = t.next;
    if (next == null || identical(next, t)) break;
    t = next;
  }
  return out;
}

int tokenLines(SourceUnit u, AstNode node) {
  final lines = <int>{};
  var t = node.beginToken;
  final last = node.endToken;
  while (t.offset <= last.offset) {
    lines.add(u.line(t.offset));
    if (identical(t, last)) break;
    final next = t.next;
    if (next == null || identical(next, t)) break;
    t = next;
  }
  return lines.length;
}

void ecosystemEngine(Evaluation e) {
  final s = e.s, edges = importEdges(s);
  e.run('E01-01', 'Production literal imports/exports; package name checked against manifest and local package_config. Unresolved imports are candidates.', () {
    for (final x in edges) {
      if (!x.source.production || !x.source.handwritten) continue;
      final pkg = packageOf(x.uri);
      if (pkg == null || pkg == s.name || s.deps.containsKey(pkg)) continue;
      e.emit(
        'E01-01',
        x.source.path,
        'Production source directly references package $pkg, not declared in dependencies${s.devDeps.containsKey(pkg) ? ' (declared in dev_dependencies)' : ''}.',
        source: x.source,
        offset: x.offset,
        kind: s.packageConfigPresent && s.packageNames.contains(pkg)
            ? 'confirmed'
            : 'candidate',
        severity: 'medium',
        recommendation:
            'Declare $pkg as a direct production dependency if the reference is intentional; otherwise remove or relocate the import. Review compatible constraints, then rerun pub get and analysis.',
      );
    }
  });
  e.run(
    'E01-03',
    'Declared dependency overrides inventoried; no claim they are harmful.',
    () {
      for (final file in ['pubspec.yaml', 'pubspec_overrides.yaml']) {
        final raw = s.files[file];
        if (raw == null) continue;
        final overrides = mapOf(mapOf(loadYaml(raw))['dependency_overrides']);
        for (final name in overrides.keys)
          e.emit(
            'E01-03',
            file,
            'Dependency override declared for $name.',
            kind: 'observation',
            severity: 'info',
          );
      }
    },
  );
  e.run('E02-01', 'Potential unused ordinary direct dependency: no literal import/export reference; generators, plugin/native usage and dynamic usage not proven.', () {
    if (!s.complete || !s.packageConfigPresent) {
      e.set(
        'E02-01',
        'not_assessed',
        'Complete source inventory and package_config required for conservative unused candidates.',
      );
      return;
    }
    final imported = edges
        .map((x) => packageOf(x.uri))
        .whereType<String>()
        .toSet();
    if (e.semantics != null)
      imported.addAll(
        e.semantics!.packageReferences.entries
            .where((x) => x.value.isNotEmpty)
            .map((x) => x.key),
      );
    final excluded = {
      'flutter',
      'flutter_web_plugins',
      'flutter_localizations',
      'refino',
      'build_runner',
      'analyzer',
      'integration_test',
    };
    final review = s.policy['review_unused_packages'];
    if (review is! List) {
      e.set(
        'E02-01',
        'not_assessed',
        'Explicit review_unused_packages list required because plugin, assets, generator and runtime use can be hidden.',
      );
      return;
    }
    for (final name in s.deps.keys) {
      if (excluded.contains(name) ||
          !review.contains(name) ||
          imported.contains(name) ||
          mapOf(s.deps[name]).containsKey('sdk'))
        continue;
      e.emit(
        'E02-01',
        'pubspec.yaml',
        'No literal Dart import/export reference for review-enabled dependency $name.',
        kind: 'candidate',
        severity: 'low',
        recommendation: 'Review generated code, plugin registration, assets, executables and build hooks before considering removal.',
      );
    }
  });
  // Native channel checks require explicit application-owned channel contracts.
  final channels = s.policy['native_channels'];
  if (!s.flutter) {
    e.set('E07-01', 'not_applicable', 'Flutter SDK dependency not detected.');
  } else if (channels is! List) {
    e.set(
      'E07-01',
      'not_assessed',
      'No explicit application-owned native_channels contracts. Plugin and computed channel names cannot be inferred safely.',
    );
  } else {
    e.run('E07-01', 'Configured app-owned channel names and expected methods; literal source tokens only; native dispatch not semantically resolved.', () {
      final native = s.files.entries
          .where(
            (x) => x.key.startsWith('android/') || x.key.startsWith('ios/'),
          )
          .where((x) => RegExp(r'\.(kt|java|swift|m)$').hasMatch(x.key))
          .toList();
      for (final raw in channels) {
        final spec = mapOf(raw),
            channel = spec['channel'],
            platform = spec['platform'],
            methods = spec['methods'];
        if (channel is! String ||
            methods is! List ||
            !{'android', 'ios'}.contains(platform))
          continue;
        final files = native
            .where((x) => x.key.startsWith('$platform/'))
            .toList();
        if (files.isEmpty) {
          e.set(
            'E07-01',
            'partial',
            'Configured native target has no supported source evidence.',
          );
          continue;
        }
        bool literal(String source, String value) =>
            RegExp('(?:"${RegExp.escape(value)}"|\'${RegExp.escape(value)}\')')
                .hasMatch(source);
        final declaring = files
            .where((x) => literal(x.value, channel))
            .toList();
        for (final method in methods.whereType<String>()) {
          if (declaring.any((x) => literal(x.value, method))) continue;
          e.emit(
            'E07-01',
            declaring.isEmpty ? '$platform/' : declaring.first.key,
            'Configured application-owned channel/method contract has no co-located literal native evidence for $platform.',
            kind: 'candidate',
            severity: 'medium',
            recommendation: 'Review channel name, dispatch handler, plugin ownership, computed method names and flavor-specific sources. Validate on the selected device.',
          );
        }
      }
    });
  }
  // Source-level manifest is not a merged release manifest. Only report an
  // explicit user-selected evidence path; no effective-release claim.
  final androidEvidence = s.policy['release_manifest'];
  if (!s.flutter || !s.directories.contains('android'))
    e.set('E08-01', 'not_applicable', 'Android target not inventoried.');
  else if (androidEvidence is! String ||
      !s.files.containsKey(androidEvidence) ||
      !androidEvidence.endsWith('.xml'))
    e.set(
      'E08-01',
      'not_assessed',
      'No explicit in-snapshot release_manifest XML evidence.',
    );
  else {
    e.run(
      'E08-01',
      'User-selected XML evidence; release provenance/freshness not verified.',
      () {
        final doc = XmlDocument.parse(s.files[androidEvidence]!);
        for (final node in doc.findAllElements('application')) {
          if (node.getAttribute(
                'debuggable',
                namespaceUri: 'http://schemas.android.com/apk/res/android',
              ) ==
              'true')
            e.emit(
              'E08-01',
              androidEvidence,
              'Selected manifest contains android:debuggable=true; effective release provenance unverified.',
              kind: 'candidate',
              severity: 'high',
            );
        }
      },
    );
  }
}

void flutterEngine(Evaluation e) {
  final s = e.s;
  if (!s.flutter) {
    for (final id in ['F03-01', 'F03-03', 'F10-01'])
      e.set(id, 'not_applicable', 'Flutter SDK dependency not detected.');
    return;
  }
  final ids = ['F03-01', 'F03-03'];
  for (final id in ids) {
    e.run(id, 'Syntactic Flutter State class and controller patterns; ownership, helper disposal and type identity not proven.', () {
      for (final u in s.source.where((u) => u.production)) {
        if (!u.unit.directives.whereType<ImportDirective>().any(
          (d) => d.uri.stringValue?.startsWith('package:flutter/') == true,
        ))
          continue;
        for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
          if (!RegExp(r'^(?:\w+\.)?State\s*<')
              .hasMatch(c.extendsClause?.superclass.toSource() ?? ''))
            continue;
          if (id == 'F03-01') {
            final dispose = classMembers(c)
                .whereType<MethodDeclaration>()
                .where((m) => m.name.lexeme == 'dispose')
                .toList();
            // Only report missing dispose method; any override may delegate cleanup.
            if (dispose.isNotEmpty) continue;
            for (final field in classMembers(c).whereType<FieldDeclaration>()) {
              if (field.isStatic) continue;
              for (final v in field.fields.variables) {
                final init = v.initializer;
                final type = constructionName(init);
                if (!{
                  'TextEditingController',
                  'FocusNode',
                  'ScrollController',
                  'PageController',
                }.contains(type))
                  continue;
                e.emit(
                  id,
                  u.path,
                  'State declares an inline $type field; no dispose override found in this class.',
                  source: u,
                  offset: v.offset,
                  kind: 'candidate',
                  severity: 'medium',
                  recommendation: 'Verify ownership and inherited cleanup. If owned, dispose the resource in dispose() before super.dispose(); do not dispose borrowed objects.',
                );
              }
            }
          } else {
            for (final m
                in classMembers(c)
                    .whereType<MethodDeclaration>()
                    .where((m) => m.name.lexeme == 'build')) {
              m.body.accept(
                _BuildAllocations((n, type, args) {
                  if ({
                    'TextEditingController',
                    'FocusNode',
                    'ScrollController',
                    'PageController',
                    'AnimationController',
                  }.contains(type))
                    e.emit(
                      id,
                      u.path,
                      'Controller-like $type allocation in build body (nested functions excluded).',
                      source: u,
                      offset: n.offset,
                      kind: 'candidate',
                      severity: 'medium',
                      recommendation: 'If this is an owned persistent resource, create it once in State/initState and dispose it correctly. Verify allocation semantics and rebuild behavior.',
                    );
                }),
              );
            }
          }
        }
      }
    });
  }
  // Compare only an explicitly selected SDK path; no implicit Flutter discovery.
  final sdkRoot = s.policy['flutter_sdk_root'];
  if (sdkRoot is! String || !s.packageConfigPresent) {
    e.set(
      'F10-01',
      'not_assessed',
      'Explicit flutter_sdk_root and local package configuration required.',
    );
  } else {
    e.run('F10-01', 'Explicit SDK root compared to local package_config Flutter root; no build executed.', () {
      final json =
          jsonDecode(s.files['.dart_tool/package_config.json']!) as Map;
      final packages = json['packages'] as List;
      final matches = packages
          .whereType<Map>()
          .where((x) => x['name'] == 'flutter')
          .toList();
      final item = matches.isEmpty ? null : matches.first;
      if (item == null) {
        e.set(
          'F10-01',
          'not_assessed',
          'Flutter package resolution entry unavailable.',
        );
        return;
      }
      final raw = item['rootUri'];
      if (raw is! String) return;
      final configured = Uri.file(
        p.join(s.root, '.dart_tool', 'package_config.json'),
      ).resolve(raw);
      if (configured.scheme != 'file') {
        e.set(
          'F10-01',
          'not_assessed',
          'Flutter package root is not a file URI.',
        );
        return;
      }
      final a = Directory(configured.toFilePath()).resolveSymbolicLinksSync();
      final b = Directory(p.join(sdkRoot, 'packages', 'flutter'))
          .resolveSymbolicLinksSync();
      if (p.normalize(a) != p.normalize(b))
        e.emit(
          'F10-01',
          'pubspec.yaml',
          'Resolved Flutter SDK package differs from the explicitly configured SDK root.',
          kind: 'candidate',
          severity: 'medium',
        );
    });
  }
}

// Unresolved implicit constructor syntax can be represented as a method call.
// Both shapes are syntactic candidates; resolved identity is not asserted.
String? constructionName(Expression? n) {
  if (n is InstanceCreationExpression) return n.constructorName.type.toSource();
  if (n is MethodInvocation &&
      n.target == null &&
      RegExp(r'^[A-Z]').hasMatch(n.methodName.name))
    return n.methodName.name;
  return null;
}

class _BuildAllocations extends RecursiveAstVisitor<void> {
  final void Function(AstNode, String, ArgumentList) callback;
  _BuildAllocations(this.callback);
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    callback(n, n.constructorName.type.toSource(), n.argumentList);
    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final name = constructionName(n);
    if (name != null) callback(n, name, n.argumentList);
    super.visitMethodInvocation(n);
  }

  @override
  void visitFunctionExpression(FunctionExpression n) {}
  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {}
}

void qualityEngine(Evaluation e) {
  final s = e.s;
  e.run('Q09-01', 'Empty parsed catch bodies; documented intentional no-op comments excluded.', () {
    for (final u in s.source) {
      u.unit.accept(
        _CatchChecks((n) {
          if (n.body.statements.isEmpty) {
            final text = u.text.substring(n.body.offset, n.body.end);
            if (text.contains('//') || text.contains('/*')) return;
            e.emit(
              'Q09-01',
              u.path,
              'Catch clause has no statements or explanation.',
              source: u,
              offset: n.offset,
              kind: 'candidate',
              severity: 'medium',
              recommendation: 'Handle expected exceptions explicitly; log safely, propagate, or document best-effort behavior.',
            );
          }
        }),
      );
    }
  });
  e.run('Q08-01', 'High-specificity secret-like string patterns only; no literal, hash or credential verification emitted.', () {
    for (final u in s.source.where((u) => u.production)) {
      u.unit.accept(
        _Strings((n) {
          final v = n.value;
          final category = secretCategory(v);
          if (category != null)
            e.emit(
              'Q08-01',
              u.path,
              'Potential $category credential in a string literal; value withheld.',
              source: u,
              offset: n.offset,
              kind: 'candidate',
              severity: 'high',
              recommendation: 'Verify whether the value is sensitive. If exposed, rotate it and remove it from source/history using your organization’s secret-management process.',
            );
        }),
      );
    }
  });
  e.run('Q06-01', 'Literal HTTP URL in known client-like invocation syntax; target type and release reachability not proven.', () {
    for (final u in s.source.where((u) => u.production)) {
      u.unit.accept(
        _Calls((n) {
          if (!{
            'get',
            'post',
            'put',
            'delete',
            'patch',
            'request',
            'head',
          }.contains(n.methodName.name))
            return;
          final target = n.target?.toSource();
          if (target == null ||
              !RegExp(
                r'^(?:http|dio|client|apiClient|httpClient|_dio|_client)$',
              ).hasMatch(target))
            return;
          for (final arg in n.argumentList.arguments) {
            if (arg is! SimpleStringLiteral) continue;
            final uri = Uri.tryParse(arg.value);
            if (uri == null ||
                uri.scheme != 'http' ||
                uri.host.isEmpty ||
                {
                  'localhost',
                  '127.0.0.1',
                  '::1',
                  '10.0.2.2',
                }.contains(uri.host))
              continue;
            e.emit(
              'Q06-01',
              u.path,
              'HTTP rather than HTTPS literal passed to client-like call; URL withheld.',
              source: u,
              offset: arg.offset,
              kind: 'candidate',
              severity: 'medium',
            );
          }
        }),
      );
    }
  });
  if (s.policy['design_token_policy'] != true) {
    e.set(
      'Q01-01',
      'not_assessed',
      'Enable design_token_policy to review literal widget colors.',
    );
  } else {
    e.run('Q01-01', 'Explicit policy; syntactic widget color literals, no semantic token-resolution claim.', () {
      for (final u in s.source.where((u) => u.production)) {
        u.unit.accept(
          _Creations((n, type, args) {
            for (final arg in args.arguments.whereType<NamedArgument>()) {
              if (!{
                'color',
                'backgroundColor',
                'foregroundColor',
              }.contains(arg.name.lexeme))
                continue;
              final expr = arg.argumentExpression;
              if (constructionName(expr) == 'Color' &&
                  constructionArguments(expr)?.arguments
                          .every((x) => x is IntegerLiteral) ==
                      true)
                e.emit(
                  'Q01-01',
                  u.path,
                  'Literal Color constructor used in a policy-controlled named argument.',
                  source: u,
                  offset: arg.offset,
                  kind: 'candidate',
                  severity: 'low',
                );
            }
          }),
        );
      }
    }, applicable: s.flutter);
  }
  e.run('Q04-01', 'IconButton syntax without tooltip; surrounding semantics and accessible name not established.', () {
    for (final u in s.source.where((u) => u.production)) {
      u.unit.accept(
        _Creations((n, type, args) {
          if (type != 'IconButton') return;
          if (args.arguments.whereType<NamedArgument>().any(
            (x) => x.name.lexeme == 'tooltip',
          ))
            return;
          e.emit(
            'Q04-01',
            u.path,
            'IconButton without explicit tooltip argument.',
            source: u,
            offset: n.offset,
            kind: 'candidate',
            severity: 'low',
            recommendation: 'Verify accessible name through semantics or tooltip and test with a screen reader.',
          );
        }),
      );
    }
  }, applicable: s.flutter);
  final l10n = mapOf(s.policy['localization']);
  final base = l10n['base'], locales = l10n['required'];
  if (base is! String || locales is! List || !s.files.containsKey(base)) {
    e.set(
      'Q10-01',
      'not_assessed',
      'Configure localization.base and required ARB paths to enforce key parity.',
    );
  } else {
    e.run(
      'Q10-01',
      'Explicit required ARB key parity; metadata keys beginning @ ignored.',
      () {
        final keys = (jsonDecode(s.files[base]!) as Map).keys
            .whereType<String>()
            .where((x) => !x.startsWith('@'))
            .toSet();
        for (final path in locales.whereType<String>()) {
          if (!s.files.containsKey(path)) {
            e.set(
              'Q10-01',
              'partial',
              'One or more required locale files absent from snapshot.',
            );
            continue;
          }
          final actual = (jsonDecode(s.files[path]!) as Map).keys.toSet();
          final missing = keys.difference(actual.whereType<String>().toSet());
          for (final key in missing)
            e.emit(
              'Q10-01',
              path,
              'Required base localization key absent: $key.',
              kind: 'confirmed',
              severity: 'medium',
            );
        }
      },
    );
  }
}

String? secretCategory(String v) {
  if (RegExp(r'-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----').hasMatch(v))
    return 'private key';
  if (RegExp(r'^AKIA[0-9A-Z]{16}$').hasMatch(v))
    return 'AWS access key identifier';
  if (RegExp(r'^gh[pousr]_[A-Za-z0-9]{30,}$').hasMatch(v))
    return 'GitHub token';
  if (RegExp(r'^xox[baprs]-[A-Za-z0-9-]{15,}$').hasMatch(v))
    return 'Slack token';
  if (RegExp(r'^sk-(?:proj-)?[A-Za-z0-9_-]{32,}$').hasMatch(v))
    return 'API token';
  return null;
}

class _CatchChecks extends RecursiveAstVisitor<void> {
  final void Function(CatchClause) callback;
  _CatchChecks(this.callback);
  @override
  void visitCatchClause(CatchClause n) {
    callback(n);
    super.visitCatchClause(n);
  }
}

class _Strings extends RecursiveAstVisitor<void> {
  final void Function(SimpleStringLiteral) callback;
  _Strings(this.callback);
  @override
  void visitSimpleStringLiteral(SimpleStringLiteral n) {
    callback(n);
    super.visitSimpleStringLiteral(n);
  }
}

class _Calls extends RecursiveAstVisitor<void> {
  final void Function(MethodInvocation) callback;
  _Calls(this.callback);
  @override
  void visitMethodInvocation(MethodInvocation n) {
    callback(n);
    super.visitMethodInvocation(n);
  }
}

ArgumentList? constructionArguments(Expression n) =>
    n is InstanceCreationExpression
    ? n.argumentList
    : n is MethodInvocation
    ? n.argumentList
    : null;

class _Creations extends RecursiveAstVisitor<void> {
  final void Function(AstNode, String, ArgumentList) callback;
  _Creations(this.callback);
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    callback(n, n.constructorName.type.toSource(), n.argumentList);
    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final name = constructionName(n);
    if (name != null) callback(n, name, n.argumentList);
    super.visitMethodInvocation(n);
  }
}

void productionEngine(Evaluation e) {
  final s = e.s;
  e.run('P05-01', 'Literal Flutter assets/fonts in pubspec; generated/conditional asset provenance not known; missing paths are candidates.', () {
    final flutter = mapOf(s.manifest['flutter']);
    final paths = <String>{};
    final assets = flutter['assets'];
    if (assets is List) {
      for (final a in assets) {
        if (a is String)
          paths.add(a);
        else {
          final v = mapOf(a)['path'];
          if (v is String)
            paths.add(v);
          else
            e.set('P05-01', 'partial', 'Some asset syntax not supported.');
        }
      }
    }
    final fonts = flutter['fonts'];
    if (fonts is List) {
      for (final family in fonts) {
        final fs = mapOf(family)['fonts'];
        if (fs is List) {
          for (final f in fs) {
            final path = mapOf(f)['asset'];
            if (path is String) paths.add(path);
          }
        }
      }
    }
    final generatedPaths = s.policy['generated_assets'];
    for (final raw in paths) {
      if (raw.contains('\\') ||
          raw.contains(':') ||
          raw.startsWith('/') ||
          raw.split('/').contains('..') ||
          raw.startsWith('packages/') ||
          raw.contains('*')) {
        e.set(
          'P05-01',
          'partial',
          'Unsupported asset path syntax; not all declarations assessed.',
        );
        continue;
      }
      if (generatedPaths is List && generatedPaths.contains(raw)) continue;
      final path = p.posix.normalize(raw);
      if (!s.exists(path) && s.complete)
        e.emit(
          'P05-01',
          'pubspec.yaml',
          'Declared local asset path absent from snapshot: $path.',
          kind: 'candidate',
          severity: 'medium',
          recommendation: 'Check path spelling and case, asset generation prerequisites, and pubspec asset declaration. Do not delete generated asset declarations blindly.',
        );
    }
  }, applicable: s.flutter || s.manifest.containsKey('flutter'));
  e.run('P06-03', 'Coverage artifact presence only. Freshness, LCOV validity and measured coverage are not established.', () {
    if (!s.entries.any(
      (x) => x.startsWith('test/') && x.endsWith('_test.dart'),
    )) {
      e.set(
        'P06-03',
        'not_applicable',
        'No conventional test target discovered.',
      );
      return;
    }
    if (!s.entries.contains('coverage/lcov.info'))
      e.emit(
        'P06-03',
        'coverage/lcov.info',
        'No conventional coverage artifact present.',
        kind: 'observation',
        severity: 'info',
        recommendation: 'Run the approved project test suite with coverage and provide version-matched evidence.',
      );
    else
      e.set(
        'P06-03',
        'partial',
        'Coverage artifact exists; validity and snapshot freshness not checked.',
      );
  });
  e.run('P02-01', 'State-like class with explicit Timer field assignment and no dispose override; syntactic risk only.', () {
    for (final u in s.source.where((u) => u.production)) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        if (!RegExp(r'^(?:\w+\.)?State\s*<')
                .hasMatch(c.extendsClause?.superclass.toSource() ?? '') ||
            classMembers(c)
                .whereType<MethodDeclaration>()
                .any((m) => m.name.lexeme == 'dispose'))
          continue;
        for (final field in classMembers(c).whereType<FieldDeclaration>()) {
          if (field.isStatic) continue;
          for (final v in field.fields.variables) {
            final init = v.initializer;
            if (constructionName(init) == 'Timer' ||
                (init is InstanceCreationExpression &&
                    init.constructorName.toSource().startsWith('Timer.')))
              e.emit(
                'P02-01',
                u.path,
                'State-like class has Timer allocation in a field; no dispose override.',
                source: u,
                offset: v.offset,
                kind: 'candidate',
                severity: 'medium',
                recommendation: 'Review Timer ownership and cancellation paths; cancel owned periodic or pending work when the owner is disposed.',
              );
          }
        }
      }
    }
  }, applicable: s.flutter);
}
