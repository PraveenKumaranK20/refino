import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:xml/xml.dart';

import '../discovery.dart';

Never badEvidence() =>
    throw const FormatException('Unsupported or inconsistent evidence.');
void insist(bool ok) {
  if (!ok) badEvidence();
}

String str(Map<String, dynamic> m, String key) {
  final v = m[key];
  if (v is! String || v.isEmpty || v.length > 4096) badEvidence();
  return v;
}

int integer(dynamic v, {int min = 0}) {
  if (v is! int || v < min) badEvidence();
  return v;
}

num number(dynamic v, {num min = 0, num max = 1e15}) {
  if (v is! num || !v.isFinite || v < min || v > max) badEvidence();
  return v;
}

List<dynamic> array(dynamic v, {int min = 0, int max = 20000}) {
  if (v is! List || v.length < min || v.length > max) badEvidence();
  return v;
}

Map<String, dynamic> object(dynamic v) {
  if (v is! Map) badEvidence();
  return mapOf(v);
}

String utcNow() => DateTime.now().toUtc().toIso8601String();
bool recent(String value, {DateTime? now}) {
  final time = DateTime.tryParse(value),
      clock = (now ?? DateTime.now()).toUtc();
  return time != null &&
      (value.endsWith('Z') || RegExp(r'[+-]\d\d:\d\d$').hasMatch(value)) &&
      !time.isAfter(clock.add(const Duration(minutes: 5))) &&
      !time.isBefore(clock.subtract(const Duration(days: 7)));
}

/// LCOV DA entries are deduplicated across records. Only paths from the
/// captured Dart snapshot and the explicit scope can contribute.
Map<String, int> lcovCounts(String text, Snapshot s, String scope) {
  insist(scope == 'lib' || scope == 'bin' || scope == 'test');
  final lines = <String, Map<int, int>>{};
  String? source;
  var active = false, records = 0, entries = 0;
  final lineCounts = {
    for (final u in s.units) u.path: u.text.split('\n').length,
  };
  for (final raw in const LineSplitter().convert(text)) {
    if (raw.startsWith('SF:')) {
      insist(!active);
      active = true;
      source = null;
      final name = raw.substring(3);
      if (name.isEmpty) badEvidence();
      if (name.startsWith('package:') || name.contains('\u0000')) badEvidence();
      final path = p.isAbsolute(name)
          ? p.normalize(name)
          : p.normalize(p.join(s.root, name));
      if (p.isWithin(s.root, path)) {
        final rel = slash(p.relative(path, from: s.root));
        if (rel.startsWith('$scope/') && lineCounts.containsKey(rel))
          source = rel;
        else if (rel.startsWith('$scope/'))
          badEvidence();
      }
    } else if (raw.startsWith('DA:')) {
      insist(active);
      if (source == null) continue;
      final fields = raw.substring(3).split(',');
      insist(fields.length == 2 || fields.length == 3);
      final line = int.tryParse(fields[0]), hits = int.tryParse(fields[1]);
      insist(
        line != null &&
            line > 0 &&
            line <= lineCounts[source]! &&
            hits != null &&
            hits >= 0,
      );
      final table = lines.putIfAbsent(source, () => {});
      final n = line!, h = hits!;
      if (!table.containsKey(n)) {
        entries++;
        insist(entries <= 2000000);
      }
      table[n] = (table[n] ?? 0) > h ? table[n]! : h;
    } else if (raw == 'end_of_record') {
      insist(active);
      active = false;
      source = null;
      records++;
    }
  }
  insist(!active && records > 0 && entries > 0);
  return {
    'instrumentedLines': entries,
    'coveredLines': lines.values.fold<int>(
      0,
      (sum, m) => sum + m.values.where((n) => n > 0).length,
    ),
  };
}

/// Dart test JSON reporter: ignore successful hidden virtual tests and skipped
/// cases; account for late error events and refuse unfinished or inconsistent runs.
Map<String, int> testCounts(String text) {
  final started = <int>{},
      finished = <int, Map<String, dynamic>>{},
      lateErrors = <int>{};
  bool? success;
  var header = false, events = 0;
  for (final line in const LineSplitter().convert(text)) {
    if (line.trim().isEmpty) continue;
    insist(success == null);
    final m = object(jsonDecode(line));
    events++;
    insist(events <= 200000);
    final type = str(m, 'type');
    if (!header) {
      insist(
        type == 'start' &&
            RegExp(r'^0\.1\.\d+$').hasMatch(str(m, 'protocolVersion')),
      );
      header = true;
      continue;
    }
    if (type == 'testStart') {
      final id = integer(object(m['test'])['id']);
      insist(started.add(id));
    }
    if (type == 'testDone') {
      final id = integer(m['testID']);
      insist(
        started.contains(id) &&
            !finished.containsKey(id) &&
            m['hidden'] is bool &&
            m['skipped'] is bool &&
            {'success', 'failure', 'error'}.contains(m['result']),
      );
      finished[id] = m;
    }
    if (type == 'error') {
      final id = integer(m['testID']);
      insist(started.contains(id));
      if (finished.containsKey(id)) lateErrors.add(id);
    }
    if (type == 'done') {
      insist(m['success'] is bool);
      success = m['success'] as bool;
    }
  }
  insist(header && success != null && started.length == finished.length);
  var run = 0, fail = 0;
  for (final e in finished.entries) {
    final m = e.value,
        late = lateErrors.contains(e.key),
        failed = late || m['result'] != 'success';
    if (!failed && (m['hidden'] == true || m['skipped'] == true)) continue;
    run++;
    if (failed) fail++;
  }
  insist(run > 0 && success == (fail == 0));
  return {'executedTests': run, 'failedTests': fail};
}

