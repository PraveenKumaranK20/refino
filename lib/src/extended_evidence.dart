part of 'engines.dart';

// Normalized facts from local/opt-in collectors and explicitly supplied evidence.
// Producer authenticity is not established. All outcomes remain partial and
// reported violations remain candidates, never confirmed-only CI-gating proof.
const extendedEvidenceIds = {
  'D07-01',
  'D07-02',
  'D08-01',
  'F01-02',
  'F05-02',
  'F07-01',
  'F07-02',
  'F08-02',
  'E01-02',
  'E03-02',
  'E04-01',
  'E04-02',
  'E05-01',
  'E05-02',
  'E06-01',
  'E08-02',
  'E09-02',
  'Q02-02',
  'Q03-02',
  'Q04-02',
  'Q05-02',
  'Q07-02',
  'Q09-02',
  'P01-01',
  'P02-02',
  'P03-02',
  'P04-02',
  'P05-02',
  'P06-01',
  'P06-02',
  'P07-01',
  'P07-02',
  'P08-02',
  'P09-01',
  'P09-02',
  'P10-01',
};
const evidenceFile = 'refino_evidence.json';

Never invalid() => throw const FormatException(
  'Missing or unsupported evidence facts/policy.',
);
String factString(Map<String, dynamic> m, String key) {
  final v = m[key];
  if (v is! String || v.trim().isEmpty || v.length > 4096) invalid();
  return v;
}

bool factBool(Map<String, dynamic> m, String key) {
  final v = m[key];
  if (v is! bool) invalid();
  return v;
}

num factNum(Map<String, dynamic> m, String key, {num min = 0, num? max}) {
  final v = m[key];
  if (v is! num || !v.isFinite || v < min || (max != null && v > max))
    invalid();
  return v;
}

int factInt(Map<String, dynamic> m, String key, {int min = 0, int? max}) {
  final v = factNum(m, key, min: min, max: max);
  if (v is! int) invalid();
  return v;
}

List<dynamic> factList(
  Map<String, dynamic> m,
  String key, {
  int min = 1,
  int max = 20000,
}) {
  final v = m[key];
  if (v is! List || v.length < min || v.length > max) invalid();
  return v;
}

List<String> factStrings(Map<String, dynamic> m, String key, {int min = 1}) {
  final list = factList(m, key, min: min);
  if (list.any((x) => x is! String || x.trim().isEmpty || x.length > 4096))
    invalid();
  return list.cast<String>();
}

List<num> factNumbers(Map<String, dynamic> m, String key, {int min = 1}) {
  final list = factList(m, key, min: min);
  if (list.any((x) => x is! num || !x.isFinite || x < 0)) invalid();
  return list.cast<num>();
}

num threshold(
  Map<String, dynamic> policy,
  String key, {
  num min = 0,
  num? max,
}) => factNum(policy, key, min: min, max: max);
Version factVersion(Map<String, dynamic> m, String key) =>
    Version.parse(factString(m, key));
void require(bool condition) {
  if (!condition) invalid();
}

String? compareAbove(num actual, num limit, String description) =>
    actual > limit
    ? '$description: supplied value $actual exceeds configured limit $limit.'
    : null;
String? compareBelow(num actual, num limit, String description) =>
    actual < limit
    ? '$description: supplied value $actual falls below configured limit $limit.'
    : null;
void scenario(Map<String, dynamic> m) {
  factString(m, 'scenario');
  factString(m, 'target');
}

void profile(Map<String, dynamic> m) {
  scenario(m);
  require({'profile', 'release'}.contains(factString(m, 'mode')));
}

String safePackage(Map<String, dynamic> m) {
  final n = factString(m, 'package');
  require(RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(n));
  return n;
}

String safePath(Snapshot s, Map<String, dynamic> m) {
  final v = m['path'];
  return v is String && s.entries.contains(v) ? v : evidenceFile;
}

