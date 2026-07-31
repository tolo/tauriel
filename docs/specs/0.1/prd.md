# Product Requirements Document: Tauriel v0.1 (MVP)

> **Context**: Roadmap Phase 1 (`docs/ROADMAP.md`); backlog REQ-001 (`docs/PRODUCT-BACKLOG.md`); product vision (`docs/PRODUCT.md`). Re-planned 2026-06-12 after the project reboot; supersedes `prd-2025-superseded.md` (same directory). Nothing from the prior plan was released – this is a revised v0.1, not a v0.2.
> **Related Assets**: ADR-001 (isolate boundary), ADR-002 (native layer & distribution), ADR-003 (asset & template resolution), ADR-004 (transport seam) – all in `docs/adrs/`; reboot research `docs/research/07-mvp-reboot-research.md`; trade-off recommendation `docs/research/tauriel-v0.1-adrs/recommendation.md`.

## Executive Summary

- **Problem**: Building desktop apps with Dart requires Flutter (heavy runtime, widget UI instead of web standards) or Electron (Node.js/npm, 80MB+ Chromium bundles). No framework lets a Dart developer write a Dart backend + standard HTML/HTMX frontend compiled to a small native binary on the OS webview. Tauri solved this for Rust; Tauriel solves it for Dart.
- **Vision**: AOT-compiled Dart binary + OS-native webview. Developer writes Dart command handlers and Trellis/HTMX templates; HTTP + SSE over localhost IS the IPC. ~5MB-class apps (v0.1 hard ceiling 15 MB – see NFRs), no Flutter, no Node.js, no npm.
- **Target Users**: Dart developers building desktop apps who want a lightweight, web-standards-based alternative to Flutter desktop or Electron.
- **Success Metrics** (launch criteria – required to declare v0.1 done):
  - Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`) – precondition: `trellis_shelf`/`trellis_dev` published to pub.dev first (coordinated Trellis release; pub.dev rejects path/git dependencies).
  - `tauriel create` → `tauriel run` → `tauriel build` produces a working macOS .app + .dmg.
  - Todo-list demo app exercises commands, SSE push (including `app.refresh()`), Trellis templates, HTMX 4, and the selected component library when pinned (or base-CSS-only styling if the component-pin fallback bottoms out – see Decisions Log).
  - Dev-mode hot reload works: template/CSS edits visible in under 2 seconds without restart; Dart code changes applied via reload or automatic server-isolate restart.
  - Core behaviors covered by automated tests (routing, command dispatch, SSE bus, CSRF enforcement, asset resolution); `dart analyze` and the test suite pass clean.
  - FR13 dev-loop spike concluded with a recorded outcome; FR14 iOS spike concluded **or explicitly deferred with a recorded roadmap decision** (FR14's outcome gates the roadmap, never the v0.1 release).
  - README quick-start sufficient for independent setup.
- **Post-launch validation**: at least one non-author early adopter creates and builds an app from the README; DX pain points collected to prioritize v0.2.

### Capabilities at a Glance

- **FR1: App Lifecycle & Isolate Boundary** _(Must / P0)_ – `Tauriel.run(config, setup)` constructs the app in the server isolate, spawns and supervises the native shell process, and shuts down cleanly.
- **FR2: Command System** _(Must / P0)_ – named Dart handlers auto-routed as `POST /command/<name>`, invoked from HTMX, returning HTML fragments, JSON, or redirects.
- **FR3: SSE Event Bus & Push Vocabulary** _(Must / P0)_ – `app.emit()` plus morph-based `app.refresh()` as the default push primitive and a small capped stream-action vocabulary.
- **FR4: Trellis Template Rendering** _(Must / P0)_ – pages and HTMX-aware fragments rendered via `trellis` + `trellis_shelf`.
- **FR5: Asset Serving & Resolution** _(Must / P0)_ – composite `AssetResolver` chain serving app and framework assets identically in dev and in the built .app.
- **FR6: macOS Webview Shell** _(Must / P0)_ – a signed native `tauriel_shell` helper process owns thread 0 and the window over the webview C lib; both artifacts ship pre-built and signed per architecture.
- **FR7: Security Baseline** _(Must / P0)_ – transport-independent CSRF on all mutating requests via `trellis_shelf`, security headers, loopback-only binding.
- **FR8: CLI – `tauriel create`** _(Must / P0)_ – scaffold a runnable project from the default template.
- **FR9: CLI – `tauriel run` with Hot Reload** _(Must / P0)_ – dev mode with instant template/CSS reload and Dart code reload (VM-service fast path, isolate-restart fallback).
- **FR10: CLI – `tauriel build`** _(Must / P0)_ – AOT compile and package a distributable .app + .dmg.
- **FR11: Vendored Frontend Bundle** _(Must / P0)_ – HTMX 4 (htmax bundle), selected component library when pinned or base-CSS fallback, base CSS and `tauriel.js`/`tauriel.css` – no CDN.
- **FR12: Default Todo Template** _(Must / P0)_ – starter app demonstrating all core patterns out of the box.
- **FR13: SPIKE – Dev-Loop Reload Validation** _(Must / P0)_ – validate VM-service hot reload against a running app.
- **FR14: SPIKE – iOS Feasibility** _(Should / P1)_ – Dart AOT runtime in a thin Swift host serving via `WKURLSchemeHandler` with streaming SSE; outcome gates iOS on the roadmap.

### Scope Highlights

- **In scope**: macOS desktop apps (Apple Silicon + Intel) via webview C lib FFI; Trellis templating; HTMX 4 + SSE push with Hotwire-inspired refresh/stream-action conventions; CLI create/run/build with dev-mode hot reload; .app + .dmg packaging; selected component library when pinned or base-CSS fallback; automated tests; two agent-executed spikes.
- **Out of scope**: iOS shell delivery (v0.2, spike-gated); menu bar/system tray; Windows/Linux shells; plugin system; multi-window; WebSocket channel; path configuration and bridge components (v0.2 conventions); automated code signing/notarization.
- **MVP boundary**: a Dart developer can `tauriel create myapp`, develop with hot reload in `tauriel run`, and `tauriel build` a shareable macOS .app + .dmg – with the architecture transport-proofed for iOS without any iOS feature work.

### Key Constraints, Assumptions & Dependencies

- *Constraint*: no experimental Dart toolchain dependencies (excludes `native_toolchain_c`/build hooks) – native dylibs are pre-built and signed in Tauriel CI (ADR-002).
- *Constraint*: the Cocoa event loop is owned by the native shell child process, not by Dart (ADR-006); the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).
- *Dependency*: `trellis` v0.8.0 (pub.dev, mature) plus unpublished v0.8.0 companion packages `trellis_shelf`/`trellis_dev` – Tauriel reuses their CSRF, security headers, fragment rendering, and dev reload instead of building in-house.
- *Decided 2026-07-08*: component library is Web Awesome Core, pinned exactly at 3.10.0 (MIT) – Shoelace 2.x (prior plan) is superseded (see Decisions Log).

## Problem Definition

### Problem Statement

Desktop app development with Dart is currently limited to:

1. **Flutter desktop** – full Flutter runtime (~20MB binary), widget-based UI (not web standards), heavy toolchain.
2. **Electron + Dart** – requires Node.js/npm for the frontend, bundles Chromium (~80MB+), defeats the purpose of using Dart.
3. **Pure Dart CLI** – no GUI at all.

No framework lets a Dart developer write a backend in Dart and a frontend in standard HTML/CSS, compiled to a small native binary using the OS webview. If nothing changes, Dart remains a non-option for lightweight desktop apps and developers default to Electron or abandon Dart for this use case.

**Key architectural insight**: Dart has Shelf. Unlike Rust/Tauri, Dart needs no custom IPC bridge – localhost HTTP + SSE IS the IPC. HTMX makes this natural: `hx-post="/command/save"` calls a Dart function; SSE pushes updates back.

**Why the reboot changes the requirements** (2026-06-12): the prior v0.1 effort stalled at ~20% (scaffolding only, nothing released) while the foundations shifted – HTMX 4 (fetch-based rewrite, beta4, release targeted Summer 2026) replaced 2.x as the right base for a greenfield framework; Trellis matured into a pub.dev-published template engine whose Shelf integration subsumes the planned in-house CSRF and fragment work; and the product now targets macOS + iOS, requiring the architecture (not the v0.1 deliverable) to be transport-proofed. A second pain surfaced in the dormant effort itself: without hot reload, the edit-restart-reload loop made the framework's own development and its DX pitch unconvincing – hot reload is therefore now an MVP requirement.

### Evidence & Context

- Prior v0.1 stalled with zero releases; ~370 LOC of salvageable scaffolding (response types, `AppConfig`, `EventBus`, `CommandRegistry`, isolate harness, CLI arg parsing) and zero tests.
- HTMX 2.x is frozen (no new features); pinning 2.x means absorbing the full 4.x breaking migration within months of launch.
- Hotwire Native supports iOS + Android only – no macOS/desktop. A hypermedia-native desktop + mobile shell is an open market niche.
- Trellis core has 900+ tests and is published (v0.8.0); unpublished companion package `trellis_shelf` provides CSRF middleware, security headers, and HTMX-aware rendering today.

## Scope

### In Scope (v0.1)

- **tauriel_core**: app lifecycle (server-isolate construction), command routing, SSE event bus with `refresh` + stream-action vocabulary, Trellis integration, composite asset resolution, security baseline.
- **tauriel_ffi**: macOS webview shell – FFI bindings to the webview C lib, pre-built signed per-arch dylibs, native resolver.
- **tauriel_components**: vendored HTMX 4 (htmax bundle), selected component library when pinned (or base-CSS fallback), base CSS, `tauriel.js`/`tauriel.css`.
- **tauriel_cli**: `tauriel create | run | build`; dev mode with hot reload.
- **Default template**: todo-list app demonstrating commands, SSE push, Trellis templates, and selected components when pinned (or base-CSS fallback styling).
- **Security**: CSRF on all mutating (non-GET/HEAD/OPTIONS) requests (transport-independent), security headers, `127.0.0.1` binding.
- **Platform**: macOS 12+ (Apple Silicon + Intel; per-host-arch builds, universal binary is P2).
- **Distribution**: .app bundle + .dmg.
- **Quality**: automated tests for core behaviors; clean `dart analyze`.
- **Spikes**: dev-loop reload validation (FR13); iOS feasibility (FR14).
- **iOS-proofing (architecture only)**: ADR-004 discipline rules enforced in core – no iOS deliverable in v0.1.

### Out of Scope (v0.2+)

- iOS shell delivery (Swift host template, Xcode project generation, scheme-handler transport adapter) – v0.2, gated on the FR14 spike outcome.
- macOS menu bar / system tray (ObjC shim).
- Windows (WebView2) and Linux (webkit2gtk) shells.
- Path Configuration (server-served navigation policy) and Bridge Components conventions – v0.2 Hotwire-inspired follow-ups.
- Plugin system, multi-window support, WebSocket bidirectional channel, auto-updater, custom protocol handler on macOS.
- Flutter shell fallback (`tauriel_flutter`).
- Compile-time asset embedding.
- Form-handling package (Trellis PB-005 is deferred upstream).
- Automated code signing / notarization (manual for v0.1; dylibs themselves ship pre-signed).
- Mobile Android.

### MVP Boundary

The minimum viable release: a Dart developer can `tauriel create myapp`, write command handlers and Trellis/HTMX templates, develop with hot reload via `tauriel run`, and `tauriel build` a macOS .app + .dmg they can share. The todo-list template demonstrates all core patterns. The architecture passes the iOS-proofing discipline rules without shipping any iOS code.

## Functional Requirements

### User Stories

| ID | Story | Acceptance Criteria | Priority |
|----|-------|---------------------|----------|
| US01 | As a developer, I want to scaffold a new Tauriel project so I can start building quickly | `tauriel create myapp` creates a runnable project with the todo-list template, pubspec, and correct structure; `tauriel run` works immediately | Must / P0 |
| US02 | As a developer, I want to register command handlers in Dart so the frontend can call backend functions | `app.command('name', handler)` inside the `setup` entrypoint auto-routes as `POST /command/name`, callable via HTMX `hx-post`; closures capture app state freely | Must / P0 |
| US03 | As a developer, I want to push updates from backend to frontend so the UI updates in real time | `app.emit('event', data)` delivers an SSE event the page consumes via the htmx 4 SSE extension; DOM updates without user action | Must / P0 |
| US04 | As a developer, I want a refresh-by-default push primitive so I don't bookkeep DOM ids for every update | `app.refresh()` triggers a client re-fetch + idiomorph of the current page, with Tauriel-managed scroll/focus and `data-permanent` preservation | Must / P0 |
| US05 | As a developer, I want to render pages and fragments from templates so I can build maintainable UIs | Trellis templates render full pages on navigation and fragments on HTMX requests from the same template, automatically | Must / P0 |
| US06 | As a developer, I want to run my app locally in a native window | `tauriel run` starts the Shelf server in the server isolate and opens a macOS webview window at `http://127.0.0.1:PORT/` | Must / P0 |
| US07 | As a developer, I want my edits visible without restarting so the dev loop stays fast | Template/CSS saves visible in the webview in < 2s without restart; Dart code changes applied via VM-service reload or automatic server-isolate restart with SSE reconnect | Must / P0 |
| US08 | As a developer, I want to build a distributable macOS app | `tauriel build` produces an .app bundle + .dmg containing the AOT binary, signed dylibs, templates, and web assets; the .app runs on another Mac of the same architecture | Must / P0 |
| US09 | As a developer, I want the full `AppConfig` surface validated and documented | Basic title/size/port wiring is delivered by FR1/FR6 (Must); this story covers the complete validated `AppConfig` surface (all fields, validation messages, documented defaults) | Should / P1 |
| US10 | As a developer, I want HTMX and any selected UI components available offline | All frontend assets served from vendored `tauriel_components` files; the app renders fully with networking disabled | Must / P0 |
| US11 | As a developer, I want my app's localhost server secured against local cross-app attacks | CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request regardless of transport; missing/invalid token → 403; server bound to `127.0.0.1` only | Must / P0 |
| US12 | As a developer, I want to return different response types from commands | `HtmlResponse`, `JsonResponse`, `RedirectResponse`, and rendered Trellis fragments all work as command returns | Must / P0 |
| US13 | As a developer, I want my app to shut down cleanly on window close or Ctrl+C | Webview, Shelf server, and all isolates terminate without orphan processes or port leaks | Must / P0 |
| US14 | As a developer, I want to add custom Shelf middleware so I can extend the request pipeline | `app.use(middleware)` inserts into the Shelf pipeline before command routes | Could / P2 |
| US15 | As the Tauriel team, I want the dev-loop reload mechanism validated early so FR9 is built on verified behavior | SPIKE: VM-service `reloadSources` demonstrated (or refuted) against a running app; outcome recorded with the fallback decision | Must / P0 |
| US16 | As the Tauriel team, I want iOS feasibility proven or refuted so the roadmap commitment is evidence-based | SPIKE: Dart AOT runtime embedded in a thin Swift host renders a page via `WKURLSchemeHandler` and streams an htmx 4 SSE event through it; go/no-go recorded | Should / P1 |

