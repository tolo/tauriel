# Run Command and Hot Reload

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S10

## Feature Overview and Goal

**Intent**: Make the normal Tauriel developer loop runnable from a generated project, with visible edit feedback and clean process ownership handled by `tauriel run`.

**Expected Outcomes**

- [OC01] Developers can run `tauriel run` inside a valid Tauriel project and get a source-mode app in a native macOS Webview with the served URL printed.
- [OC02] Template/CSS and Dart edits reach the running Webview within the documented dev-loop contracts, with each reload outcome reported.
- [OC03] Dev restarts preserve the runtime security/session contract: same loopback port, stable CSRF key material, and SSE recovery without manual page reload.
- [OC04] Invalid projects, busy ports, reload failures, Ctrl+C, and window close produce actionable CLI behavior without orphaned processes, watchers, or port leaks.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S10"
<!-- source: docs/specs/0.1/plan.json#stories.S10 -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> "id": "S10",
> "name": "Run command and hot reload",
> "phase": "P3",
> "wave": "W5",
> "dependsOn": ["S07", "S08", "S09"],
> "parallel": false,
> "risk": "high",
> "scope": "Make `tauriel run` detect a Tauriel project, start dev mode from source with VM service enabled, open the native shell, deliver template/CSS reload under 2 seconds, apply the S09-backed Dart reload or isolate-restart behavior, preserve CSRF key material across restarts, report reload outcomes, and shut down cleanly on Ctrl+C. Excludes build packaging and create-template generation."
> "sourceRefs": ["FR9", "US07", "prd.md#fr9-cli--tauriel-run-with-hot-reload", "prd.md#flow-1-create-and-run-a-new-app", "prd.md#edge-cases"]
> "assetRefs": ["docs/adrs/001-isolate-boundary-design.md", "docs/LEARNINGS.md"]

### From `docs/specs/0.1/plan.json` - "S10 Shared Decisions"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> Server isolate owns app construction: S01 establishes the top-level/static setup contract; S02-S04 and S08 rely on handlers, templates, and event state being constructed inside the server isolate.
>
> tauriel.js owns browser runtime glue: S05 owns vendored client runtime assets; S04 and S06 define the SSE and CSRF server contracts that tauriel.js must consume.

### From `docs/specs/0.1/plan.json` - "Binding Constraints"
<!-- source: docs/specs/0.1/plan.json#bindingConstraints -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).
>
> CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.
>
> Shelf binds `127.0.0.1` only - never `0.0.0.0`.
>
> HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).
>
> `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).
>
> v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.
>
> Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` - "US07"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US07 | As a developer, I want my edits visible without restarting so the dev loop stays fast | Template/CSS saves visible in the webview in < 2s without restart; Dart code changes applied via VM-service reload or automatic server-isolate restart with SSE reconnect | Must / P0 |

### From `docs/specs/0.1/prd.md` - "FR9: CLI - `tauriel run` with Hot Reload"
<!-- source: docs/specs/0.1/prd.md#fr9-cli--tauriel-run-with-hot-reload -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Development mode. Runs the app from source under JIT with the VM service enabled, providing the layered hot-reload stack from ADR-001: instant template/CSS reload, fast Dart reload, guaranteed isolate-restart fallback.
>
> **Acceptance Criteria**:
> - [ ] `tauriel run` starts the server (from source, JIT, VM service enabled), prints the server URL, and opens the native window.
> - [ ] Template/CSS edits are visible in the running webview in < 2s without restart - Trellis `FileSystemLoader(devMode: true)` + `trellis_dev` SSE browser reload.
> - [ ] [Should/P1 - gated on FR13; the restart fallback below is the Must path] Dart code edits trigger VM-service `reloadSources`; new requests hit reloaded code.
> - [ ] Fallback (always available): the server isolate is killed and respawned with the same entrypoint behind the same port; the webview is unaffected and the htmx 4 SSE connection auto-reconnects.
> - [ ] CSRF key material survives the dev restart - whichever restart actor FR13 selects - by being passed through the restart bootstrap, so already-open pages keep posting successfully; the key is stable for the lifetime of one `tauriel run` session.
> - [ ] Reload outcomes reported in CLI output (reloaded / restarted / failed with reason).
> - [ ] Debug mode active: verbose errors, webview inspector accessible.
> - [ ] Ctrl+C terminates cleanly (server + webview + watchers).
> - [ ] `tauriel run` outside a Tauriel project -> actionable error.
>
> **Validation**: detects a Tauriel project (pubspec dependency check) before starting.
>
> **Error Handling**: reload failure -> automatic fallback to isolate restart; restart failure -> clear error and clean exit.

