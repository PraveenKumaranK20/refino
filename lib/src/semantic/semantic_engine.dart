// Embedded Analyzer (^14.0.0) semantic adapter using the modern Element API.
import 'dart:async';
import 'dart:convert';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../diagnostics.dart';
import '../discovery.dart';

part 'extended_flow.dart';
part 'extended_semantics.dart';
part 'semantic_gaps.dart';

const semanticIds = {
  'D05-01',
  'D06-01',
  'D06-02',
  'D08-02',
  'F02-01',
  'F02-02',
  'F03-01',
  'F03-02',
  'F03-03',
  'F04-02',
  'F05-01',
  'F06-01',
  'F08-01',
  'F09-02',
  'P01-02',
  'P03-01',
  'P04-01',
  'A01-01',
  'A01-02',
  'A02-01',
  'A02-02',
  'A03-02',
  'A04-02',
  'A06-02',
  'A07-01',
  'A07-02',
  'A08-02',
  'A09-01',
  'A09-02',
  'A03-01',
  'A10-02',
  'A10-01',
  'A06-01',
  'Q01-01',
  'Q01-02',
  'Q02-01',
  'Q03-01',
  'Q04-01',
  'Q06-02',
  'Q07-01',
  'Q08-02',
  'Q09-01',
  'Q10-02',
  'P02-01',
  'E01-01',
  'E02-01',
  'E02-02',
  'D02-01',
  'D02-02',
  'D04-01',
  'D04-02',
  'F04-01',
  'F06-02',
};
// These syntax-only checks are replaced on successfully indexed units. Keep
// other existing rules, including analyzer diagnostics, unchanged.
const semanticReplacementIds = {
  'D06-01',
  'D08-02',
  'F02-01',
  'F02-02',
  'F03-01',
  'F03-02',
  'F03-03',
  'F04-02',
  'F05-01',
  'F06-01',
  'F08-01',
  'P01-02',
  'P03-01',
  'P04-01',
  'A03-02',
  'A07-01',
  'A09-01',
  'A09-02',
  'Q01-01',
  'Q01-02',
  'Q02-01',
  'Q03-01',
  'Q04-01',
  'Q08-02',
  'Q09-01',
  'Q10-02',
};
const _maxUnits = 2500, _maxFacts = 100000, _maxWalk = 5000;

class SemanticIssue {
  final String rule, path, evidence, recommendation;
  final int offset;
  const SemanticIssue(
    this.rule,
    this.path,
    this.offset,
    this.evidence,
    this.recommendation,
  );
}

class SemanticSymbol {
  final String id, path, name, kind;
  final int offset;
  final String? typeText, nullability;
  const SemanticSymbol(
    this.id,
    this.path,
    this.name,
    this.kind,
    this.offset, {
    this.typeText,
    this.nullability,
  });
  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'name': name,
    'kind': kind,
    'offset': offset,
    if (typeText != null) 'declaredTypeOrReturnType': typeText,
    if (nullability != null) 'nullability': nullability,
  };
}

class SemanticReference {
  final String path, target, kind;
  final String? caller;
  final int offset;
  const SemanticReference(
    this.path,
    this.offset,
    this.target,
    this.kind, {
    this.caller,
  });
}

class SemanticCall {
  final String caller, target, path, name, origin;
  final int offset;
  final bool sameReceiver;
  const SemanticCall(
    this.caller,
    this.target,
    this.path,
    this.offset,
    this.name,
    this.origin,
    this.sameReceiver,
  );
}

class SemanticScan {
  final String status, detail;
  final Set<String> resolvedPaths;
  final Map<String, SemanticSymbol> symbols;
  final List<SemanticReference> references;
  final List<SemanticCall> calls;
  final List<Map<String, String>> inheritance;
  final Map<String, String> primaryRoles;
  final Map<String, Set<String>> packageReferences;
  final List<SemanticIssue> issues;
  final int unresolvedReferences, resolvedExpressions, widgetClasses;
  final bool truncated;
  final Map<String, dynamic> extended;
  final DiagnosticScan? embeddedDiagnostics;
  const SemanticScan({
    required this.status,
    required this.detail,
    this.resolvedPaths = const {},
    this.symbols = const {},
    this.references = const [],
    this.calls = const [],
    this.inheritance = const [],
    this.issues = const [],
    this.primaryRoles = const {},
    this.packageReferences = const {},
    this.unresolvedReferences = 0,
    this.resolvedExpressions = 0,
    this.widgetClasses = 0,
    this.truncated = false,
    this.extended = const {},
    this.embeddedDiagnostics,
  });
  bool replaces(String id, String path) =>
      semanticReplacementIds.contains(id) &&
      resolvedPaths.contains(path) &&
      !truncated &&
      extended['extendedStatus'] != 'error';
  List<String> relatedFiles(String path) {
    final targets = symbols.values
        .where((s) => s.path == path)
        .map((s) => s.id)
        .toSet();
    final affected = references
        .where((r) => targets.contains(r.target) && r.path != path)
        .map((r) => r.path)
        .toSet();
    final virtual = extended['virtualDispatchCandidates'];
    if (virtual is List) {
      for (final raw in virtual) {
        final row = mapOf(raw), site = row['site'], ids = row['targets'];
        if (site is String && ids is List && ids.any(targets.contains)) {
          final split = site.lastIndexOf(':');
          if (split > 0) {
            final from = site.substring(0, split);
            if (from != path && resolvedPaths.contains(from))
              affected.add(from);
          }
        }
      }
    }
    return affected.toList()..sort();
  }

