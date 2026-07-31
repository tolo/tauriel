# S04 SSE Push and Refresh Vocabulary – Code + Gap Review

Review mode used: mixed

Resolved chain: code,gap

Intent Context: `docs/specs/0.1/s04-sse-push-and-refresh-vocabulary.md` – OC01–OC04, S01–S07, TI01–TI09, Structural Criteria, Work Areas, and explicit S05/S06 deferrals.

Reconciliation Ledger: none present at `docs/specs/0.1/s04-sse-push-and-refresh-vocabulary.reconciliation-ledger.md`.

Report location: tier 2 spec-directory match.

## Executive Summary

The server-side SSE model, broadcast stream, route slot, refresh/request-id contract, capped actions, and ordered partial serialization are implemented and wired through the public core barrel. The prior stream-action HTML proof gap is remediated: every non-remove helper now asserts the supplied HTML and remove asserts its absence.

## Verdict

| Dimension     | Score | Threshold | Status |
|---------------|-------|-----------|--------|
| Functionality | 10/10 | >= 7      | PASS |
| Completeness  | 10/10 | >= 9      | PASS |
| Wiring        | 10/10 | >= 8      | PASS |

**Overall: PASS**

Code readiness: Ready – 0 CRITICAL, 0 HIGH, 0 MEDIUM, 0 LOW.

Overall mixed readiness: Ready / PASS.

CONVERGED

Auto-Remediation: CLEAR

Applied inline severity calibration (Findings Filter skipped: no Critical findings and <=5 total).

## Coverage Matrix

| Surface | Evidence read | Positive proof | Falsifier attempted | Result |
|---|---|---|---|---|
| OC01 / S01 named broadcast | `event_bus.dart`; `sse_push_test.dart` broadcast tests | Two active listeners receive identical JSON SSE frames under 100 ms | Unsupported object, event mutation, and listener divergence | covered |
| OC01+OC03 / S02 refresh de-duplication | `app.dart:53-63`; refresh tests | Header is copied into `requestId`; absent id emits `{}` | Header absent and case normalization | covered |
| OC01+OC04 / S03 capped actions | `event_bus.dart:42-62`; helper tests | Action, target, and required HTML presence/absence are validated and serialized | Remove the emitted `html` field while retaining action/target | covered |
| OC04 / S04 partial contract | `hx_partial.dart`; partial tests | Target precedence, id shorthand, default swap, order, escaping | Both id+target, omitted target, alternate swap | covered |
| OC02+OC03 / S05 replay-free reconnect | broadcast controller and reconnect test | Reconnected listener receives future events only | Emit during disconnect and after reconnect | covered |
| OC02 / S06 streamed route | `app.dart:129-163,255-263`; route tests | `GET /events` is a streamed Shelf response in the S01 event slot | Non-GET request and sibling-slot interception | covered |
| OC01 / S07 invalid inputs | payload/action validators and no-emission tests | Unsupported JSON and action names throw before `_controller.add` | Invalid object/action with active listener | covered |
| Structural boundaries | app route cascade, exports, FIS Non-Goals, forbidden-token checks | One Shelf Handler; no browser assets, custom transport, socket logic, or CSRF implementation | Search for custom transport/native/browser-runtime additions | covered |
| Public API and server-only scope | core barrel; changed paths; full analysis/tests | Push and partial types export from `tauriel_core.dart`; consumer tests use barrel | Remove export or add component/template changes | covered |

Guardrails Coverage: 14 checked, 0 findings.

## Findings

No accepted findings remain after the bounded remediation re-review.

## Critic Coverage

Attacked unsupported payloads, newline event names, listener cancellation/reconnect timing, missing request ids, arbitrary and incomplete action payloads, sibling route interception, invalid partial targets, target precedence, wrapper ordering, public export wiring, socket/native coupling, and browser-runtime scope leakage.

## Verification Evidence

- Reused executor checks: remediated target 1/1; S04 targeted 11/11; full core 40/40; `dart analyze` clean; formatter, export, forbidden-token, and stub scans clean.
- Broad checks were not rerun during this read-only review because the executor results were fresh and the requested review was bounded.

## Remediation Plan

None. The prior Fix-routed proof gap is cleared.
