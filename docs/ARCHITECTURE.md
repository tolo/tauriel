# Architecture

## System Overview

Tauriel is a Dart Shelf HTTP server fronted by an OS-native webview. The webview loads `localhost:PORT`; the server serves HTML fragments, static assets, command endpoints, and an SSE stream. Because the webview talks to the backend over HTTP, **HTMX + SSE over localhost _is_ the IPC** — there is no custom JS↔native bridge. The native shell is reached through pure Dart FFI to the webview C library.

## Key Components

| Component | Responsibility | Key Files/Dirs |
|-----------|----------------|----------------|
| `tauriel_core` | Shelf backend: command registry, SSE event bus, response types, page + static asset serving, CSRF. No native deps. | `packages/tauriel_core/` |
| `tauriel_ffi` | Pure Dart FFI shell: webview C lib bindings; opens/owns the native window. macOS v0.1 (window only). | `packages/tauriel_ffi/` |
| `tauriel_components` | Vendored frontend assets: HTMX 2.x, Shoelace 2.x, base CSS. Served by core, no CDN. | `packages/tauriel_components/` |
| `tauriel_cli` | Developer workflow: `create`, `run`, `build`. Wires core + ffi + components; produces macOS .app/.dmg. | `apps/tauriel_cli/` |
| `default` template | Starter todo-list app demonstrating commands, SSE, HTMX, Shoelace. | `templates/default/` |

## Data Flow

1. `tauriel run` starts the Shelf server in a **background isolate**, then launches the webview shell on the main thread.
2. Webview loads `http://127.0.0.1:PORT`; core serves the page + vendored assets.
3. User action → HTMX `hx-post="/command/<name>"` → Shelf routes to the registered Dart handler (with CSRF validation) → returns an HTML fragment that HTMX swaps into the DOM.
4. Backend state change → `app.emit('event', data)` → pushed over `GET /events` (SSE) → HTMX `sse-swap="event"` updates the DOM.
5. Window close or Ctrl+C → graceful shutdown of webview, Shelf server, and isolates (no orphan processes or port leaks).

## Integration Points

| Service | Purpose | Config Location |
|---------|---------|-----------------|
| `tauriel_shell` helper process | Owns OS thread 0; native window + system webview over the webview C lib | `packages/tauriel_ffi/native/` |
| OS webview (WKWebView on macOS) | Renders the HTMX frontend | provided by OS |

## Key Constraints

- **Dart cannot own the macOS main thread**: standalone Dart never executes on OS thread 0, so it cannot host the Cocoa event loop and AppKit/WKWebView calls from Dart SIGTRAP. A signed native `tauriel_shell` child process owns thread 0 and the window; the Dart process is its parent and supervisor, and the Shelf server runs in a background isolate. See ADR-006 (shell process composition) and ADR-001 (isolate boundary design).
- **HTTP-as-IPC**: all webview↔backend communication goes through localhost Shelf — no custom JS channels.
- **Pure Dart**: no Flutter, Node.js, or npm; AOT-compiled binary + OS webview.
- **macOS-first**: v0.1 targets macOS (Apple Silicon + Intel); Windows/Linux follow via the same C lib.
- **Vendored assets**: third-party frontend assets are bundled (no runtime internet). See ADR Brief 003 (asset resolution) and 002 (native library distribution).

> Decisions and their rationale: `docs/DECISIONS.md`. ADR briefs awaiting trade-off analysis: `docs/adrs/`.
