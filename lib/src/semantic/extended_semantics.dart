part of 'semantic_engine.dart';

// Collect only direct, positional, single-return forwarding functions. The
// result is a symbolic argument index, never a captured source value.
class _SummaryVisitor extends RecursiveAstVisitor<void> {
  final _Index index;
  _SummaryVisitor(this.index);
  void summarize(ExecutableElement? element, FunctionBody body) {
    if (element == null || index.summaryBodies.length >= 2000) return;
    index.summaryBodies[element] = body;
    Expression? returned;
    if (body is ExpressionFunctionBody) {
      returned = body.expression;
    }
    if (body is BlockFunctionBody && body.block.statements.length == 1) {
      final st = body.block.statements.single;
      if (st is ReturnStatement) returned = st.expression;
    }
    final ref = _valueElement(returned);
    if (ref is FormalParameterElement) {
      final pos = element.formalParameters.indexWhere(
        (x) => _canonical(x) == ref,
      );
      if (pos >= 0 && element.formalParameters.every((x) => !x.isNamed))
        index.forwarding[_canonical(element)!] = pos;
    }
    // Single direct cleanup of a same-instance field. No transitive claims
    // about virtual overrides or exceptional completion are made.
    Expression? expr;
    if (body is ExpressionFunctionBody) expr = body.expression;
    if (body is BlockFunctionBody && body.block.statements.length == 1) {
      final st = body.block.statements.single;
      if (st is ExpressionStatement) expr = st.expression;
    }
    if (element is MethodElement &&
        !element.isStatic &&
        expr is MethodInvocation &&
        !expr.isNullAware &&
        !expr.isCascaded) {
      final field = _valueElement(expr.target);
      final r = field is FieldElement ? _resource(field.type) : null;
      if (field != null &&
          r != null &&
          expr.methodName.name == r.cleanup &&
          expr.methodName.element != null)
        index.helperCleanup[_canonical(element)!] = {field};
    }
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {
    summarize(n.declaredFragment?.element, n.functionExpression.body);
    super.visitFunctionDeclaration(n);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    summarize(n.declaredFragment?.element, n.body);
    super.visitMethodDeclaration(n);
  }
}

// Fixed-point over a limited set of one-expression/one-return helpers.
// This is not an arbitrary interprocedural data-flow summary.
void _propagateSummaries(_Index index) {
  final sinks = _policyStrings(index.snapshot, 'semantic_taint_sinks');
  for (var round = 0; round < 6; round++) {
    var changed = false;
    for (final entry in index.summaryBodies.entries) {
      final e = entry.key, body = entry.value, params = e.formalParameters;
      if (params.any((p) => p.isNamed)) continue;
      Expression? expr;
      bool returned = false;
      if (body is ExpressionFunctionBody) {
        expr = body.expression;
        returned = true;
      }
      if (body is BlockFunctionBody && body.block.statements.length == 1) {
        final st = body.block.statements.single;
        if (st is ReturnStatement) {
          expr = st.expression;
          returned = true;
        } else if (st is ExpressionStatement) {
          expr = st.expression;
        }
      }
      if (expr is! MethodInvocation ||
          expr.isCascaded ||
          expr.isNullAware ||
          expr.argumentList.arguments.any((x) => x is NamedArgument))
        continue;
      final call = expr;
      final callee = _canonical(call.methodName.element),
          caller = _canonical(e)!;
      if (callee == null || callee == caller) continue;
      int parameterAt(int position) {
        if (position >= call.argumentList.arguments.length) return -1;
        final arg = _valueElement(
          call.argumentList.arguments[position].argumentExpression,
        );
        return params.indexWhere((p) => _canonical(p) == arg);
      }

      final f = index.forwarding[callee];
      if (returned && f != null && !index.forwarding.containsKey(caller)) {
        final pos = parameterAt(f);
        if (pos >= 0) {
          index.forwarding[caller] = pos;
          changed = true;
        }
      }
      final incoming = sinks.contains(index.policyKey(callee))
          ? List<int>.generate(call.argumentList.arguments.length, (i) => i)
          : index.sinkForwarding[callee]?.toList() ?? <int>[];
      for (final pos in incoming) {
        final mapped = parameterAt(pos);
        if (mapped >= 0 &&
            index.sinkForwarding.putIfAbsent(caller, () => {}).add(mapped))
          changed = true;
      }
      if (e is MethodElement &&
          !e.isStatic &&
          _onThis(call) &&
          index.helperCleanup.containsKey(callee) &&
          !index.helperCleanup.containsKey(caller)) {
        index.helperCleanup[caller] = {...index.helperCleanup[callee]!};
        changed = true;
      }
    }
    if (!changed) break;
  }
}

class _ExtendedVisitor extends RecursiveAstVisitor<void> {
  final _Index index;
  final SourceUnit source;
  ClassDeclaration? owner;
  Set<Element> owned = {};
  Map<Element, VariableDeclaration> fields = {};
  _ExtendedVisitor(this.index, this.source);
  @override
  void visitClassDeclaration(ClassDeclaration n) {
    final oldOwner = owner, oldOwned = owned, oldFields = fields;
    owner = n;
    owned = {};
    fields = {};
    if (_state(n)) {
      for (final f in classMembers(
        n,
      ).whereType<FieldDeclaration>().where((x) => !x.isStatic)) {
        for (final v in f.fields.variables) {
          final e = _canonical(v.declaredFragment?.element),
              init = v.initializer;
          if (e == null || init == null) continue;
          final r = _resource(init.staticType);
          if (r == null) continue;
          if (init is InstanceCreationExpression &&
                  init.constructorName.element != null ||
              init is MethodInvocation &&
                  r.rule == 'F03-02' &&
                  init.methodName.name == 'listen' &&
                  _origin(init.methodName.element) == 'dart:async') {
            owned.add(e);
            fields[e] = v;
          }
        }
      }
    }
    if (_state(n)) {
      final probe = _ObserverProbe();
      n.accept(probe);
      if (probe.added.isNotEmpty && !probe.removed) {
        index.issue(
          'F04-01',
          source,
          probe.added.first,
          'Resolved Flutter binding observer registration of this State; no matching removeObserver(this) observed in declaring class. Inherited and delegated cleanup not established.',
          'Review observer ownership and matching removal at disposal; test lifecycle transitions.',
        );
      }
    }
    final clsElement = n.declaredFragment?.element;
    if (clsElement != null) {
      final adapters = mapOf(_semanticPolicy(index.snapshot, 'state_adapters'));
      final locked = index.semanticLockedPackages;
      for (final entry in adapters.entries) {
        final config = mapOf(entry.value),
            base = config['base'],
            cleanup = config['cleanup'],
            version = config['version'];
        if (base is! String ||
            cleanup is! String ||
            version is! String ||
            mapOf(locked[entry.key])['version'] != version)
          continue;
        if (!_subtype(
          clsElement,
          (e) =>
              e?.name == base && _origin(e).startsWith('package:${entry.key}/'),
        ))
          continue;
        if (!classMembers(n)
            .whereType<MethodDeclaration>()
            .any((m) => m.name.lexeme == cleanup))
          index.issue(
            'A10-01',
            source,
            n,
            'Resolved version-matched state adapter ancestry; no direct configured cleanup override observed. Framework ownership and inherited cleanup remain possible.',
            'Review configured adapter lifecycle and inherited cleanup; only add an override when the framework contract requires it.',
          );
      }
    }
    super.visitClassDeclaration(n);
    owner = oldOwner;
    owned = oldOwned;
    fields = oldFields;
  }

