import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../discovery.dart';
import '../engines.dart' show lockedPackages;
import 'normalizers.dart';
import 'additional_normalizers.dart';
import '../engines.dart' show extendedEvidenceIds;

const collectedRuleIds = {
  'E01-02',
  'E04-01',
  'E04-02',
  'E05-01',
  'E06-01',
  'E08-02',
  'E09-02',
  'F07-02',
  'P03-02',
  'P05-02',
  'P06-01',
  'P06-02',
  'E05-02',
  'P01-01',
  'P02-02',
  'P08-02',
  'D07-01',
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
const _maxArtifact = 16 * 1024 * 1024;
const _maxBinary = 1024 * 1024 * 1024;

class EvidenceCollection {
  final Map<String, List<Map<String, dynamic>>> records = {};
  final List<Map<String, dynamic>> events = [];
  final Map<String, String> _hashes = {}, _roots = {};
  final bool networkEnabled;
  bool hasErrors = false;
  int omittedEvents = 0;
  EvidenceCollection({this.networkEnabled = false});
  void record(String id, Map<String, dynamic> record) {
    final list = records.putIfAbsent(id, () => []);
    if (list.length < 1000)
      list.add(record);
    else
      note('record-limit', 'partial', 'Rule record cap reached.', rules: [id]);
  }

  void note(
    String collector,
    String status,
    String detail, {
    Iterable<String> rules = const [],
    String? package,
    String? hash,
    String? observedAt,
    String? dependencyHash,
  }) {
    if (status == 'error') hasErrors = true;
    if (events.length < 500) {
      events.add({
        'collector': collector,
        'status': status,
        'detail': detail,
        'rules': rules.toList()..sort(),
        if (package != null) 'package': package,
        if (hash != null) 'sha256': hash,
        if (observedAt != null) 'observedAt': observedAt,
        if (dependencyHash != null) 'dependencySha256': dependencyHash,
      });
    } else {
      omittedEvents++;
    }
  }

  Map<String, dynamic> summary() => {
    'networkEnabled': networkEnabled,
    'collectorRuleIds': collectedRuleIds.toList()..sort(),
    'recordCounts': {for (final e in records.entries) e.key: e.value.length},
    'events': events,
    'omittedEvents': omittedEvents,
    'hasErrors': hasErrors,
    'measurements': _measurements(),
    'note': 'Collected evidence remains bounded; producer attestations are not authenticated. Missing records are not passes. Ledger capped at 500 events and observation display at 2000 rows; record counts remain visible.',
  };
  // Derived numeric observations only. Policy eligibility is assessed separately.
  List<Map<String, dynamic>> _measurements() {
    final result = <Map<String, dynamic>>[];
    for (final e in records.entries) {
      for (final r in e.value) {
        if (result.length >= 2000) return result;
        final data = <String, dynamic>{};
        for (final key in [
          'instrumentedLines',
          'coveredLines',
          'executedTests',
          'failedTests',
          'totalSamples',
          'symbolSamples',
          'durationSeconds',
          'energy',
          'hitWidth',
          'hitHeight',
          'viewportWidth',
          'viewportHeight',
          'textScale',
          'bytes',
          'refreshHz',
          'appMinSdk',
          'dependencyMinSdk',
        ]) {
          final v = r[key];
          if (v is num && v.isFinite) data[key] = v;
        }
        for (final key in [
          'appDeploymentTarget',
          'dependencyDeploymentTarget',
          'resolvedVersion',
        ]) {
          final v = r[key];
          if (v is String && RegExp(r'^\d+(?:\.\d+){0,2}$').hasMatch(v))
            data[key] = v;
        }
        for (final key in ['uiMs', 'rasterMs', 'retainedBytes']) {
          final raw = r[key];
          if (raw is List &&
              raw.isNotEmpty &&
              raw.every((x) => x is num && x.isFinite)) {
            final values = raw.cast<num>();
            final sorted = values.toList()..sort();
            data[key] = {
              'count': values.length,
              'min': sorted.first,
              'max': sorted.last,
              'mean': values.reduce((a, b) => a + b) / values.length,
              'first': values.first,
              'last': values.last,
            };
          }
        }
        if (r['releases'] is List)
          data['registryVersionsConsidered'] = (r['releases'] as List).length;
        if (r['queryNoMatch'] == true) data['noActiveAdvisoryReturned'] = true;
        if (r['exactVersionQuery'] == true)
          data['exactVersionAdvisoryMatch'] = true;
        if (r['trackedPaths'] is List)
          data['trackedReportPaths'] = (r['trackedPaths'] as List).length;
        if (r['heapUsageProxy'] == true) data['heapUsageProxy'] = true;
        if (data.isNotEmpty) {
          final pkg = r['package'], symbol = r['symbol'];
          result.add({
            'ruleId': e.key,
            if (pkg is String && _name(pkg)) 'package': pkg,
            if (symbol is String &&
                RegExp(r'^function-index-\d+$').hasMatch(symbol))
              'symbol': symbol,
            'observations': data,
          });
        }
      }
    }
    return result;
  }

  // Recheck inputs consumed by the collectors, including excluded artifacts.
  bool unchanged() {
    try {
      for (final e in _hashes.entries) {
        if (!_regularUnder(_roots[e.key]!, e.key)) return false;
        final f = File(e.key);
        if (f.lengthSync() > _maxBinary || hashSync(f) != e.value) return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Deterministic digest of all consumed evidence inputs for snapshot-safe caching.
  String evidenceDigest() {
    final keys = _hashes.keys.toList()..sort();
    return sha256
        .convert(
          utf8.encode(
            jsonEncode({
              'networkEnabled': networkEnabled,
              'hashes': [for (final k in keys) '$k:${_hashes[k]}'],
              'recordCounts': {
                for (final k in (records.keys.toList()..sort()))
                  k: records[k]!.length,
              },
            }),
          ),
        )
        .toString();
  }
}

String hashSync(File f) {
  final expected = f.lengthSync();
  insist(expected <= _maxBinary);
  var count = 0;
  final input = f.openSync();
  final sink = _DigestSink();
  final converter = sha256.startChunkedConversion(sink);
  try {
    while (true) {
      final b = input.readSync(65536);
      if (b.isEmpty) break;
      count += b.length;
      insist(count <= expected);
      converter.add(b);
    }
    insist(count == expected);
    converter.close();
    return sink.result.toString();
  } finally {
    input.closeSync();
  }
}

class _DigestSink implements Sink<Digest> {
  late Digest result;
  @override
  void add(Digest data) {
    result = data;
  }

  @override
  void close() {}
}

String _hash(List<int> bytes) => sha256.convert(bytes).toString();
bool _name(String n) => RegExp(r'^[a-z][a-z0-9_]{0,127}$').hasMatch(n);
bool _hosted(Map<String, dynamic> lock) {
  final desc = mapOf(lock['description']);
  return lock['source'] == 'hosted' &&
      {'https://pub.dev', 'https://pub.dartlang.org'}.contains(desc['url']);
}

String? _cache() {
  final env = Platform.environment;
  final configured = env['PUB_CACHE'];
  if (configured != null && configured.isNotEmpty)
    return p.absolute(configured);
  final home = Platform.isWindows ? env['LOCALAPPDATA'] : env['HOME'];
  return home == null
      ? null
      : p.join(home, Platform.isWindows ? 'Pub/Cache' : '.pub-cache');
}

bool _regularUnder(String base, String file) {
  try {
    if (!p.isWithin(base, file) ||
        FileSystemEntity.typeSync(base, followLinks: false) !=
            FileSystemEntityType.directory)
      return false;
    var current = base;
    final pieces = p.split(p.relative(file, from: base));
    for (var i = 0; i < pieces.length; i++) {
      current = p.join(current, pieces[i]);
      final type = FileSystemEntity.typeSync(current, followLinks: false);
      if (type !=
          (i == pieces.length - 1
              ? FileSystemEntityType.file
              : FileSystemEntityType.directory))
        return false;
    }
    return p.isWithin(
      Directory(base).resolveSymbolicLinksSync(),
      File(file).resolveSymbolicLinksSync(),
    );
  } catch (_) {
    return false;
  }
}

Future<EvidenceCollection> collectEvidence(
  Snapshot s,
  Set<String> selected, {
  bool allowNetwork = false,
  bool useSystemProxy = false,
}) async {
  final c = EvidenceCollection(networkEnabled: allowNetwork);
  if (!selected.any(extendedCollectorRule)) return c;
  Map<String, Map<String, dynamic>> lock = {};
  try {
    lock = lockedPackages(s);
  } catch (_) {
    c.note('lockfile', 'error', 'Lockfile cannot be parsed.');
  }
  if (selected.contains('E01-02') || selected.contains('E06-01'))
    _packageCache(s, selected, lock, c);
  await _artifacts(s, selected, lock, c);
  if (selected.any({'E04-01', 'E04-02', 'E05-01'}.contains)) {
    if (allowNetwork) {
      await _registry(s, selected, lock, c, useSystemProxy: useSystemProxy);
    } else {
      c.note(
        'public-registry',
        'skipped',
        'No network permission. Use --allow-network to query public hosted packages.',
        rules: selected.intersection({'E04-01', 'E04-02', 'E05-01'}),
      );
    }
  }
  return c;
}

bool extendedCollectorRule(String id) => collectedRuleIds.contains(id);
void _packageCache(
  Snapshot s,
  Set<String> selected,
  Map<String, Map<String, dynamic>> lock,
  EvidenceCollection c,
) {
  final raw = s.files['.dart_tool/package_config.json'];
  if (raw == null) {
    c.note('package-cache', 'skipped', 'Local package configuration absent.');
    return;
  }
  final cache = _cache(), rules = selected.intersection({'E01-02', 'E06-01'});
  var accepted = 0, omitted = 0;
  try {
    final cfg = object(jsonDecode(raw));
    insist(cfg['configVersion'] == 2);
    final entries = array(cfg['packages'], max: 20000);
    final seen = <String>{};
    for (final value in entries) {
      final item = object(value), name = item['name'];
      if (name is! String ||
          !_name(name) ||
          !lock.containsKey(name) ||
          !seen.add(name))
        continue;
      if (seen.length > 500) {
        omitted++;
        continue;
      }
      try {
        final uri = Uri.file(
          p.join(s.root, '.dart_tool', 'package_config.json'),
          windows: Platform.isWindows,
        ).resolve(str(item, 'rootUri'));
        insist(
          uri.scheme == 'file' &&
              uri.host.isEmpty &&
              uri.query.isEmpty &&
              uri.fragment.isEmpty,
        );
        final root = p.normalize(uri.toFilePath(windows: Platform.isWindows)),
            file = p.join(root, 'pubspec.yaml');
        insist(
          _regularUnder(s.root, file) ||
              (cache != null &&
                  _hosted(lock[name]!) &&
                  _regularUnder(cache, file)),
        );
        final f = File(file);
        insist(f.lengthSync() <= 512 * 1024);
        final bytes = f.readAsBytesSync();
        insist(bytes.length <= 512 * 1024);
        final spec = object(loadYaml(utf8.decode(bytes)));
        insist(spec['name'] == name);
        final version = str(spec, 'version');
        Version.parse(version);
        c._hashes[file] = _hash(bytes);
        c._roots[file] = _regularUnder(s.root, file) ? s.root : cache!;
        accepted++;
        if (selected.contains('E01-02'))
          c.record('E01-02', {
            'package': name,
            'resolvedVersion': version,
            'identityVerified': true,
            'provenance': 'Local package_config root and matching manifest identity; not package authenticity',
          });
        final platforms = mapOf(
          mapOf(mapOf(spec['flutter'])['plugin'])['platforms'],
        );
        if (selected.contains('E06-01') &&
            s.deps.containsKey(name) &&
            platforms.isNotEmpty &&
            version == lock[name]!['version']) {
          final direct = <String>[];
          var complete = true;
          for (final e in platforms.entries) {
            final m = mapOf(e.value);
            if (!{
                  'android',
                  'ios',
                  'web',
                  'linux',
                  'macos',
                  'windows',
                }.contains(e.key) ||
                m['default_package'] != null ||
                !['pluginClass', 'dartPluginClass', 'ffiPlugin'].any(
                  (k) =>
                      m[k] is String && m[k].toString().isNotEmpty ||
                      k == 'ffiPlugin' && m[k] == true,
                )) {
              complete = false;
              break;
            }
            direct.add(e.key);
          }
          if (complete)
            c.record('E06-01', {
              'package': name,
              'metadataComplete': true,
              'implementedPlatforms': direct,
              'fallbackPlatforms': <String>[],
              'provenance': 'Direct plugin declarations in version-matched local manifest; federated plugins abstained',
            });
        }
      } catch (_) {
        omitted++;
      }
    }
    c.note(
      'package-cache',
      omitted == 0 ? 'collected' : 'partial',
      '$accepted matching local manifests read; $omitted omitted. External arbitrary package roots and unresolved federated plugins are not followed.',
      rules: rules,
      observedAt: utcNow(),
    );
  } catch (_) {
    c.note(
      'package-cache',
      'error',
      'Unsupported or malformed package configuration.',
      rules: rules,
    );
  }
}

Future<Map<String, dynamic>> _request(
  HttpClient client,
  Uri uri, {
  Map<String, dynamic>? payload,
}) async {
  final req = payload == null
      ? await client.getUrl(uri)
      : await client.postUrl(uri);
  req.followRedirects = false;
  req.headers.set(HttpHeaders.acceptHeader, 'application/json');
  if (payload != null) {
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(payload));
  }
  final res = await req.close();
  insist(res.statusCode == 200);
  final bytes = <int>[];
  await for (final chunk in res.timeout(const Duration(seconds: 5))) {
    insist(bytes.length + chunk.length <= 8 * 1024 * 1024);
    bytes.addAll(chunk);
  }
  return object(jsonDecode(utf8.decode(bytes)));
}

Future<void> _registry(
  Snapshot s,
  Set<String> selected,
  Map<String, Map<String, dynamic>> lock,
  EvidenceCollection c, {
  bool useSystemProxy = false,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  if (!useSystemProxy) {
    client.findProxy = (_) => 'DIRECT';
  }
  final clock = Stopwatch()..start();
  var queries = 0;
  final names = lock.keys.where((n) => _name(n) && _hosted(lock[n]!)).toList()
    ..sort((a, b) {
      final order = (s.deps.containsKey(a) ? 0 : 1).compareTo(
        s.deps.containsKey(b) ? 0 : 1,
      );
      return order == 0 ? a.compareTo(b) : order;
    });
  Future<Map<String, dynamic>> fetch(Uri uri, {Map<String, dynamic>? body}) {
    final remaining = 30000 - clock.elapsedMilliseconds;
    insist(remaining > 0 && queries < 60);
    queries++;
    return _request(
      client,
      uri,
      payload: body,
    ).timeout(Duration(milliseconds: remaining < 6000 ? remaining : 6000));
  }

  try {
    for (final name in names) {
      if (clock.elapsedMilliseconds >= 30000 || queries >= 60) {
        c.note(
          'public-registry',
          'partial',
          'Time/request budget reached; remaining packages not queried.',
        );
        break;
      }
      final stamp = utcNow();
      final ids = selected.intersection({'E04-01', 'E04-02'});
      if (ids.isNotEmpty && s.deps[name] is String) {
        try {
          final data = await fetch(Uri.https('pub.dev', '/api/packages/$name'));
          final releases = normalizeReleases(data, name);
          for (final id in ids)
            c.record(id, {
              'package': name,
              'observedAt': stamp,
              'releases': releases,
              'provenance':
                  'pub.dev version listing; host Dart constraint only',
            });
          c.note(
            'pub.dev',
            'collected',
            'Version metadata fetched; dependency solving not performed.',
            package: name,
            rules: ids,
            observedAt: stamp,
          );
        } catch (_) {
          c.note(
            'pub.dev',
            'error',
            'Request failed, timed out or unsupported response.',
            package: name,
            rules: ids,
            observedAt: stamp,
          );
        }
      }
      if (selected.contains('E05-01')) {
        try {
          final v = str(lock[name]!, 'version');
          Version.parse(v);
          final data = await fetch(
            Uri.https('api.osv.dev', '/v1/query'),
            body: {
              'package': {'name': name, 'ecosystem': 'Pub'},
              'version': v,
            },
          );
          final records = normalizeOsv(data, name, v, stamp);
          for (final r in records) c.record('E05-01', r);
          c.note(
            'OSV',
            'collected',
            'Exact-version advisory query returned; not proof of security.',
            package: name,
            rules: ['E05-01'],
            observedAt: stamp,
          );
        } catch (_) {
          c.note(
            'OSV',
            'error',
            'Request failed, timed out or unsupported/paginated response.',
            package: name,
            rules: ['E05-01'],
            observedAt: stamp,
          );
        }
      }
    }
    if (names.isEmpty)
      c.note(
        'public-registry',
        'skipped',
        'No public pub.dev hosted lock entries eligible.',
      );
  } finally {
    client.close(force: true);
  }
}

const artifactRules = <String, Set<String>>{
  'lcov': {'P06-01'},
  'dart-test-json': {'P06-02'},
  'flutter-timeline-summary': {'F07-02', 'P03-02', 'D07-01'},
  'release-artifact': {'P05-02'},
  'android-min-sdk': {'E08-02'},
  'ios-minimum-os': {'E09-02'},
  'vm-cpu-samples': {'P01-01'},
  'vm-heap-checkpoints': {'P02-02'},
  'cyclonedx-json': {'E05-02'},
  'git-tracked-z': {'P08-02'},
  'flutter-sdk-version': {'D07-02'},
  'vm-disposed-retaining-paths': {'D08-01'},
  'resolved-deprecations': {'F01-02'},
  'scenario-test-json': {
    'F05-02',
    'Q03-02',
    'Q04-02',
    'Q05-02',
    'Q09-02',
    'P09-01',
  },
  'renderer-trace-descriptor': {'F07-01'},
  'hit-region-bounds': {'F08-02'},
  'multi-package-contexts': {'E03-02'},
  'rendered-color-samples': {'Q02-02'},
  'migration-registrations': {'Q07-02'},
  'power-samples-csv': {'P04-02'},
  'apk-signing-log': {'P07-01'},
  'effective-release-config': {'P07-02'},
  'audit-report-series': {'P10-01'},
};
Future<void> _artifacts(
  Snapshot s,
  Set<String> selected,
  Map<String, Map<String, dynamic>> lock,
  EvidenceCollection c,
) async {
  if (!selected.contains('P09-02') &&
      !artifactRules.values.any((ids) => ids.any(selected.contains)))
    return;
  final base = p.join(s.root, 'Refino', 'evidence'),
      manifest = p.join(base, 'manifest.json');
  if (FileSystemEntity.typeSync(manifest, followLinks: false) ==
      FileSystemEntityType.notFound) {
    c.note(
      'artifact-manifest',
      'skipped',
      'No Refino/evidence/manifest.json. No test, build or profiler execution started.',
    );
    return;
  }
  try {
    insist(_regularUnder(s.root, manifest));
    final f = File(manifest);
    insist(f.lengthSync() <= 512 * 1024);
    final bytes = f.readAsBytesSync();
    final m = object(jsonDecode(utf8.decode(bytes)));
    insist(
      m['schemaVersion'] == 1 &&
          m['project'] == s.name &&
          m['snapshot'] == s.digest &&
          recent(str(m, 'observedAt')),
    );
    c._hashes[manifest] = _hash(bytes);
    c._roots[manifest] = s.root;
    final items = array(m['artifacts'], max: 100);
    var totalBytes = 0;
    final validatedKinds = <String>{};
    final scenarioPasses = <String, Set<String>>{};
    var rejected = 0;
    for (final raw in items) {
      String kind = 'unknown';
      Set<String> ids = {};
      try {
        final item = object(raw);
        kind = str(item, 'kind');
        ids = (artifactRules[kind] ?? const <String>{}).intersection(selected);
        if (!artifactRules.containsKey(kind)) {
          c.note('artifact', 'error', 'Unknown artifact format.');
          rejected++;
          continue;
        }
        if (ids.isEmpty && !selected.contains('P09-02')) continue;
        insist(recent(str(item, 'observedAt')));
        final metadata = object(item['metadata']);
        final provenance =
            'Local $kind artifact; SHA-256 checked, capture context user-attested';
        Future<File> checked(
          String pathKey,
          String hashKey, {
          bool binary = false,
        }) async {
          final rel = str(item, pathKey), expected = str(item, hashKey);
          insist(
            RegExp(r'^[a-f0-9]{64}$').hasMatch(expected) &&
                !p.isAbsolute(rel) &&
                !rel.contains('\\') &&
                !rel.contains(':') &&
                !rel.contains('\u0000') &&
                !rel.split('/').any((x) => x == '.' || x == '..' || x.isEmpty),
          );
          final file = p.join(base, rel);
          insist(file != manifest && _regularUnder(s.root, file));
          final a = File(file);
          final size = a.lengthSync();
          insist(
            (size > 0 || kind == 'git-tracked-z') &&
                size <= (binary ? _maxBinary : _maxArtifact),
          );
          totalBytes += size;
          insist(totalBytes <= _maxBinary);
          final hash = await sha256.bind(a.openRead(0, size)).first;
          insist(
            hash.toString() == expected &&
                a.lengthSync() == size &&
                (c._hashes[file] == null || c._hashes[file] == expected),
          );
          c._hashes[file] = expected;
          c._roots[file] = s.root;
          return a;
        }

        final file = await checked(
          'path',
          'sha256',
          binary: kind == 'release-artifact',
        );
        Future<String> text(File file) async {
          final bytes = await file.readAsBytes();
          insist(
            bytes.length <= _maxArtifact &&
                _hash(bytes) == c._hashes[file.path],
          );
          return utf8.decode(bytes);
        }

        Map<String, dynamic> scenario() => {
          'scenario': str(metadata, 'scenario'),
          'target': str(metadata, 'target'),
        };
        Map<String, dynamic> profile() => {
          ...scenario(),
          'mode': str(metadata, 'mode'),
        };
        final pending = <String, List<Map<String, dynamic>>>{};
        void add(String id, Map<String, dynamic> data) {
          if (ids.contains(id) || selected.contains('P09-02'))
            pending.putIfAbsent(id, () => []).add({
              ...data,
              'provenance': provenance,
            });
        }

        Map<String, dynamic> jsonObject(String raw) => object(jsonDecode(raw));
        switch (kind) {
          case 'lcov':
            {
              final scope = str(metadata, 'coverageScope');
              add('P06-01', {
                ...scenario(),
                'coverageScope': scope,
                ...lcovCounts(await text(file), s, scope),
              });
              break;
            }
          case 'dart-test-json':
            {
              add('P06-02', {
                'suite': str(metadata, 'suite'),
                ...testCounts(await text(file)),
              });
              break;
            }
          case 'flutter-timeline-summary':
            {
              final times = frameTimes(object(jsonDecode(await text(file))));
              final context = profile();
              insist({'debug', 'profile', 'release'}.contains(context['mode']));
              if (metadata['productionBenchmark'] is bool)
                add('D07-01', {
                  ...context,
                  'productionBenchmark': metadata['productionBenchmark'],
                });
              if (context['mode'] != 'debug') {
                final fields = {
                  ...context,
                  'refreshHz': number(metadata['refreshHz'], min: 1, max: 1000),
                };
                add('F07-02', {...fields, 'rasterMs': times['rasterMs']});
                add('P03-02', {...fields, 'uiMs': times['uiMs']});
              }
              break;
            }
          case 'release-artifact':
            {
              final data = profile(),
                  artifactKind = str(metadata, 'artifactKind');
              insist(
                data['mode'] == 'release' &&
                    {'apk', 'aab', 'ipa'}.contains(artifactKind) &&
                    p.extension(file.path).toLowerCase() == '.$artifactKind' &&
                    (data['target'] == 'android' && artifactKind != 'ipa' ||
                        data['target'] == 'ios' && artifactKind == 'ipa'),
              );
              add('P05-02', {
                ...data,
                'abi': str(metadata, 'abi'),
                'artifactKind': artifactKind,
                'bytes': file.lengthSync(),
              });
              break;
            }
          case 'android-min-sdk':
            {
              final other = await checked('dependencyPath', 'dependencySha256');
              insist(
                metadata['effectiveConfig'] == true &&
                    metadata['target'] == 'android',
              );
              add('E08-02', {
                ...scenario(),
                'effectiveConfig': true,
                'appMinSdk': androidMinSdk(await text(file)),
                'dependencyMinSdk': androidMinSdk(await text(other)),
              });
              break;
            }
          case 'ios-minimum-os':
            {
              final other = await checked('dependencyPath', 'dependencySha256');
              insist(
                metadata['effectiveConfig'] == true &&
                    metadata['target'] == 'ios',
              );
              add('E09-02', {
                ...scenario(),
                'effectiveConfig': true,
                'appDeploymentTarget': iosMinimum(await text(file)),
                'dependencyDeploymentTarget': iosMinimum(await text(other)),
              });
              break;
            }
          case 'vm-cpu-samples':
            {
              final context = profile();
              insist({'profile', 'release'}.contains(context['mode']));
              final records = cpuSamples(
                object(jsonDecode(await text(file))),
                str(metadata, 'metric'),
              );
              for (final r in records.take(1000))
                add('P01-01', {...context, ...r});
              if (records.length > 1000)
                c.note(
                  kind,
                  'partial',
                  'Only top 1000 sample-share functions retained.',
                  rules: ids,
                );
              break;
            }
          case 'vm-heap-checkpoints':
            {
              final context = profile();
              insist(
                {'profile', 'release'}.contains(context['mode']) &&
                    metadata['comparableWorkload'] == true &&
                    metadata['postCleanup'] == true &&
                    metadata['gcObserved'] == true,
              );
              add('P02-02', {
                ...context,
                'comparableWorkload': true,
                'postCleanup': true,
                'gcObserved': true,
                'retainedBytes': heapCheckpoints(jsonDecode(await text(file))),
                'heapUsageProxy': true,
              });
              break;
            }
          case 'cyclonedx-json':
            {
              for (final r in cyclonedxLicenses(
                object(jsonDecode(await text(file))),
                lock,
              ))
                add('E05-02', r);
              break;
            }

          case 'flutter-sdk-version':
            {
              insist(metadata['artifactBuildSdk'] == true);
              add('D07-02', {
                ...scenario(),
                'artifactSdk': sdkFromFlutterVersion(
                  jsonObject(await text(file)),
                ),
              });
              break;
            }
          case 'vm-disposed-retaining-paths':
            {
              final context = profile();
              insist({'profile', 'release'}.contains(context['mode']));
              final counts = retainedDisposedCounts(
                jsonDecode(await text(file)),
              );
              add('D08-01', {
                ...context,
                'identityMatched': true,
                'cleanupObserved': true,
                'gcObserved': true,
                'retainingPathPresent': true,
                'retainedDisposedStateCounts': counts,
              });
              break;
            }
          case 'resolved-deprecations':
            {
              for (final r in resolvedDeprecations(
                jsonDecode(await text(file)),
                s,
              ))
                add('F01-02', r);
              break;
            }
          case 'scenario-test-json':
            {
              final results = namedTests(await text(file));
              final context = scenario();
              final mapping = object(metadata['scenarios']);
              // Explicit exact test name mapping. No inference from test name substrings.
              for (final entry in mapping.entries) {
                final id = entry.key;
                insist(
                  {
                    'F05-02',
                    'Q03-02',
                    'Q04-02',
                    'Q05-02',
                    'Q09-02',
                    'P09-01',
                  }.contains(id),
                );
                final names = object(entry.value);
                insist(names.isNotEmpty && names.length <= 1000);
                final passing = <String>[];
                for (final pair in names.entries) {
                  final scenarioId = pair.key, name = pair.value;
                  insist(
                    scenarioId.isNotEmpty &&
                        scenarioId.length <= 256 &&
                        name is String &&
                        name.isNotEmpty,
                  );
                  final status = results.status[name];
                  if (id == 'F05-02' &&
                      results.overflowSignatures.containsKey(name))
                    add(id, {
                      ...context,
                      'viewportWidth': number(
                        metadata['viewportWidth'],
                        min: 1,
                      ),
                      'viewportHeight': number(
                        metadata['viewportHeight'],
                        min: 1,
                      ),
                      'diagnostic': results.overflowSignatures[name]!,
                    });
                  if (id == 'Q03-02' || id == 'Q04-02') {
                    if (status == null || status == 'skipped') continue;
                    final assertion = str(
                      metadata,
                      id == 'Q03-02'
                          ? 'responsiveAssertion'
                          : 'accessibilityAssertion',
                    );
                    insist(
                      (id == 'Q03-02'
                              ? {'clipping', 'overflow', 'responsive'}
                              : {'semantics', 'accessibility'})
                          .contains(assertion),
                    );
                    add(id, {
                      ...context,
                      'assertionType': assertion,
                      'status': status,
                      if (id == 'Q03-02')
                        'viewportWidth': number(
                          metadata['viewportWidth'],
                          min: 1,
                        ),
                      if (id == 'Q03-02')
                        'textScale': number(metadata['textScale'], min: .1),
                    });
                  }
                  if (status == 'passed') passing.add(scenarioId);
                }
                if ({'Q05-02', 'Q09-02', 'P09-01'}.contains(id))
                  add(id, {'passingScenarios': passing});
              }
              break;
            }
          case 'renderer-trace-descriptor':
            {
              add('F07-01', {
                ...scenario(),
                ...traceDescriptor(jsonObject(await text(file))),
              });
              break;
            }
          case 'hit-region-bounds':
            {
              add('F08-02', {
                ...scenario(),
                ...hitBounds(jsonObject(await text(file))),
              });
              break;
            }
          case 'multi-package-contexts':
            {
              for (final r in multiContextRoots(jsonDecode(await text(file))))
                add('E03-02', r);
              break;
            }
          case 'rendered-color-samples':
            {
              add('Q02-02', {
                ...scenario(),
                ...contrastSamples(jsonObject(await text(file))),
              });
              break;
            }
          case 'migration-registrations':
            {
              add('Q07-02', migrationManifest(jsonObject(await text(file)), s));
              break;
            }
          case 'power-samples-csv':
            {
              final context = profile();
              insist(
                {'profile', 'release'}.contains(context['mode']) &&
                    metadata['comparableWorkload'] == true,
              );
              add('P04-02', {
                ...context,
                'comparableWorkload': true,
                ...powerCsv(await text(file)),
              });
              break;
            }
          case 'apk-signing-log':
            {
              final other = await checked(
                'dependencyPath',
                'dependencySha256',
                binary: true,
              );
              insist(
                p.extension(other.path).toLowerCase() == '.apk' &&
                    metadata['target'] == 'android',
              );
              add('P07-01', {
                'target': 'android',
                'flavor': str(metadata, 'flavor'),
                'signatureVerified': apkSigningResult(
                  await text(file),
                  metadata,
                ),
              });
              break;
            }
          case 'effective-release-config':
            {
              insist(metadata['effectiveRelease'] == true);
              add('P07-02', {
                'variant': str(metadata, 'variant'),
                'effectiveEndpointHost': effectiveHost(
                  jsonObject(await text(file)),
                  metadata['keyPath'],
                ),
              });
              break;
            }
          case 'audit-report-series':
            {
              for (final r in repeatedFindings(
                jsonDecode(await text(file)),
                s,
                extendedEvidenceIds,
              ))
                add('P10-01', r);
              break;
            }
          case 'git-tracked-z':
            {
              insist(metadata['projectRelative'] == true);
              add('P08-02', {
                'trackedPaths': trackedRefinoPaths(await text(file)),
              });
              break;
            }
        }
        for (final e in pending.entries) {
          if (selected.contains(e.key)) {
            for (final r in e.value) {
              if ({'Q05-02', 'Q09-02', 'P09-01'}.contains(e.key)) {
                scenarioPasses
                    .putIfAbsent(e.key, () => {})
                    .addAll((r['passingScenarios'] as List).cast<String>());
              } else {
                c.record(e.key, r);
              }
            }
          }
        }
        if (pending.isNotEmpty) validatedKinds.add(kind);
        c.note(
          kind,
          pending.isEmpty ? 'partial' : 'collected',
          pending.isEmpty
              ? 'Artifact parsed but no supported observation emitted.'
              : 'Artifact normalized; declared capture context requires review.',
          rules: ids,
          hash: str(item, 'sha256'),
          observedAt: str(item, 'observedAt'),
          dependencyHash:
              ({
                'android-min-sdk',
                'ios-minimum-os',
                'apk-signing-log',
              }.contains(kind))
              ? str(item, 'dependencySha256')
              : null,
        );
      } catch (_) {
        rejected++;
        c.note(
          artifactRules.containsKey(kind) ? kind : 'artifact',
          'error',
          'Artifact rejected: unsupported format, path, hash, scope, timestamp or capture metadata.',
          rules: ids,
        );
      }
    }
    for (final e in scenarioPasses.entries) {
      c.record(e.key, {
        'passingScenarios': e.value.toList()..sort(),
        'provenance': 'Union of exact named passing tests from accepted scenario-test-json artifacts; producer-attested scenario mapping',
      });
    }
    if (selected.contains('P09-02')) {
      // Inventory only: not a claim that tests, builds or policies passed.
      c.record('P09-02', {
        'currentValidatedArtifacts': validatedKinds.toList()..sort(),
        'provenance': 'Manifest inventory of successfully normalized current artifacts; not release approval or policy validation',
      });
      c.note(
        'release-evidence-inventory',
        rejected == 0 ? 'collected' : 'partial',
        '${validatedKinds.length} artifact kinds produced normalized observations; $rejected rejected entries. Artifact presence does not prove release readiness.',
        rules: ['P09-02'],
      );
    }
  } catch (_) {
    c.note(
      'artifact-manifest',
      'error',
      'Manifest rejected: invalid, stale, linked, or snapshot mismatch.',
    );
  }
}
