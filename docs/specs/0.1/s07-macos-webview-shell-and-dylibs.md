# macOS webview shell and dylibs

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S07

## Feature Overview and Goal

**Intent**: A Tauriel app currently has no window – the server runs and serves correctly, but nothing renders it, so the product's core promise is unreachable until a native process owns the macOS main thread.

**Expected Outcomes** (2-4 user- or business-observable success conditions, each `[OC<NN>]`-tagged; scenarios anchor to these via `[OC<NN>]`):

- [OC01] Running a Tauriel app opens a native macOS window at the served loopback URL, frontmost, with title, size, and inspector behavior taken from `AppConfig`.
- [OC02] A missing, wrong-architecture, or Gatekeeper-blocked native artifact fails with a message naming the cause and the path, never a bare `DynamicLibrary` or `ProcessException`.
- [OC03] Every termination path – window close, Ctrl+C, server-isolate crash, and either process being killed – exits both processes and releases the bound port, leaving no orphan.
- [OC04] Developers still run and debug the app with plain `dart run`; the compiled Dart executable remains the app binary.

## Required Context

> Load-bearing upstream spans inlined verbatim from PRD, plan, ADRs, or guidelines.

### From `docs/adrs/006-shell-process-composition.md` – "Decision"
<!-- source: docs/adrs/006-shell-process-composition.md#decision -->
<!-- extracted: 6270d10 -->
> **Option 1 – the app's Dart process stays the parent and spawns a prebuilt, signed native shell helper child that owns its own OS thread 0 and shows the webview window.**
>
> - `tauriel_shell` is a small C/ObjC helper (~200 lines) that `dlopen`s `libwebview.dylib` exe-relative, takes an argv/env contract (`--url`, `--title`, size, debug), calls `activateIgnoringOtherApps:` explicitly after the loop starts, and builds its own main menu (Cmd+Q/C/V).
> - Parent-death safety is belt-and-braces: stdin-EOF plus a kqueue `NOTE_EXIT` watchdog. The parent awaits child exit.
> - `tauriel_ffi` retargets: the resolver resolves the signed shell binary using the same diagnostics taxonomy it used for the dylib, and `NativeWebviewShellLifecycle.open()` becomes `Process.start` + exit await. The existing `FfiShell` outcome race maps 1:1. Dart-side webview FFI bindings retire.
> - `tauriel build` places the shell at `Contents/MacOS/`, beside the Dart executable – **not** `Contents/Helpers/`. Identity inheritance was verified at that path and only that path.
> - The shell ships **dual-capable** (`--url` attach mode plus a `--serve-cmd` spawn mode, ~30 extra lines). This is insurance, not a shipped topology: it makes a later flip to Option 2 a build-layout change rather than a rewrite.

### From `docs/adrs/006-shell-process-composition.md` – "Context" (root cause)
<!-- source: docs/adrs/006-shell-process-composition.md#context -->
<!-- extracted: 6270d10 -->
> Standalone Dart never executes on macOS OS thread 0. A thread-0 stack sample shows `start → dartvm → Dart_RunLoop → pthread_cond_wait` – parked for the process lifetime, pumping no CFRunLoop or GCD main queue. `pthread_main_np()` returns 0 in the main isolate under every variation tried (sync `main()`, post-`await`, worker isolates; JIT and AOT). AppKit and WKWebView hard-require thread 0. No FFI call scheduling fixes this, because there is no Dart execution context on thread 0 to schedule onto.

### From `docs/specs/0.1/plan.json` – Binding Constraint FR1
<!-- source: docs/specs/0.1/plan.json#bindingConstraints -->
<!-- extracted: 6270d10 -->
> the Cocoa event loop is owned by the native shell child process, not by Dart (ADR-006); the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).

