# iOS Feasibility Spike

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S12

## Feature Overview and Goal

**Intent**: Tauriel needs evidence, not assumption, for whether standalone Dart AOT plus the Shelf Handler seam can support an iOS shell roadmap.

**Expected Outcomes**:

- [OC01] The team has reproducible evidence that Dart AOT code can execute inside a thin Swift host on an arm64 iOS device, or a documented reason it cannot.
- [OC02] The shared Shelf `Handler` can be served through `WKURLSchemeHandler` without socket-specific assumptions, or the failing seam is identified.
- [OC03] htmx 4 fetch-based SSE can connect, deliver a named event, and reconnect through incremental scheme-handler delivery, or the specific WebKit/runtime blocker is recorded.
- [OC04] The roadmap contains an explicit go, no-go, or defer decision for iOS that does not block the v0.1 macOS MVP.

## Required Context

### From `docs/specs/0.1/plan.json` – "Story S12"
<!-- source: docs/specs/0.1/plan.json#stories.S12 -->
<!-- extracted: 2026-07-05 -->
> Scope: Run the iOS feasibility spike that proves or refutes Dart AOT execution in a thin Swift host, `WKURLSchemeHandler` serving the shared Shelf handler, htmx 4 fetch-based SSE event delivery and reconnect behavior, and a recorded roadmap go/no-go or explicit defer decision. Evidence collection also records background/foreground lifecycle effects on the server isolate and on in-flight SSE responses. Excludes shipping an iOS shell in v0.1.
>
> Depends on: S01, S04, S05.
>
> Source refs: FR14, US16, `prd.md#fr14-spike--ios-feasibility`, `prd.md#decisions-log`, `docs/ROADMAP.md#phase-1-v01--macos-mvp`.
>
> Asset refs: `docs/adrs/004-transport-seam.md`, `docs/research/07-mvp-reboot-research.md`.
>
> Notes: FR14 gates the roadmap, not the v0.1 release; inconclusive expiry records iOS deferred.

### From `docs/specs/0.1/plan.json` – "Shared Decision Applying to S12"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.

### From `docs/specs/0.1/prd.md` – "US16"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US16 | As the Tauriel team, I want iOS feasibility proven or refuted so the roadmap commitment is evidence-based | SPIKE: Dart AOT runtime embedded in a thin Swift host renders a page via `WKURLSchemeHandler` and streams an htmx 4 SSE event through it; go/no-go recorded | Should / P1 |

