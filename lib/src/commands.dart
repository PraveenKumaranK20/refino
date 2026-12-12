import 'catalog.dart';
import 'engines.dart';
import 'model.dart';

const domains = {
  'dart',
  'flutter',
  'code',
  'architecture',
  'structure',
  'naming',
  'state',
  'unused',
  'duplicates',
  'packages',
  'plugins',
  'compatibility',
  'native',
  'android',
  'ios',
  'permissions',
  'network',
  'storage',
  'security',
  'performance',
  'memory',
  'design',
  'accessibility',
  'assets',
  'size',
  'testing',
  'release-check',
};
const reserved = {'deep', 'configure', 'status'};
const infoCommands = {
  'help',
  'commands',
  'version',
  'doctor',
  'rules',
  'evidence',
  'validate',
  'compare',
  'report',
  'open-report',
};
const previewShortcuts = {
  'rename-preview': 'naming',
  'cleanup-preview': 'unused',
  'upgrade-preview': 'packages',
  'migrate-preview': 'compatibility',
};
const beta2Shortcuts = <String, List<String>>{
  'git': ['release-check'],
  'database': ['storage'],
  'widget-tree': ['flutter'],
  'runtime': ['performance', 'memory'],
  'platforms': ['android', 'ios', 'native'],
  'ci-cd': ['release-check'],
  'labs': [],
};
const boolFlags = {
  'full',
  'quick',
  'changed',
  'offline',
  'ci',
  'no-open',
  'allow-execution',
  'skip-sdk',
  'fix-preview',
  'allow-network',
  'no-cache',
  'verbose',
  'use-system-proxy',
  'capture-git',
  'capture-flutter-sdk',
  'capture-devices',
  'capture-tests',
  'capture-coverage',
  'rename-preview',
  'cleanup-preview',
  'upgrade-preview',
  'migrate-preview',
  'git',
  'database',
  'widget-tree',
  'runtime',
  'platforms',
  'ci-cd',
  'labs',
  'proof-plan',
};
const valueFlags = {'project', 'fail-on', 'baseline', 'capture-vm-uri'};
const severities = {'critical': 4, 'high': 3, 'medium': 2, 'low': 1, 'info': 0};

class CommandError implements Exception {
  final String message;
  const CommandError(this.message);
  @override
  String toString() => message;
}

class RunPlan {
  final Set<String> flags, selected, domain;
  final String project, scope;
  final String? info, failOn, baseline, captureVmUri;
  RunPlan(
    this.flags,
    this.selected,
    this.domain,
    this.project,
    this.scope,
    this.info,
    this.failOn, {
    this.baseline,
    this.captureVmUri,
  });
  bool get ci => flags.contains('ci');
  bool get allowExecution => flags.contains('allow-execution');
  bool get allowNetwork => flags.contains('allow-network');
  bool get skipSdk => flags.contains('skip-sdk');
  bool get open => !ci && !flags.contains('no-open');
  bool get changed => flags.contains('changed');
  bool get useCache => !flags.contains('no-cache');
  bool get verbose => flags.contains('verbose');
  bool get useSystemProxy => flags.contains('use-system-proxy');
}

