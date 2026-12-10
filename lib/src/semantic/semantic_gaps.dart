part of 'semantic_engine.dart';

/// Semantic analyzers closing the remaining Dart/Flutter semantic contract gaps
/// (`REF-007`) on successfully resolved AST units. All emitted issues remain
/// bounded candidates and never assert whole-program proof.
class _GapVisitor extends RecursiveAstVisitor<void> {
  final _Index index;
  final SourceUnit source;
  final Map<String, dynamic> policy;
  final Set<String> prodDeps;
  final Set<String> devDeps;
  final bool flutter;
  final Map<String, ({String path, int offset, String hash})> styleRolesSeen;
  final Map<
    String,
    ({SourceUnit u, FunctionBody body, String exact, String ident})
  >
  exactClones;
  final Map<
    String,
    ({SourceUnit u, FunctionBody body, String exact, String ident})
  >
  identClones;
  final Map<
    String,
    ({SourceUnit u, FunctionBody body, String exact, String ident})
  >
  paramClones;

  ClassDeclaration? owner;
  final Set<String> _unitCoupling = {};
  final Set<String> _directExternalPackages = {};
  final Map<Element, Set<String>> _cacheWrites = {};
  final Set<Element> _cacheEvictions = {};
  final Map<Element, VariableDeclaration> _mapFields = {};
  final Set<Element> _mutatedListFields = {};

  _GapVisitor(
    this.index,
    this.source, {
    required this.policy,
    required this.prodDeps,
    required this.devDeps,
    required this.flutter,
    required this.styleRolesSeen,
    required this.exactClones,
    required this.identClones,
    required this.paramClones,
  }) {
    for (final d in source.unit.directives) {
      if (d is NamespaceDirective) {
        final uri = d.uri.stringValue;
        if (uri == null) continue;
        final m = RegExp(r'^package:([a-z][a-z0-9_]*)/').firstMatch(uri);
        if (m != null) _directExternalPackages.add(m.group(1)!);
      }
    }
  }

  void finishUnit() {
    // A07-02: resolved efferent symbol coupling per unit.
    final depBudget = mapOf(
      index.snapshot.policy['thresholds'],
    )['outgoing_dependencies'];
    if (depBudget is int && depBudget > 0 && _unitCoupling.length > depBudget) {
      index.issue(
        'A07-02',
        source,
        source.unit,
        'Resolved efferent symbol coupling count (${_unitCoupling.length} distinct cross-file/package declarations) exceeds configured threshold $depBudget.',
        'Review module cohesion and split high fan-out responsibilities behind narrower interfaces.',
      );
    }
  }

  void _recordCoupling(Element? raw) {
    final e = _canonical(raw);
    if (e == null || e is PrefixElement) return;
    final origin = _origin(e);
    if (origin.isEmpty || origin == 'dart:core') return;
    final declPath = _declarationPath(e);
    final thisFull = p.normalize(p.join(index.snapshot.root, source.path));
    if (declPath != null && p.normalize(declPath) == thisFull) return;
    _unitCoupling.add(
      '$origin#${e.enclosingElement?.displayName ?? ''}.${e.displayName}',
    );

    // E01-01: resolved reference from external package not declared in dependencies.
    // Ignore transitive symbols legitimately re-exported by a declared direct
    // dependency (e.g. flutter_bloc re-exporting bloc/provider, flutter re-exporting meta);
    // flag when the file directly imports/exports the package or pulls a dev_dependency.
    if (source.production && source.handwritten) {
      final m = RegExp(r'^package:([a-z][a-z0-9_]*)/').firstMatch(origin);
      final pkg = m?.group(1);
      if (pkg != null &&
          pkg != index.snapshot.name &&
          !prodDeps.contains(pkg) &&
          (_directExternalPackages.contains(pkg) || devDeps.contains(pkg))) {
        index.missingDirectPkgRefs.putIfAbsent(
          '${source.path}:$pkg',
          () => (source: source, pkg: pkg, inDev: devDeps.contains(pkg)),
        );
      }
    }
  }