### From `docs/specs/0.1/prd.md` – "FR14: SPIKE – iOS Feasibility"
<!-- source: docs/specs/0.1/prd.md#fr14-spike--ios-feasibility -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Timeboxed spike that gates iOS on the roadmap (it does not gate v0.1 launch). Builds `gen_snapshot` + static `dart_precompiled_runtime` from dart-lang/sdk source for arm64-ios, links the AOT snapshot into a hello-world thin Swift host, and serves the webview through a custom scheme.
>
> **Acceptance Criteria**:
> - [ ] Dart AOT code executes inside a thin Swift host app on an iOS device (arm64-ios – the runtime build target; simulator support is optional and requires its own runtime build target).
> - [ ] `WKURLSchemeHandler` serves a page rendered by the in-process Shelf handler (ADR-004 seam: `WKURLSchemeTask` → Shelf `Request` → same handler).
> - [ ] An htmx 4 fetch-based SSE stream connects, receives a named event, and survives reconnect through the scheme handler's incremental `didReceive` delivery (ADR-004 validation gate).
> - [ ] Go/no-go outcome recorded; v0.2 roadmap updated accordingly (iOS shell vs deferred).
> - [ ] Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` – "Decisions Log"
<!-- source: docs/specs/0.1/prd.md#decisions-log -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> HTMX 4 (pin `4.0.0-beta4`, htmax bundle) instead of 2.x | Greenfield framework shipping after 4.0 final; pinning 2.x means absorbing the full breaking migration within months. Beta4 is feature-complete; fetch-based SSE is required by the iOS transport design | HTMX 2.x (frozen; migration debt) |
>
> SSE via htmx 4 fetch-based extension, `pauseOnBackground: false` | Desktop windows report hidden states; the stream must persist. Fetch-based SSE also rides custom-scheme transports (iOS) | EventSource-based SSE (incompatible with custom schemes) |
>
> ADR-004 Option B – the Shelf `Handler` is the transport seam | Loopback HTTP is adapter #1; iOS scheme handler is adapter #2 later; SSE = streamed response body; full `trellis_shelf` middleware reuse; zero v0.1 cost | Reified transport interface now (one-implementation layer); defer entirely (invites socket coupling) |
>
> Two timeboxed spikes (dev-loop FR13, iOS FR14) | Convert the two "probable but unverified" claims (VM reload with blocked main isolate; SSE through `WKURLSchemeHandler`) into recorded evidence; iOS spike gates the roadmap, not the release | Assume and discover during implementation (schedule risk) |
>
> macOS-only delivery, iOS-proofed architecture | iOS has no supported standalone Dart (AOT-embed path is DIY); shipping macOS now with the transport seam keeps iOS to "write one adapter" | Delay v0.1 for dual-platform (no evidence base yet); drop iOS entirely (forfeits the open niche) |

### From `docs/adrs/004-transport-seam.md` – "Decision and Validation Gate"
<!-- source: docs/adrs/004-transport-seam.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option B — the Shelf `Handler` is the seam. No additional abstraction layer.**
>
> - `tauriel_core` produces exactly **one Shelf `Handler`** (`FutureOr<Response> Function(Request)` — transport-agnostic by type).
> - v0.1 macOS: `shelf_io.serve(handler, '127.0.0.1', port)` — loopback HTTP is just the first adapter.
> - iOS later: the Swift host bridges `WKURLSchemeTask` → in-process Shelf `Request` → same handler → streams the `Response` back via `didReceive` chunks. No socket.
> - **SSE is modeled as a streamed `Response` body** (`Content-Type: text/event-stream`), so the event bus rides either transport unchanged.
> - Per findings filter: **no named `TaurielTransport` interface until the iOS spike passes** — a one-implementation interface adds a layer with no second consumer. The seam is documented, not reified.
>
> Validation gate: iOS spike must demonstrate: `WKURLSchemeTask` incremental `didReceive` delivery feeding an htmx 4 fetch-based SSE stream (connect, event dispatch, reconnect behavior).

### From `docs/research/07-mvp-reboot-research.md` – "macOS + iOS Runtime Architecture"
<!-- source: docs/research/07-mvp-reboot-research.md#5-macos--ios-runtime-architecture -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **iOS (the hard part):** there is **no officially supported standalone Dart on iOS**. `dart compile` has no iOS target; JIT is impossible (W^X). The only proven path is what Flutter does: build `gen_snapshot` + static `dart_precompiled_runtime` from dart-lang/sdk source for arm64-ios and link the AOT snapshot into the app — unsupported, DIY, must be maintained across SDK releases. App Store-legal (it's exactly what Flutter ships).
>
> Realistic iOS architecture (= Tauri v2's shape, the closest prior art):
> - **Thin Swift host** (generated Xcode project) owns `UIApplicationMain`, `UIWindow`, `WKWebView`.
> - **`WKURLSchemeHandler`** serves content over a custom scheme (`tauriel://localhost`) — WKWebView forbids registering http(s) handlers; Capacitor/Tauri both do this. Localhost sockets *are* allowed on iOS but die on backgrounding (restart-on-foreground dance) and need an ATS exception — acceptable for a dev-mode/MVP fallback, not the endgame.
> - **SSE over custom scheme:** `EventSource` doesn't work on custom schemes, but **htmx 4's SSE is fetch-based** — `WKURLSchemeTask.didReceive` supports incremental delivery, so streaming plausibly works through the scheme handler. Must be validated by spike.

### From `docs/ROADMAP.md` – "Phase 1: v0.1 – macOS MVP"
<!-- source: docs/ROADMAP.md#phase-1-v01--macos-mvp -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Success Criteria:
> - [ ] Dev-loop spike concluded; iOS feasibility spike concluded or deferred with a recorded roadmap decision
>
> Phase 2: v0.2 – Native polish + cross-platform:
> - [ ] iOS shell (thin Swift host, scheme-handler transport adapter) — gated on the v0.1 iOS feasibility spike

## Deeper Context