### Feature Specifications

#### FR1: App Lifecycle & Isolate Boundary

**Description**: Central app class and run protocol per ADR-001. `main()` calls `Tauriel.run(config: AppConfig(...), setup: appSetup)`; the framework spawns the server isolate, constructs the entire app (routes, handlers, Trellis engine, EventBus) inside it via the top-level `setup` function, performs the port handshake, then spawns the native shell process with the bound URL and awaits its exit (ADR-006).

**Acceptance Criteria**:
- [ ] `Tauriel.run()` accepts a sendable `AppConfig` and a top-level (or static) `setup` function; nothing else crosses the isolate boundary except the port handshake.
- [ ] Inside `setup`, `app.command()`, `app.page()`, and `app.emit()` work with ordinary closures capturing app state (`app.use()` middleware is US14, Could/P2 – not part of this AC).
- [ ] The webview navigates to the server URL only after the server isolate reports its bound port.
- [ ] Window close and Ctrl+C terminate the shell process, server, and all isolates cleanly (no orphan processes, no port leaks). Kill safety holds in both directions: killing the Dart parent self-terminates the shell via stdin EOF; killing the shell is observed by the parent, which exits.
- [ ] In production builds, server-isolate death (crash or unhandled exit) terminates the app process – the main isolate monitors the isolate's exit/error ports alongside the shell process exit; there is no isolate supervision/respawn in v0.1 production (dev-mode restart is FR9).
- [ ] An unsendable `setup` function fails fast with an actionable error message explaining the top-level/static requirement (runtime detection of "top-level" itself is not possible in Dart; unsendability is the enforceable contract).

