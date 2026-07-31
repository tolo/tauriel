# macOS webview shell and dylibs

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S07

> ## ⚠️ MECHANISM SUPERSEDED — DO NOT EXECUTE AS WRITTEN (2026-07-31)
>
> [ADR-006](../../adrs/006-shell-process-composition.md) replaced this story's core mechanism. Execution of this
> FIS was blocked on 2026-07-10 (see Implementation Observations) and the blocker is
> now resolved by an architecture change, not a bug fix.
>
> **What changed**: standalone Dart never executes on macOS OS thread 0, so the
> in-process design below — Dart-side FFI bindings driving `webview_create` and
> `webview_run()` on "the main thread" — cannot work at all. A signed native
> `tauriel_shell` child process now owns thread 0 and the window; the Dart process is
> its parent and supervises it.
>
> **Carries over unchanged**: the resolver and its load-failure diagnostics taxonomy
> (TI02), the clean-Mac smoke gate (TI06, extended to launching the signed shell),
> `AppConfig`-driven title/size/debug behavior as *observable outcomes*, the shutdown
> and termination *design* (TI05), and every acceptance scenario's intent.
>
> **Void as written**: TI01's "generated webview bindings" (`webview.g.dart` retires;
> a per-arch `tauriel_shell` binary is added), TI03's Dart-side Webview wrapper, and
> TI04's "enters `webview_run()` on the main thread" — which becomes `Process.start`
> plus an exit await. The Technical Overview, Constraints & Gotchas, and the
> `05-pure-ffi-deep-dive.md` quote in Required Context all describe the void model.
>
> **Required next step**: re-spec this story against ADR-006 before execution resumes
> (`andthen:spec`). The implementation path in
> `docs/research/adr-006-shell-process-composition/recommendation.md` §"Implementation
> path (S07 resume)" is the input. Text below this banner is retained as the record of
> what was specced and partially built, not as instructions.

## Feature Overview and Goal

**Intent**: Let Tauriel run a served app in a native macOS window without developer-side native build tools, while preserving the S01 main-thread and server-isolate contract.

**Expected Outcomes**:

- [OC01] Developers can launch a Tauriel app in a native macOS Webview that navigates to `http://127.0.0.1:PORT/` only after the server port handshake completes.
- [OC02] `tauriel_ffi` loads the correct pre-built signed `libwebview.dylib` for the host architecture, with actionable diagnostics for missing, wrong-architecture, or Gatekeeper/signature failures.
- [OC03] Window title, size, and debug inspector behavior reflect `AppConfig`, and production runs do not expose debug tooling.
- [OC04] Closing the Webview window or pressing Ctrl+C terminates the Webview, server isolate, and process without orphaned ports or fallback browser prompts.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S07"
<!-- source: docs/specs/0.1/plan.json#stories.S07 -->
<!-- extracted: 2026-06-12 -->
> Scope: Implement the macOS native shell through pure Dart FFI to the webview C library, including generated bindings, per-architecture signed dylib resolution, window title/size/navigation, main-thread `webview_run`, debug inspector behavior, load-error diagnostics, and window-close process termination. Excludes CLI build bundling and app template concerns.
>
> Source refs: FR6, US06, `prd.md#fr6-macos-webview-shell`, `prd.md#flow-1-create-and-run-a-new-app`.
>
> Asset refs: `docs/adrs/002-native-library-distribution.md`, `docs/adrs/001-isolate-boundary-design.md`, `docs/research/05-pure-ffi-deep-dive.md`.
>
> Risk mitigation: Keep dylib loading diagnostics explicit and gate acceptance on a clean-Mac dlopen smoke test.

### From `docs/specs/0.1/prd.md` - "Binding Constraint FR1"
<!-- source: docs/specs/0.1/prd.md#fr1-app-lifecycle--isolate-boundary -->
<!-- extracted: 070e1fd -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).

