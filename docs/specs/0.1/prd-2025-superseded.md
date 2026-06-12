# Product Requirements Document: Tauriel v0.1 (MVP)

## Executive Summary

- **Project**: Tauriel — Lightweight, opinionated toolkit for pure-Dart desktop apps (inspired by Tauri, not a port)
- **Problem**: Building cross-platform desktop apps with Dart requires Flutter (heavy runtime, large binary, complex toolchain) or Electron (Node.js, npm, 80MB+ bundles). No option exists for pure Dart + HTML/CSS desktop apps with small footprint.
- **Vision**: AOT-compiled Dart binary + OS-native webview. Developer writes Dart backend + HTMX frontend. ~5MB app, no Flutter, no Node.js, no npm.
- **Target Users**: Dart developers building desktop apps who want a lightweight, web-standards-based alternative to Flutter desktop or Electron
- **Success Metrics**:
  - **Launch criteria** (required to declare v0.1 done):
    - Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`)
    - `tauriel create` → `tauriel run` → `tauriel build` workflow produces working macOS .app + .dmg
    - Todo-list demo app demonstrates commands, SSE events, HTMX integration, Shoelace components
    - README with quick-start guide sufficient for independent setup
  - **Post-launch validation** (measured after publish):
    - At least one non-author early adopter can create and build an app following the README
    - Collect feedback on DX pain points for v0.2 prioritization

## Problem Definition

Desktop app development with Dart is currently limited to:

1. **Flutter desktop** — Full Flutter runtime (~20MB binary), Dart + Flutter SDK required, widget-based UI (not web standards), heavy toolchain
2. **Electron + Dart** — Requires Node.js/npm for frontend, bundles Chromium (~80MB+), defeats the purpose of using Dart
3. **Pure Dart CLI** — No GUI at all

**Gap**: No framework lets a Dart developer write a backend in Dart + frontend in standard HTML/CSS/JS, compiled to a small native binary using the OS webview. Tauri solved this for Rust — Tauriel solves it for Dart.

**Key architectural insight**: Dart has Shelf (HTTP server). Unlike Rust, Dart doesn't need a custom IPC bridge — localhost HTTP + SSE IS the IPC. HTMX makes this natural: `hx-post="/command/save"` calls a Dart function, SSE pushes updates back.

## Scope

### In Scope (v0.1)

- **tauriel_core**: Shelf-based backend framework (commands, SSE events, static assets, config)
- **tauriel_ffi**: Pure Dart FFI webview shell (macOS only, no menu bar)
- **tauriel_components**: Vendored HTMX 2.x + Shoelace 2.x + base CSS
- **tauriel_cli**: `tauriel create|run|build` developer workflow
- **Default template**: Todo-list app demonstrating core patterns
- **Security**: CSRF token + 127.0.0.1 binding
- **Platform**: macOS only (Apple Silicon + Intel)
- **Distribution**: .app bundle + .dmg

### Out of Scope (v0.2+)

- macOS menu bar / system tray (ObjC shim)
- Windows FFI shell (WebView2)
- Linux FFI shell (webkit2gtk)
- Flutter shell fallback (`tauriel_flutter`)
- Hot reload / file watching
- Plugin system
- Multi-window support
- WebSocket bidirectional channel
- Auto-updater
- Custom protocol handler (`tauriel://`)
- Asset embedding at compile time
- Leafy templating engine (separate project: `dart-leaf`)
- Mobile platforms (iOS/Android)
- Code signing automation (manual for v0.1)

### MVP Boundary

The minimum viable version is: a Dart developer can `tauriel create myapp`, write command handlers + HTMX templates, `tauriel run` to develop locally, and `tauriel build` to produce a macOS .app + .dmg they can share. The todo-list template demonstrates all core patterns.

## Functional Requirements

### User Stories