**Inputs / Outputs**:
- **Inputs**: `AppConfig` (title, width, height, optional port, debug flag); top-level `setup` function.
- **Outputs**: running app (native window + server); clean process exit on shutdown.

**Validation**: `AppConfig` fields type-checked; fixed port must be 1024–65535 or absent (auto-assign).

**Error Handling**: server-isolate startup failure → process exits non-zero with the underlying error before any window opens; port conflict → clear error naming the port and suggesting auto-assign.

**Priority**: Must / P0

#### FR2: Command System

**Description**: Named Dart functions auto-routed as `POST /command/<name>`, callable from HTMX.

**Acceptance Criteria**:
- [ ] `app.command('name', handler)` registers the handler at `POST /command/name`.
- [ ] Handler receives a `CommandContext` exposing request params, JSON body, raw body, and headers.
- [ ] Handler may return `HtmlResponse`, `JsonResponse`, `RedirectResponse`, or a rendered Trellis fragment (FR4).
- [ ] Unknown command → 404; handler exception → 500 with detail in debug mode, generic message in production.
- [ ] CSRF enforced on every command request (FR7).
- [ ] Registration after startup is rejected (registration happens only during `setup`).

**Inputs / Outputs**:
- **Inputs**: HTTP POST with form data or JSON body.
- **Outputs**: HTML fragment (primary, for HTMX swap), JSON, or redirect.

**Validation**: command name non-empty, alphanumeric + hyphens; empty/duplicate names rejected at registration with `ArgumentError`.

**Error Handling**: unregistered command → 404; handler throw → 500; missing CSRF → 403.

**Priority**: Must / P0

#### FR3: SSE Event Bus & Push Vocabulary

**Description**: Server→client push over a streamed `text/event-stream` response (the transport-seam form per ADR-004), consumed by htmx 4's fetch-based SSE extension. Push API has three tiers: `app.refresh()` (default), a small capped stream-action vocabulary, and raw `app.emit()`.

**Acceptance Criteria**:
- [ ] Built-in `GET /events` SSE endpoint modeled as a streamed Shelf `Response` body (no transport-specific push channel).
- [ ] `app.refresh()` emits a refresh signal; the client re-fetches the current page and morphs it (idiomorph), while Tauriel's client layer preserves scroll position, focus, and `data-permanent` elements where HTMX's native preservation semantics are insufficient.
- [ ] Request-id de-duplication (Turbo 8 semantics): `tauriel.js` attaches a generated request id to each mutating request; refresh signals carry the id of the originating request; the client that initiated that request suppresses its own refresh (it already swapped the response).
- [ ] Stream-action vocabulary: typed Dart helpers for at most the Turbo-inspired set (append, prepend, before, after, replace, update, remove, morph, refresh) targeting elements by id; the vocabulary is deliberately capped – new actions require a PRD-level decision.
- [ ] `app.emit('eventName', data)` sends named events with JSON data to all connected clients; data accepts Map, List, String, num, bool.
- [ ] Multiple concurrent SSE clients all receive events (broadcast); disconnected clients are cleaned up with no memory leak.
- [ ] Client reconnect (htmx 4 built-in exponential backoff) recovers the stream after a server-isolate restart; `pauseOnBackground` is disabled in the Tauriel SSE configuration (desktop windows report hidden states; the stream must persist).
- [ ] On SSE reconnect, the client re-fetches and morphs the current page (`tauriel.js` reconnect handler) – events emitted while disconnected are lost by design, so reconnect recovery must not depend on them.
- [ ] Multi-region updates from one event supported via `<hx-partial>` payloads: an unnamed SSE `data:` frame (or HTML response) may contain one or more `<hx-partial>` elements; each partial must declare `hx-target` (CSS selector) or `id` (shorthand for `#id`), `hx-target` wins when both are present, `hx-swap` is optional and defaults to `innerHTML`, the wrapper is discarded, and partials apply in document order after the main swap.

**Inputs / Outputs**:
- **Inputs**: `app.refresh()`, stream-action helper calls, `app.emit(String, Object)`.
- **Outputs**: SSE frames (`event:` + `data:`); DOM updates via morph/swap on the client.

**Validation**: event names non-empty; data must be JSON-encodable (rejected with `ArgumentError` otherwise).

**Error Handling**: emit with no connected clients is a no-op; client disconnect mid-stream removes it from the broadcast list without error propagation.

**Priority**: Must / P0

#### FR4: Trellis Template Rendering

**Description**: Pages and fragments rendered with the Trellis engine via `trellis_shelf` – HTMX-aware so the same template serves a full page on navigation and a fragment on an HTMX request.

