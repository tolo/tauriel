# ADR-006 Research — Shell Process Composition (S07 Main-Thread Blocker)

Date: 2026-07-10. Consolidated findings from two research rounds + local experiments.
Experiment sources: `.agent_temp/s07-mainthread-troubleshooting/` (PoCs, probes, logs, `TaurielProbe.app`).

## Root cause (verified)

Standalone Dart never executes on macOS OS thread 0. Thread-0 stack sample:
`start → dartvm → Dart_RunLoop → pthread_cond_wait` — parked for process lifetime,
pumps no CFRunLoop/GCD main queue. `pthread_main_np()` returns 0 in the main isolate
(sync `main()`, post-`await`, worker isolates; JIT and AOT). AppKit/WKWebView hard-require
thread 0 (`webview_create` SIGTRAPs off-main; webview/webview#1250 confirms upstream).
VM lead confirms the model (dart-lang/sdk#61121, 2025-07); VM team ruled a fix out of
scope for the VM (#52106, 2023); #38315 open since 2019.

## Dart 3.13 (beta 3.13.0-282.1, probed locally)

- New APIs (`@Since("3.13")`, no experiment flag): `Isolate.pinToCurrentThread`,
  `runSync`, `create`, `shutdownSync`, `runEventLoopSync`, `onEvent`, `handleEvent`;
  C API `Dart_SetCurrentThreadOwnsIsolate`/`Dart_GetCurrentThreadOwnsIsolate`
  (CL 497126, landed 2026-05-29). CHANGELOG scopes the C pair to **custom embedders**.
- **Standalone unchanged**: `runtime/bin/main_impl.cc` still parks thread 0 in
  `Dart_RunLoop`. Local beta probes: main isolate `pthread_main_np=0`;
  `Isolate.pinToCurrentThread()` on the main isolate **aborts the VM**
  (thread 0's `Dart_RunLoop` fails to re-enter); `Isolate.create()` throws
  "Should be invoked outside of an isolate" from plain Dart.
- Design lineage: dart-lang/sdk#55991 shared-memory-multithreading; motivation is
  native-interop thread affinity for embedders, not standalone CLI.
- 3.13 stable ETA ~mid-late Aug 2026 (13-week cadence off 3.12's 2026-05-20; no official date).
- Embedding routes: `runtime/engine/dart_engine.h` is active WIP, source-build only,
  unpackaged; fuzzybinary/dart_shared_library is POC-grade (2 releases, no macOS arm64 CI,
  AOT shared-lib unshipped).

## Prior art (round 2 corrected round 1)

- Go/Python/Node/Deno webview bindings all pin their runtime main thread to OS thread 0
  (`runtime.LockOSThread` etc.) — a lever standalone Dart lacks; not copyable.
- `webview_step()` cooperative loop never shipped (webview/webview#1254 proposal only).
- **Java-stub "prior art" collapsed on source inspection**: universalJavaApplicationStub
  `exec`s (process replacement); jpackage's MacLauncher embeds the JVM in-process via
  `JLI_Launch`. Both are single-live-process — NOT precedent for headless-parent + GUI-child.
- **No shipping macOS app found** where a headless `CFBundleExecutable` stays alive while a
  sibling executable owns the windows. Apple DTS thread 93643 (full quote) warns against
  multiple *window-server-connecting* executables in `Contents/MacOS`; sanctions exec or
  nested `LSUIElement` helper bundles. O1's parent never connects to the window server
  (verified `!cgsConnection`, type=UIElement) — the warning's literal trigger is avoided.
- Dual-mode topology (child-of-dev-tool in dev, parent in prod): no precedent — Wails,
  Tauri, Electron keep one topology across dev/prod.
- Two-process "native shell + language-runtime HTTP server" ships in production in the
  conventional direction (GUI process is primary): Raycast (native shell + Node backend),
  Beadbox (Tauri shell + Node server child), Tauri sidecars.

## Local experiments (macOS 26.5, arm64, adhoc-signed)

| # | Experiment | Result |
|---|-----------|--------|
| 1 | `dart run` FFI `webview_create` (3.12 + 3.13 beta) | SIGTRAP off-main-thread — blocker reproduced |
| 2 | Native launcher parent + Dart server child (`launcher.c`) | `LAUNCHER_POC_OK` — window on thread 0, page served, GCD main queue pumps during `webview_run` |
| 3 | Dart parent + native shell child (`shell_poc.dart` + `helper.c`) | `SHELL_HELPER_POC_OK` — same, inverted supervision |
| 4 | Prod-shaped bundle probe (`TaurielProbe.app`: headless Dart `CFBundleExecutable` spawns `Contents/MacOS/AppShell`) via `open` | `BUNDLE_PROBE_OK` — LS registers child as "Tauriel Probe"/com.tauriel.probe/Foreground; parent = UIElement, no Dock entry, no duplicate icon |
| 5 | Focus on launch | Spawned child does NOT inherit launch activation; explicit `activateIgnoringOtherApps:` in shell fixes it (verified frontmost) |
| 6 | Apple-event quit ("Cmd+Q" analog) | Cascades cleanly: shell `webview_run` returns 0 → parent observes → both exit, zero orphans |
| 7 | Kill matrix | Parent SIGKILL → shell stdin-EOF self-terminates; shell SIGKILL → parent observes -9 and exits |
| 8 | Dev-mode cosmetics (unbundled shell) | Shows "AppShell", no bundleID — standard dev blemish, polishable via CLI naming |

Unverified (carried as open items): app-menu title (Accessibility-blocked locally;
shell must build a main menu anyway for Cmd+Q/C/V); TCC responsible-process attribution
(needs root; same-bundle Info.plist equivalence is *inference*, not tested); behavior on
other macOS versions (undocumented identity contract → CI smoke gate).

## Key references

- dart-lang/sdk#38315, #52106, #61121, #55991 · webview/webview#1250, #1254
- Apple DTS thread 93643 · notarization: every Mach-O in bundle needs hardened runtime
- Kill-on-parent-death: stdin-pipe EOF (esbuild pattern) + kqueue `EVFILT_PROC`/`NOTE_EXIT`
- Full agent reports: see session research (2 rounds, 5 agents); PoC code in `.agent_temp/`