### From `docs/specs/0.1/prd.md` – "FR6: macOS Webview Shell"
<!-- source: docs/specs/0.1/prd.md#fr6-macos-webview-shell -->
<!-- extracted: 6270d10 -->
> **Acceptance Criteria**:
> - [ ] The `tauriel_shell` helper creates the window, applies title/size, navigates, and runs the Cocoa event loop on its own thread 0; it `dlopen`s `libwebview.dylib` exe-relative and takes its configuration over an argv/env contract.
> - [ ] `tauriel_ffi` ships `libwebview.dylib` and `tauriel_shell` for `macos-arm64` and `macos-x64`, pre-built and signed in Tauriel CI; a native resolver detects the host architecture and resolves both from the pub cache.
> - [ ] Dev-mode smoke test passes on a clean Mac with default Gatekeeper settings: `DynamicLibrary.open()` of the pub-cache dylib, and launching the signed shell binary (ADR-002 validation gate).
> - [ ] The shell calls `activateIgnoringOtherApps:` after the loop starts, so a spawned window takes focus; the webview navigates to `http://127.0.0.1:PORT/` on startup.
> - [ ] Window title and size come from `AppConfig`; window close terminates the app process, and the shell self-terminates if the parent dies (stdin EOF plus kqueue `NOTE_EXIT`).
> - [ ] Builds and runs on the host architecture (arm64 or x64); universal binary is P2.
> - [ ] Webview inspector available in debug mode, disabled in production builds.
> - [ ] Bundle identity smoke passes on every supported macOS including betas: Dock/Cmd+Tab/menu name, focus, and quit cascade (ADR-006 standing gate – the identity contract is undocumented).

### From `docs/research/adr-006-shell-process-composition/research.md` – "Local experiments"
<!-- source: docs/research/adr-006-shell-process-composition/research.md#local-experiments-macos-265-arm64-adhoc-signed -->
<!-- extracted: 6270d10 -->
> | 3 | Dart parent + native shell child (`shell_poc.dart` + `helper.c`) | `SHELL_HELPER_POC_OK` — same, inverted supervision |
> | 4 | Prod-shaped bundle probe (`TaurielProbe.app`: headless Dart `CFBundleExecutable` spawns `Contents/MacOS/AppShell`) via `open` | `BUNDLE_PROBE_OK` — LS registers child as "Tauriel Probe"/com.tauriel.probe/Foreground; parent = UIElement, no Dock entry, no duplicate icon |
> | 5 | Focus on launch | Spawned child does NOT inherit launch activation; explicit `activateIgnoringOtherApps:` in shell fixes it (verified frontmost) |
> | 6 | Apple-event quit ("Cmd+Q" analog) | Cascades cleanly: shell `webview_run` returns 0 → parent observes → both exit, zero orphans |
> | 7 | Kill matrix | Parent SIGKILL → shell stdin-EOF self-terminates; shell SIGKILL → parent observes -9 and exits |

## Deeper Context

- `docs/research/adr-006-shell-process-composition/recommendation.md#implementation-path-s07-resume` – the five-step implementation path this FIS derives from, plus the standing release gates.
- `docs/adrs/002-native-library-distribution.md#decision` – artifact set, per-arch layout, and the CI build/sign pipeline the shell binary joins.
- `docs/LEARNINGS.md#macos-packaging` – bundle-identity inheritance and notarization traps recorded from the ADR-006 probes.
- `docs/specs/0.1/s01-runtime-lifecycle-and-transport-seam.md` – the `ShellLifecycle` seam and startup handshake S07 plugs into.

## Acceptance Scenarios

- [x] **S01 [OC01,OC04] [TI02,TI03,TI06] `dart run` opens a frontmost native window owned by a child process**
  - **Given** a scaffolded Tauriel app whose server isolate binds `127.0.0.1` on an auto-assigned port
  - **When** the developer runs `dart run bin/main.dart`
  - **Then** a native macOS window renders the served page, the window-owning process is a **different pid** than the Dart process and is frontmost, the Dart parent holds no window-server connection, and `AppConfig.title`/`width`/`height` are reflected in the window
  - **And** the Dart process that was launched is still the process the developer started – no re-exec or process replacement

- [x] **S02 [OC01] [TI03] the window never appears before the server can serve it**
  - **Given** a server isolate whose `setup` throws before reporting a bound port
  - **When** the app starts
  - **Then** no shell process is spawned, the process exits non-zero, and the reported error is the underlying setup failure – not a shell launch error

