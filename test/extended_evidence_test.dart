import 'dart:convert';
import 'dart:io';

import 'package:refino/src/discovery.dart';
import 'package:refino/src/engines.dart';
import 'package:test/test.dart';

import 'refino_test.dart' as base;

void main() {
  final cases = (jsonDecode(
    File('test/fixtures/evidence_cases.json').readAsStringSync(),
  ) as List).cast<Map>();
  test('every new normalized evidence rule has a fixture', () {
    expect(cases.map((c) => c['id']).toSet(), extendedEvidenceIds);
  });
  for (final c in cases) {
    final id = c['id'] as String;
    for (final mode in [
      'positive',
      'negative',
      'malformed',
      'missing',
      'stale',
    ]) {
      test('$id $mode normalized evidence', () async {
        final root = base.fixture(extra: c['extra'] as String);
        for (final item in (c['files'] as Map).entries) {
          base.put(root, item.key as String, item.value as String);
        }
        base.put(root, 'refino.yaml', jsonEncode({'engineering': c['policy']}));
        final snapshot = discover(root.path).digest;
        final now = DateTime.now().toUtc().toIso8601String();
        if (mode != 'missing') {
          final raw = mode == 'malformed'
              ? <String, dynamic>{}
              : Map<String, dynamic>.from(
                  c[mode == 'negative' ? 'negative' : 'positive'] as Map,
                );
          final payload = jsonEncode({
            ...raw,
            'provenance': 'synthetic fixture',
          }).replaceAll(r'$NOW', now).replaceAll(r'$SNAPSHOT', snapshot);
          base.put(
            root,
            evidenceFile,
            jsonEncode({
              'schemaVersion': 1,
              'project': 'audit_fixture',
              'snapshot': mode == 'stale' ? 'wrong' : snapshot,
              'observedAt': now,
              'records': {
                id: [jsonDecode(payload)],
              },
            }),
          );
        }
        final after = discover(root.path);
        expect(
          after.digest,
          snapshot,
          reason: 'Evidence is excluded from source fingerprint',
        );
        final outcome = (await evaluate(after, {
          id,
        }, skipDiagnostics: true)).single;
        if (mode == 'positive') {
          expect(outcome.status, 'partial', reason: outcome.detail);
          expect(outcome.findings, isNotEmpty);
          expect(outcome.findings.every((f) => f.kind == 'candidate'), isTrue);
        } else if (mode == 'negative') {
          expect(outcome.findings, isEmpty);
          expect(
            outcome.status,
            id == 'P10-01' ? 'not_assessed' : 'partial',
            reason: outcome.detail,
          );
        } else {
          expect(outcome.status, 'not_assessed', reason: outcome.detail);
          expect(outcome.findings, isEmpty);
        }
      });
    }
  }
  test('SPDX operator precedence and unsupported exceptions', () {
    expect(
      spdxAllowed('(MIT OR GPL-3.0-only) AND Apache-2.0', {
        'MIT',
        'Apache-2.0',
      }),
      isTrue,
    );
    expect(spdxAllowed('MIT AND GPL-3.0-only', {'MIT'}), isFalse);
    expect(
      () => spdxAllowed('MIT WITH unknown', {'MIT'}),
      throwsFormatException,
    );
  });
  test('contrast endpoints are mathematically valid', () {
    expect(relativeLuminance('#000000'), 0);
    expect(relativeLuminance('#ffffff'), closeTo(1, 1e-9));
  });
}
