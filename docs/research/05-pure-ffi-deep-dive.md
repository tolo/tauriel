# Pure Dart FFI Deep Dive: macOS Webview + Menu Bar

**Context**: Challenge to prior research recommendation (Flutter as v0.1 shell). Can pure Dart FFI be v0.1?

---

## TL;DR Verdict

**Pure FFI is NOT ready for v0.1.** The blocking problem is unsolved at the ecosystem level. Use Flutter shell for v0.1, pure FFI for v0.2+ once the main-thread integration pattern is established. However, the path is clearer than prior research suggested — there are workable architectural patterns, just not "off the shelf."

---

## 1. `package:objective_c` + `package:ffigen` Current State

### Package Status (as of Feb 2026)
- `package:objective_c`: **v9.3.0**, published by `dart.dev` — first-party, actively maintained
- `package:ffigen`: **v20.1.0**, published by `dart.dev` — actively maintained, major changes in 2024-2025
- **Critical migration (2024)**: `package:objective_c` migrated from Flutter plugin to **native assets** — it now works in standalone Dart CLI apps, not just Flutter

### What ffigen can generate for macOS frameworks
ffigen parses Objective-C headers using LLVM/LibClang and generates Dart FFI wrappers. It can target any Apple framework header:

```dart
// tool/generate_code.dart
final config = FfiGenerator(
  headers: Headers(
    entryPoints: [
      Uri.file('$macSdkPath/System/Library/Frameworks/WebKit.framework/Headers/WKWebView.h'),
      Uri.file('$macSdkPath/System/Library/Frameworks/AppKit.framework/Headers/NSWindow.h'),
      Uri.file('$macSdkPath/System/Library/Frameworks/AppKit.framework/Headers/NSStatusBar.h'),
    ],
  ),
  objectiveC: ObjectiveC(
    interfaces: Interfaces.includeSet({
      'WKWebView', 'NSWindow', 'NSStatusBar', 'NSStatusItem',
      'NSMenu', 'NSMenuItem', 'NSApplication', 'NSRunLoop',
    }),
  ),
  output: Output(dartFile: Uri.file('lib/appkit.g.dart')),
);
```

**Yes — ffigen CAN generate bindings for all of these classes.** The official example uses `AVAudioPlayer`; the same mechanism works for AppKit/WebKit. The generated file includes automatic ARC memory management via `package:objective_c`.

