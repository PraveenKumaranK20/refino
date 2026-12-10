part of 'engines.dart';

// These rules deliberately return candidates/observations, not proof of
// semantic identity, reachability, ownership, or runtime behavior.
const extendedStaticIds = {
  'D02-01',
  'D02-02',
  'D04-01',
  'D04-02',
  'D06-01',
  'D06-02',
  'D08-02',
  'F02-01',
  'F02-02',
  'F03-02',
  'F04-01',
  'F04-02',
  'F05-01',
  'F06-01',
  'F06-02',
  'F08-01',
  'F09-02',
  'F10-02',
  'A01-02',
  'A02-01',
  'A02-02',
  'A03-01',
  'A03-02',
  'A06-02',
  'A08-02',
  'A09-02',
  'A10-01',
  'A10-02',
  'E02-02',
  'E03-01',
  'E06-02',
  'E07-02',
  'E09-01',
  'E10-01',
  'E10-02',
  'Q01-02',
  'Q02-01',
  'Q03-01',
  'Q05-01',
  'Q06-02',
  'Q07-01',
  'Q08-02',
  'Q10-02',
  'P01-02',
  'P03-01',
  'P04-01',
  'P08-01',
};

Iterable<AstNode> nodes(AstNode root, {bool skipClosures = false}) sync* {
  final stack = <AstNode>[root];
  while (stack.isNotEmpty) {
    final n = stack.removeLast();
    yield n;
    if (skipClosures &&
        !identical(n, root) &&
        (n is FunctionExpression || n is FunctionDeclaration))
      continue;
    stack.addAll(n.childEntities.whereType<AstNode>().toList().reversed);
  }
}

bool hasImport(SourceUnit u, String prefix) => u.unit.directives
    .whereType<ImportDirective>()
    .any((d) => d.uri.stringValue?.startsWith(prefix) == true);
bool stateClass(ClassDeclaration c) =>
    RegExp(r'^(?:\w+\.)?State\s*<')
        .hasMatch(c.extendsClause?.superclass.toSource() ?? '');
bool widgetClass(ClassDeclaration c) =>
    stateClass(c) ||
    RegExp(
      r'^(?:\w+\.)?(?:StatelessWidget|StatefulWidget|ConsumerWidget|ConsumerState\b)',
    ).hasMatch(c.extendsClause?.superclass.toSource() ?? '');
Iterable<MethodDeclaration> methods(ClassDeclaration c) =>
    classMembers(c).whereType<MethodDeclaration>();
Iterable<VariableDeclaration> fields(ClassDeclaration c) =>
    classMembers(c)
        .whereType<FieldDeclaration>()
        .where((f) => !f.isStatic)
        .expand((f) => f.fields.variables);
String? simpleType(Expression? n) {
  final raw = constructionName(n);
  if (raw == null) return null;
  return raw.split('<').first.split('.').last;
}

Expression? namedArg(ArgumentList? a, String key) {
  if (a == null) return null;
  for (final n in a.arguments.whereType<NamedArgument>()) {
    if (n.name.lexeme == key) return n.argumentExpression;
  }
  return null;
}

num? literalNumber(Expression? n) => n is IntegerLiteral
    ? n.value
    : n is DoubleLiteral
    ? n.value
    : null;
List<String> stringList(dynamic x) =>
    x is List ? x.whereType<String>().toList() : [];
Map<String, dynamic> extPolicy(Snapshot s) => mapOf(s.policy['engineering']);
num? positive(dynamic x) => x is num && x.isFinite && x > 0 ? x : null;
void candidate(
  Evaluation e,
  String id,
  SourceUnit u,
  AstNode n,
  String text, {
  String severity = 'medium',
  String? recommendation,
}) => e.emit(
  id,
  u.path,
  text,
  source: u,
  offset: n.offset,
  kind: 'candidate',
  severity: severity,
  recommendation: recommendation,
);
void bounded(
  Evaluation e,
  String id,
  String detail,
  void Function() fn, {
  bool applicable = true,
}) => e.run(id, detail, fn, applicable: applicable, partial: true);
void needed(Evaluation e, String id, String detail) =>
    e.set(id, 'not_assessed', detail);

