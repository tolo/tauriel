# Product Backlog

> Requirements registry with stable IDs for traceability. v0.1 user stories (US01–US16) are specified in `docs/specs/tauriel-v0.1/prd.md`; promote them into REQ-IDs here as backlog grows beyond v0.1.

## Validated
<!-- Requirements confirmed and accepted for implementation. -->

| REQ-ID  | Description | Priority | Stories | Status |
|---------|-------------|----------|---------|--------|
| REQ-001 | v0.1 MVP (rebooted 2026-06-12) – create/run/build macOS app with commands, SSE push, Trellis templates, HTMX 4, dev hot reload | Must | US01–US16 (see PRD) | In Progress |

## Active (Under Discussion)
<!-- Requirements being refined or awaiting validation. -->

| REQ-ID  | Description | Priority | Open Questions |
|---------|-------------|----------|----------------|
| REQ-0XX | –           | –        | –              |

## Out of Scope
<!-- Explicitly excluded (from PRD v0.2+). Prevents scope creep. -->

- macOS menu bar / system tray; Windows (WebView2) and Linux (webkit2gtk) shells
- iOS shell delivery (v0.2, gated on the iOS feasibility spike); Android
- Flutter shell fallback, plugin system, multi-window, WebSocket channel
- Auto-updater, custom protocol handler, compile-time asset embedding
- Path configuration + bridge components (v0.2 conventions), automated code signing / notarization
