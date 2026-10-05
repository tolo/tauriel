# AndThen Studio Desktop Spike – Evidence (2026-10-05)

**Contract**: `docs/specs/0.1/andthen-studio-desktop-spike.md`
**Question**: Can an existing Shelf + Trellis + HTMX app that was not built on Tauriel run in a Tauriel macOS window through `app.mount(handler, security: MountSecurity.guest)`, with its behaviour unchanged, and which Tauriel v0.1 APIs are missing or in the way?
**Tauriel**: `feature/mvp` at `fdbc2cf` (htmx 4.0.0 vendored). No Tauriel code was changed.
**Studio**: branch `feat/htmx4` at `8c88925` (htmx 4.0.0, Trellis 0.11). Spike branch `spike/tauriel-desktop` at `c112490`, kept unmerged and unpushed.
**Host**: macOS 26.6.2 (Darwin 25.6.0), arm64, signed `tauriel_shell` from `packages/tauriel_ffi/native/macos-arm64/`.

## Verdict

**VALIDATED, with two v0.1 blockers in `tauriel_core`** (B1, B2 in the P7 table). P1–P6 pass using only Tauriel's public API, and every workaround lives in Studio's desktop entry point. Neither blocker needs a change to ADR-004 (transport seam) or ADR-006 (process model), so nothing is REFUTED.

"Behaviour unchanged" holds for everything Studio answers with a non-404/405 status. For 404 and 405 it does not (B1), and no entry-point workaround exists. That is the one place the guest contract ("guest owns CSRF, headers and errors") is not honoured today.

| Proof point | Verdict | One line |
|---|---|---|
| P1 Desktop entry point | PASS | `Tauriel.run` + async `setup` builds `LiveRefresh`, agent runtime and `studioHandler` in the server isolate; window opens on Studio's home for a real project. |
| P2 Bound port | PASS (workaround) | A fixed `AppConfig(port: N)` works; port 0 also works by reading `shelf.io.connection_info.localPort` on the first request. No Tauriel change required, one is recommended (I1). |
| P3 SSE ownership | PASS | `setRouteHandler(TaurielRouteSlot.events, …, ownsUnsafeRequest: (_) => false)` routes Studio's `/events`. A watched-file edit swaps the region in WKWebView with no reload; the stream reconnects after a drop and pushes resume. |
| P4 Route collisions | PASS with defect | All 24 Studio assets load (200, identical bytes). Names are disjoint from Tauriel's. Tauriel's 404 falls through the cascade and its final 404 replaces Studio's response (B1). Nothing under `/command/*` collides. |
| P5 Security composition | PASS with defect | A Studio POST with `HX-Request: true` succeeds with no Tauriel token; without the header Studio rejects it; Studio's Host allowlist and CSP still apply, including per-route hash CSP. A POST that Studio answers 404, or any unknown POST, becomes Tauriel's CSRF 403 (B1). |
| P6 Lifecycle and WKWebView | PASS (workaround) | Cmd+Q and window close both end the run, kill the agent child, stop the watcher and free the port, but only with a shutdown hook that Tauriel does not offer (B2). Clipboard and sandboxed hash-CSP iframes work. Back/forward, reload, find do nothing; external links navigate the only window away. |

## What was built

All in Studio, on the spike branch (`apps/andthen_studio/`):

- `bin/andthen_studio_desktop.dart` – the entry point. `Tauriel.run(config, setup)`; `setup` mirrors `serveStudio` minus the bind. It builds `startStudioLive`, `probeAgentEnvironment`, `createAgentRuntime`, `studioHandler`, then wraps it in Studio's own `hostAllowlist` and `contentSecurityPolicy` and mounts it as guest. Spike-only extras sit behind `--no-probe` and `--no-shutdown-hook`: a probe script injection, an SSE proxy that can drop connections, a command channel.
- `tool/desktop_probe.js` – external probe script (CSP blocks inline). Posts results to a throwaway `/__spike/result` route, which writes `SPIKE_LOG`.
- `tool/stubs/claude`, `tool/stubs/codex` – answer `--version`, log their PID, `exec sleep 600`.
- `tool/desktop_spike_run.sh`, `desktop_p6_scenario.sh`, `desktop_compare.sh`, `desktop_headers.sh` – runner, lifecycle matrix, standalone-vs-desktop diff, header dump.
- `tool/axcontrol.swift`, `windowinfo.swift`, `cgclick.swift` – window control and capture helpers (see Method notes).
- `pubspec_overrides.yaml` (force-added, normally gitignored) and two lines in `apps/andthen_studio/pubspec.yaml` (`tauriel_core: any`, `tauriel_ffi: any`).

