# Project Learnings

<!-- Organize by topic. Entries brief (1-2 sentences).
     Bar: "Would a competent developer with code and git access still get bitten?"
     Maintain: merge overlapping entries, remove stale knowledge, split large sections.
     Append via the `andthen:ops` skill (`update-learnings add` form). -->

## FFI & Native Interop
<!-- webview C lib bindings, ffigen quirks, dylib loading, memory ownership. -->

- _No learnings recorded yet._

## Isolates & Concurrency
<!-- Main-thread surrender (webview_run blocks the Cocoa loop), Shelf-in-isolate, shutdown ordering. -->

- _No learnings recorded yet._

## macOS Packaging
<!-- .app/.dmg layout, native lib placement, code signing (manual in v0.1). -->

- _No learnings recorded yet._

## Assets & AOT Builds

- **Trellis AssetLoader is JIT-only** – `Isolate.resolvePackageUri` fails in AOT binaries on other machines; `tauriel build` must copy package assets/templates and load via filesystem/bundle paths.

## HTMX & SSE

- **htmx 4 SSE is fetch-based, not EventSource** – `pauseOnBackground: true` drops SSE when the webview is hidden (disable via `htmx.config.sse`); fetch basis enables iOS custom-scheme SSE.

## Security & Middleware

- **One security authority per concern around a mounted handler** – nested trellisCsrf instances 403 (both token schemes must pass); trellisSecurityHeaders overwrites per-key (ADR-005).
- **trellis_shelf is cookie-mode only** – no header-only CSRF or meta-tag delivery; S06's WKWebView contingency is an upstream patch, not config.

## Error Patterns
<!-- Log recurring errors. Deterministic errors → conclude immediately.
     Infrastructure errors → log, no conclusion until a pattern emerges. -->

| Error | Type | Conclusion |
|-------|------|------------|
| –     | –    | –          |

## Process & Tooling
<!-- Non-code knowledge: build steps, test prerequisites, workspace quirks. -->

- _No learnings recorded yet._
