# Project Learnings

<!-- Organize by topic. Entries brief (1-2 sentences).
     Bar: "Would a competent developer with code and git access still get bitten?"
     Maintain: merge overlapping entries, remove stale knowledge, split large sections.
     Append via the `andthen:ops` skill (`update-learnings add` form). -->

## FFI & Native Interop
<!-- webview C lib bindings, ffigen quirks, dylib loading, memory ownership. -->

- **Standalone Dart cannot own AppKit's main thread** – JIT and AOT run Dart on worker threads; pure FFI cannot call Webview or dispatch onto Dart's blocked process main thread.
- **iOS AOT objects are not device proof** – Flutter artifacts can emit arm64 iOS objects; standalone feasibility still needs a pinned runtime build, signing, and device execution.

## Isolates & Concurrency
<!-- Main-thread surrender (webview_run blocks the Cocoa loop), Shelf-in-isolate, shutdown ordering. -->

- **Nested cleanup preserves server shutdown** – Put shell close and server-isolate shutdown in nested finally blocks; shell teardown errors must not leak the port or isolate.

## macOS Packaging
<!-- .app/.dmg layout, native lib placement, code signing (manual in v0.1). -->

- _No learnings recorded yet._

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
