import 'dart:convert';
import 'dart:io';

import 'package:refino/refino.dart';
import 'package:refino/src/reporting.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

// These are test fixtures, not real Flutter SDK or device evidence. The fixture
// package named flutter is a small stand-in for public API identity tests.
Directory configured({bool flutter = false}) {
  final root = base.fixture(flutter: flutter);
  final packages = <Map<String, dynamic>>[
    {
      'name': 'audit_fixture',
      'rootUri': '../',
      'packageUri': 'lib/',
      'languageVersion': '3.5',
    },
  ];
  if (flutter) {
    final fake = Directory.systemTemp.createTempSync('refino-flutter-fixture-');
    addTearDown(() => fake.deleteSync(recursive: true));
    base.put(
      fake,
      'pubspec.yaml',
      "name: flutter\nenvironment:\n  sdk: '>=3.5.0 <4.0.0'\n",
    );
    base.put(fake, 'lib/widgets.dart', '''
class Widget {}
class State<T> { bool get mounted => true; void setState(void Function() fn) {} }
class TextEditingController { void dispose() {} }
class FocusNode { void dispose() {} }
class ScrollController { void dispose() {} }
class PageController extends ScrollController {}
class AnimationController { void dispose() {} }
class AppLifecycleListener { void dispose() {} }
''');
    packages.add({
      'name': 'flutter',
      'rootUri': fake.uri.toString(),
      'packageUri': 'lib/',
      'languageVersion': '3.5',
    });
  }
  base.put(
    root,
    '.dart_tool/package_config.json',
    jsonEncode({'configVersion': 2, 'packages': packages}),
  );
  return root;
}

Future<SemanticScan> resolved(Directory root) async {
  final scan = await scanSemantics(discover(root.path));
  expect(scan.resolvedPaths, isNotEmpty, reason: scan.detail);
  return scan;
}

