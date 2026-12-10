# Refino v0.1.0-alpha.7.1 — Extended Semantic Intelligence

## Purpose and scope
This is revision 1 of Alpha 7, not Alpha 8 and not a verified release. The existing 124 rule contracts, 36 evidence routes and 124 recommendation entries are retained. The original Alpha 7 enhanced 14 rules; this revision exposes 27 bounded semantic routes (13 additional). All results are source-level candidates unless an independent existing SDK diagnostic establishes otherwise. No application edits, AI, runtime/device capture or new mandatory commands.

## Architecture and implementation
`semantic_engine.dart` retains the pinned Analyzer 7.7.1 resolved-element index. It now records caller identity and retains successfully resolved ASTs for a second pass. `extended_flow.dart` explores bounded structured paths and tracks alias identities, sensitive-value provenance, observed cleanup, escapes, suspension and mounted guards. `extended_semantics.dart` computes local candidate dispatch, bounded helper summaries, additional typed rule checks and symbol reachability. JSON/HTML/PDF/Markdown use the shared semantic facts. The recommendation engine adds candidate dispatch callers to affected-file review, and package review includes resolved references as well as literal imports.

| Requested task | Implemented source scope | Limits |
|---|---|---|
| Control-flow graph | Modeled successor edges, branches, returns, throws, zero/one loop iterations, switch member candidates, catch and finally approximations | Not a compiler CFG; labels, patterns, short-circuit side effects, full loop conditions/updates and exception precision incomplete |
| Data flow | Assignment/overwrite, limited declaration alias identity, simple taint propagation, async guard state | No SSA, general reaching definitions, heap/field-sensitive points-to, numeric or relational domains |
| Interprocedural | Six bounded rounds of direct single-expression parameter forwarding, sink wrappers and same-receiver cleanup summaries; static cross-file paths | Not arbitrary argument/return effects, recursion fixed point or callback execution |
| Dynamic dispatch | Candidate concrete local methods using resolved receiver ancestry, names and visibility; no super/static expansion | Not exact targets, mixin resolution or runtime dispatch closure |
| Ownership/escape | Inline owned State resource, assignment/return/argument escape observations, cleanup exit candidates, local aliases | No complete points-to, transfer, late-init, borrowed-resource or exceptional lifetime proof |
| Taint | Exact opt-in resolved source and storage sink identities; assignments, interpolation/concatenation and forwarding/sink helpers | No general sanitizer proof, arbitrary transformations, external summaries or complete vulnerability detection |
| Reachability | Explicit configured main roots, reference/static/candidate-dispatch edges, private function inventory | Not whole-program liveness; generated callbacks, reflection, FFI, implicit registrations and external clients unknown |
| State management | Framework subtype roles, observed resolved field writes, exact versioned adapter ancestry/cleanup review | No full state graph or state transition proof |
| Architecture/responsibility | Framework role combinations, exact configured boundary call paths, resolved import/reference impact | Business responsibility, architectural pattern and cohesion still require review |
| Recommendations | Related candidate dispatch callers, resolved package consumers, conditional lifecycle guidance | No automated rename/move/patch, no full refactoring proof |
| Coverage mapping | All 124 reviewed individually in `knowledge/semantic_review.json` and `docs/SEMANTIC_CONTRACT_REVIEW.md` | 27 semantically enriched routes remain bounded; review does not certify others |
| Regression tests | 26 authored tests plus 388 expected inherited registrations | Tests not run; SDK unavailable |

## Rules and command integration
`dart run refino` includes semantic collection by default with a supported resolved package configuration. Focused commands retain their original behavior; `--quick` and `--skip-sdk` omit resolved analysis. The 27 semantic route IDs are listed in `knowledge/semantic_routes.json`. The legacy syntax fallback remains for unresolved units. Previously replaced syntax heuristics are retained if the extended analysis fails. Absence of a candidate is not a proof of correctness. If resolution fails or is capped, the report remains partial/not assessed. An extended-analysis exception discards that pass's new issues and dispatch candidates and reports an error.

## Opt-in policy
The following keys can appear under `engineering` in `refino.yaml` (legacy top-level fallback for these keys). Values are exact library/declaration keys, not regular expressions. Examples must be replaced with approved project identities. A source/sink key denotes a declared sensitive producer or unapproved storage destination, not a secret value.

```yaml
engineering:
  application_entrypoints: [lib/main.dart]
  semantic_taint_sources: ['package:my_app/security.dart#readSecret']
  semantic_taint_sinks: ['package:my_app/storage.dart#Storage.write']
  semantic_persistence_calls: ['package:my_app/storage.dart#Storage.write']
  semantic_business_calls: ['package:my_app/domain.dart#calculate']
```

Local library identities are normalized to package URIs where possible. Method keys include their declaring class, not merely a textual receiver. For helper chains, only positional one-expression/one-return shapes are modeled. Missing policy means no policy-based finding. Values, literals and secrets are not exported by these new routes.

## Limits and budgets
Base indexing retains the original 2,500-unit and 100,000-fact limits. Extended flow: up to 2,000 function bodies, 64 paths per block, 8,000 operations per analyzed function, 1,500 recorded edges per function, 20,000 edge-record budget and 300 exported function graphs; candidate dispatch comparison limit 100,000 and 5,000 recorded sites; entry-point walk 10,000 nodes and boundary call walks 10,000 visits. Summary collection caps at 2,000 bodies and six propagation rounds. Truncation, unsupported constructs and missing inputs are not passes. Exported graph entries use project-local IDs and offsets, not captured argument values. Report summaries and detail lists remain bounded; JSON retains the bounded graph data.

## Validation and acceptance
Run `dart pub get`, `dart analyze`, `dart test` (including `test/extended_semantic_test.dart`) and `tool/verify.ps1` on Windows or `tool/verify.sh` on POSIX. Then audit a real Dart and a real Flutter consumer. Confirm exact pinned Analyzer API compatibility, positive/negative/unknown fixtures, no duplicate or unsafe recommendations, actual generated report rendering, and realistic runtime/cap behavior. Test cross-file polymorphism, callbacks, loops, exception paths, generated code, part files and real Flutter framework imports. Confirm sensitive values never appear in reports. Compare false positive/negative rates on representative projects before declaring completion. The source revision is not an acceptance-test result.

## Explicitly open
General full CFG/data-flow, dynamic dispatch closure, general interprocedural effect propagation, heap alias/escape analysis, comprehensive taint/sanitizer tracking, complete declaration liveness and richer framework/domain-specific inference are not fully implemented. The 124-contract ledger distinguishes checks where these are applicable. Do not move these to a "verified complete" status until the actual SDK, tests, corpus and benchmarks support it. Phase 2 stays deferred.
