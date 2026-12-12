/// M2 Complete Engineering Intelligence collector.
///
/// Pure Dart, read-only, deterministic analysis of project architecture,
/// SDK/YAML/packages/plugins, API/services, database/storage, Git/versioning/CI,
/// native/Web platforms, blueprint/code hotspots, test registrations, and
/// 12-attribute engineering quality evidence. Never fabricates backend,
/// runtime, or unassessed facts.
library;

import 'dart:io';

import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:path/path.dart' as p;

import '../discovery.dart';
import '../recommendations/recommendation_model.dart';
import '../semantic/semantic_engine.dart';
import 'intelligence_models.dart';

class _BlueprintVisitor extends RecursiveAstVisitor<void> {
  final String path;
  final List<String> screens = [];
  final List<String> dialogs = [];
  final List<String> widgets = [];
  final List<String> controllers = [];
  final List<String> repositories = [];
  final List<String> services = [];
  final List<String> models = [];
  final List<String> routes = [];
  final List<String> endpoints = [];
  final Set<String> httpClients = {};
  final Set<String> apiSignals = {};
  final Set<String> dbSignals = {};
  final Set<String> nativeChannels = {};
  int unitTests = 0;
  int widgetTests = 0;
  int goldenTests = 0;
  int assertions = 0;
  int complexitySum = 0;

  _BlueprintVisitor(this.path);

  @override
  void visitClassDeclaration(ClassDeclaration n) {
    final name = className(n);
    final superName =
        n.extendsClause?.superclass.toSource().split('.').last ?? '';
    final impls = [
      for (final t in n.implementsClause?.interfaces ?? const <NamedType>[])
        t.toSource().split('.').last,
    ];
    final lower = name.toLowerCase();
    if (const {
      'StatelessWidget',
      'StatefulWidget',
      'ConsumerWidget',
      'ConsumerStatefulWidget',
      'HookWidget',
    }.contains(superName)) {
      if (lower.endsWith('page') ||
          lower.endsWith('screen') ||
          lower.endsWith('view')) {
        screens.add('$path:$name');
      } else if (lower.contains('dialog') ||
          lower.contains('sheet') ||
          lower.contains('modal')) {
        dialogs.add('$path:$name');
      } else {
        widgets.add('$path:$name');
      }
    } else if (const {
          'Cubit',
          'Bloc',
          'ChangeNotifier',
          'StateNotifier',
          'Notifier',
          'AsyncNotifier',
          'GetxController',
        }.contains(superName) ||
        lower.endsWith('cubit') ||
        lower.endsWith('bloc') ||
        lower.endsWith('controller') ||
        lower.endsWith('viewmodel')) {
      controllers.add('$path:$name');
    } else if (lower.endsWith('repository') ||
        lower.endsWith('repo') ||
        impls.any((i) => i.toLowerCase().contains('repository'))) {
      repositories.add('$path:$name');
    } else if (lower.endsWith('service') ||
        lower.endsWith('client') ||
        lower.endsWith('api') ||
        lower.endsWith('datasource')) {
      services.add('$path:$name');
    } else if (!name.startsWith('_') && !superName.endsWith('State')) {
      models.add('$path:$name');
    }
    super.visitClassDeclaration(n);
  }