const timeout = Timeout(Duration(minutes: 3));
void main() {
  test('missing package config is explicitly unassessed', () async {
    final root = base.fixture();
    base.put(root, 'lib/a.dart', 'class A {}');
    final scan = await scanSemantics(discover(root.path));
    expect(scan.status, 'not_assessed');
    expect(scan.resolvedPaths, isEmpty);
  });
  test('quick/skip SDK does not resolve', () async {
    final root = configured();
    base.put(root, 'lib/a.dart', 'class A {}');
    expect(
      (await scanSemantics(discover(root.path), enabled: false)).resolvedPaths,
      isEmpty,
    );
  });
  test('resolved named type and cross-file call target', () async {
    final root = configured();
    base.put(root, 'lib/a.dart', 'class A { void work() {} }');
    base.put(
      root,
      'lib/b.dart',
      "import 'a.dart' as aliased;\nvoid invoke(aliased.A a){a.work();}",
    );
    final scan = await resolved(root);
    expect(scan.resolvedPaths, containsAll(['lib/a.dart', 'lib/b.dart']));
    expect(scan.relatedFiles('lib/a.dart'), contains('lib/b.dart'));
    expect(
      scan.calls.any(
        (x) =>
            scan.symbols[x.target]?.name == 'work' &&
            scan.symbols[x.caller]?.name == 'invoke',
      ),
      isTrue,
    );
  }, timeout: timeout);
  test('same method name in two classes has distinct targets', () async {
    final root = configured();
    base.put(
      root,
      'lib/a.dart',
      'class A { void work() {} } class B { void work() {} } void run(A a,B b){a.work();b.work();}',
    );
    final scan = await resolved(root);
    final calls = scan.calls.where((c) => c.name == 'work').toList();
    expect(calls.map((c) => c.target).toSet(), hasLength(2));
  }, timeout: timeout);
  test('transitive inheritance identity indexed', () async {
    final root = configured();
    base.put(
      root,
      'lib/a.dart',
      'class A {} class B extends A {} class C extends B {}',
    );
    final scan = await resolved(root);
    expect(
      scan.inheritance.any(
        (r) =>
            scan.symbols[r['subtype']]?.name == 'C' &&
            scan.symbols[r['supertype']]?.name == 'A',
      ),
      isTrue,
    );
  }, timeout: timeout);
  test('constructor and method target do not collapse', () async {
    final root = configured();
    base.put(
      root,
      'lib/a.dart',
      'class A { A.named(); void call() {} } void go(){ A.named().call(); }',
    );
    final scan = await resolved(root);
    expect(
      scan.calls
          .where((c) => scan.symbols[c.caller]?.name == 'go')
          .map((c) => c.target)
          .toSet()
          .length,
      greaterThanOrEqualTo(2),
    );
  }, timeout: timeout);
  test('closure body is not attributed to enclosing caller', () async {
    final root = configured();
    base.put(
      root,
      'lib/a.dart',
      'void target() {} void go(){final cb=(){target();}; cb();}',
    );
    final scan = await resolved(root);
    expect(
      scan.calls.any(
        (c) => scan.symbols[c.caller]?.name == 'go' && c.name == 'target',
      ),
      isFalse,
    );
  }, timeout: timeout);
  test(
    'invalid resolution unit is not allowed to replace syntax findings',
    () async {
      final root = configured();
      base.put(root, 'lib/a.dart', 'class A {}');
      base.put(root, 'lib/b.dart', 'final int bad = "x";');
      final scan = await resolved(root);
      expect(scan.resolvedPaths, contains('lib/a.dart'));
      expect(scan.replaces('F03-01', 'lib/b.dart'), isFalse);
    },
    timeout: timeout,
  );
  test(
    'discarded resolved Future is a candidate; awaited call excluded',
    () async {
      final root = configured();
      base.put(
        root,
        'lib/a.dart',
        'Future<void> task() async {} Future<void> go() async { task(); await task(); }',
      );
      final scan = await resolved(root);
      expect(scan.issues.where((i) => i.rule == 'D05-01'), hasLength(1));
    },
    timeout: timeout,
  );
  test('resolved Flutter alias and indirect State subtype detected', () async {
    final root = configured(flutter: true);
    base.put(
      root,
      'lib/a.dart',
      "import 'package:flutter/widgets.dart' as f; class Base extends f.State<int> {} class Child extends Base { final resource = f.TextEditingController(); }",
    );
    final scan = await resolved(root);
    expect(
      scan.issues.any(
        (i) => i.rule == 'F03-01' && i.evidence.contains('resource'),
      ),
      isTrue,
    );
  }, timeout: timeout);
  test(
    'lookalike State and controller from local code not Flutter resources',
    () async {
      final root = configured(flutter: true);
      base.put(
        root,
        'lib/a.dart',
        'class State<T> {} class TextEditingController {} class Child extends State<int> { final resource = TextEditingController(); }',
      );
      final scan = await resolved(root);
      expect(scan.issues.where((i) => i.rule == 'F03-01'), isEmpty);
    },
    timeout: timeout,
  );
  test('direct field cleanup suppresses missing-cleanup candidate', () async {
    final root = configured(flutter: true);
    base.put(
      root,
      'lib/a.dart',
      "import 'package:flutter/widgets.dart'; class Child extends State<int> { final resource = TextEditingController(); void dispose(){resource.dispose();} }",
    );
    final scan = await resolved(root);
    expect(scan.issues.where((i) => i.rule == 'F03-01'), isEmpty);
  }, timeout: timeout);
  test('shadowed local variable cleanup is not field cleanup', () async {
    final root = configured(flutter: true);
    base.put(
      root,
      'lib/a.dart',
      "import 'package:flutter/widgets.dart'; class Child extends State<int> { final resource = TextEditingController(); void dispose(){final resource=TextEditingController();resource.dispose();} }",
    );
    final scan = await resolved(root);
    expect(scan.issues.where((i) => i.rule == 'F03-01'), hasLength(1));
  }, timeout: timeout);
  test('final local alias cleanup is tied to the resolved field', () async {
    final root = configured(flutter: true);
    base.put(
      root,
      'lib/a.dart',
      "import 'package:flutter/widgets.dart'; class Child extends State<int> { final resource = TextEditingController(); void dispose(){final alias=resource;alias.dispose();} }",
    );
    final scan = await resolved(root);
    expect(scan.issues.where((i) => i.rule == 'F03-01'), isEmpty);
  }, timeout: timeout);
  test('inferred declaration type and nullability are recorded', () async {
    final root = configured();
    base.put(root, 'lib/a.dart', 'String? nullableName; final count = 1;');
    final scan = await resolved(root);
    expect(
      scan.symbols.values.any((s) => s.name == 'count' && s.typeText == 'int'),
      isTrue,
    );
    expect(
      scan.symbols.values.any(
        (s) => s.name == 'nullableName' && s.typeText == 'String?',
      ),
      isTrue,
    );
  }, timeout: timeout);
  test('borrowed resource is not treated as inline allocation', () async {
    final root = configured(flutter: true);
    base.put(
      root,
      'lib/a.dart',
      "import 'package:flutter/widgets.dart'; class Child extends State<int> { final TextEditingController resource; Child(this.resource); }",
    );
    final scan = await resolved(root);
    expect(scan.issues.where((i) => i.rule == 'F03-01'), isEmpty);
  }, timeout: timeout);
  test(
    'mounted return guard versus unguarded direct async continuation',
    () async {
      final root = configured(flutter: true);
      base.put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart'; Future<void> task() async {} class Child extends State<int> { Future<void> good() async {await task();if(!mounted)return;setState((){});} Future<void> bad() async {await task();setState((){});} }",
      );
      final scan = await resolved(root);
      expect(scan.issues.where((i) => i.rule == 'F09-02'), hasLength(1));
    },
    timeout: timeout,
  );
  test(
    'static build helper path crosses source files to actual dart:io target',
    () async {
      final root = configured(flutter: true);
      base.put(
        root,
        'lib/helper.dart',
        "import 'dart:io'; String work()=>File('sample').readAsStringSync();",
      );
      base.put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart'; import 'helper.dart'; class Child extends Widget { String build()=>work(); }",
      );
      final scan = await resolved(root);
      expect(
        scan.issues.any(
          (i) =>
              i.rule == 'P01-02' &&
              i.path == 'lib/helper.dart' &&
              i.evidence.contains('lib/a.dart'),
        ),
        isTrue,
      );
    },
    timeout: timeout,
  );
  test(
    'resolved reference can cross policy boundary through barrel export',
    () async {
      final root = configured();
      base.put(root, 'lib/data/item.dart', 'class Item {}');
      base.put(root, 'lib/barrel.dart', "export 'data/item.dart';");
      base.put(
        root,
        'lib/ui/page.dart',
        "import '../barrel.dart'; Item make()=>Item();",
      );
      base.put(
        root,
        'refino.yaml',
        "forbidden_imports:\n  - from: lib/ui/\n    to: lib/data/\n",
      );
      final scan = await resolved(root);
      expect(
        scan.issues.any(
          (i) => i.rule == 'A01-01' && i.path == 'lib/ui/page.dart',
        ),
        isTrue,
      );
    },
    timeout: timeout,
  );
  test(
    'framework subtype supports folder suggestion without class suffix',
    () async {
      final root = configured(flutter: true);
      base.put(
        root,
        'lib/services/banner.dart',
        "import 'package:flutter/widgets.dart'; class Banner extends Widget {}",
      );
      base.put(root, 'lib/widgets/existing.dart', 'class Existing {}');
      final s = discover(root.path), scan = await resolved(root);
      expect(scan.primaryRoles['lib/services/banner.dart'], 'widget');
      final outcomes = await evaluate(
        s,
        {'A04-02'},
        skipDiagnostics: true,
        semanticScan: scan,
      );
      final plan = recommend(s, outcomes, semantic: scan);
      expect(
        plan.actions.any((a) => a.proposal['to'] == 'lib/widgets/banner.dart'),
        isTrue,
      );
    },
    timeout: timeout,
  );
  test(
    'resolved reference sites extend recommendation affected files',
    () async {
      final root = configured();
      base.put(root, 'lib/BadName.dart', 'class BadName {}');
      base.put(root, 'lib/barrel.dart', "export 'BadName.dart';");
      base.put(
        root,
        'lib/use.dart',
        "import 'barrel.dart'; BadName make()=>BadName();",
      );
      final s = discover(root.path), scan = await resolved(root);
      final outcomes = await evaluate(
        s,
        {'D09-01'},
        skipDiagnostics: true,
        semanticScan: scan,
      );
      final plan = recommend(s, outcomes, semantic: scan);
      expect(
        plan.actions.any((a) => a.affectedFiles.contains('lib/use.dart')),
        isTrue,
      );
    },
    timeout: timeout,
  );
  test(
    'semantic JSON contains no external absolute paths or source literals',
    () async {
      final root = configured();
      base.put(root, 'lib/a.dart', "String x()=> 'private-literal-example';");
      final scan = await resolved(root);
      final raw = jsonEncode(scan.toJson());
      expect(raw, isNot(contains(root.path)));
      expect(raw, isNot(contains('private-literal-example')));
    },
    timeout: timeout,
  );
  test('report exposes semantic inventory summary', () async {
    final root = configured();
    base.put(root, 'lib/a.dart', 'class A {}');
    final s = discover(root.path), scan = await resolved(root);
    final report = AuditReport(
      project: s.name,
      scope: 'full_audit',
      sdk: 'fixture',
      snapshot: s.digest,
      created: DateTime.utc(2026),
      sourceCount: s.units.length,
      limitations: const [],
      outcomes: const [],
      inventory: const {},
      reportFacts: {'semanticAnalysis': scan.toJson()},
    );
    final htmlText = renderHtml(report);
    expect(htmlText, contains('"resolvedUnits"'));
    expect(htmlText, contains('"localSymbols"'));
    expect(renderPlan(report), contains('Semantic analysis:'));
  }, timeout: timeout);
}