**Acceptance Criteria**:
- [ ] `app.page('/path', ...)` renders a Trellis template as a full HTML page at `GET /path`.
- [ ] HTMX requests (detected via `trellis_shelf`'s `isHtmxRequest`) receive fragment renders (`renderFragment`/`renderOobFragments`) from the same templates.
- [ ] Command handlers can return rendered fragments (`tl:fragment`, parameterized).
- [ ] Templates load via Trellis `FileSystemLoader` – `devMode: true` in dev (file-watch + cache invalidation), bundle-`Resources` path in production (ADR-003; Trellis's `AssetLoader` is JIT-only and must not be used).
- [ ] Template syntax/render errors surface with template name and line in debug mode; generic 500 in production.

**Inputs / Outputs**:
- **Inputs**: template files under `templates/`; model data from handlers.
- **Outputs**: full-page HTML or HTMX fragments.

**Validation**: missing template → 500 with the resolved search path in debug mode.

**Error Handling**: render failure → 500 (detail per mode); template not found → explicit error, not a blank page.

**Priority**: Must / P0

#### FR5: Asset Serving & Resolution

**Description**: Composite `AssetResolver` in `tauriel_core` per ADR-003 – an ordered chain that serves app assets (`web/`) and framework assets (`tauriel_components`) identically in dev and production, and enumerates assets for `tauriel build`.

**Acceptance Criteria**:
- [ ] `AssetResolver` interface (`Future<AssetData?> resolve(String path)`) with an ordered chain: dev = filesystem (`web/` + framework source locations); prod = bundle Resources relative to `Platform.resolvedExecutable`.
- [ ] URL namespace locked and transport-independent: `/` + app paths → registered pages, falling back to `web/`; `/assets/*` → framework assets; `/command/*` → handlers; `/events` → SSE.
- [ ] Routing precedence: registered routes (pages, commands, `/events`) win; static asset resolution is the fallback for unmatched GET paths.
- [ ] `GET /` serves the app's index (a registered page in the default template; `web/index.html` as static fallback when no page is registered); all `web/` files served with correct MIME types.
- [ ] Directory traversal prevented (path validation); missing assets → 404.
- [ ] `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain – no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).
- [ ] Dev-mode framework assets resolve via the project's `package_config.json` to locate `tauriel_components` in the pub cache (dev-only; not `Isolate.resolvePackageUri`, so no AOT concern). Anything beyond that lookup stays behind the ADR-003 scope trim (confirm a real consumer first).

**Inputs / Outputs**:
- **Inputs**: HTTP GET paths.
- **Outputs**: asset bytes with MIME type, or 404.

**Validation**: resolved paths must stay inside their resolver root.

**Error Handling**: 404 for unknown paths; traversal attempts rejected without filesystem access.

**Priority**: Must / P0

#### FR6: macOS Webview Shell

**Description**: A signed native `tauriel_shell` helper process owns macOS OS thread 0 and the window, over the webview C lib per ADR-002 and ADR-006. The Dart process is the parent and supervises it. Both artifacts ship pre-built and codesigned inside `tauriel_ffi` – no build tools required on developer machines.

*Reworded 2026-07-31 by ADR-006. The original "pure Dart FFI binding … main thread surrendered to Cocoa via `webview_run()`" is not implementable: standalone Dart never executes on OS thread 0, so AppKit/WKWebView calls SIGTRAP. The pure-Dart product constraint is unaffected — the shell is a vendored native artifact alongside the dylib, on the same footing ADR-002 already established.*

**Acceptance Criteria**:
- [ ] The `tauriel_shell` helper creates the window, applies title/size, navigates, and runs the Cocoa event loop on its own thread 0; it `dlopen`s `libwebview.dylib` exe-relative and takes its configuration over an argv/env contract.
- [ ] `tauriel_ffi` ships `libwebview.dylib` and `tauriel_shell` for `macos-arm64` and `macos-x64`, pre-built and signed in Tauriel CI; a native resolver detects the host architecture and resolves both from the pub cache.
- [ ] Dev-mode smoke test passes on a clean Mac with default Gatekeeper settings: `DynamicLibrary.open()` of the pub-cache dylib, and launching the signed shell binary (ADR-002 validation gate).
- [ ] The shell calls `activateIgnoringOtherApps:` after the loop starts, so a spawned window takes focus; the webview navigates to `http://127.0.0.1:PORT/` on startup.
- [ ] Window title and size come from `AppConfig`; window close terminates the app process, and the shell self-terminates if the parent dies (stdin EOF plus kqueue `NOTE_EXIT`).
- [ ] Builds and runs on the host architecture (arm64 or x64); universal binary is P2.
- [ ] Webview inspector available in debug mode, disabled in production builds.
- [ ] Bundle identity smoke passes on every supported macOS including betas: Dock/Cmd+Tab/menu name, focus, and quit cascade (ADR-006 standing gate – the identity contract is undocumented).

**Inputs / Outputs**:
- **Inputs**: `AppConfig`; server URL from the port handshake.
- **Outputs**: native macOS window rendering the app.

**Validation**: artifact load/launch failure distinguishes missing-file, wrong-arch, and Gatekeeper/signature causes in its error message.

**Error Handling**: dylib load or shell launch failure → actionable error naming the cause; never a bare `DynamicLibrary` or `ProcessException`.

**Priority**: Must / P0

#### FR7: Security Baseline

**Description**: Transport-independent request security per ADR-004 discipline rules, implemented by reusing `trellis_shelf` middleware (CSRF, security headers) – not built in-house.

**Acceptance Criteria**:
- [ ] CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** – loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.
- [ ] CSRF implemented via `trellis_shelf` middleware (double-submit HMAC-SHA256); its cookie behavior inside WKWebView **and** its header-only operating mode are verified before FR7 implementation begins – if cookies are unreliable, the header-only token flow is used (decision recorded). Contingency if `trellis_shelf` lacks the needed mode: patch it upstream (same author, co-developed) – not in-house CSRF in Tauriel.
- [ ] Default token delivery contract: page-rendering safe requests generate or reuse a `trellis_shelf` token, set the signed `__csrf` cookie, expose the raw token to templates as `csrfToken`, and the base layout renders `<meta name="csrf-token" content="...">`; `tauriel.js` reads that meta value and sends it as `X-CSRF-Token` on every HTMX mutating request. `/events` and static assets are not token delivery surfaces. If header-only mode replaces the cookie flow, the equivalent token source, header name, refresh/re-sync behavior, and decision record are specified before implementation.
- [ ] Token auto-attached to HTMX requests by `tauriel.js` (htmx 4 request-configuration hook); missing/invalid token → 403 with a clear message.
- [ ] `GET /events` and static assets (read-only) do not require the token.
- [ ] Security headers / CSP applied via `trellis_shelf` defaults, tightened for the webview context.
- [ ] Shelf binds `127.0.0.1` only – never `0.0.0.0`.
- [ ] Core code never relies on socket semantics (remote address, connection counts, port identity) for logic or security (ADR-004 rule – keeps iOS scheme-handler transport viable).
- [ ] No eval of user input in the webview JS context.

**Inputs / Outputs**:
- **Inputs**: all mutating HTTP requests.
- **Outputs**: 403 on token failure; security headers on all responses.

**Validation**: token compared constant-time (as provided by `trellis_shelf`).

**Error Handling**: CSRF failure → 403 with guidance in debug mode, terse in production.

**Priority**: Must / P0

#### FR8: CLI – `tauriel create`

**Description**: Scaffold a new Tauriel project from the default template.

**Acceptance Criteria**:
- [ ] `tauriel create <name>` creates the project directory with the todo-list template, package name substituted.
- [ ] Generated project includes `pubspec.yaml` (depending on `tauriel_core` + `tauriel_ffi`), `lib/main.dart` with the `Tauriel.run` + top-level `setup` shape (ADR-001), `templates/` with Trellis templates, and `web/` with static assets.
- [ ] Runs `dart pub get` after scaffolding; prints next-steps instructions.
- [ ] Pre-publish/CI mode (flag or auto-detect): emits `pubspec_overrides.yaml` pointing at local Tauriel package paths, so `create → run` works before the packages are on pub.dev.
- [ ] Error if the directory already exists.

**Inputs / Outputs**:
- **Inputs**: project name argument.
- **Outputs**: runnable project directory.

**Validation**: project name must be a valid Dart package name; otherwise an actionable error.

**Error Handling**: existing directory → error, no partial writes; `dart pub get` failure → project still created, error printed with "run `dart pub get` manually" guidance.

**Priority**: Must / P0

#### FR9: CLI – `tauriel run` with Hot Reload

**Description**: Development mode. Runs the app from source under JIT with the VM service enabled, providing the layered hot-reload stack from ADR-001: instant template/CSS reload, fast Dart reload, guaranteed isolate-restart fallback.

**Acceptance Criteria**:
- [ ] `tauriel run` starts the server (from source, JIT, VM service enabled), prints the server URL, and opens the native window.
- [ ] Template/CSS edits are visible in the running webview in < 2s without restart – Trellis `FileSystemLoader(devMode: true)` + `trellis_dev` SSE browser reload.
- [ ] [Should/P1 – gated on FR13; the restart fallback below is the Must path] Dart code edits trigger VM-service `reloadSources`; new requests hit reloaded code.
- [ ] Fallback (always available): the server isolate is killed and respawned with the same entrypoint behind the same port; the webview is unaffected and the htmx 4 SSE connection auto-reconnects.
- [ ] CSRF key material survives the dev restart – whichever restart actor FR13 selects – by being passed through the restart bootstrap, so already-open pages keep posting successfully; the key is stable for the lifetime of one `tauriel run` session.
- [ ] Reload outcomes reported in CLI output (reloaded / restarted / failed with reason).
- [ ] Debug mode active: verbose errors, webview inspector accessible.
- [ ] Ctrl+C terminates cleanly (server + webview + watchers).
- [ ] `tauriel run` outside a Tauriel project → actionable error.

**Inputs / Outputs**:
- **Inputs**: file-change events; CLI flags.
- **Outputs**: running dev app; reload status lines.

**Validation**: detects a Tauriel project (pubspec dependency check) before starting.

**Error Handling**: reload failure → automatic fallback to isolate restart; restart failure → clear error and clean exit.

**Priority**: Must / P0 (template/CSS reload and the isolate-restart fallback are Must; the VM-service fast path is Should pending FR13)

#### FR10: CLI – `tauriel build`

**Description**: Compile and package the app for macOS distribution.

**Acceptance Criteria**:
- [ ] `dart compile exe` produces the AOT binary.
- [ ] The signed `libwebview.dylib` for the target architecture is copied into the bundle (`Contents/Frameworks/` or `Resources/`) and the signed `tauriel_shell` helper into `Contents/MacOS/` beside the Dart executable (ADR-006 – identity inheritance was verified only at that path), both re-signed with the app identity (ADR-002). Default identity: ad-hoc (`codesign -s -`); a real Developer ID is optional via flag. Distribution signing/notarization stays manual and out of scope.
- [ ] `web/` and framework assets are bundled into `Contents/Resources/` by iterating the FR5 resolver chain; `templates/` is copied wholesale into `Contents/Resources/` as a named exception (templates ride Trellis's `FileSystemLoader`, not the resolver chain – ADR-003).
- [ ] `.app` bundle generated with `Info.plist` (CFBundleIdentifier, CFBundleName, CFBundleVersion, CFBundleExecutable, LSMinimumSystemVersion 12.0); `.dmg` generated; output in `build/` with path and size printed.
- [ ] The built .app launches and serves templates/assets correctly on a machine without Dart installed (same architecture). v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper – the recipient must right-click → Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.
- [ ] Production mode in the built app: debug/inspector off, generic error responses, AOT (hot reload absent by nature).
- [ ] Actionable error if required macOS tooling (e.g. `codesign`) is missing.

**Inputs / Outputs**:
- **Inputs**: project source; build flags.
- **Outputs**: `build/<App>.app` + `build/<App>.dmg`.

**Validation**: refuses to build outside a Tauriel project.

**Error Handling**: Ctrl+C during build cleans up partial artifacts; signing failure reported with remediation steps.

**Priority**: Must / P0

#### FR11: Vendored Frontend Bundle

**Description**: All frontend assets vendored in `tauriel_components` – no CDN, no internet at runtime.

**Acceptance Criteria**:
- [ ] HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only – never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).
- [ ] Component library: Web Awesome Core pinned exactly at 3.10.0 (MIT; decided 2026-07-08 – Decisions Log; Shoelace 2.x superseded); vendor the built Core dist assets; Pro components/themes/patterns/assets are never vendored. Fallback ordering only if the pin fails in practice: Shoelace 2.x accepted-as-frozen → plain Trellis + base CSS only.
- [ ] Base CSS with custom properties for light/dark theme tokens.
- [ ] `tauriel.js`: CSRF token attachment from the rendered `csrfToken` meta contract (FR7), request-id attachment + refresh suppression (FR3), SSE configuration (`pauseOnBackground: false`) + reconnect re-fetch handler (FR3), `data-permanent` element preservation through morphs (via the htmx 4 morph hook – verify the hook exists alongside FR13-adjacent work; it is a Hotwire convention, not a native htmx capability; default if no sufficient hook exists: `tauriel.js` implements preservation via pre/post-morph element capture, or the `data-permanent` contract downgrades to Should with a recorded decision), component-library form integration as needed.
- [ ] Assets served at stable `/assets/*` paths (FR5).
- [ ] `VENDORS.md` documents exact versions, licenses, and upgrade procedure.
- [ ] The app renders and functions fully with networking disabled (loopback only).

**Inputs / Outputs**:
- **Inputs**: upstream release artifacts, vendored at build time of the framework (not the app).
- **Outputs**: served framework assets.

**Validation**: vendored files integrity-checked against recorded versions in `VENDORS.md`.

**Error Handling**: missing vendored asset is a framework packaging bug – fails loudly in dev.

**Priority**: Must / P0

#### FR12: Default Todo Template

**Description**: Starter project demonstrating all core Tauriel patterns – the artifact `tauriel create` scaffolds and the v0.1 demo. Must-level because FR8 (Must) scaffolds from it and the launch criteria require it.

**Acceptance Criteria**:
- [ ] Todo CRUD (add, toggle, delete) via commands called with `hx-post`.
- [ ] Rendering via Trellis templates: full page + fragments from the same templates.
- [ ] SSE demonstrated both ways: `app.refresh()` for list updates and a named-event badge counter via stream actions.
- [ ] `data-permanent` demonstrated (e.g. a filter input that survives refresh morphs).
- [ ] Components from the selected pinned library (or base-CSS-only styling if the Decisions Log fallback bottoms out); clean styling from base CSS.
- [ ] Code commented to teach the patterns; works immediately after `tauriel create` + `tauriel run`.

**Inputs / Outputs**:
- **Inputs**: user interactions in the demo app.
- **Outputs**: working todo app; in-memory state (no database).

**Validation**: n/a (template code).

**Error Handling**: demonstrates the debug-mode error surface (e.g. one intentionally documented failure path in comments).

**Priority**: Must / P0

#### FR13: SPIKE – Dev-Loop Reload Validation

**Description**: Agent-executed spike validating ADR-001's hot-reload fast path: VM-service `reloadSources` against a running app, confirming subsequent requests to the server isolate hit reloaded code. The spike runs to evidence-completion and records an explicit VALIDATED/REFUTED/INCONCLUSIVE verdict – no wall-clock timebox (stop conditions ratified 2026-07-08, superseding the earlier planning-time timebox; see DECISIONS.md).

*Premise corrected 2026-07-31 by ADR-006. This spike was scoped around a main isolate blocked inside `webview_run()` (native thread state ≈ at-safepoint – "probable but unverified"), which was the principal risk. Under ADR-006 the main isolate instead awaits a child-process exit, an ordinary Dart await, so no isolate is blocked in a native call and that risk largely disappears. The spike is retained to confirm the fast path empirically rather than by inference, and the restart fallback stays specified regardless.*

**Acceptance Criteria**:
- [ ] Demonstrates (or refutes) that `reloadSources` succeeds while the app is running and the shell process holds the window, and that subsequent requests to the server isolate hit reloaded code.
- [ ] Validates the restart-fallback mechanism and its actor (CLI-driven vs in-process supervisor isolate; the VM service has no spawn RPC). The selected mechanism must satisfy FR9's contract: webview window stays open, same port, CSRF key stable across the restart.
- [ ] Measures reload latency and documents observed constraints (what reloads, what requires restart).
- [ ] Outcome recorded in the ADR-001 implementation notes; FR9's fast-path acceptance is confirmed or formally downgraded to restart-only.
- [ ] Default on a recorded INCONCLUSIVE verdict, or on a spike run ending without a verdict: FR9 formally downgrades to restart-only.

**Priority**: Must / P0 – run before/alongside FR9 implementation; the restart fallback removes schedule risk either way.

#### FR14: SPIKE – iOS Feasibility

**Description**: Agent-executed spike that gates iOS on the roadmap (it does not gate v0.1 launch). Builds `gen_snapshot` + static `dart_precompiled_runtime` from dart-lang/sdk source for arm64-ios, links the AOT snapshot into a hello-world thin Swift host, and serves the webview through a custom scheme. The spike runs to evidence-completion and records an explicit VALIDATED/REFUTED/INCONCLUSIVE verdict – no wall-clock timebox (stop conditions ratified 2026-07-08, superseding the earlier planning-time timebox; see DECISIONS.md).

**Acceptance Criteria**:
- [ ] Dart AOT code executes inside a thin Swift host app on an iOS device (arm64-ios – the runtime build target; simulator support is optional and requires its own runtime build target).
- [ ] `WKURLSchemeHandler` serves a page rendered by the in-process Shelf handler (ADR-004 seam: `WKURLSchemeTask` → Shelf `Request` → same handler).
- [ ] An htmx 4 fetch-based SSE stream connects, receives a named event, and survives reconnect through the scheme handler's incremental `didReceive` delivery (ADR-004 validation gate).
- [ ] Go/no-go outcome recorded; v0.2 roadmap updated accordingly (iOS shell vs deferred).
- [ ] Default on a recorded INCONCLUSIVE verdict, or on a spike run ending without a verdict: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision).

**Priority**: Should / P1 – parallel to v0.1 implementation; informs the roadmap, not the v0.1 release.

### User Flows

#### Flow 1: Create and Run a New App

1. Developer runs `tauriel create myapp`; CLI scaffolds the todo template and runs `dart pub get`.
2. Developer runs `cd myapp && tauriel run`.
3. Server isolate starts (JIT, VM service on), binds `127.0.0.1` on an auto-assigned port; native window opens at the served URL.
4. Todo app renders from Trellis templates with HTMX 4 and selected components (or base CSS if the component fallback is used).
5. Developer edits a template – the page updates in < 2s without restart.
6. Developer edits a command handler – CLI reloads (or restarts the server isolate); the SSE connection reconnects automatically.
7. Ctrl+C or window close stops everything cleanly.

#### Flow 2: Build and Distribute

1. Developer runs `tauriel build`.
2. CLI compiles AOT, assembles the .app (binary + signed dylib + templates + web assets + Info.plist), generates the .dmg, prints path and size.
3. Recipient opens the .dmg, drags the app to Applications, and right-click → Opens it on first launch (Gatekeeper quarantine on ad-hoc-signed apps – the documented v0.1 contract until notarization lands) – no Dart, no internet required.

#### Flow 3: Add a Custom Command with a Fragment Response

1. Developer registers a command inside the top-level `setup` function that returns a rendered Trellis fragment.
2. The page posts to `/command/<name>` via `hx-post`; the fragment swaps into the target.
3. With hot reload running, the edit is testable without restarting the app.

#### Flow 4: Push Server State to the UI

1. Default path: a background task calls `app.refresh()`; every connected page re-fetches and morphs while Tauriel preserves scroll, focus, and `data-permanent` elements; no DOM-id bookkeeping.
2. High-frequency path: the handler uses a stream-action helper (e.g. append to a list, update a badge) for targeted updates where a full refresh is wasteful.
3. Failure path: the server isolate restarts (crash or hot-restart); the SSE client reconnects with backoff and the UI recovers via refresh.

### Data Requirements

- **In-memory only** for v0.1 – no database integration. Todo items live in a Dart list in the template app (ephemeral).
- `AppConfig`: title (String), width (int), height (int), port (int?), debug (bool).
- CSRF token material: in-memory, managed by `trellis_shelf`; stable for the lifetime of one run session – production: generated per process launch; dev: survives restarts via the restart bootstrap (FR9).

## Non-Functional Requirements

| Category | Requirement | Threshold / Target |
|----------|-------------|--------------------|
| Performance | Cold app startup to first rendered page | < 2 s |
| Performance | Command response time (simple handler, excluding app I/O) | < 50 ms |
| Performance | SSE delivery: `emit()`/`refresh()` to DOM update | < 100 ms |
| Performance | Template/CSS hot reload: save to visible update | < 2 s |
| Performance | Dart hot reload fast path (if FR13 validates) / isolate-restart fallback | < 3 s / < 10 s |
| Performance | AOT binary size (binary + dylib, excluding web assets) | < 15 MB |
| Reliability | Clean shutdown on Ctrl+C and window close | no orphan processes, no port leaks |
| Reliability | SSE recovery after server-isolate restart | automatic reconnect, no manual reload |
| Reliability | Concurrent request handling | async interleaving on the server isolate's event loop; CPU-bound synchronous handler work blocks all requests and SSE delivery (the app's responsibility – document this) |
| Security | Mutating endpoints CSRF-protected, transport-independent | 100% of mutating (non-GET/HEAD/OPTIONS) routes |
| Security | Server binding | `127.0.0.1` only, never `0.0.0.0` |
| Security | Static serving | directory traversal impossible |
| Security | Production builds | inspector off, generic errors, no stack traces |
| Quality | Automated tests for core behaviors (routing, commands, SSE, CSRF, resolver) | suite green in CI; `dart analyze` clean |
| Usability | Supported OS | macOS 12+ (Monterey), arm64 or x64 host builds |
| Usability | CLI errors | actionable – every error suggests the fix |
| Usability | Docs | README quick-start sufficient for independent setup |

