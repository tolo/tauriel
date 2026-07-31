# Runtime lifecycle and transport seam

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S01

## Feature Overview and Goal

**Intent**: Give Tauriel apps a reliable run contract that keeps developer state inside the server isolate while exposing one Shelf Handler seam for macOS loopback HTTP and later non-socket adapters.

**Expected Outcomes**

- [OC01] Developers can start an app through `Tauriel.run(config, setup)` using a top-level or static setup function without sending arbitrary app state across isolates.
- [OC02] Core runtime produces one transport-blind Shelf `Handler` that loopback HTTP and future adapters can consume without socket-specific assumptions.
- [OC03] Startup, config, and server-isolate failure paths fail before window navigation or terminate production predictably with actionable errors.
- [OC04] Window close and Ctrl+C shut down the webview, HTTP server, event resources, and isolates without orphan processes or port leaks.

## Required Context

### From `docs/specs/0.1/plan.json` – "S01 story brief"
<!-- source: docs/specs/0.1/plan.json#stories.S01 -->
<!-- extracted: 2026-07-05 -->
> Establish the app lifecycle contract from `Tauriel.run` through server-isolate startup, port handshake, transport-blind Shelf handler creation, basic `AppConfig` validation, and clean production shutdown. Includes the public setup shape, process failure behavior, and a mount slot for an externally-built Shelf `Handler` in the ordered composition (API shape only); excludes concrete command/page/SSE/static implementations beyond the handler extension points consumed by later stories.
>
> This story owns the shared handler composition seam that later routing stories extend. The external-handler mount slot (docs/specs/dartclaw-host-app-requirements.md R1, added 2026-07-05) is API shape only: mounted before app `web/` fallback, unmatched requests fall through; security composition around it is S06/ADR-005.