| ID | Story | Acceptance Criteria | Priority |
|----|-------|---------------------|----------|
| US01 | As a developer, I want to scaffold a new Tauriel project so I can start building quickly | `tauriel create myapp` creates a runnable project with todo-list template, pubspec.yaml, and correct structure | P0 |
| US02 | As a developer, I want to register command handlers in Dart so the frontend can call backend functions | `app.command('name', handler)` auto-routes as `POST /command/name`, accessible via HTMX `hx-post` | P0 |
| US03 | As a developer, I want to push events from backend to frontend so the UI updates in real-time | `app.emit('event', data)` sends SSE event; HTMX `sse-swap="event"` receives and swaps DOM | P0 |
| US04 | As a developer, I want to serve HTML pages so I can build multi-page apps | `app.page('/path', handler)` serves full HTML; static assets (CSS/JS) served from `web/` directory | P0 |
| US05 | As a developer, I want to run my app locally and see it in a native window | `tauriel run` starts Shelf server + opens macOS webview window at `localhost:PORT` | P0 |
| US06 | As a developer, I want to build a distributable macOS app | `tauriel build` produces .app bundle + .dmg with AOT binary + native libraries + web assets | P0 |
| US07 | As a developer, I want to configure my app's window title, size, and port | `AppConfig(title, width, height, port, debug)` applied to webview window and Shelf server | P1 |
| US08 | As a developer, I want to use HTMX and Shoelace components without CDN dependency | Vendored HTMX + Shoelace served from `tauriel_components` assets; no internet required at runtime | P1 |
| US09 | As a developer, I want my app's localhost server secured against local cross-app attacks | CSRF token generated at startup, injected into webview, validated on all POST requests | P1 |
| US10 | As a developer, I want to add custom Shelf middleware to my app | `app.use(middleware)` inserts into the Shelf pipeline before command routes | P2 |
| US11 | As a developer, I want to return different response types from commands | `HtmlResponse`, `JsonResponse`, `RedirectResponse` types for flexible command returns | P1 |
| US12 | As a developer, I want my app to shut down cleanly when I close the window or press Ctrl+C | Window close and Ctrl+C terminate webview, Shelf server, and background isolates without orphan processes or port leaks | P0 |

### Feature Specifications

#### F01: TaurielApp Core Class

- **Description**: Central app class that wires together Shelf server, command registry, SSE event bus, and shell
- **Acceptance Criteria**:
  - Constructor accepts `AppConfig` and `Shell` instance
  - `command()` registers named handlers routed as `POST /command/<name>`
  - `page()` registers page handlers routed as `GET <path>`
  - `get()`/`post()` register arbitrary Shelf routes
  - `use()` adds Shelf middleware
  - `emit()` pushes SSE events to all connected clients
  - `run()` starts Shelf server in background isolate, then launches shell
  - `close()` terminates server and shell gracefully
- **Priority**: P0

#### F02: Command System

- **Description**: Named Dart functions auto-routed as HTTP POST endpoints, callable from HTMX
- **Acceptance Criteria**:
  - `app.command('name', handler)` registers handler at `POST /command/name`
  - Handler receives `CommandContext` with access to: request params, JSON body, raw body, headers
  - Handler returns `HtmlResponse`, `JsonResponse`, or `RedirectResponse`
  - Unknown command returns 404
  - Handler exceptions return 500 with error detail in debug mode, generic message in production
  - CSRF token validated on all command requests
- **Inputs**: HTTP POST with form data or JSON body
- **Outputs**: HTML fragment (primary, for HTMX swap), JSON, or redirect
- **Validation**: Command name must be non-empty, alphanumeric + hyphens
- **Error Handling**: Unregistered command → 404; handler throw → 500; missing CSRF → 403
- **Priority**: P0

#### F03: SSE Event Bus

- **Description**: Server-sent events endpoint for backend → frontend push
- **Acceptance Criteria**:
  - Built-in `GET /events` SSE endpoint
  - `app.emit('eventName', data)` sends to all connected SSE clients
  - Data serialized as JSON in SSE `data:` field
  - Event name in SSE `event:` field (for HTMX `sse-swap`)
  - Multiple concurrent SSE connections supported
  - Disconnected clients cleaned up (no memory leak)
  - HTMX SSE extension handles reconnection (built-in exponential backoff)
- **Inputs**: `app.emit(String eventName, Object data)` — accepts Map, List, String, num, bool; JSON-encoded for SSE transport
- **Outputs**: SSE stream: `event: eventName\ndata: {"key":"value"}\n\n`
- **Priority**: P0