  Map<String, dynamic> toJson() {
    final pairs = <String, Set<String>>{};
    for (final r in references) {
      final target = symbols[r.target]?.path;
      if (target != null && target != r.path)
        pairs.putIfAbsent(r.path, () => {}).add(target);
    }
    return {
      'status': status,
      'detail': detail,
      'resolvedUnits': resolvedPaths.length,
      'resolvedPaths': resolvedPaths.toList()..sort(),
      'localSymbols': symbols.length,
      'localReferenceSites': references.length,
      'unresolvedIdentifierSites': unresolvedReferences,
      'typedIdentifierSites': resolvedExpressions,
      'widgetSubtypeCandidates': widgetClasses,
      'staticCallSites': calls.length,
      'inheritanceRelations': inheritance.length,
      'truncated': truncated,
      'semanticFindingCount': issues.length,
      'referenceFilePairs': [
        for (final from in (pairs.keys.toList()..sort()))
          for (final to in (pairs[from]!.toList()..sort()))
            {'from': from, 'to': to},
      ],
      // Only project-local symbol identities are exported. External filesystem
      // paths, raw source, argument values and full dependency types stay local.
      'symbols': symbols.values.map((s) => s.toJson()).toList(),
      'localReferences': [
        for (final r in references)
          {
            'path': r.path,
            'offset': r.offset,
            'target': r.target,
            'kind': r.kind,
            if (r.caller != null) 'caller': r.caller,
          },
      ],
      ...extended,
      'localCalls': [
        for (final c in calls)
          if (symbols.containsKey(c.target))
            {
              'from': c.caller,
              'to': c.target,
              'path': c.path,
              'offset': c.offset,
            },
      ],
      'localInheritance': inheritance,
      'primaryRoleCandidates': primaryRoles,
      'resolvedPackageReferenceFiles': {
        for (final e in packageReferences.entries)
          e.key: e.value.toList()..sort(),
      },
      'limitations': 'Static and local virtual target candidates; bounded flow and forwarding summaries. No complete runtime dispatch, callback scheduling, reflection, FFI or whole-program liveness proof.',
    };
  }
}

Element? _canonical(Element? e) {
  if (e is PropertyAccessorElement && e.isOriginVariable) {
    e = e.variable;
  }
  return e?.baseElement ?? e;
}

String _origin(Element? e) {
  if (e == null || e is PrefixElement) return '';
  return e.library?.uri.toString() ?? '';
}

String? _libraryPath(Element? e) => e == null || e is PrefixElement
    ? null
    : e.library?.firstFragment.source.fullName;
String? _declarationPath(Element? e) => e == null || e is PrefixElement
    ? null
    : e.firstFragment.libraryFragment?.source.fullName;
bool _framework(Element? e, String name) =>
    e?.name == name && _origin(e).startsWith('package:flutter/');
bool _dart(Element? e, String name, String library) =>
    e?.name == name && _origin(e) == library;
bool _subtype(InterfaceElement? e, bool Function(Element?) match) =>
    e != null && (match(e) || e.allSupertypes.any((t) => match(t.element)));
bool _flutterType(DartType? t, String name) =>
    t is InterfaceType && _subtype(t.element, (e) => _framework(e, name));
bool _future(DartType? t) =>
    t is InterfaceType &&
    _subtype(t.element, (e) => _dart(e, 'Future', 'dart:async'));
bool _state(ClassDeclaration c) =>
    _subtype(c.declaredFragment?.element, (e) => _framework(e, 'State'));
bool _widget(ClassDeclaration c) =>
    _subtype(c.declaredFragment?.element, (e) => _framework(e, 'Widget'));
