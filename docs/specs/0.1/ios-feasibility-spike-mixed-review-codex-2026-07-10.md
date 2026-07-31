# iOS Feasibility Spike – Code and Gap Review

## Review Scope

- **Requirements baseline**: `docs/specs/0.1/s12-ios-feasibility-spike.md`
- **Implementation target**: `docs/research/ios-feasibility-spike-2026-07-10.md`, `docs/ROADMAP.md`, `.agent_temp/ios-feasibility-spike/hello.dart`, `.agent_temp/ios-feasibility-spike/scheme_handler_probe.dart`, `.agent_temp/ios-feasibility-spike/TaurielSchemeHandler.swift`, and the S12 task-checkbox edits
- **Review mode used**: mixed
- **Resolved chain**: code, gap
- **Intent Context**: S12 OC01–OC04, Acceptance Scenarios S01–S05, Structural Criteria, Work Areas, explicit v0.1/iOS non-goals, and the `ios-spike-timebox-duration` decision note; Product vision/non-goals from `docs/PRODUCT.md`; transport constraints from ADR-004
- **Project Rules Context**: `CLAUDE.md` project constraints, `docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`, `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md`, `docs/ARCHITECTURE.md`, and `docs/UBIQUITOUS_LANGUAGE.md`
- **Reconciliation Ledger**: no S12 ledger exists
- **Report location**: tier 2 spec-directory match

Fan-out was required by the proof-bearing spike artifacts and multi-surface FIS, but unavailable because the agent thread limit was reached. Both lenses and the boundary pass were completed inline over the caller-pinned six-file implementation scope.

## Executive Summary

The `INCONCLUSIVE` verdict is supported. The report distinguishes arm64 iOS compile evidence from on-device execution, the Dart-side Shelf/SSE probe from the missing Swift-to-Dart and WebKit path, and unobserved lifecycle behavior from verified behavior. The roadmap now records the decision without blocking v0.1: iOS is absent from Phase 2's committed goal and success criteria and appears only as deferred Future/Backlog work pending a future `VALIDATED` rerun.

Applied inline severity calibration (Findings Filter skipped: no Critical findings and <=5 total).

## Verdict

| Dimension     | Score | Threshold | Status |
|---------------|-------|-----------|--------|
| Functionality | 10/10 | >= 7      | PASS |
| Completeness  | 10/10 | >= 9      | PASS |
| Wiring        | 10/10 | >= 8      | PASS |

**Overall: PASS**

CONVERGED

Auto-Remediation: CLEAR

Code readiness: **Ready** – 0 CRITICAL, 0 HIGH, 0 MEDIUM, 0 LOW.

Mixed overall readiness: **Ready / PASS**.

## Coverage Matrix

| Surface | Evidence read | Positive proof | Falsifier attempted | Result |
|---|---|---|---|---|
| OC01 / S01 – Dart AOT device feasibility | FIS; report Environment, Commands, AOT Evidence, Verdict; `hello.dart`; generated object metadata | Flutter 3.44.1 revisions are pinned; snapshot assembly/object contain Dart snapshot symbols and `TAURIEL_DART_AOT_OK`; object reports platform IOS/minOS 15.0 | Looked for a standalone runtime link, Swift-host execution, device/signing path, or wording that promoted compile-only evidence to execution proof | covered – exact blockers recorded; no execution overclaim |
| OC02 / S02 – shared Shelf `Handler` through scheme adapter | FIS; ADR-004; Dart probe; Swift adapter; report scheme-handler section | Production `TaurielApp.buildHandler()` accepts `tauriel://localhost` page/events requests; spike adapter compiles for arm64 iOS and models streamed response callbacks | Looked for an actual Swift-to-Dart ABI bridge, running `WKURLSchemeTask`, socket reliance, or a named production transport abstraction | covered – missing end-to-end seam is explicit |
| OC03 / S03 – htmx/WebKit SSE and reconnect | FIS; Dart probe; vendored-asset evidence; report SSE section | Production streamed Shelf response delivers handshake plus named events across two Dart-side connections; htmax and `pauseOnBackground: false` inputs are identified | Looked for WebKit `ReadableStream` delivery before `didFinish`, named-event dispatch in WebKit, forced WebKit cancellation, and htmx reconnect evidence | covered – all device/WebKit claims remain unvalidated, not promoted |
| Lifecycle evidence | FIS TI04 and Constraints; report lifecycle section | Required observations and rerun questions are enumerated | Looked for any claim that background/foreground, isolate suspension, task cancellation, or reconnect was observed | covered – explicitly `not observed` |
| OC04 / S04 – `INCONCLUSIVE` results in actual roadmap defer | FIS; report Summary/Verdict/Outcome; roadmap Phase 1, milestone table, Phase 2 goal/success criteria, Future/Backlog | Report and Phase 1 text consistently record `INCONCLUSIVE` and `defer`; v0.1 remains macOS-only; Phase 2 excludes iOS; Future/Backlog requires a future `VALIDATED` rerun before rescheduling | Checked whether iOS remained an active phase success criterion despite the declared defer | covered – roadmap now implements actual deferral |
| S05 – successful-spike branch | FIS; report Verdict/Outcome; roadmap | No `go` or on-device validation is claimed | Looked for accidental activation of the success-only branch | covered – antecedent is false and outcome is defer |
| Structural – no shipped iOS product surface | Git status/diff; `.gitignore`; scoped files | Experimental source/build products remain under ignored `.agent_temp`; only durable report/roadmap/FIS docs are tracked | Searched scoped product changes for an Xcode template, iOS CLI workflow, shell, or App Store packaging | covered |
| Structural – reproducible/challengeable evidence | Report Environment/Commands/Evidence; object metadata; caller-provided probe results | Host, Xcode/SDK, Dart, Flutter/framework/engine versions, commands, exits, hashes, targets, and blockers are recorded | Checked whether Flutter artifact identity, iOS object platform, unsupported Dart target output, device counts, or signing state were omitted | covered |
| Structural – one Shelf seam/no production abstraction | ADR-004; `scheme_handler_probe.dart`; `TaurielSchemeHandler.swift`; report | Real Dart handler is exercised; Swift types are explicitly spike-only; no tracked `TaurielTransport` is introduced | Searched for socket identity assumptions, a second core handler, or production bridge code | covered |
| FIS checkbox edits | S12 TI01–TI05 and their Verify lines; report sections | Every checked implementation task has a corresponding durable evidence or blocker section | Tested whether any checked task was supported only by a keyword or compile stub while the report claimed validation | covered – task checks record experiment completion, not a `VALIDATED` result; acceptance/structural/final closure remains with exec-spec |

