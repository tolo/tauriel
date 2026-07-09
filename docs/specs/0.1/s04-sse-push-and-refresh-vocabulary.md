# SSE Push and Refresh Vocabulary

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S04

## Feature Overview and Goal

**Intent**: Give Tauriel apps a transport-blind server push contract so backend state changes can update every
connected UI without a custom native bridge or per-feature DOM-id bookkeeping.

**Expected Outcomes**:

- [OC01] Developers can publish named events, refresh signals, and capped stream actions from Dart.
- [OC02] Connected clients receive push messages through `GET /events` as a streamed Shelf response.
- [OC03] Refresh and reconnect behavior avoids duplicate self-refresh while recovering from lost SSE streams.
- [OC04] Multi-region partial payloads have deterministic target and swap semantics for the browser runtime to consume.

## Required Context

### From `docs/specs/0.1/plan.json` – "S04 story and shared constraints"
<!-- source: docs/specs/0.1/plan.json#stories.S04 -->
<!-- extracted: working-tree 2026-06-12 -->
> "scope": "Deliver the server-side SSE event bus, streamed `/events` response, `app.emit`, `app.refresh`, capped stream-action helpers, request-id refresh de-duplication contract, reconnect recovery contract, and multi-region partial update semantics. Includes server wire format and client-facing contract boundaries; excludes vendoring the browser runtime files and CSRF token attachment."
>
> "notes": "The concrete `tauriel.js` implementation of client hooks is owned by S05."
>
> Shared decisions applying to S04:
> - "Shelf Handler remains the seam": "S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface."
> - "Server isolate owns app construction": "S01 establishes the top-level/static setup contract; S02-S04 and S08 rely on handlers, templates, and event state being constructed inside the server isolate."
> - "Route precedence is centralized": "S01 defines the ordered route-slot API and precedence; S02-S06 consume command, page, event, asset, and security slots without each story inventing a router."
> - "tauriel.js owns browser runtime glue": "S05 owns vendored client runtime assets; S04 and S06 define the SSE and CSRF server contracts that tauriel.js must consume."
>
> Binding constraints:
> - "`webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001)."
> - "CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored."
> - "Shelf binds `127.0.0.1` only - never `0.0.0.0`."
> - "HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts)."
> - "`tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003)."
> - "v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands."
> - "Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time)."

### From `docs/specs/0.1/prd.md` – "US03 and US04"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | US03 | As a developer, I want to push updates from backend to frontend so the UI updates in real time | `app.emit('event', data)` delivers an SSE event the page consumes via the htmx 4 SSE extension; DOM updates without user action | Must / P0 |
> | US04 | As a developer, I want a refresh-by-default push primitive so I don't bookkeep DOM ids for every update | `app.refresh()` triggers a client re-fetch + idiomorph of the current page, with Tauriel-managed scroll/focus and `data-permanent` preservation | Must / P0 |

