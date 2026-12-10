import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/native_analyzer.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;
import 'semantic_engine_test.dart' as sem_fixture;

const _timeout = Timeout(Duration(minutes: 3));

Directory _richFlutterFixture() {
  final root = sem_fixture.configured(flutter: true);
  final cfg = jsonDecode(
    File(p.join(root.path, '.dart_tool', 'package_config.json'))
        .readAsStringSync(),
  ) as Map<String, dynamic>;
  final flutterPkg = (cfg['packages'] as List).cast<Map>().firstWhere(
    (e) => e['name'] == 'flutter',
  );
  final widgetsFile = File(
    p.join(
      Uri.parse(flutterPkg['rootUri'] as String).toFilePath(),
      'lib',
      'widgets.dart',
    ),
  );
  widgetsFile.writeAsStringSync('''
${widgetsFile.readAsStringSync()}
class Key { const Key(); }
class GlobalKey extends Key { GlobalKey(); }
class ValueKey<T> extends Key { final T value; const ValueKey(this.value); }
class BuildContext { bool get mounted => true; }
class Flex extends Widget { final List<Widget> children; Flex({Key? key, this.children = const []}); }
class Row extends Flex { Row({super.key, super.children}); }
class Column extends Flex { Column({super.key, super.children}); }
class Container extends Widget { final Widget? child; final double? width; Container({Key? key, this.child, this.width}); }
class Expanded extends Widget { final Widget child; Expanded({Key? key, required this.child}); }
class Semantics extends Widget { final Widget child; final String? label; Semantics({Key? key, this.label, required this.child}); }
class IconButton extends Widget { final String? tooltip; IconButton({Key? key, this.tooltip}); }
class ListView extends Widget { final List<Widget> children; ListView({Key? key, this.children = const []}); }
class Text extends Widget { final String data; Text(this.data, {Key? key}); }
''');
  return root;
}

