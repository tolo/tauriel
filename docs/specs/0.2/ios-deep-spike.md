# iOS Deep Spike – Definition (v0.2 Planning Input)

**Status**: Concluded – overall verdict **VALIDATED** (Stage B 2026-07-11, entropy hardening 2026-07-11); input to v0.2 planning, not a plan-generated FIS. Planning sources reconciled 2026-09-02 per `ios-deep-spike-mixed-review-codex-2026-08-06.md`
**Supersedes**: S12 iOS feasibility spike (`docs/specs/0.1/s12-ios-feasibility-spike.md`), verdict INCONCLUSIVE → defer (`docs/research/ios-feasibility-spike-2026-07-10.md`)
**Gates**: FIS-level planning of all v0.2 iOS shell stories. Does not gate non-iOS v0.2 work.
**Stage A result (2026-07-10)**: VALIDATED, all proof points A1–A6 – see `docs/research/ios-deep-spike-2026-07-10.md`. Scheme handler selected as primary transport, localhost proven as fallback, static `dart_engine` selected as embedding mechanism. At that point the overall spike was INCONCLUSIVE per the simulator evidence rule, pending Stage B at the same SDK pin and seam inputs.
**Stage B result (2026-07-11)**: VALIDATED, all proof points B1–B4 on a physical iPhone 13 mini (Release/AOT, Apple Development signing) – see `docs/research/ios-deep-spike-stage-b-2026-07-11.md`. Seam inputs verified unchanged against the Stage A manifests, so Stage A composes: **overall spike VALIDATED**; the FR14 defer default does not fire.
**Entropy follow-up (2026-07-11)**: VALIDATED – an additive public `dart_engine` initializer hook removes the consumer's private-VM-API dependency; see `docs/research/ios-deep-spike-entropy-api-2026-07-11.md`.

## Why a New, Deeper Spike