## Guardrails Coverage

Guardrails Coverage: 15 checked, 0 findings.

Checked: strict S12 scope; pure-Dart product constraint; no Flutter product/runtime dependency; no Node/npm; no CDN; no custom JS/native bridge; one Shelf `Handler`; streamed SSE response; no socket-security assumption; no production transport abstraction; no v0.1 iOS shell; scratch artifacts under `.agent_temp`; no branch/commit activity; current terminology; evidence-first claims. The installed Flutter toolchain is used only for a supporting untracked compile probe and does not become a product dependency.

## Code Findings

No findings. Architecture and code quality hold for the spike boundary. The Swift adapter is intentionally non-production and the report accurately states that it lacks the Dart ABI bridge. No security lens was requested; the scratch-only adapter introduces no shipped trust boundary, so production hardening is excluded by the S12 non-goals rather than treated as completed work.

## Gap Findings

No findings.

## Resolved During Review

The first pass found that the roadmap still listed the iOS shell as a Phase 2 success criterion despite the report's `defer` outcome. The implementation owner removed iOS from the Phase 2 goal and success criteria and added it to Future/Backlog with the required future-`VALIDATED` gate. The narrow rerun confirmed the report, Phase 1 record, Phase 2 commitments, and backlog now express one coherent state.

## Cross-Lens Synthesis

No AOT, Shelf, WebKit/SSE, lifecycle, or roadmap claim crosses its evidence boundary. Compile-only results stay supporting, runtime and WebKit paths stay unvalidated, lifecycle stays unobserved, and iOS remains outside committed v0.2 success criteria until a future `VALIDATED` rerun.

## Critic Coverage

Attacked: unsupported stock-Dart target versus Flutter-generated snapshot; arm64 versus iOS-platform object identity; build versus execution; shared-handler type shape versus a real ABI bridge; Dart stream reconnect versus htmx/WebKit reconnect; repeated `didReceive` calls versus progressive JavaScript consumption; compile success versus device behavior; background/foreground unknowns; task checkbox wording versus outcome wording; and a gated Phase 2 criterion versus an actual deferral. No additional weakness survived calibration.

## Compliance

- Guidelines adherence: compliant.
- Architecture patterns: the Shelf Handler remains the seam; no production transport interface or product shell was introduced.
- Domain language: Handler, Event Bus/SSE, Shell, Webview, and Vendored assets remain consistent with project usage.
- Security awareness: no obvious secret, unsafe external input, or shipped trust-boundary change in the scoped spike artifacts.
- Cleanup required: none; scratch source and build products are intentionally ignored under `.agent_temp/ios-feasibility-spike/`.

## Verification Evidence

- Reused fresh caller evidence: `dart analyze` clean; `dart test packages/tauriel_core` 52/52; strict Swift format lint clean; Swift adapter arm64 iOS object compile exit 0; stock Dart iOS target attempt exit 128; physical devices 0, simulator runtimes 0, signing identities 0.
- Reviewer reran `dart run .agent_temp/ios-feasibility-spike/scheme_handler_probe.dart`: exit 0 with `TAURIEL_SHELF_SCHEME_OK` and `TAURIEL_SSE_RECONNECT_OK`.
- Reviewer ran Dart formatter check on both scratch Dart files: 0 changes.
- Reviewer inspected generated AOT object contents: Dart snapshot symbols and `TAURIEL_DART_AOT_OK` are present.
- Reviewer ran `xcrun vtool -show-build` on the AOT and Swift objects: both platform IOS, minOS 15.0; Swift object SDK 26.5.
- Reviewer reran roadmap/report consistency after remediation: Phase 2 goal and success criteria contain no iOS commitment; Future/Backlog contains one deferred iOS-shell item gated on `VALIDATED`; Phase 1 records the `INCONCLUSIVE`/defer decision.
- Device execution, a real Swift-to-Dart bridge, WebKit incremental-stream behavior, htmx dispatch/reconnect, and lifecycle transitions were unavailable by definition of the recorded blocker and were not claimed as verified.

## Readiness

**PASS / Ready** – no open findings. The recorded `INCONCLUSIVE`/defer outcome satisfies S12 and leaves v0.1 unblocked.