### From `docs/specs/0.1/prd.md` - "Flow 1: Create and Run a New App"
<!-- source: docs/specs/0.1/prd.md#flow-1-create-and-run-a-new-app -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> 2. Developer runs `cd myapp && tauriel run`.
> 3. Server isolate starts (JIT, VM service on), binds `127.0.0.1` on an auto-assigned port; native window opens at the served URL.
> 4. Todo app renders from Trellis templates with HTMX 4 and selected components (or base CSS if the component fallback is used).
> 5. Developer edits a template - the page updates in < 2s without restart.
> 6. Developer edits a command handler - CLI reloads (or restarts the server isolate); the SSE connection reconnects automatically.
> 7. Ctrl+C or window close stops everything cleanly.

### From `docs/specs/0.1/prd.md` - "Non-Functional Requirements"
<!-- source: docs/specs/0.1/prd.md#non-functional-requirements -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | Performance | Template/CSS hot reload: save to visible update | < 2 s |
> | Performance | Dart hot reload fast path (if FR13 validates) / isolate-restart fallback | < 3 s / < 10 s |
> | Reliability | Clean shutdown on Ctrl+C and window close | no orphan processes, no port leaks |
> | Reliability | SSE recovery after server-isolate restart | automatic reconnect, no manual reload |
> | Security | Mutating endpoints CSRF-protected, transport-independent | 100% of mutating (non-GET/HEAD/OPTIONS) routes |
> | Security | Server binding | `127.0.0.1` only, never `0.0.0.0` |
> | Usability | CLI errors | actionable - every error suggests the fix |

### From `docs/specs/0.1/prd.md` - "S10 Edge Cases"
<!-- source: docs/specs/0.1/prd.md#edge-cases -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | Fixed port already in use | Error naming the port, suggesting auto-assign | Developer omits port or picks another |
> | Webview window closed while server running | App process terminates cleanly | n/a - intended behavior |
> | Server isolate dies in dev (crash or hot-restart) | Webview stays open; the dev loop (FR9) respawns the isolate on the same port; SSE reconnects | Automatic - htmx 4 backoff + client re-fetch/morph on reconnect (FR3) |
> | Dart restart fallback during dev | In-memory app state resets (by design); template/CSS reload preserves state | Expected dev behavior - documented in the template |
> | VM-service reload fails (incompatible change) | CLI reports failure and falls back to isolate restart automatically | Automatic fallback |
> | Template syntax error in dev | Render error with template name + line shown | Developer fixes; hot reload picks it up |
> | `tauriel run`/`build` outside a Tauriel project | Actionable error ("not a Tauriel project") | Developer runs `tauriel create` first |
> | CSRF token mismatch | 403 with clear message | Page reload re-syncs the active FR7 token source + header contract; in default cookie mode this refreshes the `__csrf` cookie and rendered `csrfToken` meta flow |

### From `docs/specs/0.1/prd.md` - "Data Requirements"
<!-- source: docs/specs/0.1/prd.md#data-requirements -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> CSRF token material: in-memory, managed by `trellis_shelf`; stable for the lifetime of one run session - production: generated per process launch; dev: survives restarts via the restart bootstrap (FR9).

