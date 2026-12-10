part of 'semantic_engine.dart';

// A deliberately finite path explorer. Never treats a bounded trace as proof
// of absence. A path containing an unsupported construct loses proof credit.
class _FlowState {
  final Map<Element, Element> aliases;
  final Set<Element> tainted, cleaned, escaped;
  bool awaited, guarded, unknown;
  String exit;
  int? lastOffset;
  _FlowState({
    Map<Element, Element>? aliases,
    Set<Element>? tainted,
    Set<Element>? cleaned,
    Set<Element>? escaped,
    this.awaited = false,
    this.guarded = false,
    this.unknown = false,
    this.exit = 'normal',
    this.lastOffset,
  }) : aliases = aliases ?? {},
       tainted = tainted ?? {},
       cleaned = cleaned ?? {},
       escaped = escaped ?? {};
  _FlowState copy() => _FlowState(
    aliases: {...aliases},
    tainted: {...tainted},
    cleaned: {...cleaned},
    escaped: {...escaped},
    awaited: awaited,
    guarded: guarded,
    unknown: unknown,
    exit: exit,
    lastOffset: lastOffset,
  );
  Element? identity(Element? e) => e == null ? null : aliases[e] ?? e;
}

Element? _valueElement(Expression? x) {
  if (x is ParenthesizedExpression) return _valueElement(x.expression);
  if (x is SimpleIdentifier) return _canonical(x.element);
  if (x is PropertyAccess && x.target is ThisExpression)
    return _canonical(x.propertyName.element);
  return null;
}

dynamic _semanticPolicy(Snapshot s, String key) =>
    mapOf(s.policy['engineering'])[key] ?? s.policy[key];
Set<String> _policyStrings(Snapshot s, String key) {
  final raw = _semanticPolicy(s, key);
  return raw is List
      ? raw
            .whereType<String>()
            .where((v) => v.length <= 300 && v.contains('#'))
            .take(1000)
            .toSet()
      : {};
}

class _FlowAnalysis {
  final _Index index;
  final SourceUnit source;
  final bool stateOwner;
  final Set<Element> owned;
  final String function;
  final Set<String> sources, sinks;
  final List<Map<String, dynamic>> edges = [];
  final Set<String> edgeKeys = {};
  final Set<String> emitted = {};
  int steps = 0;
  bool capped = false;
  _FlowAnalysis(
    this.index,
    this.source,
    this.function, {
    this.stateOwner = false,
    Set<Element>? owned,
  }) : owned = owned ?? {},
       sources = _policyStrings(index.snapshot, 'semantic_taint_sources'),
       sinks = _policyStrings(index.snapshot, 'semantic_taint_sinks');
  void edge(int from, int to, String kind) {
    if (!edgeKeys.add('$from:$to:$kind')) return;
    if (edges.length >= 1500) {
      capped = true;
      return;
    }
    edges.add({'from': from, 'to': to, 'kind': kind});
  }

  void issue(String id, AstNode n, String message, String advice) {
    if (emitted.add('$id:${n.offset}:$message'))
      index.issue(id, source, n, message, advice);
  }

  bool _mounted(Expression e) {
    if (e is ParenthesizedExpression) return _mounted(e.expression);
    final v = e is SimpleIdentifier
        ? e
        : e is PrefixedIdentifier
        ? e.identifier
        : e is PropertyAccess
        ? e.propertyName
        : null;
    final enclosing = v?.element?.enclosingElement;
    return v != null &&
        v.name == 'mounted' &&
        (_framework(enclosing, 'State') ||
            _framework(enclosing, 'BuildContext'));
  }

  void guard(Expression condition, _FlowState s, bool branch) {
    if (_mounted(condition)) {
      if (branch) s.guarded = true;
      return;
    }
    if (condition is PrefixExpression &&
        condition.operator.lexeme == '!' &&
        _mounted(condition.operand) &&
        !branch)
      s.guarded = true;
  }

  bool taint(Expression? e, _FlowState s) {
    if (e == null) return false;
    final id = _valueElement(e);
    if (id != null)
      return s.tainted.contains(id) || sources.contains(index.policyKey(id));
    if (e is ParenthesizedExpression) return taint(e.expression, s);
    if (e is AwaitExpression) return taint(e.expression, s);
    if (e is AsExpression) return taint(e.expression, s);
    if (e is MethodInvocation) {
      final target = e.methodName.element;
      if (sources.contains(index.policyKey(target))) return true;
      final summary = index.forwarding[_canonical(target)];
      if (summary != null &&
          !e.argumentList.arguments.any((x) => x is NamedArgument) &&
          summary < e.argumentList.arguments.length) {
        return taint(e.argumentList.arguments[summary].argumentExpression, s);
      }
      return false; // Unknown calls are not assumed either safe or tainted.
    }
    if (e is BinaryExpression && e.operator.lexeme == '+')
      return taint(e.leftOperand, s) || taint(e.rightOperand, s);
    if (e is StringInterpolation) {
      return e.elements.whereType<InterpolationExpression>().any(
        (x) => taint(x.expression, s),
      );
    }
    if (e is ConditionalExpression)
      return taint(e.thenExpression, s) || taint(e.elseExpression, s);
    return false;
  }