> Binary-size note: the < 15 MB row is the hard v0.1 ceiling; the product aspiration (see Executive Summary and `docs/PRODUCT.md`) is ~5MB-class apps – treat the gap as optimization headroom, not a target.

## Edge Cases

| Scenario | Expected Behavior | Recovery Path |
|----------|-------------------|---------------|
| Fixed port already in use | Error naming the port, suggesting auto-assign | Developer omits port or picks another |
| Webview window closed while server running | App process terminates cleanly | n/a – intended behavior |
| Command handler throws | 500 – detail in debug, generic in production | Fix surfaces in CLI/inspector output |
| SSE client disconnects mid-stream | Removed from broadcast list, no error propagation | Client reconnects with backoff |
| Server isolate dies in dev (crash or hot-restart) | Webview stays open; the dev loop (FR9) respawns the isolate on the same port; SSE reconnects | Automatic – htmx 4 backoff + client re-fetch/morph on reconnect (FR3) |
| Server isolate dies in a production build | App process terminates (main isolate monitors exit/error ports; no supervision in v0.1) | User relaunches the app |
| Dart restart fallback during dev | In-memory app state resets (by design); template/CSS reload preserves state | Expected dev behavior – documented in the template |
| VM-service reload fails (incompatible change) | CLI reports failure and falls back to isolate restart automatically | Automatic fallback |
| Template syntax error in dev | Render error with template name + line shown | Developer fixes; hot reload picks it up |
| Template missing in production bundle | Explicit 500 (debug names the search path) – never a blank page | Rebuild; wholesale `templates/` copy in `tauriel build` prevents drift |
| Recipient's Mac blocks the ad-hoc-signed app (Gatekeeper) | Expected for v0.1: quarantined first launch | Right-click → Open (or clear quarantine attribute) – documented contract (FR10) |
| Dylib blocked by Gatekeeper/quarantine on first run | Load error distinguishing signature/quarantine cause with remediation | ADR-002 smoke-test gate exists to prevent this shipping |
| CSRF cookie unreliable inside WKWebView | Header-only token flow used instead (FR7) | Decision recorded once verified |
| CSRF token mismatch | 403 with clear message | Page reload re-syncs the active FR7 token source + header contract; in default cookie mode this refreshes the `__csrf` cookie and rendered `csrfToken` meta flow |
| `tauriel create` into an existing directory | Error, no partial writes | Developer picks a new name |
| `dart pub get` fails during create | Project still created; error + manual-fix guidance printed | Developer resolves and re-runs pub get |
| `tauriel run`/`build` outside a Tauriel project | Actionable error ("not a Tauriel project") | Developer runs `tauriel create` first |
| Ctrl+C during `tauriel build` | Partial artifacts cleaned up | Re-run build |
| Very large HTML response from a command | Streamed (Shelf default) | n/a |
| Multiple SSE clients connected | All receive broadcast events | n/a |
| Empty or duplicate command name registered | `ArgumentError` at registration time | Developer fixes in `setup` |
| App launched with networking fully disabled | Renders and functions fully (loopback + vendored assets) | n/a – core guarantee |

