import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

Map<String, dynamic> mapOf(dynamic value) => value is Map
    ? {
        for (final e in value.entries)
          if (e.key is String) (e.key as String): e.value,
      }
    : {};

bool generated(String path) =>
    RegExp(
      r'\.(g|freezed|gr|gen|mocks|config|chopper|mapper|pb|pbenum|pbjson|pbgrpc)\.dart$',
    ).hasMatch(path) ||
    path.split('/').contains('generated') ||
    path.endsWith('generated_plugin_registrant.dart');
String slash(String path) => path.replaceAll('\\', '/');
String snake(String value) => value
    .replaceAllMapped(RegExp(r'([A-Z]+)([A-Z][a-z])'), (m) => '${m[1]}_${m[2]}')
    .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
    .toLowerCase();
String className(ClassDeclaration c) => c.namePart.typeName.lexeme;
List<ClassMember> classMembers(ClassDeclaration c) => c.body is BlockClassBody
    ? (c.body as BlockClassBody).members
    : const <ClassMember>[];

class SourceUnit {
  final String path, text;
  final CompilationUnit unit;
  final bool parseOk;
  late final List<int> _lineStarts = [
    0,
    ...'\n'.allMatches(text).map((m) => m.end),
  ];
  SourceUnit(this.path, this.text, this.unit, this.parseOk);
  int line(int offset) {
    final i = offset.clamp(0, text.length).toInt();
    var lo = 0, hi = _lineStarts.length;
    while (lo + 1 < hi) {
      final mid = (lo + hi) ~/ 2;
      if (_lineStarts[mid] <= i) {
        lo = mid;
      } else {
        hi = mid;
      }
    }
    return lo + 1;
  }

  int column(int offset) {
    final i = offset.clamp(0, text.length).toInt();
    return i - _lineStarts[line(i) - 1] + 1;
  }

  bool get production => path.startsWith('lib/') || path.startsWith('bin/');
  bool get handwritten => !generated(path);
}

class Snapshot {
  final String root, name, digest;
  final Map<String, dynamic> manifest, policy;
  final Map<String, String> files;
  final List<SourceUnit> units;
  final List<String> limitations;
  final Set<String> entries;
  final Set<String> directories;
  final Set<String> packageNames;
  final bool packageConfigPresent, complete;
  final String? workspaceRoot;
  final List<String> workspaceMembers;
  Snapshot({
    required this.root,
    required this.name,
    required this.digest,
    required this.manifest,
    required this.policy,
    required this.files,
    required this.units,
    required this.limitations,
    required this.entries,
    required this.directories,
    required this.packageNames,
    required this.packageConfigPresent,
    required this.complete,
    this.workspaceRoot,
    this.workspaceMembers = const [],
  });
  bool get flutter =>
      mapOf(manifest['dependencies']).values
          .any((v) => mapOf(v)['sdk'] == 'flutter');
  List<SourceUnit> get source =>
      units.where((u) => u.handwritten && u.parseOk).toList();
  Map<String, dynamic> get deps => mapOf(manifest['dependencies']);
  Map<String, dynamic> get devDeps => mapOf(manifest['dev_dependencies']);
  bool exists(String path) =>
      entries.contains(path) || directories.contains(path);
}

const _excluded = {
  '.git',
  '.dart_tool',
  '.idea',
  '.gradle',
  '.symlinks',
  'build',
  'Pods',
  'node_modules',
  'Refino',
  'fei_reports',
  'vendor',
  'ephemeral',
};
const _maxFiles = 30000,
    _maxBytes = 100 * 1024 * 1024,
    _maxFile = 2 * 1024 * 1024;

String locateRoot(String start) {
  var current = Directory(start).resolveSymbolicLinksSync();
  while (true) {
    final manifest = p.join(current, 'pubspec.yaml');
    if (FileSystemEntity.typeSync(manifest, followLinks: false) ==
        FileSystemEntityType.file)
      return current;
    final parent = p.dirname(current);
    if (parent == current)
      throw StateError(
        'No pubspec.yaml found. Run inside a Dart or Flutter project.',
      );
    current = parent;
  }
}