String? _role(ClassDeclaration c) {
  final e = c.declaredFragment?.element;
  if (_widget(c)) return 'widget';
  if (_subtype(
    e,
    (x) => x?.name == 'GetxController' && _origin(x).startsWith('package:get/'),
  ))
    return 'controller';
  if (_subtype(
    e,
    (x) => x?.name == 'Bloc' && _origin(x).startsWith('package:bloc/'),
  ))
    return 'bloc';
  if (_subtype(
    e,
    (x) => x?.name == 'Cubit' && _origin(x).startsWith('package:bloc/'),
  ))
    return 'cubit';
  return null;
}

bool _onThis(MethodInvocation n) =>
    !n.isCascaded && (n.target == null || n.target is ThisExpression);
bool _stateMethod(MethodInvocation n, String name) =>
    _onThis(n) &&
    n.methodName.name == name &&
    _framework(n.methodName.element?.enclosingElement, 'State');

class _Index {
  final Snapshot snapshot;
  final Map<String, SourceUnit> allowed;
  final Map<String, SemanticSymbol> symbols = {};
  final List<SemanticReference> refs = [];
  final List<SemanticCall> calls = [];
  final List<Map<String, String>> inheritance = [];
  final Map<String, String> roles = {};
  final Map<String, Set<String>> packageReferences = {};
  final List<SemanticIssue> issues = [];
  final Map<String, List<SemanticCall>> outgoing = {};
  final Set<String> buildRoots = {};
  final Map<String, Set<String>> allocatedFields = {};
  final Set<String> resolved = {};
  final Map<String, CompilationUnit> resolvedAst = {};
  final Map<Element, int> forwarding = {};
  final Map<Element, Set<int>> sinkForwarding = {};
  final Map<ExecutableElement, FunctionBody> summaryBodies = {};
  final Map<Element, Set<Element>> helperCleanup = {};
  final Map<String, Element> localElements = {};
  final Map<String, InterfaceElement> classes = {};
  final Map<String, InterfaceElement> receiverTypes = {};
  final Map<String, String> callKeys = {};
  final Map<String, List<String>> virtualTargets = {};
  final List<Map<String, dynamic>> flowGraphs = [];
  final Map<String, Set<String>> stateWrites = {};
  final Map<String, Set<String>> classRoles = {};
  final Map<String, Set<String>> sharedMutableWrites = {};
  final Map<String, ({SourceUnit source, String pkg, bool inDev})>
  missingDirectPkgRefs = {};
  Map<String, dynamic> architectureSignals = const {};
  late final Map<String, dynamic> semanticLockedPackages = () {
    try {
      final raw = snapshot.files['pubspec.lock'];
      return raw == null
          ? <String, dynamic>{}
          : mapOf(mapOf(loadYaml(raw))['packages']);
    } catch (_) {
      return <String, dynamic>{};
    }
  }();
  int flowFunctions = 0,
      flowPaths = 0,
      flowEdges = 0,
      incompleteFlowFunctions = 0,
      unreachableStatements = 0,
      ownershipReviews = 0;
  bool extendedTruncated = false;
  bool get extendedRoom => !truncated && !extendedTruncated;
  Map<String, dynamic> extendedFacts = {};
  int unresolved = 0, expressions = 0, widgets = 0, packagePairs = 0;
  bool truncated = false;
  _Index(this.snapshot)
    : allowed = {
        for (final u in snapshot.units)
          p.normalize(p.join(snapshot.root, u.path)): u,
      };
  bool get room {
    if (symbols.length +
            refs.length +
            calls.length +
            inheritance.length +
            issues.length +
            packagePairs >=
        _maxFacts) {
      truncated = true;
      return false;
    }
    return true;
  }

  String policyKey(Element? e) {
    if (e == null || e is PrefixElement) return '';
    final fullName = _libraryPath(e),
        u = fullName == null ? null : allowed[p.normalize(fullName)];
    final origin = u != null && u.path.startsWith('lib/')
        ? 'package:${snapshot.name}/${u.path.substring(4)}'
        : _origin(e);
    return '$origin#${e.enclosingElement is InterfaceElement ? '${e.enclosingElement!.displayName}.' : ''}${e.displayName}';
  }

