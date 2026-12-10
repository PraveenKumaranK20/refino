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
const reserved = {
  'deep',
  'configure',
  'status',
  'changed',
  'report',
  'open-report',
  'rename-preview',
  'cleanup-preview',
  'upgrade-preview',
  'migrate-preview',
  'validate',
  'compare',
  'baseline',
  'evidence',
};
const infoCommands = {'help', 'commands', 'version', 'doctor', 'rules'};
const boolFlags = {
  'full',
  'quick',
  'offline',
  'ci',
  'no-open',
  'allow-execution',
  'skip-sdk',
  'fix-preview',
  'allow-network',
};
const valueFlags = {'project', 'fail-on'};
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
  final String? info, failOn;
  RunPlan(
    this.flags,
    this.selected,
    this.domain,
    this.project,
    this.scope,
    this.info,
    this.failOn,
  );
  bool get ci => flags.contains('ci');
  bool get allowExecution => flags.contains('allow-execution');
  bool get allowNetwork => flags.contains('allow-network');
  bool get skipSdk => flags.contains('skip-sdk');
  bool get open => !ci && !flags.contains('no-open');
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
      throw CommandError('--$key is reserved/not available in this alpha.');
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
  final info = flags.intersection(infoCommands),
      domain = flags.intersection(domains);
  if (info.length > 1 ||
      info.isNotEmpty &&
          (flags.length > 1 || values.keys.any((x) => x != 'project')))
    throw const CommandError(
      'Information commands must be used alone (except --project).',
    );
  if (flags.contains('full') && flags.contains('quick') ||
      domain.isNotEmpty && (flags.contains('full') || flags.contains('quick')))
    throw const CommandError(
      'Choose full, quick, or one or more domain flags.',
    );
  if (flags.contains('offline') && flags.contains('allow-network'))
    throw const CommandError(
      '--offline and --allow-network are mutually exclusive.',
    );
  if (flags.contains('offline') && flags.contains('allow-execution'))
    throw const CommandError(
      '--offline cannot guarantee external SDK/plugin network isolation; do not combine with --allow-execution.',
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
  );
}

String commandReference() {
  final out = StringBuffer('''# Refino — Command Reference

Version: $version (development alpha; not published or Dart-runtime verified).

Run commands from a Dart or Flutter package containing Refino as a dev dependency. No AI, model, API key, Python, cloud backend or global activation is required.

## Standard commands

| Command | Purpose |
| --- | --- |
| `dart run refino` | Full audit of all 124 catalog contracts; unavailable checks explicitly reported |
| `dart run refino --full` | Same as default |
| `dart run refino --quick` | P0 source/configuration checks without resolved semantic indexing or SDK diagnostics |
| `dart run refino --help` | Print this reference |
| `dart run refino --commands` | Write Refino/COMMANDS.md |
| `dart run refino --version` | Print version |
| `dart run refino --doctor` | Print environment/project prerequisites |
| `dart run refino --rules` | List rule metadata and implementation status |

## Focused commands

All flags below can be combined; selected rule IDs are deduplicated. Counts represent bounded source/config checks or normalized external-evidence evaluators, not validated rule accuracy. External measurements are never inferred.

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
## Modifiers

| Flag | Behavior |
| --- | --- |
| `--fix-preview` | Generate a separate read-only recommendation preview; no changes or executable patch |
| `--project <path>` | Select a project directory; resolve nearest pubspec |
| `--offline` | No network requests or external SDK execution; local evidence collection permitted |
| `--allow-network` | Opt in to public pub.dev version metadata and OSV exact-version advisory queries; sends public locked package names/versions only. |
| `--ci` | No automatic report opening; collector errors cause exit 2 |
| `--fail-on <severity>` | Gate only confirmed findings at or above threshold |
| `--no-open` | Do not open browser automatically |
| `--skip-sdk` | Skip embedded and official SDK diagnostic collection and resolved semantic indexing |
| `--allow-execution` | Explicitly run the host SDK `dart analyze --format=machine`; analyzer plugins may execute. Not compatible with --offline. |

Example: `dart run refino --architecture --structure --naming --no-open`

Default audit is read-only for application source. Output is local under Refino/. No builds, tests, package updates or source modifications are initiated. Local package metadata and snapshot-matched artifacts under Refino/evidence/ are collected automatically. Optional project-root refino_evidence.json supplies additional normalized facts. No builds, tests or profiler sessions are started. All 36 external IDs have bounded collection/import routes (23 artifact kinds); specialized capture descriptors and live evidence still require producers. See docs/EVIDENCE_COLLECTION.md. The host `dart run` command can perform dependency resolution before Refino starts; use the SDK's offline options if necessary.

## Reserved / unavailable commands

''');
  for (final flag in (reserved.toList()..sort()))
    out.writeln(
      '- `--$flag`: ${flag == 'deep' || flag == 'configure' || flag == 'status' ? 'Phase 2' : 'Not implemented in this alpha'}.',
    );
  out.write('''
## Report and exit contract

Reports: `Refino/reports/<scope>/index.html`, `<scope>.pdf`, `findings.json`, `improvement_plan.md`, `recommendations.json`. Prior successful runs are archived under `Refino/history/`. HTML includes 32 sections, inventory, findings, recommendations, command search and prior same-scope comparison. JSON schema v2 includes reportFacts and reportView.

Exit 0: audit report generated; configured gate passed (or none). Exit 1: confirmed finding reaches configured severity gate. Exit 2: usage, configuration, output or required CI collector error. Unknown checks are not passed checks. A provisional bounded conformance index is shown with its eligibility denominator; no calibrated application health score is emitted.
''');
  return out.toString();
}
