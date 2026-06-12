# Consolidated Research — Tauriel v0.1 Architecture Decisions

**Date**: 2026-06-12. Evidence base: `docs/research/07-mvp-reboot-research.md` (five-track reboot research), `docs/research/05-pure-ffi-deep-dive.md`, `docs/research/06-dart-native-interop-docs.md`, plus targeted exploration of the Trellis repos.

## Key evidence per decision

### ADR-001 (isolate boundary)
- Cocoa requires AppKit on the main thread; Dart-event-loop-as-main-thread fails: dart-lang/sdk #38315, #52106.
- `webview_step()` (external event loop) proposed but unimplemented: webview/webview discussion #1254.
- Closures with arbitrary captured app state are not reliably sendable across isolates; top-level functions are.
- Hot reload: dev mode runs JIT (`dart run`); an isolate blocked in FFI is in native thread state (≈ at-safepoint), so VM-service `reloadSources` is expected to work — flagged for dev-loop spike. Guaranteed fallback: respawn the server isolate from the same entrypoint (htmx 4 SSE auto-reconnects).

### ADR-002 (native layer & distribution)
- webview C lib: ~10-function C API, desktop-only (macOS/Windows/Linux), no iOS roadmap (discussion #1170 unanswered since 2022). Compiles to a 1–3 MB dylib; pub.dev size limits fine.
- `native_toolchain_c`/build hooks: experimental (labs.dart.dev) — excluded by user constraint for v0.1.
- `package:objective_c` (9.4.x): supports macOS+iOS, but its native support lib is delivered via the experimental hooks mechanism in standalone Dart; no shipped pure-Dart NSApplication+WKWebView precedent (only the `ffi_objc_main_thread` PoC; DarwinKit is the Go analog).
- Swift-host-on-macOS (Option E): forces the unproven embedded-Dart-runtime path (gen_snapshot + static dart_precompiled_runtime from SDK source — no official support, the iOS spike's subject) onto the platform that has a supported path (`dart compile exe`); kills the JIT dev loop and hot reload; requires Xcode for macOS dev.
- Gatekeeper: all dylibs must be signed; ad-hoc OK for dev, Developer ID + notarization for distribution. Dev-mode dlopen from pub cache is the most likely first-run failure → validation gate.

### ADR-003 (assets & templates)
- Trellis `TemplateLoader` API (verified in trellis-public): `load()` async + optional `loadSync()`; built-ins FileSystemLoader (devMode file-watch + `changes` stream), MapLoader, AssetLoader, CompositeLoader; custom loaders are a public, documented extension point (ThemeAwareLoader precedent).
- **`AssetLoader` is JIT-only** ("Does not work in AOT binaries", trellis-public `docs/guides/framework-integration.md`) — runtime package-URI resolution provably cannot serve AOT production → build-time copying + location abstraction is forced under any strategy.
- Trellis engine caches parsed DOM keyed by source, LRU, auto-clears on devMode file changes; `trellis_shelf` accepts any pre-configured engine (loader-agnostic).
- `dart compile exe` does not embed filesystem assets; `.app` assets live in `Contents/Resources/`.

### ADR-004 (transport seam)
- Shelf `Handler` = `FutureOr<Response> Function(Request)` — transport-agnostic by type; `shelf_io` is one adapter; Requests are constructible in-process.
- iOS: WKWebView forbids http(s) scheme handlers → custom scheme (Tauri v2 `tauri://localhost`, Capacitor `capacitor://localhost`); localhost sockets die on backgrounding; ATS exception needed for http://localhost.
- htmx 4 SSE is fetch/ReadableStream-based (four.htmx.org/extensions/hx-sse) — not EventSource — so SSE-over-custom-scheme is plausible via incremental `WKURLSchemeTask.didReceive`; wry needed async handler support (wry#420). Spike-gated.
- `trellis_shelf` middleware (CSRF double-submit HMAC-SHA256, security headers) is Shelf-native — custom transport types would forfeit it.

## Cross-decision coherence

ADR-001 + 004: the entrypoint constructs the Handler inside the server isolate — nothing crosses isolate boundaries. ADR-003 + 004: the resolver feeds the static handler and `tauriel build` enumeration, transport-blind. ADR-002 is isolated to the macOS shell; iOS gets its own thin Swift host (spike-gated), sharing only the Handler and entrypoint.