RunPlan parseArgs(List<String> args) {
  final flags = <String>{}, values = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a == '-h') {
      flags.add('help');
      continue;
    }
    if (!a.startsWith('--'))
      throw const CommandError('Expected a named flag. Use --help.');
    final raw = a.substring(2),
        eq = raw.indexOf('='),
        key = eq < 0 ? raw : raw.substring(0, eq);
    if (reserved.contains(key))
      throw CommandError(
        '--$key is reserved for Phase 2 and unavailable in Phase 1.',
      );
    if (valueFlags.contains(key)) {
      if (values.containsKey(key)) throw CommandError('Duplicate --$key.');
      final value = eq >= 0
          ? raw.substring(eq + 1)
          : (++i < args.length ? args[i] : '');
      if (value.isEmpty || value.startsWith('--'))
        throw CommandError('Missing value for --$key.');
      values[key] = value;
      continue;
    }
    if (eq >= 0 || !{...domains, ...infoCommands, ...boolFlags}.contains(key))
      throw CommandError('Unknown or invalid flag --$key.');
    flags.add(key);
  }
  // Expand preview shortcuts cleanly into read-only domain + fix-preview.
  for (final entry in previewShortcuts.entries) {
    if (flags.contains(entry.key)) {
      flags.add(entry.value);
      flags.add('fix-preview');
    }
  }
  // Expand Beta 2 intelligence focus flags onto canonical domain tags.
  for (final entry in beta2Shortcuts.entries) {
    if (flags.contains(entry.key)) {
      flags.addAll(entry.value);
    }
  }
  final info = flags.intersection(infoCommands),
      domain = flags.intersection(domains);
  final nonInfoFlags = flags.difference(infoCommands);
  final allowedInfoFlags = {'no-open', 'verbose'};
  if (info.length > 1 ||
      info.isNotEmpty &&
          (nonInfoFlags.any((x) => !allowedInfoFlags.contains(x)) ||
              values.keys.any((x) => x != 'project' && x != 'baseline')))
    throw const CommandError(
      'Information commands must be used alone (except --project/--baseline).',
    );
  final modes = [
    if (flags.contains('full')) 'full',
    if (flags.contains('quick')) 'quick',
    if (flags.contains('changed')) 'changed',
  ];
  if (modes.length > 1 ||
      (domain.isNotEmpty &&
          (flags.contains('full') || flags.contains('quick'))))
    throw const CommandError(
      'Choose full, quick, changed, or one or more domain flags.',
    );
  if (flags.contains('offline') && flags.contains('allow-network'))
    throw const CommandError(
      '--offline and --allow-network are mutually exclusive.',
    );
  if (flags.contains('offline') && flags.contains('allow-execution'))
    throw const CommandError(
      '--offline cannot guarantee external SDK/plugin network isolation; do not combine with --allow-execution.',
    );
  if (flags.contains('offline') && values.containsKey('capture-vm-uri'))
    throw const CommandError(
      '--offline cannot be combined with --capture-vm-uri.',
    );
  if (flags.contains('allow-execution') && flags.contains('skip-sdk'))
    throw const CommandError(
      'Cannot execute and skip SDK diagnostics together.',
    );
  final fail = values['fail-on'];
  if (fail != null && !severities.containsKey(fail))
    throw const CommandError(
      'Invalid severity. Choose critical, high, medium, low, or info.',
    );
  final selected = <String>{};
  for (final r in catalog) {
    final id = r['id'] as String;
    if (domain.isNotEmpty && !(r['commandTags'] as List).any(domain.contains))
      continue;
    if (flags.contains('quick') &&
        (!implementedIds.contains(id) ||
            r['priority'] != 'P0' ||
            diagnosticIds.contains(id) ||
            extendedEvidenceIds.contains(id)))
      continue;
    selected.add(id);
  }
  final baseScope = flags.contains('quick')
      ? 'quick'
      : flags.contains('changed')
      ? (domain.isEmpty
            ? 'changed'
            : 'changed__${(domain.toList()..sort()).join('__')}')
      : domain.isEmpty
      ? 'full_audit'
      : (domain.toList()..sort()).join('__');
  final scope = flags.contains('fix-preview')
      ? 'fix_preview__$baseScope'
      : baseScope;
  return RunPlan(
    flags,
    selected,
    domain,
    values['project'] ?? '.',
    scope,
    info.isEmpty ? null : info.single,
    fail,
    baseline: values['baseline'],
    captureVmUri: values['capture-vm-uri'],
  );
}