void extendedStatic(Evaluation e) {
  final s = e.s,
      policy = extPolicy(e.s),
      prod = s.source.where((u) => u.production).toList();
  void scan(
    String id,
    String detail,
    void Function(SourceUnit) fn, {
    bool flutter = false,
  }) => bounded(e, id, detail, () {
    for (final u in prod) {
      if (!flutter || hasImport(u, 'package:flutter/')) fn(u);
    }
  }, applicable: !flutter || s.flutter);
  scan(
    'D02-01',
    'Explicit null assertions only; simple guards/flow not fully resolved.',
    (u) {
      for (final n in nodes(u.unit).whereType<PostfixExpression>()) {
        if (n.operator.lexeme != '!') continue;
        final operand = n.operand;
        if (operand is! SimpleIdentifier) continue;
        final m = n.thisOrAncestorOfType<MethodDeclaration>();
        if (m == null ||
            n.offset < m.body.offset ||
            n.offset - m.body.offset > 100000)
          continue;
        final before = u.text.substring(m.body.offset, n.offset);
        final name = RegExp.escape(operand.name);
        if (RegExp(
          '(?:$name\\s*!=\\s*null|$name\\s*==\\s*null|$name\\s+is\\s+)',
        ).hasMatch(before))
          continue;
        candidate(
          e,
          'D02-01',
          u,
          n,
          'Explicit null assertion on an identifier without an earlier textual null/type guard; verify resolved flow.',
        );
      }
    },
  );
  scan(
    'D02-02',
    'Direct cast of jsonDecode/json.decode result only; resolution and provenance not proven.',
    (u) {
      if (!hasImport(u, 'dart:convert')) return;
      for (final n in nodes(u.unit).whereType<AsExpression>()) {
        final x = n.expression;
        if (x is MethodInvocation &&
            (x.methodName.name == 'jsonDecode' ||
                (x.target?.toSource() == 'json' &&
                    x.methodName.name == 'decode')))
          candidate(
            e,
            'D02-02',
            u,
            n,
            'Direct cast of a JSON decoder call; review boundary type validation.',
          );
      }
    },
  );
  for (final id in ['D04-01', 'D04-02']) {
    scan(
      id,
      'Syntactic direct collection call within for body; aliases, mutations and bounds not proven.',
      (u) {
        for (final n in nodes(u.unit).whereType<MethodInvocation>()) {
          final target = n.target;
          if (target is! SimpleIdentifier) continue;
          final loop = n.thisOrAncestorOfType<ForStatement>();
          if (loop == null) continue;
          final head = loop.forLoopParts.toSource();
          final method = n.methodName.name;
          if (id == 'D04-01' &&
              {
                'firstWhere',
                'lastWhere',
                'indexWhere',
                'indexOf',
                'contains',
                'any',
                'every',
              }.contains(method) &&
              !RegExp('\\b${RegExp.escape(target.name)}\\b').hasMatch(head))
            candidate(
              e,
              id,
              u,
              n,
              'Lookup-like method on an identifier inside a for loop; verify collection type and complexity.',
            );
          if (id == 'D04-02' &&
              {
                'add',
                'addAll',
                'remove',
                'removeAt',
                'removeWhere',
                'clear',
                'insert',
                'insertAll',
              }.contains(method) &&
              RegExp('\\bin\\s+${RegExp.escape(target.name)}\\s*\$')
                  .hasMatch(head))
            candidate(
              e,
              id,
              u,
              n,
              'Mutation-like method on the same identifier named as a for-in iterable; verify alias and collection identity.',
            );
        }
      },
    );
  }
  for (final id in ['D06-01', 'P01-02']) {
    scan(
      id,
      'Direct build method call only; no transitive UI call graph or isolate proof.',
      (u) {
        for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
          widgetClass,
        )) {
          for (final m in methods(c).where((x) => x.name.lexeme == 'build')) {
            for (final n in nodes(
              m.body,
              skipClosures: true,
            ).whereType<MethodInvocation>()) {
              final name = n.methodName.name;
              final target = n.target?.toSource() ?? '';
              if (id == 'D06-01' &&
                  hasImport(u, 'dart:convert') &&
                  (name == 'jsonDecode' ||
                      (target == 'json' && name == 'decode')))
                candidate(
                  e,
                  id,
                  u,
                  n,
                  'Synchronous JSON decode directly in build; workload size unknown.',
                );
              if (id == 'P01-02' &&
                  hasImport(u, 'dart:io') &&
                  {
                    'readAsStringSync',
                    'readAsBytesSync',
                    'writeAsStringSync',
                    'writeAsBytesSync',
                    'listSync',
                    'existsSync',
                    'statSync',
                  }.contains(name))
                candidate(
                  e,
                  id,
                  u,
                  n,
                  'Synchronous file-like API call directly in build; verify dart:io target and main-isolate execution.',
                );
            }
          }
        }
      },
      flutter: true,
    );
  }
  scan(
    'D06-02',
    'Inline ReceivePort field and no class dispose/close method; ownership transfer or inherited cleanup not established.',
    (u) {
      if (!hasImport(u, 'dart:isolate')) return;
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        if (!stateClass(c) && !className(c).endsWith('Controller')) continue;
        if (methods(
          c,
        ).any((m) => {'dispose', 'close', 'onClose'}.contains(m.name.lexeme)))
          continue;
        for (final v in fields(c)) {
          if (simpleType(v.initializer) == 'ReceivePort')
            candidate(
              e,
              'D06-02',
              u,
              v,
              'Inline ReceivePort in scoped-owner-like class without a visible cleanup method.',
            );
        }
      }
    },
  );
  scan(
    'D08-02',
    'Map-like cache field with indexed writes and no obvious removal/clear; cache bounds not proven.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        for (final v in fields(c)) {
          final name = v.name.lexeme;
          if (!name.toLowerCase().contains('cache')) continue;
          final pattern = RegExp('\\b${RegExp.escape(name)}\\s*\\[.+?\\]\\s*=');
          final text = c.toSource();
          if (pattern.hasMatch(text) &&
              !RegExp(
                '\\b${RegExp.escape(name)}\\.(?:remove|removeWhere|clear)\\s*\\(',
              ).hasMatch(text))
            candidate(
              e,
              'D08-02',
              u,
              v,
              'Cache-named field receives indexed writes; no direct removal or clear detected in class.',
            );
        }
      }
    },
  );
  // Widget and lifecycle rules.
  for (final id in ['F03-02', 'F04-02', 'F08-01']) {
    scan(
      id,
      'Inline owned-resource pattern in a State-like class with no dispose override. Delegation and resolved identity not established.',
      (u) {
        for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
          stateClass,
        )) {
          if (methods(c).any((m) => m.name.lexeme == 'dispose')) continue;
          for (final v in fields(c)) {
            final init = v.initializer;
            final match = id == 'F03-02'
                ? init is MethodInvocation && init.methodName.name == 'listen'
                : simpleType(init) ==
                      (id == 'F04-02'
                          ? 'AppLifecycleListener'
                          : 'AnimationController');
            if (match)
              candidate(
                e,
                id,
                u,
                v,
                'Scoped resource-like field has no dispose override in its declaring class. Verify ownership and cleanup.',
              );
          }
        }
      },
      flutter: true,
    );
  }
  scan(
    'F04-01',
    'Direct binding observer registration in a State-like class with no dispose override.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
        stateClass,
      )) {
        if (methods(c).any((m) => m.name.lexeme == 'dispose')) continue;
        for (final n in nodes(c).whereType<MethodInvocation>()) {
          if (n.methodName.name == 'addObserver' &&
              n.target?.toSource() == 'WidgetsBinding.instance' &&
              n.argumentList.arguments.any((a) => a is ThisExpression))
            candidate(
              e,
              'F04-01',
              u,
              n,
              'WidgetsBinding observer-like registration of this; no dispose override found.',
            );
        }
      }
    },
    flutter: true,
  );
  scan(
    'F02-01',
    'Direct children list reuses same simple key identifier declared with GlobalKey-like constructor; runtime sibling identity not proven.',
    (u) {
      final keys = nodes(u.unit)
          .whereType<VariableDeclaration>()
          .where((v) => simpleType(v.initializer) == 'GlobalKey')
          .map((v) => v.name.lexeme)
          .toSet();
      for (final list in nodes(u.unit).whereType<ListLiteral>()) {
        final parent = list.parent;
        if (parent is! NamedArgument || parent.name.lexeme != 'children')
          continue;
        final seen = <String>{};
        for (final child in list.elements.whereType<Expression>()) {
          final k = namedArg(constructionArguments(child), 'key');
          if (k is SimpleIdentifier &&
              keys.contains(k.name) &&
              !seen.add(k.name))
            candidate(
              e,
              'F02-01',
              u,
              k,
              'Same GlobalKey-like identifier appears in two direct children of one literal list.',
            );
        }
      }
    },
    flutter: true,
  );
  scan(
    'F02-02',
    'Index-like ValueKey plus reorder/filter operation in same State-like class; list and state identity not proven.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
        stateClass,
      )) {
        final calls = nodes(c).whereType<MethodInvocation>().toList();
        if (!calls.any(
          (n) => {
            'sort',
            'removeAt',
            'insert',
            'removeWhere',
          }.contains(n.methodName.name),
        ))
          continue;
        for (final n in nodes(c).whereType<Expression>()) {
          if (simpleType(n) != 'ValueKey') continue;
          final args = constructionArguments(n)?.arguments;
          if (args != null &&
              args.length == 1 &&
              {'index', 'i'}.contains(args.first.toSource()))
            candidate(
              e,
              'F02-02',
              u,
              n,
              'Index-like ValueKey in class with list reorder/mutation-like operation; verify stable item identity.',
            );
        }
      }
    },
    flutter: true,
  );
  scan(
    'F05-01',
    'Direct child Expanded/Flexible under a known non-Flex constructor; no indirect parent traversal.',
    (u) {
      for (final n in nodes(u.unit).whereType<Expression>()) {
        if (!{
          'Padding',
          'Center',
          'Align',
          'SizedBox',
          'Container',
          'DecoratedBox',
          'Stack',
          'Positioned',
        }.contains(simpleType(n)))
          continue;
        final child = namedArg(constructionArguments(n), 'child');
        if ({'Expanded', 'Flexible'}.contains(simpleType(child)))
          candidate(
            e,
            'F05-01',
            u,
            child!,
            'Flex parent-data widget appears directly under a non-Flex widget-like constructor. Validate actual render parent.',
          );
      }
    },
    flutter: true,
  );
  scan(
    'F06-01',
    'Direct setState invocation in State.build; nested closures excluded.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
        stateClass,
      )) {
        for (final m in methods(c).where((m) => m.name.lexeme == 'build')) {
          for (final n in nodes(
            m.body,
            skipClosures: true,
          ).whereType<MethodInvocation>()) {
            if (n.methodName.name == 'setState' &&
                (n.target == null || n.target is ThisExpression))
              candidate(
                e,
                'F06-01',
                u,
                n,
                'Direct setState-like invocation during build execution.',
              );
          }
        }
      }
    },
    flutter: true,
  );
  scan(
    'F06-02',
    'Direct saveLayer call inside CustomPainter-like paint method; no performance measurement.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        if (c.extendsClause?.superclass.toSource() != 'CustomPainter') continue;
        for (final m in methods(c).where((m) => m.name.lexeme == 'paint')) {
          for (final n in nodes(
            m.body,
            skipClosures: true,
          ).whereType<MethodInvocation>()) {
            if (n.methodName.name == 'saveLayer')
              candidate(
                e,
                'F06-02',
                u,
                n,
                'saveLayer-like call in paint; verify blending need and measure frame cost.',
              );
          }
        }
      }
    },
    flutter: true,
  );
  scan(
    'F09-02',
    'Same-method await followed by direct setState; any intervening mounted reference causes abstention.',
    (u) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
        stateClass,
      )) {
        for (final m in methods(c)) {
          final ns = nodes(m.body, skipClosures: true).toList();
          final awaits = ns.whereType<AwaitExpression>().toList();
          for (final n in ns.whereType<MethodInvocation>()) {
            if (n.methodName.name != 'setState' ||
                (n.target != null && n.target is! ThisExpression))
              continue;
            final previous = awaits.where((a) => a.end < n.offset).toList();
            if (previous.isEmpty) continue;
            final end = previous
                .map((a) => a.end)
                .reduce((a, b) => a > b ? a : b);
            if (RegExp(r'\bmounted\b')
                .hasMatch(u.text.substring(end, n.offset)))
              continue;
            candidate(
              e,
              'F09-02',
              u,
              n,
              'Direct setState-like call after await with no intervening mounted reference; verify control flow and cancellation.',
            );
          }
        }
      }
    },
    flutter: true,
  );
  // Compatibility matrix across full SDK/Flutter/generator combinations remains provisional.
  if (e.wants('F10-02')) {
    e.set(
      'F10-02',
      'partial',
      'Full cross-SDK/analyzer compatibility matrix is provisional in this alpha release.',
    );
    e.emit(
      'F10-02',
      'pubspec.yaml',
      'Embedded analyzer (^14.0.0) compatibility across all consumer SDK/generator combinations has not yet been certified.',
      kind: 'observation',
      severity: 'info',
    );
  }
  extendedStructure(e, prod, policy);
  extendedEcosystem(e, prod, policy);
  extendedQuality(e, prod, policy);
}