  String? symbol(Element? raw) {
    final e = _canonical(raw);
    if (e == null || e is PrefixElement) return null;
    final fullName = _declarationPath(e), offset = e.firstFragment.nameOffset;
    if (fullName == null || offset == null || offset < 0) return null;
    final unit = allowed[p.normalize(fullName)];
    if (unit == null) return null;
    final name = e.displayName;
    final id = '${unit.path}:$offset:${e.kind.name}:$name';
    if (!symbols.containsKey(id) && room) {
      final DartType? type = e is VariableElement
          ? e.type
          : e is ExecutableElement
          ? e.returnType
          : null;
      final display = type?.getDisplayString();
      localElements[id] = e;
      symbols[id] = SemanticSymbol(
        id,
        unit.path,
        name,
        e.kind.name,
        offset,
        typeText: display == null
            ? null
            : display.length > 240
            ? '${display.substring(0, 240)}…'
            : display,
        nullability: type?.nullabilitySuffix.name,
      );
    }
    return symbols.containsKey(id) ? id : null;
  }

  void ref(
    SourceUnit u,
    int offset,
    Element? e,
    String kind, {
    String? caller,
  }) {
    if (e is PrefixElement) return;
    if (e == null) {
      unresolved++;
      return;
    }
    final origin = _origin(e),
        match = RegExp(r'^package:([a-z][a-z0-9_]*)/').firstMatch(origin);
    final pkg = match?.group(1);
    if (pkg != null && pkg != snapshot.name && room) {
      if (packageReferences.putIfAbsent(pkg, () => {}).add(u.path))
        packagePairs++;
    }
    final key = symbol(e);
    if (key != null && room)
      refs.add(SemanticReference(u.path, offset, key, kind, caller: caller));
  }

  void issue(
    String id,
    SourceUnit u,
    AstNode n,
    String evidence,
    String recommendation,
  ) {
    if (u.production && u.handwritten && room)
      issues.add(SemanticIssue(id, u.path, n.offset, evidence, recommendation));
  }

  void call(
    SourceUnit u,
    AstNode n,
    String? caller,
    Element? element, {
    bool sameReceiver = false,
    InterfaceElement? receiverType,
  }) {
    if (caller == null || element is! ExecutableElement || !room) return;
    final e = _canonical(element);
    if (e == null) return;
    // External keys are internal only; they are not exported in report JSON.
    final target =
        symbol(e) ??
        'external:${_origin(e)}:${e.enclosingElement?.displayName}:${e.displayName}';
    final call = SemanticCall(
      caller,
      target,
      u.path,
      n.offset,
      e.displayName,
      _origin(e),
      sameReceiver,
    );
    if (receiverType != null &&
        element is MethodElement &&
        !element.isStatic &&
        n is MethodInvocation &&
        n.target is! SuperExpression)
      receiverTypes['${u.path}:${n.offset}'] = receiverType;
    callKeys['${u.path}:${n.offset}'] = policyKey(e);
    calls.add(call);
    outgoing.putIfAbsent(caller, () => []).add(call);
  }

  void buildReachability() {
    // Direct static targets only. A reached helper is a possible execution
    // path, not proof it runs on every frame or on a particular isolate.
    var traversed = 0;
    final emitted = <String>{};
    for (final root in buildRoots) {
      if (!resolved.contains(symbols[root]?.path)) continue;
      final queue = <String>[root],
          seen = <String>{root},
          parents = <String, String>{};
      for (var i = 0; i < queue.length; i++) {
        if (++traversed > _maxWalk) {
          truncated = true;
          return;
        }
        for (final c in outgoing[queue[i]] ?? const <SemanticCall>[]) {
          if (!resolved.contains(c.path)) continue;
          final rule =
              c.origin == 'dart:convert' &&
                  (c.name == 'jsonDecode' ||
                      (c.name == 'decode' &&
                          c.target == 'external:dart:convert:JsonCodec:decode'))
              ? 'D06-01'
              : c.origin == 'dart:io' &&
                    const {
                      'readAsStringSync',
                      'readAsBytesSync',
                      'writeAsStringSync',
                      'writeAsBytesSync',
                      'listSync',
                      'existsSync',
                      'statSync',
                    }.contains(c.name)
              ? 'P01-02'
              : null;
          if (rule != null &&
              emitted.add('$rule:${c.path}:${c.offset}') &&
              room) {
            final route = <String>[c.name];
            var cursor = c.caller;
            for (var j = 0; j < 8; j++) {
              final sym = symbols[cursor];
              if (sym != null) route.add('${sym.path}:${sym.name}');
              final parent = parents[cursor];
              if (parent == null) break;
              cursor = parent;
            }
            issues.add(
              SemanticIssue(
                rule,
                c.path,
                c.offset,
                'Resolved ${c.name} on potential resolved/candidate build call path: ${route.reversed.join(" -> ")}. Workload and actual execution not measured.',
                'Inspect the build-to-call path; move expensive synchronous work out of build where appropriate and validate with profiling.',
              ),
            );
          }
          for (final target in [
            c.target,
            ...?virtualTargets['${c.path}:${c.offset}'],
          ]) {
            if (outgoing.containsKey(target) && seen.add(target)) {
              parents[target] = queue[i];
              queue.add(target);
            }
          }
        }
      }
    }
  }
}

