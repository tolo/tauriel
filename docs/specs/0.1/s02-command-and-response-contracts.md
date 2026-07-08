# Command and Response Contracts

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S02

## Feature Overview and Goal

**Intent**: Give Tauriel developers a stable command boundary so HTMX posts can call Dart handlers and receive predictable fragment, JSON, redirect, or error responses.

**Expected Outcomes**:

- [OC01] Developers can register valid command handlers during setup and get startup-time failures for invalid, duplicate, or late registrations.
- [OC02] HTMX `POST /command/<name>` requests reach the named Dart handler with form, JSON, raw-body, and header context available.
- [OC03] Command return values convert into correct Shelf responses for HTML fragments, JSON payloads, and redirects.
- [OC04] Unknown commands and thrown handler exceptions produce documented HTTP errors with debug/production detail boundaries.

## Required Context

### From `docs/specs/0.1/plan.json` - "S02 Story Brief"
<!-- source: docs/specs/0.1/plan.json#stories.S02 -->
<!-- extracted: 2026-06-12 -->
> "id": "S02",
> "name": "Command and response contracts",
> "phase": "P1",
> "wave": "W2",
> "dependsOn": ["S01"],
> "risk": "medium",
> "scope": "Make named Dart commands callable through `POST /command/<name>` with validated registration, request context parsing, response conversion, error behavior, and startup-time registration limits. Includes `HtmlResponse`, `JsonResponse`, `RedirectResponse`, and the command-side fragment return contract; excludes Trellis page rendering internals, CSRF enforcement, and template app wiring."
> "sourceRefs": ["FR2", "FR12", "US02", "US12", "prd.md#fr2-command-system", "prd.md#flow-3-add-a-custom-command-with-a-fragment-response"]
> "assetRefs": ["docs/UBIQUITOUS_LANGUAGE.md"]

### From `docs/specs/0.1/plan.json` - "S02-Relevant Shared Decisions"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> Server isolate owns app construction: S01 establishes the top-level/static setup contract; S02-S04 and S08 rely on handlers, templates, and event state being constructed inside the server isolate.
>
> Route precedence is centralized: S01 defines handler composition and precedence; S02-S05 add commands, pages, events, and static assets into that order without each story inventing a router.

### From `docs/specs/0.1/plan.json` - "Plan Binding Constraints"
<!-- source: docs/specs/0.1/plan.json#bindingConstraints -->
<!-- extracted: 2026-06-12 -->
> `prd.md#fr1-app-lifecycle--isolate-boundary`: `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).
>
> `prd.md#fr7-security-baseline`: CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.
>
> `prd.md#fr7-security-baseline`: Shelf binds `127.0.0.1` only - never `0.0.0.0`.
>
> `prd.md#fr11-vendored-frontend-bundle`: HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).
>
> `prd.md#fr5-asset-serving--resolution`: `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).
>
> `prd.md#fr10-cli--tauriel-build`: v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.
>
> `prd.md#fr14-spike--ios-feasibility`: Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` - "User Stories US02 and US12"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd -->
> | US02 | As a developer, I want to register command handlers in Dart so the frontend can call backend functions | `app.command('name', handler)` inside the `setup` entrypoint auto-routes as `POST /command/name`, callable via HTMX `hx-post`; closures capture app state freely | Must / P0 |
> | US12 | As a developer, I want to return different response types from commands | `HtmlResponse`, `JsonResponse`, `RedirectResponse`, and rendered Trellis fragments all work as command returns | Must / P0 |

### From `docs/specs/0.1/prd.md` - "FR2: Command System"
<!-- source: docs/specs/0.1/prd.md#fr2-command-system -->
<!-- extracted: 070e1fd -->
> **Description**: Named Dart functions auto-routed as `POST /command/<name>`, callable from HTMX.
>
> **Acceptance Criteria**:
> - [ ] `app.command('name', handler)` registers the handler at `POST /command/name`.
> - [ ] Handler receives a `CommandContext` exposing request params, JSON body, raw body, and headers.
> - [ ] Handler may return `HtmlResponse`, `JsonResponse`, `RedirectResponse`, or a rendered Trellis fragment (FR4).
> - [ ] Unknown command -> 404; handler exception -> 500 with detail in debug mode, generic message in production.
> - [ ] CSRF enforced on every command request (FR7).
> - [ ] Registration after startup is rejected (registration happens only during `setup`).
>
> **Inputs / Outputs**:
> - **Inputs**: HTTP POST with form data or JSON body.
> - **Outputs**: HTML fragment (primary, for HTMX swap), JSON, or redirect.
>
> **Validation**: command name non-empty, alphanumeric + hyphens; empty/duplicate names rejected at registration with `ArgumentError`.
>
> **Error Handling**: unregistered command -> 404; handler throw -> 500; missing CSRF -> 403.

### From `docs/specs/0.1/prd.md` - "Flow 3: Add a Custom Command with a Fragment Response"
<!-- source: docs/specs/0.1/prd.md#flow-3-add-a-custom-command-with-a-fragment-response -->
<!-- extracted: 070e1fd -->
> 1. Developer registers a command inside the top-level `setup` function that returns a rendered Trellis fragment.
> 2. The page posts to `/command/<name>` via `hx-post`; the fragment swaps into the target.
> 3. With hot reload running, the edit is testable without restarting the app.

## Deeper Context

- `docs/specs/0.1/prd.md#fr12-default-todo-template` - downstream consumer expectations for todo CRUD via commands and command response examples.
- `docs/UBIQUITOUS_LANGUAGE.md#core-framework` - canonical terms: Command, Command Context, IPC, Page, Event Bus.
- `docs/adrs/001-isolate-boundary-design.md#decision` - setup runs in the server isolate and command closures capture app state there.
- `docs/adrs/004-transport-seam.md#decision` - the Shelf `Handler` is the transport seam; do not introduce a custom transport abstraction.
- `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md#testing` - package test command shape.

