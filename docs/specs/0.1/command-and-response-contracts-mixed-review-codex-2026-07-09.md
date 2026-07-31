# S02 Command and Response Contracts – Code and Gap Review

## Executive Summary

S02's implementation satisfies the declared command registration, dispatch, context, response, error, transport-seam, and latency behaviors. Two review proof gaps were remediated and regression-tested; malformed JSON behavior remains an upstream contract decision.

- Review mode used: `mixed`
- Resolved chain: `code,gap`
- Code readiness: **Ready** – 0 open CRITICAL, HIGH, MEDIUM, or LOW findings
- Gap verdict: **PASS**
- Overall readiness: **Ready**
- Findings Filter: Applied inline severity calibration (Findings Filter skipped: no Critical findings and <=5 total).
- Fan-out: Triggered by changed tests/public APIs, but unavailable because all agent slots were occupied; code, gap, Critic, test-contract, and boundary passes ran inline.
- Report location: tier 2 spec-directory match.

## Scope

Primary implementation:

- `packages/tauriel_core/lib/src/command.dart`
- `packages/tauriel_core/lib/src/response.dart`
- `packages/tauriel_core/lib/src/app.dart`: `CommandRegistry` ownership/registration, `_commands.freeze()`, command-slot registration, and `_handleCommand` only
- `packages/tauriel_core/lib/tauriel_core.dart`: S02 public exports only
- `packages/tauriel_core/test/command_contract_test.dart`

Requirements baseline: `docs/specs/0.1/s02-command-and-response-contracts.md`. Concurrent S01 lifecycle/route-seam internals, S03 page/Trellis behavior, and S04 SSE behavior in shared files were excluded except as neighboring slot-boundary evidence.

## Context

Intent Context: S02 FIS Intent, OC01–OC04, S01–S05, Structural Criteria, Work Areas, Non-Goals, and explicit S03/S04/S06/S08 deferrals; its inlined Required Context from `plan.json` and `prd.md`; ADR-001 and ADR-004 Deeper Context anchors.

Project Rules Context: `AGENTS.md`; `CLAUDE.md` Project Overview, Architecture Patterns, Conventions, and Do Not/Never rules; `docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`; `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md`; `docs/ARCHITECTURE.md`; `docs/UBIQUITOUS_LANGUAGE.md`; ADR-001; ADR-004.

Reconciliation Ledger: `docs/specs/0.1/s02-command-and-response-contracts.reconciliation-ledger.md` does not exist; no prior entries were available to match or suppress.

## Coverage Matrix

| Surface | Evidence read | Positive proof | Falsifier attempted | Result |
|---|---|---|---|---|
| S01 form command | FIS S01; `app.dart:215-245`; test lines 29-47, 73-93 | POST resolves once, form value reaches `param`, HTML status/type/body returned | Empty/wrong route, wrong method, duplicate invocation, missing form decode | covered |
| S02 JSON/context | FIS S02; `command.dart:8-25`; `app.dart:226-239`; test lines 95-116 | Parsed map, exact raw body, and case-insensitive Shelf header map exposed | MIME parameters, mutable input maps, empty/malformed body | finding G01 for empty/malformed body contract |
| S03 response conversion | FIS S03/TI04; `response.dart`; `app.dart:240-245`; test lines 119-141 | HTML, JSON, redirect status/type/body/location map correctly | Custom HTML/JSON status ignored while defaults still pass | finding C01 |
| S04 errors | FIS S04/TI05; `app.dart:226-248`; test lines 157-169 | Unknown is 404; thrown error is detailed only in debug | Production detail leak, async/sync catch boundary, unknown handler invocation | covered |
| S05 registration | FIS S05/TI01; `command.dart:32-58`; `app.dart:40-42,127-160`; test lines 14-25 | Valid name registers; empty, underscore, duplicate, and late names reject with `ArgumentError` | Invalid name accepted, duplicate replaced, post-build mutation | covered |
| Handler seam and slot wiring | FIS Structural Criteria/TI02; ADR-004; `app.dart:127-160,215-249`; route tests lines 28-70 | One cached Shelf Handler; command consumer is inside ordered cascade; no sockets opened | Command slot claims page/events/assets; alternate transport assumptions | covered |
| Public API exports | FIS Structural Criteria/TI06; `tauriel_core.dart:4-10`; test import line 4 | Current barrel exports app, command, and response libraries | `CommandRegistry` ceases to be a named consumer-visible type while existing inferred calls still compile | finding C02 |
| S06 middleware compatibility | FIS Non-Goal/Structural Criteria; `app.dart:157-159`; ADR-004 | Middleware wraps the complete cascade, including commands | S02-local CSRF implementation; command bypasses wrapper | covered |
| Dispatch latency | FIS Structural Criteria/TI06; test lines 143-154 | Warm direct no-I/O invocation asserted below 50 ms | Handler omitted or socket/I/O included in measured path | covered |
| Work Areas and non-goals | All named S02 files, barrel, tests, template caller, route-slot utility | Every Work Area has implementation/test evidence; S03/S04/S06/S08 deferrals preserved | Unscoped page/SSE/runtime behavior attributed to S02 | covered |

## Guardrails Coverage

Guardrails Coverage: 9 checked, 0 findings.

Checked: pure Dart/no custom bridge; one Shelf Handler seam; no socket-derived logic; centralized route precedence; setup-time closure model; loopback/security compatibility without S02 CSRF scope creep; S03/S04/S06/S08 deferrals; canonical Command/Command Context language; lean, focused implementation.

## Code Findings

### C01 – Custom response status propagation is not regression-proved