void extendedStructure(
  Evaluation e,
  List<SourceUnit> prod,
  Map<String, dynamic> policy,
) {
  final s = e.s;
  final graph = <String, Set<String>>{}, incoming = <String, Set<String>>{};
  for (final edge in importEdges(s)) {
    final t = localTarget(s, edge);
    if (t != null) {
      graph.putIfAbsent(edge.source.path, () => {}).add(t);
      incoming.putIfAbsent(t, () => {}).add(edge.source.path);
    }
  }
  bounded(e, 'A01-02', 'Path and import-graph indicators only; no forced architecture label.', () {
    final paths = prod.map((u) => u.path).toList();
    final features = paths.where((x) => x.startsWith('lib/features/')).length;
    final layers = paths
        .where(
          (x) => RegExp(
            r'^lib/(data|domain|presentation|ui|services|controllers)/',
          ).hasMatch(x),
        )
        .length;
    final nested = paths
        .where(
          (x) =>
              RegExp(r'^lib/features/[^/]+/(data|domain|presentation)/')
                  .hasMatch(x),
        )
        .length;
    final linked = graph.entries
        .where(
          (x) =>
              x.key.startsWith('lib/') &&
              x.value.any((v) => v.startsWith('lib/')),
        )
        .length;
    if (paths.length < 4 || linked == 0) {
      needed(
        e,
        'A01-02',
        'Insufficient path and local graph evidence for architecture classification.',
      );
      return;
    }
    final label = features >= 3 && nested >= 2 && features > layers * 2
        ? 'feature-first layered candidate'
        : layers >= 3 && layers > features * 2
        ? 'layer-first candidate'
        : 'hybrid or unknown';
    e.emit(
      'A01-02',
      'lib/',
      'Architecture observation: $label; feature paths $features, top-level layer paths $layers, local graph sources $linked.',
      kind: 'observation',
      severity: 'info',
    );
  });
  bounded(e, 'A02-01', 'Constructor parameter type names of uniquely named service/repository classes; no resolved constructor injection or lazy-boundary proof.', () {
    final classes = <String, ({SourceUnit u, ClassDeclaration c})>{},
        duplicates = <String>{};
    for (final u in prod) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        final name = className(c);
        if (!{'service', 'repository'}.contains(roleFor(name))) continue;
        if (classes.containsKey(name)) duplicates.add(name);
        classes[name] = (u: u, c: c);
      }
    }
    for (final n in duplicates) {
      classes.remove(n);
    }
    final deps = <String, Set<String>>{};
    for (final entry in classes.entries) {
      for (final ctor in classMembers(
        entry.value.c,
      ).whereType<ConstructorDeclaration>()) {
        for (final param in ctor.parameters.parameters) {
          final tokens = tokenValues(param);
          for (final t in tokens.where(classes.containsKey)) {
            if (t != entry.key) deps.putIfAbsent(entry.key, () => {}).add(t);
          }
        }
      }
    }
    for (final cycle in stronglyConnected(deps).where((c) => c.length > 1)) {
      final v = classes[cycle.first]!;
      candidate(
        e,
        'A02-01',
        v.u,
        v.c,
        'Constructor type-name cycle candidate across ${cycle.length} service-like classes.',
      );
    }
  });
  bounded(e, 'A02-02', 'Static mutable field with visible writes in two distinct feature directories; no resolved symbol or synchronization proof.', () {
    final writes = <String, Set<String>>{};
    final pattern = RegExp(
      r'\b([A-Za-z_$][\w$]*)\.([A-Za-z_$][\w$]*)\s*(?:=(?!=)|\+=|-=|\+\+|--)',
    );
    for (final u in prod) {
      final feature = featureOf(u.path);
      if (feature == null) continue;
      for (final m in pattern.allMatches(u.text)) {
        writes.putIfAbsent('${m[1]}.${m[2]}', () => {}).add(feature);
      }
    }
    for (final u in prod) {
      for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
        for (final f in classMembers(c).whereType<FieldDeclaration>().where(
          (f) => f.isStatic && !f.fields.isFinal && !f.fields.isConst,
        )) {
          for (final v in f.fields.variables) {
            final owners = writes['${className(c)}.${v.name.lexeme}'];
            if (owners != null && owners.length >= 2)
              candidate(
                e,
                'A02-02',
                u,
                v,
                'Static mutable field has write-like references in ${owners.length} features; verify shared ownership.',
              );
          }
        }
      }
    }
  });
  for (final id in ['A03-01', 'A10-02']) {
    final names = stringList(
      policy[id == 'A03-01' ? 'persistence_calls' : 'business_calls'],
    );
    if (names.isEmpty) {
      needed(
        e,
        id,
        'Configure engineering.${id == 'A03-01' ? 'persistence_calls' : 'business_calls'} with exact call names and review allowed UI boundaries.',
      );
      continue;
    }
    bounded(e, id, 'Explicit call-name policy, widget-like class, direct calls only; semantic identity not proven.', () {
      for (final u in prod) {
        for (final c in u.unit.declarations.whereType<ClassDeclaration>().where(
          widgetClass,
        )) {
          for (final n in nodes(c).whereType<MethodInvocation>()) {
            final name =
                '${n.target == null ? '' : '${n.target!.toSource()}.'}${n.methodName.name}';
            if (names.contains(name))
              candidate(
                e,
                id,
                u,
                n,
                'Configured boundary call occurs in widget-like class; verify architectural exception.',
              );
          }
        }
      }
    });
  }
  for (final id in ['A03-02', 'A09-02']) {
    bounded(e, id, 'Minimum 60 body tokens, normalized identifier/literal mapping; exact normalized shape only, not semantic equivalence.', () {
      final groups =
          <
            String,
            ({
              SourceUnit u,
              FunctionBody body,
              String original,
              String identKey,
            })
          >{};
      for (final u in prod) {
        u.unit.accept(
          _FunctionChecks((body) {
            final tokens = tokenValues(body);
            if (tokens.length < 60) return;
            final identKey = normalizedTokens(tokens, false);
            final key = id == 'A09-02'
                ? normalizedTokens(tokens, true)
                : identKey;
            final original = sha256
                .convert(utf8.encode(jsonEncode(tokens)))
                .toString();
            final first = groups[key];
            if (first == null) {
              groups[key] = (
                u: u,
                body: body,
                original: original,
                identKey: identKey,
              );
              return;
            }
            if (first.original == original) return;
            if (id == 'A09-02' && first.identKey == identKey) return;
            candidate(
              e,
              id,
              u,
              body,
              'Normalized body matches another substantial body at ${first.u.path}:${first.u.line(first.body.offset)}; review behavior before extracting.',
            );
          }),
        );
      }
    });
  }
  bounded(e, 'A06-02', 'Literal incoming/outgoing graph for shared/common/core folders and feature-first paths only.', () {
    for (final u in prod.where(
      (u) => RegExp(r'^lib/(shared|common|core)/').hasMatch(u.path),
    )) {
      final owners = (incoming[u.path] ?? <String>{})
          .map(featureOf)
          .whereType<String>()
          .toSet();
      final outgoing = (graph[u.path] ?? <String>{})
          .map(featureOf)
          .whereType<String>()
          .toSet();
      if (owners.length == 1 && outgoing.contains(owners.single))
        candidate(
          e,
          'A06-02',
          u,
          u.unit,
          'Shared file has one known feature consumer and a dependency back into that feature; review ownership.',
        );
    }
  });
  final roots = stringList(policy['application_entrypoints']);
  if (roots.isEmpty ||
      !s.complete ||
      roots.any((r) => !s.files.containsKey(r))) {
    needed(
      e,
      'A08-02',
      'Complete inventory and explicit engineering.application_entrypoints required; libraries/public APIs and dynamic registration must be reviewed.',
    );
  } else {
    bounded(e, 'A08-02', 'Reachability from explicit application roots plus test/bin roots; includes literal part edges and available resolved references; not dynamic/FFI use.', () {
      final local = {
        for (final x in graph.entries) x.key: {...x.value},
      };
      for (final u in s.source) {
        for (final d in u.unit.directives.whereType<PartDirective>()) {
          final raw = d.uri.stringValue;
          if (raw == null) continue;
          final t = localTarget(s, ImportEdge(u, raw, d.offset));
          if (t != null) local.putIfAbsent(u.path, () => {}).add(t);
        }
      }
      final sem = e.semantics;
      if (sem != null && !sem.truncated) {
        for (final ref in sem.references) {
          final target = sem.symbols[ref.target]?.path;
          if (target != null && target != ref.path)
            local.putIfAbsent(ref.path, () => {}).add(target);
        }
      }
      final seen = <String>{},
          stack = <String>[
            ...roots,
            ...s.units
                .where(
                  (u) =>
                      u.path.startsWith('test/') || u.path.startsWith('bin/'),
                )
                .map((u) => u.path),
          ];
      while (stack.isNotEmpty) {
        final x = stack.removeLast();
        if (seen.add(x)) stack.addAll(local[x] ?? <String>{});
      }
      for (final u in prod.where(
        (u) => u.path.startsWith('lib/src/') && !seen.contains(u.path),
      ))
        candidate(
          e,
          'A08-02',
          u,
          u.unit,
          'Internal lib/src file not reached from declared roots in literal graph; review dynamic/generated entry points before deletion.',
        );
    });
  }
  final adapters = mapOf(policy['state_adapters']);
  if (adapters.isEmpty) {
    needed(
      e,
      'A10-01',
      'Configure engineering.state_adapters with package, exact supported version, class base, cleanup method.',
    );
  } else {
    bounded(e, 'A10-01', 'Explicit versioned state adapter, direct base type and cleanup method presence only.', () {
      final locked = lockedPackages(s);
      for (final item in adapters.entries) {
        final spec = mapOf(item.value),
            base = spec['base'],
            cleanup = spec['cleanup'],
            version = spec['version'];
        if (base is! String ||
            cleanup is! String ||
            version is! String ||
            locked[item.key]?['version'] != version)
          continue;
        for (final u in prod.where(
          (u) => hasImport(u, 'package:${item.key}/'),
        )) {
          for (final c in u.unit.declarations.whereType<ClassDeclaration>()) {
            if (c.extendsClause?.superclass.toSource().split('<').first !=
                    base ||
                methods(c).any((m) => m.name.lexeme == cleanup))
              continue;
            candidate(
              e,
              'A10-01',
              u,
              c,
              'Class matches configured state adapter and lacks direct cleanup override; verify whether framework owns lifecycle.',
            );
          }
        }
      }
    });
  }
}