  @override
  void visitClassDeclaration(ClassDeclaration n) {
    final prevOwner = owner;
    final prevWrites = Map<Element, Set<String>>.from(_cacheWrites);
    final prevEvict = Set<Element>.from(_cacheEvictions);
    final prevFields = Map<Element, VariableDeclaration>.from(_mapFields);
    final prevMut = Set<Element>.from(_mutatedListFields);

    owner = n;
    _cacheWrites.clear();
    _cacheEvictions.clear();
    _mapFields.clear();
    _mutatedListFields.clear();

    // Collect resolved Map fields for D08-02.
    for (final f in classMembers(n).whereType<FieldDeclaration>()) {
      for (final v in f.fields.variables) {
        final elem = _canonical(v.declaredFragment?.element);
        if (elem is FieldElement && _isMapType(elem.type)) {
          _mapFields[elem] = v;
        }
      }
    }

    super.visitClassDeclaration(n);

    // Emit D08-02 for resolved Map fields that receive writes with no eviction/clear.
    for (final entry in _mapFields.entries) {
      final elem = entry.key;
      final v = entry.value;
      final hasWrite = (_cacheWrites[elem]?.isNotEmpty ?? false);
      final hasEvict = _cacheEvictions.contains(elem);
      final looksLikeCache =
          v.name.lexeme.toLowerCase().contains('cache') ||
          v.name.lexeme.toLowerCase().contains('memo');
      if (hasWrite && !hasEvict && looksLikeCache) {
        index.issue(
          'D08-02',
          source,
          v,
          'Resolved Map field ${v.name.lexeme} receives writes (${_cacheWrites[elem]!.join(', ')}) with no resolved remove/clear/eviction call in declaring class.',
          'Define bounded capacity, LRU eviction, or TTL cleanup for cache-backed maps and validate memory under repeated workloads.',
        );
      }
    }

    // F02-02: if resolved State mutates a resolved List field and builds ValueKey(index).
    if (flutter && _state(n) && _mutatedListFields.isNotEmpty) {
      _checkIndexKeysInState(n);
    }

    owner = prevOwner;
    _cacheWrites
      ..clear()
      ..addAll(prevWrites);
    _cacheEvictions
      ..clear()
      ..addAll(prevEvict);
    _mapFields
      ..clear()
      ..addAll(prevFields);
    _mutatedListFields
      ..clear()
      ..addAll(prevMut);
  }