- Reviewer: Code review + test-contract falsification
- Severity: **MEDIUM**
- Confidence: **100**
- Location: `packages/tauriel_core/test/command_contract_test.dart:128`; `docs/specs/0.1/s02-command-and-response-contracts.md` TI04
- Scope relation: primary
- Finding: TI04 requires `HtmlResponse` and `JsonResponse` to convert with their status, but the test only exercises their default `200`. An implementation that hard-codes `200` would pass this proof artifact.
- Threatened assumption or invariant: Response conversion preserves every response object's declared HTTP status.
- Evidence: Both response models expose a custom `status`; `_handleCommand` currently forwards it correctly at `app.dart:241-245`, but lines 128-136 assert only defaults.
- Impact: A regression would silently turn non-200 fragment/JSON responses into 200 while the named TI04 verification remains green.
- Suggested fix: Exercise non-default HTML and JSON statuses and assert the resulting Shelf status codes.
- Verification needed: `dart test packages/tauriel_core --name "command response conversion"`
- Class: `code-defect`
- Routing: `Fix` – primary, 100%-confidence, bounded test addition directly required by TI04.
- Remediation: **CLEARED** – the public Handler test now asserts non-default `201` HTML and `202` JSON statuses.

### C02 – The public-contract test does not name `CommandRegistry`

- Reviewer: Code review + test-contract falsification
- Severity: **LOW**
- Confidence: **100**
- Location: `packages/tauriel_core/test/command_contract_test.dart:4`; `docs/specs/0.1/s02-command-and-response-contracts.md` TI06
- Scope relation: primary
- Finding: The barrel-import test names the other S02 API types but never declares or otherwise names `CommandRegistry`, despite TI06 explicitly requiring it to remain exported.
- Threatened assumption or invariant: Every API type named by TI06 remains directly importable by package consumers.
- Evidence: `tauriel_core.dart` currently exports `src/command.dart`, but the test can use `app.commands` through inference without proving `CommandRegistry` is a named export.
- Impact: A future export split could hide the registry type while the intended public-contract test remains green.
- Suggested fix: Add a compile-time consumer reference such as `final CommandRegistry registry = app.commands`.
- Verification needed: `dart test packages/tauriel_core --name "command response conversion"` or a dedicated public-contract test.
- Class: `code-defect`
- Routing: `Fix` – mechanical, primary regression-proof correction with no design choice.
- Remediation: **CLEARED** – the public-package test now binds `app.commands` to the exported `CommandRegistry` type.

## Gap Findings

### G01 – Malformed or empty JSON has no stable command-boundary contract

- Reviewer: Gap review + Critic
- Severity: **MEDIUM**
- Confidence: **100**
- Location: `docs/specs/0.1/s02-command-and-response-contracts.md` S02/TI03/TI05; `packages/tauriel_core/lib/src/app.dart:226-248`
- Scope relation: primary
- Finding: The FIS defines valid JSON parsing and handler exceptions but not malformed or empty `application/json`. The implementation treats malformed JSON as the same `500` path as a thrown handler and treats an empty JSON body as `jsonBody == null` before invoking the handler.
- Threatened assumption or invariant: The “stable command boundary” provides predictable client-vs-handler error semantics for supported request media types.
- Evidence: `jsonDecode(rawBody)` is inside the broad handler `try/catch`; no acceptance scenario or test distinguishes decoding failure, empty JSON, or handler failure.
- Impact: Consumers cannot rely on whether invalid JSON is rejected as client error, delivered as null, or reported as server failure; implementations may diverge while satisfying current scenarios.
- Suggested fix: Decide the contract for malformed and empty supported bodies, amend the FIS, then add falsifying tests and align implementation if required.
- Verification needed: Acceptance tests for malformed and empty `application/json` after the decision.
- Class: `ambiguous-intent`
- Routing: `Note` – a product/API decision is required; no unique mechanical code fix exists.

## Critic Coverage

Attacked invalid/duplicate/late registration, route near-misses, wrong methods, unknown commands, form/JSON decoding boundaries, malformed and empty bodies, async/sync failures, debug leakage, custom statuses, redirect headers, slot precedence, public-export regressions, middleware placement, and direct-handler latency. No additional weakness survived inline calibration.

## Boundary Pass

No contradiction was found between S02's registry, response models, app command consumer, barrel export, and direct tests. No S02 deletion, rename, cache, lifecycle relocation, codegen, schema migration, or required-parameter threading trigger required a refactor-invariants pass.

## Verification Evidence

- Ran `dart test packages/tauriel_core/test/command_contract_test.dart --reporter expanded` – **8/8 passed**.
- Ran scoped `dart format --output=none --set-exit-if-changed ...` – **4 files, 0 changed**.
- Ran scoped `git diff --check` – **clean**.
- Ran forbidden transport/stub scans – **clean for S02 scope**.
- Reused fresh orchestrator evidence: `dart test packages/tauriel_core` – **40/40 passed**; root `dart analyze` – **clean**; CLI AOT compile – **succeeded**.
- Broad green gates were not rerun because fresh evidence was supplied.
- Post-remediation targeted proof: `dart test packages/tauriel_core/test/command_contract_test.dart` – **8/8 passed**; root `dart analyze` – **clean**.

## Verdict

| Dimension     | Score | Threshold | Status |
|---------------|-------|-----------|--------|
| Functionality | 10/10 | >= 7      | PASS |
| Completeness  | 9/10  | >= 9      | PASS |
| Wiring        | 10/10 | >= 8      | PASS |

**Overall: PASS**

CONVERGED – no new open `code-defect` at severity MEDIUM or higher remains.

Auto-Remediation: CLEAR

## Remediation Result

1. C01 cleared with non-default HTML/JSON status assertions.
2. C02 cleared with an explicit consumer-visible `CommandRegistry` type reference.
3. G01 remains a surfaced Note requiring an API-contract decision; it does not gate S02.