- `docs/DECISIONS.md#current-adrs` – ADR-004 is the current transport-seam decision; older "Still Current" rows can be stale where ADR-004 or the rebooted PRD is more specific.
- `docs/ARCHITECTURE.md#system-overview` – current desktop data flow and no-JS-native-bridge baseline; treat HTMX 2.x/Shoelace rows as stale for v0.1 reboot work.
- `docs/STACK.md#frameworks--libraries` – Dart/Shelf/FFI/test baseline; HTMX and Shoelace rows are stale against the rebooted PRD.
- `docs/UBIQUITOUS_LANGUAGE.md#core-framework` – canonical terms: Event Bus, Emit, IPC, Shell, Webview, Vendored assets.
- `docs/LEARNINGS.md#htmx--sse` – htmx 4 SSE is fetch-based and `pauseOnBackground: true` drops SSE when the webview is hidden.

## Acceptance Scenarios

- [x] **S01 [OC01] [TI01,TI02] Dart AOT feasibility is proven or refuted on device**
  - **Given** an arm64 iOS device or an explicitly documented lack of required device/toolchain access
  - **When** the spike attempts to build `gen_snapshot` plus `dart_precompiled_runtime`, link an AOT snapshot into a minimal Swift host, and run it
  - **Then** the spike report records either device evidence that Dart code executed in the host or the exact blocker that prevents concluding AOT feasibility

- [x] **S02 [OC02] [TI03] Scheme handler serves the shared Shelf handler**
  - **Given** the S01 `TaurielApp.buildHandler` contract produces a Shelf `Handler`
  - **When** the Swift host routes `WKURLSchemeTask` requests through an in-process Shelf `Request` adapter
  - **Then** `tauriel://localhost/` renders content from the same handler path without adding a named `TaurielTransport` interface, trusting loopback, or using socket identity

- [x] **S03 [OC03] [TI04] htmx 4 fetch SSE works through incremental delivery**
  - **Given** a page loaded through `WKURLSchemeHandler` includes the vendored htmx 4 htmax bundle and subscribes to the Tauriel SSE stream
  - **When** the Dart side emits a named event, the stream is interrupted, and the page reconnects
  - **Then** the device evidence shows connect, named-event dispatch, and reconnect behavior through `WKURLSchemeTask.didReceive` chunks, or records the precise WebKit/htmx/runtime failure

- [x] **S04 [OC04] [TI05] Inconclusive or failed spike defers iOS explicitly**
  - **Given** any required AOT, Swift host, scheme handler, or SSE validation step cannot be completed inside the spike boundary
  - **When** the spike result is recorded
  - **Then** the report classifies the outcome as `no-go` or `defer`, `docs/ROADMAP.md` states that iOS is deferred until the spike is re-run, and v0.1 macOS success criteria remain unblocked except for recording the decision

- [x] **S05 [OC04] [TI05] Successful spike gates v0.2 iOS shell work**
  - **Given** Dart AOT, scheme-handler rendering, and SSE reconnect evidence all pass on device
  - **When** the spike result is recorded
  - **Then** the report classifies the outcome as `go`, `docs/ROADMAP.md` keeps iOS shell work in v0.2 behind the recorded evidence, and no v0.1 iOS shell deliverable is added

## Structural Criteria

- [x] S12 does not ship an iOS shell, Xcode template, CLI iOS workflow, or App Store packaging as v0.1 product code.
- [x] All experimental source, build products, and third-party checkouts used only for the spike live outside tracked product surfaces; durable conclusions live in a dated report under `docs/research/`.
- [x] The spike report includes enough commands, toolchain versions, device/runtime targets, logs, and failure artifacts for another maintainer to reproduce or challenge the conclusion.
- [x] The core transport contract remains a single Shelf `Handler`; any prototype adapter is clearly labeled spike-only and does not introduce a production `TaurielTransport` abstraction.

## Scope & Boundaries

### Work Areas
- `.agent_temp/ios-feasibility-spike/` or another untracked scratch workspace for Swift/Xcode/Dart SDK spike artifacts
- `docs/research/ios-feasibility-spike-*.md` durable spike report with evidence, outcome, and reproduction details
- `docs/ROADMAP.md#phase-1-v01--macos-mvp` and Phase 2 iOS gating text
- Prototype Swift `WKURLSchemeHandler` adapter that maps requests to a Shelf `Request` shape and streams response chunks
- Prototype page/assets using vendored htmx 4 htmax and Tauriel SSE event delivery
- Evidence collection: Xcode/device logs, WebKit console output, screenshots if useful, and command transcripts

