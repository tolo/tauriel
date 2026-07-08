# DartClaw Host-App Requirements — Input to Tauriel 0.1/0.2 Scoping

**Date**: 2026-07-04 · **Revised**: 2026-07-05 (architecture settled: app-hosted UI over the DartClaw API; remote-URL mode ask dropped)
**Source**: DartClaw app-track roadmap (`dartclaw-private/docs/specs/0.next-desktop-app/prd-brief.md`, `0.next-mobile-app/prd-brief.md`)
**Status**: Requirements input from the first flagship consumer — not a Tauriel decision document. Each item needs triage into 0.1 (still soft), 0.2, or later.

## Context

DartClaw plans a desktop app (macOS first) and later an iOS app, both as **full Tauriel applications**: Tauriel's local server hosts DartClaw's existing web UI layer (Trellis templates + HTMX endpoints — DartClaw is a Shelf + HTMX + SSE codebase, i.e. Tauriel's ideal tenant), while the app's Dart side talks to a running DartClaw server (localhost or remote/Tailscale) over its HTTP API + SSE. The webview always loads the Tauriel-local UI; there is **no remote-rendered mode**. A secondary *embedded* mode hosts the DartClaw runtime in-process behind the same seam.

## Requirements

### R1 — Mount an externally-built Shelf handler/router *(critical seam)*

`TaurielApp.buildHandler()` is currently internal-only (and still stubbed — good timing). DartClaw's app UI is an existing Shelf router (pages, HTMX fragment endpoints, SSE streams), not something rebuilt on Tauriel's command/page registry. Needed: `TaurielApp` accepts/mounts an externally-built `Handler` (or router) alongside — or instead of — its own registry, served through the same transport seam (ADR-004's "one transport-agnostic Handler" already points this way). The previously-requested remote-URL shell mode is **dropped**; loading a configurable remote URL is no longer a DartClaw requirement.

### R2 — Native notifications *(pull forward)*

An agent-runtime control plane is attention management; without native notifications the app has no reason to exist over a browser tab. Needed: post/update/withdraw notification with title/body/identifier, click-through callback into the app (ideally carrying a deep-link payload). macOS `UNUserNotificationCenter` via the existing FFI/dylib approach or a small ObjC shim.

### R3 — Tray / menu-bar item *(pull forward from v0.2)*

Status item with dynamic title/icon (aggregate state, e.g. "2 waiting"), simple native menu (open, quick actions, quit), independent of window visibility (app alive with window closed). Already sketched for v0.2 — DartClaw's desktop milestone effectively gates on it.

### R4 — Deep links / custom protocol handler *(currently out of scope)*

`dartclaw://session/<id>`-style URL scheme registration + a callback delivering the URL to the app (cold-start and running). Required for notification click-through and cross-app linking. Currently explicitly out of 0.1 scope — requesting a slot in 0.2.

### R5 — Secure storage primitive

Keychain-backed key-value store (`read/write/delete(key)`) for DartClaw server tokens. Small FFI surface (Security.framework); per-app keychain access group is enough.

### R6 — Security middleware composition with a mounted handler *(needs a joint ADR)*

Tauriel 0.1 bakes in a loopback single-user security baseline (CSRF on mutating methods, security headers, 127.0.0.1 binding). When an external handler is mounted (R1), that baseline must **compose** with the guest UI layer rather than double-apply or conflict: DartClaw's UI has its own expectations (its server-side stack normally applies auth/security middleware of its own; in-app, the API leg carries auth instead). Suggest: security middleware becomes a configurable layer around the mounted handler, with one side declared authoritative per concern (CSRF, headers, binding).

### R7 — iOS spike is on DartClaw's critical path (FR14 / s12)

With the UI app-hosted, the webview ↔ local-UI leg on iOS runs through the `WKURLSchemeHandler` transport (ADR-004) — including DartClaw's SSE-heavy surfaces (chat streaming, live status, workflow events). The s12 spike's streaming-SSE-through-scheme-handler question is therefore the load-bearing GO/NO-GO for DartClaw mobile; an early result materially affects DartClaw's roadmap. Also worth folding into the spike: background/foreground lifecycle effects on the local server isolate and on in-flight SSE responses. (The app ↔ DartClaw-server API/SSE leg is plain Dart HTTP and unaffected.)

### R8 — SSE resilience hooks *(nice-to-have)*

Shell-level events for wake-from-sleep / network-change so the app can proactively reconnect its API-side SSE and refresh the local UI. Could be as simple as invoking a registered Dart callback or injecting a JS event.

## Priority summary

| Req | Mode | Ask |
|---|---|---|
| R1 mount-external-handler seam | desktop+mobile | 0.1 (API shape now, while `buildHandler()` is a stub) |
| R6 security composition ADR | desktop+mobile | 0.1 (decide before the middleware hardens) |
| R2 notifications | desktop | 0.2 |
| R3 tray/menu-bar | desktop | 0.2 (already sketched) |
| R4 deep links | desktop+mobile | 0.2 |
| R5 secure storage | desktop+mobile | 0.2 |
| R7 iOS spike scope | mobile | 0.1 spike (extend scope) |
| R8 SSE resilience hooks | desktop+mobile | 0.2+ |
