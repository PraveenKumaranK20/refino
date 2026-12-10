# Refino — Advanced Semantic Analysis

**Release:** 0.1.0-alpha.7 | Phase 1 | source implementation, SDK verification pending

## 1. Purpose and scope

The earlier engine detects syntactic patterns and literal import/export relationships. Alpha 7 adds a project-local resolved-unit adapter using the pinned Analyzer 7.7.1 public AST and legacy element/type APIs. It does not train or call an AI model. The existing rule catalog, solution knowledge and evidence route definitions remain unchanged. This is a bounded source milestone, not certification of complete semantic rule contracts.

## 2. Pipeline

1. Discover project and immutable source snapshot; require a supported local package configuration.
2. Open an embedded `AnalysisContextCollection`. Index only inventoried, parseable files belonging to analyzed contexts. Resolve a unit via `getResolvedUnit`; require matching content and no analyzer error-severity diagnostics before considering that file indexed. No package installation, build, device launch or external SDK process is initiated by this adapter.
3. Derive canonical declaration identities from project-relative declaration file, offset, element kind and name; normalize synthetic property accessors to their underlying variable where available. Extract variable type/return type and nullability, local reference sites, direct statically resolved executable invocation targets and transitive local inheritance relationships. Count typed identifiers (not all expressions). External package use is counted only where a resolved reference identifies a package library URI.
4. Run bounded semantic checks and feed findings into existing rule IDs. On indexed files, eight earlier name-only patterns are superseded by typed routes. Other patterns remain available; unresolved files and truncated runs retain syntax fallback. A missing semantic finding is never proof of absence of a risk.
5. Build report and recommendations; compare source snapshot before publication using inherited snapshot verification. Record semantic status and limits; do not rewrite application files.

## 3. Rule integration matrix

| ID | Semantic enrichment | Limit |
|---|---|---|
| D05-01 | Future-returning invocation used as statement in an async body | Candidate only; intentional fire-and-forget/lint policy unknown |
| D06-01 | Resolved JSON decoding on a possible static path from build | No proof of actual workload or main isolate |
| D06-02 | ReceivePort inline allocation in State-like owner and observed close | Other scoped owner patterns remain syntactic |
| F03-01 | Framework resource subtype, inline field and same-field cleanup observation | No all-path lifecycle or exclusive ownership proof |
| F03-02 | Resolved stream listen/subscription and cancel observation | No cancellation completion guarantee |
| F03-03 | Framework controller construction directly in build | No dynamic callbacks or transitive resource escape |
| F04-02 | Resolved lifecycle listener and dispose observation | No all-path disposal proof |
| F06-01 | Actual State.setState direct call on same receiver in build | Does not model indirect mutation or callbacks |
| F08-01 | Resolved AnimationController and same-field disposal observation | Ownership may transfer |
| F09-02 | Direct await/straight-line setState plus recognized mounted-return guard | Other branches/loops/try-finally remain unknown; legacy heuristic retained |
| P01-02 | Resolved dart:io synchronous operations on a potential static build call path | No measurement, dynamic dispatch, scheduling or isolate proof |
| A01-01 | Resolved reference crossing configured path boundary, including barrel exports | Policy required; candidates, not automatic architecture migration |
| A04-02 | Resolved Widget/GetxController/Bloc/Cubit subtype informs folder candidate | Existing sibling role folder required; business responsibility unknown |
| A08-02 | Adds observed semantic references to configured-root literal reachability graph | Reachability is a conservative file graph, not whole-program dead-code proof |

The original `A08-01` analyzer diagnostic route continues to report private unused declarations under analyzer semantics. No new unused-public-API/deletion inference is introduced. Existing semantic diagnostics remain separate from resolved heuristic candidates.

## 4. Type and reference model

- Symbol identity: `path:offset:kind:name`, valid within one snapshot. It is not a durable identity across renames or edits.
- Reference: source path, offset, canonical local symbol identity, identifier/type/constructor kind. A static reference does not prove runtime use.
- Call: caller symbol, target symbol, path and offset. JSON exports local call targets only; external target information is consumed internally for rule matching. Static virtual targets are not concrete runtime dispatch targets. Nested closures are not attributed to the enclosing method's directly executed call path.
- Inheritance: project-local transitive superclass/mixin/interface relationships from analyzer's `allSupertypes`. Framework role hints use resolved type ancestry plus package library URI; these are not proof of architecture or business purpose.
- Resolved type display text and nullability are metadata for variables and return types, not full program data-flow values. No argument values or raw source are exported by the semantic adapter.
- Package references: package names and project-relative source files with observed resolved reference sites. No observed site does not establish non-use (build tooling, native plugins, generated code, dynamic access).

## 5. Bounded flow and ownership

