# Security Baseline

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S06

## Feature Overview and Goal

**Intent**: Protect Tauriel's localhost HTTP IPC from local cross-app request forgery while preserving the Shelf Handler seam that macOS loopback and future iOS scheme transports share.

**Expected Outcomes**:

- [OC01] Every mutating Tauriel route rejects missing or invalid CSRF tokens with deterministic 403 behavior, independent of HTTP method or transport adapter.
- [OC02] Safe page renders deliver a template-visible `csrfToken` contract and security headers without requiring tokens for read-only events or static assets.
- [OC03] The app server binds only to `127.0.0.1` and core security logic never relies on socket-specific properties.
- [OC04] Debug mode gives actionable security/rendering errors, while production mode suppresses internals and stack details.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S06"
<!-- source: docs/specs/0.1/plan.json#stories.S06 -->
<!-- extracted: working-tree 2026-07-05 -->
> Scope: Apply transport-independent request security across the mutating request surface with `trellis_shelf` CSRF, security headers, loopback-only binding, token delivery to templates, HTMX header attachment compatibility, and debug/production error behavior. Includes validation of cookie-vs-header token mode before implementation and resolving ADR-005 (security composition around the S01 mount slot) before middleware wiring; excludes writing in-house CSRF and non-core template styling.
>
> Source refs: FR7, US11, `prd.md#fr7-security-baseline`, `prd.md#non-functional-requirements`, `prd.md#edge-cases`.
>
> Asset refs: `docs/adrs/004-transport-seam.md`, `docs/DECISIONS.md`.
>
> Notes: This story must cover all mutating methods, not only POST commands.

### From `docs/specs/0.1/plan.json` - "Shared Decisions Applying to S06"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: working-tree 2026-06-12 -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> tauriel.js owns browser runtime glue: S05 owns vendored client runtime assets; S04 and S06 define the SSE and CSRF server contracts that tauriel.js must consume.
>
> External handler mounts into the slot order: S01 defines a mount slot where an externally-built Shelf Handler is served through the same transport-blind seam (first consumer: DartClaw); S06 security middleware composes around that slot per ADR-005 instead of double-applying or conflicting.

### From `docs/specs/dartclaw-host-app-requirements.md` - "R6: Security middleware composition with a mounted handler"
<!-- source: docs/specs/dartclaw-host-app-requirements.md#r6--security-middleware-composition-with-a-mounted-handler-needs-a-joint-adr -->
<!-- extracted: 2026-07-05 -->
> When an external handler is mounted (R1), that baseline must **compose** with the guest UI layer rather than double-apply or conflict: DartClaw's UI has its own expectations (its server-side stack normally applies auth/security middleware of its own; in-app, the API leg carries auth instead). Suggest: security middleware becomes a configurable layer around the mounted handler, with one side declared authoritative per concern (CSRF, headers, binding).

### From `docs/specs/0.1/prd.md` - "US11"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | US11 | As a developer, I want my app's localhost server secured against local cross-app attacks | CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request regardless of transport; missing/invalid token -> 403; server bound to `127.0.0.1` only | Must / P0 |

### From `docs/specs/0.1/prd.md` - "FR7: Security Baseline"
<!-- source: docs/specs/0.1/prd.md#fr7-security-baseline -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Transport-independent request security per ADR-004 discipline rules, implemented by reusing `trellis_shelf` middleware (CSRF, security headers) - not built in-house.
>
> **Acceptance Criteria**:
> - [ ] CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.
> - [ ] CSRF implemented via `trellis_shelf` middleware (double-submit HMAC-SHA256); its cookie behavior inside WKWebView **and** its header-only operating mode are verified before FR7 implementation begins - if cookies are unreliable, the header-only token flow is used (decision recorded). Contingency if `trellis_shelf` lacks the needed mode: patch it upstream (same author, co-developed) - not in-house CSRF in Tauriel.
> - [ ] Default token delivery contract: page-rendering safe requests generate or reuse a `trellis_shelf` token, set the signed `__csrf` cookie, expose the raw token to templates as `csrfToken`, and the base layout renders `<meta name="csrf-token" content="...">`; `tauriel.js` reads that meta value and sends it as `X-CSRF-Token` on every HTMX mutating request. `/events` and static assets are not token delivery surfaces. If header-only mode replaces the cookie flow, the equivalent token source, header name, refresh/re-sync behavior, and decision record are specified before implementation.
> - [ ] Token auto-attached to HTMX requests by `tauriel.js` (htmx 4 request-configuration hook); missing/invalid token -> 403 with a clear message.
> - [ ] `GET /events` and static assets (read-only) do not require the token.
> - [ ] Security headers / CSP applied via `trellis_shelf` defaults, tightened for the webview context.
> - [ ] Shelf binds `127.0.0.1` only - never `0.0.0.0`.
> - [ ] Core code never relies on socket semantics (remote address, connection counts, port identity) for logic or security (ADR-004 rule - keeps iOS scheme-handler transport viable).
> - [ ] No eval of user input in the webview JS context.
>
> **Inputs / Outputs**:
> - **Inputs**: all mutating HTTP requests.
> - **Outputs**: 403 on token failure; security headers on all responses.
>
> **Validation**: token compared constant-time (as provided by `trellis_shelf`).
>
> **Error Handling**: CSRF failure -> 403 with guidance in debug mode, terse in production.