### From `docs/specs/0.1/prd.md` - "FR6: macOS Webview Shell"
<!-- source: docs/specs/0.1/prd.md#fr6-macos-webview-shell -->
<!-- extracted: 070e1fd -->
> **Description**: Pure Dart FFI binding to the webview C lib per ADR-002, shipped as pre-built, codesigned, per-architecture dylibs inside `tauriel_ffi` - no build tools required on developer machines.
>
> **Acceptance Criteria**:
> - [ ] ffigen bindings (generated from `webview.h`, checked in) drive window creation, navigation, title/size, and `webview_run()`.
> - [ ] `tauriel_ffi` ships `native/macos-arm64/libwebview.dylib` and `native/macos-x64/libwebview.dylib`, pre-built and signed in Tauriel CI; a native resolver detects the host architecture and loads the correct dylib from the pub cache.
> - [ ] Dev-mode dlopen smoke test passes: `DynamicLibrary.open()` of the pub-cache dylib succeeds on a clean Mac with default Gatekeeper settings (ADR-002 validation gate - blocks ADR acceptance).
> - [ ] Main thread surrendered to Cocoa via `webview_run()`; the webview navigates to `http://127.0.0.1:PORT/` on startup.
> - [ ] Window title and size come from `AppConfig`; window close terminates the app process.
> - [ ] Builds and runs on the host architecture (arm64 or x64); universal binary is P2.
> - [ ] Webview inspector available in debug mode, disabled in production builds.
>
> **Inputs / Outputs**:
> - **Inputs**: `AppConfig`; server URL from the port handshake.
> - **Outputs**: native macOS window rendering the app.
>
> **Validation**: dylib load failure distinguishes missing-file, wrong-arch, and Gatekeeper/signature causes in its error message.
>
> **Error Handling**: dylib load failure -> actionable error naming the cause; never a bare `DynamicLibrary` exception.

### From `docs/specs/0.1/prd.md` - "Flow 1: Create and Run a New App"
<!-- source: docs/specs/0.1/prd.md#flow-1-create-and-run-a-new-app -->
<!-- extracted: 070e1fd -->
> Developer runs `cd myapp && tauriel run`.
>
> Server isolate starts (JIT, VM service on), binds `127.0.0.1` on an auto-assigned port; native window opens at the served URL.
>
> Ctrl+C or window close stops everything cleanly.

### From `docs/adrs/002-native-library-distribution.md` - "Decision and Validation Gate"
<!-- source: docs/adrs/002-native-library-distribution.md#decision -->
<!-- extracted: 070e1fd -->
> **Option A - webview C lib via `dart:ffi`, shipped as pre-built, codesigned, per-architecture dylibs inside `tauriel_ffi`.**
>
> ```
> tauriel_ffi/
>   native/macos-arm64/libwebview.dylib   # pre-built, signed
>   native/macos-x64/libwebview.dylib
>   lib/src/native_resolver.dart          # arch detection -> correct dylib
>   lib/src/webview.g.dart                # ffigen bindings (generated from webview.h, checked in)
> ```
>
> - `tauriel run`: resolver loads the dylib from the pub cache - no Xcode CLI tools required.
> - `tauriel build`: copies the dylib into `Contents/Frameworks/` (or `Resources/`) and re-signs it with the app identity.
> - Dylib builds happen in Tauriel's CI (clang++, `-framework WebKit -framework Cocoa`), not on developer machines.
>
> **Dev-mode dlopen smoke test**: `DynamicLibrary.open()` of the pub-cache dylib on a clean Mac with default Gatekeeper settings - the most likely first-run failure (quarantine/signature). Must pass before the ADR is Accepted.

### From `docs/adrs/001-isolate-boundary-design.md` - "Decision"
<!-- source: docs/adrs/001-isolate-boundary-design.md#decision -->
<!-- extracted: 070e1fd -->
> **Option D - top-level entrypoint; the entire app lives in the server isolate.**
>
> `main()` spawns the background isolate, passing one top-level (or static) setup function plus a sendable `AppConfig`. Routes, handlers, Trellis engine, and EventBus are all constructed *inside* the server isolate. The main isolate performs the port handshake, then surrenders the main thread to `webview_run()`.
>
> All startup logic must complete before `webview_run()` is called.

### From `docs/research/05-pure-ffi-deep-dive.md` - "webview C API and Blocking Model"
<!-- source: docs/research/05-pure-ffi-deep-dive.md#the-webview-c-library-githubcomwebviewwebview -->
<!-- extracted: 070e1fd -->
> Pure C API surface (~10 functions), C++ internals.
>
> `webview_t webview_create(int debug, void *window);`
> `webview_error_t webview_destroy(webview_t w);`
> `webview_error_t webview_run(webview_t w);          // BLOCKS - runs event loop`
> `webview_error_t webview_terminate(webview_t w);`
> `webview_error_t webview_dispatch(webview_t w, void (*fn)(webview_t w, void *arg), void *arg);`
> `webview_error_t webview_set_title(webview_t w, const char *title);`
> `webview_error_t webview_set_size(webview_t w, int width, int height, webview_hint_t hints);`
> `webview_error_t webview_navigate(webview_t w, const char *url);`
>
> `webview_run()` enters the native Cocoa/AppKit event loop and **blocks the calling thread indefinitely**.
>
> **Option B is the real answer**: Dart's main isolate calls `webview_run()`, while a spawned isolate runs the Shelf server. Isolates communicate via `SendPort`/`ReceivePort`. Since Shelf server is already the IPC mechanism (webview loads `localhost:PORT`), no direct isolate communication is even needed - the webview just opens a URL.
>
> This architecture **does work** because: the Shelf server isolate runs on its own OS thread (Dart isolates are backed by OS threads), and `webviewRun()` takes over the main OS thread's run loop, which is exactly what Cocoa requires.

