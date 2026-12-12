import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/catalog.dart';
import 'package:refino/src/recommendations/context_engine.dart';
import 'package:refino/src/recommendations/solution_registry.dart';
import 'package:refino/src/recommendations/structural_engine.dart';
import 'package:refino/src/reporting.dart';
import 'package:test/test.dart';

void put(Directory root, String path, String content) {
  final f = File(p.join(root.path, path));
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(content);
}

Directory project({bool flutter = false, String extra = ''}) {
  final root = Directory.systemTemp.createTempSync('refino-rec-');
  addTearDown(() => root.deleteSync(recursive: true));
  put(
    root,
    'pubspec.yaml',
    "name: rec_fixture\nenvironment:\n  sdk: '>=3.5.0 <4.0.0'\n${flutter ? 'dependencies:\n  flutter:\n    sdk: flutter\n' : ''}$extra",
  );
  return root;
}

Future<RecommendationPlan> audit(Directory root, Set<String> ids) async {
  final s = discover(root.path);
  return recommend(s, await evaluate(s, ids, skipDiagnostics: true));
}

RuleOutcome finding(
  String id,
  String path, {
  String kind = 'candidate',
  String severity = 'low',
  String evidence = 'Fixture evidence',
}) => RuleOutcome(id, 'partial', 'Fixture scope', [
  Finding(id, path, evidence, 'Review fixture', kind, severity),
]);
void main() {
  test('all 124 rule solutions include required facts, exceptions, guidance, validation and references', () {
    expect(solutionRegistry.keys.toSet(), byId.keys.toSet());
    for (final s in solutionRegistry.values) {
      for (final k in [
        'requiredFacts',
        'exceptions',
        'guidance',
        'validation',
        'references',
      ]) {
        expect(s[k], isNotEmpty);
      }
    }
    final disk = jsonDecode(
      File('knowledge/recommendations.json').readAsStringSync(),
    ) as Map;
    expect(disk['rules'], solutionRegistry);
  });
  test(
    'every catalog rule can produce an action and evidence task without AI',
    () {
      final root = project();
      final s = discover(root.path);
      for (final id in byId.keys) {
        final plan = recommend(s, [finding(id, 'pubspec.yaml')]);
        expect(plan.actions.single.rules, [id]);
        expect(plan.actions.single.validation, isNotEmpty);
        expect(plan.evidenceTasks.single.ruleId, id);
        expect(plan.actions.single.toJson()['automaticEdits'], isFalse);
      }
    },
  );
  test(
    'normalized name handles acronyms and refuses unsafe/reserved targets',
    () {
      expect(normalizedName('HTTPClient'), 'http_client');
      expect(normalizedName('Foo--Bar'), 'foo_bar');
      expect(normalizedName('123'), isNull);
      expect(normalizedName('CON'), isNull);
    },
  );
  test('three naming and placement findings merge into one move and literal references', () async {
    final root = project();
    put(
      root,
      'lib/widgets/BadName.dart',
      "import '../shared.dart';\nclass PaymentService {}\n",
    );
    put(root, 'lib/shared.dart', 'class Shared {}');
    put(root, 'lib/services/existing.dart', 'class Existing {}');
    put(
      root,
      'lib/main.dart',
      "import 'package:rec_fixture/widgets/BadName.dart';\nvoid main() {}\n",
    );
    final plan = await audit(root, {'D09-01', 'A04-01', 'A04-02'});
    final a = plan.actions.singleWhere(
      (a) => a.path == 'lib/widgets/BadName.dart',
    );
    expect(a.rules.toSet(), {'D09-01', 'A04-01', 'A04-02'});
    expect(a.proposal['to'], 'lib/services/payment_service.dart');
    expect(a.proposal['status'], 'review_candidate');
    expect(a.affectedFiles, contains('lib/main.dart'));
    final refs = a.proposal['literalReferencePreviews'] as List;
    expect(
      refs.any(
        (x) =>
            x['suggestedUri'] ==
            'package:rec_fixture/services/payment_service.dart',
      ),
      isTrue,
    );
    expect(
      File(p.join(root.path, 'lib/widgets/BadName.dart')).existsSync(),
      isTrue,
    );
    expect(
      File(p.join(root.path, 'lib/services/payment_service.dart')).existsSync(),
      isFalse,
    );
  });
  test('existing target collision blocks move', () async {
    final root = project();
    put(root, 'lib/common.dart', 'class DateFormatter {}');
    put(root, 'lib/date_formatter.dart', 'class Other {}');
    final plan = await audit(root, {'A04-01'});
    expect(
      plan.actions.singleWhere((a) => a.path == 'lib/common.dart').status,
      'blocked',
    );
  });
  test('multiple new targets colliding are both blocked', () async {
    final root = project();
    put(root, 'lib/first.dart', 'class DateFormatter {}');
    put(root, 'lib/second.dart', 'class DateFormatter {}');
    final plan = await audit(root, {'A04-01'});
    expect(plan.actions.length, 2);
    expect(plan.actions.every((x) => x.status == 'blocked'), isTrue);
  });
  test(
    'case-only filename change remains review-only with explicit case flag',
    () async {
      final root = project();
      put(root, 'lib/Foo.dart', 'class Foo {}');
      final plan = await audit(root, {'D09-01'});
      expect(plan.actions.single.proposal['caseOnly'], isTrue);
      expect(plan.actions.single.status, 'review');
    },
  );
  test('directory move is deliberately blocked and lists descendants', () {
    final root = project();
    put(root, 'lib/BadFolder/x.dart', 'class X {}');
    final plan = recommend(discover(root.path), [
      finding('A05-02', 'lib/BadFolder'),
    ]);
    expect(plan.actions.single.status, 'blocked');
    expect(plan.actions.single.affectedFiles, contains('lib/BadFolder/x.dart'));
  });
  test('part library relocation withheld', () {
    final root = project();
    put(root, 'lib/BadName.dart', "part 'child.dart';\nclass Owner {}\n");
    put(root, 'lib/child.dart', "part of 'BadName.dart';\nclass Child {}\n");
    final plan = recommend(discover(root.path), [
      finding('D09-01', 'lib/BadName.dart'),
    ]);
    expect(plan.actions.single.status, 'blocked');
    expect(
      plan.actions.single.prerequisites.join(' '),
      contains('Part/part-of'),
    );
  });
  test('generated importer blocks relocation', () {
    final root = project();
    put(root, 'lib/BadName.dart', 'class BadName {}');
    put(root, 'lib/generated.g.dart', "import 'BadName.dart';\n");
    final plan = recommend(discover(root.path), [
      finding('D09-01', 'lib/BadName.dart'),
    ]);
    expect(plan.actions.single.status, 'blocked');
  });
  test('cycle path follows real edges and closes', () async {
    final root = project();
    put(root, 'lib/a.dart', "import 'c.dart';\n");
    put(root, 'lib/b.dart', "import 'a.dart';\n");
    put(root, 'lib/c.dart', "import 'b.dart';\n");
    final plan = await audit(root, {'A01-03'});
    expect(plan.actions.single.proposal['representativeCycle'], [
      'lib/a.dart',
      'lib/c.dart',
      'lib/b.dart',
      'lib/a.dart',
    ]);
  });
  test('ownership proposal respects actual feature consumers', () async {
    final root = project();
    put(
      root,
      'lib/shared/common.dart',
      "import '../features/loan/loan.dart';\nclass Common {}\n",
    );
    put(
      root,
      'lib/features/loan/loan.dart',
      "import '../../shared/common.dart';\nclass Loan {}\n",
    );
    final plan = await audit(root, {'A06-02'});
    expect(plan.actions.single.proposal['candidateFeature'], 'loan');
  });
  test(
    'controller cleanup identifies actual identifier and requires review',
    () async {
      final root = project(flutter: true);
      put(
        root,
        'lib/login.dart',
        "import 'package:flutter/material.dart';\nclass LoginState extends State<Login> {\n  final search = TextEditingController();\n}\n",
      );
      final plan = await audit(root, {'F03-01'});
      expect(plan.actions.single.proposal['cleanupCall'], 'search.dispose();');
      expect(plan.actions.single.proposal['exampleOnly'], isTrue);
    },
  );
  test('ambiguous lifecycle evidence does not fabricate a code suggestion', () {
    final root = project(flutter: true);
    put(root, 'lib/login.dart', 'class Login {}');
    final plan = recommend(discover(root.path), [
      finding('F03-01', 'lib/login.dart'),
    ]);
    expect(plan.actions.single.proposal, isEmpty);
  });
  test(
    'dependency advice names exact observed package but not a version',
    () async {
      final root = project(extra: 'dev_dependencies:\n  path: any\n');
      put(
        root,
        'lib/a.dart',
        "import 'package:path/path.dart';\nvoid f() {}\n",
      );
      final plan = await audit(root, {'E01-01'});
      expect(plan.actions.single.proposal['package'], 'path');
      expect(plan.actions.single.proposal['currentlyDevDependency'], isTrue);
      expect(plan.actions.single.proposal['version'], contains('not selected'));
    },
  );
  test(
    'missing evidence produces separate task, not invented finding or fix',
    () {
      final root = project();
      final plan = recommend(discover(root.path), [
        const RuleOutcome('P03-02', 'not_assessed', 'No frame metrics'),
      ]);
      expect(plan.actions, isEmpty);
      expect(plan.evidenceTasks.single.requiredFacts, isNotEmpty);
    },
  );
  test('duplicate findings collapse and action IDs remain deterministic', () {
    final root = project();
    final s = discover(root.path);
    final a = finding('D02-01', 'lib/a.dart'),
        b = finding('Q08-01', 'lib/b.dart', severity: 'high');
    final one = recommend(s, [a, b, a]), two = recommend(s, [b, a]);
    expect(one.actions.length, 2);
    expect(one.actions.map((x) => x.id), two.actions.map((x) => x.id));
    expect(one.actions.first.severity, 'high');
  });
  test('structural action waits for reviews on the same file', () {
    final root = project();
    put(root, 'lib/Foo.dart', 'class Foo {}');
    final plan = recommend(discover(root.path), [
      finding('D09-01', 'lib/Foo.dart', severity: 'high'),
      finding('D02-01', 'lib/Foo.dart'),
    ]);
    expect(plan.actions.last.dependsOn, [plan.actions.first.id]);
  });
  test('preview command keeps selected scope separate and deep reserved', () {
    final base = parseArgs(['--structure']);
    final preview = parseArgs(['--structure', '--fix-preview']);
    expect(preview.selected, base.selected);
    expect(preview.scope, 'fix_preview__structure');
    expect(commandReference(), contains('--fix-preview'));
  });
  test('JSON HTML Markdown and PDF include plan, with escaping and no source edits', () async {
    final root = project();
    final s = discover(root.path);
    final outcomes = [
      finding('D02-01', 'lib/a.dart', evidence: '<script>bad()</script>'),
      const RuleOutcome('P03-02', 'not_assessed', 'No frame metrics'),
    ];
    final plan = recommend(s, outcomes);
    final report = AuditReport(
      project: s.name,
      scope: 'full_audit',
      sdk: '3.5.0',
      snapshot: s.digest,
      created: DateTime.utc(2026, 12, 10),
      sourceCount: 0,
      limitations: [],
      outcomes: outcomes,
      inventory: {},
      recommendations: plan,
    );
    expect(report.toJson()['recommendationPlan'], plan.toJson());
    final rendered = renderHtml(report);
    expect(rendered, contains(plan.actions.single.id));
    expect(rendered, isNot(contains('<script>bad()</script>')));
    expect(renderPlan(report), contains(plan.actions.single.id));
    final pdf = await renderPdf(report);
    expect(String.fromCharCodes(pdf.take(4)), '%PDF');
    await publishReport(root.path, report, unchanged: () => true);
    expect(
      File(p.join(root.path, 'Refino/reports/full_audit/recommendations.json'))
          .existsSync(),
      isTrue,
    );
  });
  test('project context distinguishes feature folders without forcing architecture', () {
    final root = project();
    put(root, 'lib/features/loan/loan.dart', 'class Loan {}');
    final c = RecommendationContext(discover(root.path));
    expect(c.summary['layoutCandidate'], 'feature-first folder candidate');
  });
}