### From `docs/specs/0.1/prd.md` – "FR3: SSE Event Bus & Push Vocabulary"
<!-- source: docs/specs/0.1/prd.md#fr3-sse-event-bus--push-vocabulary -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Server→client push over a streamed `text/event-stream` response (the transport-seam form per ADR-004), consumed by htmx 4's fetch-based SSE extension. Push API has three tiers: `app.refresh()` (default), a small capped stream-action vocabulary, and raw `app.emit()`.
>
> **Acceptance Criteria**:
> - [ ] Built-in `GET /events` SSE endpoint modeled as a streamed Shelf `Response` body (no transport-specific push channel).
> - [ ] `app.refresh()` emits a refresh signal; the client re-fetches the current page and morphs it (idiomorph), while Tauriel's client layer preserves scroll position, focus, and `data-permanent` elements where HTMX's native preservation semantics are insufficient.
> - [ ] Request-id de-duplication (Turbo 8 semantics): `tauriel.js` attaches a generated request id to each mutating request; refresh signals carry the id of the originating request; the client that initiated that request suppresses its own refresh (it already swapped the response).
> - [ ] Stream-action vocabulary: typed Dart helpers for at most the Turbo-inspired set (append, prepend, before, after, replace, update, remove, morph, refresh) targeting elements by id; the vocabulary is deliberately capped – new actions require a PRD-level decision.
> - [ ] `app.emit('eventName', data)` sends named events with JSON data to all connected clients; data accepts Map, List, String, num, bool.
> - [ ] Multiple concurrent SSE clients all receive events (broadcast); disconnected clients are cleaned up with no memory leak.
> - [ ] Client reconnect (htmx 4 built-in exponential backoff) recovers the stream after a server-isolate restart; `pauseOnBackground` is disabled in the Tauriel SSE configuration (desktop windows report hidden states; the stream must persist).
> - [ ] On SSE reconnect, the client re-fetches and morphs the current page (`tauriel.js` reconnect handler) – events emitted while disconnected are lost by design, so reconnect recovery must not depend on them.
> - [ ] Multi-region updates from one event supported via `<hx-partial>` payloads: an unnamed SSE `data:` frame (or HTML response) may contain one or more `<hx-partial>` elements; each partial must declare `hx-target` (CSS selector) or `id` (shorthand for `#id`), `hx-target` wins when both are present, `hx-swap` is optional and defaults to `innerHTML`, the wrapper is discarded, and partials apply in document order after the main swap.
>
> **Inputs / Outputs**:
> - **Inputs**: `app.refresh()`, stream-action helper calls, `app.emit(String, Object)`.
> - **Outputs**: SSE frames (`event:` + `data:`); DOM updates via morph/swap on the client.

### From `docs/specs/0.1/prd.md` – "Flow 4: Push Server State to the UI"
<!-- source: docs/specs/0.1/prd.md#flow-4-push-server-state-to-the-ui -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> 1. Default path: a background task calls `app.refresh()`; every connected page re-fetches and morphs while Tauriel preserves scroll, focus, and `data-permanent` elements; no DOM-id bookkeeping.
> 2. High-frequency path: the handler uses a stream-action helper (e.g. append to a list, update a badge) for targeted updates where a full refresh is wasteful.
> 3. Failure path: the server isolate restarts (crash or hot-restart); the SSE client reconnects with backoff and the UI recovers via refresh.

### From `docs/specs/0.1/prd.md` – "Edge Cases"
<!-- source: docs/specs/0.1/prd.md#edge-cases -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | SSE client disconnects mid-stream | Removed from broadcast list, no error propagation | Client reconnects with backoff |
> | Server isolate dies in dev (crash or hot-restart) | Webview stays open; the dev loop (FR9) respawns the isolate on the same port; SSE reconnects | Automatic – htmx 4 backoff + client re-fetch/morph on reconnect (FR3) |
> | Multiple SSE clients connected | All receive broadcast events | n/a |

### From `docs/adrs/004-transport-seam.md` – "Decision"
<!-- source: docs/adrs/004-transport-seam.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option B — the Shelf `Handler` is the seam. No additional abstraction layer.**
>
> - `tauriel_core` produces exactly **one Shelf `Handler`** (`FutureOr<Response> Function(Request)` — transport-agnostic by type).
> - v0.1 macOS: `shelf_io.serve(handler, '127.0.0.1', port)` — loopback HTTP is just the first adapter.
> - iOS later: the Swift host bridges `WKURLSchemeTask` → in-process Shelf `Request` → same handler → streams the `Response` back via `didReceive` chunks. No socket.
> - **SSE is modeled as a streamed `Response` body** (`Content-Type: text/event-stream`), so the event bus rides either transport unchanged.
> - Per findings filter: **no named `TaurielTransport` interface until the iOS spike passes** — a one-implementation interface adds a layer with no second consumer. The seam is documented, not reified.
>
> ### Discipline rules (enforced in core, transport-blind)
>
> 1. CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** — never trust loopback binding alone. (Strengthened from "POST" 2026-06-12 with the v0.1 PRD reboot: htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored.)
> 2. Core code must not assume socket semantics (no reliance on remote address, connection counts, or port identity for logic or security).
> 3. Server→client push is only ever a streamed response body — no transport-specific push channel.