  @override
  void visitMethodInvocation(MethodInvocation n) {
    final m = n.methodName.name;
    final target = n.target?.toSource() ?? '';
    if (m == 'test' || m == 'testWidgets' || m == 'testGoldens') {
      if (m == 'test') unitTests++;
      if (m == 'testWidgets') widgetTests++;
      if (m == 'testGoldens') goldenTests++;
    } else if (m == 'expect' || m == 'expectLater' || m == 'verify') {
      assertions++;
    }
    if (const {
          'get',
          'post',
          'put',
          'patch',
          'delete',
          'request',
          'fetch',
        }.contains(m) &&
        (target.toLowerCase().contains('dio') ||
            target.toLowerCase().contains('http') ||
            target.toLowerCase().contains('client') ||
            target.toLowerCase().contains('api'))) {
      apiSignals.add('http_$m');
      if (n.argumentList.arguments.isNotEmpty) {
        final first = n.argumentList.arguments.first.argumentExpression;
        if (first is SimpleStringLiteral && first.value.length <= 120) {
          endpoints.add('${m.toUpperCase()} ${first.value} ($path)');
        }
      }
    }
    if (m == 'fromJson' || m == 'toJson') apiSignals.add('json_serialization');
    if (m == 'transaction' || m == 'batch') dbSignals.add('transactions');
    if (m == 'openBox' || m == 'openDatabase' || m == 'migrate') {
      dbSignals.add('db_lifecycle_$m');
    }
    if (const {'rawQuery', 'rawInsert', 'rawUpdate', 'rawDelete'}.contains(m)) {
      dbSignals.add('raw_sql');
    }
    super.visitMethodInvocation(n);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression n) {
    final type = n.constructorName.type.toSource().split('.').last;
    if (const {
      'Dio',
      'HttpClient',
      'Client',
      'IOClient',
      'GraphQLClient',
    }.contains(type)) {
      httpClients.add(type);
    }
    if (type == 'CancelToken') apiSignals.add('cancellation');
    if (type == 'InterceptorsWrapper' || type == 'QueuedInterceptorsWrapper') {
      apiSignals.add('interceptors');
    }
    if (type == 'BaseOptions') apiSignals.add('client_options');
    if (const {
      'GoRoute',
      'MaterialPageRoute',
      'CupertinoPageRoute',
      'ShellRoute',
    }.contains(type)) {
      routes.add('$path:$type');
    }
    if (const {
      'MethodChannel',
      'EventChannel',
      'BasicMessageChannel',
    }.contains(type)) {
      final first = n.argumentList.arguments.isEmpty
          ? null
          : n.argumentList.arguments.first.argumentExpression;
      if (first is SimpleStringLiteral) {
        nativeChannels.add('$type:${first.value}');
      } else {
        nativeChannels.add('$type:<dynamic>');
      }
    }
    super.visitInstanceCreationExpression(n);
  }

  @override
  void visitIfStatement(IfStatement n) {
    complexitySum++;
    super.visitIfStatement(n);
  }

  @override
  void visitForStatement(ForStatement n) {
    complexitySum++;
    super.visitForStatement(n);
  }

  @override
  void visitWhileStatement(WhileStatement n) {
    complexitySum++;
    super.visitWhileStatement(n);
  }

  @override
  void visitSwitchCase(SwitchCase n) {
    complexitySum++;
    super.visitSwitchCase(n);
  }

  @override
  void visitCatchClause(CatchClause n) {
    complexitySum++;
    super.visitCatchClause(n);
  }
}

Future<Map<String, dynamic>> _inspectPassiveGit(String root) async {
  final gitDir = Directory(p.join(root, '.git'));
  final gitFile = File(p.join(root, '.git'));
  if (!gitDir.existsSync() && !gitFile.existsSync()) {
    return {
      'available': false,
      'reason': 'No local .git metadata found in project root.',
    };
  }
  Future<String?> runGit(List<String> args) async {
    try {
      final r = await Process.run(
        'git',
        args,
        workingDirectory: root,
        runInShell: false,
      ).timeout(const Duration(seconds: 5));
      return r.exitCode == 0 ? r.stdout.toString().trim() : null;
    } catch (_) {
      return null;
    }
  }

  final branch = await runGit(['rev-parse', '--abbrev-ref', 'HEAD']);
  final head = await runGit(['rev-parse', '--short', 'HEAD']);
  final statusRaw = await runGit(['status', '--porcelain']);
  final branchesRaw = await runGit(['branch', '--format=%(refname:short)']);
  final tagsRaw = await runGit(['tag', '--sort=-creatordate']);

  final dirtyCount = statusRaw == null || statusRaw.isEmpty
      ? 0
      : statusRaw.split('\n').where((l) => l.trim().isNotEmpty).length;
  final branches = branchesRaw == null || branchesRaw.isEmpty
      ? const <String>[]
      : branchesRaw.split('\n').where((l) => l.trim().isNotEmpty).toList();
  final tags = tagsRaw == null || tagsRaw.isEmpty
      ? const <String>[]
      : tagsRaw.split('\n').where((l) => l.trim().isNotEmpty).toList();

  var strategyCandidate = 'single-branch / trunk candidate';
  if (branches.any((b) => b == 'develop' || b == 'dev') &&
      branches.any((b) => b == 'main' || b == 'master')) {
    strategyCandidate =
        'Gitflow / dual-branch candidate (observed local branches only)';
  } else if (branches.length > 1) {
    strategyCandidate =
        'Feature-branch / GitHub Flow candidate (observed local branches only)';
  }

  return {
    'available': true,
    'branch': branch ?? 'unknown',
    'detachedHead': branch == 'HEAD',
    'headShort': head ?? 'unborn',
    'dirtyFileCount': dirtyCount,
    'localBranches': branches.take(30).toList(),
    'tagCount': tags.length,
    'latestTag': tags.isEmpty ? null : tags.first,
    'branchStrategyCandidate': strategyCandidate,
    'hasGitignore': File(p.join(root, '.gitignore')).existsSync(),
    'remoteProtectionStatus': 'Not assessed (remote branch protection requires authorized provider metadata).',
  };
}