### From `docs/adrs/001-isolate-boundary-design.md` - "Decision and Hot-Reload Consequence"
<!-- source: docs/adrs/001-isolate-boundary-design.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option D - top-level entrypoint; the entire app lives in the server isolate.**
>
> `main()` spawns the background isolate, passing one top-level (or static) setup function plus a sendable `AppConfig`. Routes, handlers, Trellis engine, and EventBus are all constructed *inside* the server isolate. The main isolate performs the port handshake, then surrenders the main thread to `webview_run()`.
>
> **Enables hot reload** (MVP requirement): the app is reconstructable by design -
> 1. Templates/CSS: instant via Trellis `FileSystemLoader(devMode: true)` + `trellis_dev` SSE browser reload.
> 2. Dart fast path: dev mode runs from source under JIT; CLI triggers VM-service `reloadSources` (an isolate blocked in an FFI call sits in native thread state ≈ at-safepoint; new requests hit reloaded code). *Validate in the dev-loop spike.*
> 3. Dart guaranteed fallback: kill + respawn the server isolate with the same entrypoint behind the same port - webview unaffected, htmx 4 SSE auto-reconnects.

### From `docs/adrs/001-isolate-boundary-design.md` - "Implementation Notes"
<!-- source: docs/adrs/001-isolate-boundary-design.md#implementation-notes -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Spawn protocol: `Isolate.spawn(_serverMain, _Bootstrap(setup, config, replyPort))`; server isolate replies with bound port; main isolate then navigates webview.
> - Dev mode (`tauriel run`): run from source (JIT) with VM service enabled; file watcher -> `reloadSources` -> SSE browser refresh; isolate hot restart as fallback. Production (`tauriel build`): AOT - hot reload is dev-only by nature.
> - Risk: VM-service reload behavior with a blocked main isolate is *probable but unverified* -> covered by the dev-loop spike; the isolate-restart fallback removes schedule risk.

## Deeper Context

- `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md` - S07 handoff for native shell startup, debug inspector, and shutdown behavior.
- `docs/specs/0.1/s08-create-command-and-todo-template.md` - S08 handoff for the generated project shape used by `tauriel run`.
- `docs/specs/0.1/s09-dev-loop-reload-spike.md` - S09 handoff for whether S10 may enable VM-service fast path or must ship restart-only Dart code changes.
- `docs/DECISIONS.md#current-adrs` - ADR-001 remains the current lifecycle decision; ADR-004 keeps the Shelf Handler as the transport seam.
- `docs/STACK.md#frameworks--libraries` - Dart SDK, `args`, `shelf`, `logging`, `path`, and `test` baselines for CLI/runtime work.
- `docs/LEARNINGS.md#htmx--sse` - htmx 4 SSE is fetch-based and drops on hidden webview when `pauseOnBackground: true`; check before tuning reconnect behavior.

## Acceptance Scenarios

- [ ] **S01 [OC01] [TI01,TI02] Valid project starts in native dev mode**
  - **Given** an S08-generated Tauriel project `myapp` with Tauriel package dependencies and no fixed-port conflict
  - **When** the developer runs `cd myapp && tauriel run`
  - **Then** the CLI detects the project, starts from source with JIT and the VM service enabled, binds `127.0.0.1` on the selected or auto-assigned port, prints `http://127.0.0.1:PORT/`, and opens the S07 native Webview with debug behavior active

- [ ] **S02 [OC04] [TI01,TI06] Invalid project and busy port fail before partial startup**
  - **Given** the current directory is not a Tauriel project, or `--port 4500` is already in use
  - **When** the developer runs `tauriel run`
  - **Then** startup exits non-zero before opening a Webview, prints an actionable `not a Tauriel project` or port-in-use message naming `4500`, and leaves no server isolate, watcher, VM-service process, or bound port behind

- [ ] **S03 [OC02] [TI03] Template and CSS edits update the visible page without restart**
  - **Given** `tauriel run` is serving the generated todo template in a native Webview
  - **When** the developer edits a Trellis template or CSS file
  - **Then** the running Webview reflects the change in < 2 s without killing the server isolate, and the CLI reports the template/CSS reload outcome with any template syntax error naming the template and line