1. **S12 was INCONCLUSIVE, not REFUTED** – it never ran the riskiest legs (embedded runtime on iOS, SSE through `WKURLSchemeHandler`, lifecycle). Its blockers were logistics: zero simulator runtimes installed, no device, no signing identity, no standalone runtime build.
2. **iOS is now a hard v0.2 commitment** (user decision 2026-07-10), so the spike's role changes: it no longer gates whether iOS is on the roadmap; it gates *which architecture* the v0.2 iOS stories are planned against.
3. **The S07 macOS main-thread blocker sharpened the problem**: standalone Dart never runs on OS thread 0 (dart-lang/sdk#38315, confirmed by VM lead in #61121). macOS resolves this with a native shell helper *process* (ADR-006, accepted 2026-07-31); iOS forbids child processes, so iOS requires the embedded-runtime shape – the one leg S12 could not test.
4. **New Dart facts to evaluate** (researched 2026-07-10):
   - `Isolate.pinToCurrentThread` / `Dart_SetCurrentThreadOwnsIsolate` landed on `main` 2026-05-27, commit `488ba69e`, targeting unreleased Dart 3.13.
   - A WIP low-level embedding API exists at `runtime/engine/include/dart_engine.h` (source-build only, explicitly suggested by the Dart team for custom embedders).
   - `fuzzybinary/dart_shared_library` is POC-grade (no CI arm64 macOS/iOS, no AOT variant) – not a candidate.

## Verdict Contract

Per FR14 stop-condition rules (DECISIONS.md "Spike stop conditions"): outcome-based, no wall-clock timebox; the run must end with an explicit per-leg and overall verdict `VALIDATED` / `REFUTED` / `INCONCLUSIVE`. `INCONCLUSIVE` or a verdict-less run fires the defer default: iOS stories stay unplanned and the spike re-runs after the missing prerequisite is procured.

**Simulator evidence rule** (carried from FR14/S12): simulator results can `REFUTE` a leg conclusively (real iOS WebKit; a failure there fails on device too) and can *support* a `VALIDATED`, but the overall spike verdict `VALIDATED` requires Stage B device evidence. Simulator-only success = `INCONCLUSIVE` overall.

## Stage A – Simulator (no device, no signing identity)

Runs entirely on this host once the simulator runtime is downloaded. Goal: resolve every architecture unknown that doesn't depend on device hardware, and refute early if possible.

### Proof points

- **A1 – Embedding mechanism bake-off.** Build the Dart runtime for `arm64-apple-ios-simulator` from a pinned dart-lang/sdk revision via both candidate routes: (a) `libdart_aotruntime` static-lib target, (b) `dart_engine` (`runtime/engine`) shared/static build. Link an AOT snapshot into a thin Swift host; prove a Dart isolate executes and returns data across the Swift↔Dart boundary. Record the Flutter-engine-as-runtime-host option only to reject it explicitly (pure-Dart constraint).
- **A2 – Threading model.** Swift host owns thread 0 (`UIApplicationMain`); Dart runs off-main. Prove the full command + SSE path works with the host marshalling requests to the Dart isolate. Record (evidence-only) whether Dart 3.13's pinning APIs would simplify the embedder when stable.
- **A3 – SSE through `WKURLSchemeHandler`** – the sleeper risk. Page loaded from `tauriel://localhost` with the vendored htmax bundle; prove first SSE bytes surface as progressive `ReadableStream` chunks *before* `didFinish`, named-event dispatch, forced cancellation (`stop`), and reconnect. No public WebKit contract guarantees this; only an experiment settles it.
- **A4 – Localhost fallback leg.** Same app, in-process `shelf_io.serve` on `127.0.0.1`, `WKWebView` loading `http://127.0.0.1:PORT` (ATS exempts localhost). Functional proof only; its known weakness (socket death on backgrounding) is measured in Stage B.
- **A5 – Reproducible build pipeline.** Scripted, pinned-revision builds of the runtime for both `arm64-apple-ios` and `arm64-apple-ios-simulator` slices; assess CI reproducibility and record artifact sizes. v0.2 must *ship* these as prebuilt signed artifacts (ADR-002 philosophy → `xcframework`), so a one-off local link is insufficient evidence.
- **A6 – Dev-loop stance.** The simulator permits JIT; shipped/profile/release iOS must be treated as AOT-only (controlled debug JIT on device exists but is not release-fidelity evidence) – record this fidelity trap explicitly. Validate the intended DX: develop on macOS (same core, same `Handler`), iOS as a deploy target with simulator smoke. Surface this as a product decision for v0.2 planning, not a silent assumption.

### Stage A prerequisites

- [x] Xcode with iOS SDK (present: 26.5) + iOS simulator runtime installed – iOS 26.5 (23F77), matches the iPhoneOS SDK version (verified 2026-07-10)
- [x] Pinned dart-lang/sdk source checkout + depot_tools – done 2026-07-10, `gclient sync -D` clean, 12 GB
  - **Pin**: `3.13.0-282.0.dev`, commit `bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1` (annotated tag object `4d441348`) – newest dev-channel cut as of 2026-07-10; chosen over `3.12.1` stable because the thread-ownership embedder APIs (`Isolate.pinToCurrentThread`, `Dart_SetCurrentThreadOwnsIsolate`, landed 2026-05-27, commit `488ba69e`) and current `runtime/engine` state post-date the 3.12 cut (2026-05-20) and are needed by A1/A2.
  - **Fallback pin** if the dev cut proves unbuildable: `3.12.1` (`72eb53d58f732c32df6ab0a7e3939847a72466b0`).
  - **Location**: `/Users/tobias/develop/dart-sdk/sdk` (depot_tools at `/Users/tobias/develop/depot_tools`; add to `PATH` for `gclient`/`fetch`).
  - **Verified present at this pin**: `tools/build.py`, hydrated `buildtools/gn` + `buildtools/ninja/ninja`, `runtime/engine/include/dart_engine.h`, `shared_library("dart_engine_jit_shared")` / `("dart_engine_aot_shared")` in `runtime/engine/BUILD.gn`, `samples/embedder/`, `Isolate.pinToCurrentThread` in `sdk/lib/isolate/isolate.dart`.
- [ ] Vendored htmax bundle + `TaurielApp.buildHandler` from the v0.1 tree (already proven socket-free by S12)

## Stage B – Device (thin confirmation pass)

Only the claims that simulator physics cannot attest. Procure hardware/signing **in parallel with Stage A** so Stage B starts immediately after.

### Proof points

- **B1 – AOT under device constraints.** The Stage A winning mechanism executes on a physical arm64 iPhone: W^X/no-JIT compliance, codesigned runtime artifacts, working provisioning. A simulator pass can mask writable+executable-page reliance – this is the core reason simulator-only cannot be `VALIDATED`.
- **B2 – Winning transport leg end-to-end on device.** Page render + SSE connect, named event, reconnect – through whichever leg (A3 or A4) Stage A selected.
- **B3 – Background/foreground lifecycle.** Background and foreground the host: record whether the Dart isolate is suspended or terminated, whether WebKit calls `stop` on in-flight SSE, whether htmx reconnects on foregrounding; for the localhost leg, the socket teardown/rebind dance. Simulator suspension semantics are not faithful – device only.
- **B4 – Cold start and size.** App cold-start time and bundle size with the embedded runtime, against the PRD's structural criteria expectations.

### Stage B prerequisites

- [x] Physical arm64 iPhone visible to Xcode – "Tobias's 13 mini", iPhone 13 mini (iPhone14,4), UDID `B51125EE-94FA-506B-8647-84F7F31832F3`, **iOS 27 Beta 3**, verified connected via `devicectl` 2026-07-11
- [x] Apple Developer signing identity + provisioning profile – 3 valid Apple Development identities in keychain, team `94MKPE75NK`; end-to-end deploy verified by the user's test project (`~/Repos/Libs/tauriel/tauriel-test-ios`); automatic provisioning (`-allowProvisioningUpdates`) covers profiles
- **Toolchain/OS skew rule**: Stage A evidence baseline is Xcode 26.5 / iOS 26.5. Stage B runs on Xcode 27 Beta 3 (selected at `/Applications/Xcode-27.0.0-Beta.3.app`; 26.5 remains at `/Applications/Xcode-26.5.0.app`) against an iOS 27 Beta 3 device. Record the skew explicitly in the report's environment section. The pinned Dart runtime artifacts (A5) stay as built; host-side Swift/probe code builds with the beta toolchain. If any B-leg fails, cross-check the failing probe on the iOS 27 simulator first to classify beta-WebKit/toolchain regression vs device physics before recording a REFUTED; a cheap A3 rerun on the iOS 27 simulator before device work is the recommended drift canary.

## Simulator vs Device Evidence Boundary

| Claim | Simulator | Device |
|---|---|---|
| Embedding mechanism works (Swift↔Dart, isolate execution) | proves mechanism | confirms under W^X/signing |
| Scheme-handler → Shelf `Handler` bridge | conclusive either way | confirmation |
| SSE progressive streaming through custom scheme | can REFUTE conclusively; pass = strong support | required for VALIDATED |
| Localhost fallback functional | conclusive | lifecycle behavior only |
| No-JIT / W^X compliance, codesigning | **cannot attest** (macOS kernel, JIT allowed) | required |
| Background/foreground lifecycle | **not faithful** | required |
| Cold start / size | indicative only | required |

## Early-Refutation Routing

- **A3 fails** (no progressive SSE through custom scheme) → amend ADR-004's iOS leg to the localhost transport; continue the spike on A4. Not a spike failure.
- **A3 and A4 both fail** → overall `REFUTED`: no viable transport; escalate to v0.2 re-scope.
- **A1 fails on both mechanisms** → overall `REFUTED` for standalone-Dart embedding; iOS waits for `dart_engine` shipping as a packaged artifact (watch item); escalate to v0.2 re-scope. Two weeks of spike beats discovering this mid-plan.
- **Stage A passes, Stage B blocked on logistics** → `INCONCLUSIVE`, defer default fires, re-run is Stage B only (Stage A evidence remains valid at the same pinned SDK revision).

## Constraints & Non-Goals (carried from S12)

- Spike-only code: no production `TaurielTransport` abstraction, no Xcode template productization, no App Store packaging, no CLI iOS workflow.
- Scratch work in `.agent_temp/ios-deep-spike/`; durable report in `docs/research/ios-deep-spike-<date>.md` with environment, commands, toolchain versions, logs, hashes, per-leg verdicts – reproducible by another maintainer.
  **Preservation policy (2026-09-02, review F3; tiers and wording revised 2026-09-17, review N1)**: the reports alone were not fresh-clone reproducible, so the probe/build sources, entropy patch, Xcode project definitions, all seal manifests, device-run logs under 20 KB, the concise evidence extracts, the device screenshot and device JSON records are committed under `docs/research/ios-deep-spike-evidence/` (about 0.5 MB). The two raw device consoles and the Stage B Xcode device build console are kept beside them in a gitignored `local/` directory (1.9 MB) with digests sealed in the committed manifests. Generated runtime products (XCFrameworks, `.app` bundles, snapshots) and all other build consoles stay in `.agent_temp/ios-deep-spike/`; the manifests are their published digests. Three files (`stage-b-environment.log`, `stage-b-device-details.log`, `device-details.json`) are not retained anywhere because they carry the device serial and ECID, its tunnel address, and the developer's signing-identity hashes; the `devicectl` device UUID recorded in this spec remains in the retained device JSON records. Deleting `.agent_temp/ios-deep-spike/` loses no device evidence the reports rest on; deleting `local/` loses the raw consoles, whose verdict lines survive in the committed extracts.
- **Concurrent with v0.1 is fine** (S12 precedent; spike writes no tracked product surfaces), but the report's environment section must record the tauriel-sdk branch + commit the seam probes ran against, since the v0.1 working tree may change mid-spike. The spike session stages/commits nothing beyond its own report.
- Core stays transport-blind: everything consumes `TaurielApp.buildHandler`; no socket assumptions (plan.json shared decision).
- The S07/ADR-006 macOS helper-process work is out of scope here; this spike's threading evidence (A2) must stay consistent with the three iOS-neutrality invariants recorded for ADR-006 (core process-blind; `ShellLifecycle` a lifecycle contract, not a process contract; ADR-001 entrypoint shape untouched).

## v0.2 Carry-Forward Acceptance Criteria

The spike proved feasibility, not a production adapter. The mixed review (`ios-deep-spike-mixed-review-codex-2026-08-06.md`, F2–F6) names what the proof deliberately left out; every v0.2 iOS FIS that touches the area below must carry the matching criterion so the probe ABI is never copied into product code as-is.

| Area | Proof retained | Required v0.2 criterion | Source |
|---|---|---|---|
| Request/response marshalling | Bridge carries request ID, method, URI in; status, MIME, body chunks out. GET/SSE only. | HTTP-equivalent Shelf semantics through `WKURLSchemeHandler`: request body, all headers (multivalue), cookies, `X-CSRF-Token`, request ID in; full response headers (`Set-Cookie`, CSP, `Location`, HX-*) out; redirects and error responses. Device test: HTMX/fetch mutation succeeds with token, returns 403 without, security headers present, redirect and stream failure observed. | F2 |
| Task terminal state | Happy path: started, chunked, finished, or stopped after subscription. | Idempotent per-task state machine: exactly one of success / failure / cancelled; stop before Handler completion is honoured (tombstone), Handler exceptions and stream errors reach a native failure callback, no callback after cancellation. Tests: delayed handler + immediate stop, handler throw, stream throw, repeated stop, concurrent tasks, late completion. | F4 |
| Lifecycle | One orderly background/foreground cycle per transport; isolate suspends, WebKit stops SSE, htmax reconnects, localhost rebinds. | Explicit policy for termination/relaunch, rapid repeated transitions, duplicate notifications, and backgrounding during an in-flight bind (generation-guarded, awaited bind). Device tests for each ordering plus cold relaunch. | F5 |
| Runtime provenance | `build_runtime.sh` guards `git rev-parse HEAD` only. | Build rejects a dirty SDK tree at the pin unless an explicit patch digest is declared; records toolchain and lock inputs; emits provenance alongside the signed XCFramework; CI reproduces both slices from declared inputs. Carry or upstream `dart-engine-entropy-api.patch` with upstream-level tests. | F6, entropy report |
| Durable evidence | Reports plus retained bundle (see Constraints). | Product stories keep the same rule: no proof that lives only in `.agent_temp/`. | F3 |

## Watch Items (re-check at spike start)

- Dart 3.13 release status: `Isolate.pinToCurrentThread`, `Dart_SetCurrentThreadOwnsIsolate` (landed on `main` 2026-05-27, commit `488ba69e`).
- `dart_engine.h` maturation or packaged-artifact announcement (dart-lang/sdk `runtime/engine/`, samples in `samples/embedder/`).
- dart-lang/sdk#38315 activity (standalone main-thread story) – affects macOS convergence more than iOS, but shared embedder work may land together.