### From `docs/specs/0.1/prd.md` - "Non-Functional Requirements"
<!-- source: docs/specs/0.1/prd.md#non-functional-requirements -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | Security | Mutating endpoints CSRF-protected, transport-independent | 100% of mutating (non-GET/HEAD/OPTIONS) routes |
> | Security | Server binding | `127.0.0.1` only, never `0.0.0.0` |
> | Security | Static serving | directory traversal impossible |
> | Security | Production builds | inspector off, generic errors, no stack traces |
> | Quality | Automated tests for core behaviors (routing, commands, SSE, CSRF, resolver) | suite green in CI; `dart analyze` clean |

### From `docs/specs/0.1/prd.md` - "Edge Cases"
<!-- source: docs/specs/0.1/prd.md#edge-cases -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | CSRF cookie unreliable inside WKWebView | Header-only token flow used instead (FR7) | Decision recorded once verified |
> | CSRF token mismatch | 403 with clear message | Page reload re-syncs the active FR7 token source + header contract; in default cookie mode this refreshes the `__csrf` cookie and rendered `csrfToken` meta flow |

### From `docs/adrs/004-transport-seam.md` - "Decision"
<!-- source: docs/adrs/004-transport-seam.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option B - the Shelf `Handler` is the seam. No additional abstraction layer.**
>
> - `tauriel_core` produces exactly **one Shelf `Handler`** (`FutureOr<Response> Function(Request)` - transport-agnostic by type).
> - v0.1 macOS: `shelf_io.serve(handler, '127.0.0.1', port)` - loopback HTTP is just the first adapter.
> - iOS later: the Swift host bridges `WKURLSchemeTask` -> in-process Shelf `Request` -> same handler -> streams the `Response` back via `didReceive` chunks. No socket.
> - Per findings filter: **no named `TaurielTransport` interface until the iOS spike passes** - a one-implementation interface adds a layer with no second consumer. The seam is documented, not reified.
>
> ### Discipline rules (enforced in core, transport-blind)
>
> 1. CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - never trust loopback binding alone. (Strengthened from "POST" 2026-06-12 with the v0.1 PRD reboot: htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored.)
> 2. Core code must not assume socket semantics (no reliance on remote address, connection counts, or port identity for logic or security).
> 3. Server->client push is only ever a streamed response body - no transport-specific push channel.

### From `docs/DECISIONS.md` - "Still Current"
<!-- source: docs/DECISIONS.md#still-current -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> - **CSRF + loopback binding**: random token at startup, validated on POST; server bound to 127.0.0.1.

## Deeper Context

- `docs/specs/0.1/s02-command-and-response-contracts.md#structural-criteria` - command routing leaves CSRF enforcement for S06 and expects compatibility with middleware insertion.
- `docs/specs/0.1/s03-trellis-pages-and-fragments.md#scope--boundaries` - page rendering leaves security headers and CSRF middleware for S06.
- `docs/specs/0.1/s04-sse-push-and-refresh-vocabulary.md#acceptance-scenarios` - `/events` is explicitly safe/read-only and must not require CSRF.
- `docs/specs/0.1/s05-asset-resolver-and-frontend-bundle.md#acceptance-scenarios` - `tauriel.js` client CSRF header behavior must remain compatible with S06's server contract.
- `docs/STACK.md#frameworks--libraries` - Dart, Shelf, `test`, and lint baseline; HTMX/Shoelace rows are stale relative to the rebooted PRD.
- `docs/UBIQUITOUS_LANGUAGE.md#core-framework` - canonical terms: Command, Command Context, Page, IPC, Shell, Webview.

## Acceptance Scenarios

