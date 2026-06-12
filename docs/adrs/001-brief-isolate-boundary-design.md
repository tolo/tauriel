# ADR Brief: Isolate Boundary Design for Shelf Handlers

**Status**: Pending analysis
**Context**: Tauriel v0.1 PRD (`docs/specs/tauriel-v0.1/prd.md`), F01/F05
**Priority**: Critical — blocks API design and implementation of `tauriel_core` + `tauriel_ffi`

## Problem

Tauriel's architecture requires surrendering the main OS thread to Cocoa (`webview_run()` blocks forever). The Shelf HTTP server must run in a background isolate. But **Dart closures cannot cross isolate boundaries** — you can't pass a function reference from one isolate to another.

This creates a fundamental tension: the developer-facing API registers command handlers as Dart closures (`app.command('name', (ctx) => ...)`) on the main isolate, but those handlers must execute inside the background isolate where Shelf runs.

From research doc `05-pure-ffi-deep-dive.md`:
> "In real impl, handler is passed via message or reconstructed here" — the code sketch acknowledges this is unsolved.

## Constraints

- `webview_run()` must be called on the main OS thread (Cocoa requirement)
- Shelf server must run in a separate isolate (main thread is blocked)
- Dart closures, function references, and objects with methods are NOT sendable across isolates
- `SendPort`/`ReceivePort` can only transfer primitive types, `SendPort`s, and `TransferableTypedData`
- Developer API should remain simple: `app.command('name', handler)`
- SSE `emit()` must work from both the handler context (background isolate) and potentially from the main isolate

## Options to Analyze

### Option A: All app logic in background isolate

Run `TaurielApp` setup entirely inside the background isolate. Main isolate only does: parse config → spawn background isolate with config → call `webview_run()`.

```dart
// Developer's main.dart
void main() async {
  await TaurielApp.run(
    config: AppConfig(title: 'My App', width: 1200, height: 800),
    setup: setupApp,  // top-level function (sendable)
  );
}

// Must be a top-level or static function (not a closure)
void setupApp(TaurielApp app) {
  app.command('greet', (ctx) async {
    return HtmlResponse('<p>Hello!</p>');
  });
  app.page('/home', (ctx) async => HtmlResponse(homePage()));
}
```

**Key trade-off**: `setup` must be a top-level/static function (sendable across isolates). Closures that capture local state won't work. This constrains the API shape.

### Option B: Message-passing proxy pattern

Main isolate holds a `TaurielApp` proxy that serializes registrations and sends them to the background isolate via `SendPort`. Background isolate reconstructs the router from serialized route definitions.

```dart
void main() async {
  final app = TaurielApp(config: AppConfig(...));

  // These serialize route metadata, not closures
  app.command('greet', GreetCommand());  // Command must be a serializable class
  app.page('/home', HomePageHandler());

  await app.run();  // sends registrations to background isolate, then webview_run()
}

// Commands as classes instead of closures
class GreetCommand implements Command {
  @override
  Future<Response> handle(CommandContext ctx) async {
    return HtmlResponse('<p>Hello!</p>');
  }
}
```

**Key trade-off**: Replaces simple closures with class-based commands. More boilerplate, but explicit and serializable. Similar to how Tauri's command system works (annotated functions, not closures).

### Option C: Single-isolate with native thread management

Don't use Dart isolates at all. Run Shelf on the main isolate thread, and manage the Cocoa event loop via `webview_dispatch()` callbacks or a native helper that runs the event loop on a separate OS thread.

```dart
void main() async {
  final app = TaurielApp(config: AppConfig(...));
  app.command('greet', (ctx) async => HtmlResponse('<p>Hello!</p>'));

  // Internally: start Shelf on main isolate, run webview on a native thread
  await app.run();
}
```

**Key trade-off**: Simplest developer API (plain closures work). But goes against Cocoa's main-thread requirement — may require a native helper to run NSApplication on a background thread or use `webview_dispatch()` to marshal all webview calls. Research indicates this is fragile and may crash.

### Option D: Isolate.run with entrypoint function + config message

Hybrid of A and B. Background isolate receives a top-level entrypoint function + serialized config. The entrypoint function constructs the full app (routes, handlers) inside the background isolate. Main isolate only manages webview lifecycle.

```dart
void main() async {
  // Start background isolate with top-level function
  final port = await startServer(appSetup, AppConfig(...));

  // Main thread: just webview
  runWebview(port, AppConfig(...));
}

// Top-level function — runs entirely in background isolate
void appSetup(TaurielApp app) {
  app.command('greet', (ctx) async => HtmlResponse('<p>Hello!</p>'));
}
```

**Key trade-off**: Similar to Option A but with clearer separation. The `appSetup` function must be top-level. Closures work inside `appSetup` (they're local to the background isolate). `emit()` from handlers is straightforward (same isolate as Shelf). The main limitation: no runtime command registration after startup.

## Evaluation Criteria

1. **Developer API simplicity** — How natural does `app.command('name', handler)` feel?
2. **Closure support** — Can developers use closures/lambdas or must they use classes?
3. **State sharing** — Can handlers access shared app state (DB connections, caches)?
4. **SSE emit from handlers** — Can `app.emit()` work from within a command handler?
5. **Runtime extensibility** — Can commands be added after app startup?
6. **Implementation complexity** — How much framework code is needed?
7. **Debugging experience** — Are errors clear when something goes wrong?
8. **Alignment with Dart idioms** — Does it feel like natural Dart code?

## References

- Research: `docs/research/05-pure-ffi-deep-dive.md` §4 (Main Thread / Event Loop)
- Research: `docs/research/04-tauriel-research.md` §5 (Package Architecture, Core API Design)
- Dart isolate docs: https://dart.dev/language/isolates
- `Isolate.run()` and `Isolate.spawn()` API differences
- Tauri command system (annotated Rust functions): https://v2.tauri.app/develop/calling-rust/
