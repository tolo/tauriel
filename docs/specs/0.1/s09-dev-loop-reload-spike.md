# Dev-Loop Reload Spike

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S09

> **Premise corrected by [ADR-006](../../adrs/006-shell-process-composition.md) (2026-07-31).** This story is `skipped`, but if it is
> revived, note that its central risk no longer exists: the main isolate is not blocked
> inside `webview_run()` — it awaits a child-process exit, an ordinary Dart await. The
> quoted PRD/ADR extracts below are dated snapshots of superseded text; `prd.md` FR13 is
> the corrected source of truth. Re-spec before executing.

## Feature Overview and Goal

**Intent**: Give S10 evidence-based reload behavior so Tauriel can promise a fast dev loop without relying on unverified VM-service assumptions.

**Expected Outcomes**:

- [OC01] The team has reproducible evidence proving, refuting, or marking inconclusive VM-service `reloadSources` against a running app (originally: "while the main isolate is blocked in `webview_run()`" — see the ADR-006 note above).
- [OC02] The restart fallback actor is selected and demonstrated against the FR9 invariants that do not depend on productionizing `tauriel run`.
- [OC03] Reload/restart latency, constraints, and downgrade conditions are recorded in a form S10 can consume directly.
- [OC04] ADR-001 and the FR9 acceptance path reflect the spike outcome, including the restart-only downgrade when the fast path is not proven.

## Required Context

### From `docs/specs/0.1/plan.json` – "Story S09"
<!-- source: docs/specs/0.1/plan.json#stories.S09 -->
<!-- extracted: 2026-06-12 -->
> Scope: Run and record the dev-loop spike that validates or refutes VM-service `reloadSources` with the main isolate blocked in `webview_run`, proves the restart fallback actor, measures observed constraints, and records the outcome against ADR-001 and FR9. Includes the default downgrade path when the timebox is inconclusive; excludes productionizing the `tauriel run` workflow.
>
> Source refs: FR13, US15, `prd.md#fr13-spike--dev-loop-reload-validation`, `prd.md#fr9-cli--tauriel-run-with-hot-reload`.
>
> Asset refs: `docs/adrs/001-isolate-boundary-design.md`.
>
> Notes: This story should execute before S10 chooses how much VM-service fast path to promise.

### From `docs/specs/0.1/prd.md` – "US15 and FR9-facing US07"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US07 | As a developer, I want my edits visible without restarting so the dev loop stays fast | Template/CSS saves visible in the webview in < 2s without restart; Dart code changes applied via VM-service reload or automatic server-isolate restart with SSE reconnect | Must / P0 |
>
> US15 | As the Tauriel team, I want the dev-loop reload mechanism validated early so FR9 is built on verified behavior | SPIKE: VM-service `reloadSources` demonstrated (or refuted) with the main isolate blocked in `webview_run()`; outcome recorded with the fallback decision | Must / P0 |