- [x] **S01 [OC01,OC02] [TI01,TI02,TI04] Safe page request establishes the token contract**
  - **Given** a Tauriel app has a registered page route and security middleware enabled
  - **When** a client sends a safe `GET /todos` page request
  - **Then** the response includes `trellis_shelf` security headers, sets or reuses the signed `__csrf` cookie in cookie mode, and exposes a template-visible `csrfToken` rendered as `<meta name="csrf-token" content="...">`

- [x] **S02 [OC01] [TI01,TI03,TI05] Every mutating HTTP method requires CSRF**
  - **Given** registered command or page mutation routes exist through the same `TaurielApp.buildHandler()` Shelf Handler
  - **When** `POST`, `PUT`, `PATCH`, or `DELETE` requests are sent without a valid CSRF token
  - **Then** each request returns `403` before app handlers run, while `GET`, `HEAD`, and `OPTIONS` requests do not require a token solely because they are safe methods

- [x] **S03 [OC01,OC04] [TI03,TI05] Invalid tokens fail closed with mode-specific detail**
  - **Given** a mutating request includes a stale or malformed CSRF token
  - **When** the request reaches the secured handler in debug mode and in production mode
  - **Then** both modes return `403`; debug output includes actionable CSRF guidance, and production output omits stack traces, token values, cookie contents, and middleware internals

- [x] **S04 [OC01,OC02] [TI01,TI02,TI04] Header-only mode is selected when cookies are unreliable**
  - **Given** verification shows WKWebView does not preserve the `trellis_shelf` double-submit cookie flow reliably
  - **When** FR7 implementation proceeds
  - **Then** the recorded decision selects a header-only token source, header name, refresh/re-sync behavior, and tests prove HTMX mutating requests succeed with that header and fail without it

- [x] **S05 [OC02,OC03] [TI01,TI03,TI06] Read-only routes and transport seam stay security-compatible**
  - **Given** the app exposes `GET /events`, static `/assets/*` files, and the central Shelf Handler served by `shelf_io`
  - **When** those read-only routes are requested without a CSRF token and the server starts
  - **Then** `/events` and static assets do not require CSRF, all responses receive the configured security headers where applicable, the server binds `127.0.0.1` only, and security decisions do not inspect remote address, connection count, or port identity

## Structural Criteria

- [x] S06 uses `trellis_shelf` CSRF/security middleware or an upstream `trellis_shelf` patch; no in-house CSRF implementation ships in Tauriel.
- [x] The `tauriel_core` public runtime still exposes one transport-blind Shelf `Handler`; no `TaurielTransport` or socket-specific security abstraction is introduced.
- [x] Existing S02 command, S03 page, S04 `/events`, and S05 asset/client-runtime contracts remain compatible with the secured handler composition.
- [x] S06 covers every mutating (non-GET/HEAD/OPTIONS) method, never POST-only (the `docs/DECISIONS.md` CSRF row was reconciled to this wording 2026-07-08).
- [x] Security middleware composes around S01's mounted-external-handler slot per ADR-005 (resolved 2026-07-08): `MountSecurity.baseline` mounts sit inside the FR7 wrapper; `MountSecurity.guest` mounts sit outside Tauriel CSRF, header injection, and error shaping, with a loud startup log. Loopback-only binding is never configurable, regardless of the mount's declared authority.

## Scope & Boundaries

### Work Areas
- `packages/tauriel_core/lib/src/app.dart` central Shelf handler composition, middleware insertion, safe/mutating route behavior, and server bind validation.
- `packages/tauriel_core/lib/src/config.dart` security-relevant app configuration, including debug/production behavior and host defaults.
- Tauriel core integration with `trellis_shelf` CSRF/security headers and token delivery to Trellis-rendered pages/fragments.
- `packages/tauriel_core/lib/tauriel_core.dart` public exports needed for security configuration or token context.
- `packages/tauriel_components/assets/tauriel.js` compatibility contract from S05, limited to server-side acceptance of the documented CSRF header names.
- `packages/tauriel_core/test/` security middleware, route-method, debug/production, and bind-address coverage.

### What We're NOT Doing
- Writing Tauriel-owned CSRF cryptography - FR7 requires `trellis_shelf`, with upstream patching if its token modes are insufficient.
- Implementing or vendoring the `tauriel.js` browser runtime - S05 owns the client file; S06 only defines and accepts the server contract it consumes.
- Styling or redesigning default templates - S06 may add the required CSRF meta contract, but S08 owns non-core template polish.
- Hot-reload CSRF key persistence across isolate restart - S10 owns restart bootstrap behavior; S06 only keeps key material injectable/reusable by that later flow.
- Custom native bridges, Origin-header-only protection, or remote-address trust - ADR-004 rejects these for v0.1 core security.

