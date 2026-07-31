# Project State

Last Updated: 2026-07-31

## Current Phase

Phase: Phase 4: Feasibility and release readiness
Status: On Track

## Active Stories

<!-- When a plan.json governs (has undone stories), Active Stories derive from it on read.
     Otherwise one row per in-progress story (Owner = who is executing it). -->

| Story | Owner | Status | FIS | Notes |
|-------|-------|--------|-----|-------|
| S07 – macOS webview shell and dylibs | – | spec-ready | `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md` | Sole remaining v0.1 story. Re-specced against ADR-006 on 2026-07-31 (7 scenarios, 7 tasks); ready to execute in a fresh session. |

## Recently Completed

- **ADR-006 – Shell process composition** (2026-07-31): Ratified Option 1 – the Dart process stays parent and spawns a signed native `tauriel_shell` child owning OS thread 0. Reconciled ADR-001, ADR-002, PRD FR1/FR6/FR13, CLAUDE.md, LEARNINGS, and the S07 FIS.
- **iOS deep spike** (2026-07-11): Full verdict `VALIDATED` on a physical device – Stage A (A1–A6) plus Stage B (B1–B4: release AOT on device, real Tauriel `Handler` streaming SSE through `WKURLSchemeHandler`, lifecycle/suspension, 565 ms median cold start in a 7.1 MB signed bundle) and a follow-on entropy-API hardening pass (C1–C5). Supersedes S12's `INCONCLUSIVE`.
- **S12 – iOS feasibility spike** (2026-07-10): Recorded `INCONCLUSIVE` device feasibility, retained supporting arm64 AOT and Shelf/SSE evidence. Superseded by the deep spike above.
- **S08 – Create command and todo template** (2026-07-10): Added deterministic safe scaffolding, local dependency overrides with real resolution smoke coverage, and a browser-validated todo starter demonstrating Commands, Trellis fragments, SSE refresh/named updates, permanent filter state, and offline vendored assets.
- **S06 – Security baseline** (2026-07-09): Added transport-blind `trellis_shelf` CSRF and headers, verified WKWebView cookie delivery, protected every unsafe method, and composed baseline/guest mounts per ADR-005.
- Previous: S05 – Asset resolver and frontend bundle.

## Blockers

- _None._ The S07 main-thread blocker is resolved by ADR-006; what remains is spec work, not an unknown.

## Recent Decisions

<!-- Key decisions from the last 1-2 sessions. Move older items to docs/DECISIONS.md. -->

- **ADR-006** (2026-07-31): shell process composition – Dart parent, signed native shell child. Standing release gates: multi-macOS bundle-identity CI smoke including betas; Developer-ID-signed and notarized probe; TCC attribution verification.
- **Vendored assets stay committed to git** (2026-07-31): reconsidered and kept; build-time fetch would push a network dependency onto every downstream app developer. Runtime subtree trimmed to 476 files / 2.9 MB and marked `linguist-vendored` in `.gitattributes`. See `docs/DECISIONS.md` → Still Current.
- See `docs/DECISIONS.md` → Still Current (HTTP-as-IPC, pure Dart, vendored assets, macOS-first, CSRF).

## Next Steps

1. Execute S07 in a fresh session (`andthen:exec-spec`): build the `tauriel_shell` helper, retarget `tauriel_ffi` from FFI window calls to process spawn/supervision.
2. Decide an owner for the release gates S07 explicitly defers. ADR-006's bundle-identity smoke and the notarized probe both need an assembled `.app`, which FR10/S11 builds — and **S11 is `skipped`**, so nothing currently schedules either. This repo also has no CI (`.github/` does not exist); the vendored native artifacts are hand-built per `packages/tauriel_ffi/native/README.md`, so "wired into CI" has no pipeline to wire into yet.
3. Plan v0.2 iOS stories against the now-VALIDATED deep-spike evidence.