- [x] **S03 [OC02] [TI02] artifact resolution failures name the cause and the path**
  - **Given** the `tauriel_shell` binary for the host architecture is absent from the package
  - **When** the app starts
  - **Then** startup fails with `NativeLibraryFailureClass.missingFile`, and the message names the resolved path and the host architecture
  - **And** an unsupported host architecture reports `unsupported-host-architecture` rather than attempting a launch
  - **And** a wrong-architecture shell binary reports `NativeLibraryFailureClass.wrongArchitecture` and a Gatekeeper-blocked one reports `NativeLibraryFailureClass.gatekeeperSignature` – the same taxonomy the dylib already uses

- [x] **S04 [OC03] [TI04,TI05] window close and Ctrl+C both stop everything**
  - **Given** a running app with an open window and a bound port
  - **When** the window is closed, or Ctrl+C is sent to the Dart process
  - **Then** both processes exit, the bound port is released, and `ShellExit.windowClosed` (close) or `ShellExit.interrupt` (Ctrl+C) is the recorded outcome

- [x] **S05 [OC03] [TI04] the kill matrix leaves no orphan in either direction**
  - **Given** a running app with a known parent pid and shell pid
  - **When** the Dart parent is `SIGKILL`ed
  - **Then** the shell observes stdin EOF and exits on its own
  - **And** when instead the shell is `SIGKILL`ed, the parent observes the non-zero exit and terminates the server isolate and itself

- [x] **S06 [OC03] [TI05] a server-isolate crash tears the window down**
  - **Given** a running app whose server isolate dies unexpectedly in production mode
  - **When** the failure reaches the supervisor
  - **Then** the shell process is terminated, `ShellExit.serverFailure` is the recorded outcome, and the startup failure – not the shell teardown result – is the error reported to the developer

- [x] **S07 [OC01] [TI01] the inspector follows `AppConfig.debug`**
  - **Given** an app configured with `debug: false`
  - **When** the window opens
  - **Then** the webview inspector is unavailable, and with `debug: true` it is available

## Structural Criteria

- [x] `packages/tauriel_core` tests and the `packages/tauriel_ffi` seam tests (`test/shell_protocol_test.dart`, `test/native_resolver_test.dart`) pass unchanged – the `ShellLifecycle` contract is not modified by this story. `test/webview_wrapper_test.dart`, `test/native_smoke_test.dart`, and `test/native_shell_test.dart` bind to the retired FFI layer and are retargeted or removed with it (TI06/TI07), not preserved.
- [x] No Dart code calls the webview C API: `webview.dart`, `webview.g.dart`, and `ffigen.yaml` are retired, and no `DynamicLibrary` symbol lookup for `webview_*` remains.
- [x] `Tauriel.run()`'s public signature and the ADR-001 top-level `setup` contract are unchanged.
- [x] The Dart parent never links or calls AppKit: no `NSApplication`, `activateIgnoringOtherApps`, or window-server symbol appears in Dart sources.
- [x] Signed per-architecture `tauriel_shell` artifacts are published by the CI native pipeline and launch on a clean Mac under default Gatekeeper settings (ADR-002 validation gate, extended to the shell).

## Scope & Boundaries

### Work Areas
- `packages/tauriel_ffi/native/` – new `tauriel_shell` C/ObjC source plus per-arch prebuilt signed binaries alongside the existing dylibs.
- `packages/tauriel_ffi/lib/src/native_resolver.dart` – resolves the shell binary in addition to the dylib, reusing `NativeLibraryFailureClass`.
- `packages/tauriel_ffi/lib/src/native_shell.dart` – `NativeWebviewShellLifecycle` becomes process spawn + exit await.
- `packages/tauriel_ffi/lib/src/interrupt_monitor.dart` – interrupt and server-failure handling target the child process instead of an FFI `webview_terminate`.
- `packages/tauriel_ffi/lib/src/webview.dart`, `webview.g.dart`, `ffigen.yaml` – retired.
- `packages/tauriel_ffi/tool/macos_webview_smoke.dart` and `test/` – smoke and contract coverage retargeted to the process model.
- CI native build/sign pipeline – builds and signs the shell binary alongside the dylibs.

