/// M4 Flutter Framework — Source Widget Inventory & Construction Graph.
///
/// Strictly distinguishes static source widget declarations and `build()`
/// construction edges from mounted runtime Widget / Element / RenderObject
/// trees (which require validated `refino-widget-tree-v1` runtime captures).
library;

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';

import '../discovery.dart';

const _widgetBases = {
  'StatelessWidget',
  'StatefulWidget',
  'InheritedWidget',
  'HookWidget',
  'ConsumerWidget',
  'ConsumerStatefulWidget',
  'RenderObjectWidget',
  'SingleChildRenderObjectWidget',
  'MultiChildRenderObjectWidget',
};

const _builderWidgets = {
  'ListView',
  'GridView',
  'SliverList',
  'LayoutBuilder',
  'Builder',
  'FutureBuilder',
  'StreamBuilder',
  'ValueListenableBuilder',
  'AnimatedBuilder',
  'BlocBuilder',
  'BlocConsumer',
  'Consumer',
  'Selector',
  'Obx',
};

class _WidgetAstVisitor extends RecursiveAstVisitor<void> {
  final SourceUnit unit;
  final List<Map<String, dynamic>> widgetClasses = [];
  final List<Map<String, dynamic>> constructionEdges = [];
  final Set<String> builderCallbacks = {};
  int constConstructions = 0;
  int keyedConstructions = 0;
  int repaintBoundaries = 0;
  int maxBuildDepth = 0;

  String? _currentWidget;
  bool _inBuild = false;
  int _depth = 0;

  _WidgetAstVisitor(this.unit);

  @override
  void visitClassDeclaration(ClassDeclaration n) {
    final name = className(n);
    final superName =
        n.extendsClause?.superclass.toSource().split('.').last ?? '';
    final isWidget = _widgetBases.contains(superName);
    final isState = superName == 'State' || superName.startsWith('State<');
    if (isWidget || isState) {
      final hasConstCtor = classMembers(n)
          .whereType<ConstructorDeclaration>()
          .any((c) => c.constKeyword != null);
      final hasDispose = classMembers(n)
          .whereType<MethodDeclaration>()
          .any((m) => m.name.lexeme == 'dispose');
      widgetClasses.add({
        'name': name,
        'path': unit.path,
        'line': unit.line(n.offset),
        'kind': isState ? 'State' : superName,
        'hasConstConstructor': hasConstCtor,
        if (isState) 'hasDispose': hasDispose,
      });
      final prev = _currentWidget;
      _currentWidget = name;
      super.visitClassDeclaration(n);
      _currentWidget = prev;
      return;
    }
    super.visitClassDeclaration(n);
  }

  @override
  void visitMethodDeclaration(MethodDeclaration n) {
    if (_currentWidget != null && n.name.lexeme == 'build') {
      final prevBuild = _inBuild;
      _inBuild = true;
      _depth = 0;
      super.visitMethodDeclaration(n);
      _inBuild = prevBuild;
      return;
    }
    super.visitMethodDeclaration(n);
  }

  void _recordConstruction({
    required String type,
    required String? ctorName,
    required int offset,
    required ArgumentList argList,
    required bool isConst,
    required void Function() visitChildren,
  }) {
    final target = ctorName == null ? type : '$type.$ctorName';
    if (isConst) constConstructions++;
    if (type == 'RepaintBoundary') repaintBoundaries++;
    if (_builderWidgets.contains(type) &&
        (ctorName == 'builder' ||
            ctorName == 'separated' ||
            type.endsWith('Builder'))) {
      builderCallbacks.add('${unit.path}:$_currentWidget->$target');
    }
    final hasKey = argList.arguments.any(
      (a) => a is NamedArgument && a.name.lexeme == 'key',
    );
    if (hasKey) keyedConstructions++;

    _depth++;
    if (_depth > maxBuildDepth) maxBuildDepth = _depth;
    if (constructionEdges.length < 1500) {
      constructionEdges.add({
        'from': _currentWidget,
        'to': target,
        'path': unit.path,
        'line': unit.line(offset),
        'isConst': isConst,
        'hasKey': hasKey,
      });
    }
    visitChildren();
    _depth--;
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    if (_inBuild && _currentWidget != null) {
      final type = n.constructorName.type.toSource().split('.').last;
      final ctorName = n.constructorName.name?.name;
      _recordConstruction(
        type: type,
        ctorName: ctorName,
        offset: n.offset,
        argList: n.argumentList,
        isConst: n.keyword?.lexeme == 'const',
        visitChildren: () => super.visitInstanceCreationExpression(n),
      );
      return;
    }
    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    if (_inBuild && _currentWidget != null) {
      final name = n.methodName.name;
      final targetSrc = n.target?.toSource().split('.').last;
      // Unresolved Dart AST parses `Scaffold(...)` and `ListView.builder(...)`
      // without `new`/`const` as MethodInvocation.
      if (targetSrc == null && RegExp(r'^[A-Z][A-Za-z0-9_]*$').hasMatch(name)) {
        _recordConstruction(
          type: name,
          ctorName: null,
          offset: n.offset,
          argList: n.argumentList,
          isConst: false,
          visitChildren: () => super.visitMethodInvocation(n),
        );
        return;
      }
      if (targetSrc != null &&
          RegExp(r'^[A-Z][A-Za-z0-9_]*$').hasMatch(targetSrc)) {
        _recordConstruction(
          type: targetSrc,
          ctorName: name,
          offset: n.offset,
          argList: n.argumentList,
          isConst: false,
          visitChildren: () => super.visitMethodInvocation(n),
        );
        return;
      }
    }
    super.visitMethodInvocation(n);
  }
}

/// Build the static source Widget Inventory and Construction Relationship Graph.
Map<String, dynamic> analyzeSourceWidgetTree(Snapshot s) {
  final classes = <Map<String, dynamic>>[];
  final edges = <Map<String, dynamic>>[];
  final builders = <String>{};
  var constCount = 0, keyCount = 0, repaintCount = 0, maxDepth = 0;

  for (final u in s.source) {
    if (!u.production) continue;
    final v = _WidgetAstVisitor(u);
    u.unit.accept(v);
    classes.addAll(v.widgetClasses);
    edges.addAll(v.constructionEdges);
    builders.addAll(v.builderCallbacks);
    constCount += v.constConstructions;
    keyCount += v.keyedConstructions;
    repaintCount += v.repaintBoundaries;
    if (v.maxBuildDepth > maxDepth) maxDepth = v.maxBuildDepth;
  }

  return {
    'sourceOnly': true,
    'mountedRuntimeTreeCaptured': false,
    'widgetClassCount': classes.length,
    'widgetClasses': classes.take(400).toList(),
    'constructionEdgeCount': edges.length,
    'constructionEdges': edges.take(800).toList(),
    'builderCallbacks': (builders.toList()..sort()).take(200).toList(),
    'constConstructionCount': constCount,
    'keyedConstructionCount': keyCount,
    'repaintBoundaryCount': repaintCount,
    'maxStaticBuildNestingDepth': maxDepth,
    'note': 'Static source widget inventory and build() construction candidates only. Actual mounted Widget, Element and RenderObject trees require a validated refino-widget-tree-v1 runtime capture.',
  };
}