void fresh(Map<String, dynamic> m) {
  final now = DateTime.now().toUtc(),
      stamp = DateTime.tryParse(factString(m, 'observedAt'));
  require(
    stamp != null &&
        !stamp.isAfter(now.add(const Duration(minutes: 5))) &&
        !stamp.isBefore(now.subtract(const Duration(days: 7))),
  );
}

void extendedEvidence(
  Evaluation e, {
  Map<String, List<Map<String, dynamic>>> collected = const {},
}) {
  final s = e.s;
  if (!e.selected.any(extendedEvidenceIds.contains)) return;
  final raw = s.files[evidenceFile];
  Map<String, dynamic> records = {};
  String? problem;
  if (raw == null) {
    problem = 'No normalized evidence bundle supplied. See docs/EVIDENCE.md; no runtime, registry or native result inferred.';
  } else {
    try {
      final bundle = mapOf(jsonDecode(raw));
      require(
        bundle['schemaVersion'] == 1 &&
            bundle['project'] == s.name &&
            bundle['snapshot'] == s.digest,
      );
      fresh(bundle);
      records = mapOf(bundle['records']);
    } catch (_) {
      problem = 'Evidence bundle is invalid, stale, or does not match the current project snapshot. See docs/EVIDENCE.md.';
    }
  }
  final policy = extPolicy(s);
  for (final id in extendedEvidenceIds.where(e.wants)) {
    final imported = records[id];
    final local = collected[id] ?? const <Map<String, dynamic>>[];
    final items = <dynamic>[
      ...local,
      if (problem == null && imported is List && imported.length <= 1000)
        ...imported,
    ];
    if (items.isEmpty) {
      needed(
        e,
        id,
        problem ?? 'No supported evidence records for this rule (1–1000 required). See docs/EVIDENCE.md.',
      );
      continue;
    }
    int valid = 0, bad = 0, index = 0;
    for (final item in items.take(1000)) {
      final automatic = index++ < local.length;
      try {
        final r = mapOf(item);
        factString(r, 'provenance');
        final finding = checkEvidence(id, s, r, policy);
        valid++;
        if (finding != null)
          e.emit(
            id,
            automatic
                ? ({'E01-02', 'E04-01', 'E04-02', 'E05-01'}.contains(id)
                      ? 'pubspec.lock'
                      : id == 'E06-01'
                      ? 'pubspec.yaml'
                      : 'Refino/evidence/manifest.json')
                : safePath(s, r),
            '${automatic ? 'Collected evidence (see collector ledger)' : 'Imported evidence (not independently verified)'}: $finding',
            kind: 'candidate',
            severity: {'E05-01', 'P06-02', 'P07-01'}.contains(id)
                ? 'high'
                : 'medium',
          );
      } catch (_) {
        bad++;
      }
    }
    if (valid == 0) {
      needed(
        e,
        id,
        'No valid records: $bad rejected for missing facts, unsupported scope, stale metadata or policy.',
      );
    } else {
      e.set(
        id,
        'partial',
        'External evidence: $valid accepted, $bad rejected; ${local.length} collected record(s) before validation. Collection provenance and full contract coverage are not independently verified.${items.length > 1000 ? ' Record limit reached.' : ''}${problem != null && raw != null ? ' Manual bundle rejected.' : ''}',
      );
    }
  }
}

