import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/catalog.dart';
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/project_facts.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:test/test.dart';

WorkspaceOccurrence _item(
  String id, {
  String rule = 'F03-01',
  String path = 'lib/a.dart',
  String? owner,
  String? strategy = 'F03-01',
  String kind = 'candidate',
  String severity = 'medium',
}) => WorkspaceOccurrence(
  id: id,
  rule: rule,
  path: path,
  location: '$path:1',
  kind: kind,
  severity: severity,
  evidence: 'example',
  owner: owner,
  remediationKey: strategy,
);

void main() {
  group('Option C workspace consolidation core checks', () {
    test(
      'groups matching rule/file/owner/remediation and splits differences',
      () {
        final base = consolidateWorkspace([
          _item('a', owner: 'GuestFormPageState'),
          _item('b', owner: 'GuestFormPageState'),
        ]);
        expect(base.batches.length, 1);
        expect(base.batches.first.occurrences.length, 2);

        expect(
          consolidateWorkspace([_item('a', owner: 'A'), _item('b', owner: 'B')])
              .batches
              .length,
          2,
        );
        expect(
          consolidateWorkspace([
            _item('a', strategy: 'dispose'),
            _item('b', strategy: 'other'),
          ]).batches.length,
          2,
        );
        expect(
          consolidateWorkspace([
            _item('a', strategy: null),
            _item('b', strategy: null),
          ]).batches.length,
          2,
        );
        expect(
          consolidateWorkspace([
            _item('a', severity: 'medium'),
            _item('b', severity: 'high'),
          ]).batches.length,
          2,
        );
        final withObs = consolidateWorkspace([
          _item('a'),
          _item('b', kind: 'observation'),
        ]);
        expect(withObs.batches.length, 1);
        expect(withObs.other.length, 1);
        expect(consolidateWorkspace(const []).originalCount, 0);
        expect(
          () => consolidateWorkspace([_item('dup'), _item('dup')]),
          throwsArgumentError,
        );
        expect(
          workspaceEscape('<script>alert(1)</script>'),
          isNot(contains('<script>')),
        );
      },
    );

    test('handles 10,000 occurrences with strict conservation', () {
      final items = List.generate(
        10000,
        (i) => _item(
          'occ-$i',
          rule: i.isEven ? 'D02-01' : 'P03-01',
          path: 'lib/file_${i % 50}.dart',
          strategy: i.isEven ? 'D02-01' : 'P03-01',
          kind: i % 10 == 0 ? 'observation' : 'candidate',
        ),
      );
      final res = consolidateWorkspace(items);
      final retained =
          res.batches.fold<int>(0, (n, b) => n + b.occurrences.length) +
          res.other.length;
      expect(res.originalCount, 10000);
      expect(retained, 10000);
    });
  });

  group('Option C dynamic HTML, PDF & Markdown generation', () {
    test('merges 5 GuestFormPageState F03-01 controllers into 1 batch dynamically', () async {
      final findings = [
        for (var i = 0; i < 5; i++)
          Finding(
            'F03-01',
            'lib/features/hotel/presentation/support_pages.dart',
            'Resolved inline final TextEditingController field f$i; no matching dispose call.',
            'Dispose owned controller.',
            'candidate',
            'medium',
            line: 197 + i,
            column: 9,
          ),
        const Finding(
          'A01-02',
          'lib/',
          'Architecture observation: feature-first layered candidate.',
          'Review boundaries.',
          'observation',
          'info',
        ),
      ];
      final recs = [
        for (var i = 0; i < 5; i++)
          Recommendation(
            id: 'REC-test-$i',
            title: 'Dispose f$i',
            path: 'lib/features/hotel/presentation/support_pages.dart',
            severity: 'medium',
            classification: 'candidate',
            level: 'parameterized',
            status: 'review_only',
            confidence: 'bounded',
            risk: 'medium',
            effort: 'small',
            rootCause: 'Missing dispose',
            guidance: 'Dispose f$i in GuestFormPageState.',
            rules: const ['F03-01'],
            evidence: [findings[i].evidence],
            affectedFiles: const [
              'lib/features/hotel/presentation/support_pages.dart',
            ],
            validation: const ['Widget test disposal'],
            prerequisites: const [],
            alternatives: const [],
            limitations: const [],
            references: const [],
            proposal: {
              'type': 'lifecycle_review',
              'owner': 'GuestFormPageState',
              'resource': 'f$i',
              'cleanupCall': 'f$i.dispose();',
            },
          ),
      ];
      final report = AuditReport(
        project: 'dynamic_app',
        scope: 'full_audit',
        sdk: '3.13.3',
        snapshot: 'snap1234567890',
        created: DateTime.utc(2026, 12, 11),
        sourceCount: 4,
        limitations: const ['No AI.'],
        outcomes: [
          for (final r in catalog)
            RuleOutcome(
              r['id'] as String,
              r['id'] == 'F03-01' || r['id'] == 'A01-02'
                  ? 'partial'
                  : 'not_assessed',
              'Test outcome',
              findings.where((f) => f.rule == r['id']).toList(),
            ),
        ],
        inventory: const {'projectType': 'Flutter', 'dartFiles': 4},
        recommendations: RecommendationPlan(recs, const [], const {
          'layoutCandidate': 'feature-first layered candidate',
        }),
        reportFacts: const {
          'sourcePaths': [
            'lib/features/hotel/presentation/support_pages.dart',
            'lib/main.dart',
          ],
          'modules': [
            {'name': 'lib/features/hotel', 'dartFiles': 1},
            {'name': 'lib', 'dartFiles': 1},
          ],
          'moduleEdges': [],
          'packages': [
            {
              'name': 'flutter',
              'relationship': 'direct',
              'lockedVersion': '0.0.0',
              'source': 'sdk',
              'literalImportFiles': 2,
              'usageNote': 'Literal references observed.',
            },
          ],
          'lockfileState': 'parsed',
        },
      );

      final view = ReportView(report);
      expect(view.workspace.tasks.length, 1);
      expect(view.workspace.tasks.single.owner, 'GuestFormPageState');
      expect(view.workspace.tasks.single.occurrences.length, 5);
      expect(view.workspace.observations.length, 1);
      expect(view.workspace.tasks.single.example, contains('f0.dispose();'));
      expect(view.workspace.tasks.single.example, contains('f4.dispose();'));

      final html = renderHtml(report, view: view);
      // Frozen Refino v2.5 Master Engineering Review workspace & dynamic views
      expect(html, contains("connect-src 'none'"));
      expect(
        html,
        contains('<script id="audit-data" type="application/json">'),
      );
      expect(
        html,
        contains('<script id="resolution-data" type="application/json">'),
      );
      for (final vid in [
        'overview',
        'application',
        'labs',
        'widgettree',
        'engineintel',
        'quality',
        'security',
        'findings',
        'studio',
        'coverage',
      ]) {
        expect(html, contains(vid));
      }
      // Flutter/Dart blue palette preserved from v2.5 baseline
      expect(html, contains('#02569b'));
      expect(html, contains('#027dfd'));
      expect(html, contains('#13b9fd'));
      expect(html, contains('GuestFormPageState'));
      expect(html, isNot(contains('HMS')));

      final mdText = renderPlan(report, view: view);
      expect(mdText, contains('DYNAMI-01'));
      expect(mdText, contains('GuestFormPageState'));
      expect(mdText, contains('REC-test-0'));
      expect(mdText, contains('## Observations (separate from defects)'));

      final pdfBytes = await renderPdf(report, view: view);
      expect(String.fromCharCodes(pdfBytes.take(5)), '%PDF-');
      expect(pdfBytes.length, greaterThan(1500));
    });

    test('renders cleanly across feature-first, layer-first, mixed, and standalone Dart layouts', () {
      for (final layout in ['feature', 'layer', 'mixed', 'standalone']) {
        final dir = Directory.systemTemp.createTempSync(
          'refino-layout-$layout-',
        );
        addTearDown(() => dir.deleteSync(recursive: true));
        File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync(
          'name: sample_$layout\nenvironment:\n  sdk: ^3.5.0\n'
          '${layout == 'standalone' ? '' : 'dependencies:\n  flutter:\n    sdk: flutter\n'}',
        );
        final paths = switch (layout) {
          'feature' => ['lib/features/auth/presentation/login_page.dart'],
          'layer' => [
            'lib/data/repo.dart',
            'lib/domain/entity.dart',
            'lib/presentation/view.dart',
          ],
          'mixed' => [
            'lib/features/home/home_page.dart',
            'lib/services/api.dart',
          ],
          _ => ['lib/cli.dart'],
        };
        for (final rel in paths) {
          final f = File(p.join(dir.path, rel))
            ..parent.createSync(recursive: true);
          f.writeAsStringSync('class SampleClass {}\n');
        }
        final snap = discover(dir.path);
        final facts = collectReportFacts(snap, parseArgs(const []));
        expect(facts['sourcePaths'], containsAll(paths));
        expect((facts['fileClasses'] as Map).isNotEmpty, isTrue);
      }
    });
  });
}