### What We're NOT Doing
- Shipping an iOS shell in v0.1 – S12 only gates future roadmap work.
- Adding a production transport abstraction – ADR-004 forbids a named `TaurielTransport` until the spike passes.
- Replacing the macOS webview C lib path – ADR-002 keeps macOS v0.1 on the current low-risk shell path.
- Solving App Store signing, generated Xcode projects, path configuration, bridge components, or native navigation – those are v0.2+ work after a `go`.
- Treating simulator-only success as full proof – FR14 requires arm64-ios device evidence; simulator support is optional and needs its own runtime build.

## Architecture Decision

**Approach**: Run a spike-only Swift host that consumes the existing Shelf `Handler` seam and records durable evidence in docs; product code remains macOS-only unless the roadmap decision later says otherwise.
**Why this over alternatives**: The PRD asks to prove or refute the risky claims before productizing an iOS adapter, and ADR-004 deliberately avoids a production transport layer before that evidence exists.

## Technical Overview

The spike has three linked proof points: Dart AOT executes in a thin Swift host, `WKURLSchemeHandler` maps webview requests to the same Shelf handler shape used by macOS, and htmx 4 fetch-based SSE survives custom-scheme streaming and reconnect. Treat each proof point as independently reportable: a failure in one step still produces a useful `no-go` or `defer` decision if the report records commands, environment, logs, and the exact failing boundary.

## Code Patterns & External References

```
# type | path#anchor                                                 | why needed
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler | Shared Shelf Handler seam consumed by the scheme-handler prototype
file   | packages/tauriel_core/lib/src/event_bus.dart#EventBus.stream    | SSE stream source that must remain a streamed response body
file   | packages/tauriel_core/lib/src/event_bus.dart#AppEvent.toSse      | Named SSE event wire format for the spike page
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell.run         | Current shell split: main-thread webview owner plus server isolate
file   | packages/tauriel_components/lib/src/asset_bundle.dart#AssetBundle | Existing vendored asset locator; S05 may replace stale HTMX 2.x names before execution
doc    | docs/adrs/004-transport-seam.md#decision                        | Transport seam and no-production-transport-interface rule
doc    | docs/research/07-mvp-reboot-research.md#5-macos--ios-runtime-architecture | iOS runtime and scheme-handler risk analysis
doc    | docs/ROADMAP.md#phase-1-v01--macos-mvp                          | Roadmap decision target
```

## Constraints & Gotchas

- **Critical**: Device proof means arm64-ios device execution; simulator success can be supporting evidence only.
- **Constraint**: `WKURLSchemeHandler` cannot register `http` or `https`, so the prototype uses a custom scheme such as `tauriel://localhost`.
- **Avoid**: EventSource-based SSE validation – the relevant mechanism is htmx 4 fetch/ReadableStream SSE via htmax.
- **Constraint (resolved 2026-07-08)**: No wall-clock timebox – the spike is agent-executed and runs to evidence-completion in a single execution, ending with an explicit verdict `VALIDATED` / `REFUTED` / `INCONCLUSIVE`. On `INCONCLUSIVE` (or a run ending without a verdict), record `defer`; do not silently keep iOS committed on the roadmap (see DECISION NOTE `ios-spike-timebox-duration` and `docs/DECISIONS.md#still-current` "Spike stop conditions (FR13/FR14)").
- **NOTICED**: `docs/STACK.md`, `docs/ARCHITECTURE.md`, and `docs/UBIQUITOUS_LANGUAGE.md` still contain HTMX 2.x/Shoelace or localhost-only wording; the rebooted PRD and ADR-004 are authoritative for this FIS.
- **Constraint**: The flagship consumer (DartClaw, `docs/specs/dartclaw-host-app-requirements.md` R7) gates its mobile roadmap on this spike's SSE-through-scheme-handler result; the plan allows pulling S12 forward once its W2 dependencies (S01, S04, S05) complete. Background/foreground observations are evidence for that consumer, not extra proof points for the go/no-go itself.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Spike inputs and stop condition are reproducible before experiment work starts
  - Create an untracked scratch workspace for generated Swift/Xcode/Dart SDK artifacts and a dated `docs/research/ios-feasibility-spike-*.md` report skeleton with environment, commands, evidence, verdict, and outcome sections (verdict is the mandatory `VALIDATED`/`REFUTED`/`INCONCLUSIVE` stop condition).
  - **Verify**: `rg -n "Environment|Commands|Evidence|Verdict|Outcome" docs/research/ios-feasibility-spike-*.md`

