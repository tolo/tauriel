# Tauriel

A lightweight, opinionated toolkit for building cross-platform desktop apps in pure Dart — a Dart backend with an HTMX frontend, rendered in the OS-native webview. No Flutter, no Node.js, no npm.

Inspired by [Tauri](https://tauri.app) — the same small-footprint, web-UI-in-a-native-webview idea — but a fresh, Dart-native design, not a port or binding.

> **Status:** v0.1 (MVP) in active development — macOS first.

## Why

Desktop apps in Dart today mean Flutter (heavy runtime, ~20MB) or Electron (Node.js + Chromium, 80MB+). Tauriel produces an AOT-compiled Dart binary + the system webview — a ~5MB app, web-standards UI, one language end to end.

**Key insight:** Dart has Shelf, so unlike Tauri's Rust core it needs no custom IPC bridge — localhost HTTP + SSE *is* the IPC. `hx-post="/command/save"` calls a Dart function; SSE pushes updates back.

## How it works

- **Backend** — Dart Shelf HTTP server: commands, SSE events, static assets, CSRF.
- **Frontend** — HTMX 4 + Web Awesome Core (vendored, no CDN), rendered in the native webview.
- **Shell** — a signed native helper process owning the macOS main thread, over the [webview](https://github.com/webview/webview) C library (macOS in v0.1).

## Packages

| Package | Purpose |
|---------|---------|
| `tauriel_core` | Shelf backend: commands, SSE bus, response types, asset serving |
| `tauriel_ffi` | Native webview shell: resolves and supervises the `tauriel_shell` helper process (macOS v0.1) |
| `tauriel_components` | Vendored HTMX 4 (htmax `4.0.0-beta4`) + Web Awesome Core 3.10.0 + base CSS |
| `tauriel_cli` | `tauriel create` / `run` / `build` developer workflow |

## Workflow (target)

```sh
tauriel create myapp   # scaffold from the default template
cd myapp
tauriel run            # start the server + open the native window
tauriel build          # produce a macOS .app + .dmg
```

## Requirements

- Dart SDK `^3.11.0`
- macOS (Apple Silicon or Intel) for v0.1

## Documentation

- Product, architecture, stack: `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`, `docs/STACK.md`
- v0.1 PRD: `docs/specs/0.1/prd.md`
- Contributor guidance: `CLAUDE.md`