class _Visitor extends RecursiveAstVisitor<void> {
  final _Index index;
  final SourceUnit source;
  ClassDeclaration? owner;
  String? caller;
  MethodDeclaration? method;
  bool inAsync = false;
  _Visitor(this.index, this.source);
  bool get state => owner != null && _state(owner!);
  bool get uiBuild =>
      method?.name.lexeme == 'build' &&
      owner != null &&
      (_state(owner!) || _widget(owner!));
  @override
  void visitClassDeclaration(ClassDeclaration n) {
    final previous = owner;
    owner = n;
    final e = n.declaredFragment?.element, id = index.symbol(e);
    if (_widget(n)) index.widgets++;
    final role = _role(n);
    if (role != null)
      index.classRoles.putIfAbsent(source.path, () => {}).add(role);
    // Only a single public class, no aggregators or parts, can supply a
    // filename-level role candidate. Never infer a business purpose.
    final decls = source.unit.declarations, cname = className(n);
    if (role != null &&
        !cname.startsWith('_') &&
        decls
                .whereType<ClassDeclaration>()
                .where((c) => !className(c).startsWith('_'))
                .length ==
            1 &&
        !decls.any(
          (d) =>
              d is FunctionDeclaration ||
              d is EnumDeclaration ||
              d is ExtensionDeclaration ||
              d is MixinDeclaration ||
              d is TopLevelVariableDeclaration ||
              d is TypeAlias,
        ) &&
        !source.unit.directives.any(
          (d) =>
              d is PartDirective ||
              d is PartOfDirective ||
              d is ExportDirective,
        )) {
      index.roles[source.path] = role;
      final parent = p.posix.dirname(source.path),
          folder = p.posix.basename(parent),
          wanted = '${role}s';
      final dest = p.posix.join(p.posix.dirname(parent), wanted);
      // Widget subtyping alone cannot distinguish a screen from a reusable widget.
      if (!(role == 'widget' && cname.toLowerCase().endsWith('screen')) &&
          const {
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
          }.contains(folder) &&
          folder != wanted &&
          !(role == 'widget' && folder == 'screens') &&
          index.snapshot.directories.contains(dest)) {
        index.issue(
          'A04-02',
          source,
          n,
          'Resolved $cname has a $role framework role; existing sibling $wanted folder is available. Project responsibility still requires review.',
          'Review placement in $dest; retain any intentional feature ownership and verify references.',
        );
      }
    }
    if (e != null && id != null) {
      index.classes[id] = e;
      for (final t in e.allSupertypes) {
        final parent = index.symbol(t.element);
        if (parent != null && index.room)
          index.inheritance.add({'subtype': id, 'supertype': parent});
      }
    }
    if (_state(n)) _resources(n);
    super.visitClassDeclaration(n);
    owner = previous;
  }

  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    final before = caller, old = method, oldAsync = inAsync;
    caller = index.symbol(n.declaredFragment?.element);
    method = n;
    inAsync = n.body.isAsynchronous;
    if (uiBuild && caller != null && source.production && source.handwritten)
      index.buildRoots.add(caller!);
    // Extended path analysis runs after all local declarations are indexed.
    super.visitMethodDeclaration(n);
    caller = before;
    method = old;
    inAsync = oldAsync;
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {
    final before = caller, old = method, oldAsync = inAsync;
    caller = index.symbol(n.declaredFragment?.element);
    method = null;
    inAsync = n.functionExpression.body.isAsynchronous;
    super.visitFunctionDeclaration(n);
    caller = before;
    method = old;
    inAsync = oldAsync;
  }

  @override
  void visitFunctionExpression(FunctionExpression n) {
    // Nested closures are indexed for references, but not treated as directly
    // executed by the enclosing method. Top-level function body retains owner.
    if (n.parent is FunctionDeclaration) {
      super.visitFunctionExpression(n);
      return;
    }
    final before = caller, old = method, oldAsync = inAsync;
    caller = null;
    method = null;
    inAsync = n.body.isAsynchronous;
    super.visitFunctionExpression(n);
    caller = before;
    method = old;
    inAsync = oldAsync;
  }

