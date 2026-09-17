# Project State

Last Updated: 2026-09-02

## Current Phase

Phase: Phase 4: Feasibility and release readiness
Status: At Risk

## Active Stories

<!-- When a plan.json governs (has undone stories), Active Stories derive from it on read.
     Otherwise one row per in-progress story (Owner = who is executing it). -->

| Story | Owner | Status | FIS | Notes |
|-------|-------|--------|-----|-------|

## Recently Completed

- **iOS deep spike planning reconciliation** (2026-09-02): spike spec, ROADMAP, ADR-004, and DECISIONS now state the `VALIDATED` result; carry-forward acceptance criteria recorded in the spike spec; evidence bundle retained at `docs/research/ios-deep-spike-evidence/`. Review: `docs/specs/0.2/ios-deep-spike-mixed-review-codex-2026-08-06.md`.
- **S07 – macOS webview shell and dylibs** (2026-07-31): Added signed per-architecture native shell artifacts, process supervision, real window/kill smokes, and retired Dart-side webview FFI.
- **ADR-006 – Shell process composition** (2026-07-31): Ratified Option 1 – the Dart process stays parent and spawns a signed native `tauriel_shell` child owning OS thread 0.
- Previous: iOS deep spike, S12, S08, S06, S05.

## Blockers

- _None._

## Recent Decisions

<!-- Key decisions from the last 1-2 sessions. Move older items to docs/DECISIONS.md. -->

- **ADR-006** (2026-07-31): shell process composition – Dart parent, signed native shell child. Standing release gates: multi-macOS bundle-identity CI smoke including betas; Developer-ID-signed and notarized probe; TCC attribution verification.
- **Vendored assets stay committed to git** (2026-07-31): reconsidered and kept; build-time fetch would push a network dependency onto every downstream app developer. Runtime subtree trimmed to 476 files / 2.9 MB and marked `linguist-vendored` in `.gitattributes`. See `docs/DECISIONS.md` → Still Current.
- See `docs/DECISIONS.md` → Still Current (HTTP-as-IPC, pure Dart, vendored assets, macOS-first, CSRF).

## Next Steps

1. Decide an owner for ADR-006's bundle-identity, notarization, and TCC release gates; S11 is skipped and no CI exists.
2. Reconcile S11's bundle spec with `Contents/MacOS/tauriel_shell` before resuming it.
3. Plan v0.2 iOS stories against the now-VALIDATED deep-spike evidence.