String commandReference() {
  final out = StringBuffer('''# Refino — Command Reference

Version: $version (Phase 1 deterministic engineering audit; SDK-verified on Dart 3.13.3 / Flutter 3.47.4).

Run commands from a Dart or Flutter package containing Refino as a dev dependency. No AI, model, API key, Python, cloud backend or global activation is required.

## Standard commands

| Command | Purpose |
| --- | --- |
| `dart run refino` | Full audit of all 124 catalog contracts; unavailable checks explicitly reported |
| `dart run refino --full` | Same as default |
| `dart run refino --quick` | P0 source/configuration checks without resolved semantic indexing or SDK diagnostics |
| `dart run refino --changed` | Audit Git-changed files and their reverse import closure (use `--baseline <ref>` to pick ref) |
| `dart run refino --help` | Print this reference |
| `dart run refino --commands` | Write Refino/COMMANDS.md |
| `dart run refino --version` | Print version |
| `dart run refino --doctor` | Print environment/project prerequisites |
| `dart run refino --rules` | List rule metadata and implementation status |
| `dart run refino --evidence` | Inspect current Refino/evidence/manifest.json status |
| `dart run refino --validate` | Validate refino.yaml, evidence manifest SHA-256 hashes, and stored report integrity |
| `dart run refino --compare` | Compare stored full_audit report against latest history or `--baseline <path>` |
| `dart run refino --report` | Print summary of latest stored report without re-running analysis |
| `dart run refino --open-report` | Open latest stored index.html in the OS browser |

## Focused commands

All flags below can be combined; selected rule IDs are deduplicated. Counts represent bounded source/config checks or normalized external-evidence evaluators. External measurements are never inferred.

| Command | Catalog contracts | Evaluation paths |
| --- | ---: | ---: |
''');
  for (final domain in (domains.toList()..sort())) {
    final rules = catalog
        .where((r) => (r['commandTags'] as List).contains(domain))
        .toList();
    out.writeln(
      '| `dart run refino --$domain` | ${rules.length} | ${rules.where((r) => implementedIds.contains(r['id'])).length} |',
    );
  }
  out.write('''
## Preview shortcuts & modifiers

| Flag | Behavior |
| --- | --- |
| `--fix-preview` | Generate a separate read-only recommendation preview; no changes or executable patch |
| `--rename-preview` | Read-only naming preview (`--naming --fix-preview`) |
| `--cleanup-preview` | Read-only unused resource preview (`--unused --fix-preview`) |
| `--upgrade-preview` | Read-only package upgrade preview (`--packages --fix-preview`) |
| `--migrate-preview` | Read-only compatibility/migration preview (`--compatibility --fix-preview`) |
| `--project <path>` | Select a project directory; resolve nearest pubspec |
| `--baseline <ref\|path>` | Git ref for `--changed`, or baseline `findings.json` path for `--compare` |
| `--offline` | No network requests, external SDK execution, or VM Service capture |
| `--allow-network` | Opt in to public pub.dev version metadata and OSV exact-version advisory queries |
| `--use-system-proxy` | Allow OS HTTP proxy settings when `--allow-network` is enabled |
| `--ci` | No automatic report opening; collector errors cause exit 2 |
| `--fail-on <severity>` | Gate only confirmed findings at or above threshold |
| `--no-open` | Do not open browser automatically |
| `--no-cache` | Bypass snapshot-safe local analysis cache under `Refino/cache/` |
| `--verbose` | Print sanitized diagnostic details on unexpected errors |
| `--skip-sdk` | Skip embedded and official SDK diagnostic collection and resolved semantic indexing |
| `--allow-execution` | Explicitly run host SDK `dart analyze --format=machine` |
| `--capture-git` | Opt-in: run `git ls-files -z` into `Refino/evidence/` (`P08-02`) |
| `--capture-flutter-sdk` | Opt-in: run `flutter --version --machine` into `Refino/evidence/` (`D07-02`) |
| `--capture-devices` | Opt-in: run `flutter devices --machine` and record connected targets |
| `--capture-tests` | Opt-in: run Dart/Flutter machine test reporter into `Refino/evidence/` (`P06-02`) |
| `--capture-coverage` | Opt-in: capture LCOV coverage into `Refino/evidence/` (`P06-01`) |
| `--capture-vm-uri <ws>` | Opt-in: connect to loopback Dart/Flutter VM Service to capture CPU/heap (`P01-01`/`P02-02`) |
| `--git` | Focused Git & CI/CD engineering review (`release-check`) |
| `--database` | Focused Database & Storage intelligence (`storage`) |
| `--widget-tree` | Focused Flutter Widget Tree & framework review (`flutter`) |
| `--runtime` | Focused Flutter & Dart Engine runtime/performance review (`performance`, `memory`) |
| `--platforms` | Focused Android, iOS & native platform review (`android`, `ios`, `native`) |
| `--ci-cd` | Focused CI/CD pipeline & release review (`release-check`) |
| `--labs` | Full engineering audit highlighting all 7 Refino Labs |
| `--proof-plan` | Export read-only Proof Lab JSON plans to `Refino/labs/proofs/` without executing commands |

Example: `dart run refino --architecture --structure --naming --no-open`

Default audit is read-only for application source. Output is local under Refino/. No builds, tests, package updates or source modifications are initiated unless explicitly requested with `--capture-*`.

## Reserved commands (Phase 2)

''');
  for (final flag in (reserved.toList()..sort()))
    out.writeln(
      '- `--$flag`: Phase 2 (intentionally deferred until Phase 1 release).',
    );
  out.write('''
## Report and exit contract

Reports: `Refino/reports/<scope>/index.html`, `<scope>.pdf`, `findings.json`, `recommendations.json`, `improvement_plan.md`, `intelligence.json`, `resolutions.json`, `application_dna.json`, `coverage.json`. Prior successful runs are archived under `Refino/history/`. HTML renders the interactive offline Master Engineering Review workspace (30 destinations, 7 Refino Labs, Widget Tree Explorer, Flutter & Dart Engine Intelligence, Resolution Studio) with strict offline CSP. JSON schema v2 includes reportFacts and reportView.

Exit 0: audit report generated; configured gate passed (or none). Exit 1: confirmed finding reaches configured severity gate. Exit 2: usage, configuration, output or required CI collector error. Unknown checks are not passed checks. A provisional bounded conformance index is shown with its eligibility denominator; no calibrated application health score is emitted.
''');
  return out.toString();
}