#### F04: Static Asset Serving

- **Description**: Serve HTML, CSS, JS, images from project's `web/` directory
- **Acceptance Criteria**:
  - `GET /` serves `web/index.html`
  - All files under `web/` served with correct MIME types
  - Vendored HTMX + Shoelace assets from `tauriel_components` also served
  - Directory traversal attacks prevented (path validation)
  - 404 for missing assets
- **Priority**: P0

#### F05: macOS FFI Shell (tauriel_ffi)

- **Description**: Pure Dart FFI binding to `webview` C library for macOS native window
- **Acceptance Criteria**:
  - Compiles `webview` C library to `libwebview.dylib` via build hook
  - FFI bindings generated via `ffigen` from `webview.h`
  - App setup (command registration, config) happens in main isolate BEFORE `webview_run()`
  - Shelf server and route handlers run in background isolate on `127.0.0.1:PORT`
  - Command/page registrations must be serializable across isolate boundary (use message-passing or reconstruct handlers in background isolate)
  - Main thread surrendered to Cocoa via `webview_run()`
  - WebView navigates to `http://127.0.0.1:PORT/` on startup
  - Window title and size from `AppConfig`
  - Window close terminates the app process
  - Builds and runs on the host architecture (arm64 or x64). Universal binary is P2.
- **Priority**: P0

#### F06: CLI — `tauriel create`

- **Description**: Scaffold a new Tauriel project from template
- **Acceptance Criteria**:
  - `tauriel create <name>` creates directory with project structure
  - Copies todo-list template with correct package name substituted
  - Creates `pubspec.yaml` with `tauriel_core` and `tauriel_ffi` dependencies
  - Creates `web/index.html` with HTMX + Shoelace loaded
  - Creates `lib/main.dart` with example command handlers and SSE events
  - Runs `dart pub get` after scaffold
  - Prints next-steps instructions
  - Error if directory already exists
- **Priority**: P0

#### F07: CLI — `tauriel run`

- **Description**: Run the app in development mode
- **Acceptance Criteria**:
  - Runs `dart run` with native assets (webview dylib) resolved
  - Prints server URL (`http://127.0.0.1:PORT`) to console
  - Opens native webview window
  - Ctrl+C terminates cleanly (server + webview)
  - Debug mode enabled (verbose errors, webview inspector accessible)
- **Priority**: P0

#### F08: CLI — `tauriel build`

- **Description**: Compile and package the app for macOS distribution
- **Acceptance Criteria**:
  - `tauriel build` (default: current platform, macOS in v0.1)
  - Runs `dart compile exe` to produce AOT binary
  - Copies `libwebview.dylib` into app bundle
  - Copies `web/` assets into app bundle's Resources
  - Generates `.app` bundle with `Info.plist` containing: CFBundleIdentifier, CFBundleName, CFBundleVersion, CFBundleExecutable, LSMinimumSystemVersion (12.0)
  - Generates `.dmg` installer
  - Output placed in `build/` directory
  - Prints output path and size
  - Error messages if Xcode tools not installed
- **Priority**: P0

#### F09: CSRF Token Security

- **Description**: Protect localhost Shelf server from cross-app request forgery
- **Acceptance Criteria**:
  - Random 256-bit token generated at app startup
  - Token injected into webview via `webview_init()` JS (stored in `window.__taurielToken`)
  - All `POST /command/*` requests must include token (header `X-Tauriel-Token` or form field `_token`)
  - Missing/invalid token → 403 Forbidden
  - SSE endpoint (`GET /events`) does not require token (read-only)
  - Static asset serving does not require token (read-only)
  - Token auto-included by `tauriel.js` shim that intercepts HTMX requests via `htmx:configRequest` event
  - `tauriel.js` is a hard dependency of CSRF — both are P1 and ship together
- **Priority**: P1

#### F10: Vendored Frontend Components (tauriel_components)

- **Description**: Bundled HTMX, Shoelace, and base CSS with no CDN dependency
- **Acceptance Criteria**:
  - HTMX 2.x minified JS vendored in package assets
  - Shoelace 2.x CSS + JS bundles vendored (components + themes)
  - Base CSS file with CSS custom properties for light/dark theme tokens
  - `tauriel.js` shim: CSRF token injection into HTMX requests, Shoelace form integration
  - Assets accessible at predictable paths (e.g., `/assets/htmx.min.js`)
  - VENDORS.md documents versions and licenses