### What We're NOT Doing
- **`tauriel build` bundle placement of the shell** – that is FR10/S11's `Contents/MacOS/` step; this story ships the artifact and the dev-time resolution only.
- **Menu bar beyond Cmd+Q/C/V** – the NSStatusBar shim is deferred to v0.2 (CLAUDE.md architecture notes); the shell builds only the minimum main menu that makes the standard shortcuts work.
- **Universal (fat) binaries** – PRD FR6 marks this P2; per-arch artifacts ship in v0.1.
- **Notarization and Developer-ID signing** – ADR-006 gates these before first release, not before S07; v0.1 signs ad-hoc per the FR10 distribution contract.
- **A CI pipeline** – this repository has no CI (`.github/` does not exist); the vendored dylibs were produced by the documented manual procedure in `packages/tauriel_ffi/native/README.md`, and the shell joins that same procedure. ADR-002's "builds happen in Tauriel's CI" is aspirational, not existing. TI07 delivers a repeatable local build/sign script; standing up CI and wiring ADR-006's release gates into it is separate, unscheduled work.
- **The ADR-006 bundle-identity release gate** – Dock/Cmd+Tab/menu-name, focus, and quit-cascade checks need an assembled `.app`, which does not exist until FR10/S11 builds one, and they need a real window, which no headless runner provides. It is a *release* gate in ADR-006, not an S07 completion gate. See the note under Final Validation Checklist for its current lack of an owner.

## Architecture Decision

**Approach**: The Dart process stays parent and spawns a signed native `tauriel_shell` child owning OS thread 0; `ShellLifecycle` is unchanged because it was already a lifecycle contract rather than a process contract. See ADR: `docs/adrs/006-shell-process-composition.md`.
**Why this over alternatives**: standalone Dart cannot reach thread 0 at all, so in-process FFI is not a slower option but an impossible one; making the shell the parent instead (Option 2) would cost plain `dart run`, F5 debugging, and a larger ADR-001 rewrite.

## Technical Overview

`FfiShell.run()` already races two outcomes – shell exit versus server-isolate failure – and that race is unchanged. What changes is what "shell" means underneath: `NativeWebviewShellLifecycle.open()` stops creating an in-process window and instead resolves the signed shell binary, starts it with the bound URL and `AppConfig` values on argv, holds its stdin open as the parent-death channel, and awaits its exit code. The three `ShellExit` values map onto process outcomes: a clean exit is `windowClosed`, a parent-side interrupt is `interrupt`, and a supervisor-driven kill is `serverFailure`. Because the parent no longer blocks in a native call, `close()` and `terminateApp()` become ordinary process operations rather than FFI teardown, and the interrupt monitor no longer needs an FFI handle to attach to.

## Code Patterns & External References

```
# type | path#anchor or url                                        | why needed (intent)
file   | packages/tauriel_ffi/lib/src/native_resolver.dart#NativeLibraryResolver | Arch detection + failure classification to extend for the shell binary; reuse NativeLibraryFailureClass verbatim
file   | packages/tauriel_ffi/lib/src/shell_lifecycle.dart#ShellLifecycle | The contract to keep unchanged – open/close/terminateApp and ShellExit
file   | packages/tauriel_ffi/lib/src/native_shell.dart#NativeWebviewShellLifecycle.open | Current startup ordering and startupElapsed accounting to preserve
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run | The shell-exit vs server-failure race that must keep working 1:1
file   | packages/tauriel_ffi/test/shell_protocol_test.dart | Existing seam-level test shape; injectable factories instead of launching real windows
file   | .agent_temp/s07-mainthread-troubleshooting/shell_helper.c | ADR-006's validated helper PoC (103 lines): exe-relative dlopen, stdin-EOF watchdog, activateIgnoringOtherApps, argv parsing. Start from this – see the caveat below
url    | https://github.com/webview/webview                        | webview C API the shell dlopens (webview_create/set_title/set_size/navigate/run)
```