### From `docs/specs/dartclaw-host-app-requirements.md` – "R1: Mount an externally-built Shelf handler/router"
<!-- source: docs/specs/dartclaw-host-app-requirements.md#r1--mount-an-externally-built-shelf-handlerrouter-critical-seam -->
<!-- extracted: 2026-07-05 -->
> DartClaw's app UI is an existing Shelf router (pages, HTMX fragment endpoints, SSE streams), not something rebuilt on Tauriel's command/page registry. Needed: `TaurielApp` accepts/mounts an externally-built `Handler` (or router) alongside — or instead of — its own registry, served through the same transport seam (ADR-004's "one transport-agnostic Handler" already points this way).

### From `docs/specs/0.1/plan.json` – "S01 shared decisions"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-07-05 -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> Server isolate owns app construction: S01 establishes the top-level/static setup contract; S02-S04 and S08 rely on handlers, templates, and event state being constructed inside the server isolate.
>
> Route precedence is centralized: S01 defines handler composition and precedence; S02-S05 add commands, pages, events, and static assets into that order without each story inventing a router.
>
> External handler mounts into the slot order: S01 defines a mount slot where an externally-built Shelf Handler is served through the same transport-blind seam (first consumer: DartClaw); S06 security middleware composes around that slot per ADR-005 instead of double-applying or conflicting.

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR1"
<!-- source: docs/specs/0.1/prd.md#fr1-app-lifecycle--isolate-boundary -->
<!-- extracted: 070e1fd -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR7 CSRF"
<!-- source: docs/specs/0.1/prd.md#fr7-security-baseline -->
<!-- extracted: 070e1fd -->
> CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR7 loopback"
<!-- source: docs/specs/0.1/prd.md#fr7-security-baseline -->
<!-- extracted: 070e1fd -->
> Shelf binds `127.0.0.1` only - never `0.0.0.0`.

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR11"
<!-- source: docs/specs/0.1/prd.md#fr11-vendored-frontend-bundle -->
<!-- extracted: 070e1fd -->
> HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR5"
<!-- source: docs/specs/0.1/prd.md#fr5-asset-serving--resolution -->
<!-- extracted: 070e1fd -->
> `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR10"
<!-- source: docs/specs/0.1/prd.md#fr10-cli--tauriel-build -->
<!-- extracted: 070e1fd -->
> v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.

### From `docs/specs/0.1/prd.md` – "Binding Constraint FR14"
<!-- source: docs/specs/0.1/prd.md#fr14-spike--ios-feasibility -->
<!-- extracted: 070e1fd -->
> Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` – "FR1: App Lifecycle & Isolate Boundary"
<!-- source: docs/specs/0.1/prd.md#fr1-app-lifecycle--isolate-boundary -->
<!-- extracted: 070e1fd -->
> Central app class and run protocol per ADR-001. `main()` calls `Tauriel.run(config: AppConfig(...), setup: appSetup)`; the framework spawns the server isolate, constructs the entire app (routes, handlers, Trellis engine, EventBus) inside it via the top-level `setup` function, performs the port handshake, then surrenders the main thread to `webview_run()`.
>
> `Tauriel.run()` accepts a sendable `AppConfig` and a top-level (or static) `setup` function; nothing else crosses the isolate boundary except the port handshake.
>
> Inside `setup`, `app.command()`, `app.page()`, and `app.emit()` work with ordinary closures capturing app state (`app.use()` middleware is US14, Could/P2 - not part of this AC).
>
> Window close and Ctrl+C terminate the webview, server, and all isolates cleanly (no orphan processes, no port leaks).
>
> In production builds, server-isolate death (crash or unhandled exit) terminates the app process - the main isolate monitors the isolate's exit/error ports before blocking in `webview_run()`; there is no isolate supervision/respawn in v0.1 production (dev-mode restart is FR9).
>
> An unsendable `setup` function fails fast with an actionable error message explaining the top-level/static requirement (runtime detection of "top-level" itself is not possible in Dart; unsendability is the enforceable contract).
>
> `AppConfig` fields type-checked; fixed port must be 1024-65535 or absent (auto-assign).

### From `docs/specs/0.1/prd.md` – "User Stories US06 and US13"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd -->
> US06: `tauriel run` starts the Shelf server in the server isolate and opens a macOS webview window at `http://127.0.0.1:PORT/`.
>
> US13: Webview, Shelf server, and all isolates terminate without orphan processes or port leaks.

### From `docs/specs/0.1/prd.md` – "Flow 1: Create and Run a New App"
<!-- source: docs/specs/0.1/prd.md#flow-1-create-and-run-a-new-app -->
<!-- extracted: 070e1fd -->
> Developer runs `cd myapp && tauriel run`.
>
> Server isolate starts (JIT, VM service on), binds `127.0.0.1` on an auto-assigned port; native window opens at the served URL.
>
> Ctrl+C or window close stops everything cleanly.

### From `docs/adrs/001-isolate-boundary-design.md` – "Decision"
<!-- source: docs/adrs/001-isolate-boundary-design.md#decision -->
<!-- extracted: 070e1fd -->
> Option D - top-level entrypoint; the entire app lives in the server isolate.
>
> `main()` spawns the background isolate, passing one top-level (or static) setup function plus a sendable `AppConfig`. Routes, handlers, Trellis engine, and EventBus are all constructed *inside* the server isolate. The main isolate performs the port handshake, then surrenders the main thread to `webview_run()`.

### From `docs/adrs/001-isolate-boundary-design.md` – "Implementation Notes"
<!-- source: docs/adrs/001-isolate-boundary-design.md#implementation-notes -->
<!-- extracted: 070e1fd -->
> Spawn protocol: `Isolate.spawn(_serverMain, _Bootstrap(setup, config, replyPort))`; server isolate replies with bound port; main isolate then navigates webview.
>
> Production (`tauriel build`): AOT - hot reload is dev-only by nature.

### From `docs/adrs/004-transport-seam.md` – "Decision"
<!-- source: docs/adrs/004-transport-seam.md#decision -->
<!-- extracted: 070e1fd -->
> Option B - the Shelf `Handler` is the seam. No additional abstraction layer.
>
> `tauriel_core` produces exactly one Shelf `Handler` (`FutureOr<Response> Function(Request)` - transport-agnostic by type).
>
> v0.1 macOS: `shelf_io.serve(handler, '127.0.0.1', port)` - loopback HTTP is just the first adapter.
>
> iOS later: the Swift host bridges `WKURLSchemeTask` -> in-process Shelf `Request` -> same handler -> streams the `Response` back via `didReceive` chunks. No socket.
>
> SSE is modeled as a streamed `Response` body (`Content-Type: text/event-stream`), so the event bus rides either transport unchanged.
>
> Per findings filter: no named `TaurielTransport` interface until the iOS spike passes.

### From `docs/adrs/004-transport-seam.md` – "Discipline rules"
<!-- source: docs/adrs/004-transport-seam.md#discipline-rules-enforced-in-core-transport-blind -->
<!-- extracted: 070e1fd -->
> Core code must not assume socket semantics (no reliance on remote address, connection counts, or port identity for logic or security).
>
> Server->client push is only ever a streamed response body - no transport-specific push channel.

### From `docs/ARCHITECTURE.md` – "System Overview and Data Flow"
<!-- source: docs/ARCHITECTURE.md#system-overview -->
<!-- extracted: 070e1fd -->
> Tauriel is a Dart Shelf HTTP server fronted by an OS-native webview. The webview loads `localhost:PORT`; the server serves HTML fragments, static assets, command endpoints, and an SSE stream. Because the webview talks to the backend over HTTP, **HTMX + SSE over localhost _is_ the IPC** - there is no custom JS<->native bridge.
>
> `tauriel run` starts the Shelf server in a **background isolate**, then launches the webview shell on the main thread.
>
> Window close or Ctrl+C -> graceful shutdown of webview, Shelf server, and isolates (no orphan processes or port leaks).

### From `docs/UBIQUITOUS_LANGUAGE.md` – "Core Framework"
<!-- source: docs/UBIQUITOUS_LANGUAGE.md#core-framework -->
<!-- extracted: 070e1fd -->
> IPC: The HTMX + SSE over localhost HTTP that replaces a JS<->native bridge.
>
> Shell: The native FFI layer that opens/owns the OS webview window.
>
> Webview: The OS-native web renderer (WKWebView on macOS) loading `localhost:PORT`.
>
> App Config: `AppConfig(title, width, height, port, debug)` applied to window + server.

## Deeper Context

- `docs/specs/0.1/prd.md#constraints` - broader v0.1 constraints, including main-thread surrender and Shelf as public dependency.
- `docs/specs/0.1/prd.md#decisions-log` - why ADR-001 and ADR-004 are current over older transport and isolate alternatives.
- `docs/LEARNINGS.md#isolates--concurrency` - reserved for recurring lifecycle traps; currently no isolate entries.

## Acceptance Scenarios

- [x] **S01 [OC01,OC02] [TI01,TI03,TI05] Shell starts only after the server binds**
  - **Given** a Dart app calls `Tauriel.run(config: AppConfig(port: null), setup: appSetup)` with `appSetup` as a top-level or static function
  - **When** the runtime starts the app
  - **Then** the server isolate constructs `TaurielApp`, runs `appSetup`, binds `127.0.0.1` on an auto-assigned port, and the shell receives `http://127.0.0.1:PORT/` only after the port handshake completes

- [x] **S02 [OC01] [TI01,TI03] Setup closures keep app state inside the server isolate**
  - **Given** `appSetup` creates ordinary Dart state and registers command/page/event extension entries that close over it
  - **When** startup runs through the server-isolate bootstrap
  - **Then** setup completes without trying to send that captured state across isolates, and only `AppConfig` plus the port/error handshake cross the isolate boundary

- [x] **S03 [OC03] [TI02] Invalid config fails before any shell navigation**
  - **Given** an `AppConfig` requests fixed port `1023`, fixed port `65536`, or a widened bind host such as `0.0.0.0`
  - **When** `Tauriel.run` validates startup inputs
  - **Then** startup fails before spawning or navigating the webview, with an actionable error naming `1024-65535` or `127.0.0.1`

- [x] **S04 [OC03] [TI01,TI03,TI05] Startup failure reports the root cause before opening a window**
  - **Given** a fixed port is already occupied, setup throws, or the setup function is unsendable
  - **When** the runtime starts
  - **Then** the app exits non-zero before any webview opens, reports the underlying port/setup/sendability error, and the sendability error states the top-level or static setup requirement

- [x] **S05 [OC03] [TI05,TI06] Production server-isolate death terminates the app**
  - **Given** a production app has completed startup and the main isolate is about to block in `webview_run()`
  - **When** the server isolate crashes or exits unexpectedly
  - **Then** the main process observes the isolate exit/error port and terminates rather than supervising or respawning the server isolate

- [x] **S06 [OC04] [TI06] Window close and Ctrl+C release all runtime resources**
  - **Given** a Tauriel app is running on a loopback port with event resources initialized
  - **When** the webview closes or Ctrl+C is received
  - **Then** the webview, Shelf server, EventBus, and spawned isolates shut down, and the previously bound port can be rebound by a subsequent process

- [x] **S07 [OC02] [TI04] The same Shelf Handler works through loopback and direct invocation**
  - **Given** the server isolate has built the app handler
  - **When** tests invoke that handler directly as a Shelf `Handler` and through `shelf_io.serve(handler, '127.0.0.1', port)`
  - **Then** both paths use the same handler object and no core logic depends on remote address, connection counts, port identity, or a custom `TaurielTransport` interface

- [x] **S08 [OC02] [TI04] An externally-built Shelf Handler mounts into the slot order**
  - **Given** setup mounts an externally-built Shelf `Handler` on `TaurielApp` (with or without Tauriel command/page registrations)
  - **When** requests route through `TaurielApp.buildHandler()`
  - **Then** framework slots (security wrapper, `/command/*`, registered pages, `/events`, `/assets/*`) keep precedence, the mounted handler serves its own routes through the same transport-blind handler, and requests it does not match (404) fall through to the app `web/` fallback and final 404 without a parallel router

## Structural Criteria

- [x] `tauriel_core` remains native-shell-free: no dependency on `tauriel_ffi`, `dart:ffi`, or webview libraries.
- [x] No `TaurielTransport` or equivalent custom transport abstraction is introduced; Shelf `Handler` remains the public transport seam.
- [x] Existing `CommandRegistry`, `EventBus`, and response types remain importable for S02-S04.
- [x] S01 tests do not claim concrete command routing, page rendering, SSE endpoint behavior, static asset resolution, or CSRF enforcement complete beyond extension points and the loopback bind invariant.

## Scope & Boundaries

### Work Areas
- Runtime API and exports around `Tauriel.run`, `TaurielApp`, and `AppConfig`.
- Server-isolate bootstrap, port/error handshake, and lifecycle state.
- Central Shelf `Handler` composition seam and route-precedence extension points, including the external-handler mount slot.
- Shell-facing lifecycle protocol, server-isolate monitoring, and fake shell test hooks.
- Lifecycle-focused package tests for `tauriel_core` and `tauriel_ffi`.

### What We're NOT Doing
- Concrete `POST /command/<name>` routing, command response conversion, or `CommandContext` expansion - S02 owns it.
- Trellis page/fragment rendering and template loader behavior - S03 owns it.
- `/events`, SSE wire format, `app.refresh()`, and stream-action helpers - S04 owns it.
- Static asset resolver, vendored HTMX/component assets, and `tauriel.js` - S05 owns it.
- CSRF middleware and security headers - S06 owns them; S01 only preserves loopback binding and a transport-blind seam where S06 can enforce them.
- Security composition around the mounted external handler - S06 owns enforcement per ADR-005 (resolved 2026-07-08: per-concern-typed `MountSecurity`, v0.1 values `baseline` default / `guest`); S01 fixes the mount slot's position, fall-through semantics, and the mount API shape including the `security: MountSecurity` parameter as shape-only pass-through.
- Full P1 `AppConfig` surface polish from US09 - S01 covers only lifecycle-critical title, size, port, host, and debug behavior; S13 tracks the deferred P1 release-polish gap.
- Public `app.use(middleware)` customization from US14 - P2 scope, deferred unless a later plan explicitly pulls it forward.

## Architecture Decision

**Approach**: Construct the app inside the server isolate from sendable bootstrap data, expose a single Shelf `Handler`, and let the native-capable shell surface handle webview startup after the port handshake.
**Why this over alternatives**: Sending `TaurielApp` or route closures across isolates breaks ADR-001; adding `TaurielTransport` breaks ADR-004 with no second validated adapter.

## Technical Overview

`tauriel_core` should own `AppConfig`, `TaurielApp`, setup execution, handler construction, HTTP serving primitives, and a shell-facing lifecycle protocol without importing the native shell. S01 proves the protocol with fake shell/navigation tests: spawn the server isolate with `AppConfig` and setup, wait for the bound port, expose isolate exit/error signals, and coordinate shutdown. S07 owns the real `FfiShell`, webview C bindings, navigation, `webview_run()`, and native window-close behavior. Concrete route implementations stay as route-slot consumers so S02-S05 plug into one ordered handler instead of each story inventing routing.

## Code Patterns & External References

```
# type | path#anchor                                      | why needed (intent)
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp | Current app surface, handler stub, and serve lifecycle to evolve
file   | packages/tauriel_core/lib/src/config.dart#AppConfig | Current config defaults and validation target
file   | packages/tauriel_core/lib/src/command.dart#CommandRegistry | Existing command registry must remain server-isolate local
file   | packages/tauriel_core/lib/src/event_bus.dart#EventBus | Existing event resource must close during lifecycle shutdown
file   | packages/tauriel_core/lib/tauriel_core.dart         | Public core exports must keep S02-S04 surfaces importable
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run | Current shell/isolate harness crosses `TaurielApp`; replace with setup bootstrap
file   | packages/tauriel_ffi/lib/tauriel_ffi.dart           | Native-capable public export surface for runtime launch helpers
```

## Constraints & Gotchas

- **ASSUMPTION (AUTO_MODE)**: `Tauriel.run` may live on the native-capable runtime surface (`tauriel_ffi` or a later aggregate package), but `tauriel_core` must not depend on FFI or webview code.
- **Constraint**: `packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run` currently sends a `TaurielApp` through `Isolate.spawn`; S01 must invert this to send setup/config only.
- **Constraint**: Fixed ports are valid only in `1024-65535`; auto-assignment is the default path; binding stays `127.0.0.1`.
- **Avoid**: Production isolate supervision/respawn - instead terminate on server-isolate crash or unhandled exit. Dev restart belongs to FR9/S10.
- **Avoid**: A custom JS/native bridge, socket-specific security logic, or `TaurielTransport`; the Shelf `Handler` is the seam.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Public runtime entrypoint accepts sendable config and setup contract
  - Preserve `TaurielApp` as the setup target; expose `Tauriel.run(config, setup)` from a native-capable runtime surface without making `tauriel_core` import FFI.
  - **Verify**: `dart test packages/tauriel_core --plain-name "Tauriel.run setup contract"` proves top-level/static setup starts, unsendable setup fails before shell navigation, and the error contains `top-level or static`.

- [x] **TI02** App Config validation enforces lifecycle defaults and loopback binding
  - Follow `packages/tauriel_core/lib/src/config.dart#AppConfig`; support auto-assigned port when absent/default and fixed ports only in `1024-65535`; reject any widened bind host.
  - **Verify**: `dart test packages/tauriel_core --plain-name "AppConfig lifecycle validation"` proves port `null`, port `0`, or absent port auto-assigns, `1023` and `65536` fail, `0.0.0.0` fails, and successful binds use `127.0.0.1`.

- [x] **TI03** Server isolate bootstrap constructs all app state inside the isolate
  - Define the bootstrap protocol consumed by the shell: only `AppConfig`, setup reference, and handshake/error/exit messages cross the boundary. S07 replaces the real `FfiShell` implementation with this protocol.
  - **Verify**: `dart test packages/tauriel_core --plain-name "server isolate bootstrap"` proves setup executes inside the server isolate, captured setup state is never sent across isolates, and setup throw/port bind errors return before window startup.

- [x] **TI04** Route-slot API and precedence are transport-blind and centrally ordered
  - `TaurielApp.buildHandler()` remains a Shelf `Handler`; define one concrete internal composition surface with ordered slots: security/middleware wrapper, `/command/*`, registered pages, `/events`, `/assets/*`, mounted external handler, app `web/` fallback, and final 404. S02-S06 must register or consume their slot instead of adding parallel router logic. The mount slot accepts one externally-built Shelf `Handler`; a mounted-handler 404 falls through to later slots (cascade semantics), so mounting works alongside or instead of Tauriel's own registries. The mount API shape includes the ADR-005 `security: MountSecurity` parameter (default `MountSecurity.baseline`; v0.1 values `baseline`/`guest`) as shape-only pass-through - S06 wires enforcement.
  - **Verify**: `dart test packages/tauriel_core --plain-name "transport blind route slots"` proves direct Shelf invocation and `shelf_io.serve(handler, '127.0.0.1', port)` share the same slot order; placeholder slot handlers for commands, pages, events, framework assets, mounted external handler, app assets, and final 404 run in precedence order with mounted-handler 404 falling through; `rg "TaurielTransport|remoteAddress|connectionInfo|0\\.0\\.0\\.0" packages/tauriel_core/lib` finds no transport abstraction, socket-security dependency, or widened bind.

- [x] **TI05** Fake shell startup waits for the server handshake and monitors server-isolate failure
  - Provide test-only or injectable fake shell/navigation hooks that consume the lifecycle protocol. Do not bind to the webview C library here; S07 owns the real `FfiShell`.
  - **Verify**: `dart test packages/tauriel_ffi --plain-name "shell protocol waits for server handshake"` proves fake navigation receives `http://127.0.0.1:PORT/` only after the port handshake, setup/startup failure opens no fake window, and production server-isolate crash triggers the protocol's terminate-app signal.

- [x] **TI06** Runtime shutdown releases the webview, server, event resources, and isolates
  - Ensure protocol-driven shutdown closes the `HttpServer`, `EventBus`, and spawned isolate resources; keep cleanup idempotent for repeated signals. S07 wires real webview window close and Ctrl+C into this protocol.
  - **Verify**: `dart test packages/tauriel_core --plain-name "runtime clean shutdown" && dart test packages/tauriel_ffi --plain-name "runtime protocol clean shutdown"` proves fake window close and Ctrl+C paths release the bound port for immediate rebinding and leave no live server isolate.

### Testing Strategy
- Use fake shell/webview adapters for sequencing and shutdown; S07 owns real webview C binding smoke tests.
- Isolate tests should assert observable handshakes and cleanup, not private implementation names.

### Validation
- Run `dart analyze` after the package tests above; lifecycle changes touch public exports and isolate code.

### Execution Contract
- Complete TI01-TI03 before TI05-TI06 so shell tests consume the final bootstrap contract.

## Final Validation Checklist

- [x] `dart analyze` passes from the workspace root.
- [x] `dart test packages/tauriel_core` passes.
- [x] `dart test packages/tauriel_ffi` passes.

## Implementation Observations

> _Managed by exec-spec post-implementation – append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

_No observations recorded yet._