String? checkEvidence(
  String id,
  Snapshot s,
  Map<String, dynamic> r,
  Map<String, dynamic> policy,
) {
  switch (id) {
    case 'D07-01':
      {
        scenario(r);
        final mode = factString(r, 'mode');
        require({'debug', 'profile', 'release'}.contains(mode));
        return factBool(r, 'productionBenchmark') && mode == 'debug'
            ? 'Debug-mode artifact is designated as a production benchmark; compare profile/release measurements instead.'
            : null;
      }
    case 'D07-02':
      {
        scenario(r);
        final sdk = factVersion(r, 'artifactSdk');
        final supported = factStrings(policy, 'supported_artifact_sdks');
        return !supported.contains(sdk.toString())
            ? 'Artifact SDK falls outside the explicitly supported artifact SDK list.'
            : null;
      }
    case 'D08-01':
      {
        profile(r);
        require(
          factBool(r, 'identityMatched') &&
              factBool(r, 'cleanupObserved') &&
              factBool(r, 'gcObserved') &&
              factBool(r, 'retainingPathPresent'),
        );
        final counts = factNumbers(r, 'retainedDisposedStateCounts', min: 2);
        return counts.every((n) => n >= 1)
            ? 'Disposed-state identities reportedly remain reachable in ${counts.length} post-cleanup observations; investigate retaining paths.'
            : null;
      }
    case 'F01-02':
      {
        final library = factString(r, 'libraryUri'),
            code = factString(r, 'diagnosticCode');
        require(
          s.entries.contains(factString(r, 'path')) &&
              factBool(r, 'resolvedTarget'),
        );
        return library.startsWith('package:flutter/') &&
                code.toLowerCase().contains('deprecated_member_use')
            ? 'Resolved Flutter-library deprecation diagnostic supplied; verify the SDK migration guidance.'
            : null;
      }
    case 'F05-02':
      {
        scenario(r);
        factNum(r, 'viewportWidth', min: 1);
        factNum(r, 'viewportHeight', min: 1);
        final error = factString(r, 'diagnostic');
        return RegExp(
              r'RenderFlex overflowed by [0-9.]+ pixels',
              caseSensitive: false,
            ).hasMatch(error)
            ? 'Supplied widget/device diagnostic contains a RenderFlex overflow signature.'
            : null;
      }
    case 'F07-01':
      {
        scenario(r);
        final backend = factString(r, 'backend'),
            schema = factString(r, 'traceSchema');
        final allowed = factStrings(policy, 'supported_trace_formats');
        return allowed.contains('$backend:$schema')
            ? null
            : 'Rendering backend/schema combination is not in the configured supported trace formats.';
      }
    case 'F07-02':
    case 'P03-02':
      {
        profile(r);
        final refresh = factNum(r, 'refreshHz', min: 1, max: 1000),
            durations = factNumbers(
              r,
              id == 'F07-02' ? 'rasterMs' : 'uiMs',
              min: 2,
            );
        final budget = 1000 / refresh;
        final misses = durations.where((v) => v > budget).length;
        return misses == 0
            ? null
            : '$misses/${durations.length} supplied ${id == 'F07-02' ? 'raster' : 'UI'} frame durations exceed the ${budget.toStringAsFixed(2)} ms display interval. Threads assessed separately.';
      }
    case 'F08-02':
      {
        scenario(r);
        final unit = factString(r, 'unit');
        require(unit == 'logical_px');
        final limits = mapOf(policy['touch_target_minimum']);
        final platform = factString(r, 'target');
        final limit = threshold(limits, platform, min: 1);
        final w = factNum(r, 'hitWidth', min: 0),
            h = factNum(r, 'hitHeight', min: 0);
        return math.min(w, h) < limit
            ? 'Reported effective hit region $w × $h logical px is below configured minimum $limit.'
            : null;
      }
    case 'E01-02':
      {
        final name = safePackage(r);
        final lock = lockedPackages(s)[name];
        require(
          lock != null &&
              s.packageConfigPresent &&
              s.packageNames.contains(name) &&
              factBool(r, 'identityVerified'),
        );
        final resolved = factVersion(r, 'resolvedVersion');
        final locked = Version.parse(factString(lock!, 'version'));
        return locked != resolved
            ? 'Lockfile version and supplied verified package resolution version disagree for $name.'
            : null;
      }
    case 'E03-02':
      {
        factString(r, 'libraryIdentity');
        require(factBool(r, 'identityVerified'));
        final roots = factStrings(r, 'canonicalRoots', min: 2).toSet();
        return roots.length > 1
            ? 'One supplied library identity maps to ${roots.length} distinct canonical source roots across analyzed contexts.'
            : null;
      }
    case 'E04-01':
    case 'E04-02':
      {
        fresh(r);
        final name = safePackage(r);
        final raw = s.deps[name], lock = lockedPackages(s)[name];
        require(raw is String && lock != null);
        final constraint = VersionConstraint.parse(raw as String);
        final current = Version.parse(factString(lock!, 'version'));
        final sdk = Version.parse(Platform.version.split(' ').first);
        final declared = mapOf(s.manifest['environment'])['sdk'];
        require(declared is String);
        final host = VersionConstraint.parse(declared as String);
        require(host.allows(sdk));
        final releases = <Version>[];
        for (final item in factList(r, 'releases')) {
          final m = mapOf(item);
          final v = factVersion(m, 'version');
          final retracted = factBool(m, 'retracted');
          final sdkRange = VersionConstraint.parse(
            factString(m, 'sdkConstraint'),
          );
          if (v <= current ||
              v.isPreRelease ||
              retracted ||
              !sdkRange.allows(sdk))
            continue;
          if (id == 'E04-01' && constraint.allows(v) ||
              id == 'E04-02' &&
                  v.major > current.major &&
                  !constraint.allows(v))
            releases.add(v);
        }
        if (releases.isEmpty) return null;
        releases.sort();
        return '$name locked at $current; supplied metadata includes ${releases.last} as ${id == 'E04-01' ? 'a newer release inside the declared package range' : 'a newer out-of-range major release'}. Host SDK checked; full dependency solving and migration compatibility are not established.';
      }
    case 'E05-01':
      {
        fresh(r);
        final name = safePackage(r);
        require(factString(r, 'ecosystem') == 'pub');
        final lock = lockedPackages(s)[name];
        require(lock != null);
        final version = Version.parse(factString(lock!, 'version'));
        if (r['queryNoMatch'] == true) {
          require(factVersion(r, 'queriedVersion') == version);
          return null;
        }
        final advisory = factString(r, 'advisoryId');
        final label = RegExp(r'^[A-Za-z0-9_.:-]{1,100}$').hasMatch(advisory)
            ? advisory
            : 'ID withheld';
        final range = VersionConstraint.parse(factString(r, 'affectedRange'));
        return factBool(r, 'active') && range.allows(version)
            ? (r['exactVersionQuery'] == true
                  ? 'Reported exact-version advisory $label matches $name $version; verify against the original advisory.'
                  : 'Supplied active advisory $label affected range includes locked $name version $version; verify against the original advisory.')
            : null;
      }
    case 'E05-02':
      {
        final name = safePackage(r);
        final lock = lockedPackages(s)[name];
        require(
          lock != null &&
              factString(lock, 'version') == factString(r, 'version'),
        );
        final expression = factString(r, 'licenseExpression');
        final allow = factStrings(policy, 'allowed_licenses').toSet();
        return spdxAllowed(expression, allow)
            ? null
            : 'Supplied license expression for $name has no allowed alternative under the explicit license policy; review legal terms.';
      }
    case 'E06-01':
      {
        final name = safePackage(r);
        require(s.deps.containsKey(name) && factBool(r, 'metadataComplete'));
        final targets = factStrings(policy, 'target_platforms').toSet();
        final platforms = factStrings(
          r,
          'implementedPlatforms',
          min: 0,
        ).toSet();
        final fallback = factStrings(r, 'fallbackPlatforms', min: 0).toSet();
        final absent = targets.difference({...platforms, ...fallback});
        return absent.isEmpty
            ? null
            : 'Supplied plugin platform metadata for $name lacks implementation/fallback for ${absent.length} configured target(s).';
      }
    case 'E08-02':
      {
        scenario(r);
        require(
          factString(r, 'target') == 'android' &&
              factBool(r, 'effectiveConfig'),
        );
        final app = factInt(r, 'appMinSdk', min: 1),
            dependency = factInt(r, 'dependencyMinSdk', min: 1);
        return dependency > app
            ? 'Supplied dependency minSdk $dependency exceeds effective app minSdk $app for the selected variant.'
            : null;
      }
    case 'E09-02':
      {
        scenario(r);
        require(
          factString(r, 'target') == 'ios' && factBool(r, 'effectiveConfig'),
        );
        final app = platformVersion(factString(r, 'appDeploymentTarget')),
            dep = platformVersion(factString(r, 'dependencyDeploymentTarget'));
        return dep > app
            ? 'Supplied iOS dependency deployment minimum $dep exceeds app target $app.'
            : null;
      }
    case 'Q02-02':
      {
        scenario(r);
        require(factBool(r, 'compositedColors'));
        final a = factString(r, 'foregroundRgb'),
            b = factString(r, 'backgroundRgb');
        final l1 = relativeLuminance(a), l2 = relativeLuminance(b);
        final contrast = (math.max(l1, l2) + .05) / (math.min(l1, l2) + .05);
        final min = threshold(
          policy,
          factBool(r, 'largeText')
              ? 'contrast_large_min'
              : 'contrast_normal_min',
          min: 1,
          max: 21,
        );
        return contrast < min
            ? 'Contrast from supplied composited RGB values is ${contrast.toStringAsFixed(2)}:1, below configured $min:1.'
            : null;
      }
    case 'Q03-02':
    case 'Q04-02':
      {
        scenario(r);
        final type = factString(r, 'assertionType');
        require(
          id == 'Q03-02'
              ? {'clipping', 'overflow', 'responsive'}.contains(type)
              : {'semantics', 'accessibility'}.contains(type),
        );
        if (id == 'Q03-02') {
          factNum(r, 'viewportWidth', min: 1);
          factNum(r, 'textScale', min: .1);
        }
        final status = factString(r, 'status');
        require({'passed', 'failed', 'skipped'}.contains(status));
        require(status != 'skipped');
        return status == 'failed'
            ? 'Supplied ${id == 'Q03-02' ? 'responsive' : 'accessibility'} scenario reports a failed supported assertion.'
            : null;
      }
    case 'Q05-02':
    case 'Q09-02':
    case 'P09-01':
      {
        final required = factStrings(
          policy,
          id == 'Q05-02'
              ? 'required_deep_link_scenarios'
              : id == 'Q09-02'
              ? 'required_offline_scenarios'
              : 'required_crash_reporting_scenarios',
        ).toSet();
        final passed = factStrings(r, 'passingScenarios', min: 0).toSet();
        final missing = required.difference(passed);
        return missing.isEmpty
            ? null
            : '${missing.length} configured scenario(s) have no passing result in supplied evidence; missing evidence is not a product failure.';
      }
    case 'Q07-02':
      {
        factString(r, 'adapter');
        final old = factInt(r, 'previousSchemaVersion'),
            next = factInt(r, 'currentSchemaVersion');
        require(next >= old);
        if (next == old) return null;
        final graph = <int, Set<int>>{};
        for (final item in factList(r, 'migrationEdges', min: 0)) {
          final m = mapOf(item),
              from = factInt(m, 'from'),
              to = factInt(m, 'to');
          require(to > from);
          graph.putIfAbsent(from, () => {}).add(to);
        }
        final seen = <int>{}, stack = [old];
        while (stack.isNotEmpty) {
          final x = stack.removeLast();
          if (seen.add(x)) stack.addAll(graph[x] ?? <int>{});
        }
        return seen.contains(next)
            ? null
            : 'Supplied migration graph has no path from prior schema $old to current schema $next.';
      }
    case 'P01-01':
      {
        profile(r);
        factString(r, 'symbol');
        final total = factInt(r, 'totalSamples', min: 1),
            count = factInt(r, 'symbolSamples', max: total);
        factNum(r, 'durationSeconds', min: .001);
        final metric = factString(r, 'metric');
        require({'inclusive', 'exclusive'}.contains(metric));
        final limit = threshold(policy, 'cpu_sample_share_max', min: 0, max: 1);
        return compareAbove(
          count / total,
          limit,
          'CPU $metric sample share for supplied ${RegExp(r"^function-index-\d+$").hasMatch(r['symbol'].toString()) ? r['symbol'] : 'symbol'}',
        );
      }
    case 'P02-02':
      {
        profile(r);
        require(
          factBool(r, 'comparableWorkload') &&
              factBool(r, 'postCleanup') &&
              factBool(r, 'gcObserved'),
        );
        final values = factNumbers(r, 'retainedBytes', min: 3);
        final limit = threshold(policy, 'retained_heap_growth_bytes_max');
        final xmean = (values.length - 1) / 2;
        final ymean = values.reduce((a, b) => a + b) / values.length;
        double numerator = 0, denominator = 0;
        for (var i = 0; i < values.length; i++) {
          numerator += (i - xmean) * (values[i] - ymean);
          denominator += (i - xmean) * (i - xmean);
        }
        final growth = numerator / denominator * (values.length - 1);
        return compareAbove(
          growth.round(),
          limit,
          r['heapUsageProxy'] == true
              ? 'Post-GC heap-usage trend proxy across supplied comparable repetitions (bytes; not proof of retention)'
              : 'Estimated retained-heap growth across supplied comparable repetitions (bytes)',
        );
      }
    case 'P04-02':
      {
        profile(r);
        require(factBool(r, 'comparableWorkload'));
        final unit = factString(r, 'unit');
        require(unit == 'joules');
        factNum(r, 'durationSeconds', min: .001);
        final energy = factNum(r, 'energy');
        final expectedDuration = threshold(
          policy,
          'energy_scenario_seconds',
          min: .001,
        );
        require(factNum(r, 'durationSeconds') == expectedDuration);
        return compareAbove(
          energy,
          threshold(policy, 'energy_joules_max'),
          'Energy (joules) for configured scenario duration',
        );
      }
    case 'P05-02':
      {
        profile(r);
        require(factString(r, 'mode') == 'release');
        final target = factString(r, 'target'),
            abi = factString(r, 'abi'),
            kind = factString(r, 'artifactKind');
        final max = threshold(
          mapOf(policy['artifact_size_budgets']),
          '$target:$abi:$kind',
          min: 1,
        );
        return compareAbove(
          factInt(r, 'bytes', min: 1),
          max,
          'Release artifact size (bytes)',
        );
      }
    case 'P06-01':
      {
        scenario(r);
        final scope = factString(r, 'coverageScope');
        require(scope == factString(policy, 'coverage_scope'));
        final total = factInt(r, 'instrumentedLines', min: 1),
            covered = factInt(r, 'coveredLines', max: total);
        return compareBelow(
          covered / total,
          threshold(policy, 'coverage_min_fraction', min: 0, max: 1),
          'Supplied executable-line coverage fraction',
        );
      }
    case 'P06-02':
      {
        final required = factStrings(policy, 'required_test_suites').toSet();
        final suite = factString(r, 'suite');
        require(required.contains(suite));
        final failed = factInt(r, 'failedTests'),
            total = factInt(r, 'executedTests', min: 1);
        require(failed <= total);
        return failed > 0
            ? 'Supplied required suite reports $failed failed tests out of $total executed.'
            : null;
      }
    case 'P07-01':
      {
        final target = factString(r, 'target'),
            flavor = factString(r, 'flavor');
        require(
          factStrings(
            policy,
            'required_signed_variants',
          ).contains('$target:$flavor'),
        );
        final verified = factBool(r, 'signatureVerified');
        return !verified
            ? 'Supplied release signing verification is absent or unsuccessful for a required variant.'
            : null;
      }
    case 'P07-02':
      {
        final variant = factString(r, 'variant'),
            host = factString(r, 'effectiveEndpointHost');
        final allow = factStrings(
          mapOf(policy['release_allowed_hosts']),
          variant,
        );
        return allow.contains(host)
            ? null
            : 'Supplied effective endpoint host is outside the allowed host list for the configured release variant; host withheld.';
      }
    case 'P08-02':
      {
        require(policy['forbid_tracked_refino_reports'] == true);
        final paths = factStrings(r, 'trackedPaths', min: 0);
        final count = paths
            .where(
              (x) =>
                  x.startsWith('Refino/reports/') ||
                  x.startsWith('Refino/history/') ||
                  x.startsWith('Refino/cache/'),
            )
            .length;
        return count > 0
            ? 'Supplied Git inventory contains $count Refino report/history/cache path(s) contrary to the configured policy.'
            : null;
      }
    case 'P09-02':
      {
        final required = factStrings(
          policy,
          'required_release_evidence',
        ).toSet();
        final supplied = factStrings(
          r,
          'currentValidatedArtifacts',
          min: 0,
        ).toSet();
        final missing = required.difference(supplied);
        return missing.isEmpty
            ? null
            : '${missing.length} required release evidence item(s) absent from supplied current validated artifact inventory.';
      }
    case 'P10-01':
      {
        final minimum = factInt(
          policy,
          'repeated_findings_min_audits',
          min: 2,
          max: 100,
        );
        final histories = factList(
          r,
          'audits',
          min: minimum,
          max: 100,
        ).map(mapOf).toList();
        final fp = factString(r, 'fingerprint');
        require(RegExp(r'^[a-f0-9]{64}$').hasMatch(fp));
        final rule = factString(r, 'ruleId');
        require(byId.containsKey(rule) && rule != 'P10-01');
        final versions = <String>{},
            policyHashes = <String>{},
            snapshots = <String>{};
        for (final item in histories) {
          versions.add(factString(item, 'ruleVersion'));
          policyHashes.add(factString(item, 'policyDigest'));
          snapshots.add(factString(item, 'snapshot'));
          require(
            factBool(item, 'confirmed') &&
                factString(item, 'fingerprint') == fp &&
                factString(item, 'ruleId') == rule,
          );
        }
        require(
          versions.length == 1 &&
              policyHashes.length == 1 &&
              snapshots.length == histories.length &&
              snapshots.contains(s.digest),
        );
        return 'Same supplied confirmed finding fingerprint appears in ${histories.length} distinct, declared comparable snapshots; verify history before prioritizing.';
      }
    default:
      invalid();
  }
}