String? featureOf(String path) {
  final m = RegExp(r'^lib/features/([^/]+)/').firstMatch(path);
  return m?.group(1);
}

String normalizedTokens(List<String> tokens, bool parameterized) {
  final ids = <String, int>{};
  final fixed = {
    'if',
    'else',
    'for',
    'while',
    'do',
    'return',
    'throw',
    'try',
    'catch',
    'finally',
    'switch',
    'case',
    'break',
    'continue',
    'final',
    'var',
    'const',
    'true',
    'false',
    'null',
    'new',
    'this',
    'super',
    'await',
    'yield',
    'in',
    'is',
    'as',
    'void',
    'int',
    'double',
    'String',
    'bool',
    'dynamic',
    'num',
  };
  final out = <String>[];
  for (final t in tokens) {
    if (RegExp(r'^(?:[0-9]|["\x27])').hasMatch(t)) {
      out.add(parameterized ? '#literal' : t);
    } else if (RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(t) &&
        !fixed.contains(t)) {
      out.add('#id${ids.putIfAbsent(t, () => ids.length)}');
    } else {
      out.add(t);
    }
  }
  return sha256.convert(utf8.encode(jsonEncode(out))).toString();
}

Map<String, Map<String, dynamic>> lockedPackages(Snapshot s) {
  final raw = s.files['pubspec.lock'];
  if (raw == null) return {};
  final packages = mapOf(mapOf(loadYaml(raw))['packages']);
  return {for (final x in packages.entries) x.key: mapOf(x.value)};
}

