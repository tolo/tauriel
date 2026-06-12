# ADR-001: Isolate Boundary Design — App Constructed in the Server Isolate

**Status**: Proposed (2026-06-12)
**Supersedes brief**: `001-brief-isolate-boundary-design.md` (Pending analysis → resolved)

## Context

`webview_run()` owns the main OS thread (Cocoa event loop), so the Shelf server runs in a background isolate. Developer-registered command handlers are closures that capture app state (Trellis engine, EventBus, DB handles) which is **not reliably sendable** across isolates (closures with fully-sendable captures can cross since Dart 2.15, but arbitrary app state cannot be guaranteed sendable). The developer API must stay simple: `app.command('name', handler)`.

Weighted criteria (user-confirmed): iOS-readiness 25%, DX 25%, reliability 20%, time-to-MVP 15%, maintainability 15%. New MVP requirement surfaced during analysis: **dev-mode hot reload**.

## Decision

**Option D — top-level entrypoint; the entire app lives in the server isolate.**

`main()` spawns the background isolate, passing one top-level (or static) setup function plus a sendable `AppConfig`. Routes, handlers, Trellis engine, and EventBus are all constructed *inside* the server isolate. The main isolate performs the port handshake, then surrenders the main thread to `webview_run()`.

```dart
void main() async {
  await Tauriel.run(config: AppConfig(title: 'My App'), setup: appSetup);
}

// Top-level — runs entirely inside the server isolate; closures work freely here
void appSetup(TaurielApp app) {
  app.command('greet', (ctx) async => HtmlResponse('<p>Hello!</p>'));
}
```

## Consequences

**Positive**
- Closures work normally inside `appSetup` — the promised DX shape is preserved.
- `app.emit()` works from handlers (same isolate as the SSE EventBus).
- Nothing ever crosses the isolate boundary except `AppConfig` and the port handshake.
- iOS-symmetric: an embedded Dart runtime invokes the same entrypoint (see ADR-004).
- **Enables hot reload** (MVP requirement): the app is reconstructable by design —
  1. Templates/CSS: instant via Trellis `FileSystemLoader(devMode: true)` + `trellis_dev` SSE browser reload.
  2. Dart fast path: dev mode runs from source under JIT; CLI triggers VM-service `reloadSources` (an isolate blocked in an FFI call sits in native thread state ≈ at-safepoint; new requests hit reloaded code). *Validate in the dev-loop spike.*
  3. Dart guaranteed fallback: kill + respawn the server isolate with the same entrypoint behind the same port — webview unaffected, htmx 4 SSE auto-reconnects.

**Negative**
- `setup` must be a top-level or static function (cannot capture `main()` locals).
- No runtime command registration after startup (accepted for v0.1).
- All startup logic must complete before `webview_run()` is called.

## Alternatives Considered

| Option | Score | Rejection |
|---|---|---|
| A — all logic in background isolate via sendable setup fn | 4.45 | Same family as D; less clean lifecycle separation |
| B — message-passing proxy, serializable command classes | 3.20 | Class-per-command boilerplate breaks the `app.command(closure)` DX promise |
| C — single isolate + native thread for event loop | 2.80 | AppKit off-main-thread crashes (dart-lang/sdk #38315, #52106); `webview_step()` unimplemented (webview/webview #1254) |

## Implementation Notes

- Spawn protocol: `Isolate.spawn(_serverMain, _Bootstrap(setup, config, replyPort))`; server isolate replies with bound port; main isolate then navigates webview.
- Dev mode (`tauriel run`): run from source (JIT) with VM service enabled; file watcher → `reloadSources` → SSE browser refresh; isolate hot restart as fallback. Production (`tauriel build`): AOT — hot reload is dev-only by nature.
- Risk: VM-service reload behavior with a blocked main isolate is *probable but unverified* → covered by the dev-loop spike; the isolate-restart fallback removes schedule risk.

## Project Compliance

Aligns with the Never-rules: server in background isolate; main thread owned by `webview_run()`.

## References

- Trade-off artifacts: `docs/research/tauriel-v0.1-adrs/` (research, matrix, recommendation)
- `docs/research/05-pure-ffi-deep-dive.md` §4; `docs/research/07-mvp-reboot-research.md`
- https://github.com/dart-lang/sdk/issues/38315 · https://github.com/dart-lang/sdk/issues/52106 · https://github.com/webview/webview/discussions/1254