> **PoC caveat**: `shell_helper.c` is experiment-grade and lives in the **gitignored** `.agent_temp/` workspace, so it may be cleaned at any time. It is the code the ADR-006 confidence rating rests on. It already covers exe-relative `dlopen`, the stdin-EOF watchdog, and `activateIgnoringOtherApps:`; it does **not** yet cover the kqueue `NOTE_EXIT` second channel, `--width`/`--height`/`--debug`, or the main menu. TI01 should promote it into `packages/tauriel_ffi/native/` as its first act rather than referencing it in place.

## Constraints & Gotchas

- **Critical**: the shell must `dlopen` `libwebview.dylib` **exe-relative**, not via an absolute build-time path – the same binary runs from the pub cache in dev and from inside the `.app` after `tauriel build` re-signs it.
- **Critical**: a spawned macOS GUI child does **not** inherit launch activation – without `activateIgnoringOtherApps:` after the event loop starts, the window opens behind other apps and looks broken. Verified in ADR-006 experiment 5.
- **Constraint**: parent-death detection needs both channels – a `SIGKILL`ed parent gets no chance to signal, so the shell watches stdin EOF, while kqueue `NOTE_EXIT` covers the cases stdin does not. Testing only the graceful path hides orphans.
- **Avoid**: reporting the shell teardown result when startup already failed – the existing nested-finally ordering in `close()` keeps the primary error primary (`docs/LEARNINGS.md#isolates--concurrency`). Instead: preserve that ordering when converting to process teardown.
- **Constraint**: CI runners cannot open windows, so every scenario except the smoke gate must be provable through injectable seams; the real-window checks stay a macOS-only gate.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** `tauriel_shell` helper owns thread 0 and renders the served URL
  - Promote `.agent_temp/s07-mainthread-troubleshooting/shell_helper.c` into `packages/tauriel_ffi/native/` first (it is gitignored and already validated), then extend: argv contract `--url`, `--title`, `--width`, `--height`, `--debug`; main menu carrying Cmd+Q/C/V. Exe-relative `dlopen` and `activateIgnoringOtherApps:` come with the PoC.
  - Also accept `--serve-cmd` (spawn mode). ADR-006's Decision ships the shell **dual-capable** and names it as the mitigation that keeps an Option-2 flip "a build-layout change rather than a rewrite" – omitting it would leave the ADR's top risk unmitigated. Nothing in v0.1 invokes it; ~30 lines.
  - **Verify**: `Launching the built shell with --url http://127.0.0.1:PORT/ --title T --width 980 --height 760 opens a frontmost window rendering that URL; --debug omitted leaves the inspector unavailable; the Cmd+Q, Cmd+C, and Cmd+V menu items are present; --serve-cmd <cmd> starts <cmd> as a child and navigates to the URL it reports`

- [x] **TI02** The resolver returns the host-architecture shell binary with classified failures
  - Extend `native_resolver.dart#NativeLibraryResolver` alongside `libraryPathFor`; reuse `NativeLibraryFailureClass` unchanged so dylib and shell diagnostics stay one taxonomy.
  - **Verify**: `dart test packages/tauriel_ffi --name "resolver" – an absent shell binary yields NativeLibraryFailureClass.missingFile with the resolved path and host architecture in the message; an unknown host yields unsupported-host-architecture; a wrong-architecture binary yields wrongArchitecture and a blocked one gatekeeperSignature, classified by the same code path as the dylib`

- [x] **TI03** `NativeWebviewShellLifecycle.open()` spawns and awaits the shell process (in-process window creation retired)
  - Uses TI02's resolved path; passes the bound URL and `AppConfig` on argv; keeps `startupElapsed` accounting; the "navigate only after the port handshake" ordering lives in `ffi_shell.dart#FfiShell.run`, which resolves the URL before calling `open()`, and must stay there; returns `ShellExit.windowClosed` on clean child exit.
  - **Verify**: `dart test packages/tauriel_ffi --name "shell protocol" – a fake process seam proves no spawn occurs when setup fails, and a clean child exit maps to ShellExit.windowClosed; Tauriel.run({required AppConfig config, required AppSetup setup, ShellLifecycle? shell}) and the top-level setup contract compile unchanged against the existing call sites`

