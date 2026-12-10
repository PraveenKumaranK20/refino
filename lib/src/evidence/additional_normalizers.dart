import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:pub_semver/pub_semver.dart';

import '../discovery.dart';
import 'normalizers.dart';

/// Bounded imports. Capture identity and scenario are producer attestations,
/// not authentication. No raw private values are emitted by the evaluator.
String sdkFromFlutterVersion(Map<String, dynamic> raw) {
  final v = str(raw, 'dartSdkVersion');
  Version.parse(v);
  return v;
}

List<int> retainedDisposedCounts(dynamic raw) {
  final counts = <int>[];
  String? session, objectId;
  var previous = -1;
  for (final item in array(raw, min: 2, max: 100)) {
    final m = object(item),
        id = str(m, 'objectId'),
        sid = str(m, 'session'),
        sequence = integer(m['sequence']);
    insist(sequence > previous && m['disposed'] == true && m['postGc'] == true);
    previous = sequence;
    session ??= sid;
    objectId ??= id;
    insist(session == sid && objectId == id);
    final path = object(m['response']);
    if (path['type'] == 'Sentinel' && path['kind'] == 'Collected') {
      counts.add(0);
      continue;
    }
    insist(path['type'] == 'RetainingPath');
    final elements = array(path['elements'], min: 1, max: 10000);
    insist(integer(path['length'], min: 1) == elements.length);
    final first = object(object(elements.first)['value']);
    insist(first['id'] == id);
    for (final e in elements) {
      str(object(object(e)['value']), 'id');
    }
    counts.add(1);
  }
  return counts;
}

List<Map<String, dynamic>> resolvedDeprecations(dynamic raw, Snapshot s) {
  final out = <Map<String, dynamic>>[];
  for (final entry in array(raw, max: 1000)) {
    final m = object(entry),
        path = str(m, 'file'),
        code = str(m, 'code'),
        uri = str(m, 'targetLibraryUri');
    final units = s.units.where((u) => u.path == path && u.parseOk).toList();
    insist(units.length == 1);
    final offset = integer(m['offset']), length = integer(m['length'], min: 1);
    insist(offset + length <= units.single.text.length);
    final target = Uri.parse(uri);
    insist(
      target.scheme == 'package' &&
          target.path.startsWith('flutter/') &&
          !target.hasQuery &&
          !target.hasFragment &&
          !target.pathSegments.contains('..'),
    );
    insist(
      {
            'deprecated_member_use',
            'deprecated_member_use_from_same_package',
          }.contains(code.toLowerCase()) &&
          m['resolution'] == 'resolved',
    );
    out.add({
      'path': path,
      'libraryUri': uri,
      'diagnosticCode': code,
      'resolvedTarget': true,
    });
  }
  return out;
}

/// Read completed reporter events, exact full test names, and associated error
/// signatures. Hidden, skipped, ambiguous duplicate names never count as passes.
class NamedTestResults {
  final Map<String, String> status;
  final Map<String, String> overflowSignatures;
  NamedTestResults(this.status, this.overflowSignatures);
}

NamedTestResults namedTests(String text) {
  testCounts(text); // validate the entire completed protocol first
  final names = <int, String>{},
      done = <int, Map<String, dynamic>>{},
      errors = <int>{},
      overflow = <int, String>{};
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    final m = object(jsonDecode(line));
    if (m['type'] == 'testStart') {
      final t = object(m['test']);
      names[integer(t['id'])] = str(t, 'name');
    }
    if (m['type'] == 'testDone') done[integer(m['testID'])] = m;
    if (m['type'] == 'error') {
      final id = integer(m['testID']);
      errors.add(id);
      final message = m['error'];
      if (message is String) {
        final match = RegExp(
          r'RenderFlex overflowed by [0-9]+(?:\.[0-9]+)? pixels',
          caseSensitive: false,
        ).firstMatch(message);
        if (match != null) overflow[id] = match.group(0)!;
      }
    }
  }
  final result = <String, String>{},
      duplicates = <String>{},
      overflows = <String, String>{};
  for (final e in done.entries) {
    final name = names[e.key]!, m = e.value;
    if (m['hidden'] == true) continue;
    if (result.containsKey(name)) duplicates.add(name);
    result[name] = m['skipped'] == true
        ? 'skipped'
        : errors.contains(e.key) || m['result'] != 'success'
        ? 'failed'
        : 'passed';
    if (overflow.containsKey(e.key) && result[name] == 'failed')
      overflows[name] = overflow[e.key]!;
  }
  for (final name in duplicates) {
    result.remove(name);
    overflows.remove(name);
  }
  return NamedTestResults(result, overflows);
}

Map<String, dynamic> traceDescriptor(Map<String, dynamic> raw) {
  // Explicit capture descriptor; not a parser for arbitrary engine trace formats.
  insist(raw['schemaVersion'] == 1);
  final backend = str(raw, 'renderer'), schema = str(raw, 'format');
  insist(
    RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(backend) &&
        RegExp(r'^[A-Za-z0-9_.-]{1,80}$').hasMatch(schema),
  );
  return {'backend': backend, 'traceSchema': schema};
}