- [ ] **S04 [OC02,OC03] [TI04,TI05] Dart edits follow the S09-backed reload contract**
  - **Given** S09 has recorded either VM-service fast-path support or restart-only behavior for v0.1
  - **When** the developer changes a command handler while `tauriel run` is active
  - **Then** S10 applies that decision: a validated fast path calls `reloadSources` and new requests hit changed code in < 3 s, while refuted/inconclusive fast path uses isolate restart in < 10 s; either path reports `reloaded`, `restarted`, or `failed with reason`

- [ ] **S05 [OC03] [TI05] Dev restart preserves session security and reconnect behavior**
  - **Given** an already-open page has current CSRF key material and an active SSE connection
  - **When** a Dart reload failure or crash triggers the restart fallback
  - **Then** the server isolate is replaced behind the same `127.0.0.1:PORT`, subsequent mutating requests from the open page still pass CSRF validation, and SSE reconnects without a manual page reload

- [ ] **S06 [OC04] [TI06,TI07] Restart failure and shutdown paths clean up deterministically**
  - **Given** `tauriel run` has active watchers, a native Webview, server isolate state, and VM-service/reload state
  - **When** restart fallback fails, the developer presses Ctrl+C, or the Webview window closes
  - **Then** the CLI prints a clear failure or shutdown message, terminates the Webview/server/watchers/dev process, exits with the correct status, and a follow-up run can reuse the same port without manual cleanup

## Structural Criteria

- [ ] S10 does not introduce a custom JS/native bridge; all app traffic remains HTMX + SSE over the loopback Shelf Handler.
- [ ] S10 does not weaken FR7: mutating routes stay CSRF-protected regardless of method, and run mode binds `127.0.0.1` only.
- [ ] S10 does not implement build packaging, app bundles, DMGs, signing, or create-template generation.
- [ ] VM-service fast-path behavior is only enabled when the S09 handoff records it as validated; otherwise Dart edits use restart-only fallback.
- [ ] Automated coverage exercises success startup, invalid project, busy port, template/CSS reload, Dart reload/restart, CSRF preservation, SSE reconnect, reload failure, Ctrl+C, and window close.

## Scope & Boundaries

### Work Areas
- `apps/tauriel_cli/lib/src/commands/run_command.dart` project detection, flags, dev launcher, output, and shutdown orchestration.
- `apps/tauriel_cli/bin/tauriel.dart` command registration and CLI error propagation.
- `apps/tauriel_cli/test/` run-command unit/integration harnesses, fake project fixtures, process/watch/reload assertions.
- `packages/tauriel_core/lib/src/app.dart` and `packages/tauriel_core/lib/src/config.dart` startup, loopback binding, debug/dev config, and server lifecycle surfaces consumed by run mode.
- `packages/tauriel_ffi/lib/src/ffi_shell.dart` native shell startup/shutdown integration consumed from S07.
- Generated-project/template fixtures from `templates/default/` or S08 output used to prove `tauriel run` end-to-end.

### What We're NOT Doing
- Build packaging, `.app` assembly, `.dmg` generation, signing, notarization, or Gatekeeper documentation - S11 owns packaging.
- `tauriel create` scaffolding or default-template feature work - S08 owns generated project content.
- Proving the dev-loop reload mechanism from scratch - S09 owns the spike; S10 consumes its recorded decision.
- Adding a custom JS/native bridge or browser IPC layer - the Shelf Handler, HTMX, and SSE remain the transport.
- Production hot reload - FR9 is dev-only; production behavior remains process-launch/runtime behavior.

## Architecture Decision

**Approach**: Implement `tauriel run` as the CLI-owned dev orchestrator around the ADR-001 server-isolate entrypoint, S07 native shell, S08 project shape, and S09 reload decision.
**Why this over alternatives**: Keeping orchestration in the CLI gives one owner for project detection, VM-service control, file watching, restart fallback, and process cleanup while preserving the transport-blind Shelf Handler seam.

## Technical Overview