The lifecycle analysis checks inline allocations and cleanup calls on the identical resolved field, including final local aliases initialized directly from that field. It recognizes shadowing and excludes constructor-injected resources from the inline allocation pattern. A cleanup observation anywhere in the class prevents this missing-cleanup candidate; this is intentionally conservative and can miss a leak if the cleanup is never called or is conditional. A mutable field may be replaced, transferred or borrowed later. The report asks for ownership and lifecycle validation rather than generating an unconditional patch.

The async check recognizes standalone direct awaits or one awaited local initializer and an immediate `if (!mounted) return;` / single-return block with a resolved State getter. It resets on unfamiliar statements and does not build a general CFG or path-sensitive data-flow lattice. Legacy broader F09-02 heuristics remain available as candidates. The potential build call-path traversal follows static local executable targets with a visit budget and does not model callback execution or dynamic overrides.

## 6. Commands and output

```bash
dart run refino
dart run refino --architecture
dart run refino --structure
dart run refino --performance
dart run refino --skip-sdk
dart run refino --quick
```

Default full audit resolves semantic units when local package configuration is available. Selected relevant focused audits may also collect the shared index. `--skip-sdk` and `--quick` bypass semantic indexing and diagnostics. `--deep` remains unavailable until Phase 2. No new mandatory setup or commands. A real project must already have dependency resolution available from its normal SDK workflow.

The HTML inventory includes the semantic coverage summary; the architecture section includes resolved file-reference pairs and up to 500 call and inheritance rows per table, with the entire bounded index in `findings.json` under `reportFacts.semanticAnalysis`. PDF and Markdown include summary metrics and limitations. Recommendation affected-file lists include known resolved reference sites (e.g. consumers through barrel exports); literal import rewrite previews remain bounded, review-only. The report's conformance metric does not treat semantic partial checks as passes. Historical comparison remains restricted to compatible fully evaluated methods.

## 7. Safety and resource limits

- Up to 2,500 indexed/attempted units, 100,000 tracked graph/evidence facts, 5,000 call-path visits, 45 seconds per resolved-unit request and approximately four-minute collection-loop budget. These are best-effort limits, not a hard process timeout. Analyzer context initialization/disposal and an individual AST walk are not forcibly interrupted.
- Resolve only inventoried source and supported package context. Workspace resolution is not supported by the adapter. Units with analyzer errors or content mismatches are excluded. Failed or incomplete resolution remains explicit. Related external SDK/package source is read by analyzer as required, not hashed in the project snapshot; its provenance is not independently verified.
- No execution of application code or external model, no network call in the semantic adapter, no automatic edits. The inherited `--allow-execution` option can separately run host analyzer with explicit permission; analyzer and SDK compatibility remain untested.
- Report paths, symbol names and types may be proprietary; keep reports local. Never infer that absence of a finding proves correctness or that a recommendation is safe to apply without review.

## 8. Validation gates

23 additional test registrations cover missing context, skip, aliases, same-name targets, inheritance, constructors, closure attribution, invalid units, Future statements, synthetic Flutter fixture identity, borrowed/shadowed resources, final local alias cleanup, inferred type/nullability, mounted guards, cross-file build helper paths, configured boundaries, role suggestions, recommendation affected files, privacy and HTML/Markdown summaries. Flutter fixtures are intentionally tiny mock packages and are not real framework validation.

Run `dart pub get`, `dart analyze`, `dart test` using the installed Dart/Flutter SDK, then run a real Flutter consumer. The package is unpublished. These tests have not run in the authoring environment. Exact pinned analyzer API compatibility must be confirmed by compilation.

## 9. Explicitly unfinished advanced analysis

General CFG, SSA/data-flow and path-sensitive proof; dynamic dispatch target sets, callback/event and isolate reachability; complete interprocedural resource ownership/escape analysis; reflection, platform/FFI/generated registries and public API liveness; automatic proof of unused packages; full architecture classification and semantic patch generation; large-project benchmark and measured false-positive/negative reduction. These are not represented as complete or verified. Autonomous device/runtime capture is a separate remaining milestone.

## 10. Technical references

- https://pub.dev/packages/analyzer/changelog (pinned analyzer's legacy V1 deprecation and migration history).
- https://github.com/dart-lang/sdk/blob/3.8.1/pkg/analyzer/lib/dart/element/element.dart (reference for legacy element model; SDK source tag is not asserted to equal analyzer 7.7.1).
- https://github.com/dart-lang/sdk/blob/3.8.1/pkg/analyzer/lib/dart/element/type.dart (reference for Dart type model).
- https://github.com/dart-lang/sdk/blob/3.8.1/pkg/analyzer/lib/src/dart/ast/ast.dart (reference for public AST interfaces exported by analyzer).