## Deeper Context

- `docs/research/05-pure-ffi-deep-dive.md#specific-gotchas-and-risks` - NSRunLoop, signing, `NativeCallable`, and unavailable `webview_step()` traps.
- `docs/adrs/002-native-library-distribution.md#alternatives-considered` - why no Swift host, no `package:objective_c` shell, and no developer-side native compile step for v0.1.
- `docs/DECISIONS.md#current-adrs` - ADR-001 and ADR-002 are Proposed but current planning authority for S07.
- `docs/STACK.md#frameworks--libraries` - Dart SDK, `ffi`, `ffigen`, `test`, and lint baselines.

## Acceptance Scenarios

- [ ] **S01 [OC01,OC02,OC03] [TI01,TI02,TI03,TI04] macOS shell opens the served app through the correct dylib**
  - **Given** S01 startup has produced a bound port and `AppConfig(title: 'Tauriel App', width: 1200, height: 800, debug: false)` on an Apple Silicon Mac
  - **When** the shell starts
  - **Then** `tauriel_ffi` loads `native/macos-arm64/libwebview.dylib`, creates a Webview with debug disabled, applies the title and size, navigates to `http://127.0.0.1:PORT/`, and enters `webview_run()` on the main thread

- [ ] **S02 [OC02] [TI02,TI06] dylib load failures are actionable**
  - **Given** the expected `libwebview.dylib` is missing, an x64 dylib is selected on arm64, or macOS rejects the dylib because of Gatekeeper/signature state
  - **When** the resolver attempts to open the native library
  - **Then** startup fails before window creation with an error that names the path, host architecture, and failure class: missing-file, wrong-architecture, or Gatekeeper/signature

- [ ] **S03 [OC03] [TI03,TI04] debug inspector mode follows AppConfig**
  - **Given** two startup attempts use identical server URLs but different `AppConfig.debug` values
  - **When** each Webview is created
  - **Then** the debug run creates the Webview with inspector/debug mode enabled, and the production run creates it with inspector/debug mode disabled

- [ ] **S04 [OC04] [TI04,TI05] window close and Ctrl+C stop the whole app**
  - **Given** a Tauriel app is running in the native macOS shell with the server isolate bound to a loopback port
  - **When** the user closes the Webview window or sends Ctrl+C
  - **Then** the Webview is destroyed or terminated, the server isolate exits, the process exits without falling back to stdout browser instructions, and the previous port can be rebound

- [ ] **S05 [OC02] [TI01,TI02,TI06] host architecture support is explicit**
  - **Given** the host architecture is `arm64`, `x86_64`, or an unsupported architecture
  - **When** `tauriel_ffi` resolves the native Webview library
  - **Then** `arm64` maps to `native/macos-arm64/libwebview.dylib`, `x86_64` maps to `native/macos-x64/libwebview.dylib`, and unsupported architectures fail before `DynamicLibrary.open()` with an actionable unsupported-host-architecture error

## Structural Criteria

- [ ] `tauriel_ffi` remains pure Dart FFI: no Flutter runtime, no Node.js/npm, no `native_toolchain_c`, and no Dart build hooks required for app developers.
- [ ] `tauriel_core` stays native-shell-free: no dependency on `tauriel_ffi`, `dart:ffi`, webview bindings, or macOS-specific APIs.
- [ ] Generated `webview.g.dart` is checked in and exposes the webview C functions S07 uses; handwritten wrapper code does not duplicate generated signatures.
- [ ] S07 does not introduce a custom JS/native bridge; the Webview only navigates to the loopback Shelf URL.
- [ ] CLI build bundling, `.app` assembly, `.dmg` generation, and bundle re-signing stay excluded for S11.
- [ ] Native shell startup evidence covers the PRD cold-start threshold from process start to first navigated/renderable page URL in under `2 s` or records a concrete blocker for S13.

## Scope & Boundaries