## Acceptance Scenarios

- [ ] **S01 [OC01,OC02,OC03] [TI01,TI02,TI03,TI04] Form post returns an HTML fragment**
  - **Given** a Tauriel app registers `app.command('greet', handler)` during setup and the handler reads `ctx.param('name')`
  - **When** an HTMX-style `POST /command/greet` sends form data `name=Tauriel`
  - **Then** the handler runs once and the HTTP response is `200`, `text/html; charset=utf-8`, with the returned fragment body

- [ ] **S02 [OC02] [TI02,TI03] JSON command receives parsed JSON, raw body, and headers**
  - **Given** a registered command reads `ctx.jsonBody`, `ctx.rawBody`, and `ctx.headers`
  - **When** `POST /command/inspect` sends `{"name":"Tauriel"}` with `Content-Type: application/json` and `X-Tauriel-Test: yes`
  - **Then** the handler can observe the parsed JSON map, the original raw body string, and the request header value

- [ ] **S03 [OC03] [TI04] JSON and redirect command responses map to HTTP correctly**
  - **Given** one command returns `JsonResponse({'ok': true})` and another returns `RedirectResponse('/done')`
  - **When** each command is called through `POST /command/<name>`
  - **Then** the JSON command returns `application/json; charset=utf-8` with `{"ok":true}`, and the redirect command returns `302` with `Location: /done`

- [ ] **S04 [OC04] [TI02,TI05] Unknown commands and handler exceptions are bounded**
  - **Given** the command registry contains `greet` but not `missing`
  - **When** `POST /command/missing` is requested or a registered handler throws `StateError('boom')`
  - **Then** unknown command returns `404`, debug mode exception output includes `boom`, and production mode exception output omits `boom`

- [ ] **S05 [OC01] [TI01] Invalid, duplicate, and late command registration fail early**
  - **Given** setup registers `greet` and the app command handler has been built for serving
  - **When** code registers an empty command name, `bad_name`, a duplicate `greet`, or a new command after startup
  - **Then** each rejected registration throws `ArgumentError` before a request can reach that handler

## Structural Criteria

- [ ] `TaurielApp.buildHandler()` remains the single transport-blind Shelf `Handler` surface consumed by command routing.
- [ ] `tauriel_core.dart` continues to export command and response public API types needed by app code.
- [ ] CSRF enforcement is not implemented in S02, but command routing stays compatible with later transport-independent middleware from S06.
- [ ] Simple command response latency evidence covers the PRD `< 50 ms` threshold for handler dispatch excluding app I/O.

## Scope & Boundaries

### Work Areas

- `packages/tauriel_core/lib/src/command.dart` command registration and `CommandContext` API.
- `packages/tauriel_core/lib/src/response.dart` response models and conversion support.
- `packages/tauriel_core/lib/src/app.dart` central Shelf handler composition and command route dispatch.
- `packages/tauriel_core/lib/tauriel_core.dart` public exports.
- `packages/tauriel_core/test/` command registry, route, context, response, and error tests.

### What We're NOT Doing

- Trellis page rendering internals - S03 owns template loading and rendered page/fragment integration.
- CSRF enforcement and security headers - S06 owns server-side validation; S02 only avoids blocking middleware insertion.
- Default todo template wiring - S08/FR12 consume this command contract after core behavior exists.
- SSE, static assets, and browser runtime glue - S04/S05 own those surfaces.

## Architecture Decision

**Approach**: Implement commands as the `/command/*` consumer of S01's ordered route-slot API, with a validated registry frozen at startup and response conversion at the command boundary.
**Why this over alternatives**: This preserves ADR-004's Handler seam and ADR-001's server-isolate setup model without introducing command-specific transports or runtime registration.

## Technical Overview

The command route is a core HTTP contract, not a template or browser-runtime feature. Registration stays on `TaurielApp.command`, dispatch plugs into the S01 `/command/*` route slot, and tests should exercise the returned Shelf `Handler` directly. `HtmlResponse` is the fragment vehicle for S02, including fragments later produced by Trellis in S03. S02 must not add a second router or reorder sibling slots.

