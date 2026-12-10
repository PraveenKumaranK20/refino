// Maintainer-only generation. Run from the Refino package root.
import 'dart:convert';
import 'dart:io';

void main() {
  final catalog =
      jsonDecode(File('knowledge/catalog.json').readAsStringSync()) as Map;
  final knowledge = jsonDecode(
    File('knowledge/recommendations.json').readAsStringSync(),
  ) as Map;
  final ids = (catalog['rules'] as List).map((x) => (x as Map)['id']).toSet();
  final rules = knowledge['rules'] as Map;
  if (ids.length != rules.length || !ids.every(rules.containsKey))
    throw StateError('Registry and catalog IDs must match exactly.');
  for (final r in rules.values) {
    if (r is! Map ||
        [
          'title',
          'requiredFacts',
          'exceptions',
          'guidance',
          'validation',
          'references',
        ].any((key) => !r.containsKey(key) || r[key] == null))
      throw StateError('Incomplete solution entry.');
  }
  final raw = jsonEncode(rules);
  if (raw.contains("'''"))
    throw StateError('Unsupported raw Dart string delimiter in registry.');
  File('lib/src/recommendations/solution_registry.dart').writeAsStringSync(
    "// Generated from knowledge/recommendations.json. Do not edit independently.\nimport 'dart:convert';\n\nconst solutionJson = r'''$raw''';\nfinal solutionRegistry = (jsonDecode(solutionJson) as Map<String,dynamic>).map(\n  (key, value) => MapEntry(key, (value as Map).cast<String,dynamic>()));\n",
  );
  stdout.writeln('Generated ${rules.length} solution entries.');
}