  void _checkIndexKeysInState(ClassDeclaration c) {
    c.accept(
      _ClosureAwareKeyProbe((node, keyArg) {
        final e = _valueElement(keyArg);
        final isIndexParam =
            e is FormalParameterElement &&
            const {'index', 'i', 'idx'}.contains(e.name);
        final isLoopIndex =
            e is LocalVariableElement &&
            const {'index', 'i', 'idx'}.contains(e.name);
        if (isIndexParam || isLoopIndex) {
          index.issue(
            'F02-02',
            source,
            node,
            'Resolved ValueKey uses an index identifier (${e?.name}) inside a State class that mutates a resolved List field.',
            'Key stateful items by a stable domain identifier rather than list index when items can be reordered, inserted, or removed.',
          );
        }
      }),
    );
  }

  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    _checkBodyMetricsAndClones(n.body);
    super.visitMethodDeclaration(n);
  }

  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {
    _checkBodyMetricsAndClones(n.functionExpression.body);
    super.visitFunctionDeclaration(n);
  }

  void _checkBodyMetricsAndClones(FunctionBody body) {
    if (!source.production || !source.handwritten) return;
    // A07-01: full cyclomatic complexity including switch/patterns and null-coalescing.
    final budget = mapOf(
      index.snapshot.policy['thresholds'],
    )['cyclomatic_complexity'];
    if (budget is int && budget > 0) {
      final cc = _semanticComplexity(body);
      if (cc > budget) {
        index.issue(
          'A07-01',
          source,
          body,
          'Resolved CFG/AST cyclomatic complexity $cc (including switch/pattern cases and ??) exceeds configured budget $budget.',
          'Decompose complex branching into cohesive helpers and add unit tests for each branch.',
        );
      }
    }

    // A09-01, A03-02, A09-02: mutually exclusive clone classification on resolved bodies.
    final tokens = _bodyTokens(body);
    if (tokens.length < 60) return;
    final exact = _hashTokens(tokens);
    final ident = _hashTokens(
      _normalizeCloneTokens(tokens, parameterized: false),
    );
    final param = _hashTokens(
      _normalizeCloneTokens(tokens, parameterized: true),
    );

    final exFirst = exactClones[exact];
    if (exFirst == null) {
      exactClones[exact] = (u: source, body: body, exact: exact, ident: ident);
    } else {
      index.issue(
        'A09-01',
        source,
        body,
        'Exact duplicate method/function body matches ${exFirst.u.path}:${exFirst.u.line(exFirst.body.offset)}.',
        'Review whether shared cohesive behavior should be extracted; keep intentionally independent copies documented.',
      );
      return;
    }

    final idFirst = identClones[ident];
    if (idFirst == null) {
      identClones[ident] = (u: source, body: body, exact: exact, ident: ident);
    } else if (idFirst.exact != exact) {
      index.issue(
        'A03-02',
        source,
        body,
        'Identifier-normalized implementation matches ${idFirst.u.path}:${idFirst.u.line(idFirst.body.offset)}.',
        'Compare semantic behavior and invariants before extracting a shared helper.',
      );
      return;
    }

    final pFirst = paramClones[param];
    if (pFirst == null) {
      paramClones[param] = (u: source, body: body, exact: exact, ident: ident);
    } else if (pFirst.exact != exact && pFirst.ident != ident) {
      index.issue(
        'A09-02',
        source,
        body,
        'Parameterized clone candidate matches ${pFirst.u.path}:${pFirst.u.line(pFirst.body.offset)}.',
        'Verify whether parameterizing literals into a shared routine improves maintainability without over-coupling.',
      );
    }
  }

  @override
  void visitNamedType(NamedType n) {
    _recordCoupling(n.element);
    super.visitNamedType(n);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier n) {
    if (!n.inDeclarationContext()) _recordCoupling(n.element);
    super.visitSimpleIdentifier(n);
  }

  @override
  void visitAssignmentExpression(AssignmentExpression n) {
    final lhs = n.leftHandSide;
    // D08-02: indexed write into resolved Map field: cache[k] = v.
    if (lhs is IndexExpression) {
      final target = _valueElement(lhs.target);
      if (target != null && _mapFields.containsKey(target)) {
        _cacheWrites.putIfAbsent(target, () => {}).add('[]=');
      }
    }

    // A02-02: resolved static non-final field or top-level mutable variable write across features.
    final written = _canonical(n.writeElement) ?? _valueElement(lhs);
    if (written != null) {
      final isStaticMutableField =
          written is FieldElement &&
          written.isStatic &&
          !written.isFinal &&
          !written.isConst;
      final isTopLevelMutable =
          written is TopLevelVariableElement &&
          !written.isFinal &&
          !written.isConst;
      if (isStaticMutableField || isTopLevelMutable) {
        final feature = _featureSegment(source.path);
        final symId = index.symbol(written);
        if (feature != null && symId != null) {
          index.sharedMutableWrites.putIfAbsent(symId, () => {}).add(feature);
        }
      }

      // Q08-02: resolved dart:io / dart:_http HttpClient.badCertificateCallback = (...) => true.
      final setterName = written.name?.replaceAll('=', '');
      if (setterName == 'badCertificateCallback' &&
          written.enclosingElement?.name == 'HttpClient' &&
          (_origin(written) == 'dart:io' || _origin(written) == 'dart:_http') &&
          _unconditionallyReturnsTrue(n.rightHandSide)) {
        index.issue(
          'Q08-02',
          source,
          n,
          'Resolved dart:io HttpClient.badCertificateCallback is unconditionally assigned a true-returning callback.',
          'Remove unconditional certificate bypasses from production code; pin or validate certificates properly.',
        );
      }
    }
    super.visitAssignmentExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final targetElem = _valueElement(n.target);
    final methodElem = n.methodName.element;
    final methodName = n.methodName.name;
    _recordCoupling(methodElem);

    // D08-02: Map writes and evictions on resolved fields.
    if (targetElem != null && _mapFields.containsKey(targetElem)) {
      if (const {
        'putIfAbsent',
        'addAll',
        'addEntries',
        'update',
      }.contains(methodName)) {
        _cacheWrites.putIfAbsent(targetElem, () => {}).add(methodName);
      }
      if (const {'remove', 'removeWhere', 'clear'}.contains(methodName)) {
        _cacheEvictions.add(targetElem);
      }
    }

    // F02-02: List mutation on resolved List field inside State.
    if (targetElem is FieldElement &&
        _isListType(targetElem.type) &&
        const {
          'sort',
          'removeAt',
          'insert',
          'insertAll',
          'removeWhere',
          'shuffle',
        }.contains(methodName)) {
      _mutatedListFields.add(targetElem);
    }

    super.visitMethodInvocation(n);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    final ctor = n.constructorName.element;
    final cls = ctor?.enclosingElement;
    _recordCoupling(ctor);
    final args = n.argumentList;

    if (flutter && cls is InterfaceElement) {
      // F02-01: repeated resolved GlobalKey variable/field across literal sibling children.
      final childrenArg = _namedArg(args, 'children');
      if (childrenArg is ListLiteral) {
        final seenKeys = <Element>{};
        for (final el
            in childrenArg.elements.whereType<InstanceCreationExpression>()) {
          final keyExpr = _namedArg(el.argumentList, 'key');
          final keyElem = _valueElement(keyExpr);
          if (keyElem != null &&
              keyExpr != null &&
              _flutterType(keyExpr.staticType, 'GlobalKey') &&
              !seenKeys.add(keyElem)) {
            index.issue(
              'F02-01',
              source,
              keyExpr,
              'Resolved GlobalKey declaration ${keyElem.displayName} is reused across simultaneous sibling widgets.',
              'Assign a distinct GlobalKey instance to each simultaneous sibling widget.',
            );
          }
        }
      }

      // F05-01: resolved Expanded / Flexible under a resolved non-Flex Flutter widget.
      if (_origin(cls).startsWith('package:flutter/') &&
          !_subtype(cls, (e) => _framework(e, 'Flex'))) {
        final directChild = _namedArg(args, 'child');
        if (directChild != null &&
            (_flutterType(directChild.staticType, 'Expanded') ||
                _flutterType(directChild.staticType, 'Flexible'))) {
          index.issue(
            'F05-01',
            source,
            directChild,
            'Resolved Expanded/Flexible widget is passed directly as child of non-Flex Flutter widget ${cls.displayName}.',
            'Place Expanded/Flexible directly inside a Row, Column, or Flex parent.',
          );
        }
      }

      // Q01-01: resolved dart:ui Color literal when design_token_policy is enabled.
      if (index.snapshot.policy['design_token_policy'] == true &&
          _subtype(cls, (e) => _framework(e, 'Widget'))) {
        for (final arg in args.arguments.whereType<NamedArgument>()) {
          if (!const {
            'color',
            'backgroundColor',
            'foregroundColor',
          }.contains(arg.name.lexeme)) {
            continue;
          }
          final val = arg.argumentExpression;
          if (val is InstanceCreationExpression &&
              _dart(
                val.constructorName.element?.enclosingElement,
                'Color',
                'dart:ui',
              )) {
            index.issue(
              'Q01-01',
              source,
              arg,
              'Resolved dart:ui Color constructor bypasses configured design token policy on ${cls.displayName}.${arg.name.lexeme}.',
              'Reference an approved Theme/design-system color token instead of a hardcoded Color literal.',
            );
          }
        }
      }

      // Q01-02: resolved component style divergence for configured component_style_roles.
      final styleRoles = mapOf(policy['component_style_roles']);
      if (styleRoles.containsKey(cls.displayName)) {
        final fields = styleRoles[cls.displayName];
        if (fields is List) {
          for (final field in fields.whereType<String>()) {
            final v = _namedArg(args, field);
            if (v == null) continue;
            final isLitNum = v is IntegerLiteral || v is DoubleLiteral;
            final isColor =
                v is InstanceCreationExpression &&
                _dart(
                  v.constructorName.element?.enclosingElement,
                  'Color',
                  'dart:ui',
                );
            if (!isLitNum && !isColor) continue;
            final hash = v.toSource();
            final key = '${_origin(cls)}#${cls.displayName}:$field';
            final prev = styleRolesSeen[key];
            if (prev == null) {
              styleRolesSeen[key] = (
                path: source.path,
                offset: v.offset,
                hash: hash,
              );
            } else if (prev.hash != hash) {
              index.issue(
                'Q01-02',
                source,
                v,
                'Resolved ${cls.displayName}.$field style value diverges from peer at ${prev.path}.',
                'Standardize shared component styling via ThemeData or reusable design-system components.',
              );
            }
          }
        }
      }

      // Q02-01: resolved Flutter TextStyle(fontSize: ...) outside configured scale.
      final fontSizes = policy['font_sizes'];
      if (fontSizes is List &&
          fontSizes.whereType<num>().isNotEmpty &&
          _framework(cls, 'TextStyle')) {
        final fs = _namedArg(args, 'fontSize');
        final val = fs is IntegerLiteral
            ? fs.value
            : fs is DoubleLiteral
            ? fs.value
            : null;
        if (val != null && !fontSizes.contains(val)) {
          index.issue(
            'Q02-01',
            source,
            fs!,
            'Resolved Flutter TextStyle fontSize $val falls outside configured typography scale.',
            'Use a typography token from Theme.of(context).textTheme matching the approved type scale.',
          );
        }
      }

      // Q03-01: resolved Container/SizedBox/ConstrainedBox literal width exceeding narrow viewport.
      final narrowWidth = policy['narrow_viewport_width'];
      if (narrowWidth is num &&
          narrowWidth.isFinite &&
          narrowWidth > 0 &&
          (_framework(cls, 'Container') ||
              _framework(cls, 'SizedBox') ||
              _framework(cls, 'ConstrainedBox'))) {
        final w = _namedArg(args, 'width');
        final val = w is IntegerLiteral
            ? w.value
            : w is DoubleLiteral
            ? w.value
            : null;
        if (val != null && val > narrowWidth) {
          index.issue(
            'Q03-01',
            source,
            w!,
            'Resolved ${cls.displayName} literal width $val exceeds configured narrow viewport width $narrowWidth.',
            'Use responsive constraints (LayoutBuilder, ConstrainedBox, Flexible) instead of fixed wide pixel widths.',
          );
        }
      }

      // Q04-01: resolved IconButton without tooltip and not enclosed by resolved Semantics/Tooltip.
      if (_framework(cls, 'IconButton')) {
        final hasTooltip = _namedArg(args, 'tooltip') != null;
        final wrappedInSemantics = _hasSemanticLabelAncestor(n);
        if (!hasTooltip && !wrappedInSemantics) {
          index.issue(
            'Q04-01',
            source,
            n,
            'Resolved Flutter IconButton lacks tooltip and has no enclosing Semantics/Tooltip widget in this build tree.',
            'Provide a descriptive tooltip or wrap the control in Semantics(label: ...) and verify with a screen reader.',
          );
        }
      }

      // Q10-02: resolved Flutter Text with hardcoded alphabetic string literal in localized_paths.
      final localizedPaths = policy['localized_paths'];
      if (localizedPaths is List &&
          localizedPaths.whereType<String>().any(source.path.startsWith) &&
          _framework(cls, 'Text') &&
          args.arguments.isNotEmpty) {
        final first = args.arguments.first.argumentExpression;
        if (first is SimpleStringLiteral &&
            RegExp(r'[A-Za-z]{2,}').hasMatch(first.value)) {
          index.issue(
            'Q10-02',
            source,
            first,
            'Resolved Flutter Text widget uses a hardcoded alphabetic string literal within localized scope; text withheld.',
            'Move user-facing strings to your localization catalog (ARB/l10n) and reference localized getters.',
          );
        }
      }

      // P03-01: resolved Flutter ListView(children: items.map(...).toList() / [for ...]).
      if (_framework(cls, 'ListView')) {
        final ch = _namedArg(args, 'children');
        final eagerToList =
            ch is MethodInvocation &&
            ch.methodName.name == 'toList' &&
            _origin(ch.methodName.element).startsWith('dart:');
        final eagerFor =
            ch is ListLiteral && ch.elements.any((x) => x is ForElement);
        if (eagerToList || eagerFor) {
          index.issue(
            'P03-01',
            source,
            ch!,
            'Resolved Flutter ListView eagerly materializes children via ${eagerToList ? 'Iterable.toList()' : 'collection-for'}; item bounds unknown.',
            'Prefer ListView.builder or SliverList.builder for dynamic or potentially large collections.',
          );
        }
      }
    }

    // Q06-02: resolved Dio BaseOptions missing connectTimeout/receiveTimeout, or dart:io HttpClient without connectionTimeout.
    if (policy['require_dio_timeouts'] == true && cls is InterfaceElement) {
      if (cls.name == 'BaseOptions' &&
          _origin(cls).startsWith('package:dio/')) {
        if (_namedArg(args, 'connectTimeout') == null ||
            _namedArg(args, 'receiveTimeout') == null) {
          index.issue(
            'Q06-02',
            source,
            n,
            'Resolved package:dio BaseOptions lacks explicit connectTimeout or receiveTimeout.',
            'Configure explicit finite connectTimeout and receiveTimeout budgets on HTTP client options.',
          );
        }
      } else if (cls.name == 'HttpClient' &&
          (_origin(cls) == 'dart:io' || _origin(cls) == 'dart:_http')) {
        final fn = n.thisOrAncestorOfType<FunctionBody>();
        if (fn != null && !fn.toSource().contains('connectionTimeout')) {
          index.issue(
            'Q06-02',
            source,
            n,
            'Resolved dart:io HttpClient constructed without visible connectionTimeout configuration in enclosing function.',
            'Set an explicit finite connectionTimeout on HttpClient instances.',
          );
        }
      }
    }

    // P04-01: resolved dart:async Timer.periodic with resolved Duration below minimum_periodic_seconds.
    final minPeriod = policy['minimum_periodic_seconds'];
    if (minPeriod is num &&
        minPeriod.isFinite &&
        minPeriod > 0 &&
        ctor != null &&
        ctor.name == 'periodic' &&
        _dart(cls, 'Timer', 'dart:async') &&
        args.arguments.isNotEmpty) {
      final dur = args.arguments.first.argumentExpression;
      if (dur is InstanceCreationExpression &&
          _dart(
            dur.constructorName.element?.enclosingElement,
            'Duration',
            'dart:core',
          )) {
        final secArg = _namedArg(dur.argumentList, 'seconds');
        final msArg = _namedArg(dur.argumentList, 'milliseconds');
        final double? seconds = secArg is IntegerLiteral && secArg.value != null
            ? secArg.value!.toDouble()
            : msArg is IntegerLiteral && msArg.value != null
            ? msArg.value! / 1000.0
            : null;
        if (seconds != null && seconds < minPeriod) {
          index.issue(
            'P04-01',
            source,
            n,
            'Resolved dart:async Timer.periodic interval (${seconds}s) is below configured minimum (${minPeriod}s).',
            'Increase periodic interval, coalesce work, or use OS-scheduled background work to protect battery life.',
          );
        }
      }
    }

    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitCatchClause(CatchClause n) {
    if (n.body.statements.isEmpty) {
      final raw = source.text.substring(n.body.offset, n.body.end);
      if (!raw.contains('//') && !raw.contains('/*')) {
        final exType = n.exceptionType?.type?.getDisplayString();
        index.issue(
          'Q09-01',
          source,
          n,
          'Resolved empty catch clause${exType != null ? ' (on $exType)' : ''} silently swallows exceptions with no handler or comment.',
          'Handle, rethrow, or log the exception explicitly, or document why ignoring it is safe.',
        );
      }
    }
    super.visitCatchClause(n);
  }
}