Map<String, dynamic> _inspectCiPipelines(Snapshot s) {
  final workflows = <Map<String, dynamic>>[];
  final candidates = <String>[
    for (final path in s.files.keys)
      if (path.startsWith('.github/workflows/') &&
          (path.endsWith('.yml') || path.endsWith('.yaml')))
        path,
    for (final fixed in const [
      '.gitlab-ci.yml',
      'codemagic.yaml',
      'bitrise.yml',
      'azure-pipelines.yml',
      'Jenkinsfile',
      'fastlane/Fastfile',
    ])
      if (s.files.containsKey(fixed) ||
          File(p.join(s.root, fixed)).existsSync())
        fixed,
  ]..sort();

  for (final path in candidates) {
    final text =
        s.files[path] ??
        (File(p.join(s.root, path)).existsSync()
            ? _safeReadSmall(File(p.join(s.root, path)))
            : '');
    workflows.add({
      'path': path,
      'runsAnalyze': text.contains('analyze'),
      'runsTest': RegExp(r'\b(dart|flutter)\s+test\b').hasMatch(text),
      'runsFormat': text.contains('format'),
      'hasReleaseBuild': RegExp(
        r'\b(build\s+(apk|appbundle|ipa|web)|pub\s+publish)\b',
      ).hasMatch(text),
      'pinsSdk': RegExp(r'(sdk|flutter-version)\s*:\s*["\x27]?[0-9]')
          .hasMatch(text),
    });
  }
  return {
    'workflowCount': workflows.length,
    'workflows': workflows,
    'note': workflows.isEmpty
        ? 'No CI/CD workflow file observed; missing pipeline is not a defect unless required by policy.'
        : 'Passive CI configuration inspection only; remote secret vaults and branch rules are unassessed.',
  };
}

String _safeReadSmall(File f) {
  try {
    if (f.lengthSync() > 256 * 1024) return '';
    return f.readAsStringSync();
  } catch (_) {
    return '';
  }
}

