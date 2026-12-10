import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:refino/src/commands.dart';
import 'package:refino/src/discovery.dart';
import 'package:refino/src/engines.dart';
import 'package:refino/src/evidence/collector.dart';
import 'package:refino/src/evidence/normalizers.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

const dir = 'Refino/evidence';
Map<String, dynamic> artifact(
  Directory root,
  String kind,
  String path,
  String text,
  Map<String, dynamic> metadata,
) {
  base.put(root, '$dir/$path', text);
  return {
    'kind': kind,
    'path': path,
    'sha256': sha256.convert(utf8.encode(text)).toString(),
    'observedAt': utcNow(),
    'metadata': metadata,
  };
}

void manifest(
  Directory root,
  List<Map<String, dynamic>> artifacts, {
  String? snapshot,
}) {
  final s = discover(root.path);
  base.put(
    root,
    '$dir/manifest.json',
    jsonEncode({
      'schemaVersion': 1,
      'project': s.name,
      'snapshot': snapshot ?? s.digest,
      'observedAt': utcNow(),
      'artifacts': artifacts,
    }),
  );
}

String eventLog(List<Map<String, dynamic>> events) =>
    events.map(jsonEncode).join('\n');
Map<String, dynamic> testStart(int id) => {
  'type': 'testStart',
  'test': {'id': id},
};
Map<String, dynamic> testDone(
  int id,
  String result, {
  bool hidden = false,
  bool skipped = false,
}) => {
  'type': 'testDone',
  'testID': id,
  'result': result,
  'hidden': hidden,
  'skipped': skipped,
};
const start = {'type': 'start', 'protocolVersion': '0.1.1'};
const goodDone = {'type': 'done', 'success': true};
const failedDone = {'type': 'done', 'success': false};
Map<String, dynamic> releases() => {
  'name': 'sample_dep',
  'versions': [
    {
      'version': '1.1.0',
      'pubspec': {
        'name': 'sample_dep',
        'version': '1.1.0',
        'environment': {'sdk': '>=3.5.0 <4.0.0'},
      },
    },
    {
      'version': '2.0.0',
      'retracted': true,
      'pubspec': {
        'name': 'sample_dep',
        'version': '2.0.0',
        'environment': {'sdk': '>=3.5.0 <4.0.0'},
      },
    },
  ],
};
Map<String, dynamic> cpu() => {
  'type': 'CpuSamples',
  'sampleCount': 2,
  'timeExtentMicros': 1000000,
  'functions': [
    {'exclusiveTicks': 1},
    {'exclusiveTicks': 1},
  ],
  'samples': [
    {
      'stack': [0, 1, 1],
    },
    {
      'stack': [1],
    },
  ],
};
void main() {
  test('collection routes cover all 36 evidence IDs', () {
    expect(collectedRuleIds.length, 36);
    expect(collectedRuleIds.difference(extendedEvidenceIds), isEmpty);
    expect({
      ...artifactRules.values.expand((x) => x),
      'E01-02',
      'E04-01',
      'E04-02',
      'E05-01',
      'E06-01',
      'P09-02',
    }, collectedRuleIds);
  });
  test('network explicit opt-in; offline conflict', () {
    expect(parseArgs([]).allowNetwork, isFalse);
    expect(parseArgs(['--allow-network']).allowNetwork, isTrue);
    expect(
      () => parseArgs(['--offline', '--allow-network']),
      throwsA(isA<CommandError>()),
    );
  });
  test('no network by default', () async {
    final root = base.fixture();
    final result = await collectEvidence(discover(root.path), {
      'E04-01',
      'E05-01',
    });
    expect(result.records, isEmpty);
    expect(
      result.events.any(
        (e) => e['collector'] == 'public-registry' && e['status'] == 'skipped',
      ),
      isTrue,
    );
  });
  test('local package root identity and plugin manifest', () async {
    final root = base.fixture(extra: 'dependencies:\n  sample_dep: ^1.0.0\n');
    base.put(
      root,
      'pubspec.lock',
      'packages:\n  sample_dep:\n    source: path\n    version: "1.0.0"\n',
    );
    base.put(
      root,
      'vendor/sample_dep/pubspec.yaml',
      'name: sample_dep\nversion: 1.1.0\n',
    );
    base.put(
      root,
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'sample_dep',
            'rootUri': '../vendor/sample_dep/',
            'packageUri': 'lib/',
          },
        ],
      }),
    );
    final s = discover(root.path), c = await collectEvidence(s, {'E01-02'});
    expect(c.records['E01-02']!.single['resolvedVersion'], '1.1.0');
    final result = await evaluate(
      s,
      {'E01-02'},
      skipDiagnostics: true,
      collectedEvidence: c.records,
    );
    expect(result.single.findings.single.kind, 'candidate');
    expect(c.unchanged(), isTrue);
    base.put(
      root,
      'vendor/sample_dep/pubspec.yaml',
      'name: sample_dep\nversion: 1.2.0\n',
    );
    expect(c.unchanged(), isFalse);
  });
  test('plugin manifest direct platforms and federated abstention', () async {
    final root = base.fixture(extra: 'dependencies:\n  sample_dep: ^1.0.0\n');
    base.put(
      root,
      'pubspec.lock',
      'packages:\n  sample_dep:\n    source: path\n    version: "1.0.0"\n',
    );
    base.put(
      root,
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'sample_dep',
            'rootUri': '../vendor/sample_dep/',
            'packageUri': 'lib/',
          },
        ],
      }),
    );
    base.put(
      root,
      'vendor/sample_dep/pubspec.yaml',
      'name: sample_dep\nversion: 1.0.0\nflutter:\n  plugin:\n    platforms:\n      android:\n        pluginClass: Sample\n',
    );
    final c = await collectEvidence(discover(root.path), {'E06-01'});
    expect(c.records['E06-01']!.single['implementedPlatforms'], ['android']);
    base.put(
      root,
      'vendor/sample_dep/pubspec.yaml',
      'name: sample_dep\nversion: 1.0.0\nflutter:\n  plugin:\n    platforms:\n      android:\n        default_package: sample_android\n',
    );
    expect(
      (await collectEvidence(discover(root.path), {'E06-01'})).records,
      isEmpty,
    );
  });
  test('external arbitrary root not followed', () async {
    final root = base.fixture(extra: 'dependencies:\n  sample_dep: any\n'),
        outside = base.fixture();
    base.put(outside, 'pubspec.yaml', 'name: sample_dep\nversion: 1.0.0\n');
    base.put(
      root,
      'pubspec.lock',
      'packages:\n  sample_dep:\n    source: path\n    version: "1.0.0"\n',
    );
    base.put(
      root,
      '.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'sample_dep',
            'rootUri': Uri.directory(
              outside.path,
              windows: Platform.isWindows,
            ).toString(),
          },
        ],
      }),
    );
    expect(
      (await collectEvidence(discover(root.path), {'E01-02'})).records,
      isEmpty,
    );
  });
  test('pub version listing normalization', () {
    final items = normalizeReleases(releases(), 'sample_dep');
    expect(items.length, 2);
    expect(items.last['retracted'], isTrue);
  });
  test('pub listing identity mismatch rejected', () {
    expect(() => normalizeReleases(releases(), 'wrong'), throwsFormatException);
  });
  test('OSV exact query no match remains a record, not an advisory', () {
    final r = normalizeOsv({}, 'sample_dep', '1.0.0', utcNow()).single;
    expect(r['queryNoMatch'], isTrue);
    expect(r.containsKey('advisoryId'), isFalse);
  });
  test('OSV exact query matching advisory and withdrawal', () {
    final data = {
      'vulns': [
        {
          'id': 'GHSA-test',
          'affected': [
            {
              'package': {'name': 'sample_dep', 'ecosystem': 'Pub'},
            },
          ],
        },
        {'id': 'withdrawn', 'withdrawn': utcNow()},
      ],
    };
    final r = normalizeOsv(data, 'sample_dep', '1.0.0', utcNow()).single;
    expect(r['advisoryId'], 'GHSA-test');
    expect(r['affectedRange'], '1.0.0');
    expect(r['exactVersionQuery'], isTrue);
  });
  test('OSV pagination and unrelated package rejected', () {
    expect(
      () => normalizeOsv(
        {'next_page_token': 'next'},
        'sample_dep',
        '1.0.0',
        utcNow(),
      ),
      throwsFormatException,
    );
    expect(
      () => normalizeOsv(
        {
          'vulns': [
            {
              'id': 'x',
              'affected': [
                {
                  'package': {'name': 'wrong', 'ecosystem': 'Pub'},
                },
              ],
            },
          ],
        },
        'sample_dep',
        '1.0.0',
        utcNow(),
      ),
      throwsFormatException,
    );
  });
  test(
    'LCOV merges duplicate line entries and counts only scoped snapshot files',
    () {
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'a\nb\nc\n');
      final counts = lcovCounts(
        'SF:lib/a.dart\nDA:1,0\nDA:2,1\nend_of_record\nSF:lib/a.dart\nDA:1,4\nDA:3,0\nend_of_record\n',
        discover(root.path),
        'lib',
      );
      expect(counts, {'instrumentedLines': 3, 'coveredLines': 2});
    },
  );
  test('LCOV rejects nonexistent or out-of-range in-scope line', () {
    final root = base.fixture();
    base.put(root, 'lib/a.dart', 'class A {}');
    expect(
      () => lcovCounts(
        'SF:lib/a.dart\nDA:9,1\nend_of_record\n',
        discover(root.path),
        'lib',
      ),
      throwsFormatException,
    );
  });
  test('test reporter ignores hidden success and skipped; retains failure', () {
    final raw = eventLog([
      start,
      testStart(1),
      testDone(1, 'success', hidden: true),
      testStart(2),
      testDone(2, 'success', skipped: true),
      testStart(3),
      testDone(3, 'failure'),
      failedDone,
    ]);
    expect(testCounts(raw), {'executedTests': 1, 'failedTests': 1});
  });
  test('test reporter recognizes late error', () {
    final raw = eventLog([
      start,
      testStart(1),
      testDone(1, 'success', hidden: true),
      {'type': 'error', 'testID': 1},
      failedDone,
    ]);
    expect(testCounts(raw), {'executedTests': 1, 'failedTests': 1});
  });
  test('test reporter rejects interrupted and inconsistent logs', () {
    expect(
      () => testCounts(eventLog([start, testStart(1), testDone(1, 'success')])),
      throwsFormatException,
    );
    expect(
      () => testCounts(
        eventLog([start, testStart(1), testDone(1, 'failure'), goodDone]),
      ),
      throwsFormatException,
    );
  });
  test('frame timing microseconds converted to milliseconds', () {
    expect(
      frameTimes({
        'frame_build_times': [12000, 18000],
        'frame_rasterizer_times': [1000, 20000],
      }),
      {
        'uiMs': [12.0, 18.0],
        'rasterMs': [1.0, 20.0],
      },
    );
  });
  test('CPU inclusive samples deduplicate recursive frames', () {
    final r = cpuSamples(cpu(), 'inclusive');
    expect(r.first['symbol'], 'function-index-1');
    expect(r.first['symbolSamples'], 2);
    expect(r.first['durationSeconds'], 1);
  });
  test('CPU exclusive counts and inconsistent counts', () {
    expect(cpuSamples(cpu(), 'exclusive').length, 2);
    final bad = cpu()..['sampleCount'] = 3;
    expect(() => cpuSamples(bad, 'inclusive'), throwsFormatException);
  });
  test('heap checkpoints preserve bytes but reject impossible capacity', () {
    final items = List.generate(
      3,
      (i) => {
        'type': 'MemoryUsage',
        'heapUsage': 100 + i,
        'heapCapacity': 1000,
      },
    );
    expect(heapCheckpoints(items), [100, 101, 102]);
    items[1]['heapUsage'] = 2000;
    expect(() => heapCheckpoints(items), throwsFormatException);
  });
  test('CycloneDX license matching does not invent expressions', () {
    final result = cyclonedxLicenses(
      {
        'bomFormat': 'CycloneDX',
        'specVersion': '1.6',
        'components': [
          {
            'name': 'sample_dep',
            'version': '1.0.0',
            'purl': 'pkg:pub/sample_dep@1.0.0',
            'licenses': [
              {'expression': 'MIT OR Apache-2.0'},
            ],
          },
        ],
      },
      {
        'sample_dep': {'version': '1.0.0'},
      },
    );
    expect(result.single['licenseExpression'], 'MIT OR Apache-2.0');
  });
  test('Git NUL output filters report paths only', () {
    expect(trackedRefinoPaths('lib/a.dart\u0000Refino/history/a.json\u0000'), [
      'Refino/history/a.json',
    ]);
    expect(
      () => trackedRefinoPaths('Refino/history/a.json'),
      throwsFormatException,
    );
  });
  test('Android XML and iOS XML minimum versions', () {
    expect(
      androidMinSdk(
        '<manifest xmlns:android="http://schemas.android.com/apk/res/android"><uses-sdk android:minSdkVersion="24"/></manifest>',
      ),
      24,
    );
    expect(
      iosMinimum(
        '<plist><dict><key>MinimumOSVersion</key><string>14.0</string></dict></plist>',
      ),
      '14.0',
    );
    expect(() => androidMinSdk('<manifest/>'), throwsFormatException);
  });
  test(
    'manifest hash and snapshot verified; coverage candidate end to end',
    () async {
      final root = base.fixture();
      base.put(root, 'lib/a.dart', 'class A {}\nclass B {}');
      base.put(
        root,
        'refino.yaml',
        'engineering:\n  coverage_scope: lib\n  coverage_min_fraction: 0.8\n',
      );
      final a = artifact(
        root,
        'lcov',
        'coverage.info',
        'SF:lib/a.dart\nDA:1,1\nDA:2,0\nend_of_record\n',
        {'scenario': 'unit', 'target': 'dart', 'coverageScope': 'lib'},
      );
      manifest(root, [a]);
      final s = discover(root.path), c = await collectEvidence(s, {'P06-01'});
      expect(c.records['P06-01']!.single['coveredLines'], 1);
      expect(c.unchanged(), isTrue);
      final outcome = (await evaluate(
        s,
        {'P06-01'},
        skipDiagnostics: true,
        collectedEvidence: c.records,
      )).single;
      expect(outcome.status, 'partial');
      expect(outcome.findings.single.kind, 'candidate');
      base.put(root, '$dir/coverage.info', 'tampered');
      expect(c.unchanged(), isFalse);
      expect((await collectEvidence(s, {'P06-01'})).records, isEmpty);
    },
  );
  test('stale manifest and traversal rejected', () async {
    final root = base.fixture();
    final a = artifact(root, 'lcov', 'coverage.info', 'x', {
      'scenario': 'x',
      'target': 'dart',
      'coverageScope': 'lib',
    });
    manifest(root, [a], snapshot: 'wrong');
    expect(
      (await collectEvidence(discover(root.path), {'P06-01'})).records,
      isEmpty,
    );
    a['path'] = '../../pubspec.yaml';
    manifest(root, [a]);
    final c = await collectEvidence(discover(root.path), {'P06-01'});
    expect(c.records, isEmpty);
    expect(c.events.any((e) => e['status'] == 'error'), isTrue);
  });
  test('focused audit skips unselected artifact formats', () async {
    final root = base.fixture();
    final a = artifact(
      root,
      'dart-test-json',
      'test.json',
      eventLog([start, testStart(1), testDone(1, 'success'), goodDone]),
      {'suite': 'unit'},
    );
    manifest(root, [a]);
    expect(
      (await collectEvidence(discover(root.path), {'P03-02'})).records,
      isEmpty,
    );
    expect(
      (await collectEvidence(discover(root.path), {
        'P06-02',
      })).records['P06-02']!.single['executedTests'],
      1,
    );
  });
  test('source changed after evidence manifest invalidates capture', () async {
    final root = base.fixture();
    final a = artifact(root, 'git-tracked-z', 'tracked.txt', '', {
      'projectRelative': true,
    });
    manifest(root, [a]);
    base.put(root, 'lib/a.dart', 'class A {}');
    expect(
      (await collectEvidence(discover(root.path), {'P08-02'})).records,
      isEmpty,
    );
  });
  test('valid collected record survives invalid manual bundle', () async {
    final root = base.fixture();
    base.put(
      root,
      'refino.yaml',
      'engineering:\n  required_test_suites: [unit]\n',
    );
    base.put(root, evidenceFile, 'broken');
    final o = (await evaluate(
      discover(root.path),
      {'P06-02'},
      skipDiagnostics: true,
      collectedEvidence: {
        'P06-02': [
          {
            'suite': 'unit',
            'failedTests': 1,
            'executedTests': 1,
            'provenance': 'fixture',
          },
        ],
      },
    )).single;
    expect(o.status, 'partial');
    expect(o.findings.single.kind, 'candidate');
    expect(o.detail, contains('Manual bundle rejected'));
  });
  test('time freshness requires timezone and rejects old timestamps', () {
    expect(
      recent('2026-12-10T00:00:00', now: DateTime.utc(2026, 12, 10)),
      isFalse,
    );
    expect(
      recent('2026-12-01T00:00:00Z', now: DateTime.utc(2026, 12, 10)),
      isFalse,
    );
    expect(
      recent('2026-12-10T00:00:00Z', now: DateTime.utc(2026, 12, 10)),
      isTrue,
    );
  });
}