class _ClosureAwareKeyProbe extends RecursiveAstVisitor<void> {
  final void Function(InstanceCreationExpression node, Expression keyArg) onKey;
  _ClosureAwareKeyProbe(this.onKey);
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    final cls = n.constructorName.element?.enclosingElement;
    if (_framework(cls, 'ValueKey') && n.argumentList.arguments.isNotEmpty) {
      onKey(n, n.argumentList.arguments.first.argumentExpression);
    }
    super.visitInstanceCreationExpression(n);
  }
}

bool _isMapType(DartType? t) =>
    t is InterfaceType &&
    _subtype(t.element, (e) => _dart(e, 'Map', 'dart:core'));

bool _isListType(DartType? t) =>
    t is InterfaceType &&
    _subtype(t.element, (e) => _dart(e, 'List', 'dart:core'));

Expression? _namedArg(ArgumentList args, String name) {
  for (final a in args.arguments.whereType<NamedArgument>()) {
    if (a.name.lexeme == name) return a.argumentExpression;
  }
  return null;
}

bool _hasSemanticLabelAncestor(AstNode node) {
  AstNode? cur = node.parent;
  var hops = 0;
  while (cur != null && hops < 12) {
    if (cur is InstanceCreationExpression) {
      final cls = cur.constructorName.element?.enclosingElement;
      if (_framework(cls, 'Semantics') || _framework(cls, 'Tooltip')) {
        return true;
      }
      hops++;
    }
    cur = cur.parent;
  }
  return false;
}