Version platformVersion(String raw) {
  require(RegExp(r'^\d+(?:\.\d+){0,2}$').hasMatch(raw));
  final parts = raw.split('.');
  while (parts.length < 3) {
    parts.add('0');
  }
  return Version.parse(parts.join('.'));
}

double relativeLuminance(String raw) {
  require(RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(raw));
  double channel(int i) {
    final v = int.parse(raw.substring(i, i + 2), radix: 16) / 255;
    return v <= .04045
        ? v / 12.92
        : math.pow((v + .055) / 1.055, 2.4).toDouble();
  }

  return .2126 * channel(1) + .7152 * channel(3) + .0722 * channel(5);
}

// Bounded SPDX grammar: license IDs, AND, OR, parentheses. WITH exceptions
// and unknown syntax are rejected rather than guessed. Policy explicitly lists
// allowed IDs; no external legal/license determination is made.
bool spdxAllowed(String expr, Set<String> allowed) {
  final tokens = RegExp(r'[A-Za-z0-9.+-]+|[()]')
      .allMatches(expr)
      .map((m) => m[0]!)
      .toList();
  require(
    tokens.isNotEmpty &&
        tokens.length <= 200 &&
        tokens.join() == expr.replaceAll(RegExp(r'\s+'), ''),
  );
  var i = 0;
  late bool Function() parseOr, parseAnd, atom;
  atom = () {
    require(i < tokens.length);
    final token = tokens[i++];
    if (token == '(') {
      final result = parseOr();
      require(i < tokens.length && tokens[i++] == ')');
      return result;
    }
    require(token != ')' && !{'AND', 'OR', 'WITH'}.contains(token));
    return allowed.contains(token);
  };
  parseAnd = () {
    var result = atom();
    while (i < tokens.length && tokens[i] == 'AND') {
      i++;
      final next = atom();
      result = result && next;
    }
    return result;
  };
  parseOr = () {
    var result = parseAnd();
    while (i < tokens.length && tokens[i] == 'OR') {
      i++;
      final next = parseAnd();
      result = result || next;
    }
    return result;
  };
  final result = parseOr();
  require(i == tokens.length);
  return result;
}
