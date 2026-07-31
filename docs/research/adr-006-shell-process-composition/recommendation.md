# ADR-006 Recommendation — Shell Process Composition

Date: 2026-07-10. Two research+experiment rounds; findings filtered (11/11 VALIDATED).

## Recommendation

**Option 1: the app's Dart process stays the parent and spawns a prebuilt, signed native
shell helper child that owns its own OS thread 0 and shows the webview window.**
Weighted 4.25 vs 4.13 (O2) — a within-noise margin decided by qualitative factors:
O1's DX advantage is permanent and daily (plain `dart run` opens the window; F5 debugging;
`Tauriel.run()`/ADR-001/hot-reload untouched), while its identity risk is contingent,
already empirically cleared on current macOS, and cheaply reversible.

Confidence: **medium-high** — the round-1 blocking gate was executed this round
(prod-shaped bundle probe passed on macOS 26.5: identity, focus, quit cascade, kill
matrix), but the identity contract is undocumented with zero shipping precedent, so
multi-version CI smoke stays mandatory.

## Implementation path (S07 resume)

1. `tauriel_shell` native helper (C/ObjC, ~200 lines): dlopens `libwebview.dylib`
   exe-relative; argv/env contract (`--url`, `--title`, size, debug); explicit
   `activateIgnoringOtherApps:` after loop start; stdin-EOF + kqueue `NOTE_EXIT`
   parent-death watchdogs; main-menu construction (Cmd+Q/C/V); dual-capable
   (`--serve-cmd` spawn mode) as O2-flip insurance.
2. `tauriel_ffi` → retarget: resolver resolves the signed shell binary (same diagnostics
   taxonomy); `NativeWebviewShellLifecycle.open()` becomes `Process.start` + exit await
   (existing `FfiShell` outcome race maps 1:1). Dart-side webview FFI bindings retire.
3. CI: build + sign shell binary alongside dylibs (existing ADR-002 pipeline).
4. `tauriel build`: place shell at `Contents/MacOS/` beside the Dart executable
   (identity inheritance verified there; NOT `Contents/Helpers/`).
5. Gates: (a) multi-version bundle-identity smoke (Dock/Cmd+Tab/menu name, focus, quit
   cascade) incl. macOS betas in CI; (b) Developer-ID-signed + notarized variant of the
   probe before first release; (c) TCC prompt attribution verified when first TCC-gated
   feature appears (currently inference).

## Risks and mitigations

| Risk | Mitigation |
|---|---|
| Undocumented identity contract drifts in a future macOS | CI smoke on betas; dual-capable shell keeps O2 flip a build-layout change |
| Zero shipping precedent for headless-main + GUI-child | Direct empirical validation replaces precedent; parent never touches window server (DTS warning trigger avoided) |
| Orphan processes | Verified both directions (stdin-EOF watchdog; parent awaits child exit) |
| Menu-bar app-menu title shows executable name | Shell builds its main menu; `tauriel build` names the shell binary appropriately; verify in gate (a) |
| MAS distribution later (sandbox child-spawn limits) | Out of v0.1 scope; revisit trigger recorded |

## Alternatives worth reconsidering if conditions change

- **O2 (launcher parent)**: flip trigger = gate (a) failure on any supported macOS, or
  the user weighting zero-precedent as disqualifying for an SDK. Cost: DX 3.5 vs 5;
  bigger ADR-001/FR1 rewrite; same native components.
- **O3 (single-process embedder)**: revisit when `dart_engine` ships packaged
  (Dart 3.13's thread-ownership APIs are the enabling machinery); also the iOS-shell path.
- **O4**: only if Dart ever changes the standalone embedder itself (#38315) — track releases.

## Document reconciliation on adoption

ADR-001 amend (main isolate supervises shell process instead of blocking in
`webview_run()`); ADR-002 amend (artifact set = dylib + signed shell helper);
ADR-004 untouched; PRD FR1 ("surrenders the main thread") + FR6 ("pure Dart FFI")
rewording; CLAUDE.md Never-rule "Never run the Shelf server on the main thread" rework;
S07 FIS mechanism update + Learnings entry.