void main() {
  group('REF-006 unified session & CFG hardening', () {
    test(
      'scanSemantics captures embedded diagnostics in single pass',
      () async {
        final root = sem_fixture.configured();
        base.put(root, 'lib/good.dart', 'int ok() => 1;');
        base.put(root, 'lib/bad.dart', 'final int x = "not_an_int";');
        final snap = discover(root.path);
        final sem = await scanSemantics(snap);
        expect(sem.embeddedDiagnostics, isNotNull);
        expect(
          sem.embeddedDiagnostics!.facts.any(
            (f) => f.path == 'lib/bad.dart' && f.code == 'invalid_assignment',
          ),
          isTrue,
        );
        expect(sem.resolvedPaths, contains('lib/good.dart'));
      },
      timeout: _timeout,
    );

    test(
      'try/catch propagates awaited state to catch block for F09-02',
      () async {
        final root = _richFlutterFixture();
        base.put(
          root,
          'lib/a.dart',
          "import 'package:flutter/widgets.dart';\n"
              "Future<void> fetch() async {}\n"
              "class C extends State<int> {\n"
              "  Future<void> load() async {\n"
              "    try {\n"
              "      await fetch();\n"
              "      throw StateError('boom');\n"
              "    } catch (_) {\n"
              "      setState(() {});\n"
              "    }\n"
              "  }\n"
              "}\n",
        );
        final sem = await sem_fixture.resolved(root);
        expect(sem.issues.any((i) => i.rule == 'F09-02'), isTrue);
      },
      timeout: _timeout,
    );

    test(
      'loop-carried taint propagates across fixed-point iterations',
      () async {
        final root = sem_fixture.configured();
        base.put(
          root,
          'lib/a.dart',
          'String readSecret() => "s";\n'
              'void writeSink(String v) {}\n'
              'void run(int n) {\n'
              '  var a = "";\n'
              '  var b = "";\n'
              '  for (var i = 0; i < n; i++) {\n'
              '    b = a;\n'
              '    a = readSecret();\n'
              '  }\n'
              '  writeSink(b);\n'
              '}\n',
        );
        base.put(
          root,
          'refino.yaml',
          "engineering:\n"
              "  semantic_taint_sources: ['package:audit_fixture/a.dart#readSecret']\n"
              "  semantic_taint_sinks: ['package:audit_fixture/a.dart#writeSink']\n",
        );
        final sem = await sem_fixture.resolved(root);
        expect(sem.issues.any((i) => i.rule == 'Q07-01'), isTrue);
      },
      timeout: _timeout,
    );
  });

  group('REF-007 semantic contract gaps', () {
    test(
      'D08-02 detects unbounded resolved Map cache and abstains when evicted',
      () async {
        final root = sem_fixture.configured();
        base.put(
          root,
          'lib/a.dart',
          'class Bad { final Map<String, int> cache = {}; void put(String k) { cache[k] = 1; } }\n'
              'class Good { final Map<String, int> cache = {}; void put(String k) { cache[k] = 1; } void reset() { cache.clear(); } }\n',
        );
        final sem = await sem_fixture.resolved(root);
        final d08 = sem.issues.where((i) => i.rule == 'D08-02').toList();
        expect(d08, hasLength(1));
      },
      timeout: _timeout,
    );

    test('F02-01, F02-02, F05-01, Q04-01, P03-01 resolved Flutter checks', () async {
      final root = _richFlutterFixture();
      base.put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart';\n"
            "class PageState extends State<int> {\n"
            "  final g = GlobalKey();\n"
            "  final List<String> items = ['a', 'b'];\n"
            "  void reorder() { items.sort(); }\n"
            "  Widget build(BuildContext c) {\n"
            "    final dupKey = Row(children: [Container(key: g), Container(key: g)]);\n"
            "    final badExpanded = Container(child: Expanded(child: Text('x')));\n"
            "    final okExpanded = Row(children: [Expanded(child: Text('ok'))]);\n"
            "    final badIcon = IconButton();\n"
            "    final okIcon = Semantics(label: 'Go', child: IconButton());\n"
            "    final eager = ListView(children: items.map((e) => Text(e)).toList());\n"
            "    Widget item(int index) => Container(key: ValueKey(index));\n"
            "    return Column(children: [dupKey, badExpanded, okExpanded, badIcon, okIcon, eager, item(0)]);\n"
            "  }\n"
            "}\n",
      );
      final sem = await sem_fixture.resolved(root);
      expect(sem.issues.where((i) => i.rule == 'F02-01'), hasLength(1));
      expect(sem.issues.where((i) => i.rule == 'F02-02'), hasLength(1));
      expect(sem.issues.where((i) => i.rule == 'F05-01'), hasLength(1));
      expect(sem.issues.where((i) => i.rule == 'Q04-01'), hasLength(1));
      expect(sem.issues.where((i) => i.rule == 'P03-01'), hasLength(1));
    }, timeout: _timeout);

    test('A02-01 resolved constructor DI cycle and A02-02 cross-feature mutable writes', () async {
      final root = sem_fixture.configured();
      base.put(
        root,
        'lib/core/state.dart',
        'class Shared { static int value = 0; }',
      );
      base.put(
        root,
        'lib/features/a/a.dart',
        "import '../../core/state.dart'; void fa() { Shared.value = 1; }",
      );
      base.put(
        root,
        'lib/features/b/b.dart',
        "import '../../core/state.dart'; void fb() { Shared.value = 2; }",
      );
      base.put(
        root,
        'lib/svc_a.dart',
        "import 'svc_b.dart'; class Alpha { final Beta b; Alpha(this.b); }",
      );
      base.put(
        root,
        'lib/svc_b.dart',
        "import 'svc_a.dart'; class Beta { final Alpha a; Beta(this.a); }",
      );
      final sem = await sem_fixture.resolved(root);
      expect(sem.issues.where((i) => i.rule == 'A02-01'), isNotEmpty);
      expect(sem.issues.where((i) => i.rule == 'A02-02'), hasLength(1));
    }, timeout: _timeout);

    test('A06-02 shared utility referenced by single feature & A07-01 switch/?? complexity', () async {
      final root = sem_fixture.configured();
      base.put(
        root,
        'lib/shared/only_pay.dart',
        'int calc(int? x) => switch (x) { 1 => 1, 2 => 2, _ => x ?? 0 };',
      );
      base.put(
        root,
        'lib/features/pay/page.dart',
        "import '../../shared/only_pay.dart'; int go() => calc(1);",
      );
      base.put(
        root,
        'refino.yaml',
        'thresholds:\n  cyclomatic_complexity: 3\n',
      );
      final sem = await sem_fixture.resolved(root);
      expect(
        sem.issues.any(
          (i) => i.rule == 'A06-02' && i.path == 'lib/shared/only_pay.dart',
        ),
        isTrue,
      );
      expect(
        sem.issues.any(
          (i) => i.rule == 'A07-01' && i.path == 'lib/shared/only_pay.dart',
        ),
        isTrue,
      );
    }, timeout: _timeout);

    test('Q08-02 resolved HttpClient.badCertificateCallback and P04-01 Timer.periodic', () async {
      final root = sem_fixture.configured();
      base.put(
        root,
        'lib/a.dart',
        "import 'dart:async';\n"
            "import 'dart:io';\n"
            "void setup() {\n"
            "  final client = HttpClient();\n"
            "  client.badCertificateCallback = (c, h, p) => true;\n"
            "  Timer.periodic(Duration(seconds: 2), (_) {});\n"
            "}\n",
      );
      base.put(
        root,
        'refino.yaml',
        'engineering:\n  minimum_periodic_seconds: 10\n',
      );
      final sem = await sem_fixture.resolved(root);
      expect(sem.issues.where((i) => i.rule == 'Q08-02'), hasLength(1));
      expect(sem.issues.where((i) => i.rule == 'P04-01'), hasLength(1));
    }, timeout: _timeout);

    test(
      'native_analyzer handles Kotlin and Swift detach & result completion',
      () {
        final ktBad = analyzeNativeSource(
          'android/app/src/main/kotlin/P.kt',
          '''
class P : FlutterPlugin {
  override fun onAttachedToEngine(b: FlutterPluginBinding) {
    channel.setMethodCallHandler(this)
  }
  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "ping" -> result.success("ok")
    }
  }
}
''',
          checkDetach: true,
          checkResultCompletion: true,
        );
        expect(ktBad.map((f) => f.rule), containsAll(['E06-02', 'E07-02']));

        final swiftBad = analyzeNativeSource(
          'ios/Runner/Plugin.swift',
          '''
class Plugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    registrar.addMethodCallDelegate(instance, channel: channel)
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
      case "ping": result("ok")
    }
  }
}
''',
          checkDetach: true,
          checkResultCompletion: true,
        );
        expect(swiftBad.map((f) => f.rule), containsAll(['E06-02', 'E07-02']));

        final ktGood = analyzeNativeSource(
          'android/app/src/main/kotlin/Good.kt',
          '''
class Good : FlutterPlugin {
  override fun onAttachedToEngine(b: FlutterPluginBinding) {
    channel.setMethodCallHandler(this)
  }
  override fun onDetachedFromEngine(b: FlutterPluginBinding) {
    channel.setMethodCallHandler(null)
  }
  override fun onMethodCall(call: MethodCall, result: Result) {
    when (call.method) {
      "ping" -> result.success("ok")
      else -> result.notImplemented()
    }
  }
}
''',
          checkDetach: true,
          checkResultCompletion: true,
        );
        expect(ktGood, isEmpty);
      },
    );
  });

  group('REF-008 Pub workspaces & formal suppressions', () {
    test(
      'workspace member inherits shared workspace package_config and resolves',
      () async {
        final wsRoot = Directory.systemTemp.createTempSync('refino-ws-');
        addTearDown(() => wsRoot.deleteSync(recursive: true));
        base.put(
          wsRoot,
          'pubspec.yaml',
          "name: ws_root\nenvironment:\n  sdk: ^3.13.0\nworkspace:\n  - pkgs/app\n",
        );
        base.put(
          wsRoot,
          'pkgs/app/pubspec.yaml',
          "name: ws_app\nresolution: workspace\nenvironment:\n  sdk: ^3.13.0\n",
        );
        base.put(wsRoot, 'pkgs/app/lib/main.dart', 'int answer() => 42;\n');
        base.put(
          wsRoot,
          '.dart_tool/package_config.json',
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {
                'name': 'ws_app',
                'rootUri': '../pkgs/app',
                'packageUri': 'lib/',
                'languageVersion': '3.13',
              },
            ],
          }),
        );
        final memberDir = p.join(wsRoot.path, 'pkgs', 'app');
        final snap = discover(memberDir);
        expect(snap.workspaceRoot, isNotNull);
        expect(snap.packageConfigPresent, isTrue);
        final sem = await scanSemantics(snap);
        expect(sem.resolvedPaths, contains('lib/main.dart'));
      },
      timeout: _timeout,
    );

    test('active suppression hides finding without earning pass credit; expired suppression ignored', () async {
      final root = base.fixture();
      base.put(root, 'lib/BadOne.dart', 'class BadOne {}');
      base.put(root, 'lib/BadTwo.dart', 'class BadTwo {}');
      base.put(
        root,
        'refino.yaml',
        'suppressions:\n'
            '  - ruleId: D09-01\n'
            '    path: lib/BadOne.dart\n'
            '    reason: Legacy public entrypoint\n'
            '    owner: platform-team\n'
            '    expiresUtc: "2099-01-01T00:00:00Z"\n'
            '  - ruleId: D09-01\n'
            '    path: lib/BadTwo.dart\n'
            '    reason: Expired waiver\n'
            '    owner: platform-team\n'
            '    expiresUtc: "2020-01-01T00:00:00Z"\n',
      );
      final outcomes = await evaluate(discover(root.path), {
        'D09-01',
      }, skipDiagnostics: true);
      expect(outcomes.single.findings.map((f) => f.path), ['lib/BadTwo.dart']);
      expect(outcomes.single.suppressed.map((s) => s.finding.path), [
        'lib/BadOne.dart',
      ]);
      final m = metricsFor(outcomes);
      expect(m['suppressedCount'], 1);

      // When ALL violations are suppressed, rule must NOT earn pass credit.
      base.put(
        root,
        'refino.yaml',
        'suppressions:\n'
            '  - ruleId: D09-01\n'
            '    reason: All legacy files waived\n'
            '    owner: platform-team\n',
      );
      final allSup = await evaluate(discover(root.path), {
        'D09-01',
      }, skipDiagnostics: true);
      expect(allSup.single.findings, isEmpty);
      expect(allSup.single.suppressed, hasLength(2));
      final m2 = metricsFor(allSup);
      expect((m2['boundedConformance'] as Map)['eligibleRules'], 0);
    });
  });
}
