# AndThen Studio Desktop Spike – Definition (v0.1 Re-spec Input)

**Status**: Defined 2026-09-29, not started.
**Question**: Can an existing Shelf + Trellis + HTMX app that was not built on Tauriel run in a Tauriel macOS window through `app.mount(handler, security: MountSecurity.guest)`, with its behaviour unchanged, and which Tauriel v0.1 APIs are missing or in the way?
**Consumer**: AndThen Studio (`/Users/tobias/Repos/Libs/andthen-studio`), the first real Tauriel consumer outside this repo.
**Feeds**: the re-specs of S09/S10 (`tauriel run`) and S11 (`tauriel build`), plus any `tauriel_core` API gap found. It does not gate them. It exists to surface gaps before they are re-specced.

## Why Now

1. The v0.1 CLI stories (S09–S11) are skipped and need re-specs. A real consumer shows which host APIs they must cover beyond the todo template.
2. Studio already matches Tauriel's model: Dart + Shelf + Trellis + HTMX with SSE, bound to `127.0.0.1` only (`apps/andthen_studio/lib/src/server.dart:158`). Its routed handler is already separate from its bind (`studioHandler`, `server.dart:169`).
3. Guest mode was built for this shape: Tauriel enforces the loopback bind, and the mounted app owns CSRF, headers and errors (`packages/tauriel_core/lib/src/app.dart:182`). No real app has used it yet.

## Verdict Contract

The spike ends with an explicit verdict per proof point and an overall verdict, per DECISIONS.md "Spike stop conditions" (outcome-based, no wall-clock timebox):

- `VALIDATED` – P1–P6 pass using only Tauriel's public API. Workarounds are allowed if they live in Studio's desktop entry point.
- `REFUTED` – a proof point cannot pass without changing Tauriel's architecture (ADR-004 transport seam, ADR-006 process model).
- `INCONCLUSIVE` – a prerequisite was missing or the run ended without a verdict.

The gap list (P7) is required whatever the verdict.

## Prerequisites

- Studio runs on Trellis `^0.11.0`. `tauriel_core` pins `trellis: ^0.11.0` and Studio pinned `^0.10.2`, so pub cannot resolve both until Studio is bumped. The bump, together with Studio's htmx 2.0.8 → 4.0.0 migration, is done on Studio branch `feat/htmx4` (2026-09-29, uncommitted at time of writing). The spike runs on that branch. Studio's push stream is still `GET /events`, now as unnamed `<hx-partial>` messages consumed by `hx-sse:connect`, so P3's `/events` collision stands.
- Studio resolves `tauriel_core` and `tauriel_ffi` through `pubspec_overrides.yaml` path overrides, since neither is published.
- The signed `tauriel_shell` for the host architecture is present (`packages/tauriel_ffi/native/macos-*/`).

## Proof Points

- **P1 – Desktop entry point.** A throwaway `bin/andthen_studio_desktop.dart` in Studio calls `Tauriel.run(config: AppConfig(...), setup: ...)`. The async setup builds Studio's `LiveRefresh`, agent runtime and `studioHandler` inside Tauriel's server isolate, wraps it in Studio's own middleware (host allowlist, CSP), and mounts it with `MountSecurity.guest`. Launched from a terminal with `dart run`, the window opens on Studio's home page for a real project.
- **P2 – Bound port.** Studio's host allowlist and handler read the bound port through a getter (`boundPort`). Tauriel's `setup` runs before `app.serve()` binds (`packages/tauriel_core/lib/src/runtime.dart:198`), and `TaurielApp` does not expose the port. Record whether a fixed `AppConfig(port: ...)` is enough, or whether Tauriel must expose the bound port to setup.
- **P3 – SSE ownership.** Tauriel always installs its own `GET /events` ahead of the mount (`app.dart:161`), which shadows Studio's stream. Route Studio's handler into `TaurielRouteSlot.events` with `setRouteHandler` (guest mode requires an `ownsUnsafeRequest` matcher). Prove that a watched-file edit refreshes the matching region in WKWebView without a reload, and that the stream reconnects after the connection drops.
- **P4 – Route collisions.** Studio serves `/assets/<name>` (`apps/andthen_studio/lib/src/routes.dart:80`), the same prefix as Tauriel's framework-assets slot, which sits ahead of the mount. Prove every Studio asset loads (htmx, SSE extension, Stimulus, highlight.js, fonts, CSS). Record whether Tauriel's 404 falls through the cascade or blocks, and check that nothing under `/command/*` collides.
- **P5 – Security composition.** Each Studio mutation route checks `HX-Request: true` itself (seven checks, e.g. `server.dart:1400`), with no CSRF token. Prove that under guest mode a Studio POST succeeds, a POST without the header is still rejected, Tauriel neither demands its own token nor strips headers, and Studio's CSP and Host allowlist still apply.
- **P6 – Lifecycle and WKWebView behaviour.**
  - Cmd+Q while an agent run is active terminates the `claude`/`codex` child, stops the file watcher, and frees the port.
  - `navigator.clipboard` (`templates/notes.js`) and the `sandbox="allow-scripts"` iframes with hash CSP (`templates/embed.html`) work in WKWebView.
  - List the Studio flows that need back/forward, reload, find or multiple tabs, none of which the bare window provides.
- **P7 – Gap list.** Every workaround and missing API, each classed as: v0.1 blocker (fix before release), S10/S11 input (belongs in the re-spec), or v0.2+.

## Constraints and Non-Goals

- Launch from a terminal only. That passes the project path and the user's PATH (`git`, `gh`, `claude`, `codex`) to Studio. Finder launch, folder picking and PATH recovery need a `.app` (S11) and stay out of scope. Record them in P7.
- No `.app` or `.dmg` packaging, no hot reload, no Windows/Linux.
- No migration of Studio onto Tauriel's page and command layer (`app.page`, `app.command`, `app.refresh`).
- No Tauriel code changes during the spike. Record needed changes in P7.
- The spike code lives on a throwaway Studio branch cut from `feat/htmx4`, and merges only by separate decision. Evidence goes to `docs/research/andthen-studio-desktop-spike-<date>.md` in this repo.

## Watch Items (re-check at spike start)

- htmx 4.0.0 final shipped 2026-08-28, but Tauriel vendors `4.0.0-beta4` (`packages/tauriel_components/assets/VENDORS.md`). Studio's guest pages load Studio's own htmx, so the spike does not depend on Tauriel's copy. Moving Tauriel to 4.0.0 final is a separate decision.
- ADR-006 release gates (bundle identity, notarization, TCC) are unowned. The spike does not exercise them, because a terminal launch attributes TCC prompts to the terminal, not the app.