## Architecture Decision

**Approach**: Compose `trellis_shelf` CSRF and security-header middleware around the single Tauriel Shelf Handler, with token delivery through safe page renders and validation on all non-GET/HEAD/OPTIONS requests. See ADR: `docs/adrs/004-transport-seam.md`.
**Why this over alternatives**: Middleware reuse preserves the Shelf seam and avoids in-house CSRF while keeping macOS loopback and future iOS scheme-handler requests under one rule.

## Technical Overview

S06 is a middleware and contract story. It consumes S01's security/middleware wrapper slot around the one request entry point; security wraps routes produced by S02-S05 without creating a parallel router. Safe page renders establish the token source and meta contract, while mutating requests validate before command/page handlers execute. `/events` and static assets remain safe read routes. The selected token mode must be recorded before broad implementation because the PRD requires cookie-mode verification and a header-only fallback if WKWebView cookies are unreliable.

## Code Patterns & External References

```
# type | path#anchor                                                | why needed (intent)
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler | Central Handler composition point for middleware and route-method behavior
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.serve        | Existing `shelf_io.serve` host binding point
file   | packages/tauriel_core/lib/src/config.dart#AppConfig            | Host/debug defaults and any security options must align here
file   | packages/tauriel_core/lib/src/command.dart#CommandContext      | Handler must not run when CSRF validation fails
file   | packages/tauriel_core/lib/src/response.dart#TaurielResponse    | Existing response conversion/error body conventions to preserve
file   | packages/tauriel_core/lib/tauriel_core.dart                    | Public API export surface for any security config/context
file   | packages/tauriel_core/pubspec.yaml#dependencies                | Dependency surface for `trellis_shelf`
doc    | docs/adrs/004-transport-seam.md#decision                       | Handler seam and transport-blind CSRF discipline
doc    | docs/adrs/005-security-composition-mounted-handler.md#decision | Resolved MountSecurity composition + validation gates for the mount slot
doc    | docs/DECISIONS.md#still-current                                | Method-class CSRF row (reconciled 2026-07-08) and mount/pin/identity decisions
```

## Constraints & Gotchas

- **Constraint**: PRD default header `X-CSRF-Token` is authoritative. Do not introduce or accept a second Tauriel-specific CSRF header unless a later design change updates the PRD, plan, S05, and S06 together. Token generation and template meta naming remain the PRD `csrfToken` / `<meta name="csrf-token">` contract.
- **NOTICED (resolved 2026-07-08)**: the stale `docs/DECISIONS.md#still-current` "validated on POST" wording was reconciled to the ADR-004/PRD method-class-anchored contract; no doc drift remains to work around.
- **Critical**: Cookie-vs-header token mode is not optional implementation detail - verify WKWebView cookie behavior and `trellis_shelf` header-only support before wiring every route.
- **Critical**: ADR-005 is resolved (2026-07-08, `docs/adrs/005-security-composition-mounted-handler.md`): `app.mount(handler, security: MountSecurity)` with exactly two v0.1 values - `MountSecurity.baseline` (default; full FR7 wrapper applies to the mount) and `MountSecurity.guest` (mount excluded from Tauriel CSRF/headers/error shaping; loud startup log + documented guest obligation). The type is per-concern internally so granular values can land later without an API break. Binding (`127.0.0.1`) is outside `MountSecurity` entirely.
- **Avoid**: Any security logic based on remote address, connection counts, or port identity - loopback is an adapter detail, not the trust boundary.
- **Constraint**: Static assets and `GET /events` are read-only surfaces; they receive security headers where applicable but do not become CSRF token delivery or validation surfaces.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Token mode decision is recorded and backed by executable verification
  - Verify `trellis_shelf` double-submit cookie behavior in WKWebView and header-only support before broad wiring; record the chosen cookie or header-only flow in a small decision note or security config doc near the implementation.
  - **Verify**: `dart test packages/tauriel_core --name "csrf token mode"` proves cookie mode sets/reuses `__csrf` and renders `csrfToken`, or proves header-only mode has a documented token source, header name, and refresh/re-sync behavior.