### Work Areas
- `packages/tauriel_ffi/lib/src/` Webview bindings, wrapper, native resolver, shell lifecycle, and diagnostics.
- `packages/tauriel_ffi/lib/tauriel_ffi.dart` public native shell export surface.
- `packages/tauriel_ffi/native/macos-arm64/` and `packages/tauriel_ffi/native/macos-x64/` signed `libwebview.dylib` package layout.
- `packages/tauriel_ffi/pubspec.yaml` ffigen/dev dependency configuration and native asset inclusion metadata supported by pub.
- Shell tests and smoke scripts for resolver mapping, generated bindings, load errors, debug flag, and process shutdown.
- S01 runtime integration point that hands S07 a server URL after the port handshake.

### What We're NOT Doing
- CLI build bundling, `.app` assembly, `.dmg` generation, or re-signing copied dylibs - S11 owns packaging.
- Default app template or `tauriel create` wiring - S08 owns templates and scaffolded examples.
- Hot reload, server isolate restart, or VM-service reload behavior - S09/S10 own dev-loop behavior.
- macOS menu bar/status bar support - deferred beyond the v0.1 Webview shell.
- Windows, Linux, iOS, or universal macOS binaries - v0.1 accepts host-architecture macOS only.

## Architecture Decision

**Approach**: Implement ADR-002 Option A in `tauriel_ffi`: generated C bindings plus a package-local native resolver, then run the Webview synchronously on the main isolate after S01's port handshake.
**Why this over alternatives**: Developer-side native builds, Swift hosts, and Objective-C bindings violate the v0.1 constraints; the shared Shelf URL is already the IPC boundary.

## Technical Overview

`tauriel_ffi` should replace the current stdout fallback shell with a native Webview shell that consumes S01's startup result. Startup sequence is strict: server isolate completes setup and reports a loopback port, the native resolver opens the architecture-specific package dylib, Webview configuration is applied from `AppConfig`, the URL is navigated, then `webview_run()` blocks the main thread. Failure before `webview_run()` must release any native handle already created and report the root cause; shutdown after `webview_run()` returns must destroy the Webview and terminate the server side.

## Code Patterns & External References

```
# type | path#anchor                                      | why needed
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run | Current shell stub, isolate start, and fallback behavior to retire
file   | packages/tauriel_ffi/lib/tauriel_ffi.dart         | Public export surface for shell APIs
file   | packages/tauriel_ffi/pubspec.yaml                 | Existing `ffi`, `ffigen`, `test`, and lint baselines
file   | packages/tauriel_core/lib/src/config.dart#AppConfig | Source for title, width, height, port, host, initialPage, and debug fields
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.serve | Current server-port handoff surface until S01's runtime contract lands
doc    | docs/adrs/001-isolate-boundary-design.md#decision | Main-thread/server-isolate lifecycle contract
doc    | docs/adrs/002-native-library-distribution.md#decision | Native library layout and distribution decision
doc    | docs/research/05-pure-ffi-deep-dive.md#the-webview-c-library-githubcomwebviewwebview | C API and blocking model
```

## Constraints & Gotchas

- **ASSUMPTION (AUTO_MODE)**: S07 only loads package-local/pub-cache dylibs for run mode; copying and re-signing dylibs into a built `.app` remains S11 even though ADR-002 describes that later consumer.
- **Critical**: No Dart `await` or startup work may remain on the main isolate after entering `webview_run()`; all required setup and error detection must finish first.
- **Constraint**: Host support is per-architecture macOS only: `arm64` and `x86_64`; universal binaries and cross-platform shells are out of scope.
- **Critical**: Load diagnostics must not expose a bare `DynamicLibrary` exception; classify missing-file, wrong-architecture, and Gatekeeper/signature failures.
- **Avoid**: Keeping the current stdout fallback as a success path; after S07, run mode opens the native Webview or fails actionable.
- **Avoid**: `webview_bind()` as an IPC mechanism for v0.1 shell work; HTMX/SSE over loopback HTTP remains the IPC.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Package contains generated webview bindings and signed per-arch dylibs
  - Generate `packages/tauriel_ffi/lib/src/webview.g.dart` from `webview.h`, include `native/macos-arm64/libwebview.dylib` and `native/macos-x64/libwebview.dylib`, and keep app developers free of native build hooks.
  - **Verify**: `test -f packages/tauriel_ffi/native/macos-arm64/libwebview.dylib && test -f packages/tauriel_ffi/native/macos-x64/libwebview.dylib && rg "webview_create|webview_run|webview_set_title|webview_set_size|webview_navigate|webview_destroy" packages/tauriel_ffi/lib/src/webview.g.dart && ! rg "native_toolchain_c|build_hooks" packages/tauriel_ffi/pubspec.yaml`

