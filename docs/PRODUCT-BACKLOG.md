# Product Backlog

> Requirements registry with stable IDs for traceability. v0.1 user stories (US01–US16) are specified in `docs/specs/0.1/prd.md`; promote them into REQ-IDs here as backlog grows beyond v0.1.

## Validated
<!-- Requirements confirmed and accepted for implementation. -->

| REQ-ID  | Description | Priority | Stories | Status |
|---------|-------------|----------|---------|--------|
| REQ-001 | v0.1 MVP (rebooted 2026-06-12) – create/run/build macOS app with commands, SSE push, Trellis templates, HTMX 4, dev hot reload | Must | US01–US16 (see PRD) | In Progress |
| REQ-002 | Mount an externally-built Shelf handler through the transport seam, with security-middleware composition per ADR-005 (DartClaw R1/R6, 2026-07-05) | Must (v0.1) | S01, S06 | Planned |

## Active (Under Discussion)
<!-- Requirements being refined or awaiting validation. -->

| REQ-ID  | Description | Priority | Open Questions |
|---------|-------------|----------|----------------|
| REQ-003 | Native notifications: post/update/withdraw with identifier, click-through callback with deep-link payload (macOS `UNUserNotificationCenter`; DartClaw R2) | Should (v0.2) | ObjC shim vs webview C lib extension; callback delivery into the server isolate |
| REQ-004 | Tray / menu-bar status item with dynamic title/icon and native menu; app alive with window closed (DartClaw R3; already sketched for v0.2) | Should (v0.2) | Conflicts with v0.1 window-close-terminates lifecycle (FR1/S01) – v0.2 lifecycle change, not just a status item |
| REQ-005 | Deep links / custom URL scheme registration with cold-start and running-app callback (DartClaw R4) | Should (v0.2) | Travels with REQ-003 (notification click-through depends on it); was PRD v0.2+ out-of-scope – roadmap slot granted 2026-07-05 |
| REQ-006 | Secure storage primitive: Keychain-backed `read/write/delete(key)` (Security.framework FFI; DartClaw R5) | Should (v0.2) | Per-app keychain access group sufficient? |
| REQ-007 | SSE resilience hooks: shell-level wake-from-sleep / network-change events via registered Dart callback or injected JS event (DartClaw R8) | Could (v0.2+) | Callback vs JS-event delivery; overlap with S04 reconnect contract |
| REQ-008 | Hybrid remote-backed UI: ergonomic proxy route groups (a mounted handler that fetches HTML/assets upstream) + a per-app CSP external-origin allowlist for direct remote/CDN loads (2026-07-08; extends REQ-002, decided in ADR-005) | Should (v0.2) | Proxy helper (`shelf_proxy`-based) w/ streaming + caching-header + Range passthrough vs. leave to app code; CSP allowlist config shape; proxy-and-cache default vs. allowlist opt-in; framework-assets-stay-vendored boundary |

## Out of Scope
<!-- Explicitly excluded (from PRD v0.2+). Prevents scope creep. -->

- macOS menu bar / system tray (REQ-004, v0.2); Windows (WebView2) and Linux (webkit2gtk) shells
- iOS shell delivery (v0.2 commitment; deep spike `VALIDATED` 2026-07-11, see `docs/specs/0.2/ios-deep-spike.md`); Android
- Flutter shell fallback, plugin system, multi-window, WebSocket channel
- Auto-updater, custom protocol handler (REQ-005, v0.2), compile-time asset embedding
- Path configuration + bridge components (v0.2 conventions), automated code signing / notarization