Snapshot discover(String start) {
  final root = locateRoot(start);
  final manifest = mapOf(
    loadYaml(File(p.join(root, 'pubspec.yaml')).readAsStringSync()),
  );
  final name = manifest['name'];
  if (name is! String || !RegExp(r'^[a-z][a-z0-9_]*$').hasMatch(name))
    throw StateError('Invalid package name in pubspec.yaml.');
  final declaredWorkspaceMembers = <String>{
    if (manifest['workspace'] is List)
      for (final m in (manifest['workspace'] as List).whereType<String>())
        slash(p.posix.normalize(m)),
  };
  final files = <String, String>{},
      entries = <String>{},
      dirs = <String>{},
      limitations = <String>[];
  var complete = true, bytes = 0, count = 0;
  void warn(String s) {
    complete = false;
    if (limitations.length < 60) limitations.add(s);
  }

  void walk(Directory dir, int depth) {
    if (depth > 40) {
      warn('Directory depth limit reached.');
      return;
    }
    List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false)
        ..sort((a, b) => a.path.compareTo(b.path));
    } catch (_) {
      warn('Directory could not be read.');
      return;
    }
    for (final entity in children) {
      if (count >= _maxFiles) {
        warn('File inventory limit reached.');
        return;
      }
      final rel = slash(p.relative(entity.path, from: root)),
          base = p.basename(entity.path);
      if (_excluded.contains(base) || rel == 'refino_evidence.json') continue;
      if (entity is Link) {
        warn('Symbolic link omitted: $rel');
        continue;
      }
      if (entity is Directory) {
        dirs.add(rel);
        if (rel != '.' &&
            !declaredWorkspaceMembers.contains(rel) &&
            FileSystemEntity.typeSync(
                  p.join(entity.path, 'pubspec.yaml'),
                  followLinks: false,
                ) ==
                FileSystemEntityType.file) {
          warn('Nested package omitted: $rel');
          continue;
        }
        walk(entity, depth + 1);
        continue;
      }
      if (entity is! File) continue;
      count++;
      entries.add(rel);
      final relevant =
          rel.endsWith('.dart') ||
          rel.endsWith('.yaml') ||
          rel.endsWith('.yml') ||
          rel.endsWith('.arb') ||
          rel.endsWith('.xml') ||
          rel.endsWith('.plist') ||
          rel.endsWith('.kt') ||
          rel.endsWith('.java') ||
          rel.endsWith('.swift') ||
          rel.endsWith('.m') ||
          rel.endsWith('.gradle') ||
          rel.endsWith('.gradle.kts') ||
          rel == 'pubspec.lock' ||
          rel == '.gitignore';
      if (!relevant) continue;
      try {
        final size = entity.lengthSync();
        if (size > _maxFile || bytes + size > _maxBytes) {
          warn('Source size limit: $rel');
          continue;
        }
        files[rel] = entity.readAsStringSync();
        bytes += size;
      } catch (_) {
        warn('Unreadable source: $rel');
      }
    }
  }

  walk(Directory(root), 0);
  final units = <SourceUnit>[];
  for (final e in files.entries.where((e) => e.key.endsWith('.dart'))) {
    try {
      final result = parseString(
        content: e.value,
        path: e.key,
        throwIfDiagnostics: false,
      );
      final ok = result.errors.isEmpty;
      units.add(SourceUnit(e.key, e.value, result.unit, ok));
      if (!ok && !generated(e.key))
        warn('Syntax analysis incomplete: ${e.key}');
    } catch (_) {
      warn('Parser failed: ${e.key}');
    }
  }
  Map<String, dynamic> policy = {};
  if (files.containsKey('refino.yaml')) {
    try {
      policy = mapOf(loadYaml(files['refino.yaml']!));
    } catch (_) {
      throw StateError('Invalid refino.yaml.');
    }
  }
  final names = <String>{};
  var config = false;
  String? workspaceRoot;
  if (manifest.containsKey('workspace')) {
    workspaceRoot = root;
  } else if (manifest['resolution'] == 'workspace') {
    var cur = p.dirname(root);
    for (var depth = 0; depth < 12; depth++) {
      final candidate = p.join(cur, 'pubspec.yaml');
      if (FileSystemEntity.typeSync(candidate, followLinks: false) ==
          FileSystemEntityType.file) {
        try {
          final parentSpec = mapOf(
            loadYaml(File(candidate).readAsStringSync()),
          );
          if (parentSpec['workspace'] is List) {
            final members = (parentSpec['workspace'] as List)
                .whereType<String>()
                .map((m) => p.normalize(p.join(cur, m)))
                .toSet();
            if (members.contains(p.normalize(root))) {
              workspaceRoot = cur;
              break;
            }
          }
        } catch (_) {}
      }
      final next = p.dirname(cur);
      if (next == cur) break;
      cur = next;
    }
  }

  final configBase = workspaceRoot ?? root;
  final configPath = p.join(configBase, '.dart_tool', 'package_config.json');
  // Do not follow a linked .dart_tool directory or package config.
  if (FileSystemEntity.typeSync(p.dirname(configPath), followLinks: false) ==
          FileSystemEntityType.directory &&
      FileSystemEntity.typeSync(configPath, followLinks: false) ==
          FileSystemEntityType.file) {
    try {
      final f = File(configPath);
      if (f.lengthSync() > _maxFile) throw StateError('oversize');
      final raw = f.readAsStringSync();
      final data = jsonDecode(raw) as Map;
      for (final x in data['packages'] as List) {
        if (x is Map && x['name'] is String) names.add(x['name'] as String);
      }
      config = true;
      files['.dart_tool/package_config.json'] = raw;
    } catch (_) {
      warn('Local package configuration unreadable.');
    }
  } else {
    limitations.add(
      'Local package configuration absent; run pub get to enable resolved semantic analysis.',
    );
  }
  if (workspaceRoot != null &&
      workspaceRoot != root &&
      !files.containsKey('pubspec.lock')) {
    final wsLock = p.join(workspaceRoot, 'pubspec.lock');
    if (FileSystemEntity.typeSync(wsLock, followLinks: false) ==
        FileSystemEntityType.file) {
      try {
        final lf = File(wsLock);
        if (lf.lengthSync() <= _maxFile) {
          files['pubspec.lock'] = lf.readAsStringSync();
        }
      } catch (_) {}
    }
  }
  final keys = files.keys.toList()..sort();
  final dig = sha256
      .convert(
        utf8.encode(
          jsonEncode({
            'files': {
              for (final k in keys)
                k: sha256.convert(utf8.encode(files[k]!)).toString(),
            },
            'entries': entries.toList()..sort(),
            'directories': dirs.toList()..sort(),
          }),
        ),
      )
      .toString();
  // Evidence is excluded from the source fingerprint to avoid circular identity.
  // It is still captured once and rechecked before report publication.
  final evidencePath = p.join(root, 'refino_evidence.json');
  if (FileSystemEntity.typeSync(evidencePath, followLinks: false) ==
      FileSystemEntityType.file) {
    try {
      final f = File(evidencePath);
      if (f.lengthSync() > 8 * 1024 * 1024)
        throw StateError('oversize evidence');
      files['refino_evidence.json'] = f.readAsStringSync();
    } catch (_) {
      limitations.add('Normalized evidence file unreadable or over 8 MiB.');
    }
  } else if (FileSystemEntity.typeSync(evidencePath, followLinks: false) !=
      FileSystemEntityType.notFound) {
    limitations.add('Normalized evidence path is not a regular file.');
  }
  return Snapshot(
    root: root,
    name: name,
    digest: dig,
    manifest: manifest,
    policy: policy,
    files: files,
    units: units,
    limitations: limitations,
    entries: entries,
    directories: dirs,
    packageNames: names,
    packageConfigPresent: config,
    complete: complete,
    workspaceRoot: workspaceRoot,
    workspaceMembers: declaredWorkspaceMembers.toList()..sort(),
  );
}
