import 'dart:convert';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

import '../catalog.dart';
import '../commands.dart';
import '../discovery.dart';
import '../engines.dart';

class _Counter extends RecursiveAstVisitor<void> {
  int classes = 0, methods = 0, functions = 0, widgetCandidates = 0;
  @override
  void visitClassDeclaration(ClassDeclaration node) {
    classes++;
    // Syntax only; indirect inheritance and aliased names are not resolved.
    final parent = node.extendsClause?.superclass.toSource().split('.').last;
    if (const {
      'StatelessWidget',
      'StatefulWidget',
      'InheritedWidget',
      'HookWidget',
      'ConsumerWidget',
      'ConsumerStatefulWidget',
      'RenderObjectWidget',
    }.contains(parent))
      widgetCandidates++;
    super.visitClassDeclaration(node);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    methods++;
    super.visitMethodDeclaration(node);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    functions++;
    super.visitFunctionDeclaration(node);
  }
}

String _digest(String text) => sha256.convert(utf8.encode(text)).toString();
String _module(String path) {
  final parts = path.split('/');
  if (parts.length >= 4 && parts[0] == 'lib' && parts[1] == 'features')
    return parts.take(3).join('/');
  return parts.length >= 3 ? parts.take(2).join('/') : parts.first;
}

/// Capture only derived metadata, never source contents, raw lockfile descriptions,
/// package config URIs, environment values or policy values.
Map<String, dynamic> collectReportFacts(Snapshot s, RunPlan plan) {
  final counter = _Counter();
  for (final u in s.source) u.unit.accept(counter);
  final files = s.units.map((u) => u.path).toList()..sort();
  final fileClasses = <String, List<String>>{};
  for (final u in s.source) {
    final names = <String>[
      for (final d in u.unit.declarations.whereType<ClassDeclaration>())
        className(d),
    ];
    if (names.isNotEmpty) fileClasses[u.path] = names;
  }
  final modules = <String, int>{},
      relations = <String, Map<String, int>>{},
      usage = <String, Set<String>>{};
  for (final path in files) {
    modules.update(_module(path), (x) => x + 1, ifAbsent: () => 1);
  }
  final edges = <String, Set<String>>{};
  for (final edge in importEdges(s)) {
    final pkg = packageOf(edge.uri);
    if (pkg != null && pkg != s.name)
      usage.putIfAbsent(pkg, () => {}).add(edge.source.path);
    final target = localTarget(s, edge);
    if (target == null) continue;
    if (!edges.putIfAbsent(edge.source.path, () => {}).add(target)) continue;
    final a = _module(edge.source.path), b = _module(target);
    if (a != b)
      relations
          .putIfAbsent(a, () => {})
          .update(b, (x) => x + 1, ifAbsent: () => 1);
  }
  final packages = <Map<String, dynamic>>[];
  Map<String, dynamic> lock = {};
  var lockState = 'absent';
  if (s.files.containsKey('pubspec.lock')) {
    try {
      final doc = mapOf(loadYaml(s.files['pubspec.lock']!));
      if (doc['packages'] is! Map) throw const FormatException();
      lock = mapOf(doc['packages']);
      lockState = 'parsed';
    } catch (_) {
      lockState = 'unreadable';
    }
  }
  final names = {
    ...s.deps.keys,
    ...s.devDeps.keys,
    ...lock.keys,
    ...usage.keys,
  }.where((n) => RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(n)).toList()..sort();
  for (final name in names) {
    final entry = mapOf(lock[name]),
        v = entry['version'],
        source = entry['source'];
    final users = usage[name] ?? <String>{};
    packages.add({
      'name': name,
      'relationship': s.deps.containsKey(name)
          ? 'direct'
          : s.devDeps.containsKey(name)
          ? 'development'
          : lock.containsKey(name)
          ? 'lockfile only'
          : 'import only',
      'lockedVersion':
          v is String && RegExp(r'^\d+\.\d+\.\d+[-+A-Za-z0-9.]*$').hasMatch(v)
          ? v
          : null,
      'source': const {'hosted', 'git', 'path', 'sdk'}.contains(source)
          ? source
          : null,
      'literalImportFiles': users.length,
      'usageNote': users.isEmpty
          ? 'No literal import/export observed; not proof of non-use.'
          : 'Literal references observed; not proof of runtime use.',
    });
  }
  final env = mapOf(s.manifest['environment']);
  String? constraint(dynamic v) =>
      v is String && RegExp(r'^[0-9A-Za-z. <>=^~|+\-]+$').hasMatch(v)
      ? v
      : null;
  final selected = plan.selected.toList()..sort();
  return {
    'factsVersion': 1,
    'requestedDomains': (plan.domain.toList()..sort()),
    'inventoryComplete': s.complete,
    'comparisonPolicy': _digest(
      jsonEncode({
        'catalog': _digest(catalogJson),
        'selected': selected,
        'skipDiagnostics': plan.skipSdk || plan.flags.contains('quick'),
        'allowExecution': plan.allowExecution,
        'allowNetwork': plan.allowNetwork,
        'policyHash': _digest(s.files['refino.yaml'] ?? ''),
        'analysisOptionsHash': _digest(s.files['analysis_options.yaml'] ?? ''),
      }),
    ),
    'inventory': {
      'dartFiles': files.length,
      'physicalDartLines': s.units.fold<int>(
        0,
        (n, u) =>
            n +
            (u.text.isEmpty
                ? 0
                : '\n'.allMatches(u.text).length +
                      (u.text.endsWith('\n') ? 0 : 1)),
      ),
      'parsedHandwrittenFiles': s.source.length,
      'generatedNameCandidates': s.units.where((u) => !u.handwritten).length,
      'parseFailedFiles': s.units.where((u) => !u.parseOk).length,
      'directories': s.directories.length,
      'classes': counter.classes,
      'methods': counter.methods,
      'functionDeclarations': counter.functions,
      'directWidgetSubclassCandidates': counter.widgetCandidates,
      'testDartFiles': files
          .where(
            (f) => f.startsWith('test/') || f.startsWith('integration_test/'),
          )
          .length,
      'declaredDirectPackages': s.deps.length,
      'declaredDevPackages': s.devDeps.length,
      'lockfilePackages': lockState == 'parsed' ? lock.length : null,
    },
    'environment': {
      'projectType': s.flutter ? 'Flutter' : 'Dart',
      'dartSdkConstraint': constraint(env['sdk']),
      'flutterSdkConstraint': constraint(env['flutter']),
      'androidDirectory': s.directories.contains('android'),
      'iosDirectory': s.directories.contains('ios'),
      'webDirectory': s.directories.contains('web'),
      'windowsDirectory': s.directories.contains('windows'),
      'linuxDirectory': s.directories.contains('linux'),
      'macosDirectory': s.directories.contains('macos'),
      'packageConfigPresent': s.packageConfigPresent,
    },
    'sourcePaths': files,
    'modules': (modules.keys.toList()..sort())
        .map((m) => {'name': m, 'dartFiles': modules[m]})
        .toList(),
    'moduleEdges': [
      for (final a in (relations.keys.toList()..sort()))
        for (final b in (relations[a]!.keys.toList()..sort()))
          {'from': a, 'to': b, 'filePairs': relations[a]![b]},
    ],
    'localFileEdgeCount': edges.values.fold<int>(0, (n, x) => n + x.length),
    'localFileEdges': [
      for (final from in (edges.keys.toList()..sort()))
        for (final to in (edges[from]!.toList()..sort()))
          {'from': from, 'to': to},
    ].take(2000).toList(),
    'fileClasses': fileClasses,
    'relationshipLimit': 'Distinct literal local import/export file pairs, including conditional alternatives; not a call graph or confirmed architecture.',
    'packages': packages,
    'lockfileState': lockState,
  };
}