/// Flutter TimelineSummary exports frame durations in microseconds.
Map<String, List<double>> frameTimes(Map<String, dynamic> json) {
  List<double> convert(String key) =>
      array(json[key], min: 2).map((x) => number(x).toDouble() / 1000).toList();
  final ui = convert('frame_build_times'),
      raster = convert('frame_rasterizer_times');
  return {'uiMs': ui, 'rasterMs': raster};
}

List<Map<String, dynamic>> normalizeReleases(
  Map<String, dynamic> json,
  String package,
) {
  insist(json['name'] == package);
  final versions = <Map<String, dynamic>>[];
  for (final raw in array(json['versions'], min: 1)) {
    final m = object(raw), spec = object(m['pubspec']);
    final ver = str(m, 'version');
    insist(spec['name'] == package && spec['version'] == ver);
    Version.parse(ver);
    final sdk = mapOf(spec['environment'])['sdk'];
    if (sdk is! String) continue;
    try {
      VersionConstraint.parse(sdk);
    } catch (_) {
      continue;
    }
    final retracted = m['retracted'];
    insist(retracted == null || retracted is bool);
    versions.add({
      'version': ver,
      'retracted': retracted == true,
      'sdkConstraint': sdk,
    });
  }
  insist(versions.isNotEmpty);
  return versions;
}

/// Exact-version query semantics. Do not invent introduced/fixed ranges.
List<Map<String, dynamic>> normalizeOsv(
  Map<String, dynamic> json,
  String package,
  String version,
  String stamp,
) {
  insist(
    json.keys.every({'vulns', 'next_page_token'}.contains) &&
        (json['next_page_token'] == null || json['next_page_token'] == ''),
  );
  Version.parse(version);
  final vulns = array(json['vulns'] ?? [], max: 1000),
      results = <Map<String, dynamic>>[];
  for (final raw in vulns) {
    final m = object(raw);
    if (m['withdrawn'] != null) continue;
    final id = str(m, 'id');
    insist(RegExp(r'^[A-Za-z0-9_.:-]{1,100}$').hasMatch(id));
    final affected = array(m['affected'], min: 1);
    insist(
      affected.any((a) {
        final pkg = mapOf(mapOf(a)['package']);
        return pkg['ecosystem'] == 'Pub' && pkg['name'] == package;
      }),
    );
    results.add({
      'package': package,
      'observedAt': stamp,
      'ecosystem': 'pub',
      'advisoryId': id,
      'affectedRange': version,
      'active': true,
      'exactVersionQuery': true,
      'provenance': 'OSV exact-version response (not a full affected range)',
    });
  }
  if (results.isEmpty)
    results.add({
      'package': package,
      'observedAt': stamp,
      'ecosystem': 'pub',
      'queriedVersion': version,
      'queryNoMatch': true,
      'provenance':
          'OSV exact-version response; no active matching advisory returned',
    });
  return results;
}

int androidMinSdk(String text) {
  final root = XmlDocument.parse(text).rootElement;
  insist(root.name.local == 'manifest');
  final nodes = root.childElements
      .where((x) => x.name.local == 'uses-sdk')
      .toList();
  insist(nodes.length == 1);
  final value = nodes.single.getAttribute(
    'minSdkVersion',
    namespaceUri: 'http://schemas.android.com/apk/res/android',
  );
  final v = int.tryParse(value ?? '');
  insist(v != null && v > 0);
  return v!;
}

String iosMinimum(String text) {
  final root = XmlDocument.parse(text).rootElement;
  insist(root.name.local == 'plist');
  final dicts = root.childElements
      .where((x) => x.name.local == 'dict')
      .toList();
  insist(dicts.length == 1);
  final nodes = dicts.single.childElements.toList();
  final matches = <String>[];
  for (var i = 0; i + 1 < nodes.length; i += 2) {
    insist(nodes[i].name.local == 'key');
    if (nodes[i].innerText == 'MinimumOSVersion') {
      insist(nodes[i + 1].name.local == 'string');
      matches.add(nodes[i + 1].innerText);
    }
  }
  insist(
    nodes.length.isEven &&
        matches.length == 1 &&
        RegExp(r'^\d+(\.\d+){0,2}$').hasMatch(matches.single),
  );
  return matches.single;
}

