# Project State

Last Updated: 2026-10-05

## Current Phase

Phase: Phase 4: Feasibility and release readiness
Status: At Risk

## Active Stories

<!-- When a plan.json governs (has undone stories), Active Stories derive from it on read.
     Otherwise one row per in-progress story (Owner = who is executing it). -->

| Story | Owner | Status | FIS | Notes |
|-------|-------|--------|-----|-------|

## Recently Completed

- **AndThen Studio desktop spike** (2026-10-05): `VALIDATED` – Studio runs unchanged in a Tauriel macOS window through `MountSecurity.guest`, with no ADR-004/ADR-006 change. Two v0.1 blockers in `tauriel_core` (B1, B2) and S10/S11 inputs I1–I7. Evidence: `docs/research/andthen-studio-desktop-spike-2026-10-05.md`; spike code on Studio branch `spike/tauriel-desktop` (`c112490`, unmerged).
- **htmx 4.0.0** (2026-10-05): vendored bundle moved from `4.0.0-beta4`, byte-identical to upstream; `tauriel.js` follows the renamed SSE reconnect event, guarded by a bundle test. Starter drops dead `hx-ext`, clears the add form on success, ships a favicon.
- **Windows/Linux host spike** (2026-09-28, committed 2026-10-05): ADR-006 composition `VALIDATED` on Ubuntu (Wayland, X11) and Windows 11, ARM64 only. Evidence: `docs/research/windows-linux-host-spike-2026-09-28/`.
- **iOS deep spike planning reconciliation** (2026-09-02): spike spec, ROADMAP, ADR-004, and DECISIONS state the `VALIDATED` result.
- Previous: S07, ADR-006, iOS deep spike, S12, S08, S06, S05.

## Blockers

- _None._

## Recent Decisions

<!-- Key decisions from the last 1-2 sessions. Move older items to docs/DECISIONS.md. -->

- **htmx pinned at 4.0.0 final** (2026-10-05): replaces the `4.0.0-beta4` pin; recorded in `docs/DECISIONS.md` → Vendored frontend assets.
- **ADR-006** (2026-07-31): shell process composition – Dart parent, signed native shell child. Standing release gates: multi-macOS bundle-identity CI smoke including betas; Developer-ID-signed and notarized probe; TCC attribution verification.
- See `docs/DECISIONS.md` → Still Current (HTTP-as-IPC, pure Dart, vendored assets, macOS-first, CSRF).

## Next Steps

1. Fix the Studio spike's v0.1 blockers in `tauriel_core`: B1, a guest mount's 404/405 is replaced by Tauriel's fallback (a 403 for POSTs) because `_buildGuestSecurityHandler` ends in a catch-all after the mount; B2, no supported teardown hook for resources `setup` creates, so guest child processes leak on quit.
2. Re-spec S09/S10/S11 with spike inputs I1–I6 (bound port, shell navigation policy, launch environment, workspace asset resolution, unused `AppConfig.initialPage`, events-slot CSP) and the Windows/Linux parent-watch and UI-thread-close rules. S11 must also reconcile its bundle spec with `Contents/MacOS/tauriel_shell`. Regenerating `plan.json` moves it off `schemaVersion: 1`, which Studio cannot read.
3. Decide an owner for ADR-006's bundle-identity, notarization, and TCC release gates; S11 is skipped and no CI exists.
4. Plan v0.2 iOS stories against the VALIDATED deep-spike evidence.