- [x] **TI02** Native resolver selects the host dylib and classifies load failures
  - Add a resolver under `packages/tauriel_ffi/lib/src/` that maps `arm64` and `x86_64` to ADR-002 paths, opens with `DynamicLibrary.open()`, and wraps missing-file, wrong-architecture, Gatekeeper/signature, and unsupported-host-architecture cases.
  - **Verify**: `dart test packages/tauriel_ffi --name "native resolver maps arm64/x86_64 paths and reports missing-file, wrong-architecture, Gatekeeper/signature, and unsupported-host-architecture errors"`

- [x] **TI03** Webview wrapper configures title, size, debug flag, navigation, run, and destroy
  - Wrap generated bindings with UTF-8 allocation cleanup and webview error-code mapping; expose only the operations needed by S07 instead of binding-based IPC.
  - **Verify**: `dart test packages/tauriel_ffi --name "webview wrapper creates, configures title/size/debug, navigates to http://127.0.0.1:PORT/, runs, destroys, and maps native error codes"`

- [ ] **TI04** Native shell consumes S01 startup and enters `webview_run()` on the main thread
  - Replace `packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run` fallback behavior with the S01 port-handoff contract, then create/navigate/run the Webview only after the server URL is known.
  - **Verify**: `dart test packages/tauriel_ffi --name "FfiShell waits for server port, opens native webview, disables stdout fallback, calls webview_run only after navigation, and records cold startup under 2s or blocker evidence"`

- [ ] **TI05** Shell shutdown releases native and server resources
  - Window close, `webview_run()` return, and Ctrl+C should converge on one shutdown path that destroys or terminates the Webview, stops the server isolate, and exits the process cleanly.
  - **Verify**: `dart test packages/tauriel_ffi --name "window close and Ctrl+C destroy webview, stop server isolate, exit process, and allow port rebinding"`

- [x] **TI06** macOS smoke checks prove signed dylib loading on real host architecture
  - Provide an executable smoke path for maintainers that opens the package/pub-cache dylib on a clean Mac and verifies signatures/architecture without requiring Xcode CLI tools on app developer machines.
  - **Verify**: `file packages/tauriel_ffi/native/macos-arm64/libwebview.dylib | rg "arm64" && file packages/tauriel_ffi/native/macos-x64/libwebview.dylib | rg "x86_64" && codesign --verify --strict packages/tauriel_ffi/native/macos-arm64/libwebview.dylib && codesign --verify --strict packages/tauriel_ffi/native/macos-x64/libwebview.dylib && dart test packages/tauriel_ffi --name "clean Mac dlopen smoke test opens host libwebview dylib"`

### Testing Strategy

- Use injectable binding/resolver seams for unit tests so CI can verify mapping, wrapper calls, and shutdown behavior without launching a real AppKit window; keep the real `DynamicLibrary.open()` clean-Mac smoke as a separate macOS-only gate tied to TI06.

### Validation

- Before marking S07 done, run `dart test packages/tauriel_ffi`, `dart analyze packages/tauriel_ffi`, and the TI06 clean-Mac dlopen smoke on at least the current host architecture.

### Execution Contract

- Complete S01 first or work against its landed equivalent; if the runtime startup contract is absent, stop with `BLOCKED:` rather than inventing a second isolate/bootstrap API inside S07.

## Final Validation Checklist

- [ ] `packages/tauriel_ffi/lib/src/ffi_shell.dart` no longer prints "Open this URL in your browser" as the successful run path.
- [ ] S07-owned tests or smoke scripts exercise both `native/macos-arm64/libwebview.dylib` and `native/macos-x64/libwebview.dylib` paths even when the local machine can only execute one architecture.

## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

_No observations recorded yet._

### Run: 2026-07-10 – blocked execution

#### BLOCKER EVIDENCE

- The real macOS probe traps in AppKit during `webview_create`: standalone Dart executes on a `DartWorker`, not the process main thread, even before the first `await` and in AOT.
- A native dispatch-to-main-queue probe times out because Dart's process main thread does not pump that queue. Direct FFI and a dylib-only trampoline cannot satisfy the selected mechanism.
- Full evidence and architecture impact: `docs/research/s07-macos-main-thread-blocker.md`. ADR-001, ADR-002, PRD FR1/FR6, and S07 require a launcher/helper/defer decision before execution can resume.