Map<String, dynamic> _inspectYamlAndSdk(Snapshot s) {
  final env = mapOf(s.manifest['environment']);
  final flutterSec = mapOf(s.manifest['flutter']);
  final assets = flutterSec['assets'] is List
      ? (flutterSec['assets'] as List).map((e) => e.toString()).toList()
      : const <String>[];
  final fonts = flutterSec['fonts'] is List
      ? (flutterSec['fonts'] as List)
            .whereType<Map>()
            .map((m) => m['family']?.toString() ?? 'unnamed')
            .toList()
      : const <String>[];
  final overrides = s.manifest['dependency_overrides'] is Map
      ? (s.manifest['dependency_overrides'] as Map).keys
            .map((e) => e.toString())
            .toList()
      : const <String>[];
  final yamlFiles = <String>[
    for (final name in const [
      'pubspec.yaml',
      'pubspec.lock',
      'analysis_options.yaml',
      'build.yaml',
      'l10n.yaml',
      'refino.yaml',
    ])
      if (s.files.containsKey(name) || File(p.join(s.root, name)).existsSync())
        name,
  ];
  // Extract Android Gradle / iOS Podfile SDK hints read-only.
  String? androidCompileSdk, androidMinSdk, iosDeploymentTarget;
  for (final gradlePath in const [
    'android/app/build.gradle',
    'android/app/build.gradle.kts',
  ]) {
    final text = s.files[gradlePath];
    if (text != null) {
      androidCompileSdk ??= RegExp(r'compileSdk(?:Version)?\s*[=\s]\s*(\d+)')
          .firstMatch(text)
          ?.group(1);
      androidMinSdk ??= RegExp(r'minSdk(?:Version)?\s*[=\s]\s*(\d+)')
          .firstMatch(text)
          ?.group(1);
    }
  }
  final podfile = s.files['ios/Podfile'];
  if (podfile != null) {
    iosDeploymentTarget = RegExp(r"platform\s*:ios\s*,\s*'([^']+)'")
        .firstMatch(podfile)
        ?.group(1);
  }
  return {
    'appVersion': s.manifest['version']?.toString(),
    'dartSdkConstraint': env['sdk']?.toString(),
    'flutterSdkConstraint': env['flutter']?.toString(),
    'hostDartSdk': Platform.version.split(' ').first,
    'yamlFilesPresent': yamlFiles,
    'declaredAssetsCount': assets.length,
    'declaredAssets': assets.take(50).toList(),
    'declaredFontFamilies': fonts,
    'dependencyOverrides': overrides,
    'androidCompileSdk': androidCompileSdk,
    'androidMinSdk': androidMinSdk,
    'iosDeploymentTarget': iosDeploymentTarget,
  };
}

Map<String, dynamic> _inspectPlatforms(Snapshot s, Set<String> dartChannels) {
  final androidNative = <Map<String, dynamic>>[];
  final iosNative = <Map<String, dynamic>>[];
  for (final entry in s.files.entries) {
    final path = entry.key;
    if (path.endsWith('.kt') || path.endsWith('.java')) {
      final parsed = _parseNativeChannels(entry.value);
      if (parsed.$1.isNotEmpty || parsed.$2.isNotEmpty) {
        androidNative.add({
          'path': path,
          'channels': parsed.$1.toList()..sort(),
          'methods': parsed.$2.toList()..sort(),
        });
      }
    } else if (path.endsWith('.swift') ||
        path.endsWith('.m') ||
        path.endsWith('.mm')) {
      final parsed = _parseNativeChannels(entry.value);
      if (parsed.$1.isNotEmpty || parsed.$2.isNotEmpty) {
        iosNative.add({
          'path': path,
          'channels': parsed.$1.toList()..sort(),
          'methods': parsed.$2.toList()..sort(),
        });
      }
    }
  }
  final webIndex = File(p.join(s.root, 'web', 'index.html'));
  final webManifest = File(p.join(s.root, 'web', 'manifest.json'));
  String? webBaseHref;
  if (webIndex.existsSync()) {
    final html = _safeReadSmall(webIndex);
    webBaseHref = RegExp(r'<base\s+href="([^"]+)"').firstMatch(html)?.group(1);
  }
  final hasPrivacyManifest = File(
    p.join(s.root, 'ios', 'Runner', 'PrivacyInfo.xcprivacy'),
  ).existsSync();

  return {
    'android': {
      'present': s.directories.contains('android'),
      'manifestPresent': s.files.containsKey(
        'android/app/src/main/AndroidManifest.xml',
      ),
      'nativeChannelFiles': androidNative,
      'buildVerified': false,
    },
    'ios': {
      'present': s.directories.contains('ios'),
      'infoPlistPresent': s.files.containsKey('ios/Runner/Info.plist'),
      'privacyManifestPresent': hasPrivacyManifest,
      'nativeChannelFiles': iosNative,
      'buildVerified': false,
    },
    'web': {
      'present': s.directories.contains('web'),
      'indexHtmlPresent': webIndex.existsSync(),
      'manifestJsonPresent': webManifest.existsSync(),
      'baseHref': webBaseHref,
    },
    'desktop': {
      'macos': s.directories.contains('macos'),
      'windows': s.directories.contains('windows'),
      'linux': s.directories.contains('linux'),
    },
    'dartPlatformChannels': dartChannels.toList()..sort(),
  };
}