- [x] **TI02** Dart AOT execution in a thin Swift host is proven or blocked with evidence
  - Follow `docs/research/07-mvp-reboot-research.md#5-macos--ios-runtime-architecture`; use arm64-ios `gen_snapshot` plus `dart_precompiled_runtime` if available, and mark simulator-only evidence as supporting rather than conclusive.
  - **Verify**: `rg -n "dart_precompiled_runtime|gen_snapshot|arm64-ios|TAURIEL_DART_AOT_OK|AOT blocker" docs/research/ios-feasibility-spike-*.md`

- [x] **TI03** Scheme-handler prototype routes webview requests through the shared Shelf handler
  - Consume `packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler`; prototype `WKURLSchemeTask` to Shelf `Request` mapping as spike code only, with no production `TaurielTransport` abstraction.
  - **Verify**: `rg -n "WKURLSchemeTask.*Shelf Request|TaurielApp.buildHandler|tauriel://localhost|no production TaurielTransport" docs/research/ios-feasibility-spike-*.md`

- [x] **TI04** htmx 4 fetch SSE delivery and reconnect are validated or refuted
  - Use vendored htmx 4 htmax assets from S05 when available; verify connect, named-event dispatch, forced interruption, and reconnect through incremental `didReceive` chunks. While the device rig is in hand, also background/foreground the host app and record the observed effects on the server isolate and on in-flight SSE responses (evidence-only; no lifecycle mitigation is designed in this spike).
  - **Verify**: `rg -n "htmax|fetch-based SSE|didReceive|named event|reconnect|pauseOnBackground: false" docs/research/ios-feasibility-spike-*.md && rg -n "background|foreground" docs/research/ios-feasibility-spike-*.md`

- [x] **TI05** Roadmap decision is recorded from the evidence
  - Classify the result as `go`, `no-go`, or `defer`; update `docs/ROADMAP.md` so Phase 1 records the spike conclusion and Phase 2 either keeps iOS shell work gated by `go` evidence or defers it until the spike is re-run.
  - **Verify**: `rg -n "iOS feasibility spike.*(go|no-go|defer|deferred)|Outcome: (go|no-go|defer)" docs/ROADMAP.md docs/research/ios-feasibility-spike-*.md`

### Testing Strategy

- [TI02,TI03,TI04] This is an evidence spike, so device/Xcode logs and the dated research report are the primary proof. Automated Dart unit tests are not sufficient for the iOS runtime and WebKit scheme-handler claims.

### Validation

- [TI05] Final validation requires reviewing the report and roadmap together: every `go`, `no-go`, or `defer` claim must cite the corresponding AOT, scheme-handler, and SSE evidence state.

### Execution Contract

- [TI01] If no physical iOS device, Xcode signing path, or Dart SDK build path is available, continue only far enough to document the blocker and record `defer`; do not mark the spike `go` from simulator-only or desktop-only evidence.

## Final Validation Checklist

- [x] `docs/research/ios-feasibility-spike-*.md` contains explicit AOT, scheme-handler, SSE reconnect, and roadmap outcome sections.
- [x] `docs/ROADMAP.md` reflects exactly one outcome: `go`, `no-go`, or `defer`.
- [x] No tracked v0.1 product code adds an iOS shell, generated Xcode template, or production transport abstraction.

## Implementation Observations

> _Managed by exec-spec post-implementation – append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

#### DECISION NOTE: ios-spike-timebox-duration

Decision-Key: ios-spike-timebox-duration
Altitude: fis-local
Affected surface: the spike's stop condition and the FR14 roadmap go/no-go/defer classification.
Decision: no wall-clock timebox — the spike is agent-executed and runs to evidence-completion in a single execution; the executor must record an explicit verdict VALIDATED / REFUTED / INCONCLUSIVE, and the FR14 default (iOS deferred from the roadmap until the spike is re-run) fires on a recorded INCONCLUSIVE or on a run ending without a verdict.
Rationale: timeboxes are human-effort constructs; the defer-on-inconclusive default protects the v0.1 release without an effort ceiling (user, 2026-07-08 preflight interview).
Evidence: docs/DECISIONS.md Still Current 'Spike stop conditions (FR13/FR14)'.