Map<String, dynamic> hitBounds(Map<String, dynamic> raw) {
  insist(
    raw['coordinateSpace'] == 'logical_px' &&
        raw['measurement'] == 'effective-hit-region',
  );
  final b = object(raw['bounds']),
      left = number(b['left'], min: -1e9, max: 1e9),
      right = number(b['right'], min: -1e9, max: 1e9),
      top = number(b['top'], min: -1e9, max: 1e9),
      bottom = number(b['bottom'], min: -1e9, max: 1e9);
  insist(right >= left && bottom >= top);
  return {
    'unit': 'logical_px',
    'hitWidth': right - left,
    'hitHeight': bottom - top,
  };
}

/// Package configuration exports with canonical absolute file URIs attested by
/// the capture producer. No external paths opened or returned to reports.
List<Map<String, dynamic>> multiContextRoots(dynamic raw) {
  final roots = <String, Set<String>>{}, contexts = <String>{};
  for (final entry in array(raw, min: 2, max: 100)) {
    final m = object(entry);
    insist(contexts.add(str(m, 'context')) && m['canonicalRoots'] == true);
    final cfg = object(m['config']);
    insist(cfg['configVersion'] == 2);
    final seen = <String>{};
    for (final item in array(cfg['packages'], max: 20000)) {
      final pkg = object(item), name = str(pkg, 'name');
      insist(RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name) && seen.add(name));
      final root = Uri.parse(str(pkg, 'rootUri')),
          relative = Uri.parse(str(pkg, 'packageUri'));
      insist(
        root.scheme == 'file' &&
            root.host.isEmpty &&
            root.path.startsWith('/') &&
            root.path.endsWith('/') &&
            !root.hasQuery &&
            !root.hasFragment &&
            !root.pathSegments.contains('..') &&
            !relative.isAbsolute &&
            !relative.hasAuthority &&
            !relative.hasQuery &&
            !relative.hasFragment &&
            !relative.path.startsWith('/') &&
            !relative.pathSegments.contains('..'),
      );
      final library = root.resolveUri(relative).normalizePath().toString();
      roots
          .putIfAbsent(name, () => {})
          .add(sha256.convert(utf8.encode(library)).toString());
    }
  }
  return [
    for (final e in roots.entries)
      if (e.value.length > 1)
        {
          'libraryIdentity': 'package:${e.key}/',
          'identityVerified': true,
          'canonicalRoots': e.value.toList()..sort(),
        },
  ];
}

String _rgb(dynamic raw) {
  final channels = array(raw, min: 3, max: 3).map((x) => integer(x)).toList();
  insist(channels.every((x) => x <= 255));
  return '#${channels.map((x) => x.toRadixString(16).padLeft(2, '0')).join()}';
}

Map<String, dynamic> contrastSamples(Map<String, dynamic> raw) {
  insist(
    raw['colorSpace'] == 'sRGB' &&
        raw['composited'] == true &&
        raw['largeText'] is bool,
  );
  return {
    'compositedColors': true,
    'foregroundRgb': _rgb(raw['foreground']),
    'backgroundRgb': _rgb(raw['background']),
    'largeText': raw['largeText'],
  };
}

/// Migration registration export, not proof that migration SQL executes.
Map<String, dynamic> migrationManifest(Map<String, dynamic> raw, Snapshot s) {
  final old = integer(raw['fromVersion']), next = integer(raw['toVersion']);
  insist(next >= old);
  final edges = <Map<String, int>>[];
  for (final entry in array(raw['registrations'], max: 1000)) {
    final m = object(entry),
        file = str(m, 'source'),
        from = integer(m['from']),
        to = integer(m['to']);
    insist(to > from && s.files.containsKey(file) && file.endsWith('.dart'));
    insist(
      str(m, 'sourceSha256') ==
          sha256.convert(utf8.encode(s.files[file]!)).toString(),
    );
    edges.add({'from': from, 'to': to});
  }
  return {
    'adapter': str(raw, 'adapter'),
    'previousSchemaVersion': old,
    'currentSchemaVersion': next,
    'migrationEdges': edges,
  };
}

/// Trapezoidal integration of sampled watts against monotonic elapsed seconds.
/// This is sampled device energy, not attribution to a particular app.
Map<String, dynamic> powerCsv(String text) {
  final lines = const LineSplitter().convert(text);
  insist(
    lines.length >= 3 &&
        lines.length <= 20001 &&
        lines.first.trim() == 'elapsed_seconds,watts',
  );
  double? lastT, lastW;
  double energy = 0;
  for (final line in lines.skip(1)) {
    final cells = line.split(',');
    insist(cells.length == 2);
    final t = number(double.tryParse(cells[0]), max: 86400).toDouble(),
        w = number(double.tryParse(cells[1]), max: 10000).toDouble();
    if (lastT == null) {
      insist(t == 0);
    } else {
      insist(t > lastT && t - lastT <= 10);
      energy += (t - lastT) * (lastW! + w) / 2;
    }
    lastT = t;
    lastW = w;
  }
  insist(lastT != null && lastT > 0 && energy.isFinite);
  return {'unit': 'joules', 'durationSeconds': lastT, 'energy': energy};
}