## Code Patterns & External References

```
# type | path#anchor                                                | why needed (intent)
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp          | App-owned registry and central handler surface to extend.
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler | Command dispatch must compose into the transport-blind Handler.
file   | packages/tauriel_core/lib/src/command.dart#CommandRegistry  | Registration validation and handler lookup live here.
file   | packages/tauriel_core/lib/src/command.dart#CommandContext   | Preserve existing `param(String)` while adding body/header access.
file   | packages/tauriel_core/lib/src/response.dart#TaurielResponse | Response types and body/content-type conventions to convert.
file   | packages/tauriel_core/lib/tauriel_core.dart                 | Public API export surface for app code.
file   | templates/default/lib/main.dart#main                        | Current example command shape that should keep compiling after S02.
doc    | docs/adrs/004-transport-seam.md#decision                   | Handler seam discipline; no custom transport interface.
```

## Constraints & Gotchas

- **Constraint**: FR2 mentions CSRF error handling, but S02 scope explicitly excludes CSRF enforcement - keep command routes compatible with later middleware rather than adding in-house CSRF here.
- **Constraint**: command handlers are closures built inside the server isolate - do not design a serializable command class or message-passing proxy.
- **Avoid**: route-local mini routers for commands - command routing must plug into the centralized handler composition from S01.
- **Critical**: registration after startup is rejected - freezing the registry prevents late route mutation after the Handler starts serving.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Command registration is validated and closed at startup
  - In `CommandRegistry`/`TaurielApp.command`, enforce non-empty alphanumeric-plus-hyphen names, reject duplicates with `ArgumentError`, and reject registrations after the app handler is built for serving.
  - **Verify**: `dart test packages/tauriel_core --name "command registration"` covers valid `greet`, invalid empty name, invalid `bad_name`, duplicate `greet`, and late registration after `buildHandler()`.

- [ ] **TI02** Command POST dispatch works through the central Shelf Handler
  - Register the command dispatcher into the S01 `/command/*` route slot so `POST /command/<name>` invokes the registered handler and unknown commands return `404`; direct Handler tests must not open a socket.
  - **Verify**: `dart test packages/tauriel_core --name "command route dispatch"` proves `POST /command/greet` invokes once, `POST /command/missing` returns `404`, non-POST command requests do not invoke the handler, and `/events`, `/assets/tauriel.css`, and a registered page path are not claimed by the command slot.

- [ ] **TI03** CommandContext exposes form params, JSON body, raw body, and headers
  - Preserve `ctx.param(String)` for form data used by HTMX; add public `jsonBody`, `rawBody`, and `headers` accessors populated from the incoming Shelf `Request`.
  - **Verify**: `dart test packages/tauriel_core --name "command context"` posts form `name=Tauriel` and JSON `{"name":"Tauriel"}` with `X-Tauriel-Test: yes`, then asserts `ctx.param('name')`, `ctx.jsonBody`, `ctx.rawBody`, and `ctx.headers` values.

- [ ] **TI04** TaurielResponse values convert to correct Shelf responses
  - Convert `HtmlResponse`, `JsonResponse`, and `RedirectResponse` into Shelf responses with their status, body, content type, and redirect `Location` header; HTML remains the Trellis-ready fragment return vehicle.
  - **Verify**: `dart test packages/tauriel_core --name "command response conversion"` asserts HTML `text/html; charset=utf-8`, JSON `application/json; charset=utf-8` with `{"ok":true}`, and redirect `302` with `Location: /done`.

- [ ] **TI05** Command failures use documented debug and production error surfaces
  - Wrap handler execution so thrown exceptions return `500`; include exception detail when `AppConfig.debug` is true and a generic body when false.
  - **Verify**: `dart test packages/tauriel_core --name "command errors"` asserts `StateError('boom')` appears in debug `500` output and does not appear in production `500` output.

- [ ] **TI06** Public exports and transport-seam constraints stay intact
  - Keep `TaurielApp`, `CommandRegistry`, `CommandContext`, `HtmlResponse`, `JsonResponse`, and `RedirectResponse` exported from `tauriel_core.dart`; command tests construct and call `TaurielApp.buildHandler()` directly.
  - **Verify**: `dart analyze` succeeds, `dart test packages/tauriel_core` succeeds, a test imports `package:tauriel_core/tauriel_core.dart` to compile a `TaurielApp` command returning each response type, and a no-I/O command dispatch benchmark/test records response latency under `50 ms` on the local test host or emits explicit NFR evidence for S13.

### Testing Strategy

Use package-level tests in `packages/tauriel_core/test/` because S02 is pure core behavior. Prefer direct Shelf `Request`/`Handler` tests over socket tests so the Handler seam remains transport-blind and future iOS adapters can reuse the same behavior.

### Validation


### Execution Contract


## Final Validation Checklist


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