  @override
  void visitConstructorDeclaration(ConstructorDeclaration n) {
    final before = caller, old = method, oldAsync = inAsync;
    caller = index.symbol(n.declaredFragment?.element);
    method = null;
    inAsync = false;
    super.visitConstructorDeclaration(n);
    caller = before;
    method = old;
    inAsync = oldAsync;
  }

  @override
  void visitVariableDeclaration(VariableDeclaration n) {
    index.symbol(n.declaredFragment?.element);
    super.visitVariableDeclaration(n);
  }

  @override
  void visitNamedType(NamedType n) {
    if (n.element != null)
      index.ref(source, n.offset, n.element, 'type', caller: caller);
    super.visitNamedType(n);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier n) {
    if (!n.inDeclarationContext())
      index.ref(source, n.offset, n.element, 'identifier', caller: caller);
    if (n.staticType != null &&
        n.staticType is! InvalidType &&
        n.staticType is! DynamicType)
      index.expressions++;
    super.visitSimpleIdentifier(n);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    final e = n.constructorName.element;
    index.ref(source, n.offset, e, 'constructor', caller: caller);
    index.call(source, n, caller, e);
    if (uiBuild && caller != null && _resource(n.staticType) != null) {
      final kind = _resource(n.staticType)!;
      if (kind.rule == 'F03-01' || kind.rule == 'F08-01')
        index.issue(
          'F03-03',
          source,
          n,
          'Resolved Flutter ${kind.name} allocation directly inside build; nested closures excluded.',
          'Review stable State ownership and dispose only resources owned by the State.',
        );
    }
    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final e = n.methodName.element;
    final type = n.target?.staticType;
    index.call(
      source,
      n,
      caller,
      e,
      sameReceiver: _onThis(n),
      receiverType: type is InterfaceType
          ? type.element
          : _onThis(n)
          ? owner?.declaredFragment?.element
          : null,
    );
    if (uiBuild && state && caller != null && _stateMethod(n, 'setState'))
      index.issue(
        'F06-01',
        source,
        n,
        'Resolved State.setState invocation directly in build on the same receiver.',
        'Move state mutation out of build; verify lifecycle and widget tests.',
      );
    if (n.parent is ExpressionStatement && _future(n.staticType) && inAsync) {
      index.issue(
        'D05-01',
        source,
        n,
        'Resolved Future-returning invocation is an expression statement in an async body; intentional fire-and-forget not established.',
        'Await or return the Future when required; otherwise document intentional unawaited work and error handling.',
      );
    }
    super.visitMethodInvocation(n);
  }

  void _resources(ClassDeclaration c) {
    // Inline allocations only. Mutable field ownership is provisional. A reference to the same field in a
    // cleanup invocation anywhere in the class (including possible helpers)
    // prevents a missing-cleanup claim. This is not all-path disposal proof.
    final probe = _CleanupProbe();
    c.accept(probe);
    for (final f in classMembers(c).whereType<FieldDeclaration>()) {
      if (f.isStatic) continue;
      for (final v in f.fields.variables) {
        final element = v.declaredFragment?.element, init = v.initializer;
        if (element == null || init == null) continue;
        final r = _resource(init.staticType);
        if (r == null) continue;
        final direct =
            init is InstanceCreationExpression &&
            init.constructorName.element != null;
        final listen =
            init is MethodInvocation &&
            r.rule == 'F03-02' &&
            init.methodName.name == 'listen' &&
            _origin(init.methodName.element) == 'dart:async';
        if (!direct && !listen) continue;
        final key = index.symbol(element);
        if (key != null)
          index.allocatedFields.putIfAbsent(source.path, () => {}).add(key);
        if (probe.cleaned.any(
          (x) => _canonical(x.$1) == _canonical(element) && x.$2 == r.cleanup,
        ))
          continue;
        index.issue(
          r.rule,
          source,
          v,
          'Resolved inline ${element.isFinal ? 'final' : 'mutable'} ${r.name} field ${v.name.lexeme}; no matching ${r.cleanup} call on this field observed in declaring class. Inherited cleanup, transfer and aliases remain possible.',
          'Review ownership of ${v.name.lexeme}; if owned, ensure ${r.cleanup} on the lifecycle exit path, including delegated cleanup. Do not dispose borrowed resources.',
        );
      }
    }
  }
}

class _Resource {
  final String name, rule, cleanup;
  const _Resource(this.name, this.rule, this.cleanup);
}

