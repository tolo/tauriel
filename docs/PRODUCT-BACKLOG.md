# Product Backlog

> Requirements registry with stable IDs for traceability. v0.1 user stories (US01–US12) are specified in `docs/specs/tauriel-v0.1/prd.md`; promote them into REQ-IDs here as backlog grows beyond v0.1.

## Validated
<!-- Requirements confirmed and accepted for implementation. -->

| REQ-ID  | Description | Priority | Stories | Status |
|---------|-------------|----------|---------|--------|
| REQ-001 | v0.1 MVP — create/run/build macOS app with commands, SSE, HTMX, Shoelace | Must | US01–US12 (see PRD) | In Progress |

## Active (Under Discussion)
<!-- Requirements being refined or awaiting validation. -->

| REQ-ID  | Description | Priority | Open Questions |
|---------|-------------|----------|----------------|
| REQ-0XX | –           | –        | –              |

## Out of Scope
<!-- Explicitly excluded (from PRD v0.2+). Prevents scope creep. -->

- macOS menu bar / system tray; Windows (WebView2) and Linux (webkit2gtk) shells
- Flutter shell fallback, hot reload, plugin system, multi-window, WebSocket channel
- Auto-updater, custom protocol handler, compile-time asset embedding
- Leafy templating (`dart-leaf`), mobile (iOS/Android), automated code signing