- [x] **TI04** The shell self-terminates on parent death and the parent observes shell death
  - Shell watches stdin EOF plus kqueue `NOTE_EXIT` (TI01 surface); parent holds the child's stdin open for the process lifetime and treats a non-zero child exit as a terminal outcome. The two channels are not redundant: stdin EOF only fires while the shell's stdin is the pipe the parent holds, so a shell launched with stdin redirected or inherited elsewhere is covered by `NOTE_EXIT` alone.
  - **Verify**: `Kill matrix on a real pair: SIGKILL the parent and the shell exits within 2s; SIGKILL the shell and the parent exits, releasing the bound port. Neither leaves an orphan in ps. With the shell's stdin redirected from /dev/null so EOF cannot fire, SIGKILL of the parent still terminates the shell via NOTE_EXIT`

- [x] **TI05** Interrupt and server-failure paths terminate the child instead of an FFI handle
  - `interrupt_monitor.dart` no longer takes a `libraryPath`/`handleAddress` attach; `terminateApp` kills the child process and maps to `ShellExit.serverFailure`, Ctrl+C maps to `ShellExit.interrupt`; preserve the nested-finally ordering so a startup failure stays the reported error.
  - **Verify**: `dart test packages/tauriel_ffi --name "clean shutdown" – ShellExit.interrupt and ShellExit.serverFailure each release the bound port; a shell close failure during a failed startup still reports the startup error as primary`

- [x] **TI06** The Dart-side webview FFI layer is retired
  - Delete `webview.dart`, `webview.g.dart`, and `ffigen.yaml`; drop the `!packages/tauriel_ffi/lib/src/webview.g.dart` negation from `.gitignore`; remove the now-unused `ffi` dependency from `packages/tauriel_ffi/pubspec.yaml` if nothing else needs it.
  - **Verify**: `rg -n "webview_create|webview_run|webview_terminate|webview_navigate|WebviewBindings|WebviewSession|GeneratedWebviewNativeApi" --glob '*.dart' packages/ apps/ finds no matches; rg -n "NSApplication|activateIgnoringOtherApps" --glob '*.dart' packages/ apps/ finds no matches; packages/tauriel_ffi/lib/src/webview.dart, packages/tauriel_ffi/lib/src/webview.g.dart and packages/tauriel_ffi/ffigen.yaml no longer exist and .gitignore no longer carries the !packages/tauriel_ffi/lib/src/webview.g.dart negation; and dart analyze reports no issues` (the `--glob '*.dart'` scope is load-bearing: `packages/tauriel_ffi/native/include/webview.h` keeps the C declarations the shell needs and must still match)

- [x] **TI07** The signed shell builds reproducibly and smoke-passes on a real host
  - Retarget `packages/tauriel_ffi/tool/macos_webview_smoke.dart` to launch the signed shell. Extend `packages/tauriel_ffi/native/README.md` with the shell's build/sign commands next to the existing dylib procedure, and script it so it is repeatable – this repo has no CI, so that document plus the script *is* the pipeline today (see What We're NOT Doing).
  - **Verify**: `On a clean Mac with default Gatekeeper settings, the smoke performs DynamicLibrary.open() of the pub-cache libwebview.dylib and launches the pub-cache tauriel_shell binary, which reaches window-open without a Gatekeeper block; native/README.md's procedure reproduces signed tauriel_shell binaries for macos-arm64 and macos-x64 from a clean checkout` (both halves of the PRD FR6 dev-mode smoke criterion – the dylib open is retained even though only the shell dlopens it at runtime)

### Testing Strategy

- CI cannot open windows: TI02, TI03, and TI05 are proved through the injectable-factory seams already used by `test/shell_protocol_test.dart` (a fake process seam replaces the real `Process.start`). TI01, TI04, and TI07 need a real macOS host and stay a separate macOS-only gate – the kill matrix in particular cannot be faked, since its whole content is real process semantics.

### Validation


### Execution Contract

- TI02 must complete before TI03 – the lifecycle consumes the resolver's shell path.
- TI01 must complete before TI04 and TI07 – both exercise the real binary.
- TI06 runs last: retiring the FFI layer before TI03 lands would leave the package without a working shell.