  void body(ExecutableElement? e, FunctionBody b, {bool lifecycle = false}) {
    if (e == null || b is! BlockFunctionBody) return;
    if (index.flowFunctions >= 2000 || index.flowEdges >= 20000) {
      index.extendedTruncated = true;
      return;
    }
    final id = index.symbol(e);
    if (id == null) return;
    final analysis = _FlowAnalysis(
      index,
      source,
      id,
      stateOwner: owner != null && _state(owner!),
      owned: owned,
    );
    final paths = analysis.run(b.block);
    for (final field in owned) {
      final escaped = paths.any((p) => p.escaped.contains(field));
      if (escaped) index.ownershipReviews++;
      if (!lifecycle) continue;
      final v = fields[field];
      if (v == null) continue;
      final r = _resource(v.initializer?.staticType);
      if (r == null) continue;
      final exits = paths
          .where(
            (x) =>
                x.exit == 'normal' || x.exit == 'return' || x.exit == 'throw',
          )
          .toList();
      final missing = exits.any((x) => !x.cleaned.contains(field));
      if (missing &&
          !index.issues.any(
            (x) =>
                x.rule == r.rule &&
                x.path == source.path &&
                x.offset == v.offset,
          )) {
        index.issue(
          r.rule,
          source,
          v,
          'Modeled lifecycle paths include an exit without observed ${r.cleanup} for ${v.name.lexeme}; ${escaped ? 'possible ownership escape observed; ' : ''}${analysis.capped || exits.any((p) => p.unknown) ? 'path coverage incomplete; ' : ''}ownership and exceptional flow remain provisional.',
          'Review conditional cleanup, delegated calls, ownership transfers and all lifecycle exits; validate with disposal tests.',
        );
      }
    }
  }

  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    body(
      n.declaredFragment?.element,
      n.body,
      lifecycle: owner != null && _state(owner!) && n.name.lexeme == 'dispose',
    );
    super.visitMethodDeclaration(n);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {
    body(n.declaredFragment?.element, n.functionExpression.body);
    super.visitFunctionDeclaration(n);
  }

