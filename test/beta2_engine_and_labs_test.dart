import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:refino/refino.dart';
import 'package:refino/src/commands.dart' show CommandError;
import 'package:refino/src/reporting.dart';
import 'package:refino/src/reporting/project_facts.dart';
import 'package:refino/src/reporting/report_view.dart';
import 'package:test/test.dart';

Directory _mkDir(String prefix) {
  final d = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (d.existsSync()) d.deleteSync(recursive: true);
  });
  return d;
}

void _put(Directory root, String rel, String content) {
  final f = File(p.join(root.path, rel));
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(content);
}

void main() {
  group(
    'M1: Canonical contracts, safe JSON embedding, redaction & validators',
    () {
      test('safeEmbedJson escapes script breakout and round-trips cleanly', () {
        final payload = {
          'html': '</script><script>alert("xss")</script>',
          'amp': 'a & b',
          'sep': 'line1\u2028line2\u2029line3',
        };
        final embedded = safeEmbedJson(payload);
        expect(embedded, isNot(contains('</script>')));
        expect(embedded, isNot(contains('<script>')));
        expect(embedded, contains(r'\u003c/script\u003e'));
        expect(embedded, contains(r'\u0026'));
        expect(embedded, contains(r'\u2028'));
        expect(embedded, contains(r'\u2029'));
        final decoded = jsonDecode(embedded) as Map<String, dynamic>;
        expect(decoded['html'], payload['html']);
        expect(decoded['amp'], payload['amp']);
        expect(decoded['sep'], payload['sep']);
      });

      test('redactSourceExcerpt masks inline keys, tokens, and PEM keys', () {
        const sample = '''
final apiKey = "super_secret_token_987654";
final gh = "ghp_1234567890abcdefghijklmnop";
const pem = """-----BEGIN RSA PRIVATE KEY-----
MIIEowIBAAKCAQEAnFakePrivateKeyMaterial
-----END RSA PRIVATE KEY-----""";
''';
        final redacted = redactSourceExcerpt(sample);
        expect(redacted, isNot(contains('super_secret_token_987654')));
        expect(redacted, isNot(contains('ghp_1234567890abcdefghijklmnop')));
        expect(
          redacted,
          isNot(contains('MIIEowIBAAKCAQEAnFakePrivateKeyMaterial')),
        );
        expect(redacted, contains('<redacted>'));
        expect(redacted, contains('<redacted-credential>'));
        expect(redacted, contains('<redacted-private-key>'));
      });

      test(
        'validateWidgetTreeImport validates structure and rejects bad captures',
        () {
          final good = validateWidgetTreeImport({
            'schema': widgetTreeSchemaVersion,
            'snapshot': 'snap-1',
            'example': false,
            'scenario': 'Checkout screen',
            'capturedAt': '2026-12-12T00:00:00Z',
            'widgetTree': [
              {'id': 'w1', 'parentId': null, 'label': 'MaterialApp'},
              {'id': 'w2', 'parentId': 'w1', 'label': 'Scaffold'},
            ],
          }, expectedSnapshot: 'snap-1');
          expect(good.valid, isTrue);

          // Rejects illustrative example
          expect(
            validateWidgetTreeImport({
              'schema': widgetTreeSchemaVersion,
              'snapshot': 'snap-1',
              'example': true,
              'scenario': 'Demo',
              'capturedAt': '2026-12-12T00:00:00Z',
            }, expectedSnapshot: 'snap-1').valid,
            isFalse,
          );

          // Rejects snapshot mismatch
          expect(
            validateWidgetTreeImport({
              'schema': widgetTreeSchemaVersion,
              'snapshot': 'snap-OLD',
              'example': false,
              'scenario': 'Checkout',
              'capturedAt': '2026-12-12T00:00:00Z',
            }, expectedSnapshot: 'snap-1').valid,
            isFalse,
          );

          // Rejects orphan parent
          expect(
            validateWidgetTreeImport({
              'schema': widgetTreeSchemaVersion,
              'snapshot': 'snap-1',
              'example': false,
              'scenario': 'Checkout',
              'capturedAt': '2026-12-12T00:00:00Z',
              'widgetTree': [
                {'id': 'w1', 'parentId': 'missing_parent', 'label': 'Orphan'},
              ],
            }).valid,
            isFalse,
          );

          // Rejects cycle
          expect(
            validateWidgetTreeImport({
              'schema': widgetTreeSchemaVersion,
              'snapshot': 'snap-1',
              'example': false,
              'scenario': 'Checkout',
              'capturedAt': '2026-12-12T00:00:00Z',
              'widgetTree': [
                {'id': 'a', 'parentId': 'b', 'label': 'A'},
                {'id': 'b', 'parentId': 'a', 'label': 'B'},
              ],
            }).valid,
            isFalse,
          );
        },
      );

      test(
        'validateFrameTimingImport computes budget, p95 & phase breaches',
        () {
          final ok = validateFrameTimingImport({
            'schema': frameTimingSchemaVersion,
            'snapshot': 'snap-1',
            'example': false,
            'refreshHz': 60,
            'uiMs': [6.0, 8.0, 12.0, 22.5],
            'rasterMs': [4.0, 5.0, 18.0, 7.0],
          }, expectedSnapshot: 'snap-1');
          expect(ok.valid, isTrue);
          expect(ok.normalized!['budgetMs'], 16.67);
          expect(ok.normalized!['uiPhaseBudgetBreaches'], 1);
          expect(ok.normalized!['rasterPhaseBudgetBreaches'], 1);
          expect(ok.normalized!['uiP95Ms'], 22.5);

          // Rejects out-of-range refreshHz
          expect(
            validateFrameTimingImport({
              'schema': frameTimingSchemaVersion,
              'snapshot': 'snap-1',
              'refreshHz': 10,
              'uiMs': [5.0],
              'rasterMs': [5.0],
            }).valid,
            isFalse,
          );

          // Rejects NaN/negative durations
          expect(
            validateFrameTimingImport({
              'schema': frameTimingSchemaVersion,
              'snapshot': 'snap-1',
              'refreshHz': 60,
              'uiMs': [-1.0],
              'rasterMs': [4.0],
            }).valid,
            isFalse,
          );
        },
      );

      test(
        'validateDnaImport and validateProofResultImport enforce schemas',
        () {
          expect(
            validateDnaImport({
              'schema': dnaSchemaVersion,
              'project': 'shop_app',
              'snapshot': 'abc',
              'metrics': {'sourceFiles': 10},
            }).valid,
            isTrue,
          );
          expect(validateDnaImport({'schema': 'wrong'}).valid, isFalse);

          final userProof = validateProofResultImport({
            'schema': proofResultSchemaVersion,
            'resolutionId': 'SHOP-01',
            'baselineSnapshot': 'abc',
          }, expectedSnapshot: 'abc');
          expect(userProof.valid, isTrue);
          expect(
            userProof.normalized!['provenance'],
            'user_supplied_unverified',
          );

          expect(
            validateProofResultImport({
              'schema': proofResultSchemaVersion,
              'resolutionId': 'SHOP-01',
              'baselineSnapshot': 'wrong',
            }, expectedSnapshot: 'abc').valid,
            isFalse,
          );
        },
      );
    },
  );

  group('M2 & M4: Application Intelligence, Widget Tree & Engine Intelligence', () {
    test(
      'collects Flutter stack, DB, API, platforms, tests & static widget tree',
      () async {
        final root = _mkDir('refino-beta2-flutter-');
        _put(root, 'pubspec.yaml', '''
name: commerce_client
version: 2.3.1+42
description: Commerce sample app
environment:
  sdk: ">=3.5.0 <4.0.0"
dependencies:
  flutter:
    sdk: flutter
  flutter_bloc: ^8.1.0
  dio: ^5.4.0
  sqflite: ^2.3.0
dev_dependencies:
  flutter_test:
    sdk: flutter
flutter:
  assets:
    - assets/logo.png
  fonts:
    - family: Inter
      fonts:
        - asset: assets/Inter.ttf
''');
        _put(root, 'lib/features/catalog/presentation/catalog_page.dart', '''
class StatelessWidget { const StatelessWidget({Object? key}); }
class Widget { const Widget({Object? key}); }
class BuildContext {}
class Scaffold extends Widget { final Widget? body; const Scaffold({super.key, this.body}); }
class RepaintBoundary extends Widget { final Widget? child; const RepaintBoundary({super.key, this.child}); }
class Text extends Widget { final String s; const Text(this.s, {super.key}); }

class CatalogPage extends StatelessWidget {
  const CatalogPage({super.key});
  Widget build(BuildContext context) {
    return const Scaffold(
      body: RepaintBoundary(
        child: Text('Catalog'),
      ),
    );
  }
}
''');
        _put(root, 'lib/features/catalog/data/catalog_service.dart', '''
import 'dart:isolate';
class CatalogService {
  final String apiKey = "super_secret_key_value_999";
  Future<void> fetchProducts(dynamic dio) async {
    await dio.get('https://api.commerce.invalid/v1/products');
    await Isolate.run(() => 42);
  }
}
''');
        _put(
          root,
          'android/app/src/main/AndroidManifest.xml',
          '<manifest package="com.commerce.app"><application/></manifest>',
        );
        _put(
          root,
          'android/app/src/main/kotlin/MainActivity.kt',
          'val ch = MethodChannel(flutterEngine.dartExecutor, "com.commerce/native")',
        );
        _put(
          root,
          'ios/Runner/Info.plist',
          '<plist><dict><key>CFBundleName</key><string>Commerce</string></dict></plist>',
        );
        _put(
          root,
          'ios/Runner/PrivacyInfo.xcprivacy',
          '<plist><dict/></plist>',
        );
        _put(
          root,
          'web/index.html',
          '<html><head><base href="/"></head></html>',
        );
        _put(root, '.github/workflows/ci.yml', 'name: CI\non: [push]\n');
        _put(root, 'test/catalog_test.dart', '''
void test(String n, Function f) {}
void testWidgets(String n, Function f) {}
void expect(Object? a, Object? b) {}
void main() {
  test('unit check', () { expect(1, 1); });
  testWidgets('renders catalog', () { expect(true, true); });
}
''');

        final snap = discover(root.path);
        final intel = await collectApplicationIntelligence(snap);
        final wt = analyzeSourceWidgetTree(snap);
        final eng = collectEngineIntelligence(snap);

        expect(intel['sdkAndYaml']['appVersion'], '2.3.1+42');
        expect(
          (intel['sdkAndYaml']['declaredAssets'] as List),
          contains('assets/logo.png'),
        );
        expect(
          (intel['sdkAndYaml']['declaredFontFamilies'] as List),
          contains('Inter'),
        );
        expect((intel['apiServices']['httpClients'] as List), contains('dio'));
        expect(
          (intel['databaseStorage']['detectedTechnologies'] as List).length,
          greaterThanOrEqualTo(1),
        );
        expect(
          (intel['ciCd']['workflows'] as List).map((w) => (w as Map)['path']),
          contains('.github/workflows/ci.yml'),
        );
        expect(intel['platforms']['android']['manifestPresent'], isTrue);
        expect(intel['platforms']['ios']['privacyManifestPresent'], isTrue);
        expect(
          (intel['platforms']['android']['nativeChannelFiles'] as List).length,
          1,
        );
        expect(intel['testing']['unitTestRegistrations'], 1);
        expect(intel['testing']['widgetTestRegistrations'], 1);
        expect(intel['testing']['assertionCount'], 2);

        // M4 Widget tree must remain strictly source-only
        expect(wt['sourceOnly'], isTrue);
        expect(wt['mountedRuntimeTreeCaptured'], isFalse);
        expect(wt['widgetClassCount'], greaterThanOrEqualTo(1));
        expect(wt['repaintBoundaryCount'], greaterThanOrEqualTo(1));
        expect(wt['constConstructionCount'], greaterThanOrEqualTo(1));

        // M4 Engine intelligence captures static isolate signal
        expect(eng['runtimeSignals']['isolateSpawnOrRunCalls'], 1);
        expect(eng['measuredEvidence']['frameTimingCaptured'], isFalse);
      },
    );

    test(
      'pure Dart project produces zero Flutter/HMS false positives',
      () async {
        final root = _mkDir('refino-beta2-dart-');
        _put(
          root,
          'pubspec.yaml',
          'name: pure_math_cli\nversion: 1.0.0\nenvironment:\n  sdk: ">=3.5.0 <4.0.0"\n',
        );
        _put(root, 'lib/math_utils.dart', 'int add(int a, int b) => a + b;\n');

        final snap = discover(root.path);
        final intel = await collectApplicationIntelligence(snap);
        final wt = analyzeSourceWidgetTree(snap);
        expect(intel['platforms']['android']['present'], isFalse);
        expect(
          (intel['databaseStorage']['detectedTechnologies'] as List),
          isEmpty,
        );
        expect(wt['widgetClassCount'], 0);
      },
    );
  });

  group(
    'M3, M5 & M6: Resolution Engine, 7 Labs, Safe Proof Lab & v2.5 Publish',
    () {
      test(
        'end-to-end report emits all 9 Beta 2 artifacts with zero HMS leakage',
        () async {
          final root = _mkDir('refino-beta2-e2e-');
          _put(
            root,
            'pubspec.yaml',
            'name: ledger_service\nversion: 0.9.0\nenvironment:\n  sdk: ">=3.5.0 <4.0.0"\n',
          );
          _put(
            root,
            'lib/BadFile.dart',
            'class LedgerWorker {\n  final token = "secret_live_token_abc123";\n  int? x;\n  int run() => x!;\n}\n',
          );

          final snap = discover(root.path);
          final plan = parseArgs([
            '--project',
            root.path,
            '--skip-sdk',
            '--no-open',
          ]);
          final outcomes = await evaluate(
            snap,
            plan.selected,
            skipDiagnostics: true,
          );
          final recs = recommend(snap, outcomes);
          final baseFacts = collectReportFacts(snap, plan);
          final intel = await collectApplicationIntelligence(
            snap,
            recommendations: recs,
            reportFacts: baseFacts,
          );
          final wt = analyzeSourceWidgetTree(snap);
          final eng = collectEngineIntelligence(snap);

          final draft = AuditReport(
            project: snap.name,
            scope: plan.scope,
            sdk: Platform.version.split(' ').first,
            snapshot: snap.digest,
            created: DateTime.utc(2026, 12, 12),
            sourceCount: snap.units.length,
            limitations: const ['Offline static audit'],
            outcomes: outcomes,
            inventory: const {'projectType': 'Dart'},
            recommendations: recs,
            reportFacts: {
              ...baseFacts,
              'intelligence': intel,
              'widgetTree': wt,
              'engineRuntime': eng,
            },
          );
          final draftView = ReportView(draft);
          final v25Audit = buildV25AuditPayload(draft, draftView);
          final liveRes = buildLiveResolutionBundle(v25Audit, snapshot: snap);
          final labs = buildLabsBundle(
            report: draft,
            view: draftView,
            intelligence: intel,
            resolutions: liveRes,
          );

          // Verify M3 resolution engine includes redacted live source span & 18 playbooks
          expect(liveRes['schema'], resolutionSchemaVersion);
          expect((liveRes['playbooks'] as List).length, 18);
          final resJson = jsonEncode(liveRes);
          expect(resJson, isNot(contains('secret_live_token_abc123')));

          // Verify M5 Labs bundle has all 7 labs & 11 Stress Lab scenarios
          expect(
            labs.keys,
            containsAll([
              'proofLab',
              'timeMachine',
              'applicationDna',
              'featurePassport',
              'engineeringImmunity',
              'stressLab',
              'improvementRoi',
            ]),
          );
          expect((labs['stressLab']['scenarios'] as List).length, 11);

          // Verify DNA comparator detects deltas cleanly
          final dna1 = buildApplicationDna(
            report: draft,
            view: draftView,
            intelligence: intel,
          );
          final dna2 = Map<String, dynamic>.from(dna1)
            ..['metrics'] = {
              ...(dna1['metrics'] as Map<String, dynamic>),
              'sourceFiles': 99,
            };
          final diff = compareApplicationDna(dna1, dna2);
          expect(diff['comparable'], isTrue);
          expect(diff['metricDeltas']['sourceFiles'], 99 - snap.units.length);

          // Publish full report and assert ALL 9 Beta 2 files exist & zero HMS leakage!
          final fullReport = AuditReport(
            project: draft.project,
            scope: draft.scope,
            sdk: draft.sdk,
            snapshot: draft.snapshot,
            created: draft.created,
            sourceCount: draft.sourceCount,
            limitations: draft.limitations,
            outcomes: draft.outcomes,
            inventory: draft.inventory,
            recommendations: draft.recommendations,
            reportFacts: {
              ...draft.reportFacts,
              'resolutions': liveRes,
              'labs': labs,
            },
          );
          final htmlPath = await publishReport(
            root.path,
            fullReport,
            unchanged: () => true,
          );
          final outDir = p.dirname(htmlPath);
          for (final file in const [
            'index.html',
            'full_audit.pdf',
            'findings.json',
            'recommendations.json',
            'improvement_plan.md',
            'intelligence.json',
            'resolutions.json',
            'application_dna.json',
            'coverage.json',
          ]) {
            final f = File(p.join(outDir, file));
            expect(
              f.existsSync(),
              isTrue,
              reason: 'Missing staged file: $file',
            );
            expect(f.lengthSync(), greaterThan(0));
          }

          final htmlText = File(htmlPath).readAsStringSync();
          expect(htmlText, contains('ledger_service'));
          expect(htmlText, contains("connect-src 'none'"));
          expect(htmlText, isNot(contains('HMS')));
          expect(htmlText, isNot(contains('GuestFormPageState')));
          expect(htmlText, isNot(contains('hotel_app')));
          expect(htmlText, isNot(contains('fonts.googleapis')));
          expect(htmlText, isNot(contains('secret_live_token_abc123')));
        },
      );

      test('Proof Lab enforces authorization, snapshot freshness, path safety & isolated execution', () async {
        final root = _mkDir('refino-beta2-proof-');
        _put(
          root,
          'pubspec.yaml',
          'name: proof_target\nenvironment:\n  sdk: ">=3.5.0 <4.0.0"\n',
        );
        _put(root, 'lib/main.dart', 'void main() { final unusedVar = 1; }\n');
        final snap = discover(root.path);

        // 1. Refuses unauthorized execution
        await expectLater(
          executeProofPlan(
            projectRoot: root.path,
            resolutionId: 'TEST-01',
            expectedBaselineSnapshot: snap.digest,
            fileReplacements: {'lib/main.dart': 'void main() {}\n'},
            explicitlyAuthorized: false,
          ),
          throwsA(isA<StateError>()),
        );

        // 2. Refuses stale snapshot
        await expectLater(
          executeProofPlan(
            projectRoot: root.path,
            resolutionId: 'TEST-01',
            expectedBaselineSnapshot: 'stale-digest',
            fileReplacements: {'lib/main.dart': 'void main() {}\n'},
            explicitlyAuthorized: true,
          ),
          throwsA(isA<StateError>()),
        );

        // 3. Refuses path traversal
        await expectLater(
          executeProofPlan(
            projectRoot: root.path,
            resolutionId: 'TEST-01',
            expectedBaselineSnapshot: snap.digest,
            fileReplacements: {'../outside.dart': 'void main() {}\n'},
            explicitlyAuthorized: true,
          ),
          throwsA(isA<ArgumentError>()),
        );

        // 4. Executes isolated proof cleanly and leaves original workspace 100% untouched
        final result = await executeProofPlan(
          projectRoot: root.path,
          resolutionId: 'TEST-01',
          expectedBaselineSnapshot: snap.digest,
          fileReplacements: {'lib/main.dart': 'void main() {}\n'},
          explicitlyAuthorized: true,
        );
        expect(result['schema'], proofResultSchemaVersion);
        expect(result['independentlyVerified'], isTrue);
        expect(result['originalSourceUnchanged'], isTrue);
        expect(result['analyzeImprovedOrClean'], isTrue);
        // Confirm original file still contains `unusedVar`
        expect(
          File(p.join(root.path, 'lib/main.dart')).readAsStringSync(),
          contains('unusedVar'),
        );
      }, timeout: const Timeout(Duration(minutes: 2)));

      test('Beta 2 CLI flags parse cleanly and --deep remains reserved', () {
        for (final flag in const [
          '--git',
          '--database',
          '--widget-tree',
          '--runtime',
          '--platforms',
          '--ci-cd',
          '--labs',
          '--proof-plan',
        ]) {
          final plan = parseArgs([flag, '--no-open']);
          expect(
            plan.selected,
            isNotEmpty,
            reason: 'No rules selected for $flag',
          );
        }
        expect(() => parseArgs(['--deep']), throwsA(isA<CommandError>()));
      });
    },
  );
}