/// A single VM-service CpuSamples response, not a DevTools session export.
/// Count inclusive samples once per distinct function index in each stack.
List<Map<String, dynamic>> cpuSamples(
  Map<String, dynamic> data,
  String metric,
) {
  insist(
    data['type'] == 'CpuSamples' && {'inclusive', 'exclusive'}.contains(metric),
  );
  final functions = array(data['functions'], min: 1),
      samples = array(data['samples'], min: 1, max: 200000);
  insist(integer(data['sampleCount'], min: 1) == samples.length);
  final duration = integer(data['timeExtentMicros'], min: 1000) / 1000000;
  // Exclusive ticks are defined in the VM protocol; use the producer's counts.
  // Inclusive counts are derived from stacks to avoid recursion double counting.
  final counts = List<int>.filled(functions.length, 0);
  var frames = 0;
  for (final raw in samples) {
    final stack = array(object(raw)['stack'], min: 1, max: 2048);
    final seen = <int>{};
    for (final value in stack) {
      final index = integer(value);
      insist(index < functions.length);
      seen.add(index);
      frames++;
      insist(frames <= 4000000);
    }
    for (final index in seen) {
      counts[index]++;
    }
  }
  final result = <Map<String, dynamic>>[];
  for (var i = 0; i < functions.length; i++) {
    final fn = object(functions[i]);
    final count = metric == 'inclusive'
        ? counts[i]
        : integer(fn['exclusiveTicks']);
    insist(count <= samples.length);
    if (count == 0) continue;
    // No arbitrary symbol name or resolved URL is copied into the report.
    result.add({
      'symbol': 'function-index-$i',
      'totalSamples': samples.length,
      'symbolSamples': count,
      'durationSeconds': duration,
      'metric': metric,
    });
  }
  if (metric == 'exclusive')
    insist(
      result.fold<int>(0, (sum, r) => sum + (r['symbolSamples'] as int)) ==
          samples.length,
    );
  result.sort(
    (a, b) => (b['symbolSamples'] as int).compareTo(a['symbolSamples'] as int),
  );
  insist(result.isNotEmpty);
  return result;
}

/// Only version-matched, explicitly identified Pub components with a single
/// SPDX expression or ID. No guessing the relationship among multiple licenses.
List<Map<String, dynamic>> cyclonedxLicenses(
  Map<String, dynamic> bom,
  Map<String, Map<String, dynamic>> lock,
) {
  insist(
    bom['bomFormat'] == 'CycloneDX' &&
        {'1.4', '1.5', '1.6', '1.7'}.contains(bom['specVersion']),
  );
  final records = <Map<String, dynamic>>[];
  final seen = <String, String>{};
  final conflict = <String>{};
  for (final raw in array(bom['components'], max: 20000)) {
    final m = object(raw), name = m['name'], version = m['version'];
    if (name is! String ||
        version is! String ||
        lock[name]?['version'] != version ||
        !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name))
      continue;
    if (m['purl'] != 'pkg:pub/$name@$version') continue;
    final licenses = m['licenses'];
    if (licenses is! List || licenses.length != 1) continue;
    final license = mapOf(licenses.single),
        value = license['expression'] ?? mapOf(license['license'])['id'];
    if (value is! String || value.isEmpty || value.length > 512) continue;
    if (seen.containsKey(name) && seen[name] != value) conflict.add(name);
    seen[name] = value;
  }
  for (final e in seen.entries) {
    if (!conflict.contains(e.key))
      records.add({
        'package': e.key,
        'version': lock[e.key]!['version'],
        'licenseExpression': e.value,
      });
  }
  insist(records.isNotEmpty);
  return records;
}

List<String> trackedRefinoPaths(String text) {
  insist(text.isEmpty || text.endsWith('\u0000'));
  final paths = text.split('\u0000');
  insist(paths.length <= 200001);
  final result = <String>{};
  for (final path in paths) {
    if (path.isEmpty) continue;
    insist(!p.isAbsolute(path) && !path.split('/').contains('..'));
    if (path.startsWith('Refino/reports/') ||
        path.startsWith('Refino/history/') ||
        path.startsWith('Refino/cache/')) {
      insist(path.length <= 4096);
      result.add(path);
    }
  }
  insist(result.length <= 20000);
  return result.toList()..sort();
}

/// MemoryUsage heapUsage is a post-GC heap-usage proxy, not object retention
/// proof. The capture workflow must attest comparable workload and observed GC.
List<num> heapCheckpoints(dynamic raw) {
  final items = array(raw, min: 3, max: 1000);
  final values = <num>[];
  for (final x in items) {
    final m = object(x);
    insist(m['type'] == 'MemoryUsage');
    final used = integer(m['heapUsage']), capacity = integer(m['heapCapacity']);
    insist(used <= capacity);
    values.add(used);
  }
  return values;
}