void extendedEcosystem(
  Evaluation e,
  List<SourceUnit> prod,
  Map<String, dynamic> policy,
) {
  final s = e.s, edges = importEdges(s);
  final devOnly = stringList(policy['dev_only_packages']);
  if (devOnly.isEmpty || !s.complete) {
    needed(
      e,
      'E02-02',
      'Complete inventory and explicitly reviewed engineering.dev_only_packages needed; package hooks and native obligations are not inferred.',
    );
  } else {
    bounded(e, 'E02-02', 'Configured dev-only packages with references confined to test/tool or build sources.', () {
      for (final name in devOnly.where(s.deps.containsKey)) {
        final refs = edges.where((x) => packageOf(x.uri) == name).toList();
        if (refs.isNotEmpty &&
            refs.every(
              (x) =>
                  RegExp(r'^(test|integration_test|tool|benchmark)/')
                      .hasMatch(x.source.path),
            ))
          e.emit(
            'E02-02',
            'pubspec.yaml',
            'Configured dev-only package $name is declared in production dependencies; all observed references are development scopes.',
            kind: 'candidate',
            severity: 'low',
          );
      }
    });
  }
  final taxonomy = mapOf(policy['package_capabilities']);
  if (taxonomy.isEmpty) {
    needed(
      e,
      'E03-01',
      'Configure version-reviewed engineering.package_capabilities, mapping capabilities to package names.',
    );
  } else {
    bounded(e, 'E03-01', 'Explicit capability taxonomy and observed production imports; equivalent behavior not proven.', () {
      final used = edges
          .where((x) => x.source.production)
          .map((x) => packageOf(x.uri))
          .whereType<String>()
          .toSet();
      for (final group in taxonomy.values) {
        final names = stringList(group)
            .where((n) => s.deps.containsKey(n) && used.contains(n))
            .toSet();
        if (names.length > 1)
          e.emit(
            'E03-01',
            'pubspec.yaml',
            '${names.length} imported production dependencies share a configured capability: ${(names.toList()..sort()).join(', ')}.',
            kind: 'candidate',
            severity: 'low',
          );
      }
    });
  }
  // Native checks use conservative source patterns only, never infer behavior from absence of a string alone.
  final native = s.files.entries
      .where(
        (x) => RegExp(r'^(android|ios)/.*\.(kt|java|swift|m)$').hasMatch(x.key),
      )
      .toList();
  for (final id in ['E06-02', 'E07-02']) {
    if (!s.flutter) {
      e.set(id, 'not_applicable', 'Flutter dependency not detected.');
      continue;
    }
    if (native.isEmpty) {
      needed(e, id, 'No supported native source files inventoried.');
      continue;
    }
    bounded(e, id, 'Bounded native source patterns; comments, dispatch, asynchronous transfer and variant reachability are not semantically resolved.', () {
      for (final x in native) {
        final src = stripNativeComments(x.value);
        if (id == 'E06-02' &&
            RegExp(r'\bonAttachedToEngine\b').hasMatch(src) &&
            RegExp(r'\.setMethodCallHandler\s*\(\s*this\s*\)').hasMatch(src) &&
            !RegExp(r'\bonDetachedFromEngine\b').hasMatch(src))
          e.emit(
            id,
            x.key,
            'Engine-attach handler registration with no visible detach override in this source file.',
            kind: 'candidate',
            severity: 'medium',
          );
        if (id == 'E07-02') {
          final empty = RegExp(
            r'\b(?:else|default)\s*(?::|\{)\s*(?:return\s*;?)?\s*\}',
          );
          if (RegExp(r'\bonMethodCall\s*\(').hasMatch(src) &&
              RegExp(r'\bresult\s*\.\s*(?:success|error|notImplemented)\s*\(')
                  .hasMatch(src) &&
              empty.hasMatch(src))
            e.emit(
              id,
              x.key,
              'Native method handler has an empty/default-return-like branch alongside result completion calls; review whether every dispatch completes exactly once.',
              kind: 'candidate',
              severity: 'medium',
            );
        }
      }
    });
  }
  final apple = policy['ios_plist'], purpose = mapOf(policy['ios_usage_keys']);
  if (!s.directories.contains('ios'))
    e.set('E09-01', 'not_applicable', 'iOS target not inventoried.');
  else if (apple is! String || !s.files.containsKey(apple) || purpose.isEmpty) {
    needed(
      e,
      'E09-01',
      'Configure engineering.ios_plist and ios_usage_keys mapping package names to required keys; select effective target evidence.',
    );
  } else {
    bounded(e, 'E09-01', 'Selected XML plist and explicit package-to-purpose-key policy; effective target and API reachability unverified.', () {
      final doc = XmlDocument.parse(s.files[apple]!);
      final dicts = doc.findAllElements('dict');
      final dict = dicts.isEmpty ? null : dicts.first;
      if (dict == null) {
        needed(e, 'E09-01', 'Selected plist has no XML dictionary.');
        return;
      }
      final elements = dict.childElements.toList();
      final values = <String, String>{};
      for (var i = 0; i + 1 < elements.length; i++) {
        if (elements[i].name.local == 'key' &&
            elements[i + 1].name.local == 'string')
          values[elements[i].innerText] = elements[i + 1].innerText;
      }
      final imports = edges
          .where((x) => x.source.production)
          .map((x) => packageOf(x.uri))
          .toSet();
      for (final x in purpose.entries.where((x) => imports.contains(x.key))) {
        for (final k in stringList(x.value)) {
          if ((values[k] ?? '').trim().isEmpty)
            e.emit(
              'E09-01',
              apple,
              'Purpose description missing or empty for configured protected API package ${x.key}.',
              kind: 'candidate',
              severity: 'medium',
            );
        }
      }
    });
  }
  final manifest = s.policy['release_manifest'],
      permissions = mapOf(policy['android_permissions']);
  for (final id in ['E10-01', 'E10-02']) {
    if (!s.directories.contains('android')) {
      e.set(id, 'not_applicable', 'Android target not inventoried.');
      continue;
    }
    if (manifest is! String ||
        !s.files.containsKey(manifest) ||
        permissions.isEmpty) {
      needed(
        e,
        id,
        'Selected release_manifest XML and engineering.android_permissions mapping package names to required permissions needed.',
      );
      continue;
    }
    bounded(e, id, 'Explicit API-to-permission mapping, literal package imports and selected manifest; actual runtime use and merged provenance not proven.', () {
      final doc = XmlDocument.parse(s.files[manifest]!);
      final present = doc
          .findAllElements('uses-permission')
          .map(
            (x) => x.getAttribute(
              'name',
              namespaceUri: 'http://schemas.android.com/apk/res/android',
            ),
          )
          .whereType<String>()
          .toSet();
      final used = edges
          .where((x) => x.source.production)
          .map((x) => packageOf(x.uri))
          .toSet();
      final known = permissions.values.expand(stringList).toSet();
      final expected = permissions.entries
          .where((x) => used.contains(x.key))
          .expand((x) => stringList(x.value))
          .toSet();
      final diff = id == 'E10-01'
          ? expected.difference(present)
          : present.intersection(known).difference(expected);
      for (final v in diff) {
        if (!RegExp(r'^[A-Za-z0-9_.]+$').hasMatch(v)) continue;
        e.emit(
          id,
          manifest,
          id == 'E10-01'
              ? 'Configured required permission $v absent from selected manifest.'
              : 'Configured sensitive permission $v has no matching known package use in scanned imports.',
          kind: 'candidate',
          severity: id == 'E10-01' ? 'medium' : 'low',
        );
      }
    });
  }
}

