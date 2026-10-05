# ADR-006: Shell Process Composition

**Status**: Accepted (2026-07-31)
**Supersedes**: the in-process FFI window mechanism assumed by ADR-001 and S07 (see Reconciliation).

## Context

S07 (macOS webview shell) failed during v0.1 execution: `webview_create` SIGTRAPs. Troubleshooting established this is not a scheduling bug but a property of the standalone Dart embedder.

Standalone Dart never executes on macOS OS thread 0. A thread-0 stack sample shows `start → dartvm → Dart_RunLoop → pthread_cond_wait` – parked for the process lifetime, pumping no CFRunLoop or GCD main queue. `pthread_main_np()` returns 0 in the main isolate under every variation tried (sync `main()`, post-`await`, worker isolates; JIT and AOT). AppKit and WKWebView hard-require thread 0. No FFI call scheduling fixes this, because there is no Dart execution context on thread 0 to schedule onto.

The lever other language bindings use – `runtime.LockOSThread` and equivalents – does not exist for standalone Dart. The VM team ruled a fix out of scope for the VM (dart-lang/sdk#52106, 2023); the VM lead confirmed the model in #61121 (2025-07); #38315 has been open since 2019. Dart 3.13's new thread-ownership APIs were probed against a local beta and are scoped to custom embedders: standalone `main_impl.cc` still parks thread 0, and `Isolate.pinToCurrentThread()` on the main isolate aborts the VM.

Therefore **a separate native process must own thread 0**. The open question is which process is the parent.

**Fixed points** (outside the negotiation space): pure Dart for application code (the native shell is a vendored native dependency, not a runtime or toolchain – same standing as `libwebview.dylib` under ADR-002); HTTP-as-IPC and ADR-004 transport blindness unchanged; no custom JS↔native bridge; the Shelf server keeps binding loopback.

**Weighted criteria**: DX 25% · reliability/lifecycle 25% · time-to-MVP 20% · maintainability 15% · iOS/future convergence 15%. (iOS reduced from ADR-001's 25% after the 2026-07-10 iOS spike defer.)

## Decision

**Option 1 – the app's Dart process stays the parent and spawns a prebuilt, signed native shell helper child that owns its own OS thread 0 and shows the webview window.**

- `tauriel_shell` is a small C/ObjC helper (~200 lines) that `dlopen`s `libwebview.dylib` exe-relative, takes an argv/env contract (`--url`, `--title`, size, debug), calls `activateIgnoringOtherApps:` explicitly after the loop starts, and builds its own main menu (Cmd+Q/C/V).
- Parent-death safety is belt-and-braces: stdin-EOF plus a kqueue `NOTE_EXIT` watchdog. The parent awaits child exit.
- `tauriel_ffi` retargets: the resolver resolves the signed shell binary using the same diagnostics taxonomy it used for the dylib, and `NativeWebviewShellLifecycle.open()` becomes `Process.start` + exit await. The existing `FfiShell` outcome race maps 1:1. Dart-side webview FFI bindings retire.
- `tauriel build` places the shell at `Contents/MacOS/`, beside the Dart executable – **not** `Contents/Helpers/`. Identity inheritance was verified at that path and only that path.
- The shell ships **dual-capable** (`--url` attach mode plus a `--serve-cmd` spawn mode, ~30 extra lines). This is insurance, not a shipped topology: it makes a later flip to Option 2 a build-layout change rather than a rewrite.

The margin over Option 2 was within noise (4.25 vs 4.13) and was decided on qualitative grounds: Option 1's DX advantage is permanent and daily, while its identity risk is contingent, empirically cleared on current macOS, and cheaply reversible. Under Option 1 `dart run bin/main.dart` opens the window, IDE F5 debugging works unchanged, the user's compiled binary stays the app binary, and `Tauriel.run()`, the ADR-001 isolate design, and every hot-reload path survive untouched – the FFI call becoming `Process.start` is the only change.

**Confidence: medium-high.** Round 1 made empirical validation a blocking gate; round 2 executed it (see Validation Gates). What remains unresolved is that the macOS bundle-identity contract this relies on is undocumented and has **zero shipping precedent** in this shape, so multi-version CI smoke is mandatory and permanent, not a one-time check.

## Consequences

**Positive**: unblocks S07 with high salvage from the existing implementation (resolver, config, termination design, smoke tooling all carry over); DX is the best of the four options and is the one developers pay for daily; the parent never connects to the window server (verified `!cgsConnection`, type=UIElement), so Apple DTS-93643's literal warning trigger is avoided; the shell is the natural precursor of a single-process embedder host (Option 3) and makes the v0.2 native menu bar straightforward; orphan behavior verified in both directions.

**Negative**: one more signed artifact in the release pipeline, and every Mach-O in the bundle needs the hardened runtime for notarization; the identity contract is undocumented, so a future macOS could break Dock/Cmd+Tab/menu naming – the CI beta smoke exists to catch that, and the dual-capable shell exists to make the response cheap; no shipping precedent for headless-parent + GUI-child means direct empirical validation is standing in for prior art, which is a weaker guarantee for an SDK than for an app; in dev the unbundled shell shows "AppShell" with no bundle ID (a standard dev blemish, polishable via CLI naming); TCC responsible-process attribution is **inference** from same-bundle Info.plist equivalence, not tested – it needs root to verify and is deferred until the first TCC-gated feature exists; Mac App Store distribution may hit sandbox child-spawn limits, out of v0.1 scope with the revisit trigger recorded here.

## Alternatives Considered

| Option | Weighted | Rejection |
|---|---|---|
| O2 – native launcher is `CFBundleExecutable`, spawns Dart AOT server | 4.13 | Conventional shape, identity by construction, reliability 5 – but plain `dart run` yields a headless server, IDE debugging becomes attach-based, and the user's compiled binary is no longer the launched process (DX 3.5 vs 5). Also a larger ADR-001/FR1 rewrite (entrypoint inversion) plus CLI orchestration. Deferred, not dead: see the flip trigger below |
| O3 – single-process custom embedder now (`dart_engine`/`dart_dll`) | 2.50 | Refuted for v0.1: `dart_engine` is WIP, source-build-only, unpackaged; `dart_dll` is POC-grade with no arm64 CI and no AOT shared lib; JIT hot reload at risk; weeks of embedder work. Best future score (5) – it is also the iOS-shell path |
| O4 – defer awaiting Dart 3.13 | 1.65 | Empirically refuted against a local beta: standalone topology unchanged, main-isolate pin aborts the VM, new APIs scoped to custom embedders, #38315 untouched. Also fails v0.1 outright – no shell ships |
| Hybrid (O1 dev / O2 prod) | – | No framework precedent; dev/prod topology divergence is a defect source. Retained only as the dual-capable shell binary |

**Flip trigger to O2**: failure of validation gate (a) on any supported macOS, or a decision that zero precedent is disqualifying for an SDK. Cost is bounded – same native components, a build-layout change plus the ADR-001/FR1 rewrite.
**Revisit trigger for O3**: `dart_engine` shipping packaged. Dart 3.13's thread-ownership and `onEvent`/`handleEvent` APIs are precisely this machinery.

## Validation Gates

Executed on macOS 26.5, arm64, adhoc-signed (experiments 4–7 in `research.md`):

- **Prod-shaped bundle probe** – `TaurielProbe.app`, a headless Dart `CFBundleExecutable` spawning `Contents/MacOS/AppShell` via `open`: LaunchServices registers the child as "Tauriel Probe"/com.tauriel.probe/Foreground; the parent is UIElement with no Dock entry and no duplicate icon.
- **Focus** – a spawned child does not inherit launch activation; explicit `activateIgnoringOtherApps:` in the shell fixes it (verified frontmost). This is why that call is part of the decision, not an implementation detail.
- **Quit cascade** – Apple-event quit returns `webview_run` 0, the parent observes, both exit, zero orphans.
- **Kill matrix** – parent SIGKILL leaves the shell to self-terminate on stdin EOF; shell SIGKILL is observed by the parent as -9 and it exits.

Standing gates, blocking for release:

1. **Multi-version bundle-identity smoke in CI, including macOS betas** – Dock/Cmd+Tab/menu name, focus, quit cascade. Permanent, not one-time: this is the only defense against drift in an undocumented contract.
2. **Developer-ID-signed and notarized probe variant** before first release (adhoc signing is what was tested).
3. **TCC prompt attribution verified** when the first TCC-gated feature appears – currently inference.

Gate ownership and plan (decided 2026-10-05): the Tauriel maintainer owns all three gates; agents execute them.

- **Gate 1** blocks v0.1. A `tool/smoke_bundle_identity.sh` script checks name, bundle ID and focus with `lsappinfo` (no Accessibility permission needed, unlike System Events) and the quit cascade. It runs locally first, then in a GitHub Actions matrix over the released macOS versions the hosted runners offer. Hosted runners have no betas, so each beta season it also runs in a local macOS beta VM.
- **Gate 2** blocks v0.1. Test apps are signed with a Developer ID Application identity for Leafnode AB (team `94MKPE75NK`), with hardened runtime and secure timestamp on every Mach-O, notarized with `notarytool`, stapled, and verified with `spctl` after setting the quarantine attribute. Prerequisites held by the maintainer: the Developer ID Application certificate (not yet created; on 2026-10-05 the dev Mac held only Apple Distribution and Apple Development identities) and a stored `notarytool` credential (an App Store Connect API key, so CI can reuse it). Credentials live in the keychain or CI secrets, never in the repo.
- **Gate 3** is an acceptance criterion of the v0.2 native notifications story (REQ-003), the first permission-gated feature.

Carried open items: app-menu title was Accessibility-blocked locally and is covered by gate 1 (the shell must build a main menu regardless, for Cmd+Q/C/V).

## Project Compliance

Upholds the pure-Dart constraint as ADR-002 defines it – the shell is a vendored native dependency alongside `libwebview.dylib`, not a runtime or toolchain, and no Flutter, Node, or npm enters the tree. HTTP-as-IPC is untouched: the shell receives a URL and owns a window, and every webview↔backend exchange still goes over loopback HTTP, so no JS↔native bridge appears. ADR-004's transport seam is unaffected – this decision is below the Handler layer and the iOS scheme-handler shell composes in-process per ADR-004 regardless.

The CLAUDE.md rule "Never run the Shelf server on the main thread" needs rewording rather than repeal: its intent – the server must not sit where a blocking native event loop lives – survives, but under this decision the Dart process has no thread-0 event loop at all, and the server runs in a background isolate for the ADR-001 supervision reasons instead.

## Reconciliation

Adopting this ADR requires:

- **ADR-001** – amend: the main isolate supervises a shell *process* instead of blocking in `webview_run()`.
- **ADR-002** – amend: the artifact set becomes dylib + signed shell helper.
- **ADR-004** – untouched.
- **PRD FR1** ("surrenders the main thread") and **FR6** ("pure Dart FFI") – reword.
- **CLAUDE.md** – rework the "Main thread surrender" bullet and the never-rule above.
- **S07 FIS** – mechanism update.
- **LEARNINGS.md** – record the thread-0 root cause.

## References

- Trade-off artifacts: `docs/research/adr-006-shell-process-composition/` (`research.md`, `tradeoff-matrix.md`, `recommendation.md`)
- Report: `docs/research/shell-process-composition-architecture-claude-2026-07-10.md` · blocker: `docs/research/s07-macos-main-thread-blocker.md`
- `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md` · ADR-001 · ADR-002 · ADR-004
- dart-lang/sdk#38315, #52106, #61121, #55991 · webview/webview#1250, #1254 · Apple DTS thread 93643
