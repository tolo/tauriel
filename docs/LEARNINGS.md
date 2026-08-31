# Project Learnings

<!-- Organize by topic. Entries brief (1-2 sentences).
     Bar: "Would a competent developer with code and git access still get bitten?"
     Maintain: merge overlapping entries, remove stale knowledge, split large sections.
     Append via the `andthen:ops` skill (`update-learnings add` form). -->

## FFI & Native Interop
<!-- webview C lib bindings, ffigen quirks, dylib loading, memory ownership. -->

- **Standalone Dart cannot own AppKit's main thread** – JIT and AOT run Dart on worker threads; pure FFI cannot call Webview or dispatch onto Dart's blocked process main thread. Thread 0 sits in `Dart_RunLoop → pthread_cond_wait` for the process lifetime and pumps no CFRunLoop or GCD main queue, so `pthread_main_np()` returns 0 in every isolate. No FFI call scheduling fixes this; a separate native process must own thread 0 (ADR-006). Ruled out of scope for the VM (dart-lang/sdk#52106); #38315 open since 2019.
- **Dart 3.13's thread-ownership APIs do not help standalone** – `Isolate.pinToCurrentThread`/`Dart_SetCurrentThreadOwnsIsolate` are scoped to custom embedders; standalone `main_impl.cc` still parks thread 0, and pinning the main isolate aborts the VM. Verified against beta 3.13.0-282.1 – don't re-litigate this on the next SDK bump without re-probing.
- **A spawned macOS GUI child does not inherit launch activation** – it opens behind other windows until it calls `activateIgnoringOtherApps:` after its event loop starts.
- **iOS AOT objects are not device proof** – Flutter artifacts can emit arm64 iOS objects; standalone feasibility still needs a pinned runtime build, signing, and device execution.

## Isolates & Concurrency
<!-- Shelf-in-isolate, shell-process supervision, shutdown ordering. -->

- **Nested cleanup preserves server shutdown** – Put shell close and server-isolate shutdown in nested finally blocks; shell teardown errors must not leak the port or isolate.
- **Fatal async isolate errors can bypass cleanup** – Route them through a guarded supervisor path that closes server resources before acknowledging failure.
- **Kill safety needs both directions** – A parent SIGKILL leaves no chance to signal the child, so the shell self-terminates on stdin EOF; the parent separately watches the child's exit. Testing only the graceful path hides orphan processes.

## macOS Packaging
<!-- .app/.dmg layout, native lib placement, code signing (manual in v0.1). -->

- **Bundle identity inheritance was only verified in `Contents/MacOS/`** – a helper binary placed beside the Dart executable there is registered by LaunchServices under the bundle's name and identifier; `Contents/Helpers/` was not validated. The contract is undocumented by Apple with no shipping precedent for a headless parent plus GUI child, so CI must smoke Dock/Cmd+Tab/menu name, focus, and quit cascade on every supported macOS including betas (ADR-006).
- **Notarization needs the hardened runtime on every Mach-O in the bundle** – the shell helper and each dylib, not just the main executable.

## Assets & AOT Builds

- **Trellis AssetLoader is JIT-only** – `Isolate.resolvePackageUri` fails in AOT binaries on other machines; `tauriel build` must copy package assets/templates and load via filesystem/bundle paths.

## HTMX & SSE

- **htmx 4 SSE is fetch-based, not EventSource** – `pauseOnBackground: true` drops SSE when the webview is hidden (disable via `htmx.config.sse`); fetch basis enables iOS custom-scheme SSE.

## Security & Middleware

- **One security authority per concern around a mounted handler** – nested trellisCsrf instances 403 (both token schemes must pass); guest opt-out still needs exact slot order and explicit unsafe-route ownership for custom pre-mount slots (ADR-005).
- **trellis_shelf needs a method-class adapter** – it is cookie-mode only and recognizes four uppercase unsafe methods; canonicalize all unsafe methods into it, restore downstream spelling, and keep Tauriel's submitted-token contract header-only.

## Error Handling

- **Generic client errors still need server logs** – Catch boundaries must log context, error, and stack before returning safe production 500 bodies.

## Error Patterns
<!-- Log recurring errors. Deterministic errors → conclude immediately.
     Infrastructure errors → log, no conclusion until a pattern emerges. -->

| Error | Type | Conclusion |
|-------|------|------------|
| –     | –    | –          |

## Process & Tooling
<!-- Non-code knowledge: build steps, test prerequisites, workspace quirks. -->

- **Package name filters still compile all tests** – `dart test <package> --name ...` loads every package test file; use a file target during concurrent edits, then rerun package-wide.
- **Archive-test package-local templates** – Source-tree create tests can pass while Pub omits external files; keep scaffolds inside the package and smoke Pub's selected inventory.