`RunCommand` should validate the working directory before any long-lived startup, then launch the app from source in dev mode with debug behavior and VM-service access. The served app stays on `127.0.0.1:PORT`; the native shell opens only after the server URL/port is known. Template/CSS watchers drive Trellis/`trellis_dev` browser reload without replacing the server isolate. Dart edit handling follows the S09 handoff: use VM-service `reloadSources` only if validated, always retain isolate restart fallback, and pass restart bootstrap material so CSRF and reconnect behavior survive.

## Code Patterns & External References

```
# type | path#anchor or url                                                  | why needed (intent)
file   | apps/tauriel_cli/lib/src/commands/run_command.dart#RunCommand       | CLI surface for project detection, flags, dev startup, reload reporting, and shutdown
file   | apps/tauriel_cli/bin/tauriel.dart#main                               | CommandRunner registration and top-level CLI error behavior
file   | apps/tauriel_cli/pubspec.yaml                                        | CLI dependencies and test package baseline
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp                    | Server startup, handler seam, command/event surfaces consumed by dev mode
file   | packages/tauriel_core/lib/src/config.dart#AppConfig                  | Host, port, title, size, initial page, and debug config used by run mode
file   | packages/tauriel_core/lib/src/event_bus.dart#EventBus                | SSE stream surface that must reconnect after dev restart
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run             | Native shell startup/shutdown path supplied by S07
file   | templates/default/lib/main.dart#main                                 | Current template entrypoint until S08 final generated-project shape lands
doc    | docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md                 | Native shell handoff path
doc    | docs/specs/0.1/s08-create-command-and-todo-template.md               | Generated project handoff path
doc    | docs/specs/0.1/s09-dev-loop-reload-spike.md                          | Reload decision handoff path
doc    | docs/adrs/001-isolate-boundary-design.md#implementation-notes        | Server-isolate and dev-reload lifecycle contract
```

## Constraints & Gotchas

- **Constraint**: Execute S10 only after S07, S08, and S09 are available; S09 decides whether VM-service fast path is allowed or S10 must ship restart-only Dart edits.
- **Critical**: The main isolate cannot become a respawn supervisor after `webview_run()` starts; restart fallback must use the S09-selected actor.
- **Constraint**: The restart bootstrap must carry CSRF key material for the whole `tauriel run` session; generating a new token on every dev restart breaks already-open pages.
- **Avoid**: Claiming successful template/CSS reload from filesystem detection alone; the observable proof is the rendered Webview update in < 2 s.
- **Avoid**: Starting any watcher, server isolate, VM-service process, or shell before project validation and fixed-port checks pass.
- **ASSUMPTION (AUTO_MODE)**: If S09 has not produced a final reload decision when S10 execution begins, treat that as an execution blocker rather than guessing; if S09 is inconclusive, use the PRD default restart-only path.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Run command validates Tauriel projects before startup
  - Detect a Tauriel project through `pubspec.yaml` Tauriel dependencies and the S08-generated shape; reject invalid directories and busy fixed ports before starting watchers, server isolates, VM service, or shell.
  - **Verify**: `dart test apps/tauriel_cli --name "run validates Tauriel project and rejects busy fixed port before startup"` asserts `not a Tauriel project`, `4500`, no Webview open, no watcher, no server isolate, no VM-service process, and no bound port remain.

- [ ] **TI02** Dev startup runs from source with VM service and opens the native shell
  - Start the app in source/JIT dev mode with VM-service access, bind only `127.0.0.1`, print `http://127.0.0.1:PORT/`, and open the S07 shell only after the server URL is ready.
  - **Verify**: `dart test apps/tauriel_cli --name "run starts source dev app with VM service loopback URL and native shell"` asserts JIT/source launch, VM-service URI capture, `127.0.0.1`, printed URL, debug shell mode, and successful S08 todo page response.