## Deeper Context

- `docs/ARCHITECTURE.md#system-overview` – broad Shelf + webview data flow; HTMX version text is stale for v0.1.
- `docs/STACK.md#frameworks--libraries` – Dart, Shelf, `test`, and lint baseline; HTMX version text is stale for v0.1.
- `docs/UBIQUITOUS_LANGUAGE.md#core-framework` – canonical terms: Event Bus, Emit, Page, IPC, Shell, Webview.
- `docs/LEARNINGS.md#htmx--sse` – htmx 4 SSE is fetch-based and `pauseOnBackground: true` drops hidden-window streams.
- `docs/DECISIONS.md#current-adrs` – ADR-004 is the current transport seam decision.

## Acceptance Scenarios

- [ ] **S01 [OC01,OC02] [TI01,TI02,TI04] Named events broadcast to every active SSE client**
  - **Given** two clients are connected to `GET /events`
  - **When** app code calls `app.emit('todo-count', {'count': 2})`
  - **Then** both streams receive an SSE frame with `event: todo-count` and JSON `data: {"count":2}`

- [ ] **S02 [OC01,OC03] [TI03,TI05] Refresh carries the originating request id when present**
  - **Given** a mutating request includes `X-Tauriel-Request-ID: req-123`
  - **When** the handler triggers a refresh signal for that mutation
  - **Then** the emitted refresh frame includes `req-123` so the S05 browser runtime can suppress self-refresh

- [ ] **S03 [OC01,OC04] [TI03,TI06] Capped stream actions target element ids**
  - **Given** a handler requests a targeted append for element id `todos`
  - **When** the stream-action helper emits the update
  - **Then** the SSE frame uses the capped action `append`, target id `todos`, and the supplied HTML payload

- [ ] **S04 [OC04] [TI07] Multi-region partial payloads resolve targets deterministically**
  - **Given** a payload contains `<hx-partial id="todos">A</hx-partial><hx-partial hx-target=".count" hx-swap="outerHTML">B</hx-partial>`
  - **When** the partial payload contract is parsed or serialized for the browser runtime
  - **Then** the regions resolve in document order as `#todos` with `innerHTML`, then `.count` with `outerHTML`, with wrapper elements discarded by the client contract

- [ ] **S05 [OC02,OC03] [TI02,TI08] Disconnect and reconnect are replay-free**
  - **Given** a client disconnects mid-stream and another client stays connected
  - **When** an event is emitted while the first client is disconnected and the first client later reconnects
  - **Then** the connected client receives the event, the disconnected client is cleaned up without error, and the reconnected stream receives only future events

- [ ] **S06 [OC02] [TI04,TI08] `/events` is a streamed read-only Shelf route**
  - **Given** the app handler receives `GET /events`
  - **When** the response starts
  - **Then** it has `Content-Type: text/event-stream`, streams event frames, and does not require a CSRF token because it is a safe read route

- [ ] **S07 [OC01] [TI01,TI06] Invalid push inputs are rejected before frames are emitted**
  - **Given** app code tries to emit unsupported JSON data or a stream action outside `append`, `prepend`, `before`, `after`, `replace`, `update`, `remove`, `morph`, `refresh`
  - **When** the push API validates the request
  - **Then** no SSE frame is emitted and the caller receives a deterministic argument error

## Structural Criteria

- [ ] `tauriel_core` still produces one Shelf `Handler` and introduces no custom transport abstraction.
- [ ] `/events` is server-side and read-only; mutating CSRF enforcement remains owned by S06.
- [ ] New public push types and helpers are exported through `package:tauriel_core/tauriel_core.dart`.
- [ ] S04 changes do not create or modify browser runtime assets; `tauriel.js` implementation remains S05.
- [ ] Core tests cover broadcast, disconnect cleanup, refresh request-id serialization, stream-action caps, partial semantics, and `/events` response headers.
- [ ] The refresh contract explicitly hands off scroll position, focused control, and `data-permanent` preservation to S05; server proof alone is not sufficient for FR3 refresh behavior.
- [ ] SSE delivery evidence covers the PRD `< 100 ms` `emit()`/`refresh()` to observable frame threshold for the server-side stream path.

