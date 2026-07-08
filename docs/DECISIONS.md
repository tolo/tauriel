# Decisions

<!-- Maintenance:
     - The `andthen:architecture` skill in `--mode trade-off` auto-registers
       ADRs (appends to Current ADRs; moves prior rows to Superseded on
       supersession). Idempotent on ADR ID.
     - "Still Current" captures load-bearing choices that don't warrant a full
       ADR. Promote via `--mode trade-off` if the choice becomes contested.
     - Status enum (Current ADRs): Proposed | Accepted | Deprecated.
       Superseded decisions move to the dedicated table; Rejected decisions
       stay only in the ADR file itself (not indexed). -->

## Current ADRs

| ID | Title | Status | Scope |
|----|-------|--------|-------|
| [ADR-001](adrs/001-isolate-boundary-design.md) | Isolate boundary — app constructed in server isolate via top-level entrypoint | Proposed | `tauriel_core`/`tauriel_ffi` lifecycle + dev hot reload |
| [ADR-002](adrs/002-native-library-distribution.md) | Native layer — webview C lib + pre-built signed dylibs | Proposed | macOS shell, `tauriel_ffi` packaging |
| [ADR-003](adrs/003-asset-resolution-strategy.md) | Asset & template resolution — composite resolver + Trellis loaders | Proposed | `tauriel_core` assets, `tauriel build`, Trellis templates |
| [ADR-004](adrs/004-transport-seam.md) | Transport seam — the Shelf Handler is the abstraction | Proposed | `tauriel_core` HTTP/SSE surface, future iOS shell |

## Superseded

<!-- Move prior rows here when a new ADR supersedes them. Never delete –
     the lineage is load-bearing context for agents reading the codebase. -->

| Prior Decision | Superseded By | Notes |
|----------------|---------------|-------|
| – | – | – |

## Still Current

<!-- Load-bearing decisions that don't warrant a full ADR. -->

- **HTTP-as-IPC**: HTMX + SSE over localhost Shelf is the IPC; no custom JS↔native bridge. Dart has Shelf, so unlike Rust/Tauri no bridge is needed.
- **Pure Dart**: no Flutter, Node.js, or npm — AOT binary + OS webview. Defining product constraint.
- **Vendored frontend assets**: HTMX + Shoelace bundled in `tauriel_components`; no CDN, no runtime internet.
- **macOS-first**: v0.1 ships macOS only via the webview C lib; Windows/Linux follow via the same lib.
- **CSRF + loopback binding**: random token at startup, validated on POST; server bound to 127.0.0.1.

## Pending

<!-- ADR briefs under docs/adrs/ awaiting trade-off analysis (status "Pending analysis").
     Run `andthen:architecture --mode trade-off` to resolve each into a finalized ADR. -->

- [ADR-005 brief](adrs/005-brief-security-composition-mounted-handler.md) — Security middleware
  composition around a mounted external handler (added 2026-07-05, from DartClaw R6,
  `docs/specs/dartclaw-host-app-requirements.md`). Joint decision with DartClaw; **must resolve
  before plan story S06 executes**. Loopback binding is a fixed point, not part of the analysis.

Briefs 001–003 were resolved by trade-off analysis on 2026-06-12 (see Current ADRs;
the `*-brief-*.md` files remain as historical ADR inputs). Trade-off artifacts:
`docs/research/tauriel-v0.1-adrs/` + report `docs/research/tauriel-v0.1-adrs-architecture-claude-2026-06-12.md`.