- **Priority**: P1

#### F11: Default Todo Template

- **Description**: Starter project template demonstrating all core Tauriel patterns
- **Acceptance Criteria**:
  - Todo CRUD: add, toggle complete, delete
  - Commands: `add-todo`, `toggle-todo`, `delete-todo` via `hx-post`
  - SSE: `todo-updated` event pushes todo count to header badge
  - Shoelace components: `sl-input`, `sl-button`, `sl-checkbox`, `sl-card`
  - Clean, modern styling with base CSS
  - Code is well-commented explaining Tauriel patterns
  - Works out of the box after `tauriel create` + `tauriel run`
- **Priority**: P1

### User Flows

#### Flow 1: Create and Run a New App

1. Developer runs `tauriel create myapp`
2. CLI scaffolds project directory with todo-list template
3. CLI runs `dart pub get`
4. CLI prints: "Created myapp. Run: cd myapp && tauriel run"
5. Developer runs `cd myapp && tauriel run`
6. Shelf server starts on random port, binds to 127.0.0.1
7. Native macOS window opens, loads `http://127.0.0.1:PORT/`
8. Todo app renders with HTMX + Shoelace components
9. Developer interacts with todo app (add/toggle/delete)
10. Developer presses Ctrl+C or closes window to stop

#### Flow 2: Build and Distribute

1. Developer runs `tauriel build`
2. CLI compiles Dart to AOT native binary
3. CLI assembles .app bundle (binary + dylibs + web assets + Info.plist)
4. CLI generates .dmg installer
5. CLI prints: "Built: build/MyApp.app (8.2 MB), build/MyApp.dmg"
6. Developer shares .dmg with others
7. Recipient opens .dmg, drags app to Applications, runs it

#### Flow 3: Add a Custom Command

1. Developer adds to `lib/main.dart`:
   ```dart
   app.command('greet', (ctx) async {
     final name = ctx.param('name');
     return HtmlResponse('<p>Hello, $name!</p>');
   });
   ```
2. Developer adds to `web/index.html`:
   ```html
   <form hx-post="/command/greet" hx-target="#result">
     <sl-input name="name" placeholder="Your name"></sl-input>
     <sl-button type="submit">Greet</sl-button>
   </form>
   <div id="result"></div>
   ```
3. Developer restarts `tauriel run`
4. Types name, clicks Greet, sees "Hello, [name]!" appear

#### Flow 4: Push Server Event to Frontend

1. Developer adds SSE emit to a command handler:
   ```dart
   app.command('process', (ctx) async {
     app.emit('status', {'message': 'Processing started...'});
     // ... do work ...
     app.emit('status', {'message': 'Done!'});
     return HtmlResponse('<p>Complete</p>');
   });
   ```
2. Developer adds SSE listener in HTML:
   ```html
   <div hx-ext="sse" sse-connect="/events">
     <div sse-swap="status" hx-target="#status-bar"></div>
   </div>
   <div id="status-bar">Idle</div>
   ```
3. When "process" command runs, status bar updates in real-time

### Data Requirements

- **In-memory only** for v0.1 — no database integration required
- Todo items stored in Dart `List<Map>` in the template (ephemeral)
- `AppConfig`: title (String), width (int), height (int), port (int?), debug (bool)
- CSRF token: 256-bit random string, stored in-memory, regenerated per app launch

## Non-Functional Requirements

### Performance