### Memory Management
- `package:objective_c` wraps ObjC objects in Dart wrappers that auto-retain on creation, auto-release on GC
- Common pitfall: use-after-free (ObjC object destroyed before Dart wrapper is GC'd)
- Run with `--enable-asserts` during development — asserts check ObjC object liveness
- For long-lived UI objects (NSWindow, WKWebView), call `.retain()` explicitly or store strong references

### Categories (v16.0+)
ffigen 16+ generates ObjC categories as Dart extension methods rather than inserting into the interface. This changes the import pattern slightly but doesn't affect usability.

### Key Limitation: No C++ headers
ffigen parses C and Objective-C headers only. The `webview` C library header is pure C — compatible. Apple frameworks expose ObjC headers — compatible.

---

## 2. The `webview` C Library (github.com/webview/webview)

### Current State
- Version 0.12.0, actively maintained, C++11 minimum
- Pure C API surface (~10 functions), C++ internals
- Platform support: macOS (WKWebView/Cocoa), Windows (WebView2/WinAPI), Linux (WebKitGTK)
- No system tray — window + webview only

### Full C API

```c
webview_t webview_create(int debug, void *window);
webview_error_t webview_destroy(webview_t w);
webview_error_t webview_run(webview_t w);          // BLOCKS — runs event loop
webview_error_t webview_terminate(webview_t w);
webview_error_t webview_dispatch(webview_t w,
    void (*fn)(webview_t w, void *arg), void *arg); // schedule on webview thread
webview_error_t webview_get_window(webview_t w, ...);
webview_error_t webview_set_title(webview_t w, const char *title);
webview_error_t webview_set_size(webview_t w, int width, int height, webview_hint_t hints);
webview_error_t webview_navigate(webview_t w, const char *url);
webview_error_t webview_set_html(webview_t w, const char *html);
webview_error_t webview_init(webview_t w, const char *js);
webview_error_t webview_eval(webview_t w, const char *js);
webview_error_t webview_bind(webview_t w, const char *name,
    void (*fn)(const char *id, const char *req, void *arg), void *arg);
webview_error_t webview_unbind(webview_t w, const char *name);
webview_error_t webview_return(webview_t w, const char *id, int status, const char *result);
webview_error_t webview_set_icon(webview_t w, ...);    // macOS: app icon in Dock
```

### Compiling for macOS

```bash
# Clone and build as dylib
git clone https://github.com/webview/webview
cd webview
# Simple compile (C API, header-only C++ lib):
clang++ -std=c++11 -dynamiclib -framework WebKit -framework Cocoa \
  -o libwebview.dylib \
  -DWEBVIEW_COCOA \
  core/src/webview.cc  # or link against their cmake output
```

Alternatively use CMake:
```cmake
FetchContent_Declare(webview GIT_REPOSITORY https://github.com/webview/webview GIT_TAG 0.12.0)
FetchContent_MakeAvailable(webview)
# Build as SHARED library
```

### Dart FFI Binding Sketch

```dart
import 'dart:ffi';
import 'package:ffi/ffi.dart';

// ffigen can generate these from webview.h:
typedef WebviewCreate = Pointer Function(Int32 debug, Pointer window);
typedef WebviewRun = Int32 Function(Pointer w);
typedef WebviewNavigate = Int32 Function(Pointer w, Pointer<Utf8> url);
typedef WebviewSetTitle = Int32 Function(Pointer w, Pointer<Utf8> title);
typedef WebviewSetSize = Int32 Function(Pointer w, Int32 width, Int32 height, Int32 hint);

final dylib = DynamicLibrary.open('libwebview.dylib');
final webviewCreate = dylib.lookupFunction<WebviewCreate, ...>('webview_create');
final webviewRun = dylib.lookupFunction<...>('webview_run');
final webviewNavigate = dylib.lookupFunction<...>('webview_navigate');
```

### Does It Support These Features?

| Feature | webview C lib | Notes |
|---|---|---|
| Create window | YES | `webview_create()` |
| Set title/size | YES | `webview_set_title/size()` |
| Navigate to URL | YES | `webview_navigate()` |
| Run event loop | YES | `webview_run()` — **blocks** |
| JS callbacks | YES | `webview_bind()` + `webview_return()` |
| Eval JS | YES | `webview_eval()` |
| System tray / menu bar | **NO** | Not in scope of this library |

### The `webview_run()` Blocking Problem

`webview_run()` enters the native Cocoa/AppKit event loop and **blocks the calling thread indefinitely**. This is the central challenge for Dart integration:

- Option A: Run webview on Dart's main isolate thread → Shelf server can't run (blocked)
- Option B: Run Shelf server in a separate Dart isolate, webview_run() on main → **viable!**
- Option C: Use `webview_step()` (proposed but NOT yet implemented in webview lib) → not available

**Option B is the real answer**: Dart's main isolate calls `webview_run()`, while a spawned isolate runs the Shelf server. Isolates communicate via `SendPort`/`ReceivePort`. Since Shelf server is already the IPC mechanism (webview loads `localhost:PORT`), no direct isolate communication is even needed — the webview just opens a URL.

```dart
void main() async {
  // Start Shelf server in background isolate
  final serverPort = await Isolate.run(() async {
    final server = await shelf_io.serve(handler, '127.0.0.1', 0);
    return server.port;
  });

  // webview_run() blocks here — runs on main thread (required by Cocoa)
  final wv = webviewCreate(0, nullptr);
  webviewSetTitle(wv, 'DartClaw'.toNativeUtf8());
  webviewSetSize(wv, 1200, 800, WEBVIEW_HINT_NONE);
  webviewNavigate(wv, 'http://localhost:$serverPort'.toNativeUtf8());
  webviewRun(wv);  // blocks until window closed
  webviewDestroy(wv);
}
```

**Wait — there's a catch**: `Isolate.run()` returns a Future. The Dart main isolate can't `await` on it AND then call `webviewRun()` synchronously in the same breath without the Dart event loop running first. The sequence works like this:

```dart
void main() async {
  // 1. Start server isolate (non-blocking, server starts in parallel)
  final serverReady = ReceivePort();
  await Isolate.spawn(_serverMain, serverReady.sendPort);
  final port = await serverReady.first as int;  // wait for server port

  // 2. Now webviewRun() — this blocks and never returns until window closed
  //    The Dart event loop is now surrendered to the Cocoa run loop
  _runWebview(port);  // calls webview C lib synchronously, no await
}
```

This architecture **does work** because: the Shelf server isolate runs on its own OS thread (Dart isolates are backed by OS threads), and `webviewRun()` takes over the main OS thread's run loop, which is exactly what Cocoa requires.

---

## 3. macOS Menu Bar — Three Approaches

### 3a. Pure Dart FFI to `NSStatusBar` via `package:objective_c` + `ffigen`

**Architecture**: Generate AppKit bindings with ffigen, call NSStatusBar from Dart.

```dart
// After ffigen generates appkit.g.dart:
import 'appkit.g.dart';

// Inside the Cocoa run loop (after NSApplication.sharedApplication.run()):
final statusBar = NSStatusBar.systemStatusBar;
final statusItem = statusBar.statusItemWithLength_(NSVariableStatusItemLength);
final button = statusItem.button;
button?.title = 'DartClaw'.toNSString();

final menu = NSMenu.alloc.init();
final quitItem = NSMenuItem.alloc
    .initWithTitle_action_keyEquivalent_('Quit', null, 'q'.toNSString());
menu.addItem_(quitItem);
statusItem.menu = menu;
```

**The main thread problem**: NSStatusBar operations MUST run on the main OS thread. In a pure Dart CLI app, `main()` runs on the main thread — but Dart's `async`/`await` event loop is not the same as the Cocoa run loop. You can't call `NSApplication.sharedApplication.run()` (which is `[NSApp run]`) because it blocks the Dart VM.

**The workaround (from `ffi_objc_main_thread` project)**:
A tiny Swift dylib exposes `dispatchToMain(block)` which uses `dispatch_async(dispatch_get_main_queue(), block)`. Dart calls this to marshal AppKit calls to the main queue:

```swift
// DispatchToMain.swift (~10 lines)
import Foundation
@_cdecl("dispatchToMain")
public func dispatchToMain(callback: @escaping @convention(c) () -> Void) {
    DispatchQueue.main.async { callback() }
}
```

But this requires the main thread to be running a CFRunLoop — which means `NSApplication.sharedApplication.run()` must have been called first. This is a chicken-and-egg problem for pure Dart CLI.

**The real solution**: The main isolate calls `[NSApp run]` which blocks. All Dart code that needs to run (Shelf server, etc.) must be in spawned isolates. AppKit operations must be dispatched back to the main thread via `dispatch_async`. The `ffi_objc_main_thread` project on GitHub demonstrates this pattern works.

**Estimated effort**: 300-600 lines of Dart + ~30 lines of Swift/ObjC glue + build script. Significant but not enormous.

### 3b. Tiny Swift/ObjC Companion Process (~50 lines)

**Architecture**: DartClaw Shelf server runs as-is. A tiny separate Swift binary provides only the menu bar icon. Communication via localhost HTTP (call DartClaw's existing Shelf API).

```swift
// MenuBarHelper.swift — ~50 lines
import AppKit

class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem?.button?.title = "🤖"

        let menu = NSMenu()
        menu.addItem(withTitle: "Open DartClaw", action: #selector(openUI), keyEquivalent: "")
        menu.addItem(withTitle: "Quit", action: #selector(quit), keyEquivalent: "q")
        statusItem?.menu = menu
    }

    @objc func openUI() {
        // Read port from DartClaw data dir or well-known location
        NSWorkspace.shared.open(URL(string: "http://localhost:3000")!)
    }

    @objc func quit() {
        NSApp.terminate(self)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
```

Compile once: `swiftc MenuBarHelper.swift -o dartclaw-menubar`. Ship as a companion binary. DartClaw's `dartclaw serve` optionally launches it as a subprocess.

**Pros**: Zero FFI complexity, 50 lines of Swift, works immediately, follows DartClaw's "outpost pattern"
**Cons**: Two binaries to distribute and sign, Swift required to build (available on all Macs), no tight coupling (no real-time status updates without polling)

**For DartClaw specifically**: This is the cleanest near-term option. The outpost pattern is already in the design philosophy.

### 3c. `webview` C lib + NSStatusBar shim

Use `webview` for the window/WKWebView, and a thin ObjC shim compiled as a `.dylib` for NSStatusBar. The shim exposes a C API:

```objc
// menubar_shim.m
#import <AppKit/AppKit.h>

static NSStatusItem *g_statusItem = nil;
typedef void (*MenuCallback)(const char *action);
static MenuCallback g_callback = NULL;

void menubar_create(const char *title, MenuCallback cb) {
    g_callback = cb;
    g_statusItem = [[NSStatusBar systemStatusBar]
        statusItemWithLength:NSVariableStatusItemLength];
    g_statusItem.button.title = [NSString stringWithUTF8String:title];

    NSMenu *menu = [[NSMenu alloc] init];
    NSMenuItem *openItem = [[NSMenuItem alloc]
        initWithTitle:@"Open" action:@selector(handleOpen) keyEquivalent:@""];
    [menu addItem:openItem];
    g_statusItem.menu = menu;
}

// compiled: clang -dynamiclib -framework AppKit menubar_shim.m -o libmenubar.dylib
```

Dart loads `libmenubar.dylib` via `DynamicLibrary.open()` and calls `menubar_create()`. The callback is a C function pointer that ffigen can bind.

**This approach works** but requires: the shim runs on the Cocoa run loop thread (i.e., within `webview_run()`'s event loop, since webview_run starts NSApplication). The `webview_dispatch()` function can be used to schedule calls on the webview's main thread.

---

## 4. Main Thread / Event Loop — The Hard Part

### The Fundamental Problem

macOS requires AppKit operations on the main OS thread. Dart's `main()` function does run on the main thread, but:

1. Dart's `async`/`await` event loop and the Cocoa `NSRunLoop` are different things
2. Calling `[NSApp run]` (or `webview_run()`) blocks Dart's event loop permanently
3. You can't `dispatch_async(dispatch_get_main_queue(), ...)` into a running Dart main isolate — the queue is blocked by Dart's own event loop
4. `dispatch_sync` to the main queue from the main thread = **deadlock**

### Confirmed Evidence

From [dart-lang/sdk issue #38315](https://github.com/dart-lang/sdk/issues/38315): NSWindow creation from a Dart FFI call fails with "NSWindow drag regions should only be invalidated on the Main Thread" even when called from `main()` — because Dart's event loop doesn't properly initialize as an AppKit "main thread".

From [dart-lang/sdk issue #52106](https://github.com/dart-lang/sdk/issues/52106): "functions that I need must execute on main OS thread, but Dart's event loop is blocking it permanently, so I cannot use `dispatch_async(dispatch_get_main_queue())` or `dispatch_sync` (which will cause deadlock)."

### Viable Architecture: "Give the main thread to Cocoa"

The pattern that works:

```
Main OS Thread: Dart main() → spawns isolates → calls webview_run() → surrenders to Cocoa forever
                                                                         ↕ dispatch_async to schedule callbacks
Isolate 1 (OS thread): Shelf server (listens on 127.0.0.1:PORT)
Isolate 2 (OS thread): Background Dart work, file watching, etc.
```

Critical constraint: **Dart code that needs to touch AppKit must be scheduled via `dispatch_async(dispatch_get_main_queue(), ...)` from within the Cocoa run loop** — e.g., inside `webview_dispatch()` callbacks. Dart code that doesn't touch AppKit (Shelf server, JSON processing, etc.) runs fine in isolates on background threads.

### DarwinKit Precedent (Go)

The Go project [DarwinKit](https://github.com/progrium/darwinkit) solved this exact problem for Go. Their `macos.RunApp()` function wraps `runtime.LockOSThread()` (pins the goroutine to the OS thread) then calls `[NSApp run]`. All UI code runs in the delegate callbacks which fire on the main thread from within AppKit's run loop.

Dart's equivalent: pin the main isolate to the main OS thread (Dart isolates are already pinned to one OS thread at a time, but the VM can move them), call `webview_run()` or `[NSApp run]`, and have all AppKit callbacks fire from within the Cocoa run loop.

The `ffi_objc_main_thread` Dart project on GitHub demonstrates dispatching Dart code blocks to the main thread from within an Objective-C context. It uses a compiled Swift dylib that wraps `DispatchQueue.main.async` and accepts a C function pointer callback.

### Dart Isolate Thread Model (Key Facts)

- Each Dart isolate runs on one OS thread at a time
- The VM may (theoretically) move isolates between threads, but in practice the main isolate stays on the main thread
- Spawned isolates via `Isolate.spawn()` get their own OS threads — safe for Shelf HTTP server
- `NativeCallable.isolateLocal()` creates native function pointers that can be called from C and will dispatch into the correct Dart isolate — this is the mechanism for webview JS callbacks back into Dart

---

## 5. Realistic Effort Assessment

### Minimal macOS Webview (no menu bar)

Using `webview` C lib via Dart FFI:

| Task | LOC | Difficulty |
|---|---|---|
| Build `libwebview.dylib` from webview C lib | 0 Dart, build script | Easy |
| Write ffigen config for `webview.h` | ~20 Dart | Easy |
| Generate and use C bindings | ~50 Dart | Easy |
| Spawn Shelf server in isolate | ~30 Dart | Easy |
| Main isolate calls webview_run() | ~30 Dart | Easy |
| Handle webview JS callbacks (NativeCallable) | ~50 Dart | Medium |
| Build hook (native_toolchain_c) | ~40 Dart | Medium |
| **Total** | **~220 Dart** | **Medium** |

This is achievable. The binding is simpler than expected because the webview C API is tiny (~10 functions) and the Shelf/webview interaction is via localhost HTTP — no custom IPC needed.

### Adding macOS Menu Bar (via ObjC shim dylib)

| Task | LOC | Difficulty |
|---|---|---|
| Write `menubar_shim.m` (ObjC, C API) | ~80 ObjC | Medium |
| Build shim to `libmenubar.dylib` | build script | Easy |
| ffigen bindings for shim | ~20 Dart | Easy |
| Dart code to init menu bar | ~40 Dart | Easy |
| Menu callbacks via NativeCallable | ~30 Dart | Medium |
| **Total** | **~170 Dart + 80 ObjC** | **Medium** |

### Adding macOS Menu Bar (via pure AppKit ffigen bindings)

| Task | LOC | Difficulty |
|---|---|---|
| ffigen config for NSStatusBar, NSMenu, NSMenuItem | ~30 Dart | Easy |
| Generate bindings (large generated file, filter carefully) | auto | Medium |
| Wire NSStatusBar creation from main thread | ~80 Dart | Hard |
| Handle callbacks (NSMenuItem actions) | ~60 Dart | Hard |
| Debug ARC memory management issues | unknown | Hard |
| **Total** | **~170+ Dart, much harder to get right** | **Hard** |

**Conclusion**: ObjC shim approach for menu bar is significantly less risky and debugging effort than pure AppKit bindings, while achieving the same result. The shim pattern is analogous to DartClaw's "outpost" philosophy anyway.

### Full v0.1 Pure FFI macOS App (Webview + Menu Bar)

Combined estimate: ~400 lines of Dart + ~80 lines of ObjC shim + build infrastructure. This is feasible but non-trivial due to:
- Build system complexity (compiling C++ webview lib + ObjC shim)
- Main thread integration debugging (one wrong call = crash with no stack trace)
- Code signing requirements for macOS (unsigned dylibs rejected by Gatekeeper)
- Native assets integration still experimental in Dart

**Compared to Flutter shell v0.1**: Flutter shell is ~100 lines of Dart (pubspec + main.dart + shell setup), works in 1-2 days, and is cross-platform from day one. Pure FFI v0.1 is ~500 lines + native build + debugging, takes 2-4 weeks.

---

## 6. Cross-Platform Path

### Does `webview` C lib abstract away the OS?

**Yes — this is its primary value proposition.** Same Dart/C API, different backends:

| Platform | Webview Backend | Required |
|---|---|---|
| macOS | WKWebView (Cocoa) | macOS 10.15+ |
| Windows | WebView2 (Edge/Chromium) | Win 10/11 (pre-installed) or runtime install |
| Linux | WebKitGTK 4.0/4.1/6.0 | Must install via package manager |

The C API is **identical** across platforms. The `.dylib`/`.dll`/`.so` compilation differs, but the Dart FFI code is the same. Dart's `dart:io` can detect the platform and load the appropriate library file.

```dart
// Platform-specific dylib loading:
final lib = switch (Platform.operatingSystem) {
  'macos' => DynamicLibrary.open('libwebview.dylib'),
  'windows' => DynamicLibrary.open('webview.dll'),
  'linux' => DynamicLibrary.open('libwebview.so'),
  _ => throw UnsupportedError('Unsupported platform'),
};
```

### Menu Bar Cross-Platform

The menu bar/system tray is NOT abstracted by the webview C lib. Options per platform:

| Platform | Menu Bar Approach | Complexity |
|---|---|---|
| macOS | ObjC shim (NSStatusBar) or Swift companion | Medium |
| Windows | Win32 NOTIFYICONDATA via C FFI | Medium |
| Linux | AppIndicator or libayatana via C FFI | Medium |

Each platform needs its own native shim (~50-100 lines of native code each). This is what Flutter's `tray_manager` package wraps — but building it from scratch for all 3 platforms is ~400 lines of native code + 3 FFI binding configs.

---

## 7. Shortcuts and Pre-Built Pieces

### What exists that can be leveraged

1. **`package:objective_c` (dart.dev)**: Handles ARC memory management, works in CLI apps (post-2024 native assets migration). Generates ObjC bindings via ffigen. Solid foundation.

2. **`webview` C lib**: Clean, small C API, cross-platform, actively maintained. Perfect FFI target. Ruby and Python already have FFI bindings for it — the Dart binding is straightforward.

3. **`native_toolchain_c` package**: Dart's build hook system can compile C/C++ sources automatically during `dart pub get`. This eliminates the need for users to manually compile `libwebview.dylib`. Still experimental but functional.

4. **`ffi_objc_main_thread` (GitHub)**: Small proof-of-concept showing how to dispatch Dart callbacks to the macOS main thread via a Swift dylib. Directly applicable to menu bar callback handling.

5. **DarwinKit (Go)**: Reference implementation of the exact architecture needed (AppKit bindings, main thread management, webview via webkit bindings). Shows it's feasible with ~40 lines of Go equivalent.

6. **`webview_run()` + isolates**: The architecture of "surrender main thread to Cocoa, run Shelf in background isolate" is clean and works with Dart's concurrency model.

### What does NOT exist (must be built)

1. A Dart package that wraps `webview` C lib — none on pub.dev
2. A Dart package for macOS system tray without Flutter — none on pub.dev
3. A Dart package that initializes NSApplication from a CLI app — none on pub.dev

---

## 8. Specific Gotchas and Risks

### ARC Memory Management
- `package:objective_c` auto-retains/releases, but long-lived UI objects (NSWindow, WKWebView) need explicit retention
- Seg faults from use-after-free are silent without asserts enabled
- Enable asserts in development; production crashes may be hard to diagnose

### Code Signing
- macOS requires all dylibs to be signed (Gatekeeper)
- Self-compiled `libwebview.dylib` and `libmenubar.dylib` must be signed with a developer certificate
- For distribution outside App Store: Developer ID certificate + notarization required
- For personal use: `codesign --sign -` (ad-hoc signing) works locally

### NSRunLoop Integration
- `webview_run()` calls `[NSApp run]` internally (Cocoa backend)
- Once `webview_run()` is called, the Dart main isolate is frozen — no more Dart `await`s on main
- All Dart code that runs after this point must be in spawned isolates
- This means startup logic (server init, config loading) MUST complete before calling `webview_run()`

### NativeCallable Thread Safety
- `NativeCallable.isolateLocal()` creates callbacks that post back to the Dart isolate's event queue
- These are asynchronous — JS `webview_bind` callbacks will not return synchronously
- Use `NativeCallable.listener()` for fire-and-forget; `isolateLocal()` for callbacks that need isolate context
- The webview `webview_return()` must be called eventually to resolve the JS promise

### `webview_step()` — Not Available Yet
- A [proposal exists](https://github.com/webview/webview/discussions/1254) to add `webview_step()` for externally managed event loops
- Currently NOT implemented — do not plan around it
- If implemented, it would allow co-running the Dart event loop and Cocoa event loop on the same thread
- Until then, "main thread to Cocoa" is the only viable model

---

## 9. Revised Feasibility Assessment

### Is pure FFI feasible for v0.1?

**Feasibility: Yes. Readiness for v0.1: No.**

- The architecture is clear: `webview` C lib + Shelf in background isolate + ObjC shim for menu bar
- The building blocks exist: `package:objective_c`, `ffigen`, `native_toolchain_c`
- The main thread problem has a solution (surrender main thread to Cocoa)
- What makes it unready for v0.1: no off-the-shelf packages, native build complexity, signing requirements, debugging surface, experimental native assets API

The **prior research estimate of "months of work" was too pessimistic** for the webview part specifically. The webview C lib approach is much simpler than building WKWebView bindings from scratch via AppKit ffigen. For a basic "open window, load URL" app: ~1 week. Adding menu bar: +1 week. Making it robust and distributable: +1-2 weeks.

**But Flutter shell is still 1-2 days.** The 4-6x effort difference is the real argument for Flutter as v0.1.

### Revised Recommendation

```
v0.1: Flutter shell (unchanged recommendation)
       — 1-2 days, cross-platform, no build complexity
       — tray_manager + webview_flutter or desktop_webview_window
       — works on macOS + Windows + Linux

v0.2: Pure FFI (macOS-first)
       — webview C lib via Dart FFI (C API bindings)
       — ObjC shim for NSStatusBar (not pure AppKit ffigen)
       — Background isolate for Shelf server
       — Estimated ~3-4 weeks for solid macOS implementation

v0.3: Pure FFI cross-platform
       — Add Windows (WebView2 + NOTIFYICONDATA)
       — Add Linux (WebKitGTK + libayatana)
       — Same Dart API, platform-specific native shims
```

The `tauriel_ffi` package slot in the proposed architecture remains the right design — it just should be v0.2, not v0.1.

---

## 10. Code Sketch: Minimal Pure FFI App (macOS)

This is what a working v0.2 implementation would look like:

```dart
// packages/tauriel_ffi/lib/src/macos_shell.dart

import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'package:ffi/ffi.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

// Generated by ffigen from webview.h
import 'webview.g.dart';

class MacOSShell {
  final String title;
  final int width;
  final int height;
  final Handler shelfHandler;

  MacOSShell({
    required this.title,
    required this.width,
    required this.height,
    required this.shelfHandler,
  });

  Future<void> run() async {
    // 1. Start Shelf server in background isolate
    final serverPort = await _startShelfServer(shelfHandler);

    // 2. Load webview dylib (bundled with app)
    final dylib = _loadWebviewLib();
    final wv = WebviewBindings(dylib);

    // 3. Create webview and configure — all before surrendering main thread
    final handle = wv.webview_create(0, nullptr);
    using((arena) {
      wv.webview_set_title(handle, title.toNativeUtf8(allocator: arena));
      wv.webview_set_size(handle, width, height, 0 /* WEBVIEW_HINT_NONE */);
      wv.webview_navigate(handle,
          'http://127.0.0.1:$serverPort'.toNativeUtf8(allocator: arena));
    });

    // 4. Optionally: init menu bar BEFORE run() via dispatch_once pattern
    // (requires menubar shim dylib loaded and called here)

    // 5. Run event loop — blocks forever (until window closed)
    // After this call, Dart's event loop on this thread is gone.
    // Shelf server continues in its isolate thread.
    wv.webview_run(handle);
    wv.webview_destroy(handle);
    exit(0);
  }

  Future<int> _startShelfServer(Handler handler) async {
    final portReceiver = ReceivePort();
    await Isolate.spawn(_shelfServerMain, portReceiver.sendPort);
    // Pass handler via closure capture — not quite right for real impl
    // Real impl: use native assets port or ephemeral port selection
    return await portReceiver.first as int;
  }

  static void _shelfServerMain(SendPort sendPort) async {
    // In real impl, handler is passed via message or reconstructed here
    final server = await shelf_io.serve(
      // handler goes here — need to pass via message in real impl
      (req) => Response.ok('placeholder'),
      '127.0.0.1',
      0, // OS-assigned port
    );
    sendPort.send(server.port);
    // Server runs until isolate is killed
  }

  static DynamicLibrary _loadWebviewLib() {
    // With native_assets_cli: resolved automatically
    // Without: load from app bundle Resources/
    final appDir = File(Platform.resolvedExecutable).parent.path;
    return DynamicLibrary.open('$appDir/../Resources/libwebview.dylib');
  }
}
```

The actual Shelf handler (with all DartClaw routes) runs in the isolate. The webview simply loads `http://127.0.0.1:PORT/`. This is identical to how the Shelf server works today — zero changes to existing server code.

---

## Sources

- [package:objective_c — pub.dev](https://pub.dev/packages/objective_c)
- [package:objective_c changelog — pub.dev](https://pub.dev/packages/objective_c/changelog)
- [package:ffigen — pub.dev](https://pub.dev/packages/ffigen)
- [Objective-C and Swift interop using package:ffigen — dart.dev](https://dart.dev/interop/objective-c-interop)
- [webview/webview C library — GitHub](https://github.com/webview/webview)
- [webview external event loops proposal — GitHub Discussions #1254](https://github.com/webview/webview/discussions/1254)
- [os dialogs fail on macOS main thread — dart-lang/sdk #38315](https://github.com/dart-lang/sdk/issues/38315)
- [FFI main thread blocking call — dart-lang/sdk #52106](https://github.com/dart-lang/sdk/issues/52106)
- [Objective-C blocks in main thread issue — dart-lang/ffigen #463](https://github.com/dart-lang/ffigen/issues/551)
- [ffi_objc_main_thread — GitHub (renancaraujo)](https://github.com/renancaraujo/ffi_objc_main_thread)
- [DarwinKit — GitHub (progrium)](https://github.com/progrium/darwinkit)
- [How I build simple Mac apps using Go (DarwinKit) — dev.to](https://dev.to/progrium/how-i-build-simple-mac-apps-using-go-104j)
- [Using AppKit from the command-line — objc.io](https://www.objc.io/blog/2018/10/02/using-appkit-from-the-command-line/)
- [Minimalist Cocoa programming — cocoawithlove.com](https://www.cocoawithlove.com/2010/09/minimalist-cocoa-programming.html)
