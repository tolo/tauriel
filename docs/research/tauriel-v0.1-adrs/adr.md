# ADR Index — Tauriel v0.1 Architecture Decisions (2026-06-12)

Canonical ADRs live in `docs/adrs/` (single source of truth; not duplicated here to avoid drift):

- [ADR-001 — Isolate Boundary Design](../../adrs/001-isolate-boundary-design.md) — Option D: app constructed in server isolate via top-level entrypoint
- [ADR-002 — Native Layer & Distribution](../../adrs/002-native-library-distribution.md) — Option A: webview C lib + pre-built signed dylibs
- [ADR-003 — Asset & Template Resolution](../../adrs/003-asset-resolution-strategy.md) — Option D: composite AssetResolver + Trellis loaders
- [ADR-004 — Transport Seam](../../adrs/004-transport-seam.md) — Option B: the Shelf Handler is the seam

All Status: Proposed. Registered in `docs/DECISIONS.md`.