bool _unconditionallyReturnsTrue(Expression expr) {
  if (expr is! FunctionExpression) return false;
  final body = expr.body;
  if (body is ExpressionFunctionBody) {
    final e = body.expression;
    return e is BooleanLiteral && e.value;
  }
  if (body is BlockFunctionBody && body.block.statements.length == 1) {
    final st = body.block.statements.single;
    if (st is ReturnStatement) {
      final e = st.expression;
      return e is BooleanLiteral && e.value;
    }
  }
  return false;
}

String? _featureSegment(String path) =>
    RegExp(r'^lib/features/([^/]+)/').firstMatch(path)?.group(1);

int _semanticComplexity(FunctionBody body) {
  final v = _SemanticBranches();
  body.accept(v);
  return v.count;
}

class _SemanticBranches extends RecursiveAstVisitor<void> {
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
    if (const {'&&', '||', '??'}.contains(n.operator.lexeme)) count++;
    super.visitBinaryExpression(n);
  }

  @override
  void visitFunctionExpression(FunctionExpression n) {}
  @override
  void visitFunctionDeclaration(FunctionDeclaration n) {}
}

List<String> _bodyTokens(AstNode node) {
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

List<String> _normalizeCloneTokens(
  List<String> tokens, {
  required bool parameterized,
}) {
  final ids = <String, int>{};
  const fixed = {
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
  return [
    for (final t in tokens)
      if (RegExp(r'''^(?:[0-9]|["'])''').hasMatch(t))
        parameterized ? '#literal' : t
      else if (RegExp(r'^[A-Za-z_$][A-Za-z0-9_$]*$').hasMatch(t) &&
          !fixed.contains(t))
        '#id${ids.putIfAbsent(t, () => ids.length)}'
      else
        t,
  ];
}

String _hashTokens(List<String> tokens) =>
    sha256.convert(utf8.encode(jsonEncode(tokens))).toString();

/// Cross-file semantic gap checks run after all resolved units are visited:
/// A02-01 (resolved constructor DI cycles), A02-02 (shared mutable static writes),
/// A06-02 (resolved feature-local utility ownership), A01-02 (multi-signal arch),
/// E01-01 (missing direct dependency via resolved references), and E02-02 (dev-only).
void _runSemanticGapChecks(_Index index) {
  final policy = mapOf(index.snapshot.policy['engineering']);
  final prodDeps = index.snapshot.deps.keys.toSet();
  final devDeps = index.snapshot.devDeps.keys.toSet();
  final styleSeen = <String, ({String path, int offset, String hash})>{};
  final exactClones =
      <
        String,
        ({SourceUnit u, FunctionBody body, String exact, String ident})
      >{};
  final identClones =
      <
        String,
        ({SourceUnit u, FunctionBody body, String exact, String ident})
      >{};
  final paramClones =
      <
        String,
        ({SourceUnit u, FunctionBody body, String exact, String ident})
      >{};

  for (final entry in index.resolvedAst.entries) {
    if (!index.extendedRoom) break;
    final source =
        index.allowed[p.normalize(p.join(index.snapshot.root, entry.key))];
    if (source == null || !source.handwritten) continue;
    final visitor = _GapVisitor(
      index,
      source,
      policy: policy,
      prodDeps: prodDeps,
      devDeps: devDeps,
      flutter: index.snapshot.flutter,
      styleRolesSeen: styleSeen,
      exactClones: exactClones,
      identClones: identClones,
      paramClones: paramClones,
    );
    entry.value.accept(visitor);
    visitor.finishUnit();
  }

  // A02-01: resolved constructor parameter dependency cycles across concrete local classes.
  final ctorGraph = <String, Set<String>>{};
  final classNodes = <String, InterfaceElement>{};
  for (final entry in index.classes.entries) {
    final cls = entry.value;
    if (cls is! ClassElement || cls.isAbstract) continue;
    classNodes[entry.key] = cls;
    for (final ctor in cls.constructors) {
      if (ctor.isFactory) continue;
      for (final param in ctor.formalParameters) {
        final t = param.type;
        if (t is InterfaceType) {
          final targetId = index.symbol(t.element);
          if (targetId != null &&
              targetId != entry.key &&
              index.classes.containsKey(targetId)) {
            ctorGraph.putIfAbsent(entry.key, () => {}).add(targetId);
          }
        }
      }
    }
  }
  for (final cycle in _localScc(ctorGraph).where((c) => c.length > 1)) {
    final first = index.symbols[cycle.first];
    if (first == null) continue;
    final u =
        index.allowed[p.normalize(p.join(index.snapshot.root, first.path))];
    if (u != null && u.production && u.handwritten && index.room) {
      final names = cycle
          .map((id) => index.symbols[id]?.name ?? id)
          .join(' -> ');
      index.issues.add(
        SemanticIssue(
          'A02-01',
          first.path,
          first.offset,
          'Resolved concrete constructor dependency cycle across ${cycle.length} classes: $names.',
          'Break the circular concrete dependency using an abstraction/interface or event boundary.',
        ),
      );
    }
  }

  // A02-02: resolved static/top-level mutable writes from >= 2 features.
  for (final entry in index.sharedMutableWrites.entries) {
    if (entry.value.length < 2) continue;
    final sym = index.symbols[entry.key];
    if (sym == null) continue;
    if (index.room) {
      final features = entry.value.toList()..sort();
      index.issues.add(
        SemanticIssue(
          'A02-02',
          sym.path,
          sym.offset,
          'Resolved mutable global/static symbol ${sym.name} is written across ${features.length} features (${features.join(', ')}).',
          'Encapsulate mutable shared state behind an explicit scoped state container or repository.',
        ),
      );
    }
  }

  // A06-02: resolved cross-feature utility ownership in lib/(shared|common|core)/.
  final incomingByFile = <String, Set<String>>{};
  for (final r in index.refs) {
    final targetPath = index.symbols[r.target]?.path;
    if (targetPath != null && targetPath != r.path) {
      incomingByFile.putIfAbsent(targetPath, () => {}).add(r.path);
    }
  }
  for (final path in index.resolved) {
    if (!RegExp(r'^lib/(shared|common|core)/').hasMatch(path)) continue;
    final consumers = incomingByFile[path] ?? const <String>{};
    if (consumers.isEmpty) continue;
    final features = consumers.map(_featureSegment).whereType<String>().toSet();
    final nonFeature = consumers
        .where((c) => _featureSegment(c) == null)
        .isNotEmpty;
    if (features.length == 1 && !nonFeature && index.room) {
      index.issues.add(
        SemanticIssue(
          'A06-02',
          path,
          0,
          'Resolved references to shared file $path come exclusively from feature ${features.single}.',
          'Review whether this file belongs inside lib/features/${features.single}/ unless broader reuse is planned.',
        ),
      );
    }
  }

  // E01-01: resolved reference to external package missing from direct dependencies.
  for (final entry in index.missingDirectPkgRefs.values) {
    if (index.room) {
      index.issues.add(
        SemanticIssue(
          'E01-01',
          entry.source.path,
          0,
          'Resolved reference uses external package ${entry.pkg} which is not declared in dependencies${entry.inDev ? ' (declared in dev_dependencies)' : ''}.',
          'Declare ${entry.pkg} in dependencies if direct usage is intentional, or keep it behind an internal wrapper.',
        ),
      );
    }
  }

  // E02-02: configured dev_only_packages declared in dependencies with resolved references only in dev scopes.
  final devOnlyRaw = policy['dev_only_packages'];
  if (devOnlyRaw is List) {
    final devOnly = devOnlyRaw.whereType<String>().toSet();
    for (final pkg in devOnly.where(prodDeps.contains)) {
      final refFiles = index.packageReferences[pkg] ?? const <String>{};
      if (refFiles.isNotEmpty &&
          refFiles.every(
            (f) =>
                RegExp(r'^(test|integration_test|tool|benchmark)/').hasMatch(f),
          ) &&
          index.room) {
        index.issues.add(
          SemanticIssue(
            'E02-02',
            'pubspec.yaml',
            0,
            'Resolved references to configured dev-only package $pkg occur exclusively in development scopes (${refFiles.length} file(s)), but it is declared in dependencies.',
            'Move $pkg to dev_dependencies if no production runtime or build hook requires it.',
          ),
        );
      }
    }
  }

  // A01-02: multi-signal architecture classification summary.
  final resolvedProd = index.resolved
      .where((p) => p.startsWith('lib/'))
      .toList();
  final featureFiles = resolvedProd
      .where((p) => p.startsWith('lib/features/'))
      .length;
  final layerFiles = resolvedProd
      .where(
        (p) =>
            RegExp(r'^lib/(data|domain|presentation|ui|services|controllers)/')
                .hasMatch(p),
      )
      .length;
  final roleCounts = <String, int>{};
  for (final roles in index.classRoles.values) {
    for (final r in roles) {
      roleCounts.update(r, (v) => v + 1, ifAbsent: () => 1);
    }
  }
  index.architectureSignals = {
    'resolvedLibFiles': resolvedProd.length,
    'featurePaths': featureFiles,
    'layerPaths': layerFiles,
    'resolvedRoles': roleCounts,
    'candidatePattern': featureFiles >= 3 && featureFiles > layerFiles * 2
        ? 'feature-first candidate'
        : layerFiles >= 3 && layerFiles > featureFiles * 2
        ? 'layer-first candidate'
        : resolvedProd.length >= 4
        ? 'hybrid or custom'
        : 'insufficient_evidence',
  };
}

List<List<String>> _localScc(Map<String, Set<String>> graph) {
  final nodes = <String>{...graph.keys, ...graph.values.expand((x) => x)};
  final seen = <String>{}, order = <String>[];
  for (final start in nodes) {
    if (!seen.add(start)) continue;
    final stack = <({String node, Iterator<String> it})>[
      (node: start, it: (graph[start] ?? const <String>{}).iterator),
    ];
    while (stack.isNotEmpty) {
      final top = stack.last;
      if (top.it.moveNext()) {
        final next = top.it.current;
        if (seen.add(next)) {
          stack.add((
            node: next,
            it: (graph[next] ?? const <String>{}).iterator,
          ));
        }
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
      for (final n in rev[node] ?? const <String>{}) {
        if (seen.add(n)) stack.add(n);
      }
    }
    result.add(comp..sort());
  }
  return result;
}