/// Attested apksigner process result paired with the checked APK bytes.
/// Refino does not independently verify the certificate or execute the tool.
bool apkSigningResult(String output, Map<String, dynamic> metadata) {
  insist(
    metadata['tool'] == 'apksigner' &&
        metadata['operation'] == 'verify' &&
        metadata['verbose'] == true,
  );
  final exit = integer(metadata['exitCode']);
  final lines = const LineSplitter()
      .convert(output)
      .map((x) => x.trim())
      .toSet();
  if (exit == 0) {
    insist(lines.contains('Verifies') && !lines.contains('DOES NOT VERIFY'));
    return true;
  }
  insist(lines.contains('DOES NOT VERIFY') && !lines.contains('Verifies'));
  return false;
}

/// Read one exact, declared key from effective JSON configuration; no URL is
/// fetched. Only the host reaches the evaluator and is withheld in findings.
String effectiveHost(Map<String, dynamic> raw, dynamic keys) {
  dynamic value = raw;
  for (final key in array(keys, min: 1, max: 20)) {
    insist(key is String && key.isNotEmpty && key.length <= 128);
    value = object(value)[key];
  }
  insist(value is String);
  final uri = Uri.parse(value as String);
  insist(
    {'http', 'https'}.contains(uri.scheme) &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty,
  );
  return uri.host.toLowerCase();
}

/// Prior actual Refino reports, not handwritten per-rule facts. Compare exact
/// finding identities from fully evaluated, same-scope source rules only.
List<Map<String, dynamic>> repeatedFindings(
  dynamic raw,
  Snapshot s,
  Set<String> external,
) {
  final reports = array(raw, min: 2, max: 100),
      groups = <String, List<Map<String, dynamic>>>{},
      snapshots = <String>{};
  String? scope, sdk, version, policy;
  Set<String>? ruleSet;
  for (final item in reports) {
    final m = object(item),
        snap = str(m, 'snapshot'),
        v = str(m, 'refinoVersion'),
        sc = str(m, 'scope'),
        host = str(m, 'sdk'),
        facts = object(m['reportFacts']),
        hash = str(facts, 'comparisonPolicy');
    insist(
      m['schemaVersion'] == 2 &&
          m['project'] == s.name &&
          m['mode'] == 'standard' &&
          facts['inventoryComplete'] == true &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(snap) &&
          snapshots.add(snap),
    );
    scope ??= sc;
    sdk ??= host;
    version ??= v;
    policy ??= hash;
    insist(scope == sc && sdk == host && version == v && policy == hash);
    final outcomes = <String, Map<String, dynamic>>{};
    for (final rawOutcome in array(m['outcomes'], max: 124)) {
      final o = object(rawOutcome), id = str(o, 'ruleId');
      insist(!outcomes.containsKey(id));
      outcomes[id] = o;
    }
    ruleSet ??= outcomes.keys.toSet();
    insist(
      ruleSet.length == outcomes.length && ruleSet.containsAll(outcomes.keys),
    );
    final counts = <String, int>{}, seen = <String>{};
    for (final row in array(m['findings'], max: 20000)) {
      final f = object(row), id = str(f, 'ruleId'), o = outcomes[id];
      insist(o != null);
      counts.update(id, (n) => n + 1, ifAbsent: () => 1);
      final k = str(f, 'findingKey');
      final parts = [
        for (final field in [
          'ruleId',
          'path',
          'classification',
          'severity',
          'evidence',
        ])
          str(f, field),
      ];
      insist(sha256.convert(utf8.encode(jsonEncode(parts))).toString() == k);
      if (f['classification'] != 'confirmed' ||
          o!['status'] != 'evaluated' ||
          external.contains(id) ||
          id == 'P10-01' ||
          !seen.add(k))
        continue;
      final method = str(o, 'detail');
      final group = '$k:${sha256.convert(utf8.encode(method))}';
      groups.putIfAbsent(group, () => []).add({
        'ruleId': id,
        'fingerprint': k,
        'ruleVersion': v,
        'policyDigest': hash,
        'snapshot': snap,
        'confirmed': true,
      });
    }
    for (final e in outcomes.entries)
      insist(e.value['findingCount'] == (counts[e.key] ?? 0));
  }
  insist(snapshots.contains(s.digest));
  return [
    for (final e in groups.values)
      if (e.length >= 2 && e.any((x) => x['snapshot'] == s.digest))
        {
          'fingerprint': e.first['fingerprint'],
          'ruleId': e.first['ruleId'],
          'audits': e,
        },
  ];
}