  void assign(Element? lhs, Expression? rhs, _FlowState s) {
    if (lhs == null) return;
    final value = s.identity(_valueElement(rhs)), dirty = taint(rhs, s);
    // Capture RHS before overwriting the LHS. Aliases point to declaration
    // identities, not arbitrary heap locations; field writes invalidate credit.
    s.aliases.remove(lhs);
    s.tainted.remove(lhs);
    if (lhs is LocalVariableElement &&
        value != null &&
        value != lhs &&
        (owned.contains(value) || value is VariableElement && value.isFinal)) {
      s.aliases[lhs] = value;
    }
    if (dirty) s.tainted.add(lhs);
    if (lhs is! LocalVariableElement &&
        value != null &&
        owned.contains(value)) {
      s.escaped.add(value);
    }
    if (owned.contains(lhs)) {
      s.cleaned.remove(lhs);
      s.aliases.removeWhere((key, value) => value == lhs);
      s.unknown = true;
    }
  }

  void expression(Expression e, _FlowState s) {
    if (++steps > 8000) {
      capped = true;
      s.unknown = true;
      return;
    }
    if (e is FunctionExpression) return; // callbacks are not directly executed
    if (e is ConditionalExpression ||
        (e is BinaryExpression &&
            const {'&&', '||', '??'}.contains(e.operator.lexeme))) {
      s.unknown = true;
      s.guarded = false;
      return;
    }
    if (e is AssignmentExpression) {
      expression(e.rightHandSide, s);
      if (e.operator.lexeme == '=') {
        final lhs = _canonical(e.writeElement) ?? _valueElement(e.leftHandSide);
        if (lhs == null) {
          final v = s.identity(_valueElement(e.rightHandSide));
          if (v != null && owned.contains(v)) s.escaped.add(v);
          s.unknown = true;
        } else {
          assign(lhs, e.rightHandSide, s);
        }
      } else {
        s.unknown = true;
      }
      return;
    }
    if (e is AwaitExpression) {
      expression(e.expression, s);
      s.awaited = true;
      s.guarded = false;
      return;
    }
    if (e is SwitchExpression) {
      expression(e.expression, s);
      for (final c in e.cases) {
        expression(c.expression, s);
      }
      s.unknown = true;
      return;
    }
    if (e is InstanceCreationExpression) {
      for (final a in e.argumentList.arguments) {
        final argExpr = a.argumentExpression;
        expression(argExpr, s);
        final value = s.identity(_valueElement(argExpr));
        if (value != null && owned.contains(value)) s.escaped.add(value);
      }
      return;
    }
    if (e is MethodInvocation) {
      if (e.target != null) expression(e.target!, s);
      for (final a in e.argumentList.arguments) {
        expression(a.argumentExpression, s);
      }
      final target = e.methodName.element,
          receiver = s.identity(_valueElement(e.target));
      if (e.isNullAware || e.isCascaded) {
        s.unknown = true;
        return;
      }
      final resource = receiver is VariableElement
          ? _resource(receiver.type)
          : null;
      if (receiver != null &&
          resource != null &&
          e.methodName.name == resource.cleanup &&
          target != null)
        s.cleaned.add(receiver);
      if (_onThis(e) && index.helperCleanup.containsKey(_canonical(target))) {
        s.cleaned.addAll(index.helperCleanup[_canonical(target)]!);
        s.unknown = true;
      }
      // Exact local direct forwarding helpers are used only for taint. A call
      // with an owned argument is an escape candidate, not a transfer proof.
      for (final arg in e.argumentList.arguments) {
        final value = s.identity(_valueElement(arg.argumentExpression));
        if (value != null && owned.contains(value)) s.escaped.add(value);
      }
      if (stateOwner && s.awaited && !s.guarded && _stateMethod(e, 'setState'))
        issue(
          'F09-02',
          e,
          'Potential setState after suspension on a modeled path without a recognized same-State mounted guard.',
          'Check mounted after the final await on every continuation; exercise disposal while async work runs.',
        );
      final sinkArgs = index.sinkForwarding[_canonical(target)] ?? <int>{};
      final directSink =
          sinks.contains(index.policyKey(target)) &&
          e.argumentList.arguments.any((a) => taint(a.argumentExpression, s));
      final wrapperSink =
          !e.argumentList.arguments.any((a) => a is NamedArgument) &&
          sinkArgs.any(
            (i) =>
                i < e.argumentList.arguments.length &&
                taint(e.argumentList.arguments[i].argumentExpression, s),
          );
      if (directSink || wrapperSink)
        issue(
          'Q07-01',
          e,
          'Configured resolved sensitive source may reach a configured storage sink through modeled assignments or a direct forwarding helper. No argument values retained.',
          'Review classification, storage policy and all transformations; verify with a targeted data-flow test.',
        );
      return;
    }
    // Ordinary expression children, excluding nested callable bodies. Do not
    // interpret arbitrary statement-bearing collection elements as guaranteed.
    for (final child in e.childEntities) {
      if (child is Expression)
        expression(child, s);
      else if (child is AstNode && child is! TypeAnnotation) {
        if (child is ArgumentList) {
          for (final a in child.arguments) expression(a.argumentExpression, s);
        } else {
          s.unknown = true;
        }
      }
    }
  }