Scratch project: a local clone of the Tauriel repo at `.agent_temp/project`, plus Studio's `docs/models/{architecture,domain}-model.json` copied in so the atlas has data. Studio never touched a real repo.

## P1 – Desktop entry point: PASS

`dart run bin/andthen_studio_desktop.dart <project>` opens the window on Studio's home (`home.jpg`). Fonts, CSS and layout are intact, so the asset path works end to end. The log shows `setup:` running in the `tauriel-server` isolate before the first request.

Notes for the real implementation:
- `setup` was a closure capturing a plain options object. `TaurielServerProcess.start` says "must be a top-level or static function", but a closure over sendable state spawns fine. This is the only channel for the project path and flags.
- Studio has no factory that returns a handler without binding. `serveStudio` binds its own server, so the entry point re-implements its ~25-line composition. Studio-side follow-up (I7), not a Tauriel gap.

Screenshots: `home.jpg`, `atlas.jpg`, `drawer.jpg`.

## P2 – Bound port: PASS (workaround)

Setup runs before `app.serve()`, so the port is unknown there (`runtime.dart:198`). Both options work:

1. **Fixed port.** `--port 7462` gives `AppConfig(port: 7462)`. The Host allowlist read 7462 and the full compare (below) passed. Downside: a collision is a hard error at bind time, which Tauriel already reports clearly.
2. **Port 0 plus socket read.** A middleware ahead of `hostAllowlist` sets `boundPort = request.context['shelf.io.connection_info'].localPort` on the first request (`port: read 62033 from connection_info` in the logs). This is the real accepted-socket port, so it cannot be spoofed through the `Host` header.

Recommendation (I1): expose the bound port to the setup closure, for example a `Future<int> app.boundPort`, so consumers do not depend on a Shelf context key.

## P3 – SSE ownership: PASS

Studio's handler is registered for `TaurielRouteSlot.events` and answers only `GET /events`; every other request gets a 404 and falls through. `ownsUnsafeRequest: (_) => false` satisfies the guest-mode validator. The mount is also set, because Studio serves every other path.

Run `run5` (`p3-live-refresh-run5.log`), atlas page open in WKWebView, one WKWebView page load throughout (`loadId at6oyv` never changes):

| Time | Event |
|---|---|
| 20:43:54.72 | edit of `docs/models/architecture-model.json` |
| 20:43:54.72 | SSE frame `<hx-partial hx-target="[data-live-region='embed-island@…']">` leaves the server |
| 20:43:54.73 | MutationObserver in WKWebView reports the `embed-island` and `notes-rail` regions swapped |
| 20:43:57.15 | spike drops the SSE connection |
| 20:43:57.56 | client reconnects (0.41 s), receives the initial refresh frames |
| 20:44:01.77 | second edit; frame pushed and swapped at 20:44:01.83, same `loadId` |

The region swap includes the sandboxed iframe, so P3 and P6's iframe check overlap.

The `/events` response carries Tauriel's CSP and header set instead of Studio's, because slot handlers are wrapped by `withHeadersAndErrors` (`headers.txt`, `### /events`). Harmless for an event stream; recorded as I6.

## P4 – Route collisions: PASS with defect