## Scope & Boundaries

### Work Areas
- `packages/tauriel_core/lib/src/event_bus.dart`
- `packages/tauriel_core/lib/src/app.dart`
- `packages/tauriel_core/lib/src/response.dart`
- `packages/tauriel_core/lib/tauriel_core.dart`
- `packages/tauriel_core/test/`

### What We're NOT Doing
- Browser runtime implementation in `tauriel.js` – S05 owns vendored files, client hooks, DOM morphing, and CSRF header attachment.
- CSRF middleware or token delivery – S06 owns mutating request enforcement; S04 only keeps `/events` a safe read route.
- Durable event replay or buffering – PRD says events emitted while disconnected are lost by design.
- Custom transport interfaces or native push channels – ADR-004 keeps the Shelf `Handler` as the seam.
- Actions beyond `append`, `prepend`, `before`, `after`, `replace`, `update`, `remove`, `morph`, `refresh` – PRD-level decision required.

## Architecture Decision

**Approach**: Extend the existing `EventBus` and `TaurielApp` public API so push messages serialize onto the S01 `/events` route slot as a streamed Shelf `Response`; server helpers define the browser contract without implementing `tauriel.js`. See ADR: `docs/adrs/004-transport-seam.md`.
**Why this over alternatives**: It keeps server push transport-blind, preserves the S01 handler seam, and gives S05 a stable wire contract.

## Technical Overview

S04 has three server responsibilities: represent push messages, broadcast them through the Event Bus, and expose them through
the S01 route-slot API as `GET /events`. Browser-only effects such as idiomorph, scroll/focus preservation,
`data-permanent`, request-id suppression, and partial application are specified as serialized contract data for S05.

## Code Patterns & External References

```
# type | path#anchor                                      | why needed (intent)
file   | packages/tauriel_core/lib/src/event_bus.dart#EventBus | Existing broadcast stream surface to extend, not replace
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp     | Public app API and handler composition surface
file   | packages/tauriel_core/lib/src/response.dart#TaurielResponse | Existing response contract for server-side response patterns
file   | packages/tauriel_core/lib/tauriel_core.dart           | Package export surface for public push helpers
file   | packages/tauriel_core/pubspec.yaml                    | Core package already has `test` and Shelf dependencies
file   | docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md#testing   | Validation commands: `dart test packages/tauriel_core`, `dart analyze`
```

## Constraints & Gotchas

- **ASSUMPTION**: The request-id header name is `X-Tauriel-Request-ID` – it makes FR3 testable and can be changed by design-change before S05 if upstream chooses another name.
- **Constraint**: HTMX 4 fetch-based SSE is the contract – `docs/ARCHITECTURE.md` and `docs/STACK.md` still mention HTMX 2.x, but S04 follows the rebooted PRD and ADR-004.
- **Critical**: Reconnect recovery is client re-fetch/morph, not server replay – events emitted while disconnected are intentionally lost.
- **Avoid**: Adding `EventSource`, remote-address logic, port identity checks, or a `TaurielTransport` abstraction – keep push as a streamed Shelf response.
- **Constraint**: Stream actions target element ids; `<hx-partial hx-target="...">` is the only scoped selector escape hatch in the partial payload contract.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Push message model accepts only supported JSON-compatible payloads
  - Extend `packages/tauriel_core/lib/src/event_bus.dart#AppEvent` or sibling types to support named events, refresh signals, stream actions, and validation for Map, List, String, num, and bool payloads.
  - **Verify**: `dart test packages/tauriel_core` includes assertions that `event: todo-count` serializes with `data: {"count":2}` and unsupported object payloads emit no frame and throw a deterministic argument error.