/// Collect comprehensive, evidence-backed M2 Application Intelligence for any
/// Dart or Flutter package. Pure Dart, strictly read-only, zero AI.
Future<Map<String, dynamic>> collectApplicationIntelligence(
  Snapshot s, {
  SemanticScan? semantic,
  RecommendationPlan? recommendations,
  Map<String, dynamic>? reportFacts,
}) async {
  final screens = <String>[];
  final dialogs = <String>[];
  final widgets = <String>[];
  final controllers = <String>[];
  final repositories = <String>[];
  final services = <String>[];
  final models = <String>[];
  final routes = <String>[];
  final endpoints = <String>[];
  final httpClients = <String>{};
  final apiSignals = <String>{};
  final dbSignals = <String>{};
  final nativeChannels = <String>{};
  final fileComplexity = <Map<String, dynamic>>[];
  var unitTests = 0, widgetTests = 0, goldenTests = 0, assertions = 0;

  for (final u in s.source) {
    final v = _BlueprintVisitor(u.path);
    u.unit.accept(v);
    screens.addAll(v.screens);
    dialogs.addAll(v.dialogs);
    widgets.addAll(v.widgets);
    controllers.addAll(v.controllers);
    repositories.addAll(v.repositories);
    services.addAll(v.services);
    models.addAll(v.models);
    routes.addAll(v.routes);
    endpoints.addAll(v.endpoints);
    httpClients.addAll(v.httpClients);
    apiSignals.addAll(v.apiSignals);
    dbSignals.addAll(v.dbSignals);
    nativeChannels.addAll(v.nativeChannels);
    unitTests += v.unitTests;
    widgetTests += v.widgetTests;
    goldenTests += v.goldenTests;
    assertions += v.assertions;
    if (u.production) {
      final lineCount = '\n'.allMatches(u.text).length + 1;
      fileComplexity.add({
        'path': u.path,
        'lines': lineCount,
        'branchComplexity': v.complexitySum,
      });
    }
  }
  fileComplexity.sort(
    (a, b) =>
        (b['branchComplexity'] as int).compareTo(a['branchComplexity'] as int),
  );

  // Detect Database & Storage technologies from direct/dev dependencies & lockfile.
  final allDeps = {...s.deps.keys, ...s.devDeps.keys};
  for (final pkg in const [
    'dio',
    'http',
    'chopper',
    'retrofit',
    'graphql',
    'graphql_flutter',
    'web_socket_channel',
  ]) {
    if (allDeps.contains(pkg)) httpClients.add(pkg);
  }
  const dbPackages = <String, String>{
    'hive': 'Hive (local NoSQL)',
    'hive_ce': 'Hive CE (local NoSQL)',
    'sqflite': 'SQLite / sqflite',
    'sqlite3': 'SQLite3 FFI',
    'drift': 'Drift (typed SQLite)',
    'floor': 'Floor (SQLite ORM)',
    'shared_preferences': 'Shared Preferences (key-value)',
    'flutter_secure_storage': 'Flutter Secure Storage (Keychain/Keystore)',
    'cloud_firestore': 'Cloud Firestore (remote NoSQL)',
    'mongo_dart': 'MongoDB (direct Dart driver)',
    'isar': 'Isar (local NoSQL)',
    'objectbox': 'ObjectBox (local DB)',
    'sembast': 'Sembast (local NoSQL)',
    'realm': 'Realm (local DB)',
  };
  final detectedStorage = <Map<String, dynamic>>[
    for (final e in dbPackages.entries)
      if (allDeps.contains(e.key))
        {
          'package': e.key,
          'technology': e.value,
          'scope': s.deps.containsKey(e.key) ? 'direct' : 'dev',
        },
  ];

  // Detect Architecture & State Management patterns with explicit evidence.
  const statePackages = <String, String>{
    'flutter_bloc': 'BLoC / Cubit',
    'bloc': 'BLoC / Cubit',
    'provider': 'Provider',
    'flutter_riverpod': 'Riverpod',
    'riverpod': 'Riverpod',
    'get': 'GetX',
    'mobx': 'MobX',
    'signals': 'Signals',
  };
  const diPackages = <String, String>{
    'get_it': 'GetIt service locator',
    'injectable': 'Injectable codegen DI',
    'kiwi': 'Kiwi DI',
    'riverpod': 'Riverpod DI',
  };
  final statePatterns = [
    for (final e in statePackages.entries)
      if (allDeps.contains(e.key)) {'package': e.key, 'pattern': e.value},
  ];
  final diPatterns = [
    for (final e in diPackages.entries)
      if (allDeps.contains(e.key)) {'package': e.key, 'pattern': e.value},
  ];

  final gitInfo = await _inspectPassiveGit(s.root);
  final ciInfo = _inspectCiPipelines(s);
  final sdkYaml = _inspectYamlAndSdk(s);
  final platforms = _inspectPlatforms(s, nativeChannels);

  // 12-attribute Engineering Quality summary strictly bound to real evidence.
  final qualityAttributes = [
    {
      'attribute': 'Maintainability',
      'status': 'partial',
      'evidence':
          '${fileComplexity.length} production files analyzed for complexity & naming.',
    },
    {
      'attribute': 'Modularity',
      'status': 'partial',
      'evidence':
          '${(reportFacts?['modules'] as List?)?.length ?? 0} modules, ${(reportFacts?['moduleEdges'] as List?)?.length ?? 0} literal edges.',
    },
    {
      'attribute': 'Testability',
      'status': unitTests + widgetTests + goldenTests > 0
          ? 'partial'
          : 'not_assessed',
      'evidence':
          '$unitTests unit, $widgetTests widget, $goldenTests golden test registrations ($assertions assertions); runtime coverage requires LCOV.',
    },
    {
      'attribute': 'Reliability',
      'status': 'partial',
      'evidence': 'Static lifecycle, null-safety and async-gap checks evaluated; runtime crash telemetry absent.',
    },
    {
      'attribute': 'Security',
      'status': 'partial',
      'evidence': 'Static secret, TLS, taint & manifest checks run; backend & penetration testing outside static scope.',
    },
    {
      'attribute': 'Performance',
      'status': 'partial',
      'evidence': 'Static build/list/loop risks inspected; real frame timing & CPU/memory require profile evidence.',
    },
    {
      'attribute': 'Scalability',
      'status': 'not_assessed',
      'evidence': 'Client-side static structure only; server/load scalability requires runtime & backend evidence.',
    },
    {
      'attribute': 'Reusability',
      'status': 'partial',
      'evidence':
          '${widgets.length} reusable widget candidates, ${repositories.length} repositories, ${services.length} services inventoried.',
    },
    {
      'attribute': 'Extensibility',
      'status': 'partial',
      'evidence':
          '${statePatterns.length} state pattern(s), ${diPatterns.length} DI package(s), ${repositories.length} repository abstraction(s).',
    },
    {
      'attribute': 'Portability',
      'status': 'partial',
      'evidence':
          'Observed platforms: Android=${s.directories.contains('android')}, iOS=${s.directories.contains('ios')}, Web=${s.directories.contains('web')}.',
    },
    {
      'attribute': 'Resilience',
      'status': 'partial',
      'evidence':
          'API signals: ${apiSignals.isEmpty ? 'none statically observed' : (apiSignals.toList()..sort()).join(', ')}.',
    },
    {
      'attribute': 'Observability',
      'status': 'not_assessed',
      'evidence':
          'Crash reporting & telemetry require runtime/scenario evidence.',
    },
  ];

  // Evidence-backed positive observations (never claiming pass from missing checks).
  final strengths = <Map<String, dynamic>>[];
  if (semantic != null &&
      semantic.resolvedPaths.isNotEmpty &&
      semantic.resolvedPaths.length == s.units.length) {
    strengths.add({
      'area': 'Type Resolution',
      'detail':
          'All ${semantic.resolvedPaths.length}/${s.units.length} inventoried Dart units resolved cleanly through the embedded analyzer.',
    });
  }
  if (repositories.isNotEmpty) {
    strengths.add({
      'area': 'Data Abstraction',
      'detail':
          '${repositories.length} repository class(es) inventoried separating data access declarations from UI files.',
    });
  }
  if (unitTests + widgetTests + goldenTests > 0) {
    strengths.add({
      'area': 'Automated Test Suite Present',
      'detail':
          '${unitTests + widgetTests + goldenTests} test registration(s) observed across project test files (execution requires opt-in capture).',
    });
  }
  if (ciInfo['workflowCount'] as int > 0) {
    strengths.add({
      'area': 'CI/CD Configuration Present',
      'detail':
          '${ciInfo['workflowCount']} CI workflow file(s) observed in repository.',
    });
  }

  return {
    'schema': intelligenceSchemaVersion,
    'project': s.name,
    'snapshot': s.digest,
    'projectType': s.flutter ? 'Flutter' : 'Dart',
    'architecture': {
      'layoutCandidate':
          recommendations?.context['layoutCandidate'] ?? 'unclassified',
      'featureFolders': recommendations?.context['featureFolders'] ?? const [],
      'layerFolders': recommendations?.context['layerFolders'] ?? const [],
      'statePatterns': statePatterns,
      'diPatterns': diPatterns,
      'repositoryCount': repositories.length,
    },
    'sdkAndYaml': sdkYaml,
    'apiServices': {
      'httpClients': httpClients.toList()..sort(),
      'endpointCandidates': endpoints.take(100).toList(),
      'signals': apiSignals.toList()..sort(),
      'clientSideOnlyNote': 'Static client-side HTTP/API inventory only; backend implementation, auth server behavior and scalability cannot be inferred from Dart source.',
    },
    'databaseStorage': {
      'detectedTechnologies': detectedStorage,
      'signals': dbSignals.toList()..sort(),
      'note': detectedStorage.isEmpty
          ? 'No direct local/remote database Dart package declared in pubspec.yaml; API-mediated backend databases are outside static Dart visibility.'
          : 'Static storage declarations observed; query plans, latency and server-side security require separate runtime/backend evidence.',
    },
    'git': gitInfo,
    'ciCd': ciInfo,
    'platforms': platforms,
    'blueprint': {
      'screens': screens.take(100).toList(),
      'dialogs': dialogs.take(100).toList(),
      'widgets': widgets.take(150).toList(),
      'controllers': controllers.take(100).toList(),
      'repositories': repositories.take(100).toList(),
      'services': services.take(100).toList(),
      'models': models.take(150).toList(),
      'routes': routes.take(100).toList(),
    },
    'codeIntelligence': {
      'topComplexityFiles': fileComplexity.take(15).toList(),
      'incompleteFlowFunctions':
          semantic?.extended['incompleteFlowFunctions'] ?? 0,
      'totalFlowFunctions': semantic?.extended['flowFunctions'] ?? 0,
    },
    'testing': {
      'testFiles': s.units
          .where(
            (u) =>
                u.path.startsWith('test/') ||
                u.path.startsWith('integration_test/'),
          )
          .length,
      'unitTestRegistrations': unitTests,
      'widgetTestRegistrations': widgetTests,
      'goldenTestRegistrations': goldenTests,
      'assertionCount': assertions,
      'executionVerified': false,
    },
    'qualityAttributes': qualityAttributes,
    'strengths': strengths,
  };
}

(Set<String>, Set<String>) _parseNativeChannels(String source) {
  final channels = <String>{};
  final methods = <String>{};
  for (final m in RegExp(
    r'(?:FlutterMethodChannel|MethodChannel|FlutterEventChannel|EventChannel|FlutterBasicMessageChannel|BasicMessageChannel)\s*\([^)]*["\x27]([A-Za-z0-9_./:-]+)["\x27]',
  ).allMatches(source)) {
    final v = m.group(1);
    if (v != null && v.isNotEmpty) channels.add(v);
  }
  for (final m in RegExp(
    r'methodChannelWithName:\s*@"([^"]+)"',
  ).allMatches(source)) {
    final v = m.group(1);
    if (v != null && v.isNotEmpty) channels.add(v);
  }
  for (final m in RegExp(
    r'(?:call\.method\s*==\s*|"([A-Za-z0-9_.-]+)"\s*->|case\s+"([A-Za-z0-9_.-]+)"\s*:)',
  ).allMatches(source)) {
    final v = m.group(1) ?? m.group(2);
    if (v != null && v.isNotEmpty) methods.add(v);
  }
  return (channels, methods);
}