  @override
  void visitAsExpression(AsExpression n) {
    final x = n.expression;
    if (x is MethodInvocation) {
      final e = x.methodName.element;
      if (_dart(e, 'jsonDecode', 'dart:convert') ||
          _origin(e) == 'dart:convert' &&
              e?.name == 'decode' &&
              e?.enclosingElement?.name == 'JsonCodec')
        index.issue(
          'D02-02',
          source,
          n,
          'Resolved dart:convert JSON decoder result is cast directly at a boundary. Payload shape and runtime validation are not established.',
          'Validate payload structure and types at the input boundary; test malformed and missing data.',
        );
    }
    super.visitAsExpression(n);
  }

  @override
  void visitPostfixExpression(PostfixExpression n) {
    final t = n.operand.staticType;
    if (n.operator.lexeme == '!' &&
        _valueElement(n.operand) != null &&
        t != null &&
        t.nullabilitySuffix.name == 'question')
      index.issue(
        'D02-01',
        source,
        n,
        'Resolved operand remains nullable at an explicit null assertion; runtime invariant not established.',
        'Review the invariant, flow promotion and null handling; test a missing-value case.',
      );
    super.visitPostfixExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final target = n.target?.staticType,
        e = n.methodName.element,
        loop = n.thisOrAncestorOfType<ForStatement>();
    if (loop != null &&
        n.offset >= loop.body.offset &&
        n.end <= loop.body.end &&
        target is InterfaceType &&
        _subtype(target.element, (x) => _dart(x, 'List', 'dart:core')) &&
        _origin(e).startsWith('dart:')) {
      if (const {
        'firstWhere',
        'lastWhere',
        'indexWhere',
        'indexOf',
        'contains',
        'any',
        'every',
      }.contains(n.methodName.name))
        index.issue(
          'D04-01',
          source,
          n,
          'Resolved List/Iterable lookup inside a for-loop body; repeated traversal cost depends on collection size and implementation.',
          'Review bounds and frequency; consider indexing only when measurement or complexity warrants it.',
        );
      final parts = loop.forLoopParts;
      if (parts is ForEachParts &&
          const {
            'add',
            'addAll',
            'remove',
            'removeAt',
            'removeWhere',
            'clear',
            'insert',
            'insertAll',
          }.contains(n.methodName.name)) {
        final a = _valueElement(n.target), b = _valueElement(parts.iterable);
        if (a != null && a == b)
          index.issue(
            'D04-02',
            source,
            n,
            'Resolved mutation call on the same List declaration as the enclosing for-in iterable; alias and runtime collection semantics may vary.',
            'Avoid structural mutation while iterating that collection; test the relevant mutation paths.',
          );
      }
    }
    if (owner != null &&
        _subtype(
          owner!.declaredFragment?.element,
          (x) => _framework(x, 'CustomPainter'),
        ) &&
        n.thisOrAncestorOfType<MethodDeclaration>()?.name.lexeme == 'paint' &&
        _origin(e) == 'dart:ui' &&
        e?.enclosingElement?.name == 'Canvas' &&
        n.methodName.name == 'saveLayer')
      index.issue(
        'F06-02',
        source,
        n,
        'Resolved dart:ui Canvas.saveLayer call in CustomPainter.paint; actual raster cost not measured.',
        'Review whether an offscreen layer is required and measure raster frame cost on a representative device.',
      );
    super.visitMethodInvocation(n);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression n) {
    final field = _canonical(n.writeElement) ?? _valueElement(n.leftHandSide);
    final o = owner?.declaredFragment?.element;
    if (field is FieldElement && o != null) {
      final role = _role(owner!);
      if (role != null || _state(owner!)) {
        final id = index.symbol(field), classId = index.symbol(o);
        if (id != null && classId != null)
          index.stateWrites.putIfAbsent(classId, () => {}).add(id);
      }
    }
    super.visitAssignmentExpression(n);
  }
}

class _ObserverProbe extends RecursiveAstVisitor<void> {
  final List<MethodInvocation> added = [];
  bool removed = false;
  @override
  void visitMethodInvocation(MethodInvocation n) {
    final e = n.methodName.element;
    if (n.argumentList.arguments.length == 1 &&
        n.argumentList.arguments.single is ThisExpression &&
        _framework(e?.enclosingElement, 'WidgetsBinding')) {
      if (n.methodName.name == 'addObserver') added.add(n);
      if (n.methodName.name == 'removeObserver') removed = true;
    }
    super.visitMethodInvocation(n);
  }
}

void _extendSemantics(_Index index) {
  // Only process units successfully resolved in the base pass.
  for (final ast in index.resolvedAst.values) {
    ast.accept(_SummaryVisitor(index));
  }
  _propagateSummaries(index);
  for (final entry in index.resolvedAst.entries) {
    if (!index.extendedRoom) break;
    final source =
        index.allowed[p.normalize(p.join(index.snapshot.root, entry.key))];
    if (source != null && source.handwritten)
      entry.value.accept(_ExtendedVisitor(index, source));
  }
  _runSemanticGapChecks(index);
  for (final entry in index.classRoles.entries) {
    if (entry.value.length < 2 || !index.resolved.contains(entry.key)) continue;
    final u =
        index.allowed[p.normalize(p.join(index.snapshot.root, entry.key))];
    if (u != null)
      index.issue(
        'A06-01',
        u,
        u.unit,
        'Multiple distinct resolved framework roles in one source unit; cohesion and intentional co-location require review.',
        'Review responsibilities and consumers before extracting any class.',
      );
  }
  // Class-hierarchy analysis: candidate implementations in the inventoried
  // local class hierarchy. Does not treat a declaration's static target as
  // the complete runtime dispatch set. Exclude private cross-library names.
  int comparisons = 0;
  bool dispatchCapped = false;
  final byName = <String, List<MapEntry<String, Element>>>{};
  for (final entry in index.localElements.entries) {
    if (entry.value is MethodElement)
      byName.putIfAbsent(entry.value.displayName, () => []).add(entry);
  }
  for (final call in index.calls) {
    final receiver = index.receiverTypes['${call.path}:${call.offset}'];
    if (receiver == null || !index.resolved.contains(call.path)) continue;
    final matches = <String>{};
    for (final candidate
        in byName[call.name] ?? const <MapEntry<String, Element>>[]) {
      if (++comparisons > 100000) {
        dispatchCapped = true;
        break;
      }
      final m = candidate.value as MethodElement, owner = m.enclosingElement;
      if (m.isStatic ||
          m.isAbstract ||
          owner is! InterfaceElement ||
          !index.resolved.contains(index.symbols[candidate.key]?.path))
        continue;
      if (call.name.startsWith('_') && _origin(m) != call.origin) continue;
      if (_subtype(owner, (e) => _canonical(e) == _canonical(receiver)))
        matches.add(candidate.key);
    }
    if (matches.isNotEmpty && index.virtualTargets.length < 5000)
      index.virtualTargets['${call.path}:${call.offset}'] = matches.toList()
        ..sort();
    if (dispatchCapped || index.virtualTargets.length >= 5000) {
      dispatchCapped = true;
      break;
    }
  }
  // Explicit entry-point symbol reachability, plus call and reference edges.
  // A missing edge is not a declaration-deletion instruction: callbacks,
  // generated entrypoints, dynamic invocation and implicit constructors remain.
  final rootsRaw = _semanticPolicy(index.snapshot, 'application_entrypoints');
  final roots = rootsRaw is List
      ? rootsRaw.whereType<String>().toSet()
      : <String>{};
  final graph = <String, Set<String>>{};
  for (final r in index.refs) {
    if (r.caller != null &&
        index.resolved.contains(r.path) &&
        index.resolved.contains(index.symbols[r.target]?.path))
      graph.putIfAbsent(r.caller!, () => {}).add(r.target);
  }
  for (final c in index.calls) {
    if (!index.resolved.contains(c.path)) continue;
    final next = graph.putIfAbsent(c.caller, () => {});
    if (index.resolved.contains(index.symbols[c.target]?.path))
      next.add(c.target);
    next.addAll(
      index.virtualTargets['${c.path}:${c.offset}'] ?? const <String>[],
    );
  }
  final rootIds = index.symbols.values
      .where(
        (s) =>
            roots.contains(s.path) &&
            s.name == 'main' &&
            index.resolved.contains(s.path),
      )
      .map((s) => s.id)
      .toSet();
  final queue = rootIds.toList(), reached = {...rootIds};
  var cursor = 0;
  while (cursor < queue.length && cursor < 10000) {
    for (final next in graph[queue[cursor++]] ?? const <String>{}) {
      if (reached.add(next)) queue.add(next);
    }
  }
  // Role and responsibility observations based on exact configured API keys.
  final uiRoots = index.buildRoots
      .where((x) => index.resolved.contains(index.symbols[x]?.path))
      .toSet();
  final policyCalls = {
    'A03-01': _policyStrings(index.snapshot, 'semantic_persistence_calls'),
    'A10-02': _policyStrings(index.snapshot, 'semantic_business_calls'),
  };
  final roleFindings = <String>{};
  var walk = 0;
  for (final root in uiRoots) {
    final todo = <String>[root], seen = <String>{root};
    for (var i = 0; i < todo.length && walk < 10000; i++) {
      walk++;
      for (final c in index.outgoing[todo[i]] ?? const <SemanticCall>[]) {
        if (!index.resolved.contains(c.path)) continue;
        final target = index.localElements[c.target];
        // For external methods the internal target string preserves the
        // library + enclosing declaration + method. Reconstitute the key
        // without exporting filesystem paths or argument values.
        final key = target == null
            ? index.callKeys['${c.path}:${c.offset}'] ?? ''
            : index.policyKey(target);
        for (final policy in policyCalls.entries) {
          if (!policy.value.contains(key) ||
              !roleFindings.add('${policy.key}:${c.path}:${c.offset}'))
            continue;
          if (index.room)
            index.issues.add(
              SemanticIssue(
                policy.key,
                c.path,
                c.offset,
                'Configured resolved boundary API reachable on a static Widget build call path. Execution and architectural intent not proven.',
                'Review whether this dependency belongs behind a state/domain interface; confirm allowed exceptions and test behavior.',
              ),
            );
        }
        for (final next in [
          c.target,
          ...?index.virtualTargets['${c.path}:${c.offset}'],
        ]) {
          if (index.outgoing.containsKey(next) && seen.add(next))
            todo.add(next);
        }
      }
    }
    if (walk >= 10000) break;
  }
  // Semantic package references supplement literal references, but missing
  // references never prove absence. State/role metrics are observations only.
  final resolvedSymbols = index.symbols.values.where(
    (x) => index.resolved.contains(x.path),
  );
  final referenced = index.refs
      .where((r) => r.caller != r.target && index.resolved.contains(r.path))
      .map((r) => r.target)
      .toSet();
  final candidatePrivate = resolvedSymbols
      .where(
        (x) =>
            x.name.startsWith('_') &&
            x.kind.toLowerCase().contains('function') &&
            !referenced.contains(x.id),
      )
      .take(500)
      .map((x) => x.id)
      .toList();
  index.extendedFacts = {
    'extendedStatus': 'partial',
    'flowFunctions': index.flowFunctions,
    'modeledFlowPaths': index.flowPaths,
    'flowEdgeRecords': index.flowEdges,
    'incompleteFlowFunctions': index.incompleteFlowFunctions,
    'unreachableStatementCandidates': index.unreachableStatements,
    'forwardingSummaries': index.forwarding.length,
    'sinkForwardingSummaries': index.sinkForwarding.length,
    'cleanupSummaries': index.helperCleanup.length,
    'ownershipEscapeReviews': index.ownershipReviews,
    'virtualDispatchSites': index.virtualTargets.length,
    'virtualTargetCount': index.virtualTargets.values.fold<int>(
      0,
      (sum, x) => sum + x.length,
    ),
    'dispatchTruncated': dispatchCapped,
    'extendedTruncated': index.extendedTruncated || walk >= 10000,
    'entrypointSymbolRoots': rootIds.length,
    'reachableSymbolCandidates': reached.length,
    'reachabilityTruncated': cursor < queue.length,
    'privateUnreferencedFunctionCandidates': candidatePrivate.length,
    'stateMutationOwners': index.stateWrites.length,
    'flowGraphs': index.flowGraphs,
    'virtualDispatchCandidates': [
      for (final e in index.virtualTargets.entries)
        {'site': e.key, 'targets': e.value},
    ],
    'reachableLocalSymbols': reached.toList()..sort(),
    'unreferencedPrivateFunctions': candidatePrivate,
    'stateFieldWrites': {
      for (final e in index.stateWrites.entries)
        e.key: e.value.toList()..sort(),
    },
    'resolvedFrameworkRoles': {
      for (final e in index.classRoles.entries)
        if (index.resolved.contains(e.key)) e.key: e.value.toList()..sort(),
    },
    'architectureSignals': index.architectureSignals,
    'semanticPolicyConfigured':
        policyCalls.values.any((x) => x.isNotEmpty) ||
        _policyStrings(index.snapshot, 'semantic_taint_sources').isNotEmpty,
    'extendedLimitations': 'Bounded structured CFG/path traces with fixed-point loops (3 rounds), switch expressions, and try/catch propagation; local hierarchy candidates only; bounded single-expression forwarding, sink and cleanup summaries; no general points-to, dynamic dispatch closure, taint sanitization proof or dead-code deletion.',
  };
}