- App startup (cold): < 2 seconds from launch to webview rendering first page
- Command response time: < 50ms for simple handlers (excludes developer's own I/O)
- SSE event delivery: < 100ms from `emit()` to DOM update
- AOT binary size: < 15MB (binary + dylibs, excluding web assets)

### Reliability

- Clean shutdown on Ctrl+C and window close (no orphan processes)
- Shelf server handles concurrent requests (default Shelf behavior)
- SSE reconnection handled by HTMX (exponential backoff)
- Graceful error responses (no stack traces in production mode, detailed in debug)

### Security

- Shelf binds only to `127.0.0.1` (not `0.0.0.0`)
- CSRF token on all mutating endpoints (POST /command/*)
- Directory traversal prevention on static asset serving
- No eval of user input in webview JS context
- Debug mode (webview inspector) disabled in production builds

### Usability

- macOS 12+ (Monterey and later) — WKWebView with modern web features
- Builds for host architecture (arm64 or x64). Universal binary deferred to P2.
- CLI output is clear and actionable (error messages suggest fixes)
- Template code is well-commented and self-explanatory
- README with quick-start guide, API reference overview, example code

## Edge Cases

| Scenario | Expected Behavior |
|----------|------------------|
| Port conflict (fixed port in use) | Error: "Port 8080 is already in use. Use a different port or omit port config for auto-assign." |
| Port conflict (auto-assigned) | OS assigns available ephemeral port (default behavior of binding to port 0) |
| Webview window closed while server running | Terminate app process cleanly |
| Ctrl+C during `tauriel build` | Clean up partial build artifacts |
| `tauriel create` with existing directory name | Error: "Directory 'myapp' already exists" |
| Command handler throws unhandled exception | 500 response with error detail (debug) or generic message (prod) |
| SSE client disconnects mid-stream | Remove from client list, no error propagation |
| Multiple SSE clients connected | All receive same events (broadcast) |
| Empty command name registered | Reject at registration time with ArgumentError |
| Very large HTML response from command | Stream response (Shelf default behavior) |
| CSRF token mismatch | 403 Forbidden with clear error message |
| `tauriel build` without Xcode CLI tools | Error: "Xcode command line tools required. Run: xcode-select --install" |
| `tauriel run` outside a Tauriel project | Error: "Not a Tauriel project. Run 'tauriel create' first." |
| WebView loads before Shelf server ready | Server starts first (awaited), then webview opens |
| `dart pub get` fails during `tauriel create` | Print error, project directory still created. Suggest: "Run 'dart pub get' manually to resolve." |
| `tauriel build` asset resolution in production | Shelf resolves `web/` assets relative to `Platform.resolvedExecutable` → `../Resources/web/` in .app bundle; falls back to `./web/` for development |

## Constraints & Assumptions

### Constraints

- **macOS only** for v0.1 — `webview` C lib requires WKWebView (Cocoa)
- **macOS 12+** — minimum for modern WKWebView features
- **Dart SDK 3.10+** — required for build hooks and native assets (verify minimum against latest stable at implementation time)
- **Xcode CLI tools** — required for compiling C library and ObjC shim
- **No hot reload** — manual restart required after code changes in v0.1
- **Main thread surrender** — `webview_run()` blocks main thread; all Dart logic in background isolate

### Assumptions

- Target Macs have macOS 12+ (covers ~95% of active Macs)
- Developers have Dart SDK installed
- Developers have Xcode command line tools installed
- `webview` C lib (github.com/webview/webview) remains actively maintained
- HTMX 2.x and Shoelace 2.x APIs remain stable during development
- Dart `native_toolchain_c` experimental API is stable enough for build hooks
- Early adopters are comfortable with alpha-quality software and manual code signing

### Dependencies

| Dependency | Purpose | Risk |
|------------|---------|------|
| `webview` C lib (0.12.0) | macOS native webview window | Medium — C++ lib, must compile per platform; actively maintained |
| `package:shelf` | HTTP server for backend | Low — stable, maintained by Dart team |
| `package:shelf_router` | HTTP routing | Low — stable |
| `package:ffigen` | Generate FFI bindings from C headers | Low — stable, dart.dev |
| `package:objective_c` | ObjC memory management for FFI | Low — stable, dart.dev |
| `package:native_toolchain_c` | Compile C sources in build hook | High — experimental, API may change. **Fallback**: pre-built binaries + manual build script if build hooks are unstable |
| `package:args` | CLI argument parsing | Low — stable |
| HTMX 2.x | Frontend interactivity | Low — stable, vendored locally |
| Shoelace 2.x | Web component library | Low — stable, vendored locally |

## Decisions Log

| Decision | Rationale | Alternatives Considered |
|----------|-----------|------------------------|
| Pure FFI shell (no Flutter) for v0.1 | Research deep-dive (doc 05) concluded "not ready for v0.1" due to native build complexity and main-thread integration. However, the simplified scope (no menu bar, macOS only) significantly reduces the risk surface. The `webview` C lib has a ~10-function API that is trivially bindable. The architecture (Shelf in isolate, main thread to Cocoa) is proven by DarwinKit (Go) and ffi_objc_main_thread (Dart PoC). **Fallback**: if FFI shell blocks for >2 weeks on a single technical issue, pivot to Flutter shell (`tauriel_flutter`) with same `tauriel_core` API — zero changes to developer code. | Flutter shell (faster but contradicts pitch; research recommended this for v0.1 but overridden by product decision) |
| macOS only for v0.1 | Reduce scope. Same `webview` C lib works cross-platform in v0.2. Shell abstraction allows platform addition without API changes. | Cross-platform via Flutter shell |
| No menu bar in v0.1 | Significant additional complexity (ObjC shim + main thread dispatch). Window-only is sufficient for MVP. | ObjC shim (deferred to v0.2) |
| CSRF token security | Protects against local cross-app request forgery. More robust than Origin check alone. Small implementation cost. | 127.0.0.1-only (insufficient), Origin header check (spoofable) |
| HTMX + SSE as IPC (not custom JS bridge) | Dart has Shelf natively. HTTP is the IPC — no custom bridge needed. HTMX makes this natural. This is the key architectural insight. | Custom JS↔Dart bridge (like Tauri), WebSocket |
| Shoelace 2.x (not Web Awesome) | Stable, MIT, well-documented, CDN-vendorable. Web Awesome (successor) has freemium model. | Web Awesome, Fluent UI, Material Web |
| Vendored assets (no CDN) | Desktop apps shouldn't depend on internet for UI. Align with offline-first. | CDN links (fragile for desktop) |
| Leafy templating deferred | Separate project, separate scope. v0.1 uses plain HTML + HTMX (sufficient). | Bundle Leafy in tauriel_core |
| Manual restart (no hot reload) | Reduces v0.1 scope. Shelf restart + webview reload is fast enough for early adopters. | Backend hot reload (adds file watcher + isolate restart complexity) |
| .app + .dmg for build output | Early adopters want to share apps. .dmg is the standard macOS distribution format. | AOT binary only (not shareable), .app only (harder to distribute) |
| Todo list as default template | Shows more patterns than counter (CRUD, lists, forms, SSE). Better learning vehicle for early adopters. | Counter (too minimal), Custom app (too opinionated) |
| `Map<String, dynamic>` for context (no codegen) | AOT-compatible, no mirrors, simple. Objects can be serialized to maps. | Code generation, dart:mirrors (not AOT) |

## MoSCoW Prioritization

### Must Have (P0) — MVP Blockers
- TaurielApp core class with command/page registration
- Command system (POST /command/\<name\>)
- SSE event bus (GET /events + emit())
- Static asset serving from web/ directory
- macOS FFI shell (webview C lib + Shelf in isolate)
- CLI: `tauriel create`, `tauriel run`, `tauriel build`
- .app bundle + .dmg packaging
- Response types: HtmlResponse, JsonResponse, RedirectResponse

### Should Have (P1) — Core Functionality
- CSRF token security
- Vendored HTMX + Shoelace + base CSS (tauriel_components)
- Todo list template with working CRUD + SSE
- AppConfig (title, width, height, port, debug)
- Shelf middleware support (`app.use()`)
- Basic README and API documentation
- pub.dev publishable packages

### Could Have (P2) — Nice to Have
- Custom Shelf route registration (`app.get()`, `app.post()`)
- Debug mode toggle (verbose logging, webview inspector)
- Universal binary (arm64 + x64)
- Shoelace `<sl-form>` advanced form integration beyond basic `<form>` support
- Error page templates (404, 500)
- VENDORS.md documentation

### Won't Have (v0.2+)
- Hot reload / file watching
- macOS menu bar / system tray
- Windows / Linux support
- Plugin system
- Multi-window
- WebSocket channel
- Auto-updater
- Leafy templating integration
- Mobile platforms
- Code signing automation
