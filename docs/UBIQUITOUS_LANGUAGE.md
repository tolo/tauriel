# Ubiquitous Language

> Domain glossary for Tauriel. Canonical terms for use in code, documentation, and team communication.
>
> **Usage**: Use these exact terms in code (class names, variables, functions), documentation, and discussion. Avoid synonyms listed in the "Avoid" column.

## Core Framework

| Term | Definition | Avoid (synonyms) | Bounded Context |
|------|-----------|-------------------|-----------------|
| Command | A named Dart handler auto-routed as `POST /command/<name>`, called from HTMX `hx-post`. | endpoint, action, route handler | tauriel_core |
| Command Context | The object a command handler receives: request params, JSON/raw body, headers. | request, ctx | tauriel_core |
| Event Bus | The SSE mechanism that pushes server→client updates via `GET /events`. | pubsub, channel | tauriel_core |
| Emit | Publishing an event to all connected clients (`app.emit('event', data)`). | broadcast, push, send | tauriel_core |
| Page | A full-HTML route registered via `app.page('/path', handler)` (`GET`). | view, screen | tauriel_core |
| IPC | The HTMX + SSE over localhost HTTP that replaces a JS↔native bridge. | bridge, RPC | core ↔ shell |
| Shell | The native FFI layer that opens/owns the OS webview window. | window manager, host | tauriel_ffi |
| Webview | The OS-native web renderer (WKWebView on macOS) loading `localhost:PORT`. | browser, chromium | tauriel_ffi |
| Vendored assets | HTMX 4 / Web Awesome Core / CSS bundled locally in `tauriel_components` (no CDN). | CDN assets, bundled libs | tauriel_components |
| App Config | `AppConfig(title, width, height, port, debug)` applied to window + server. | settings, options | tauriel_core |

## Overloaded Terms

| Term | Context A | Meaning A | Context B | Meaning B |
|------|-----------|-----------|-----------|-----------|
| Build | CLI | `tauriel build` → macOS .app + .dmg | Dart | `dart compile` / AOT step within it |
| Run | CLI | `tauriel run` → start server + open webview | Core | `app.run()` → start Shelf + launch shell |

## Changelog
- 2026-06-12: Initial extraction (from CLAUDE.md + v0.1 PRD).
