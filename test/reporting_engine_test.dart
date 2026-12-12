import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/src/model.dart';
import 'package:refino/src/commands.dart';
import 'package:refino/src/discovery.dart';
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/project_facts.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:refino/src/reporting/comparison.dart';
import 'package:refino/src/reporting/html_renderer.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

Finding finding({
  int line = 1,
  String path = 'lib/Bad.dart',
  String kind = 'confirmed',
  String evidence = 'Invalid basename',
}) => Finding('D09-01', path, evidence, 'Rename', kind, 'low', line: line);
AuditReport report(
  List<RuleOutcome> outcomes, {
  String policy = 'policy-a',
  List<String> domains = const [],
  bool complete = true,
  String scope = 'full_audit',
}) => AuditReport(
  project: 'audit_fixture',
  scope: scope,
  sdk: '3.5.0',
  snapshot: List.filled(64, 'a').join(),
  created: DateTime.utc(2026, 12, 10),
  sourceCount: 1,
  limitations: ['No runtime measurements'],
  outcomes: outcomes,
  inventory: {},
  reportFacts: {
    'comparisonPolicy': policy,
    'inventoryComplete': complete,
    'requestedDomains': domains,
  },
);
RuleOutcome evaluated(List<Finding> f) =>
    RuleOutcome('D09-01', 'evaluated', 'same method', f);
Map<String, dynamic> score(List<RuleOutcome> o) =>
    objectOf(metricsFor(o)['boundedConformance']);
