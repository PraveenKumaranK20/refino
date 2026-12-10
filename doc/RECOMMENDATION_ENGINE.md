# Refino Alpha 3 — Recommendation Engine

Status: source implementation prepared, SDK/behavior verification pending. Phase 1 only.

## Contract

The recommendation engine receives a captured `Snapshot` and selected `RuleOutcome`s. It never executes changes, calls a model, downloads dependencies, or performs validation automatically. Existing detector classifications and evidence are preserved. Every emitted finding receives review-only advice. Partial, unassessed and error outcomes receive separate evidence tasks; not-applicable outcomes are not presented as defects. The absence of findings is not a clean bill of health.

## Implementation modules

| File | Responsibility |
|---|---|
| recommendation_model.dart | Typed action, evidence task and plan contracts |
| solution_registry.dart | Embedded 124-rule solution knowledge and inherited research links |
| context_engine.dart | Literal import/export relationships, layout and dependency context, representative cycle path |
| structural_engine.dart | Naming and folder proposals, collision checks, reference previews, abstention |
| specialized_engine.dart | Lifecycle, package, shared ownership, asset and cycle recommendations |
| recommendation_engine.dart | Deduplication, grouping, root cause qualification, ordering, conflict handling and evidence tasks |

The source does not use a separate file per conceptual module. Closely related functions share these six files to avoid unnecessary abstractions. `knowledge/recommendations.json` is the maintainable source; regenerate the embedded registry with `dart run tool/generate_solution_registry.dart` from the package root. Inherited references come from Master Engineering Research v1.0; they are not a fresh source audit.

## Supported contextual routes

| Rule IDs | Contextual logic | Limit |
|---|---|---|
| D09-01, A04-01, A04-02, A05-01 | Normalize name, derive single primary class name, find existing sibling role folder, merge same-file findings, preview known import/export URI updates | Syntactic role; no resolved symbols, no executable patch |
| A05-02 | Folder casing candidate and known Dart descendants/importers | Directory-wide moves blocked for manual review |
| F03-01, F03-02, F04-02, F08-01, D06-02 | Match AST field at finding location, derive cleanup call with actual identifier | Ownership and lifecycle semantics require verification; no insertion |
| A01-03 | Actual directed cycle path, not a sorted list of SCC nodes | Conditional alternatives unioned; no runtime impact inferred |
| A06-02 | Feature owner candidate from literal incoming and outgoing references | No automatic relocation or architecture migration |
| E01-01 | Observed direct production import, manifest and local package config | Version selection/solver not performed |
| E01-03, E02-01, E02-02 | Known package, literal reference inventory and explicit review guidance | No proof of unused dependency, no package removal |
| P05-01 | Missing path with case-insensitive file matches | Generation and asset semantics require approval and build |
| All other rule IDs | Rule-specific knowledge, existing detector advice, evidence, exceptions, reference links and validation guidance | No generic claim of advanced contextual solution for all rules |

## Planning and safety

Same-source naming/placement findings merge into one destination. Existing collisions (including case-insensitive), multiple proposed identical destinations, ancestor/descendant overlap and relocation of known importers block conflicting previews. Incomplete inventory, unsafe path syntax, generated references and libraries with part/part-of also block file moves. Directory moves are always manual review. Case-only renames carry a separate flag; implementation is left to the developer. The literal reference preview is not a replacement for resolved refactoring, build references, external consumers or generated code. No raw source snippets are copied by the new engine, but identifiers, paths and dependency names remain confidential. Prior detector evidence is preserved and subject to its existing limits.

Ordering is ordinal: review actions, observations, blocked actions; severity within a bucket, then confirmed detector classification and stable location/ID. Relocation actions depend on reviewing other findings on their source path first; any approved edit requires a new snapshot and new preview. This is not an optimal scheduling claim. Effort is explicitly unestimated; risk labels are review indicators, not calibrated probabilities. Root causes are qualified and never presented as proven beyond the detector evidence.

## Execution

```bash
dart run refino
dart run refino --structure
dart run refino --architecture --structure --naming
dart run refino --fix-preview
dart run refino --structure --fix-preview
```

`--fix-preview` runs the selected standard analysis and writes a separate `fix_preview__<scope>` report, not a source modification. `--deep` remains reserved. All normal audits also include the plan. `recommendations.json` is the structured action/evidence plan; `findings.json` embeds the same plan in `recommendationPlan`. HTML displays the plan and evidence tasks; Markdown is a readable implementation checklist; PDF adds a flowing recommendation section. Reports are generated by Dart at execution time. PDF scale/rendering and compatibility still need real SDK testing.

## Example (illustrative, not executed)

`lib/widgets/BadName.dart` declares a single `PaymentService`, and `lib/services/` exists. The supported checks may yield D09-01, A04-01 and A04-02. One review candidate targets `lib/services/payment_service.dart`. An observed package import in `lib/main.dart` gets a literal URI preview. If the destination already exists, the plan is blocked. If the file has a part library or a generated importer, the plan is blocked. No source file moves automatically.

## Open engineering work

- Run SDK compilation, analyzer checks and all tests; validate reports and dependency constraints on Windows and Flutter projects.
- Expand semantic identity, ownership, inheritance, control-flow, native and build reference analysis. Broader context-aware code suggestions and true executable patches are not implemented.
- Develop raw external-evidence collectors, authenticated provenance, robust workload profiling and calibrated benchmarks. Recommendation gaps remain for insufficient data.
- Evaluate report size, memory and page count at realistic large-project scales. No claim of full contract fulfillment, production readiness or publishability.