  List<_FlowState> block(Block b, List<_FlowState> paths) {
    for (final st in b.statements) {
      if (paths.every((p) => p.exit != 'normal')) {
        if (paths.isNotEmpty && paths.every((p) => !p.unknown))
          index.unreachableStatements++;
        break;
      }
      paths = [
        for (final p in paths)
          if (p.exit != 'normal') p else ...statement(st, p),
      ];
      if (paths.length > 64 || steps > 8000) {
        capped = true;
        return paths.take(64).map((p) => p..unknown = true).toList();
      }
    }
    return paths;
  }

  List<_FlowState> statement(Statement st, _FlowState s) {
    if (++steps > 8000) {
      capped = true;
      s.unknown = true;
      return [s];
    }
    if (s.lastOffset != null)
      edge(s.lastOffset!, st.offset, 'modeled_successor');
    s.lastOffset = st.offset;
    if (st is Block) return block(st, [s]);
    if (st is ExpressionStatement) {
      expression(st.expression, s);
      if (st.expression is ThrowExpression ||
          st.expression is RethrowExpression)
        s.exit = 'throw';
      return [s];
    }
    if (st is VariableDeclarationStatement) {
      for (final v in st.variables.variables) {
        final rhs = v.initializer;
        if (rhs != null) expression(rhs, s);
        assign(_canonical(v.declaredFragment?.element), rhs, s);
      }
      return [s];
    }
    if (st is ReturnStatement) {
      final e = st.expression;
      if (e != null) {
        expression(e, s);
        final value = s.identity(_valueElement(e));
        if (value != null && owned.contains(value)) s.escaped.add(value);
      }
      s.exit = 'return';
      return [s];
    }
    if (st is IfStatement) {
      expression(st.expression, s);
      if (st.caseClause != null) {
        s.unknown = true;
        s.guarded = false;
      }
      final a = s.copy(), b = s.copy();
      if (st.caseClause == null) {
        guard(st.expression, a, true);
        guard(st.expression, b, false);
      }
      edge(st.offset, st.thenStatement.offset, 'true');
      edge(st.offset, st.elseStatement?.offset ?? st.end, 'false');
      return [
        ...statement(st.thenStatement, a),
        if (st.elseStatement != null) ...statement(st.elseStatement!, b) else b,
      ];
    }
    if (st is EmptyStatement) return [s];
    if (st is AssertStatement) {
      expression(st.condition, s);
      if (st.message != null) expression(st.message!, s);
      return [s];
    }
    if (st is WhileStatement || st is DoStatement || st is ForStatement) {
      // Bounded fixed-point loop iteration (up to 3 rounds) modeling loop
      // initializers, condition, and back-edge taint/escape/await propagation.
      final entry = s.copy();
      if (st is ForStatement) {
        final parts = st.forLoopParts;
        if (parts is ForPartsWithDeclarations) {
          for (final v in parts.variables.variables) {
            if (v.initializer != null) expression(v.initializer!, entry);
            assign(
              _canonical(v.declaredFragment?.element),
              v.initializer,
              entry,
            );
          }
          if (parts.condition != null) expression(parts.condition!, entry);
        } else if (parts is ForPartsWithExpression) {
          if (parts.initialization != null) {
            expression(parts.initialization!, entry);
          }
          if (parts.condition != null) expression(parts.condition!, entry);
        } else if (parts is ForEachParts) {
          expression(parts.iterable, entry);
        }
      }
      final body = st is WhileStatement
          ? st.body
          : st is DoStatement
          ? st.body
          : (st as ForStatement).body;
      edge(st.offset, body.offset, 'loop_body_candidate');
      edge(body.offset, st.offset, 'back_edge_candidate');
      edge(st.offset, st.end, 'loop_exit_candidate');
      var frontier = <_FlowState>[
        entry.copy()
          ..unknown = true
          ..guarded = false,
      ];
      final exits = <_FlowState>[
        if (st is! DoStatement)
          (entry.copy()
            ..unknown = true
            ..guarded = false),
      ];
      final seenSigs = <String>{};
      for (var iter = 0; iter < 3 && frontier.isNotEmpty; iter++) {
        final nextFrontier = <_FlowState>[];
        for (final cur in frontier) {
          final runState = cur.copy();
          if (st is WhileStatement) expression(st.condition, runState);
          for (final p in statement(body, runState)) {
            if (st is DoStatement) expression(st.condition, p);
            if (p.exit == 'break') {
              exits.add(
                p
                  ..exit = 'normal'
                  ..unknown = true
                  ..guarded = false,
              );
              continue;
            }
            if (p.exit == 'return' || p.exit == 'throw') {
              exits.add(p..unknown = true);
              continue;
            }
            p.exit = 'normal';
            p.unknown = true;
            p.guarded = false;
            final sig =
                '${p.awaited}:${p.tainted.length}:${p.cleaned.length}:${p.escaped.length}';
            exits.add(p.copy());
            if (seenSigs.add(sig) && nextFrontier.length < 16) {
              nextFrontier.add(p);
            }
          }
        }
        frontier = nextFrontier;
      }
      return exits.take(64).toList();
    }
    if (st is SwitchStatement) {
      expression(st.expression, s);
      final paths = <_FlowState>[
        s.copy()
          ..unknown = true
          ..guarded = false,
      ];
      for (final member in st.members) {
        edge(st.offset, member.offset, 'switch_member_candidate');
        final branch = s.copy()
          ..unknown = true
          ..guarded = false;
        var candidates = [branch];
        for (final child in member.statements) {
          candidates = [
            for (final p in candidates)
              if (p.exit != 'normal') p else ...statement(child, p),
          ];
          if (candidates.length > 64) {
            capped = true;
            candidates = candidates.take(64).toList();
            break;
          }
        }
        for (final p in candidates) {
          if (p.exit == 'break') p.exit = 'normal';
          paths.add(p);
        }
        if (paths.length > 64) {
          capped = true;
          break;
        }
      }
      return paths.take(64).toList();
    }
    if (st is BreakStatement) {
      s.exit = 'break';
      return [s];
    }
    if (st is ContinueStatement) {
      s.exit = 'continue';
      return [s];
    }
    if (st is TryStatement) {
      edge(st.offset, st.body.offset, 'try');
      final body = block(st.body, [s.copy()..unknown = true]);
      final paths = <_FlowState>[...body];
      // Merge awaited/tainted/escaped effects observed inside try body so catch
      // blocks see suspension or taint that occurred before an exception.
      final catchBase = s.copy()
        ..unknown = true
        ..guarded = false;
      for (final bp in body) {
        if (bp.awaited) catchBase.awaited = true;
        catchBase.tainted.addAll(bp.tainted);
        catchBase.escaped.addAll(bp.escaped);
      }
      for (final c in st.catchClauses) {
        edge(st.offset, c.body.offset, 'exception_candidate');
        paths.addAll(block(c.body, [catchBase.copy()]));
      }
      final fin = st.finallyBlock;
      if (fin == null) return paths;
      final out = <_FlowState>[];
      for (final p in paths) {
        final exit = p.exit;
        p.exit = 'normal';
        edge(st.offset, fin.offset, 'finally');
        for (final f in block(fin, [p])) {
          if (f.exit == 'normal') f.exit = exit;
          out.add(f);
        }
      }
      return out;
    }
    // Unsupported pattern constructs, labels, assertions, local functions and yield etc. are
    // explicitly unsupported; do not infer safe state after them.
    s.unknown = true;
    s.guarded = false;
    return [s];
  }

  List<_FlowState> run(Block b) {
    final paths = block(b, [_FlowState()]);
    index.flowFunctions++;
    index.flowPaths += paths.length;
    index.flowEdges += edges.length;
    final incomplete = capped || paths.any((x) => x.unknown);
    if (incomplete) index.incompleteFlowFunctions++;
    if (index.flowGraphs.length < 300 && index.flowEdges <= 20000)
      index.flowGraphs.add({
        'function': function,
        'path': source.path,
        'edges': edges,
        'modeledExitCount': paths.length,
        'exitKinds': paths.map((p) => p.exit).toSet().toList()..sort(),
        'incomplete': incomplete,
      });
    return paths;
  }
}