void main() {
  test('master section registry contains 32 unique IDs', () {
    expect(sections.length, 32);
    expect(sections.map((s) => s.id).toSet().length, 32);
  });
  test('no eligible data produces null conformance and coverage', () {
    final m = metricsFor([]);
    expect(m['fullyEvaluatedPercent'], isNull);
    expect(objectOf(m['boundedConformance'])['value'], isNull);
  });
  test('fully evaluated confirmed rule without findings contributes once', () {
    final s = score([evaluated([])]);
    expect(s['value'], 100);
    expect(s['eligibleRules'], 1);
  });
  test('multiple confirmed findings fail rule once', () {
    final s = score([
      evaluated([finding(), finding(line: 2)]),
    ]);
    expect(s['value'], 0);
    expect(s['failedRules'], 1);
  });
  test('candidate-only result excludes confirmed-type rule', () {
    expect(
      score([
        evaluated([finding(kind: 'candidate')]),
      ])['eligibleRules'],
      0,
    );
  });
  test('partial and unassessed results never pass', () {
    final s = score([
      const RuleOutcome('D09-01', 'partial', 'bounded'),
      const RuleOutcome('P05-01', 'not_assessed', 'unknown'),
    ]);
    expect(s['eligibleRules'], 0);
    expect(s['value'], isNull);
  });
  test('coverage excludes explicit not applicable, not partial', () {
    final m = metricsFor([
      evaluated([]),
      const RuleOutcome('P05-01', 'partial', 'bounded'),
      const RuleOutcome('P03-02', 'not_applicable', 'not Flutter'),
    ]);
    expect(m['fullyEvaluatedPercent'], 50);
  });
  test('stable key ignores line movement but not path', () {
    expect(finding().identity, finding(line: 19).identity);
    expect(finding().identity, isNot(finding(path: 'lib/Other.dart').identity));
  });
  test('comparison handles multiplicity and reports no longer observed', () {
    final old = report([
      evaluated([finding(), finding(line: 2)]),
    ]);
    final now = report([
      evaluated([finding(line: 10), finding(path: 'lib/New.dart')]),
    ]);
    final c = compareReport(now, old.toJson());
    expect(c['status'], 'comparable_subset');
    expect(c['new'], 1);
    expect(c['noLongerObserved'], 1);
    expect(c['unchanged'], 1);
  });
  test('comparison rejects policy change', () {
    expect(
      compareReport(
        report([evaluated([])], policy: 'different'),
        report([evaluated([])]).toJson(),
      )['status'],
      'not_comparable',
    );
  });
  test('comparison rejects incomplete inventory', () {
    expect(
      compareReport(
        report([evaluated([])], complete: false),
        report([evaluated([])]).toJson(),
      )['status'],
      'not_comparable',
    );
  });
  test('comparison cannot label missing assessment resolved', () {
    final old = report([
      evaluated([finding()]),
    ]);
    final now = report([
      const RuleOutcome('D09-01', 'not_assessed', 'same method'),
    ]);
    expect(compareReport(now, old.toJson())['status'], 'not_comparable');
  });
  test('comparison excludes external evidence evaluations', () {
    final r = report([const RuleOutcome('P03-02', 'evaluated', 'same method')]);
    expect(compareReport(r, r.toJson())['status'], 'not_comparable');
  });
  test('no previous baseline is explicit', () {
    expect(compareReport(report([]), null)['status'], 'no_baseline');
  });
  test(
    'focused report retains common sections and omits unrelated domains',
    () {
      final r = report([evaluated([])], domains: ['naming'], scope: 'naming');
      final v = ReportView(r);
      expect(
        v.visibleSections.map((x) => x.id),
        containsAll(['overview', 'naming', 'findings', 'coverage', 'commands']),
      );
      expect(v.visibleSections.map((x) => x.id), isNot(contains('packages')));
      expect(renderHtml(r), isNot(contains('<section id="packages">')));
    },
  );
  test('snapshot facts count actual files and unique literal module edges', () {
    final root = base.fixture(extra: 'dependencies:\n  foo: ^1.0.0\n');
    base.put(
      root,
      'lib/screens/a.dart',
      "import '../services/b.dart';\nimport 'package:foo/foo.dart';\nclass A {}\n",
    );
    base.put(root, 'lib/services/b.dart', 'class B {}\n');
    base.put(
      root,
      'pubspec.lock',
      'packages:\n  foo:\n    source: hosted\n    version: "1.2.3"\n    description:\n      url: "https://secret.example.invalid"\n',
    );
    final facts = collectReportFacts(discover(root.path), parseArgs([]));
    expect(objectOf(facts['inventory'])['classes'], 2);
    expect(listOf(facts['moduleEdges']).single, {
      'from': 'lib/screens',
      'to': 'lib/services',
      'filePairs': 1,
    });
    expect(
      objectOf(listOf(facts['packages']).single)['lockedVersion'],
      '1.2.3',
    );
    expect(jsonEncode(facts), isNot(contains('secret.example.invalid')));
  });
  test('HTML escapes evidence and module graph labels', () {
    final r = report([
      evaluated([finding(evidence: '<script>alert(1)</script>')]),
    ]);
    final result = renderHtml(r);
    expect(result, contains(r'\u003cscript\u003ealert(1)\u003c/script\u003e'));
    expect(result, isNot(contains('<script>alert(1)</script>')));
    final graph = moduleDiagram([
      {'name': '<img src=x onerror=alert(1)>', 'dartFiles': 1},
    ], []);
    expect(graph, isNot(contains('<img')));
  });
  test('HTML renders v2.5 workspace views and offline CSP', () {
    final result = renderHtml(report([]));
    expect(result, contains("connect-src 'none'"));
    expect(
      result,
      contains('<script id="audit-data" type="application/json">'),
    );
    expect(
      result,
      contains('<script id="resolution-data" type="application/json">'),
    );
    for (final v in [
      'overview',
      'application',
      'labs',
      'widgettree',
      'engineintel',
      'studio',
      'coverage',
    ]) {
      expect(result, contains(v));
    }
    expect(result, contains('globalSearch'));
  });
  test(
    'full report staged exports use shared view and archive previous baseline',
    () async {
      final root = base.fixture();
      final r = report([
        evaluated([finding()]),
      ]);
      await publishReport(root.path, r, unchanged: () => true);
      await publishReport(
        root.path,
        report([evaluated([])]),
        unchanged: () => true,
      );
      final dir = p.join(root.path, 'Refino', 'reports', 'full_audit');
      final data = objectOf(
        jsonDecode(File(p.join(dir, 'findings.json')).readAsStringSync()),
      );
      final view = objectOf(data['reportView']);
      expect(objectOf(view['comparison'])['noLongerObserved'], 1);
      expect(
        File(p.join(dir, 'index.html')).readAsStringSync(),
        contains('No longer observed'),
      );
      expect(
        File(p.join(dir, 'improvement_plan.md')).readAsStringSync(),
        contains('no longer observed: 1'),
      );
      expect(
        Directory(p.join(root.path, 'Refino', 'history')).listSync().length,
        1,
      );
    },
  );
  test('malformed baseline is ignored rather than crashing', () {
    final root = base.fixture();
    base.put(root, 'findings.json', 'not JSON');
    expect(readBaseline(root.path), isNull);
  });
  test('staging validator rejects missing outputs', () {
    final root = base.fixture(), r = report([]);
    expect(
      () => validateStaging(root, r, ReportView(r)),
      throwsA(isA<StateError>()),
    );
  });
  test(
    'PDF generation tolerates long evidence and retains signature',
    () async {
      final r = report([
        evaluated([finding(evidence: List.filled(600, 'longToken').join())]),
      ]);
      final bytes = await renderPdf(r);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    },
  );
}
