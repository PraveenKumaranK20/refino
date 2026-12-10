# Dart technical spike — source implementation

Target: prove one complete local command path (discover -> AST and diagnostics -> rule findings -> coverage -> report -> history). No AI.

| Rule | Implementation boundary | Validation |
|---|---|---|
| D01-01 | Embedded analyzer diagnostics with unverified options parity; opt-in host SDK machine parser | Invalid assignment fixture; machine escape fixture; host SDK smoke still pending |
| D09-01 | Dart basename lower_case_with_underscores, generated suffix exclusion | Bad, good, generated names fixture |
| A04-01 | Single primary public class, derived snake_case filename; candidate only | Good, bad, multi-type fixture |
| E01-01 | Production import/export literal, declared dependency section, package_config inventory | Dev-only imported dependency and ignored test import fixture |
| P05-01 | Literal assets/fonts; existing file/directory and explicit generated exception; missing paths candidate | Existing, missing, generated asset fixture |

The source implementation is complete for the spike pipeline. The spike **verification gate is open**: no SDK installed in authoring environment; no Dart compilation, analyzer run, dependency resolution, tests, PDF rendering through Dart, or Windows smoke run occurred. The source and tests must first run on a supported SDK; resolve any API and dependency incompatibilities before extending the rule engine or publishing.

Official references used to choose the entry-point and library APIs:
- https://dart.dev/tools/dart-run
- https://dart.dev/tools/pub/package-layout
- https://dart.dev/tools/dart-analyze
- https://pub.dev/packages/analyzer/versions/7.7.1
- https://pub.dev/documentation/analyzer/latest/dart_analysis_utilities/parseString.html
- https://pub.dev/packages/pdf

The analyzer pin is provisional. Review the installed Dart SDK, Flutter `flutter_test` constraints, common generators, and language features before selecting a released SDK support matrix.