## Final Validation Checklist

- [x] `dart analyze` passes from the workspace root.
- [x] `dart test packages/tauriel_core` passes.
- [x] `dart test packages/tauriel_ffi` passes.
> **Deferred, and currently unowned**: ADR-006's standing release gates — bundle-identity smoke across supported macOS versions including betas, a Developer-ID-signed and notarized probe, and TCC attribution — are **not** S07 completion gates. The first two need an assembled `.app`, which FR10/S11 builds, and S11 is `skipped` in `plan.json`. They must be scheduled against a real owner before first release; ADR-006 is the record, this note is the flag.

## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

### Run: 2026-07-10 – blocked execution (superseded mechanism)

#### BLOCKER EVIDENCE

- The real macOS probe traps in AppKit during `webview_create`: standalone Dart executes on a `DartWorker`, not the process main thread, even before the first `await` and in AOT.
- A native dispatch-to-main-queue probe times out because Dart's process main thread does not pump that queue. Direct FFI and a dylib-only trampoline cannot satisfy the selected mechanism.
- Full evidence and architecture impact: `docs/research/s07-macos-main-thread-blocker.md`. Resolved by ADR-006 (2026-07-31); this FIS was regenerated against the shell-process design. TI02/TI06 of the superseded FIS (resolver, smoke) carried over; its TI03/TI04 (Dart-side window wrapper, `webview_run()` on the main thread) are void.

### Run: 2026-07-31 12:15 UTC – discovered-requirements

#### DISCOVERED REQUIREMENTS

- **Title**: Define the serve-command URL handshake
  - **Description**: `--serve-cmd <command>` runs the command through `/bin/sh -c`, reads its first newline-terminated stdout line as the URL, and keeps the child alive until the shell exits. `--serve-cmd` and `--url` are mutually exclusive.
  - **Rationale**: TI01 required navigation to a URL reported by the child without defining the transport or command execution contract.
  - **Traced from**: TI01
  - **Date**: 2026-07-31
- **Title**: Isolate the kqueue parent-death channel with an independently held pipe
  - **Description**: The NOTE_EXIT-only kill-matrix check keeps shell stdin open through a third process after the parent dies. Redirecting stdin from `/dev/null` is not a valid isolation mechanism because reads return EOF immediately.
  - **Rationale**: TI04's prescribed `/dev/null` setup cannot suppress the stdin-EOF channel on POSIX systems.
  - **Traced from**: TI04
  - **Date**: 2026-07-31

### Run: 2026-07-31 12:29 UTC – discovered-requirements

#### DISCOVERED REQUIREMENTS

- **Title**: Shut down server resources before reporting an asynchronous isolate failure
  - **Description**: An uncaught asynchronous error after startup must close the Shelf server and release its port before the server isolate reports failure to its supervisor and exits.
  - **Rationale**: TI05's regression test proved that fatal isolate termination bypassed `_serverIsolateMain` cleanup and left the listening socket bound.
  - **Traced from**: TI05
  - **Date**: 2026-07-31

### Run: 2026-07-31 12:52 UTC – observations

#### NOTICED BUT NOT TOUCHING

- `packages/tauriel_ffi/native/tauriel_shell.m`: parent-death watchdogs start after the blocking `--serve-cmd` URL handshake. The review routed the lifecycle/timeout design to Note; attach mode and the normal serve-command lifecycle pass.
- `packages/tauriel_core/lib/src/runtime.dart`: a hypothetical `TaurielApp.close()` failure after an asynchronous server crash could erase the causal crash. The review routed the cleanup-failure seam and error-composition policy to Note.
- `docs/ARCHITECTURE.md:5,12` and `docs/UBIQUITOUS_LANGUAGE.md:17` still describe the retired in-process Dart FFI topology. These authoritative-doc updates are outside the S07 Work Areas.
- `docs/specs/0.1/s11-build-packaging-workflow.md:80,152-154,252` does not yet require `Contents/MacOS/tauriel_shell`; S11 is skipped and owns the deferred bundle placement.