- [x] **TI02** Safe page renders expose CSRF token context and security headers
  - Integrate token delivery with S03 Trellis page rendering through `trellis_shelf`; page-rendering safe requests expose `csrfToken` and render `<meta name="csrf-token" content="...">`.
  - **Verify**: `dart test packages/tauriel_core --name "csrf token delivery"` requests a registered page and asserts security headers, `Set-Cookie: __csrf` in cookie mode, template `csrfToken`, and `<meta name="csrf-token"` in the rendered body.

- [x] **TI03** Mutating requests validate CSRF before app handlers run
  - Register `trellis_shelf` CSRF middleware through S01's security/middleware wrapper slot; apply to every non-GET/HEAD/OPTIONS method across command and page mutation surfaces before downstream slots run. For the mounted-external-handler slot, implement the resolved ADR-005 composition: wrap per-slot so `MountSecurity.baseline` mounts validate against Tauriel CSRF and receive Tauriel headers, while `MountSecurity.guest` mounts bypass Tauriel CSRF/header/error middleware (Tauriel-owned routes stay wrapped) and startup logs the guest declaration; prove ADR-005's four validation gates (baseline mount, guest mount, non-mounting app unchanged, startup log).
  - **Verify**: `dart test packages/tauriel_core --name "csrf protects mutating methods"` sends `POST`, `PUT`, `PATCH`, and `DELETE` without a valid token and asserts `403` plus zero handler invocations; `GET`, `HEAD`, and `OPTIONS` are not rejected solely for missing CSRF.

- [x] **TI04** HTMX header contract accepts the selected token header compatibly
  - Server validation must accept the PRD `X-CSRF-Token` header emitted by S05's `tauriel.js` runtime and reject missing or invalid tokens before app handlers run.
  - **Verify**: `dart test packages/tauriel_core --name "csrf htmx header compatibility"` proves valid `X-CSRF-Token` succeeds, missing/invalid token fails with `403`, and `! rg "X-Tauriel-CSRF" packages/tauriel_core packages/tauriel_components docs/specs/0.1/s05-asset-resolver-and-frontend-bundle.md docs/specs/0.1/s08-create-command-and-todo-template.md docs/specs/0.1/s10-run-command-and-hot-reload.md` confirms no active client/server contract uses the deprecated header.

- [x] **TI05** Security failures and handler errors keep debug/production boundaries
  - CSRF failures return debug guidance without leaking token material; production responses are terse and generic. Preserve S02/S03 thrown-handler/render-error boundaries under secured middleware.
  - **Verify**: `dart test packages/tauriel_core --name "security debug production errors"` asserts debug `403` includes CSRF guidance, production `403` omits token values, cookies, stack traces, and middleware internals, and existing command/page 500 mode tests still pass.

- [x] **TI06** Loopback binding and transport-blind security invariants hold
  - Keep `AppConfig.host` defaulting to `127.0.0.1`, reject or fail closed for `0.0.0.0`, and ensure security logic never reads remote address, connection count, or port identity.
  - **Verify**: `dart test packages/tauriel_core --name "loopback transport blind security"` asserts serving uses `127.0.0.1`, rejects `0.0.0.0`, `/events` and `/assets/*` do not require CSRF, and `rg "remoteAddress|connectionInfo|0\\.0\\.0\\.0|TaurielTransport" packages/tauriel_core/lib` has no security-path matches except explicit validation/tests.

### Testing Strategy

- Use direct Shelf Handler tests for CSRF and route behavior so the proof does not depend on opening a socket.
- Token-mode verification may use a small WKWebView/manual probe fixture only for the cookie reliability question; the core acceptance proof must still be automated at the Handler level.

### Validation


### Execution Contract


## Final Validation Checklist


## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

### Run: 2026-07-09 – observations

#### IMPLEMENTATION NOTES

- Cookie mode was selected after a real macOS WKWebView probe returned `COOKIE_OK`; the durable probe exits nonzero on missing-cookie, script-error, and timeout paths.
- `trellis_shelf` remains the sole owner of token generation, HMAC signing, cookie parsing, and constant-time comparison. Tauriel canonicalizes the full unsafe method class into the upstream middleware's supported methods, restores the downstream method, and supplies an empty authoritative header when missing so malformed form bodies deterministically fail with 403.
- `MountSecurity.guest` preserves exact slot order. Custom pre-mount slots declare a side-effect-free `ownsUnsafeRequest` matcher so owned mutations validate before handler invocation while unrelated tokenless mutations fall through to the raw guest; missing matchers fail handler construction.
- The S05 browser selector and Chrome harness were reconciled to the authoritative `<meta name="csrf-token">` DOM contract.
