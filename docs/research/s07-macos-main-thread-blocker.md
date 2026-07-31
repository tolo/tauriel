# S07 macOS Main-Thread Blocker

Date: 2026-07-10

## Verdict

`BLOCKED`: standalone Dart does not run the main isolate on macOS's process main thread. Direct pure-Dart FFI calls to Webview cannot satisfy AppKit's main-thread requirement, so S07's selected ADR-001/ADR-002 mechanism cannot create the native window.

## Reproduction evidence

The package successfully builds, signs, resolves, and opens Webview `0.12.0` dylibs for both supported architectures:

- `file` identifies the thin artifacts as `arm64` and `x86_64`.
- `codesign --verify --strict` passes for both artifacts.
- `DynamicLibrary.open()` and `webview_create` symbol lookup pass on the arm64 host.

The real probe then fails before navigation:

```sh
dart run packages/tauriel_ffi/tool/macos_webview_smoke.dart
```

The process exits on `SIGTRAP` in this native stack:

```text
NSUpdateCycleInitialize
-[NSApplication run]
webview::detail::cocoa_wkwebview_engine::cocoa_wkwebview_engine
webview_create
```

The failure is deterministic and occurs because AppKit is called from a `DartWorker`, not thread zero.

A direct `pthread_main_np()` probe at the first synchronous line of Dart `main()` returns `0`; it remains `0` after an `await`. The same result occurs in JIT and AOT executables, so avoiding asynchronous setup does not repair the mechanism.

A native `dispatch_async_f(dispatch_get_main_queue(), ...)` probe also times out while Dart waits. The process main thread is blocked inside Dart's runtime loop and does not pump the Grand Central Dispatch main queue; `dispatch_sync` would deadlock. A dylib-only main-queue trampoline therefore cannot recover AppKit's required thread.

## Architecture impact

The implementation cannot honestly satisfy OC01, OC03, OC04, S01, S03, S04, TI04, TI05, or the native cold-start Structural Criterion through the specified direct FFI mechanism. Mock tests for ordering and cleanup pass, but they cannot attest the Intent-named AppKit mechanism after the native falsifier.

Resuming S07 requires an architecture decision and reconciliation of ADR-001, ADR-002, the v0.1 PRD FR1/FR6, and this FIS. Viable decision space includes:

1. A prebuilt native launcher/embedder that owns the process main thread and hosts the Dart runtime/server orchestration.
2. A prebuilt native Webview helper process launched by Dart, retaining localhost HTTP as IPC but changing lifecycle and distribution.
3. Deferring the native shell until Dart offers a supported process-main-thread execution mechanism.

A pure FFI dylib shim is not a viable fourth option because no code scheduled from Dart can reclaim or pump the process main thread.

## Preserved partial work

S07's generated bindings, dual-architecture signed dylibs, resolver diagnostics, wrapper, termination actor design, unit tests, and smoke tool remain in `packages/tauriel_ffi/` for reuse after the architecture decision. The story must remain not-done until a selected mechanism passes the real native probe.
