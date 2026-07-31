# Runtime lifecycle and transport seam – code + gap review

Review mode used: mixed

Resolved chain: code, gap

Location decision: tier 2 spec-directory match from the governing S01 FIS.

## Scope

- Requirements baseline: `docs/specs/0.1/s01-runtime-lifecycle-and-transport-seam.md`
- Implementation: changed `tauriel_core` and `tauriel_ffi` lifecycle, route-slot, export, package-test, and pubspec files
- Intent Context: S01 Intent, OC01–OC04, S01–S08, Structural Criteria, and explicit S02–S07 deferrals; `docs/PRODUCT.md` pure-Dart and HTTP-as-IPC constraints
- Project Rules Context: `AGENTS.md`, `CLAUDE.md`, and `docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`
- Reconciliation Ledger: none present; no spec/code drift found

Review execution: the fresh-context pass found one HIGH cleanup defect. That defect was remediated with a regression test. Two bounded fresh report-finalization attempts failed to return; the post-remediation affected-lens rerun and report were completed inline against the stable tree.

## Executive Summary

The implementation now satisfies the S01 runtime lifecycle and transport-seam contract. The fresh pass found that a throwing shell close skipped server shutdown; nested cleanup and a port-rebind regression test corrected that OC04/S06 violation. No Fix-routed finding remains; the subsequent quick-review surfaced two decision-dependent Notes.

## Verdict

| Dimension     | Score | Threshold | Status |
|---------------|-------|-----------|--------|
| Functionality | 10/10 | >= 7      | PASS |
| Completeness  | 10/10 | >= 9      | PASS |
| Wiring        | 10/10 | >= 8      | PASS |

**Overall: PASS**

CONVERGED

Auto-Remediation: CLEAR

Code readiness: Ready – 0 CRITICAL, 0 HIGH, 0 MEDIUM, 0 LOW remaining.

## Coverage Matrix

| Surface | Evidence read | Positive proof | Falsifier attempted | Result |
|---|---|---|---|---|
| OC01 / S01 setup contract | `runtime.dart`, `ffi_shell.dart`, core lifecycle tests | top-level/static setup reaches a bound server before shell open | unsendable setup captures `ReceivePort` | covered |
| OC01 / S02 isolate-local state | server bootstrap + stateful setup test | handler closure reads state created inside `tauriel-server` | attempted to force captured state across spawn boundary | covered |
| OC03 / S03 config validation | `config.dart`, validation tests | null/zero auto-port and exact loopback accepted | ports 1023/65536 and widened host rejected before spawn | covered |
| OC03 / S04 startup errors | startup protocol tests | setup and occupied-port causes retain root error | shell fake asserts no navigation on failed setup | covered |
| OC03 / S05 isolate death | monitor error/exit ports + shell protocol tests | server crash becomes `terminateApp` and a thrown failure | default shell signal-listener orphan path tested | covered |
| OC04 / S06 shutdown | app/process/shell cleanup + package tests | window-close and interrupt paths release fixed port; Event Bus closes idempotently | shell close throws before server cleanup | covered after remediation |
| OC02 / S07 Handler seam | `buildHandler`, direct + loopback test | cached Shelf `Handler` serves both invocation paths | transport-specific abstraction/address/connection scan | covered |
| OC02 / S08 mount order | route-slot cascade + order tests | mounted handler precedes app assets and honors baseline/guest shape | mounted 404 falls through through every later slot to final 404 | covered |
| Structural: core native-shell-free | core imports/pubspec/export scan | no `tauriel_ffi`, `dart:ffi`, or webview dependency in core | dependency and forbidden-symbol scan | covered |
| Structural: existing core surfaces | public export file and analyzer | command, event, response, route-slot, runtime surfaces import cleanly | workspace analyzer and AOT compile | covered |
| Deferrals / non-goals | FIS Scope & Boundaries | only route extension points are supplied | searched for concrete command/page/SSE/static/CSRF implementations | covered |

## Guardrails Coverage

Guardrails Coverage: 8 checked, 0 findings.

Checked: pure Dart/no Flutter or Node; no custom JS/native bridge; server runs off the main isolate; loopback-only bind; Shelf `Handler` transport seam; core remains native-shell-free; deferred routing/security features remain deferred; changed public surfaces have tests and clean analysis.

## Findings

No Fix-routed or verdict-gating finding remains.

### Surfaced Notes from the subsequent quick-review

- **Independent receive-port ordering** – a generic isolate-exit notification can race a specific status/error notification and degrade the actionable diagnostic. Class: `code-defect`. Routing: `Note` because selecting one ordered lifecycle protocol requires an architecture decision.
- **Concurrent direct lifecycle calls** – concurrent `serve()` calls or `close()` racing an in-flight bind lack defined lifecycle-state semantics and can orphan a server. Class: `code-defect`. Routing: `Note` because reject/coalesce/cancel semantics require an API decision.

### Remediated during review

- Reviewer: fresh-context code+gap reviewer
- Severity: HIGH
- Confidence: 100
- Location: `packages/tauriel_ffi/lib/src/ffi_shell.dart`, runtime cleanup `finally`
- Scope relation: primary
- Class: code-defect
- Routing: Fix – mechanical, bounded correction promoted by OC04
- Finding: awaiting `ShellLifecycle.close()` before `TaurielServerProcess.shutdown()` let a shell-close exception skip server cleanup and leak the isolate/port.
- Fix: nested `try/finally` guarantees server shutdown.
- Verification: `runtime protocol clean shutdown shell close failure still releases the server port` passes and rebinds the same fixed port.

## Critic Coverage

Attacked sendability, pre-bind failures, occupied ports, route fall-through, handler identity, unexpected isolate error/exit, repeated shutdown, Event Bus closure, losing-future cleanup, shell-close exceptions, signal-listener ownership, and transport-specific coupling. No further weakness survived the post-remediation pass.

## Verification Evidence

- Build: `dart compile exe apps/tauriel_cli/bin/tauriel.dart -o .agent_temp/tauriel-s01-build` – exit 0
- Tests: `dart test packages/tauriel_core` – 15 passed, 0 failed
- Tests: `dart test packages/tauriel_ffi` – 7 passed, 0 failed
- Targeted regression: shell-close failure cleanup – 1 passed, 0 failed
- Linting/types: `dart analyze` – 0 errors, 0 warnings, 0 infos
- Format: formatter check – clean
- Stubs: no TODO/FIXME/XXX/not-implemented markers in changed implementation/tests
- Wiring/spec scan: new route/runtime files exported and consumed; no forbidden transport abstraction or widened bind token

## Readiness

Ready / PASS.
