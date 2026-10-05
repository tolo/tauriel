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
| [ADR-005](adrs/005-security-composition-mounted-handler.md) | Mount-slot security — per-concern-typed `MountSecurity`, coarse-valued in v0.1 (`baseline` default / `guest` opt-out) | Accepted | S01 mount slot + S06 FR7 composition, DartClaw R6 |
| [ADR-006](adrs/006-shell-process-composition.md) | Shell process composition — Dart process is parent, spawns a signed native `tauriel_shell` child that owns OS thread 0 | Accepted | S07 macOS shell, `tauriel_ffi`, `tauriel build`; amends ADR-001/ADR-002 |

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
- **Vendored frontend assets**: htmax (HTMX 4, pinned at 4.0.0 final since 2026-10-05, previously 4.0.0-beta4) + Web Awesome Core bundled in `tauriel_components`; no CDN, no runtime internet. (Corrected 2026-07-31: this row said "Shoelace", superseded by the FR11 pin below.)
- **Vendored assets are committed to git, not fetched at build time**: the runtime subtree lives in the repo under version control. Reconsidered 2026-07-31 and kept. Rationale: (1) the assets must reach every end user's `.app`, so build-time fetch would put a permanent network dependency on every Tauriel app developer and every downstream CI run, not just on this repo; (2) the upstream source is registry.npmjs.org, so fetching it at build time is an npm-registry dependency even with no npm CLI — the constraint this project is built around; (3) `tauriel_components` publishes to pub.dev, where assets ship inside the package tarball regardless, so removing them from git would not stop distribution, only make the published bytes untraceable to a commit — a strict loss of the auditability the Never-rule names. Cost is small and was measured: the runtime subtree is 2.9 MB raw but ~0.35 MB compressed, against a 1.6 MiB full-history pack. Diff noise is handled by `.gitattributes` (`linguist-vendored -diff`), not by untracking. Reversing this is an ADR, not a `.gitignore` edit — it touches ADR-003, FR11, and both frontend Never-rules.
- **macOS-first**: v0.1 ships macOS only via the webview C lib; Windows/Linux follow via the same lib.
- **CSRF + loopback binding**: trellis_shelf CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request regardless of transport — never POST-only, never loopback-trust-alone (ADR-004 discipline rule 1); server bound to 127.0.0.1 only. Reconciles the row with the rebooted PRD FR7 and ADR-004 (drift noticed by S06 preflight detection).
- **Webview pinned to the local origin**: the webview always loads the local seam origin, never a remote URL (ADR-004 discipline rule 4). Remote-rendered UI and remote/CDN assets reach the webview only through a Dart-side handler that fetches upstream (proxy), keeping one origin for CSRF/CSP/cookies. Widening CSP to load an external origin directly is an explicit, allowlisted per-app opt-out (ADR-005), not the default.
- **Component library pin (FR11)**: Web Awesome Core pinned exactly at 3.10.0 (MIT) — vendor the built Core dist assets in tauriel_components with provenance/license/upgrade metadata in VENDORS.md; Pro assets are never vendored. Shoelace 2.x (sunset upstream) and base-CSS remain fallbacks only if the pin fails in practice. Decided 2026-07-08 (preflight interview; research confirmed WA Core 3.x GA, MIT explicitly permits offline vendoring, clean Core/Pro license boundary, npm-free asset acquisition).
- **macOS bundle identity (FR10)**: tauriel build derives packaging identity from the app's pubspec.yaml: CFBundleVersion from version; executable and <App> output name from name; CFBundleName from optional tauriel: displayName key (defaults to name); CFBundleIdentifier from tauriel: bundleId key, defaulting to com.tauriel.<name> with a loud build warning to set a real reverse-DNS id before distributing. Runtime AppConfig carries no packaging identity. Decided 2026-07-08 (preflight interview).
- **iOS is a v0.2 commitment; deep spike VALIDATED**: iOS moved from spike-gated backlog to a hard v0.2 commitment (user decision 2026-07-10). The S12 spike's `INCONCLUSIVE`/defer (2026-07-10) was superseded by the iOS deep spike, `VALIDATED` on a physical device 2026-07-11: static `dart_engine` AOT embedding, `WKURLSchemeHandler` as primary transport, loopback as fallback, public entropy hook. v0.2 iOS stories are planned against `docs/specs/0.2/ios-deep-spike.md` and must carry its carry-forward acceptance criteria. Planning sources reconciled 2026-09-02.
- **ADR-006 release gates owned; signing identity**: the Tauriel maintainer owns the three ADR-006 release gates and agents execute them; gates 1 (bundle-identity smoke) and 2 (Developer ID–signed, notarized test app) block v0.1, gate 3 (permission-prompt attribution) rides on the v0.2 notifications story. Tauriel's test apps are signed as Leafnode AB (team `94MKPE75NK`). Plan in ADR-006 → Validation Gates. Decided 2026-10-05.
- **Opt-in notarization in `tauriel build` (FR10)**: v0.1 keeps ad-hoc signing as the default but adds an opt-in Developer ID signing and notarization path, because macOS 15 removed the right-click → Open bypass, so a recipient of an ad-hoc build must use System Settings → Privacy & Security → Open Anyway. The first-launch guidance changes to match. App developers sign with their own Developer ID; Tauriel's job is a notarizable bundle. Supersedes FR10's and S11's "notarization stays manual/out of scope" (PRD and S11 text update with the S11 re-spec). Decided 2026-10-05.
- **Spike stop conditions (FR13/FR14)**: Outcome-based, not wall-clock: spikes are agent-executed, run to evidence-completion, and must record an explicit verdict — VALIDATED / REFUTED / INCONCLUSIVE. The FR13 restart-only downgrade and FR14 iOS-defer defaults fire on a recorded INCONCLUSIVE or on a spike run ending without a verdict, not on time expiry. Supersedes the PRD's 'timebox set at planning time' wording in FR13/FR14 (PRD text update pending). Decided 2026-07-08 (preflight interview).

## Pending

<!-- ADR briefs under docs/adrs/ awaiting trade-off analysis (status "Pending analysis").
     Run `andthen:architecture --mode trade-off` to resolve each into a finalized ADR. -->

- _None._

Briefs 001–003 were resolved by trade-off analysis on 2026-06-12 (see Current ADRs;
the `*-brief-*.md` files remain as historical ADR inputs). Trade-off artifacts:
`docs/research/tauriel-v0.1-adrs/` + report `docs/research/tauriel-v0.1-adrs-architecture-claude-2026-06-12.md`.
Brief 005 was resolved by trade-off analysis on 2026-07-08 (see Current ADRs). Trade-off artifacts:
`docs/research/adr-005-security-composition/` + report `docs/research/security-composition-mounted-handler-architecture-claude-2026-07-08.md`.
