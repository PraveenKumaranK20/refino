import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/catalog.dart';
import 'package:refino/src/commands.dart';
import 'package:refino/src/diagnostics.dart';
import 'package:refino/src/engines.dart';
import 'package:refino/src/reporting.dart';
import 'package:test/test.dart';

void put(Directory root, String path, String text) {
  final f = File(p.join(root.path, path));
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(text);
}

Directory fixture({bool flutter = false, String extra = ''}) {
  final root = Directory.systemTemp.createTempSync('refino-test-');
  addTearDown(() => root.deleteSync(recursive: true));
  put(
    root,
    'pubspec.yaml',
    "name: audit_fixture\nenvironment:\n  sdk: '>=3.5.0 <4.0.0'\n${flutter ? 'dependencies:\n  flutter:\n    sdk: flutter\n' : ''}$extra",
  );
  return root;
}

Future<Map<String, RuleOutcome>> scan(Directory root, Set<String> ids) async =>
    {
      for (final o in await evaluate(
        discover(root.path),
        ids,
        skipDiagnostics: true,
      ))
        o.id: o,
    };
void main() {
  group('command and catalog', () {
    test('all 124 contracts retained and selected by default', () {
      expect(catalog.length, 124);
      expect(parseArgs([]).selected.length, 124);
      expect(implementedIds.difference(byId.keys.toSet()), isEmpty);
    });
    test('combined domains use union and stable scope', () {
      final a = parseArgs(['--architecture', '--structure', '--naming']);
      final b = parseArgs(['--naming', '--structure', '--architecture']);
      expect(a.selected, b.selected);
      expect(a.scope, b.scope);
      expect(a.selected.contains('A04-01'), isTrue);
    });
    test('unknown flags and reserved deep rejected', () {
      expect(() => parseArgs(['--bogus']), throwsA(isA<CommandError>()));
      expect(() => parseArgs(['--deep']), throwsA(isA<CommandError>()));
    });
    test('conflicting commands rejected', () {
      expect(
        () => parseArgs(['--quick', '--full']),
        throwsA(isA<CommandError>()),
      );
      expect(
        () => parseArgs(['--offline', '--allow-execution']),
        throwsA(isA<CommandError>()),
      );
      expect(
        () => parseArgs(['--help', '--dart']),
        throwsA(isA<CommandError>()),
      );
    });
    test('quick only selects implemented P0 without diagnostics', () {
      expect(
        parseArgs(['--quick']).selected.every(
          (id) =>
              implementedIds.contains(id) &&
              !diagnosticIds.contains(id) &&
              !extendedEvidenceIds.contains(id) &&
              byId[id]!['priority'] == 'P0',
        ),
        isTrue,
      );
    });
    test('documentation has all domain commands', () {
      for (final domain in domains) {
        expect(commandReference(), contains('dart run refino --$domain'));
      }
    });
    test('machine format escapes preserved', () {
      expect(
        splitMachine(
          r'ERROR|COMPILE_TIME_ERROR|TYPE|C:\\x.dart|2|3|4|literal\|value',
        ).last,
        'literal|value',
      );
    });
  });
  group('technical spike', () {
    test('filename violation, valid and generated paths', () async {
      final root = fixture();
      put(root, 'lib/LoginScreen.dart', 'class LoginScreen {}');
      put(root, 'lib/login_screen.dart', 'class LoginScreen {}');
      put(root, 'lib/model.g.dart', 'class Model {}');
      final r = await scan(root, {'D09-01'});
      expect(r['D09-01']!.findings.map((x) => x.path), [
        'lib/LoginScreen.dart',
      ]);
    });
    test(
      'single public type filename candidate; multiple classes abstain',
      () async {
        final root = fixture();
        put(root, 'lib/common.dart', 'class CustomerRepository {}');
        put(root, 'lib/formatters.dart', 'class A {} class B {}');
        put(
          root,
          'lib/customer_repository.dart',
          'class CustomerRepository {}',
        );
        final r = await scan(root, {'A04-01'});
        expect(r['A04-01']!.findings.single.path, 'lib/common.dart');
        expect(r['A04-01']!.findings.single.kind, 'candidate');
      },
    );
    test('direct production dependency absent, test import ignored', () async {
      final root = fixture(extra: 'dev_dependencies:\n  path: any\n');
      put(
        root,
        'lib/source.dart',
        "import 'package:path/path.dart';\nvoid f() {}\n",
      );
      put(
        root,
        'test/source_test.dart',
        "import 'package:path/path.dart';\nvoid f() {}\n",
      );
      put(
        root,
        '.dart_tool/package_config.json',
        jsonEncode({
          'configVersion': 2,
          'packages': [
            {'name': 'audit_fixture', 'rootUri': '../', 'packageUri': 'lib/'},
            {'name': 'path', 'rootUri': '../', 'packageUri': 'lib/'},
          ],
        }),
      );
      final r = await scan(root, {'E01-01'});
      expect(r['E01-01']!.findings.single.kind, 'confirmed');
      expect(r['E01-01']!.findings.single.path, 'lib/source.dart');
    });
    test(
      'declared asset missing; existing asset and generated exception excluded',
      () async {
        final root = fixture(
          flutter: true,
          extra: 'flutter:\n  assets:\n    - assets/good.png\n    - assets/missing.png\n    - assets/generated.png\n',
        );
        put(root, 'assets/good.png', 'not an image; existence fixture');
        put(
          root,
          'refino.yaml',
          'generated_assets:\n  - assets/generated.png\n',
        );
        final r = await scan(root, {'P05-01'});
        expect(
          r['P05-01']!.findings.single.evidence,
          contains('assets/missing.png'),
        );
      },
    );
    test(
      'SDK embedded analyzer identifies real type diagnostic (requires SDK)',
      () async {
        final root = fixture();
        put(root, 'lib/bad.dart', "final int number = 'not an int';\n");
        put(
          root,
          '.dart_tool/package_config.json',
          jsonEncode({
            'configVersion': 2,
            'packages': [
              {
                'name': 'audit_fixture',
                'rootUri': '../',
                'packageUri': 'lib/',
                'languageVersion': '3.5',
              },
            ],
          }),
        );
        final r = await evaluate(discover(root.path), {'D01-01'});
        expect(
          r.single.findings.any(
            (f) => f.evidence.contains('invalid_assignment'),
          ),
          isTrue,
          reason: r.single.detail,
        );
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });
  group('engineering checks', () {
    test('literal import cycle and acyclic graph', () async {
      final root = fixture();
      put(root, 'lib/a.dart', "import 'b.dart';\nclass A {}\n");
      put(root, 'lib/b.dart', "import 'a.dart';\nclass B {}\n");
      put(root, 'lib/c.dart', 'class C {}');
      final r = await scan(root, {'A01-03'});
      expect(r['A01-03']!.findings.single.kind, 'observation');
    });
    test('graph SCC handles acyclic paths', () {
      expect(
        stronglyConnected({
          'a': {'b'},
          'b': {'c'},
        }).every((x) => x.length == 1),
        isTrue,
      );
    });
    test('folder policy absent is not assessed', () async {
      final root = fixture();
      put(root, 'lib/BadFolder/a.dart', 'class A {}');
      final r = await scan(root, {'A05-02'});
      expect(r['A05-02']!.status, 'not_assessed');
    });
    test('explicit folder policy detects violation', () async {
      final root = fixture();
      put(root, 'lib/BadFolder/a.dart', 'class A {}');
      put(root, 'refino.yaml', 'snake_case_folders: true');
      final r = await scan(root, {'A05-02'});
      expect(r['A05-02']!.findings.single.kind, 'confirmed');
    });
    test('explicit boundary only', () async {
      final root = fixture();
      put(root, 'lib/ui/a.dart', "import '../data/b.dart';\nclass A {}\n");
      put(root, 'lib/data/b.dart', 'class B {}');
      put(
        root,
        'refino.yaml',
        'forbidden_imports:\n  - from: lib/ui/\n    to: lib/data/',
      );
      final r = await scan(root, {'A01-01'});
      expect(r['A01-01']!.findings.single.kind, 'candidate');
    });
    test('complexity budget opt-in', () async {
      final root = fixture();
      put(
        root,
        'lib/a.dart',
        'int f(bool x,bool y) { if(x && y) return 1; return 0; }',
      );
      put(root, 'refino.yaml', 'thresholds:\n  cyclomatic_complexity: 2');
      final r = await scan(root, {'A07-01'});
      expect(r['A07-01']!.findings.single.evidence, contains('3'));
    });
    test('no-op catches and documented exception', () async {
      final root = fixture();
      put(
        root,
        'lib/a.dart',
        'void f() { try {} catch(e) {} try {} catch(e) { /* expected */ } }',
      );
      final r = await scan(root, {'Q09-01'});
      expect(r['Q09-01']!.findings.length, 1);
    });
    test('credential pattern is never emitted in findings', () async {
      final root = fixture();
      final token = 'ghp_${List.filled(36, 'x').join()}';
      put(root, 'lib/a.dart', "const fake = '$token';");
      final r = await scan(root, {'Q08-01'});
      expect(r['Q08-01']!.findings.single.evidence, contains('value withheld'));
      expect(
        jsonEncode(r['Q08-01']!.findings.map((x) => x.toJson()).toList()),
        isNot(contains(token)),
      );
    });
    test('HTTP candidate excludes loopback', () async {
      final root = fixture();
      put(
        root,
        'lib/a.dart',
        "void f(dynamic dio) { dio.get('http://example.invalid/a'); dio.get('http://localhost/a'); }",
      );
      final r = await scan(root, {'Q06-01'});
      expect(r['Q06-01']!.findings.length, 1);
      expect(
        r['Q06-01']!.findings.single.evidence,
        isNot(contains('example.invalid')),
      );
    });
    test('Flutter controller candidate no dispose override', () async {
      final root = fixture(flutter: true);
      put(
        root,
        'lib/a.dart',
        "import 'package:flutter/widgets.dart'; class A extends State<Foo> { final controller=TextEditingController(); Widget build(BuildContext c) {return Container();} }",
      );
      final r = await scan(root, {'F03-01'});
      expect(r['F03-01']!.findings.single.kind, 'candidate');
    });
    test(
      'Flutter helper cleanup abstains when dispose override exists',
      () async {
        final root = fixture(flutter: true);
        put(
          root,
          'lib/a.dart',
          "import 'package:flutter/widgets.dart'; class A extends State<Foo> { final controller=TextEditingController(); void dispose(){cleanup();super.dispose();} }",
        );
        final r = await scan(root, {'F03-01'});
        expect(r['F03-01']!.findings, isEmpty);
        expect(r['F03-01']!.status, 'partial');
      },
    );
    test('Dart project Flutter lifecycle check not applicable', () async {
      final root = fixture();
      put(root, 'lib/a.dart', 'class A {}');
      final r = await scan(root, {'F03-01'});
      expect(r['F03-01']!.status, 'not_applicable');
    });
    test('missing locale key enforced by configured policy', () async {
      final root = fixture();
      put(root, 'lib/base.arb', '{"hello":"hello","@hello":{}}');
      put(root, 'lib/other.arb', '{}');
      put(
        root,
        'refino.yaml',
        'localization:\n  base: lib/base.arb\n  required:\n    - lib/other.arb',
      );
      final r = await scan(root, {'Q10-01'});
      expect(r['Q10-01']!.findings.single.evidence, contains('hello'));
    });
    test('runtime rule without supplied evidence stays not assessed', () async {
      final root = fixture();
      final r = await scan(root, {'P03-02'});
      expect(r['P03-02']!.status, 'not_assessed');
      expect(r['P03-02']!.findings, isEmpty);
    });
    test('nested package excluded and snapshot changes detected', () {
      final root = fixture();
      put(root, 'lib/a.dart', 'class A {}');
      put(root, 'nested/pubspec.yaml', 'name: nested');
      put(root, 'nested/lib/a.dart', 'class B {}');
      final first = discover(root.path);
      expect(first.units.map((u) => u.path), ['lib/a.dart']);
      put(root, 'lib/a.dart', 'class Changed {}');
      expect(discover(root.path).digest, isNot(first.digest));
    });
  });
  group('report safety and output', () {
    AuditReport sample() => AuditReport(
      project: 'audit_fixture',
      scope: 'full_audit',
      sdk: '3.5.0',
      snapshot: List.filled(64, 'a').join(),
      created: DateTime.utc(2026, 12, 10),
      sourceCount: 1,
      limitations: ['No runtime evidence.'],
      outcomes: [
        RuleOutcome('D09-01', 'evaluated', 'Bounded check', [
          const Finding(
            'D09-01',
            'lib/<script>.dart',
            '<script>alert(1)</script>',
            'Rename',
            'confirmed',
            'low',
          ),
        ]),
        const RuleOutcome('P03-02', 'not_assessed', 'Runtime evidence absent'),
      ],
      inventory: {},
    );
    test('HTML escape and coverage', () {
      final r = sample();
      final htmlText = renderHtml(r);
      expect(
        htmlText,
        contains(r'\u003cscript\u003ealert(1)\u003c/script\u003e'),
      );
      expect(htmlText, isNot(contains('<script>alert(1)</script>')));
      expect(r.toJson()['healthScore'], isNull);
    });
    test('all four report formats and history', () async {
      final root = fixture();
      final path = await publishReport(
        root.path,
        sample(),
        unchanged: () => true,
      );
      expect(File(path).existsSync(), isTrue);
      final report = Directory(p.dirname(path));
      for (final name in [
        'index.html',
        'full_audit.pdf',
        'findings.json',
        'improvement_plan.md',
      ])
        expect(File(p.join(report.path, name)).existsSync(), isTrue);
      expect(
        File(p.join(report.path, 'full_audit.pdf')).readAsBytesSync().take(4),
        [37, 80, 68, 70],
      );
      await publishReport(root.path, sample(), unchanged: () => true);
      expect(
        Directory(p.join(root.path, 'Refino', 'history')).listSync().length,
        1,
      );
    });
    test('changed snapshot prevents publishing', () async {
      final root = fixture();
      await expectLater(
        publishReport(root.path, sample(), unchanged: () => false),
        throwsA(isA<StateError>()),
      );
      expect(
        Directory(p.join(root.path, 'Refino', 'reports', 'full_audit'))
            .existsSync(),
        isFalse,
      );
    });
    test('linked report directory is rejected', () async {
      if (Platform.isWindows) return;
      final root = fixture(), other = fixture();
      Link(p.join(root.path, 'Refino')).createSync(other.path);
      await expectLater(
        publishReport(root.path, sample(), unchanged: () => true),
        throwsA(isA<StateError>()),
      );
    });
  });
}