_Resource? _resource(DartType? t) {
  if (t is! InterfaceType) return null;
  for (final n in [
    'TextEditingController',
    'FocusNode',
    'ScrollController',
    'PageController',
  ]) {
    if (_flutterType(t, n)) return _Resource(n, 'F03-01', 'dispose');
  }
  if (_flutterType(t, 'AnimationController'))
    return const _Resource('AnimationController', 'F08-01', 'dispose');
  if (_flutterType(t, 'AppLifecycleListener'))
    return const _Resource('AppLifecycleListener', 'F04-02', 'dispose');
  if (_subtype(t.element, (e) => _dart(e, 'StreamSubscription', 'dart:async')))
    return const _Resource('StreamSubscription', 'F03-02', 'cancel');
  if (_subtype(t.element, (e) => _dart(e, 'ReceivePort', 'dart:isolate')))
    return const _Resource('ReceivePort', 'D06-02', 'close');
  if (_subtype(t.element, (e) => _dart(e, 'Timer', 'dart:async')))
    return const _Resource('Timer', 'P02-01', 'cancel');
  return null;
}

class _CleanupProbe extends RecursiveAstVisitor<void> {
  final cleaned = <(Element?, String)>[];
  final aliases = <Element, Element>{};
  // A final local alias directly initialized from the field (or an earlier
  // final alias) preserves identity within this bounded scan. No assignments,
  // argument passing, dynamic access or returned ownership are modeled.
  Element? _reference(Expression? target) {
    final id = target is SimpleIdentifier
        ? target
        : target is PropertyAccess && target.target is ThisExpression
        ? target.propertyName
        : null;
    final e = _canonical(id?.element);
    return e == null ? null : aliases[e] ?? e;
  }

