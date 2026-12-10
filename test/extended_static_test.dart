import 'dart:convert';
import 'dart:io';

import 'package:refino/src/engines.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/static_cases.json').readAsStringSync(),
  ) as List).cast<Map>();
  test('all new source rule IDs have fixture cases', () {
    expect(cases.map((c) => c['id']).toSet(), extendedStaticIds);
  });
  for (final c in cases) {
    final id = c['id'] as String;
    test('$id bounded positive candidate', () async {
      final root = base.fixture(
        flutter: c['flutter'] as bool,
        extra: c['extra'] as String,
      );
      for (final entry in (c['files'] as Map).entries) {
        base.put(root, entry.key as String, entry.value as String);
      }
      base.put(
        root,
        'refino.yaml',
        jsonEncode({
          'engineering': c['policy'],
          if (id == 'E10-01' || id == 'E10-02')
            'release_manifest': 'android/app/src/main/AndroidManifest.xml',
        }),
      );
      final r = (await base.scan(root, {id}))[id]!;
      expect(r.status, 'partial', reason: r.detail);
      expect(r.findings, isNotEmpty, reason: r.detail);
      expect(r.findings.every((f) => f.kind != 'confirmed'), isTrue);
    });
    final negative = c['negativeFiles'] as Map;
    if (negative.isNotEmpty) {
      test('$id bounded negative', () async {
        final root = base.fixture(
          flutter: c['flutter'] as bool,
          extra: c['extra'] as String,
        );
        for (final entry in {...(c['files'] as Map), ...negative}.entries) {
          base.put(root, entry.key as String, entry.value as String);
        }
        base.put(
          root,
          'refino.yaml',
          jsonEncode({
            'engineering': c['policy'],
            if (id == 'E10-01' || id == 'E10-02')
              'release_manifest': 'android/app/src/main/AndroidManifest.xml',
          }),
        );
        final r = (await base.scan(root, {id}))[id]!;
        expect(r.findings, isEmpty, reason: r.detail);
        expect(r.status, 'partial');
      });
    }
  }
  test('every catalog rule has a source or normalized evidence evaluator', () {
    expect(implementedIds.length, 124);
    expect(extendedStaticIds.intersection(extendedEvidenceIds), isEmpty);
  });
}
