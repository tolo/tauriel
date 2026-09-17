# Product

## Vision

Tauriel lets a Dart developer build a cross-platform desktop app from a pure-Dart backend and an HTMX/HTML frontend, rendered in the OS-native webview. AOT-compiled binary + system webview yields a ~5MB app with no Flutter runtime, no Node.js, and no npm. Tauri solved lightweight desktop for Rust; Tauriel solves it for Dart.

## Target Users

- **Dart desktop developers**: Want a lightweight, web-standards-based alternative to Flutter desktop or Electron — small footprint, familiar HTTP/HTML stack, single language end to end.

## Value Propositions

- **Small footprint** — ~5MB app vs Electron's 80MB+ Chromium bundle or Flutter's ~20MB runtime.
- **One language** — backend and app logic in Dart; frontend in standard HTML/CSS + HTMX. No JS toolchain.
- **HTTP _is_ the IPC** — Shelf + SSE over localhost replaces a custom JS↔native bridge. `hx-post="/command/save"` calls a Dart function; SSE pushes updates back.
- **Fast dev loop** – template/CSS edits visible instantly, Dart code hot-reloaded or restarted, all without closing the window.
- **No CDN, no internet at runtime** — HTMX 4 + component library vendored locally.

## Key Capabilities

| Capability | Description | Status |
|------------|-------------|--------|
| Command system | Dart handlers auto-routed as `POST /command/<name>`, called from HTMX | In Progress (v0.1) |
| SSE push | Morph-based `app.refresh()` default + capped stream-action vocabulary + raw `app.emit()` via `GET /events` | In Progress (v0.1) |
| Trellis templating | `app.page()` renders Trellis templates as full pages or HTMX fragments; static assets from `web/` | In Progress (v0.1) |
| Native webview shell | Pure Dart FFI to webview C lib (macOS first), pre-built signed dylibs | In Progress (v0.1) |
| CLI workflow | `tauriel create | run | build` → macOS .app + .dmg | In Progress (v0.1) |
| Dev hot reload | Template/CSS instant (Trellis devMode + `trellis_dev`); Dart via VM-service reload with isolate-restart fallback | In Progress (v0.1) |
| Vendored frontend | HTMX 4 (htmax bundle) + component library (pin pending – Web Awesome 3.x candidate) + base CSS, no CDN | In Progress (v0.1) |
| Security baseline | CSRF on all mutating requests (transport-independent, via `trellis_shelf`) + security headers + 127.0.0.1 binding | In Progress (v0.1) |

## Non-Goals

- macOS menu bar / system tray (deferred to v0.2 — ObjC shim)
- Windows (WebView2) and Linux (webkit2gtk) shells (v0.2+)
- iOS shell delivery (v0.2 commitment; deep spike `VALIDATED` 2026-07-11, see `docs/specs/0.2/ios-deep-spike.md` – v0.1 ships an iOS-proofed architecture only); Android
- Flutter shell fallback, plugin system, multi-window
- WebSocket bidirectional channel, auto-updater, custom protocol handler
- Compile-time asset embedding
- Automated code signing / notarization

## Success Metrics

- **Launch criteria (v0.1 done)**: packages published to pub.dev; `create → run → build` produces a working macOS .app + .dmg; todo-list demo exercises commands, SSE push (incl. `app.refresh()`), Trellis templates, HTMX 4, and the pinned component library; dev hot reload works; core behaviors test-covered; spikes concluded (iOS spike: concluded or deferred with a roadmap decision); README quick-start sufficient for independent setup.
- **Post-launch validation**: ≥1 non-author early adopter creates and builds an app from the README; DX feedback collected to prioritize v0.2.

> Detailed requirements live in the v0.1 PRD: `docs/specs/0.1/prd.md`.