- [ ] **TI02** Event Bus broadcasts to active clients and detaches canceled listeners
  - Build on `packages/tauriel_core/lib/src/event_bus.dart#EventBus`; keep broadcast semantics and expose per-client stream subscription without leaking canceled clients.
  - **Verify**: `dart test packages/tauriel_core` proves two active listeners receive the same event, a canceled listener receives no later events, emitting after cancellation does not throw, and a local timing assertion or recorded evidence shows `emit()` to observed stream frame under `100 ms` for a simple payload.

- [ ] **TI03** TaurielApp exposes the public push API and capped helper vocabulary
  - Use `packages/tauriel_core/lib/src/app.dart#TaurielApp`; public helpers must cover `emit`, `refresh`, `append`, `prepend`, `before`, `after`, `replace`, `update`, `remove`, and `morph`, with `refresh` using the same refresh signal contract as `app.refresh()`.
  - **Verify**: `dart test packages/tauriel_core` compiles through `package:tauriel_core/tauriel_core.dart` and verifies only `append`, `prepend`, `before`, `after`, `replace`, `update`, `remove`, `morph`, `refresh` are accepted as stream actions.

- [ ] **TI04** `/events` returns a transport-blind streamed Shelf response
  - Register `GET /events` into S01's `/events` route slot before static fallback and return `text/event-stream` from a Shelf `Response` body stream.
  - **Verify**: `dart test packages/tauriel_core` requests `GET /events` from the built handler and observes status 200, `Content-Type` containing `text/event-stream`, and an SSE frame after `app.emit('todo-count', {'count': 2})`; `/events` is not claimed by command, page, or asset slots.

- [ ] **TI05** Refresh signals carry the originating request id when available
  - The server contract uses optional `X-Tauriel-Request-ID` and serializes `requestId` in refresh event data; refresh without a request id remains valid and refreshes all clients.
  - **Verify**: `dart test packages/tauriel_core` proves a refresh triggered with `X-Tauriel-Request-ID: req-123` emits a refresh frame containing `requestId":"req-123"`, and refresh without that header emits a valid refresh frame with no `requestId`.

- [ ] **TI06** Stream-action frames are capped and target element ids
  - Stream actions serialize action name, target id, and HTML payload for the capped Turbo-inspired vocabulary; arbitrary action names fail before any event is added to the bus.
  - **Verify**: `dart test packages/tauriel_core` proves `append` targeting `todos` emits action `append`, target `todos`, and the supplied HTML, while `slide` throws a deterministic argument error and emits no frame.

- [ ] **TI07** Multi-region partial contract is deterministic and test-covered
  - Define server-side contract helpers or response utilities for `<hx-partial>` payloads: `hx-target` wins over `id`, `id` maps to `#id`, omitted `hx-swap` means `innerHTML`, wrappers are discarded by the S05 client contract, and partials apply in document order.
  - **Verify**: `dart test packages/tauriel_core` proves `<hx-partial id="todos">A</hx-partial><hx-partial hx-target=".count" hx-swap="outerHTML">B</hx-partial>` resolves to `#todos` with `innerHTML`, then `.count` with `outerHTML`.

- [ ] **TI08** Reconnect behavior is replay-free and safe after disconnect
  - New `/events` connections get future events only; cleanup on disconnect is silent; S05 owns the client reconnect re-fetch/morph hook.
  - **Verify**: `dart test packages/tauriel_core` disconnects a stream, emits while disconnected, reconnects, and proves the new stream receives only a subsequent event while the still-connected stream receives both.

- [ ] **TI09** Public exports and server-only scope are preserved
  - Export any public push types/helpers through `packages/tauriel_core/lib/tauriel_core.dart`; keep S04 changes out of `packages/tauriel_components/` and `templates/default/`.
  - **Verify**: `dart analyze && dart test packages/tauriel_core` passes, a test imports only `package:tauriel_core/tauriel_core.dart`, and `git diff --name-only -- packages/tauriel_components templates/default` prints no paths.

### Testing Strategy

- Use core unit tests for serialization and validation, plus handler-level tests with Shelf `Request` objects for `/events`.
- Do not use a browser test in S04; DOM morphing, `data-permanent`, and actual SSE client hooks are S05 proof surfaces.

### Validation

### Execution Contract

## Final Validation Checklist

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
