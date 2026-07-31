# Project State

Last Updated: 2026-07-10

## Current Phase

Phase: Phase 4: Feasibility and release readiness
Status: At Risk

## Active Stories

<!-- When a plan.json governs (has undone stories), Active Stories derive from it on read.
     Otherwise one row per in-progress story (Owner = who is executing it). -->

| Story | Owner | Status | FIS | Notes |
|-------|-------|--------|-----|-------|
| –     | –     | –      | –   | –     |

## Recently Completed

- **S12 – iOS feasibility spike** (2026-07-10): Recorded `INCONCLUSIVE` device feasibility, retained supporting arm64 AOT and Shelf/SSE evidence, and deferred iOS outside committed roadmap phases.
- **S08 – Create command and todo template** (2026-07-10): Added deterministic safe scaffolding, local dependency overrides with real resolution smoke coverage, and a browser-validated todo starter demonstrating Commands, Trellis fragments, SSE refresh/named updates, permanent filter state, and offline vendored assets.
- **S06 – Security baseline** (2026-07-09): Added transport-blind `trellis_shelf` CSRF and headers, verified WKWebView cookie delivery, protected every unsafe method, and composed baseline/guest mounts per ADR-005.
- Previous: S05 – Asset resolver and frontend bundle.

## Blockers

- S07: native smoke SIGTRAPs in AppKit because standalone Dart does not own macOS's process main thread; see `docs/research/s07-macos-main-thread-blocker.md`.

## Recent Decisions

<!-- Key decisions from the last 1-2 sessions. Move older items to docs/DECISIONS.md. -->

- See `docs/DECISIONS.md` → Still Current (HTTP-as-IPC, pure Dart, vendored assets, macOS-first, CSRF).