- **Assets.** All 24 entries of `studioAssetKeys` return 200 with the expected content types through `GET /assets/<name>` (`asset-matrix.txt`). The page renders with Studio's fonts and CSS, and htmx 4.0.0 plus the SSE extension run (`"htmx":"4.0.0"` in `env` probes).
- **Name overlap.** Tauriel's framework assets are `htmax.min.js`, `tauriel.css`, `tauriel.js`. None match Studio's names, so even when Tauriel's resolver finds files, nothing is shadowed.
- **Resolver in debug mode.** With `debug: true`, `/assets/htmax.min.js`, `tauriel.css`, `tauriel.js` returned 404. `PackageConfigAssetResolver` reads `<cwd>/.dart_tool/package_config.json`, which does not exist in a pub-workspace member, and `tauriel_components` is not a dependency of `tauriel_core` or `tauriel_ffi`, so it is not in Studio's package config at all (I4). Irrelevant for a guest that brings its own assets.
- **404 fall-through (the defect).** Tauriel's cascade treats any 404 or 405 from the mount as "not mine" and continues to `appAssets`, then a final `Response.notFound('Not Found')`. Shelf's `Cascade` returns that last response, so Studio's answer is discarded. The standalone-versus-desktop diff (`compare-standalone.txt`, `compare-desktop.txt`) shows exactly 10 differing cases out of 28, all of them 404 sources:

  | Request | Standalone Studio | In Tauriel |
  |---|---|---|
  | `GET /doc/nothere.md`, `/plan/nope`, `/plan/nope/story/S01`, `/board/…/context-map.json` | 404, styled HTML page | 404, plain `Not Found` |
  | `GET /assets/unknown.js`, `/events/x` | 404, Studio text | 404, Tauriel text |
  | `POST /actions/run` (unknown section, Studio 404) | 404 | **403** Tauriel CSRF failure |
  | `POST /nope`, `POST /command/foo` | 404 | **403** Tauriel CSRF failure |

  All 18 other cases (every 200 page, asset, the 400/403 Studio answers, `/actions/cancel`) match standalone Studio byte for byte after normalising port and agent version.
- **`/command/*`.** Studio defines no `/command/*` route (the one `hx-post="/command/save"` seen in a page is text inside `docs/PRODUCT.md`). No collision.

## P5 – Security composition: PASS with defect

Evidence in `headers.txt` and the compare files.