String stripNativeComments(String text) =>
    text.replaceAll(RegExp(r'/\*[\s\S]*?\*/|//[^\n]*'), '');

void extendedQuality(
  Evaluation e,
  List<SourceUnit> prod,
  Map<String, dynamic> policy,
) {
  final s = e.s;
  final widgetUnits = prod
      .where((u) => hasImport(u, 'package:flutter/'))
      .toList();
  final roles = mapOf(policy['component_style_roles']);
  if (roles.isEmpty) {
    needed(
      e,
      'Q01-02',
      'Configure engineering.component_style_roles mapping widget constructor names to comparable literal named arguments.',
    );
  } else {
    bounded(e, 'Q01-02', 'Explicit same-role constructor/argument policy; compare literal numeric or color constructor shapes only.', () {
      final seen = <String, ({SourceUnit u, Expression arg, String hash})>{};
      for (final u in widgetUnits) {
        for (final n in nodes(u.unit).whereType<Expression>()) {
          final type = simpleType(n);
          if (type == null || !roles.containsKey(type)) continue;
          for (final field in stringList(roles[type])) {
            final v = namedArg(constructionArguments(n), field);
            if (v == null ||
                (literalNumber(v) == null && simpleType(v) != 'Color'))
              continue;
            final hash = sha256.convert(utf8.encode(v.toSource())).toString();
            final key = '$type:$field';
            final first = seen[key];
            if (first == null) {
              seen[key] = (u: u, arg: v, hash: hash);
            } else if (first.hash != hash) {
              candidate(
                e,
                'Q01-02',
                u,
                v,
                'Configured component style has a different literal value from peer ${first.u.path}:${first.u.line(first.arg.offset)}.',
                severity: 'low',
              );
            }
          }
        }
      }
    }, applicable: s.flutter);
  }
  final sizes = policy['font_sizes'];
  final width = positive(policy['narrow_viewport_width']);
  for (final id in ['Q02-01', 'Q03-01']) {
    if (!s.flutter) {
      e.set(id, 'not_applicable', 'Flutter dependency not detected.');
      continue;
    }
    if (id == 'Q02-01' && (sizes is! List || sizes.whereType<num>().isEmpty) ||
        id == 'Q03-01' && width == null) {
      needed(
        e,
        id,
        'Explicit engineering.${id == 'Q02-01' ? 'font_sizes' : 'narrow_viewport_width'} policy required.',
      );
      continue;
    }
    bounded(e, id, 'Literal constructor dimensions only; text scaling, parent constraints and conditional layouts are not established.', () {
      for (final u in widgetUnits) {
        for (final n in nodes(u.unit).whereType<Expression>()) {
          final type = simpleType(n);
          if (id == 'Q02-01' && type == 'TextStyle') {
            final a = namedArg(constructionArguments(n), 'fontSize');
            final v = literalNumber(a);
            if (v != null && !(sizes as List).contains(v))
              candidate(
                e,
                id,
                u,
                a!,
                'Literal fontSize $v falls outside configured typography scale.',
                severity: 'low',
              );
          }
          if (id == 'Q03-01' &&
              {'Container', 'SizedBox', 'ConstrainedBox'}.contains(type)) {
            final a = namedArg(constructionArguments(n), 'width');
            final v = literalNumber(a);
            if (v != null && v > width!)
              candidate(
                e,
                id,
                u,
                a!,
                'Literal width $v exceeds configured narrow viewport width $width; review constraints and adaptive branches.',
              );
          }
        }
      }
    });
  }
  bounded(e, 'Q05-01', 'Duplicate literal string keys in a single routes map passed to app-like constructor; active registry identity not resolved.', () {
    for (final u in widgetUnits) {
      for (final n in nodes(u.unit).whereType<Expression>()) {
        if (!{
          'MaterialApp',
          'CupertinoApp',
          'WidgetsApp',
        }.contains(simpleType(n)))
          continue;
        final routes = namedArg(constructionArguments(n), 'routes');
        if (routes is! SetOrMapLiteral) continue;
        final seen = <String>{};
        for (final item in routes.elements.whereType<MapLiteralEntry>()) {
          final key = item.key;
          if (key is SimpleStringLiteral && !seen.add(key.value))
            candidate(
              e,
              'Q05-01',
              u,
              key,
              'Duplicate literal route key in a single application routes map; value withheld.',
            );
        }
      }
    }
  }, applicable: s.flutter);
  if (policy['require_dio_timeouts'] != true) {
    needed(
      e,
      'Q06-02',
      'Enable engineering.require_dio_timeouts for bounded Dio BaseOptions review.',
    );
  } else {
    bounded(e, 'Q06-02', 'Inline Dio BaseOptions requires finite connect/receive timeout syntax; later mutation/interceptors not resolved.', () {
      for (final u in prod.where((u) => hasImport(u, 'package:dio/'))) {
        for (final n in nodes(u.unit).whereType<Expression>()) {
          if (simpleType(n) != 'BaseOptions') continue;
          final a = constructionArguments(n);
          if (namedArg(a, 'connectTimeout') == null ||
              namedArg(a, 'receiveTimeout') == null)
            candidate(
              e,
              'Q06-02',
              u,
              n,
              'BaseOptions-like construction lacks explicit connectTimeout or receiveTimeout; review effective client configuration.',
            );
        }
      }
    });
  }
  final sensitive = stringList(policy['sensitive_identifiers']);
  final sinks = stringList(policy['unapproved_storage_calls']);
  if (sensitive.isEmpty || sinks.isEmpty) {
    needed(
      e,
      'Q07-01',
      'Configure engineering.sensitive_identifiers and unapproved_storage_calls for bounded direct-argument flow review.',
    );
  } else {
    bounded(e, 'Q07-01', 'Exact configured sink and direct identifier argument only; no inferred taint propagation.', () {
      for (final u in prod) {
        for (final n in nodes(u.unit).whereType<MethodInvocation>()) {
          final name =
              '${n.target == null ? '' : '${n.target!.toSource()}.'}${n.methodName.name}';
          if (!sinks.contains(name)) continue;
          for (final a in n.argumentList.arguments) {
            final x = a.argumentExpression;
            if (x is SimpleIdentifier && sensitive.contains(x.name))
              candidate(
                e,
                'Q07-01',
                u,
                x,
                'Configured sensitive identifier passed directly to a configured unapproved storage call; value withheld.',
                severity: 'high',
              );
          }
        }
      }
    });
  }
  bounded(e, 'Q08-02', 'dart:io import and syntactic assignment of unconditional true callback; effective release path not proven.', () {
    for (final u in prod.where((u) => hasImport(u, 'dart:io'))) {
      for (final n in nodes(u.unit).whereType<AssignmentExpression>()) {
        if (!n.leftHandSide.toSource().endsWith('.badCertificateCallback'))
          continue;
        final value = n.rightHandSide;
        if (value is! FunctionExpression) continue;
        final body = value.body;
        if (body is ExpressionFunctionBody &&
                body.expression is BooleanLiteral &&
                (body.expression as BooleanLiteral).value ||
            body is BlockFunctionBody &&
                body.block.statements.length == 1 &&
                body.block.statements.first is ReturnStatement &&
                ((body.block.statements.first as ReturnStatement).expression
                    is BooleanLiteral) &&
                ((body.block.statements.first as ReturnStatement).expression
                        as BooleanLiteral)
                    .value)
          candidate(
            e,
            'Q08-02',
            u,
            n,
            'Certificate callback-like assignment unconditionally returns true; verify target and release reachability.',
            severity: 'high',
          );
      }
    }
  });
  final localized = stringList(policy['localized_paths']);
  if (localized.isEmpty) {
    needed(
      e,
      'Q10-02',
      'Configure engineering.localized_paths for user-facing literal text review.',
    );
  } else {
    bounded(e, 'Q10-02', 'Literal Text constructor argument within configured paths; intended nonlocalized labels and translation adapters not resolved.', () {
      for (final u in widgetUnits.where(
        (u) => localized.any(u.path.startsWith),
      )) {
        for (final n in nodes(u.unit).whereType<Expression>()) {
          if (simpleType(n) != 'Text') continue;
          final args = constructionArguments(n)?.arguments;
          if (args == null || args.isEmpty) continue;
          final x = args.first;
          if (x is SimpleStringLiteral &&
              RegExp(r'[A-Za-z]{2,}').hasMatch(x.value))
            candidate(
              e,
              'Q10-02',
              u,
              x,
              'User-facing text-like literal in configured localized scope; text withheld.',
              severity: 'low',
            );
        }
      }
    }, applicable: s.flutter);
  }
  bounded(e, 'P03-01', 'ListView children directly supplied by toList call or for element; bounds and actual laziness not proven.', () {
    for (final u in widgetUnits) {
      for (final n in nodes(u.unit).whereType<Expression>()) {
        if (simpleType(n) != 'ListView') continue;
        final child = namedArg(constructionArguments(n), 'children');
        if (child is MethodInvocation && child.methodName.name == 'toList' ||
            child is ListLiteral && child.elements.any((x) => x is ForElement))
          candidate(
            e,
            'P03-01',
            u,
            child!,
            'Eager children materialization-like pattern; consider builder for large or unbounded inputs.',
          );
      }
    }
  }, applicable: s.flutter);
  final minPeriod = positive(policy['minimum_periodic_seconds']);
  if (minPeriod == null) {
    needed(
      e,
      'P04-01',
      'Configure engineering.minimum_periodic_seconds; no universal background scheduling threshold.',
    );
  } else {
    bounded(e, 'P04-01', 'Literal Timer.periodic(Duration(seconds: n)) only; background execution and cancellation not resolved.', () {
      for (final u in prod.where((u) => hasImport(u, 'dart:async'))) {
        for (final n in nodes(u.unit).whereType<Expression>()) {
          final args = constructionArguments(n);
          if (args == null || args.arguments.isEmpty) continue;
          final type = n is InstanceCreationExpression
              ? n.constructorName.toSource()
              : n is MethodInvocation
              ? '${n.target?.toSource()}.${n.methodName.name}'
              : '';
          if (type != 'Timer.periodic') continue;
          final d = args.arguments.first.argumentExpression;
          if (simpleType(d) != 'Duration') continue;
          final seconds = literalNumber(
            namedArg(constructionArguments(d), 'seconds'),
          );
          if (seconds != null && seconds < minPeriod)
            candidate(
              e,
              'P04-01',
              u,
              n,
              'Literal periodic timer interval $seconds s below configured minimum $minPeriod s.',
            );
        }
      }
    });
  }
  final workflows = stringList(policy['ci_workflows']),
      required = stringList(policy['ci_required_commands']);
  if (workflows.isEmpty ||
      required.isEmpty ||
      workflows.any((x) => !s.files.containsKey(x))) {
    needed(
      e,
      'P08-01',
      'Configure engineering.ci_workflows (in-snapshot GitHub Actions YAML paths) and ci_required_commands.',
    );
  } else {
    bounded(e, 'P08-01', 'Selected GitHub Actions jobs/steps/run string inventory; external actions and shell control flow not resolved.', () {
      for (final file in workflows) {
        final doc = mapOf(loadYaml(s.files[file]!));
        final jobs = mapOf(doc['jobs']);
        if (jobs.isEmpty) {
          needed(
            e,
            'P08-01',
            'Selected workflow does not have supported jobs.',
          );
          continue;
        }
        final lines = <String>{};
        for (final job in jobs.values) {
          final steps = mapOf(job)['steps'];
          if (steps is! List) continue;
          for (final step in steps) {
            final run = mapOf(step)['run'];
            if (run is String)
              lines.addAll(run.split('\n').map((x) => x.trim()));
          }
        }
        for (final command in required) {
          if (!lines.contains(command))
            e.emit(
              'P08-01',
              file,
              'A configured exact required command is absent from visible workflow run steps.',
              kind: 'candidate',
              severity: 'medium',
            );
        }
      }
    });
  }
}
