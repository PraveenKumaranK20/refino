import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:test/test.dart';
import 'package:refino/src/discovery.dart';
import 'package:refino/src/engines.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/evidence/additional_normalizers.dart';

import 'evidence_collection_test.dart' as ec;
import 'refino_test.dart' as base;

Map<String, dynamic> namedStart(int id, String name) => {
  'type': 'testStart',
  'test': {'id': id, 'name': name},
};
String log() => ec.eventLog([
  ec.start,
  namedStart(1, 'open route'),
  ec.testDone(1, 'success'),
  namedStart(2, 'small screen'),
  {
    'type': 'error',
    'testID': 2,
    'error': 'A RenderFlex overflowed by 17.5 pixels on the right.',
  },
  ec.testDone(2, 'failure'),
  namedStart(3, 'offline'),
  ec.testDone(3, 'success', skipped: true),
  ec.failedDone,
]);
Map<String, dynamic> retaining(int seq, {bool collected = false}) => {
  'sequence': seq,
  'session': 's',
  'objectId': 'objects/1',
  'disposed': true,
  'postGc': true,
  'response': collected
      ? {'type': 'Sentinel', 'kind': 'Collected'}
      : {
          'type': 'RetainingPath',
          'length': 2,
          'elements': [
            {
              'value': {'id': 'objects/1'},
            },
            {
              'value': {'id': 'objects/2'},
            },
          ],
        },
};
Map<String, dynamic> ctx(String label, String uri) => {
  'context': label,
  'canonicalRoots': true,
  'config': {
    'configVersion': 2,
    'packages': [
      {'name': 'sample_dep', 'rootUri': uri, 'packageUri': 'lib/'},
    ],
  },
};
void main() {
  test('SDK version accepts exact semver and rejects unknown', () {
    expect(sdkFromFlutterVersion({'dartSdkVersion': '3.8.1'}), '3.8.1');
    expect(
      () => sdkFromFlutterVersion({'dartSdkVersion': 'unknown'}),
      throwsFormatException,
    );
  });
  test('retaining path identity and collected sentinel', () {
    expect(retainedDisposedCounts([retaining(1), retaining(2)]), [1, 1]);
    expect(
      retainedDisposedCounts([retaining(1), retaining(2, collected: true)]),
      [1, 0],
    );
  });
  test('retaining sequence and identity mismatch rejected', () {
    expect(
      () => retainedDisposedCounts([retaining(1), retaining(1)]),
      throwsFormatException,
    );
    expect(
      () => retainedDisposedCounts([
        retaining(1),
        retaining(2)..['objectId'] = 'other',
      ]),
      throwsFormatException,
    );
  });
  test('resolved deprecation validates snapshot offset and library', () {
    final root = base.fixture();
    base.put(root, 'lib/a.dart', 'void main() {}');
    final s = discover(root.path),
        d = {
          'file': 'lib/a.dart',
          'offset': 0,
          'length': 4,
          'code': 'deprecated_member_use',
          'targetLibraryUri': 'package:flutter/widgets.dart',
          'resolution': 'resolved',
        };
    expect(resolvedDeprecations([d], s).single['resolvedTarget'], true);
    expect(
      () => resolvedDeprecations([d..['offset'] = 999], s),
      throwsFormatException,
    );
  });
  test('named tests preserve failure signature and exclude skipped', () {
    final r = namedTests(log());
    expect(r.status, {
      'open route': 'passed',
      'small screen': 'failed',
      'offline': 'skipped',
    });
    expect(
      r.overflowSignatures['small screen'],
      'RenderFlex overflowed by 17.5 pixels',
    );
  });
  test('duplicate names cannot count as passing', () {
    final r = namedTests(
      ec.eventLog([
        ec.start,
        namedStart(1, 'same'),
        ec.testDone(1, 'success'),
        namedStart(2, 'same'),
        ec.testDone(2, 'success'),
        ec.goodDone,
      ]),
    );
    expect(r.status, isEmpty);
  });
  test('render trace descriptor requires schema', () {
    expect(
      traceDescriptor({
        'schemaVersion': 1,
        'renderer': 'impeller',
        'format': 'trace-v1',
      })['backend'],
      'impeller',
    );
    expect(
      () => traceDescriptor({'renderer': 'impeller', 'format': 'trace-v1'}),
      throwsFormatException,
    );
  });
  test('hit region uses coordinate differences, not widget size', () {
    final r = {
      'coordinateSpace': 'logical_px',
      'measurement': 'effective-hit-region',
      'bounds': {'left': 10, 'right': 50, 'top': -10, 'bottom': 20},
    };
    expect(hitBounds(r), {
      'unit': 'logical_px',
      'hitWidth': 40,
      'hitHeight': 30,
    });
    expect(
      () => hitBounds(
        r..['bounds'] = {'left': 10, 'right': 0, 'top': 0, 'bottom': 20},
      ),
      throwsFormatException,
    );
  });
  test('package context duplicate roots hashed; identical roots abstain', () {
    expect(
      multiContextRoots([ctx('a', 'file:///one/'), ctx('b', 'file:///one/')]),
      isEmpty,
    );
    final r = multiContextRoots([
      ctx('a', 'file:///one/'),
      ctx('b', 'file:///two/'),
    ]).single;
    expect(r['canonicalRoots'], hasLength(2));
    expect(
      (r['canonicalRoots'] as List).every(
        (x) => RegExp(r'^[a-f0-9]{64}$').hasMatch(x as String),
      ),
      true,
    );
  });
  test('relative and remote roots rejected', () {
    expect(
      () => multiContextRoots([
        ctx('a', 'file:///one/'),
        ctx('b', 'https://example.org/two/'),
      ]),
      throwsFormatException,
    );
  });
  test('contrast sample converts exact RGB channels', () {
    final r = {
      'colorSpace': 'sRGB',
      'composited': true,
      'largeText': false,
      'foreground': [10, 11, 12],
      'background': [255, 255, 255],
    };
    expect(contrastSamples(r)['foregroundRgb'], '#0a0b0c');
    expect(
      () => contrastSamples(r..['foreground'] = [256, 0, 0]),
      throwsFormatException,
    );
  });
  test('migration registrations require snapshot source hash', () {
    final root = base.fixture();
    const text = 'void migrate() {}';
    base.put(root, 'lib/m.dart', text);
    final s = discover(root.path),
        entry = {
          'source': 'lib/m.dart',
          'sourceSha256': sha256.convert(utf8.encode(text)).toString(),
          'from': 1,
          'to': 2,
        };
    final raw = {
      'adapter': 'sqlite',
      'fromVersion': 1,
      'toVersion': 2,
      'registrations': [entry],
    };
    expect(migrationManifest(raw, s)['migrationEdges'], [
      {'from': 1, 'to': 2},
    ]);
    expect(
      () => migrationManifest(
        raw..['registrations'] = [entry..['sourceSha256'] = 'wrong'],
        s,
      ),
      throwsFormatException,
    );
  });
  test('power integration is trapezoidal, validates time order', () {
    expect(powerCsv('elapsed_seconds,watts\n0,2\n2,4\n4,2'), {
      'unit': 'joules',
      'durationSeconds': 4.0,
      'energy': 12.0,
    });
    expect(
      () => powerCsv('elapsed_seconds,watts\n0,2\n0,4'),
      throwsFormatException,
    );
  });
  test('signing log checks exit code and output, not arbitrary success', () {
    final meta = {
      'tool': 'apksigner',
      'operation': 'verify',
      'verbose': true,
      'exitCode': 0,
    };
    expect(apkSigningResult('Verifies\n', meta), true);
    expect(
      () => apkSigningResult('random output', meta),
      throwsFormatException,
    );
    expect(apkSigningResult('DOES NOT VERIFY', meta..['exitCode'] = 1), false);
  });
  test(
    'effective endpoint extracts only exact host and rejects credentials',
    () {
      expect(
        effectiveHost(
          {
            'api': {'url': 'https://EXAMPLE.com/v2?token=secret'},
          },
          ['api', 'url'],
        ),
        'example.com',
      );
      expect(
        () => effectiveHost({'url': 'https://user:pass@example.com'}, ['url']),
        throwsFormatException,
      );
    },
  );
  test('report series verifies fingerprints and current snapshot', () {
    final root = base.fixture();
    final s = discover(root.path),
        finding = {
          'ruleId': 'D09-01',
          'path': 'lib/Bad.dart',
          'classification': 'confirmed',
          'severity': 'low',
          'evidence': 'Bad file name',
        };
    finding['findingKey'] = sha256
        .convert(
          utf8.encode(
            jsonEncode([
              for (final k in [
                'ruleId',
                'path',
                'classification',
                'severity',
                'evidence',
              ])
                finding[k],
            ]),
          ),
        )
        .toString();
    Map<String, dynamic> report(String digest) => {
      'schemaVersion': 2,
      'project': s.name,
      'mode': 'standard',
      'snapshot': digest,
      'refinoVersion': '0.1.0-alpha.6',
      'scope': 'full_audit',
      'sdk': '3.8.1',
      'reportFacts': {'comparisonPolicy': 'policy', 'inventoryComplete': true},
      'outcomes': [
        {
          'ruleId': 'D09-01',
          'status': 'evaluated',
          'detail': 'method',
          'findingCount': 1,
        },
      ],
      'findings': [finding],
    };
    final previous = report(List.filled(64, 'a').join());
    expect(
      repeatedFindings([previous, report(s.digest)], s, extendedEvidenceIds),
      hasLength(1),
    );
    expect(
      () => repeatedFindings([previous, previous], s, extendedEvidenceIds),
      throwsFormatException,
    );
  });
  test(
    'scenario artifact maps five test-based domains with exact names',
    () async {
      final root = base.fixture();
      final a = ec.artifact(root, 'scenario-test-json', 'tests.json', log(), {
        'scenario': 'screen',
        'target': 'android',
        'viewportWidth': 320,
        'viewportHeight': 640,
        'textScale': 1.5,
        'responsiveAssertion': 'overflow',
        'accessibilityAssertion': 'semantics',
        'scenarios': {
          'F05-02': {'small': 'small screen'},
          'Q03-02': {'small': 'small screen'},
          'Q04-02': {'semantics': 'open route'},
          'Q05-02': {'route': 'open route'},
          'Q09-02': {'offline': 'offline'},
          'P09-01': {'crash': 'open route'},
        },
      });
      ec.manifest(root, [a]);
      final c = await collectEvidence(discover(root.path), {
        'F05-02',
        'Q03-02',
        'Q04-02',
        'Q05-02',
        'Q09-02',
        'P09-01',
      });
      expect(c.records.keys.toSet(), {
        'F05-02',
        'Q03-02',
        'Q04-02',
        'Q05-02',
        'Q09-02',
        'P09-01',
      });
      expect(c.records['Q09-02']!.single['passingScenarios'], isEmpty);
      expect(c.records['F05-02']!.single['diagnostic'], contains('17.5'));
    },
  );
  test(
    'release inventory selects real normalized artifacts, even focused',
    () async {
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'void main() {}');
      final a = ec.artifact(
        root,
        'lcov',
        'cov.info',
        'SF:lib/a.dart\nDA:1,1\nend_of_record\n',
        {'scenario': 'unit', 'target': 'dart', 'coverageScope': 'lib'},
      );
      ec.manifest(root, [a]);
      final c = await collectEvidence(discover(root.path), {'P09-02'});
      expect(c.records.keys, ['P09-02']);
      expect(c.records['P09-02']!.single['currentValidatedArtifacts'], [
        'lcov',
      ]);
    },
  );
  test(
    'malformed scenario mapping emits no partially parsed records',
    () async {
      final root = base.fixture();
      final a = ec.artifact(root, 'scenario-test-json', 'tests.json', log(), {
        'scenario': 'screen',
        'target': 'android',
        'scenarios': {
          'Q05-02': {'route': 'open route'},
          'invalid': {'x': 'open route'},
        },
      });
      ec.manifest(root, [a]);
      final c = await collectEvidence(discover(root.path), {'Q05-02'});
      expect(c.records, isEmpty);
      expect(c.hasErrors, isTrue);
    },
  );
  test('SDK collector integrates with existing evidence evaluator', () async {
    final root = base.fixture();
    base.put(
      root,
      'refino.yaml',
      'engineering:\n  supported_artifact_sdks: [3.8.0]\n',
    );
    final a = ec.artifact(
      root,
      'flutter-sdk-version',
      'sdk.json',
      jsonEncode({'dartSdkVersion': '3.8.1'}),
      {'scenario': 'release', 'target': 'android', 'artifactBuildSdk': true},
    );
    ec.manifest(root, [a]);
    final s = discover(root.path), c = await collectEvidence(s, {'D07-02'});
    expect(c.records['D07-02']!.single['artifactSdk'], '3.8.1');
    final o = (await evaluate(
      s,
      {'D07-02'},
      skipDiagnostics: true,
      collectedEvidence: c.records,
    )).single;
    expect(o.status, 'partial');
    expect(o.findings.single.kind, 'candidate');
  });

  test(
    'all 19 additional IDs through manifest collection with synthetic fixtures',
    () async {
      final root = base.fixture();
      const code = 'void main() {}';
      base.put(root, 'lib/a.dart', code);
      final s = discover(root.path);
      final artifacts = <Map<String, dynamic>>[];
      final scenario = {'scenario': 'fixture', 'target': 'android'};
      void add(
        String kind,
        String path,
        Object data,
        Map<String, dynamic> meta,
      ) {
        artifacts.add(
          ec.artifact(
            root,
            kind,
            path,
            data is String ? data : jsonEncode(data),
            meta,
          ),
        );
      }

      add(
        'flutter-sdk-version',
        'sdk.json',
        {'dartSdkVersion': '3.8.1'},
        {...scenario, 'artifactBuildSdk': true},
      );
      add(
        'vm-disposed-retaining-paths',
        'retained.json',
        [retaining(1), retaining(2)],
        {...scenario, 'mode': 'profile'},
      );
      add('resolved-deprecations', 'deprecated.json', [
        {
          'file': 'lib/a.dart',
          'offset': 0,
          'length': 4,
          'code': 'deprecated_member_use',
          'targetLibraryUri': 'package:flutter/widgets.dart',
          'resolution': 'resolved',
        },
      ], {});
      add('scenario-test-json', 'scenarios.json', log(), {
        ...scenario,
        'viewportWidth': 320,
        'viewportHeight': 640,
        'textScale': 1.5,
        'responsiveAssertion': 'overflow',
        'accessibilityAssertion': 'semantics',
        'scenarios': {
          'F05-02': {'small': 'small screen'},
          'Q03-02': {'small': 'small screen'},
          'Q04-02': {'semantics': 'open route'},
          'Q05-02': {'route': 'open route'},
          'Q09-02': {'offline': 'offline'},
          'P09-01': {'crash': 'open route'},
        },
      });
      add('renderer-trace-descriptor', 'renderer.json', {
        'schemaVersion': 1,
        'renderer': 'impeller',
        'format': 'trace-v1',
      }, scenario);
      add('hit-region-bounds', 'hit.json', {
        'coordinateSpace': 'logical_px',
        'measurement': 'effective-hit-region',
        'bounds': {'left': 0, 'top': 0, 'right': 20, 'bottom': 20},
      }, scenario);
      add('multi-package-contexts', 'roots.json', [
        ctx('a', 'file:///one/'),
        ctx('b', 'file:///two/'),
      ], {});
      add('rendered-color-samples', 'rgb.json', {
        'colorSpace': 'sRGB',
        'composited': true,
        'largeText': false,
        'foreground': [10, 10, 10],
        'background': [20, 20, 20],
      }, scenario);
      add('migration-registrations', 'migrations.json', {
        'adapter': 'sqlite',
        'fromVersion': 1,
        'toVersion': 2,
        'registrations': [
          {
            'source': 'lib/a.dart',
            'sourceSha256': sha256.convert(utf8.encode(code)).toString(),
            'from': 1,
            'to': 2,
          },
        ],
      }, {});
      add('power-samples-csv', 'power.csv', 'elapsed_seconds,watts\n0,2\n1,4', {
        ...scenario,
        'mode': 'profile',
        'comparableWorkload': true,
      });
      const binaryFixture = 'synthetic bytes, not a real APK';
      base.put(root, '${ec.dir}/app.apk', binaryFixture);
      add('apk-signing-log', 'signing.txt', 'Verifies', {
        'target': 'android',
        'flavor': 'prod',
        'tool': 'apksigner',
        'operation': 'verify',
        'verbose': true,
        'exitCode': 0,
      });
      artifacts.last['dependencyPath'] = 'app.apk';
      artifacts.last['dependencySha256'] = sha256
          .convert(utf8.encode(binaryFixture))
          .toString();
      add(
        'effective-release-config',
        'release.json',
        {'url': 'https://example.invalid/api'},
        {
          'variant': 'prod',
          'effectiveRelease': true,
          'keyPath': ['url'],
        },
      );
      final finding = {
        'ruleId': 'D09-01',
        'path': 'lib/Bad.dart',
        'classification': 'confirmed',
        'severity': 'low',
        'evidence': 'fixture naming violation',
      };
      finding['findingKey'] = sha256
          .convert(
            utf8.encode(
              jsonEncode([
                for (final k in [
                  'ruleId',
                  'path',
                  'classification',
                  'severity',
                  'evidence',
                ])
                  finding[k],
              ]),
            ),
          )
          .toString();
      Map<String, dynamic> report(String digest) => {
        'schemaVersion': 2,
        'project': s.name,
        'mode': 'standard',
        'snapshot': digest,
        'refinoVersion': '0.1.0-alpha.6',
        'scope': 'full_audit',
        'sdk': '3.8.1',
        'reportFacts': {
          'comparisonPolicy': 'policy',
          'inventoryComplete': true,
        },
        'outcomes': [
          {
            'ruleId': 'D09-01',
            'status': 'evaluated',
            'detail': 'method',
            'findingCount': 1,
          },
        ],
        'findings': [finding],
      };
      add('audit-report-series', 'series.json', [
        report(List.filled(64, 'a').join()),
        report(s.digest),
      ], {});
      ec.manifest(root, artifacts);
      const selected = {
        'D07-02',
        'D08-01',
        'F01-02',
        'F05-02',
        'F07-01',
        'F08-02',
        'E03-02',
        'Q02-02',
        'Q03-02',
        'Q04-02',
        'Q05-02',
        'Q07-02',
        'Q09-02',
        'P04-02',
        'P07-01',
        'P07-02',
        'P09-01',
        'P09-02',
        'P10-01',
      };
      final c = await collectEvidence(discover(root.path), selected);
      expect(c.hasErrors, isFalse, reason: jsonEncode(c.events));
      expect(c.records.keys.toSet(), selected);
      expect(c.unchanged(), true);
      base.put(root, '${ec.dir}/app.apk', 'tampered');
      expect(c.unchanged(), false);
    },
  );
  test('test scenario passes union across accepted runs', () async {
    final root = base.fixture();
    final a = ec.artifact(
      root,
      'scenario-test-json',
      'a.json',
      ec.eventLog([
        ec.start,
        namedStart(1, 'one'),
        ec.testDone(1, 'success'),
        ec.goodDone,
      ]),
      {
        'scenario': 'a',
        'target': 'android',
        'scenarios': {
          'Q05-02': {'a': 'one'},
        },
      },
    );
    final b = ec.artifact(
      root,
      'scenario-test-json',
      'b.json',
      ec.eventLog([
        ec.start,
        namedStart(1, 'two'),
        ec.testDone(1, 'success'),
        ec.goodDone,
      ]),
      {
        'scenario': 'b',
        'target': 'android',
        'scenarios': {
          'Q05-02': {'b': 'two'},
        },
      },
    );
    ec.manifest(root, [a, b]);
    final c = await collectEvidence(discover(root.path), {'Q05-02'});
    expect(c.records['Q05-02']!.single['passingScenarios'], ['a', 'b']);
  });
}
