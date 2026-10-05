# Architecture

## System Overview

Tauriel is a Dart Shelf HTTP server fronted by an OS-native webview. The webview loads `localhost:PORT`; the server serves HTML fragments, static assets, command endpoints, and an SSE stream. Because the webview talks to the backend over HTTP, **HTMX + SSE over localhost _is_ the IPC** — there is no custom JS↔native bridge. The window belongs to a signed native `tauriel_shell` helper process that the Dart process spawns and supervises (ADR-006); Dart never calls the webview C API.

## Key Components

| Component | Responsibility | Key Files/Dirs |
|-----------|----------------|----------------|
| `tauriel_core` | Shelf backend: command registry, SSE event bus, response types, page + static asset serving, CSRF. No native deps. | `packages/tauriel_core/` |
| `tauriel_ffi` | Native shell layer: resolves and supervises the signed `tauriel_shell` helper process (ADR-006). macOS v0.1 (window only). | `packages/tauriel_ffi/` |
| `tauriel_components` | Vendored frontend assets: HTMX 4 (htmax `4.0.0`), Web Awesome Core 3.10.0, base CSS, `tauriel.js`. Served by core, no CDN. | `packages/tauriel_components/` |
| `tauriel_cli` | Developer workflow: `create`, `run`, `build`. Wires core + ffi + components; produces macOS .app/.dmg. | `apps/tauriel_cli/` |
| `default` template | Starter todo-list app demonstrating commands, SSE, HTMX, Web Awesome. | `apps/tauriel_cli/templates/default/` |

## Data Flow

1. `Tauriel.run` starts the Shelf server in a **background isolate**, then spawns the `tauriel_shell` child process, which owns OS thread 0 and opens the window.
2. Webview loads `http://127.0.0.1:PORT`; core serves the page + vendored assets.
3. User action → HTMX `hx-post="/command/<name>"` → Shelf routes to the registered Dart handler (with CSRF validation) → returns an HTML fragment that HTMX swaps into the DOM.
4. Backend state change → `app.refresh()` (default), a capped stream action, or raw `app.emit('event', data)` → pushed over `GET /events` (SSE) → htmx 4's SSE extension (`hx-sse:connect="/events"`) dispatches each named event as a DOM event; `tauriel.js` handles `refresh` (morph re-fetch of the page) and `stream-action`.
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