## Constraints & Assumptions

### Constraints

- **macOS 12+ only** for the v0.1 deliverable – webview C lib requires WKWebView/Cocoa; architecture must remain iOS-proofed per ADR-004 (no socket-semantics assumptions in core).
- **Dart SDK ^3.10** (matches Trellis's floor; verify exact minimum at implementation time).
- **No experimental Dart toolchain dependencies** – excludes `native_toolchain_c`/build hooks; dylibs are pre-built and signed in Tauriel CI (ADR-002, user-confirmed).
- **Dart cannot own the macOS main thread** – standalone Dart never executes on OS thread 0, so a native shell child process owns the Cocoa event loop and the window (ADR-006). The entire app runs in the server isolate, constructed via a top-level `setup` entrypoint (ADR-001). `setup` cannot capture `main()` locals; no runtime command registration after startup.
- **Shelf is a load-bearing public dependency** – the Shelf `Handler` is the transport seam (ADR-004); no additional transport interface until the iOS spike passes.
- **Hot reload is dev-only by nature** – production builds are AOT.
- **App developers need no build tools** – no Xcode CLI tools requirement for `tauriel create`/`run`; `tauriel build` requires standard macOS `codesign` tooling only.

### Assumptions

- Target Macs run macOS 12+ (covers the vast majority of active Macs).
- Developers have the Dart SDK installed.
- HTMX 4.0.0 final ships in roughly the researched window (Summer 2026); beta4 is feature-complete/bug-fix-only, so pinning it is safe for development now.
- `webview` C lib remains maintained for macOS (its lack of an iOS roadmap is already designed around via ADR-004).
- Trellis companion packages (`trellis_shelf`, `trellis_dev`) are co-developed at v0.8.0 and can absorb integration fixes during v0.1 (same author; local repos available); they must be published before Tauriel packages that depend on them can publish.
- `trellis_shelf` CSRF can operate header-only if double-submit cookies prove unreliable in WKWebView.
- Early adopters tolerate alpha-quality software and manual code signing.
- The ~370 LOC of existing scaffolding (response types, `AppConfig`, `EventBus`, `CommandRegistry`, isolate harness, CLI arg parsing) is salvageable but carries zero tests – tests are written as part of v0.1, not retrofitted later.

### Dependencies

| Dependency | Why It Matters |
|------------|----------------|
| `webview` C lib (pre-built signed dylibs) | macOS native window; desktop-only with no iOS roadmap – iOS path is independent (ADR-004) |
| `package:shelf` (+ `shelf_router`) | HTTP server and the transport seam itself; Dart-team maintained |
| `trellis` v0.8.0 (pub.dev) | Template engine – pages, fragments, inheritance, i18n; 900+ tests |
| `trellis_shelf` v0.8.0 (unpublished companion package) | CSRF middleware, security headers, HTMX-aware rendering – replaces planned in-house work; pre-release API risk. **Must be published to pub.dev before `tauriel_core` can publish** (pub.dev rejects path/git deps) |
| `trellis_dev` v0.8.0 (unpublished companion package) | Dev-mode SSE browser reload – part of the FR9 hot-reload stack. Same pub.dev publish precondition as `trellis_shelf` |
| HTMX 4.0.0-beta4 / htmax bundle (BSD-0-Clause) | Frontend wire library incl. fetch-based SSE and idiomorph; pinned exactly; upgrade-check before final |
| Web Awesome Core 3.10.0 (MIT) | UI components – pinned exactly (decided 2026-07-08, see Decisions Log); Pro assets are never vendored |
| `package:ffigen` | FFI binding generation (bindings checked in; not a runtime dep) |
| `package:args` | CLI argument parsing |
| Tauriel CI signing pipeline | Builds + signs per-arch dylibs; needed before `tauriel_ffi` can publish |

## Decisions Log

| Decision | Rationale | Alternatives Considered |
|----------|-----------|------------------------|
| Re-plan v0.1 (not v0.2) after the reboot | Nothing was released; ~20% scaffolding; foundations (templating, HTMX major, platform scope) all shifted. Honest versioning. | Branding the reboot v0.2 (rejected – implies a released v0.1) |
| Trellis + `trellis_shelf` for templating, CSRF, security headers, fragment rendering | Mature engine (v0.8.0, 900+ tests), same-author co-development; subsumes the old in-house F09 CSRF plan and the deferred "leafy" templating project | In-house CSRF + plain HTML (old plan); leafy/dart-leaf (superseded) |
| HTMX 4 (pin `4.0.0-beta4`, htmax bundle) instead of 2.x | Greenfield framework shipping after 4.0 final; pinning 2.x means absorbing the full breaking migration within months. Beta4 is feature-complete; fetch-based SSE is required by the iOS transport design | HTMX 2.x (frozen; migration debt) |
| SSE via htmx 4 fetch-based extension, `pauseOnBackground: false` | Desktop windows report hidden states; the stream must persist. Fetch-based SSE also rides custom-scheme transports (iOS) | EventSource-based SSE (incompatible with custom schemes) |
| Hotwire-inspired push conventions: morph-refresh default (`app.refresh()`), capped stream-action vocabulary, `data-permanent`/scroll-preservation contract | Eliminates per-feature DOM-id bookkeeping; idiomorph in htmx 4 core makes it nearly free; desktop apps hit state-preservation harder than websites | Per-event swap wiring only (old plan – kept as the low-level tier) |
| Dev-mode hot reload is an MVP requirement | Surfaced during ADR-001 review; the edit-restart loop undermines the DX pitch. Layered: Trellis devMode (instant), VM-service reload (fast, spike-gated), isolate restart (guaranteed) | Manual restart only (old plan – rejected) |
| ADR-001 Option D – app constructed in the server isolate via top-level entrypoint | Preserves closure DX; nothing crosses the isolate boundary but `AppConfig` + port handshake; iOS-symmetric; enables hot reload | Message-passing proxies; single isolate + native event-loop thread (AppKit crashes) |
| ADR-002 Option A – webview C lib + pre-built signed per-arch dylibs in `tauriel_ffi` | Zero build tools for app devs; no experimental toolchain deps; deterministic | CLI-managed compile; `package:objective_c` bindings now; unified Swift host (kills hot reload, gates macOS on unproven runtime path) |
| ADR-006 Option 1 – Dart process is the parent and spawns a signed native `tauriel_shell` child that owns OS thread 0 – decided 2026-07-31 | Forced by root cause: standalone Dart never executes on macOS thread 0 (`Dart_RunLoop` parks it), so AppKit/WKWebView SIGTRAPs and no FFI scheduling can fix it. Option 1 keeps `dart run` opening the window, IDE F5 debugging, and ADR-001/hot-reload untouched; its identity risk was empirically cleared on macOS 26.5 and is cheaply reversible via the dual-capable shell | Launcher-parent (O2 – conventional and reliability-5, but costs the DX and a bigger ADR-001/FR1 rewrite; retained as the flip target); single-process embedder now (O3 – `dart_engine` unpackaged); defer for Dart 3.13 (O4 – empirically refuted; standalone topology unchanged) |
| ADR-003 Option D – composite `AssetResolver` + Trellis `FileSystemLoader` (devMode/bundle) | Forced: Trellis `AssetLoader` is JIT-only, so runtime package-URI resolution cannot serve AOT production; same chain enumerates assets for `tauriel build` | Filesystem-only with context detection; embed-as-Dart-constants |
| ADR-004 Option B – the Shelf `Handler` is the transport seam | Loopback HTTP is adapter #1; iOS scheme handler is adapter #2 later; SSE = streamed response body; full `trellis_shelf` middleware reuse; zero v0.1 cost | Reified transport interface now (one-implementation layer); defer entirely (invites socket coupling) |
| CSRF transport-independent (never trust loopback alone) | ADR-004 discipline rule; prevents the classic loopback-trust regression and keeps iOS viable | Loopback-bind-only; Origin-header check (spoofable) |
| Component library: **Web Awesome Core pinned exactly at 3.10.0 (MIT)** – decided 2026-07-08 (see DECISIONS.md), resolving the earlier "decide and pin before vendoring" decision point | Old plan's Shoelace 2.x is superseded by Web Awesome Core 3.x; research confirmed Core 3.x GA, MIT explicitly permits offline vendoring, clean Core/Pro license boundary, npm-free asset acquisition. Vendor the built Core dist assets with provenance/license/upgrade metadata in VENDORS.md; Pro components/themes/patterns/assets are never vendored. Fallback only if the pin fails in practice: Shoelace 2.x accepted-as-frozen → plain Trellis + base CSS only | Shoelace 2.x (sunset upstream; superseded); Fluent UI; Material Web |
| Two spikes (dev-loop FR13, iOS FR14) – agent-executed, run to evidence-completion with a recorded VALIDATED/REFUTED/INCONCLUSIVE verdict (stop conditions ratified 2026-07-08, superseding the original planning-time timebox – see DECISIONS.md) | Convert the two "probable but unverified" claims (VM reload against a running app; SSE through `WKURLSchemeHandler`) into recorded evidence; iOS spike gates the roadmap, not the release. ADR-006 removed the original blocked-main-isolate premise behind the first claim | Assume and discover during implementation (schedule risk); wall-clock timebox (original wording – superseded) |
| macOS-only delivery, iOS-proofed architecture | iOS has no supported standalone Dart (AOT-embed path is DIY); shipping macOS now with the transport seam keeps iOS to "write one adapter" | Delay v0.1 for dual-platform (no evidence base yet); drop iOS entirely (forfeits the open niche) |
| .app + .dmg as build output; todo list as default template; in-memory data only | Carried over from the prior PRD – still correct: .dmg is the standard share format; todo demonstrates CRUD + lists + forms + SSE; no database keeps scope lean | AOT binary only; counter template; bundled persistence |

## MoSCoW Prioritization

### Must Have (P0) – MVP blockers
- FR1 app lifecycle & isolate boundary; FR2 command system; FR3 SSE bus & push vocabulary; FR4 Trellis rendering; FR5 asset resolution; FR6 macOS shell; FR7 security baseline; FR8 create; FR9 run + hot reload (template/CSS + restart fallback); FR10 build; FR11 vendored bundle; FR12 todo template (launch-criteria demo + FR8 dependency); FR13 dev-loop spike.
- Packages published to pub.dev (after the coordinated Trellis release – see Dependencies); README quick-start sufficient for independent setup.
- Automated tests for core behaviors; clean analyze.

### Should Have (P1)
- FR14 iOS feasibility spike (gates roadmap, not release).
- FR9 VM-service fast-path reload (pending FR13 outcome).
- `AppConfig` full surface (US09); API reference docs beyond the quick-start; pub.dev listing polish (scores, examples).

### Could Have (P2)
- Custom Shelf routes (`app.get()`/`app.post()`) and middleware (`app.use()`, US14).
- Universal binary (arm64 + x64 in one .app).
- Error page templates (404/500).

### Won't Have (this release)
- iOS shell delivery; menu bar/tray; Windows/Linux; plugin system; multi-window; WebSocket channel; auto-updater; Flutter shell; path configuration + bridge components; compile-time asset embedding; form-handling package; automated signing/notarization; Android.