  @override
  void visitVariableDeclaration(VariableDeclaration n) {
    final e = _canonical(n.declaredFragment?.element),
        target = _reference(n.initializer);
    if (e is LocalVariableElement && e.isFinal && target is FieldElement)
      aliases[e] = target;
    super.visitVariableDeclaration(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final target = _reference(n.target);
    if (target != null &&
        n.methodName.element != null &&
        const {'dispose', 'cancel', 'close'}.contains(n.methodName.name))
      cleaned.add((target, n.methodName.name));
    super.visitMethodInvocation(n);
  }
}

Future<SemanticScan> scanSemantics(Snapshot s, {bool enabled = true}) async {
  if (!enabled)
    return const SemanticScan(
      status: 'not_assessed',
      detail: 'Semantic collection explicitly skipped.',
    );
  if (!s.packageConfigPresent)
    return const SemanticScan(
      status: 'not_assessed',
      detail: 'Local package configuration missing; syntax checks retained.',
    );
  final index = _Index(s);
  final diagFacts = <DiagnosticFact>[];
  var diagSkipped = 0;
  AnalysisContextCollection? collection;
  var failed = 0, excluded = 0;
  final units = s.units.where((u) => u.parseOk).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final unparsedHandwritten = s.units
      .where((u) => !u.parseOk && u.handwritten)
      .toList();
  final clock = Stopwatch()..start();
  try {
    collection = AnalysisContextCollection(
      includedPaths: [s.workspaceRoot ?? s.root],
    );
    final contexts = <String, AnalysisContext>{};
    // Build a context ownership map; only analyzer-included inventoried files.
    for (final c in collection.contexts) {
      for (final path in c.contextRoot.analyzedFiles()) {
        final key = p.normalize(path);
        if (index.allowed.containsKey(key)) contexts[key] = c;
      }
    }
    void recordDiags(String rel, ResolvedUnitResult result) {
      for (final e in result.diagnostics) {
        final loc = result.lineInfo.getLocation(e.offset);
        final code = e.diagnosticCode.lowerCaseName;
        if (!RegExp(r'^[a-z0-9_]+$').hasMatch(code)) continue;
        diagFacts.add(
          DiagnosticFact(
            rel,
            code,
            e.severity.name.toLowerCase(),
            loc.lineNumber,
            loc.columnNumber,
            false,
          ),
        );
      }
    }

    for (final u in units) {
      if (index.resolved.length + failed + excluded >= _maxUnits ||
          index.truncated ||
          clock.elapsed > const Duration(minutes: 4)) {
        index.truncated = true;
        break;
      }
      final path = p.normalize(p.join(s.root, u.path));
      final context = contexts[path];
      if (context == null) {
        excluded++;
        continue;
      }
      try {
        final result = await context.currentSession
            .getResolvedUnit(path)
            .timeout(const Duration(seconds: 45));
        if (result is! ResolvedUnitResult) {
          failed++;
          diagSkipped++;
          continue;
        }
        if (u.handwritten) recordDiags(u.path, result);
        if (result.content != u.text ||
            result.diagnostics.any((e) => e.severity.name == 'error')) {
          failed++;
          continue;
        }
        result.unit.accept(_Visitor(index, u));
        if (!index.truncated) {
          index.resolved.add(u.path);
          index.resolvedAst[u.path] = result.unit;
        }
      } on TimeoutException {
        failed++;
        diagSkipped++;
        index.truncated = true;
        break;
      } catch (_) {
        failed++;
        diagSkipped++;
      }
    }
    for (final u in unparsedHandwritten) {
      final path = p.normalize(p.join(s.root, u.path));
      final context = contexts[path];
      if (context == null) continue;
      try {
        final result = await context.currentSession
            .getErrors(path)
            .timeout(const Duration(seconds: 15));
        if (result is ErrorsResult) {
          for (final e in result.diagnostics) {
            final loc = result.lineInfo.getLocation(e.offset);
            final code = e.diagnosticCode.lowerCaseName;
            if (!RegExp(r'^[a-z0-9_]+$').hasMatch(code)) continue;
            diagFacts.add(
              DiagnosticFact(
                u.path,
                code,
                e.severity.name.toLowerCase(),
                loc.lineNumber,
                loc.columnNumber,
                false,
              ),
            );
          }
        } else {
          diagSkipped++;
        }
      } catch (_) {
        diagSkipped++;
      }
    }
    final beforeExtended = index.issues.length;
    try {
      _extendSemantics(index);
    } catch (_) {
      index.issues.removeRange(beforeExtended, index.issues.length);
      index.virtualTargets.clear();
      index.extendedTruncated = true;
      index.extendedFacts = {
        'extendedStatus': 'error',
        'extendedDetail':
            'Extended analysis failed; no complete semantic coverage inferred.',
      };
    }
    index.buildReachability();
    final boundaries = _semanticPolicy(s, 'forbidden_imports');
    if (boundaries is List) {
      final seen = <String>{};
      for (final ref in index.refs) {
        if (!index.resolved.contains(ref.path)) continue;
        final target = index.symbols[ref.target]?.path;
        if (target == null || target == ref.path) continue;
        for (final raw in boundaries) {
          final policy = mapOf(raw), from = policy['from'], to = policy['to'];
          if (from is String &&
              to is String &&
              from.isNotEmpty &&
              to.isNotEmpty &&
              ref.path.startsWith(from) &&
              target.startsWith(to) &&
              seen.add('${ref.path}:$target:$from:$to') &&
              index.room) {
            index.issues.add(
              SemanticIssue(
                'A01-01',
                ref.path,
                ref.offset,
                'Resolved reference to $target crosses configured path boundary $from -> $to (including re-exported declarations).',
                'Review the configured dependency boundary and whether the reference should pass through an approved interface.',
              ),
            );
          }
        }
      }
    }
  } catch (_) {
    failed++;
  } finally {
    if (collection != null) {
      try {
        await collection.dispose();
      } catch (_) {}
    }
  }
  // Do not consume findings from units whose visit failed or was truncated.
  final issues = index.issues
      .where((x) => x.path == 'pubspec.yaml' || index.resolved.contains(x.path))
      .toList();
  final status = index.resolved.isEmpty ? 'not_assessed' : 'partial';
  final unifiedDiag = DiagnosticScan(
    diagFacts,
    'Unified single-pass embedded analyzer diagnostics; host SDK severity/options and lint/plugin equivalence not established. Failed units: $diagSkipped.',
    false,
    false,
  );
  return SemanticScan(
    status: status,
    detail:
        'Embedded analyzer resolved ${index.resolved.length}/${s.units.length} inventoried units; failed $failed, excluded $excluded. Static and local candidate relationships, bounded flow; no complete program proof.',
    resolvedPaths: index.resolved,
    symbols: index.symbols,
    references: index.refs
        .where((r) => index.resolved.contains(r.path))
        .toList(),
    calls: index.calls.where((c) => index.resolved.contains(c.path)).toList(),
    inheritance: index.inheritance
        .where(
          (r) => index.resolved.contains(index.symbols[r['subtype']]?.path),
        )
        .toList(),
    issues: issues,
    primaryRoles: {
      for (final e in index.roles.entries)
        if (index.resolved.contains(e.key)) e.key: e.value,
    },
    packageReferences: {
      for (final e in index.packageReferences.entries)
        e.key: e.value.where(index.resolved.contains).toSet(),
    },
    unresolvedReferences: index.unresolved,
    resolvedExpressions: index.expressions,
    widgetClasses: index.widgets,
    truncated: index.truncated,
    extended: index.extendedFacts,
    embeddedDiagnostics: unifiedDiag,
  );
}