### From `docs/specs/0.1/prd.md` – "FR13: SPIKE – Dev-Loop Reload Validation"
<!-- source: docs/specs/0.1/prd.md#fr13-spike--dev-loop-reload-validation -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Timeboxed spike validating ADR-001's hot-reload fast path: VM-service `reloadSources` against a process whose main isolate is blocked in `webview_run()` (native thread state ≈ at-safepoint – probable but unverified).
>
> **Acceptance Criteria**:
> - [ ] Demonstrates (or refutes) that `reloadSources` succeeds with the main isolate blocked in an FFI call, and that subsequent requests to the server isolate hit reloaded code.
> - [ ] Validates the restart-fallback mechanism and its actor (CLI-driven vs in-process supervisor isolate – the main isolate is blocked in `webview_run()` and cannot respawn isolates itself; the VM service has no spawn RPC). The selected mechanism must satisfy FR9's contract: webview window stays open, same port, CSRF key stable across the restart.
> - [ ] Measures reload latency and documents observed constraints (what reloads, what requires restart).
> - [ ] Outcome recorded in the ADR-001 implementation notes; FR9's fast-path acceptance is confirmed or formally downgraded to restart-only.
> - [ ] Default on inconclusive expiry of the timebox: FR9 formally downgrades to restart-only (the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` – "FR9: CLI – `tauriel run` with Hot Reload"
<!-- source: docs/specs/0.1/prd.md#fr9-cli--tauriel-run-with-hot-reload -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Development mode. Runs the app from source under JIT with the VM service enabled, providing the layered hot-reload stack from ADR-001: instant template/CSS reload, fast Dart reload, guaranteed isolate-restart fallback.
>
> **Acceptance Criteria**:
> - [ ] [Should/P1 – gated on FR13; the restart fallback below is the Must path] Dart code edits trigger VM-service `reloadSources`; new requests hit reloaded code.
> - [ ] Fallback (always available): the server isolate is killed and respawned with the same entrypoint behind the same port; the webview is unaffected and the htmx 4 SSE connection auto-reconnects.
> - [ ] CSRF key material survives the dev restart – whichever restart actor FR13 selects – by being passed through the restart bootstrap, so already-open pages keep posting successfully; the key is stable for the lifetime of one `tauriel run` session.
> - [ ] Reload outcomes reported in CLI output (reloaded / restarted / failed with reason).
>
> **Error Handling**: reload failure → automatic fallback to isolate restart; restart failure → clear error and clean exit.
>
> **Priority**: Must / P0 (template/CSS reload and the isolate-restart fallback are Must; the VM-service fast path is Should pending FR13)

### From `docs/specs/0.1/prd.md` – "Hot Reload Thresholds and Edge Cases"
<!-- source: docs/specs/0.1/prd.md#non-functional-requirements -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | Performance | Dart hot reload fast path (if FR13 validates) / isolate-restart fallback | < 3 s / < 10 s |
> | Reliability | SSE recovery after server-isolate restart | automatic reconnect, no manual reload |
>
> | Server isolate dies in dev (crash or hot-restart) | Webview stays open; the dev loop (FR9) respawns the isolate on the same port; SSE reconnects | Automatic – htmx 4 backoff + client re-fetch/morph on reconnect (FR3) |
> | Dart restart fallback during dev | In-memory app state resets (by design); template/CSS reload preserves state | Expected dev behavior – documented in the template |
> | VM-service reload fails (incompatible change) | CLI reports failure and falls back to isolate restart automatically | Automatic fallback |

### From `docs/specs/0.1/prd.md` – "FR1 Binding Constraint"
<!-- source: docs/specs/0.1/prd.md#fr1-app-lifecycle--isolate-boundary -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).

### From `docs/adrs/001-isolate-boundary-design.md` – "Decision and Hot-Reload Consequence"
<!-- source: docs/adrs/001-isolate-boundary-design.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option D — top-level entrypoint; the entire app lives in the server isolate.**
>
> `main()` spawns the background isolate, passing one top-level (or static) setup function plus a sendable `AppConfig`. Routes, handlers, Trellis engine, and EventBus are all constructed *inside* the server isolate. The main isolate performs the port handshake, then surrenders the main thread to `webview_run()`.
>
> **Enables hot reload** (MVP requirement): the app is reconstructable by design —
> 1. Templates/CSS: instant via Trellis `FileSystemLoader(devMode: true)` + `trellis_dev` SSE browser reload.
> 2. Dart fast path: dev mode runs from source under JIT; CLI triggers VM-service `reloadSources` (an isolate blocked in an FFI call sits in native thread state ≈ at-safepoint; new requests hit reloaded code). *Validate in the dev-loop spike.*
> 3. Dart guaranteed fallback: kill + respawn the server isolate with the same entrypoint behind the same port — webview unaffected, htmx 4 SSE auto-reconnects.

### From `docs/adrs/001-isolate-boundary-design.md` – "Implementation Notes"
<!-- source: docs/adrs/001-isolate-boundary-design.md#implementation-notes -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Spawn protocol: `Isolate.spawn(_serverMain, _Bootstrap(setup, config, replyPort))`; server isolate replies with bound port; main isolate then navigates webview.
> - Dev mode (`tauriel run`): run from source (JIT) with VM service enabled; file watcher → `reloadSources` → SSE browser refresh; isolate hot restart as fallback. Production (`tauriel build`): AOT — hot reload is dev-only by nature.
> - Risk: VM-service reload behavior with a blocked main isolate is *probable but unverified* → covered by the dev-loop spike; the isolate-restart fallback removes schedule risk.

## Deeper Context

- `docs/specs/0.1/prd.md#flow-1-create-and-run-a-new-app` – downstream developer flow S10 must support after S09 records the reload decision.
- `docs/specs/0.1/prd.md#constraints` – main-thread surrender, Shelf seam, and dev-only hot reload constraints.
- `docs/DECISIONS.md#current-adrs` – ADR-001 remains the current lifecycle decision.
- `docs/STACK.md#dev-tools` – workspace uses `dart test`, `dart analyze`, and Dart SDK `^3.11.0`.
- `docs/LEARNINGS.md#isolates--concurrency` – place to check before adding any recurring isolate/reload traps; currently empty.

## Acceptance Scenarios

- [ ] **S01 [OC01] [TI01,TI02] VM-service reload evidence is collected only under the blocked-main condition**
  - **Given** a spike harness starts a Tauriel-shaped dev process from source with the VM service enabled, the app built in the server isolate, and the main isolate actually inside `webview_run()` or explicitly records that `webview_run()` could not be invoked
  - **When** the spike triggers `reloadSources` after changing a handler-visible marker
  - **Then** the report records success, refutation, or inconclusive status with VM-service response logs, before/after request output, and a clear statement that no non-webview blocking substitute was claimed as proof. If S01/S07 prerequisites are absent, the report status is `BLOCKED: S01/S07 runtime-shell prerequisite missing`.

- [ ] **S02 [OC02] [TI03] Restart fallback actor satisfies FR9 invariants in the spike harness**
  - **Given** the main isolate is unavailable to respawn server isolates because it is blocked, and the candidate restart actor is either CLI-driven or an in-process supervisor isolate
  - **When** the server isolate is killed or forced through the fallback path
  - **Then** the selected actor respawns the server behind the same port, keeps the webview/session holder unaffected, preserves synthetic CSRF key material across the restart, and produces evidence for SSE reconnect or records which unimplemented S04/S06 dependency was simulated

- [ ] **S03 [OC03] [TI02,TI04] Reload and restart measurements identify the S10 promise surface**
  - **Given** the spike has at least one VM-service reload attempt and one fallback restart attempt or a documented inability to run the fast-path attempt
  - **When** results are summarized
  - **Then** the report lists observed reload latency, restart latency, what code changes reloaded, what required restart, and whether the FR9 `< 3 s` fast-path and `< 10 s` fallback targets are supported by evidence

- [ ] **S04 [OC03,OC04] [TI04,TI05] Inconclusive fast-path evidence downgrades FR9 to restart-only**
  - **Given** the spike reaches its recorded stop condition without proving `reloadSources` while the main isolate is blocked in actual `webview_run()`
  - **When** the outcome is recorded
  - **Then** ADR-001 and the FR9 handoff state that VM-service fast path is not promised for v0.1 and S10 should implement restart-only Dart code changes unless a future spike reverses the decision

- [ ] **S05 [OC04] [TI05] Confirmed fast-path evidence keeps FR9's Should path bounded**
  - **Given** `reloadSources` succeeds under the blocked-main condition and subsequent requests hit reloaded code
  - **When** the outcome is recorded
  - **Then** ADR-001 and the FR9 handoff state that S10 may implement the VM-service fast path as a Should/P1 path with automatic restart fallback still required

- [ ] **S06 [OC02,OC04] [TI03,TI05] Fallback failure is recorded as a blocker for S10**
  - **Given** the selected restart actor cannot keep the same port, preserve restart bootstrap material, or leave the webview/session holder unaffected
  - **When** the spike concludes
  - **Then** the report names the failed invariant, ADR-001 is updated with the constraint, and S10 is blocked from promising Dart-code reload/restart behavior until the fallback actor is redesigned

## Structural Criteria

- [ ] S09 does not productionize `tauriel run`; any spike harness or prototype code is clearly isolated from release-path behavior unless S10 later adopts it.
- [ ] The spike report is self-contained: commands run, host OS/arch, Dart SDK, VM-service URI handling, webview library availability, logs, and raw observations are present.
- [ ] VM-service fast-path success is never claimed unless actual `webview_run()` participation is evidenced; missing dylib/native shell support yields inconclusive or refuted status.
- [ ] ADR-001 implementation notes and FR9 handoff text agree on whether S10 may promise VM-service reload or must ship restart-only for Dart code edits.
- [ ] Existing project quality gates remain green after any spike artifacts or documentation changes that stay in the repository.

## Scope & Boundaries

### Work Areas
- Spike harness, scripts, or temporary fixture needed to start a JIT dev process, VM service, blocked-main shell path, server-isolate marker endpoint, and restart actor.
- `apps/tauriel_cli/lib/src/commands/run_command.dart#RunCommand` as the future S10 consumer and possible place for isolated spike-only helpers if the executor chooses to retain them.
- `packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run` and related shell startup path used to prove or fail the `webview_run()` blocked-main condition.
- `packages/tauriel_core/lib/src/app.dart#TaurielApp.serve` and `packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler` as the server-isolate request surface for marker requests.
- Spike report and decision records under `docs/specs/0.1/`, `docs/adrs/001-isolate-boundary-design.md`, and any FR9 handoff note the executor updates.
- Tests or reproducible commands proving the retained spike artifacts and docs are internally consistent.

### What We're NOT Doing
- Shipping the production `tauriel run` workflow – S10 owns project detection, file watching, CLI UX, and durable reload/restart implementation.
- Implementing template/CSS hot reload – S03/S10 consume Trellis devMode and `trellis_dev`.
- Completing the macOS webview shell, dylib packaging, window sizing, or inspector behavior – S07 owns the release shell.
- Implementing real CSRF validation or SSE reconnect production behavior – S04 and S06 own those; S09 may use synthetic contracts to prove the restart actor.
- Changing the v0.1 release scope or iOS roadmap – S12/S13 own roadmap/release readiness outside S09's dev-loop decision.

## Architecture Decision

**Approach**: Treat S09 as an evidence spike with isolated harness/prototype artifacts, a mandatory downgrade-safe outcome, and ADR/FR9 documentation updates rather than a production CLI feature.
**Why this over alternatives**: Assuming VM-service reload works would push the highest-risk unknown into S10; productionizing now would blur spike evidence with the later `tauriel run` implementation.

## Technical Overview

S09 should establish a minimal Tauriel-shaped process: server isolate owns request state, main isolate reaches the same blocked-main condition ADR-001 expects, and the VM service can be driven from outside the app. The fast-path probe changes a handler-visible marker, triggers `reloadSources`, and verifies subsequent requests hit the changed code. The fallback probe kills or restarts the server isolate through the candidate actor while preserving port/session invariants through synthetic CSRF and SSE signals when S04/S06 are not yet present. The final artifact is a decision record S10 can implement against without rerunning the spike.

## Code Patterns & External References

```
# type | path#anchor                                                             | why needed (intent)
file   | apps/tauriel_cli/lib/src/commands/run_command.dart#RunCommand          | Future S10 consumer; do not turn S09 into the production run workflow
file   | apps/tauriel_cli/bin/tauriel.dart#main                                  | CLI command registration surface for any retained spike command wiring
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run                | Current shell/isolate harness and blocked-main target to prove or mark inconclusive
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.serve                 | Server-isolate HTTP startup and port surface for marker requests
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler          | Marker endpoint or handler surface used by the spike
file   | packages/tauriel_core/lib/src/event_bus.dart#EventBus                   | SSE reconnect contract surface; use synthetic proof if S04 is not implemented
doc    | docs/adrs/001-isolate-boundary-design.md#implementation-notes           | Required outcome record for reload/restart decision
doc    | docs/specs/0.1/prd.md#fr9-cli--tauriel-run-with-hot-reload              | FR9 handoff/downgrade target consumed by S10
```

## Constraints & Gotchas

- **Prerequisite**: Run S09 only after S01 and S07 provide the runtime lifecycle protocol plus real `webview_run()` participation. Missing native-shell support blocks S09 execution; it is not evidence that VM-service reload is inconclusive.
- **Constraint (resolved 2026-07-08)**: No wall-clock timebox – the spike is agent-executed and runs to evidence-completion in a single execution. The spike report must record an explicit verdict `VALIDATED` / `REFUTED` / `INCONCLUSIVE`; the FR13 restart-only downgrade for FR9 fires on a recorded `INCONCLUSIVE` or on a run ending without a verdict (see DECISION NOTE `dev-loop-spike-timebox-value` and `docs/DECISIONS.md#still-current` "Spike stop conditions (FR13/FR14)").
- **Critical**: A blocking FFI call other than actual `webview_run()` is not sufficient evidence for the VM-service fast path; it can support harness debugging but cannot mark FR13 validated.
- **Constraint**: The main isolate cannot be the restart actor once it has surrendered to `webview_run()`; if an in-process supervisor is selected, it must be separate from the blocked main isolate.
- **Constraint**: The VM service has no spawn RPC; restart fallback must account for process/isolate creation outside `reloadSources`.
- **Avoid**: Letting spike-only harness code become public API or user-visible CLI behavior without S10 intentionally adopting and testing it.
- **Avoid**: Treating missing S04/S06 implementation as proof failure for fallback invariants; synthetic CSRF/SSE contracts are acceptable if the report labels them and S10 can replace them with real integration tests later.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Spike protocol defines proof conditions and starts a Tauriel-shaped blocked-main harness
  - Create or document an isolated spike harness that runs from source with VM service enabled, constructs app state in the server isolate, exposes a marker request, and reaches actual `webview_run()` when available.
  - **Verify**: `Test: spike report includes exact start commands, stop condition, S01/S07 prerequisite check, host/Dart/webview details, VM-service URI, marker endpoint output, and a yes/no field for actual webview_run participation; missing prerequisites produce BLOCKED, not inconclusive`

- [ ] **TI02** VM-service reload fast path is proven, refuted, or marked inconclusive from observable requests
  - Drive `reloadSources` from outside the blocked-main process after changing marker-visible Dart code; do not count substitute blocking calls as FR13 proof.
  - **Verify**: `Test: spike report includes reloadSources response logs plus before/after marker request output showing reloaded code, or explicitly states refuted/inconclusive and why`

- [ ] **TI03** Restart fallback actor satisfies or fails the FR9 restart invariants
  - Select CLI-driven or supervisor-isolate restart from evidence; prove same-port restart, unaffected webview/session holder, synthetic CSRF material survival, and SSE reconnect signal when real S04/S06 pieces are unavailable.
  - **Verify**: `Test: spike report names the selected restart actor and includes same-port before/after requests, preserved token/session evidence, reconnect evidence or labeled simulation, and any failed invariant`

- [ ] **TI04** Reload/restart constraints and thresholds are measured for S10
  - Record observed fast-path and fallback durations against `< 3 s` / `< 10 s`, plus code-change classes that reload, require restart, or cannot be classified.
  - **Verify**: `Test: spike report includes measured reload/restart timings, classifications for what reloads versus requires restart, and a clear S10 recommendation: VM fast path allowed or restart-only`

- [ ] **TI05** ADR-001 and FR9 handoff record the final reload decision
  - Update ADR-001 implementation notes and the FR9-facing handoff text/report so confirmed fast path remains Should/P1 with fallback, while refuted/inconclusive fast path becomes restart-only for v0.1.
  - **Verify**: `rg "S09|dev-loop reload spike|restart-only|reloadSources" docs/adrs/001-isolate-boundary-design.md docs/specs/0.1 && rg "VM-service fast path|restart-only|Should/P1" docs/specs/0.1`

- [ ] **TI06** Retained spike artifacts are isolated and validated
  - Keep any scripts, fixtures, or helper code under an explicitly spike-scoped path or remove them after recording evidence; release-path code remains owned by later stories.
  - **Verify**: `dart analyze && dart test packages/tauriel_core packages/tauriel_ffi apps/tauriel_cli && rg "spike|S09" .agent_temp docs/specs/0.1 docs/adrs/001-isolate-boundary-design.md`

### Testing Strategy

- The actual `webview_run()` fast-path claim may require local/manual evidence if CI lacks the native webview dylib; automated tests can cover marker endpoints, restart actor logic, and report/schema consistency, but cannot substitute for the blocked-main proof.
- Synthetic CSRF/SSE restart checks are acceptable only as labeled spike evidence because S04/S06 may not exist when S09 runs.

### Validation

- Do not mark FR13 validated unless the report shows actual `webview_run()` participation and post-`reloadSources` request behavior.
- Do not mark fallback validated unless same-port restart and token/session preservation are evidenced or the failed invariant is promoted as a blocker for S10.

### Execution Contract

- Run S09 after S01 and S07 provide runtime-shell prerequisites, and before S10 consumes reload behavior.
- If the fast path is refuted or inconclusive, choose restart-only as the v0.1 Dart-code edit contract.

## Final Validation Checklist

- [ ] ADR-001 and the S09 report agree on the final reload decision.
- [ ] The S09 report contains enough raw evidence for S10 to implement without rerunning the spike.
- [ ] No production `tauriel run` promise is introduced by S09.

## Implementation Observations

> _Managed by exec-spec post-implementation – append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

#### DECISION NOTE: dev-loop-spike-timebox-value

Decision-Key: dev-loop-spike-timebox-value
Altitude: fis-local
Affected surface: the spike's stop condition and the FR13→FR9 downgrade trigger.
Decision: no wall-clock timebox — the spike is agent-executed and runs to evidence-completion in a single execution; the executor must record an explicit verdict VALIDATED / REFUTED / INCONCLUSIVE, and the FR13 restart-only downgrade for FR9 fires on a recorded INCONCLUSIVE or on a run ending without a verdict.
Rationale: timeboxes are human-effort constructs; the shippable restart-fallback default makes an effort ceiling unnecessary (user, 2026-07-08 preflight interview).
Evidence: docs/DECISIONS.md Still Current 'Spike stop conditions (FR13/FR14)'.