| Check | Result |
|---|---|
| POST with `HX-Request: true`, no Tauriel token (`/notes/add`, valid fields) | 200, note saved. Tauriel did not demand its token and did not strip `HX-Request`. |
| Same POST without the header | 403 `Notes mutations require a same-origin Studio request.` (Studio's own message). |
| Host spoof (`Host: evil.example:PORT`) | 403 `Rejected Host header.` (Studio's allowlist). |
| CSP on `/` and `/assets/*` | Studio's `default-src 'none'; script-src 'self'; …`. Tauriel adds none, because the mount is not wrapped in guest mode. |
| Per-route hash CSP on `/atlas/architecture/document` | Preserved (`script-src 'sha256-…'`, `sandbox`). |
| POST that Studio answers 404, or unknown POST | Tauriel CSRF 403. This is B1. |

## P6 – Lifecycle and WKWebView

### Quit and child termination

Run with the stub `claude` first on PATH. The stub satisfied the version probe and logged `pid`/`ppid`. A real agent was not used and no tokens were spent. The run was started with `POST /actions/run` (`HX-Request: true`, section Vision of `docs/PRODUCT.md`), which the stub holds open with `sleep 600`.

Cmd+Q and the window close button were driven without osascript, see Method notes. Cmd+Q is a pid-targeted key event; close is `AXUIElementPerformAction(AXPress)` on the window's close button.

| Run | Quit | Agent run | Shutdown hook | Parent gone after | Stub child | Port |
|---|---|---|---|---|---|---|
| `run8` | close | active | **off** | 5.57 s | **alive (orphaned)** | free |
| `run9` | close | active | on | 6.01 s | killed | free |
| `run17` | close | active | on | 5.55 s | killed | free |
| `run10` | Cmd+Q | active | on | 5.47 s | killed | free |
| `run11` | close | none | on | 0.49 s | n/a | free |
| `run12` | Cmd+Q | none | **off** | 5.44 s | n/a | free |

Files: `p6-run*.scenario.txt`, `p6-run8-nohook-tail.log`, `p6-run9-hook-tail.log`.

Reading:
- **Cmd+Q works** even though the shell has no app menu of its own. Contrary to the brief's expectation, no fallback to window close was needed. Both paths return `ShellExit.windowClosed` and enter the same `FfiShell` cleanup.
- **Without a hook, the agent child survives** (`run8`). `TaurielApp.close()` closes only the server, `EventBus` and renderer. Studio's `RunCoordinator` has no dispose-all, and the child is a separate process, so nothing kills it. The scratch stub had to be killed by hand.
- **The hook is a workaround on an implementation detail.** Tauriel has no public shutdown callback, so the entry point listens for the done event of `app.events.stream`, which `app.close()` emits, and then calls `coordinator.cancel(run.id)` and `live.close()`. It worked in every run, but it depends on `EventBus` closing the stream.
- **The 5 s is Tauriel's isolate kill.** `TaurielServerProcess._shutdown` waits 5 s for the isolate to exit, then `isolate.kill`. Without the hook, the live watcher keeps the isolate alive (`run12`: 5.44 s). With the hook and no request in flight it exits in 0.49 s (`run11`). With an agent request in flight, its 30 s wait timer keeps the isolate alive, so the kill fires (`run9`, `run10`). In all cases the process exits and the port is free.
- **Watcher.** `live.close()` logs `shutdown: live closed`; the whole process exits right after, so no watcher outlives it.
- **Ctrl-C / SIGINT** to the Dart parent also runs the hook and exits cleanly (`p6-sigint-run1.log`).

### Clipboard

`templates/notes.js` `copy()` calls `navigator.clipboard.writeText` after a fetch. In WKWebView it works both with a real pointer gesture and with a synthetic click:

- Real gesture: a coordinate click with the shell frontmost opened the Notes drawer, a second click on "Copy notes" ran `copy()`. The probe saw `click … "trusted":true` then `clipboard writeText ok length 89`, the page showed "Copied. No agent was called.", and `pbpaste` returned the notes payload (`p6-trusted-click-run14.log`, `drawer.jpg`).
- Synthetic click (`isTrusted:false`) also succeeded (`p6-clipboard-run13.log`), and a bare `writeText` with no gesture succeeded too. `navigator.clipboard` is present and `isSecureContext` is true for `http://127.0.0.1`.
- `readText` was not exercised.

### Sandboxed iframes with hash CSP

`/atlas/architecture` embeds `<iframe sandbox="allow-scripts" src="/atlas/architecture/document">` whose document carries a `script-src 'sha256-…'` policy. It renders fully and interactively in WKWebView (`atlas.jpg`). No `securitypolicyviolation` event fired in the parent, and the parent cannot read the frame (`contentDocument` is null, the expected opaque origin). The island also re-rendered live after a model edit (P3). Not exercised: the iframe-to-parent `postMessage` path (`receiveAtlasMessage` in `notes.js`), because it needs a click inside the canvas.

### Studio flows that need navigation chrome the bare window lacks

Probed with the shell frontmost: Cmd+[ (back) and Cmd+R (reload) had no effect and Cmd+F opened no find bar. Only Cmd+Q and the close button act.

- **Back/forward.**
  - `walkthrough.js` writes step, tab and node state with `history.pushState` (lines 420 and 460), so the Back button is how a reader steps through a tour. No page-level back control exists.
  - `agent_run.js:19` calls `location.assign(result.href)` when a producer run finishes, moving the reader from the page they were on to the produced walkthrough. Returning needs Back.
  - `document.js` and `board.js` switch `history.scrollRestoration` between manual and auto and rely on in-page `#hash` deep links (`document.js:75,157`).
- **Reload.** Studio pages are server-rendered with live regions, so reload is rarely needed, but a stale or errored page has no way to refresh except navigating.
- **Find.** Long Markdown documents, review reports and the walkthrough diff views have no in-page search.
- **Multiple tabs/windows.** Studio uses no `target=_blank` or `window.open`, so none is required.
- **External links.** Studio's sanitised Markdown keeps `https://` links. Navigating the webview to one (probe `goto https://example.com/`, `external-nav.png`) replaces Studio with that site in the only window, with no back, no URL bar and no way to return except quitting. The shell has no navigation policy (I2).

## P7 – Gap list

Class legend: **B** = v0.1 blocker (fix before release), **I** = S10/S11 input (belongs in the re-spec), **v0.2+**.

| # | Class | Gap | Evidence | Suggested change |
|---|---|---|---|---|
| B1 | B | A guest mount's 404 and 405 responses cascade to Tauriel's `appAssets` slot and final fallback, which replace them. Studio's styled not-found pages become plain text, and a guest POST that answers 404, or any unknown POST, turns into a Tauriel CSRF 403. No entry-point workaround exists, because `Cascade` ignores any detail beyond the status code. | P4 table, `compare-*.txt` | In `_buildGuestSecurityHandler`, make the mount the last handler after the Tauriel slots, with no `appAssets` slot or catch-all after it. The mount's answer, whatever the status, is then final, and guest ownership of errors is true. |
| B2 | B | No shutdown hook for resources the setup callback creates. A guest that owns child processes leaks them on quit (`run8`). The only workaround listens for the `EventBus` stream's done event, an implementation detail. | P6 table | Add a supported teardown, for example `app.onClose(FutureOr<void> Function())`, run inside `TaurielApp.close()` before the isolate exits, and let `TaurielServerProcess` wait on it. |
| I1 | I | Bound port is not available to `setup` (P2). | P2 | Expose it, for example `Future<int> app.boundPort`. |
| I2 | I | The shell has no navigation policy. External links replace the app inside the only window; Cmd+[, Cmd+R and Cmd+F do nothing. | `external-nav.png`, P6 | `tauriel_shell` should allow only the loopback origin in-window and hand other URLs to the default browser. Decide in the S10/S11 re-spec which shortcuts (back, reload, find) the shell provides, since the menu bar is deferred. |
| I3 | I | Launch environment. A `.app` launched from Finder gets neither the project path nor the user's PATH (`claude`, `codex`, `git`, `gh`); there is no folder picker. The only channel for the project path today is closure capture in `setup`. | Contract constraints, P1 | S11 covers PATH recovery and a project chooser; S10 `tauriel run` should state how arguments reach `setup`. |
| I4 | I | Debug asset resolution assumes a non-workspace layout: `<cwd>/.dart_tool/package_config.json` is absent in a pub-workspace member, and `tauriel_components` is not a dependency of the packages a consumer imports. | P4 debug run | `tauriel run` should resolve from the workspace root, and the template or CLI should add `tauriel_components`. |
| I5 | I | `AppConfig.initialPage` is declared and passed by the template but never read; the shell always opens `/`. | `rg initialPage` | Wire it into `initialUrl` in `FfiShell.run`, or remove the field. |
| I6 | I | A custom `events` slot handler is wrapped by Tauriel's header and error middleware, so Tauriel's CSP replaces the guest's on that response. | `headers.txt` | Either skip the wrapper for slots a guest took over, or document it. |
| I7 | I | Studio-side, not Tauriel: `serveStudio` binds its own socket, so the desktop entry point duplicates its composition and cleanup. | P1 | Extract `buildStudio(paths, …) → (Handler, Future<void> Function() dispose)` in Studio before a real merge. |
| v0.2+ | v0.2+ | App menu bar, Edit/Window menus, multiple windows, Finder file-open. Cmd+Q already works without a menu. | P6 | Already deferred (ADR-006). |

Things that did not need a change: Trellis/htmx versions (Studio's own are served), the CSRF-token model for guests, loopback enforcement, the `ownsUnsafeRequest` matcher API, and the signed shell resolution through a `pubspec_overrides.yaml` path override.

## Method notes and what this did not cover

- **GUI automation.** `osascript` + System Events failed with `-1719 osascript is not allowed assistive access`, so no AppleScript keystrokes. The Swift AX/CGEvent API from the same shell was trusted (`AXIsProcessTrusted: true`), so `tool/axcontrol.swift` posted Cmd+Q, Cmd+[, Cmd+R and Cmd+F to the shell by pid and pressed the close button through AX. Screen capture worked (`screencapture -l <windowid>`). No permission setting was changed. If the AX route had been blocked, the Cmd+Q and close rows would have been INCONCLUSIVE and the permission needed would have been Accessibility for the app hosting the shell (here, the `claude` process in the Ghostty terminal).
- **Blind clicks.** Early on I posted coordinate clicks (`tool/cgclick.swift`) with the shell window not frontmost. They landed in the user's terminal windows (benign, no input was typed) and I stopped. Later clicks first checked which window was topmost at the point.
- **Clipboard.** The runs overwrote the system clipboard; it was reset to `Your rule decides it`, which is what it held when I first read it.
- **Probe in the page.** The probe script is injected by the entry point into every full HTML page. It reports to a throwaway route and polls a command file; it is spike scaffolding, not part of the compared behaviour (`desktop_compare.sh` runs use `--no-probe`).
- **Not covered**: a real `claude`/`codex` run (stub only, so the agent's own subprocess tree and its stdout streaming were not exercised); `.app` packaging, Finder launch, folder picking and PATH recovery; hot reload; Windows and Linux; ADR-006 release gates (bundle identity, notarisation, TCC); `readText`; the iframe `postMessage` round trip; behaviour under SIGKILL of the Dart parent (the child would be orphaned regardless of Tauriel); a long-running session (leak behaviour of stale SSE subscriptions was only seen as "client gone" logged lazily on the next push, as in standalone Studio).

## Reproduce

```sh
# Tauriel fdbc2cf (feature/mvp) is the path-override target; no changes to it.
git -C /Users/tobias/Repos/Libs/andthen-studio worktree add \
  /Users/tobias/Repos/Libs/andthen-studio-desktop-spike spike/tauriel-desktop   # branch kept after this spike
cd /Users/tobias/Repos/Libs/andthen-studio-desktop-spike
dart pub get                                  # uses pubspec_overrides.yaml (absolute paths to the Tauriel checkout)
dart run tools/embed_assets.dart              # generates lib/src/embedded (gitignored)
git clone --local /Users/tobias/Repos/Libs/tauriel/tauriel-sdk .agent_temp/project
mkdir -p .agent_temp/project/docs/models && cp docs/models/*.json .agent_temp/project/docs/models/
# window opens on Studio's home, stub agent CLIs first on PATH, log in .agent_temp/<name>.log
apps/andthen_studio/tool/desktop_spike_run.sh demo
# P6 matrix: <name> <cmdq|close|none> <run|norun> [--no-shutdown-hook] [--port N] [--no-probe] [--debug]
apps/andthen_studio/tool/desktop_p6_scenario.sh run9 close run
# P4/P5: start a --no-probe --port 7462 desktop run and a standalone `dart run bin/andthen_studio.dart --no-open --port 7461 <project>`, then
apps/andthen_studio/tool/desktop_compare.sh 7461 > a.txt; apps/andthen_studio/tool/desktop_compare.sh 7462 > b.txt; diff a.txt b.txt
```

The spike branch is `spike/tauriel-desktop` at `c112490` on top of `feat/htmx4` `8c88925`. The worktree directory is removed after the spike; check the branch out again to reproduce.

## Artifacts in `andthen-studio-desktop-spike-2026-10-05/`

`home.jpg`, `atlas.jpg`, `drawer.jpg`, `external-nav.png` – window screenshots. `asset-matrix.txt`, `headers.txt`, `compare-standalone.txt`, `compare-desktop.txt` – P4/P5. `p3-live-refresh-run5.log` – P3 timeline. `p6-*` – lifecycle matrix, clipboard and click probes, SIGINT.