- [ ] **TI03** Template and CSS reloads reach the Webview under the FR9 threshold
  - Use Trellis devMode/`trellis_dev` and file watching so template/CSS edits update the rendered page without server-isolate restart; report syntax errors with template name and line.
  - **Verify**: `dart test apps/tauriel_cli --name "run reloads template and css edits visibly under 2 seconds without server restart"` asserts visible HTML/CSS change in < 2 s, unchanged server isolate identity, and template syntax errors include template path plus line.

- [ ] **TI04** Dart edit handling follows the S09 reload decision and reports outcomes
  - Implement the S09-backed path: validated VM-service fast path calls `reloadSources` and falls back on failure; refuted or inconclusive S09 outcome uses restart-only behavior.
  - **Verify**: `dart test apps/tauriel_cli --name "run applies S09 reload decision and reports reloaded restarted or failed with reason"` asserts `< 3 s` fast-path behavior when enabled, `< 10 s` restart fallback, new command-handler output after change, and exact outcome words `reloaded`, `restarted`, and `failed with reason`.

- [ ] **TI05** Dev restart preserves port, CSRF key material, and SSE recovery
  - Keep the same loopback port and pass restart bootstrap material through the selected restart actor so already-open pages can continue mutating requests and SSE reconnects automatically.
  - **Verify**: `dart test apps/tauriel_cli --name "run restart preserves same port csrf key material and sse reconnect"` asserts unchanged `127.0.0.1:PORT`, successful post-restart mutating request with the pre-restart token, and SSE reconnect without manual page reload.

- [ ] **TI06** Run mode failures are actionable and clean
  - Cover invalid project, busy fixed port, template syntax error, VM-service reload failure, and restart failure with specific messages and correct exit/status behavior.
  - **Verify**: `dart test apps/tauriel_cli --name "run failures are actionable and leave no dev resources"` asserts every error suggests a fix and no watchers, server isolates, VM-service processes, shell handles, or ports remain after failure.

- [ ] **TI07** Ctrl+C and window close stop the whole dev session
  - Wire signal/window-close handling so shell, server isolate, watchers, and any child/dev process terminate together and repeated runs can reuse the port.
  - **Verify**: `dart test apps/tauriel_cli --name "run ctrl c and window close terminate shell server watchers and free port"` asserts Ctrl+C and Webview close both exit cleanly, free the same port, and leave no orphan process.

- [ ] **TI08** Run-mode architecture and scope boundaries remain intact
  - Keep S10 inside run-mode orchestration: no custom JS/native bridge, no non-loopback bind, no build packaging behavior, no create-template generation, and no VM-service fast path unless S09 validates it.
  - **Verify**: `dart test apps/tauriel_cli --name "run preserves transport security and scope boundaries" && ! rg "webview_bind|JavaScriptChannel|0\\.0\\.0\\.0|tauriel build|dmg|codesign" apps/tauriel_cli/lib/src/commands/run_command.dart packages/tauriel_core packages/tauriel_ffi` asserts no bridge path, no non-loopback bind, no packaging behavior in run mode, and restart-only fallback when S09 does not validate the fast path.

### Testing Strategy

- Use CLI integration tests with generated-project fixtures from S08 and fakes/adapters for VM-service, watcher, and native-shell boundaries where a real macOS Webview cannot run in CI.
- Keep at least one macOS/manual or smoke path for actual S07 shell startup and visible template/CSS reload, because watcher events alone do not prove Webview update behavior.

### Validation

- Visual validation is required for template/CSS reload: capture before/after Webview state and prove the visible update, not only CLI logs.
- Do not accept a VM-service fast-path implementation unless it follows the recorded S09 outcome.

### Execution Contract

- Complete S07, S08, and S09 first; S10 consumes their resulting public/runtime contracts and FIS handoff paths.
- If S09 records refuted or inconclusive VM-service behavior, implement restart-only Dart edit handling for v0.1 and keep the fast path out of the success path.

## Final Validation Checklist

- [ ] `tauriel run` succeeds against the S08 generated project on macOS through the S07 shell.
- [ ] Restart fallback and shutdown have no orphan process, watcher, or port leak after repeated runs.

## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

_No observations recorded yet._
