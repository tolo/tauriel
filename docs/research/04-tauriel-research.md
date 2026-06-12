# Tauriel: Dart Port of Tauri — Research Report

## 1. Tauri Architecture Analysis

### Core Design
Tauri = AOT-compiled Rust binary + OS-native webview (no bundled browser). Result: tiny apps (~3-6 MB vs Electron's ~80 MB+). Dart makes this even more natural — AOT-compiled, no GC pause issues, fast startup.

### Key Layers
```
┌─────────────────────────────────┐
│  Frontend: HTML/CSS/JS          │  (in webview, any framework)
│  HTMX / Web Components          │
├─────────────────────────────────┤
│  IPC Bridge                     │  JS ↔ Native callbacks
│  invoke() / emit() / listen()   │
├─────────────────────────────────┤
│  Backend: Rust (Tauri Core)     │  Commands, plugins, events
│  WRY (webview lib) + TAO (win)  │
├─────────────────────────────────┤
│  OS Webview                     │
│  WKWebView / WebView2 / WebKit  │
└─────────────────────────────────┘
```

### Essential Tauri Pieces to Port
1. **Webview embedding** — open an OS webview window, navigate to URL or load HTML
2. **IPC bridge** — bidirectional JS↔backend: `invoke()` (RPC) + `emit/listen` (events)
3. **Command system** — register named Dart functions callable from JS
4. **App lifecycle** — create window, run event loop, handle close/focus events
5. **Bundling** — package AOT binary + webview runtime + assets into distributable
6. **Plugin system** — optional; defer to v0.2+

### Key Simplification for Tauriel
Tauri's IPC complexity exists because Rust is not a web runtime. Dart is much closer — Dart Shelf can serve HTTP natively. **Tauriel's IPC is just localhost HTTP + SSE**, not a custom JS↔native bridge. This is the key architectural insight.


## 2. Dart Webview Libraries

### Option Matrix

| Library | Requires Flutter | Platforms | Webview Backend | Status |
|---|---|---|---|---|
| `webview_flutter` | YES | Android, iOS, macOS | WKWebView, Android WebView | Stable, no Linux/Win desktop |
| `webview_cef` | YES (desktop) | Win, macOS, Linux | CEF (Chromium) | Unstable API |
| `desktop_webview_window` | YES | Win, macOS, Linux | WebView2/WKWebView/GTK | Active |
| `flutter_inappwebview` | YES | Android, iOS, macOS, Win | Platform-native | Well-maintained |
| **`webview` C lib + FFI** | **NO** | **Win, macOS, Linux** | **WebView2/WKWebView/GTK** | **Viable for pure Dart** |
| Go-style bindings pattern | NO | Win, macOS, Linux | webview C lib | Must build |

### Recommended Approach: `webview` C lib + FFI (macOS-first, v0.1)

Use the `webview` C library (https://github.com/webview/webview) via Dart FFI. Key findings from deep-dive research:
- Tiny 10-function C API — trivially bindable via `ffigen` (~220 lines Dart + build script)
- `package:objective_c` v9.3.0 migrated to native assets — works in pure Dart CLI apps (no Flutter needed)
- ObjC shim (~80 lines) for menu bar — compiled to `.dylib`, avoids full AppKit ffigen bindings
- Total: ~400 lines Dart + ~80 lines ObjC for solid macOS implementation
- Cross-platform: same C lib works on Windows (WebView2) and Linux (webkit2gtk); platform-specific menu bar shims needed

**Trade-off**: More upfront effort than Flutter shell (~3-4 weeks vs 1-2 days), but aligns with Tauriel's core philosophy of zero-Flutter. If Tauriel's whole point is to be non-Flutter, don't build it on Flutter.

**Fallback**: Flutter shell remains viable as quick cross-platform option (see Section 7).

### `webview` C lib details

```
webview C lib → compile to .dylib/.dll/.so → Dart FFI bindings (ffigen)
```

**C API surface** (small and clean):
```c
webview_t webview_create(int debug, void *window);
webview_error_t webview_navigate(webview_t w, const char *url);
webview_error_t webview_bind(webview_t w, const char *name,
    void (*fn)(const char *id, const char *req, void *arg), void *arg);
webview_error_t webview_eval(webview_t w, const char *js);
webview_error_t webview_dispatch(webview_t w,
    void (*fn)(webview_t w, void *arg), void *arg);
webview_error_t webview_run(webview_t w);
webview_error_t webview_destroy(webview_t w);
webview_error_t webview_set_title(webview_t w, const char *title);
webview_error_t webview_set_size(webview_t w, int width, int height,
    webview_hint_t hints);
```

Dart FFI can load `.dylib`/`.dll`/`.so` via `DynamicLibrary.open()` — works in pure Dart CLI apps (no Flutter needed). The `ffigen` package generates Dart bindings from C headers automatically.

**Complexity**: Must distribute pre-compiled native library per platform. The `native_assets_cli` package (experimental) is the future solution for this; for now, use bundled binaries.

### Flutter as Shell (Fallback / Quick Cross-Platform)

Use Flutter purely as a native window + webview provider (not as the UI framework). Gives immediate cross-platform support with `flutter_inappwebview` or `webview_cef`. Binary is larger (~20MB vs ~5MB) and requires Flutter SDK to build, but works in 1-2 days. Viable as a fallback if FFI timeline is unacceptable, or for quick cross-platform (Windows/Linux) before platform-specific FFI shims are ready.


## 3. IPC Bridge Design

### Tauriel vs Tauri: Fundamentally Different IPC Model

Tauri needs a custom JS↔Rust IPC because Rust has no HTTP server. **Dart has Shelf — it IS an HTTP server.** This changes everything.

### Tauriel IPC: Localhost HTTP + SSE (HTMX-native)

```
┌──────────────────────────────────────────────────────┐
│ WebView (localhost:PORT)                              │
│                                                       │
│  HTMX: hx-post="/command/doThing"                    │
│  SSE:  sse-connect="/events"                          │
│  WS:   (optional, shelf_web_socket)                   │
└───────────────┬───────────────────────────────────────┘
                │ HTTP (loopback)
┌───────────────▼───────────────────────────────────────┐
│ Dart Shelf (embedded in app binary)                   │
│  Routes → Command handlers (Dart functions)           │
│  SSE stream → push events to webview                  │
│  Static files → serve HTML/CSS/JS assets              │
└──────────────────────────────────────────────────────┘
```

**No custom JS bridge needed.** HTMX handles all UI interactions via standard HTTP. SSE handles server→client push. This is the 80/20 win.

### Command System (Tauri's `invoke` equivalent)

```dart
// Developer registers commands:
app.command('greet', (CommandContext ctx) async {
  final name = ctx.params['name'] as String;
  return {'message': 'Hello, $name!'};
});

// Shelf router auto-generates: POST /command/greet
// HTMX calls: hx-post="/command/greet" hx-vals='{"name": "World"}'
// Returns HTML fragment (HTMX style) or JSON
```

### Event System (Tauri's `emit/listen` equivalent)

```dart
// Backend emits events:
app.emit('status-update', {'state': 'processing'});

// Frontend listens via SSE:
// <div hx-ext="sse" sse-connect="/events">
//   <div sse-swap="status-update">Loading...</div>
// </div>
```

### When to Use WebSocket vs SSE vs HTTP

| Use case | Mechanism |
|---|---|
| User action → backend response | HTMX `hx-post`/`hx-get` (HTTP) |
| Backend → UI push (one-way) | SSE (`/events` endpoint) |
| Full duplex (realtime, games) | WebSocket (optional, defer) |
| File uploads | HTMX `hx-encoding="multipart/form-data"` |

SSE is sufficient for 95% of desktop app use cases. WebSocket can be added as optional plugin.


## 4. Component Library Selection

### Requirements
- Web standards (Custom Elements / Web Components)
- No npm build step — CDN or local file distribution
- Works with HTMX (no framework coupling)
- Good default styling (accessible, modern)
- MIT/permissive license

### Candidates

| Library | Components | Framework-free | CDN | HTMX compat | License | Notes |
|---|---|---|---|---|---|---|
| **Shoelace 2.x** | 60+ | YES | YES | Excellent | MIT | Now "Web Awesome", still usable |
| **Web Awesome** | 60+ | YES | YES | Excellent | Freemium | Shoelace successor, open-source core |
| Fluent Web Components | 40+ | YES | YES | Good | MIT | Microsoft, heavy, very Windows-y |
| Spectrum Web Components | 50+ | YES | NO (npm) | Good | Apache 2.0 | Adobe, complex, npm-only setup |
| FAST Elements | 40+ | YES | YES | Good | MIT | Microsoft, foundational, low-level |
| Lit + Material Web | 30+ | YES | YES | Good | Apache 2.0 | Google, requires ES modules setup |

### Recommendation: Shoelace 2.x (stable) with path to Web Awesome

**Shoelace** is the best fit:
- 60+ components covering all common desktop app patterns
- Pure web components (no React/Vue coupling)
- Works perfectly with HTMX — no JS event conflicts
- MIT license, CDN-available, vendorable locally
- Well-documented, mature API
- Shoelace 2.x is still actively usable even after the Web Awesome transition

**Strategy**: Vendor Shoelace 2.x locally (no CDN dependency). Provide upgrade path to Web Awesome when its open-source core stabilizes. Allow overriding the component library via config.

### HTMX + Shoelace Integration Notes
- Shoelace uses `sl-*` events (e.g. `sl-change`, `sl-select`) — HTMX `hx-trigger` handles these natively
- HTMX form processing works with Shoelace form controls if using `<sl-input name="x">` inside `<form>`
- Need small shim for non-standard form elements (Shoelace provides this via `<sl-form>`)


## 5. Package Architecture

### Proposed Dart Pub Workspace

```
tauriel/
├── packages/
│   ├── tauriel_core/          # Core framework (no webview dep)
│   │   ├── lib/
│   │   │   ├── src/
│   │   │   │   ├── app.dart           # TaurielApp, config, lifecycle
│   │   │   │   ├── command.dart       # Command registry, CommandContext
│   │   │   │   ├── event_bus.dart     # Emit/listen, SSE stream
│   │   │   │   ├── router.dart        # Shelf router + auto command routes
│   │   │   │   ├── asset_server.dart  # Static file serving (HTML/CSS/JS)
│   │   │   │   ├── config.dart        # AppConfig (title, size, port, etc.)
│   │   │   │   └── template.dart      # Re-export or thin wrapper
│   │   │   └── tauriel_core.dart
│   │   └── pubspec.yaml               # deps: shelf, shelf_router, shelf_web_socket
│   │
│   ├── tauriel_ffi/           # Pure Dart FFI shell (v0.1, macOS-first)
│   │   ├── lib/src/
│   │   │   ├── ffi_shell.dart          # Main thread → webview_run(), Shelf in isolate
│   │   │   ├── webview.g.dart          # ffigen-generated C bindings
│   │   │   └── menubar.g.dart          # ffigen-generated ObjC shim bindings
│   │   ├── src/
│   │   │   ├── menubar_shim.m          # ObjC shim (~80 lines) → libmenubar.dylib
│   │   │   └── webview.h               # vendored webview C header
│   │   ├── hook/build.dart             # Compiles webview + shim via native_toolchain_c
│   │   └── pubspec.yaml               # deps: tauriel_core, ffi, ffigen
│   │
│   ├── tauriel_flutter/       # Flutter webview shell (optional/deferred)
│   │   ├── lib/src/
│   │   │   ├── flutter_shell.dart
│   │   │   └── webview_adapter.dart
│   │   └── pubspec.yaml               # deps: tauriel_core, flutter, flutter_inappwebview
│   │
│   └── tauriel_components/    # Vendored Shoelace + HTMX + helpers
│       ├── assets/
│       │   ├── htmx.min.js
│       │   ├── shoelace/       # Shoelace CDN bundle (vendored)
│       │   └── tauriel.css     # Base CSS (Catppuccin? or neutral)
│       └── lib/
│           └── src/
│               └── asset_bundle.dart  # Provides asset paths
│
├── apps/
│   └── tauriel_cli/           # `tauriel create`, `tauriel run`, `tauriel build`
│       └── pubspec.yaml       # deps: tauriel_core, tauriel_flutter (or ffi)
│
└── templates/
    └── default/               # Starter app template
        ├── lib/main.dart
        ├── web/index.html
        └── pubspec.yaml
```

### Core API Design

```dart
// lib/main.dart (developer's app)
import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart'; // or tauriel_flutter

void main() async {
  final app = TaurielApp(
    config: AppConfig(
      title: 'My App',
      width: 1200,
      height: 800,
      initialPage: '/home',
    ),
    shell: FfiShell(), // or FlutterShell()
  );

  // Register commands (called from HTMX via POST /command/<name>)
  app.command('greet', (ctx) async {
    return HtmlResponse('<p>Hello, ${ctx.param('name')}!</p>');
  });

  // Register pages (served as full HTML or fragments)
  app.page('/home', (ctx) async {
    return HtmlResponse(homePage());
  });

  // Register middleware
  app.use(loggingMiddleware());

  await app.run();
}
```

```dart
// TaurielApp interface
abstract class TaurielApp {
  void command(String name, CommandHandler handler);
  void page(String path, PageHandler handler);
  void get(String path, Handler handler);
  void post(String path, Handler handler);
  void use(Middleware middleware);
  void emit(String event, Map<String, dynamic> data);
  Stream<AppEvent> get events;
  AppConfig get config;
  Future<void> run();
  Future<void> close();
}

// CommandContext
class CommandContext {
  final Request request;
  String param(String name) => request.params[name] ?? '';
  Future<Map<String, dynamic>> json() async => ...;
  Future<String> body() async => ...;
}

// Response types
HtmlResponse(String html, {int status = 200});
JsonResponse(Map<String, dynamic> data, {int status = 200});
RedirectResponse(String url);
```

### SSE Event Bus

```dart
// Built-in SSE endpoint at GET /events
// Developer emits events from anywhere:
app.emit('notification', {'message': 'File saved!', 'type': 'success'});

// HTML side:
// <div hx-ext="sse" sse-connect="/events" id="event-root">
//   <div sse-swap="notification" hx-target="#notifications"></div>
// </div>
```


## 6. Bundling & Distribution

### Dart AOT Binary

```bash
dart compile exe lib/main.dart -o dist/myapp
```

Produces a ~5-15MB self-contained binary (includes Dart runtime). No external Dart SDK needed at runtime.

### Platform-Specific Distribution

#### macOS (.app bundle)
```
MyApp.app/
├── Contents/
│   ├── MacOS/
│   │   └── myapp          # AOT compiled Dart binary
│   ├── Resources/
│   │   └── web/           # HTML/CSS/JS assets (if embedded)
│   └── Info.plist
```
- No webview runtime to bundle — WKWebView is built into macOS
- Sign with `codesign`, notarize for distribution outside App Store
- Create `.dmg` with `create-dmg` or `hdiutil`

#### Windows
```
MyApp/
├── myapp.exe              # AOT compiled Dart binary
├── WebView2Loader.dll     # WebView2 bootstrapper (may be needed)
└── web/                   # Assets
```
- WebView2 Runtime is pre-installed on Windows 10/11 (via Edge)
- For older Windows: bundle Evergreen bootstrapper
- Package as NSIS installer or MSIX

#### Linux
```
myapp.AppDir/
├── AppRun
├── myapp                  # Binary
├── myapp.desktop
└── usr/lib/               # Any .so deps
```
- WebKitGTK must be installed (standard on GNOME systems)
- Package as AppImage or Flatpak

### Build CLI (`tauriel build`)
```
tauriel build --target macos  → .app + .dmg
tauriel build --target windows → .exe + installer
tauriel build --target linux  → AppImage
```

The CLI orchestrates: `dart compile exe` + asset copy + platform packaging.

### Asset Strategy (Two options)

**Option A — Embedded assets** (recommended for v0.1):
Dart can embed files as string constants. Templates + CSS + JS are embedded in the binary at compile time. No separate `web/` directory needed.

```dart
// Generated or manual:
const String _indexHtml = '''<!DOCTYPE html>...''';
const String _htmxJs = r'''(function(){...})()''';
```

**Option B — Filesystem assets**:
App binary reads `web/` directory at runtime. Simpler development (hot reload), but requires bundling the directory with the binary.

**Hybrid**: Embed core framework assets (HTMX, Shoelace, tauriel.css); serve app-specific HTML from filesystem during development, embedded in production.


## 7. Flutter vs Standalone

### Option A: Pure Dart FFI (Recommended for v0.1, macOS-first)

```
Main thread: Dart main() → spawn Shelf isolate → call webview_run() → Cocoa owns main thread
Background isolate: Shelf server on 127.0.0.1:PORT
WebView: loads localhost:PORT — zero changes to server code
```

**Pros**:
- True zero-Flutter, zero-npm — aligns with Tauriel's raison d'etre
- Smallest binary size (~5MB AOT)
- Fastest startup
- Aligns with DartClaw philosophy ("minimal attack surface", "no intermediate runtime")
- Architecture is proven: [DarwinKit](https://github.com/progrium/darwinkit) (Go) and [ffi_objc_main_thread](https://github.com/renancaraujo/ffi_objc_main_thread) (Dart PoC) demonstrate the pattern
- `webview` C lib has tiny API (~10 functions) — trivially bindable
- `package:objective_c` v9.3.0 works in pure Dart CLI apps (no Flutter needed)

**Cons**:
- Must maintain C library builds per platform
- Main-thread integration requires care (see [dart-lang/sdk#38315](https://github.com/dart-lang/sdk/issues/38315))
- `native_assets_cli` still experimental
- macOS-only initially; Windows/Linux need separate menu bar shims
- ~3-4 weeks vs 1-2 days for Flutter shell

### Option B: Flutter as Transparent Shell (Fallback)

```
Developer writes:  Dart Shelf routes + HTMX HTML templates
Flutter provides:  Native window + WebView widget (invisible to devs)
User sees:         Native desktop window with web UI
```

**Pros**:
- Immediate cross-platform: macOS + Windows + Linux + iOS + Android
- No FFI complexity, no native build toolchain
- `flutter_inappwebview` is mature and well-maintained
- 1-2 days to working prototype

**Cons**:
- Flutter SDK required to build (not just run)
- Binary size larger (~20MB vs ~5MB for pure AOT)
- Flutter app startup overhead (~200ms)
- Ideologically contradicts Tauriel's core premise ("we use Flutter but hide it")

### Recommendation

**v0.1**: Pure FFI (macOS-first). The `webview` C lib + ObjC shim approach is feasible (~400 lines Dart + ~80 lines ObjC). If Tauriel's whole point is a non-Flutter desktop framework, building it on Flutter undermines the pitch. The effort (~3-4 weeks) is justified for a correct foundation.

**Fallback**: Flutter shell if FFI timeline slips or quick cross-platform is needed before platform-specific shims are ready. Same `tauriel_core` API — just swap the shell.

**v0.2+**: Add Windows (WebView2) and Linux (webkit2gtk) FFI shells. Same `webview` C lib, platform-specific menu bar shims.

The `TaurielApp` + `Shell` abstraction ensures the switch requires zero changes to developer code.


## 8. v0.1 Scope (MVP)

### In Scope

**Core (tauriel_core)**:
- [x] `TaurielApp` class with command/page registration
- [x] Embedded Dart Shelf HTTP server (random or fixed port)
- [x] Auto-generated `/command/<name>` POST routes
- [x] SSE endpoint at `/events` with `emit()` API
- [x] Static asset serving (HTML/CSS/JS)
- [x] `AppConfig` (title, width, height, port, debug mode)
- [x] Hot reload in dev mode (watch + re-serve, don't restart webview)

**Shell (tauriel_ffi, macOS)**:
- [x] `webview` C lib compiled to `libwebview.dylib` (build hook or pre-built)
- [x] ffigen-generated Dart bindings for webview C API
- [x] Shelf server in background isolate on `127.0.0.1:PORT`
- [x] Main thread surrendered to Cocoa via `webview_run()`
- [x] Navigate to `http://localhost:PORT/` on startup
- [x] Window title + size from `AppConfig`
- [x] ObjC shim (`libmenubar.dylib`, ~80 lines) for macOS menu bar
- [x] Menu bar callbacks via `NativeCallable` + `webview_dispatch()`

**Components (tauriel_components)**:
- [x] Vendored HTMX 2.x
- [x] Vendored Shoelace 2.x (CSS/JS bundles)
- [x] Base CSS (CSS variables, dark/light theme tokens)
- [x] `tauriel.js` shim (minimal: Shoelace form integration fix)

**CLI (tauriel_cli)**:
- [x] `tauriel create <name>` — scaffold from template
- [x] `tauriel run` — `dart run` with native assets + hot reload
- [x] `tauriel build --target <platform>` — compile + package

**Template**:
- [x] `index.html` with HTMX + Shoelace loaded
- [x] Example command handler
- [x] Example SSE event display

### Deferred (v0.2+)

- Flutter shell (`tauriel_flutter`) — optional, for quick cross-platform or mobile
- Windows FFI shell (WebView2 + NOTIFYICONDATA shim)
- Linux FFI shell (webkit2gtk + libayatana shim)
- Mobile (iOS/Android) platform
- Plugin system (file system, notifications, tray icon)
- Auto-updater
- Multi-window support
- WebSocket bidirectional (beyond SSE)
- Custom protocol handler (`tauriel://`)
- Asset bundling at compile time (currently runtime filesystem)
- Dart Thymeleaf templating integration (see Task #2)


## 9. Architecture Diagrams

### Request Flow (HTMX → Command)

```
User clicks button in WebView
        │
        ▼
HTMX: hx-post="/command/save" hx-vals='{"file": "...", "content": "..."}'
        │
        ▼ HTTP POST (loopback)
Shelf Router: POST /command/save
        │
        ▼
CommandRegistry.dispatch('save', CommandContext)
        │
        ▼
Developer's handler: async (ctx) { await File(path).writeAsString(content); }
        │
        ▼
HtmlResponse('<div class="toast">Saved!</div>')
        │
        ▼ HTTP 200 HTML fragment
HTMX swaps fragment into hx-target="#status"
        │
        ▼
User sees "Saved!" notification
```

### Push Event Flow (SSE)

```
Dart backend: app.emit('file-changed', {'path': 'main.dart'})
        │
        ▼
SSE stream: data: {"path":"main.dart"}\n\nevent: file-changed\n\n
        │
        ▼ persistent SSE connection
HTMX SSE: sse-swap="file-changed" updates #file-list element
        │
        ▼
User sees file list updated in real-time (no polling)
```

### Dev vs Production Mode

```
DEVELOPMENT                          PRODUCTION
─────────────────                    ─────────────────
tauriel run                          tauriel build → binary
    │                                    │
    ├── dart run (webview + shelf)       ├── dart compile exe
    ├── dart watch (backend reload)      ├── native assets (dylibs bundled)
    └── shelf serves web/ dir           └── shelf serves embedded assets

WebView ← localhost:PORT             WebView ← localhost:PORT
(dynamic port, printed at start)     (random port, internal only)
```


## 10. Key Risks & Mitigations

| Risk | Mitigation |
|---|---|
| Main-thread Cocoa constraint | Surrender main thread to `webview_run()`, Shelf in background isolate |
| Native build complexity (dylib compilation) | Build hooks via `native_toolchain_c`; pre-built binaries as fallback |
| macOS code signing (Gatekeeper rejects unsigned dylibs) | Ad-hoc signing for dev; Developer ID + notarization for distribution |
| Webview security (localhost attack surface) | Bind only to `127.0.0.1`, add CSRF token for commands |
| Port conflicts | Random ephemeral port (OS-assigned), configurable |
| SSE reconnection on network changes | Built into HTMX SSE extension (exponential backoff) |
| HTMX + Shoelace form compatibility | Include `@shoelace-style/shoelace/dist/utilities/form.js` shim |
| AOT binary cross-compilation | Dart supports cross-compile for Linux; macOS/Windows require native builds |
| FFI timeline slips | Flutter shell (`tauriel_flutter`) as fallback — same API, swap shell |


## 11. Relation to DartClaw

DartClaw already demonstrates the core pattern: Dart Shelf + HTMX + SSE in a desktop-like context. Tauriel is a generalization of this pattern into a reusable SDK:

- DartClaw's `packages/dartclaw_server` → analogous to `tauriel_core`
- DartClaw's HTML templates → would use Tauriel's template system
- DartClaw's CSS design system → would become `tauriel_components` defaults

DartClaw could optionally be refactored to run as a Tauriel app (replacing its Shelf wiring with Tauriel's abstractions), but this is not a requirement.


## 12. Summary & Recommendations

**Architecture**: Dart Shelf + HTMX SSE as IPC (not custom JS bridge). This is the key insight.

**v0.1 Stack (macOS-first)**:
- Shell: `webview` C lib via Dart FFI (`tauriel_ffi`) — no Flutter
- Menu bar: ObjC shim (~80 lines) compiled to `.dylib`
- Backend: Dart Shelf in background isolate with command routes + SSE
- Frontend: HTMX 2.x + Shoelace 2.x (vendored locally)
- Build: `dart compile exe` + native assets (webview dylib + menu bar shim)
- CLI: `tauriel create|run|build`
- Fallback: `tauriel_flutter` available if quick cross-platform needed

**Architecture pattern**:
```
Main thread: Dart main() → spawn Shelf isolate → call webview_run() → Cocoa owns main thread
Background isolate: Shelf server on 127.0.0.1:PORT
WebView: loads localhost:PORT — zero changes to server code
```

**Cross-platform path**: Same `webview` C lib on Windows (WebView2) and Linux (webkit2gtk). Platform-specific menu bar shims (~50-100 lines native code each). Same Dart API across all platforms.

**Key references**: [DarwinKit](https://github.com/progrium/darwinkit) (Go precedent), [ffi_objc_main_thread](https://github.com/renancaraujo/ffi_objc_main_thread) (Dart PoC), [dart-lang/sdk#38315](https://github.com/dart-lang/sdk/issues/38315) (main-thread tracking issue).

**Biggest win**: No npm, no Node, no Electron, no Flutter. ~5MB pure AOT app. Developer writes Dart + HTML. Native desktop UX via OS webview.
