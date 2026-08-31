# macOS webview shell and dylibs – code and gap review

## Executive Summary

S07's core topology works: the signed native child owns AppKit thread 0, opens the served loopback URL, applies
`AppConfig`, reports readiness, and exits cleanly across the exercised window, interrupt, server-crash, and kill
paths. The two Fix-routed defects are remediated and regression-proved. Two MEDIUM code Notes and two MEDIUM
documentation-reconciliation Notes remain; none gates readiness.

Review mode used: `mixed`

Resolved chain: `code,gap`

Code readiness: **Ready** – 0 CRITICAL, 0 HIGH, 4 MEDIUM, 0 LOW open findings.

Mixed overall readiness: **Ready**

## Verdict

| Dimension     | Score | Threshold | Status |
|---------------|-------|-----------|--------|
| Functionality | 8/10  | >= 7      | PASS |
| Completeness  | 10/10 | >= 9      | PASS |
| Wiring        | 9/10  | >= 8      | PASS |

**Overall: PASS**

CONVERGED

Auto-Remediation: CLEAR

Findings Filter: 5 validated, 1 downgraded from HIGH to MEDIUM, 1 withdrawn. The withdrawn Ctrl+C escalation
finding was falsified by the controlled shell's default SIGINT behavior and the real Ctrl+C smoke.

Affected-finding rerun: C02 and C03 resolved; their production paths and regressions pass. C01/C04/G01/G02 were
not reopened.

Partition strategy: vertical-slice

Partition map: native-helper/artifacts (7 files), resolver/process-launch (5 files), supervision/FFI-retirement
(11 files).

Fan-out impact: the native UI/process slice and whole-change Critic were delegated. The four-slot concurrency cap
prevented independent leaf agents for every code/gap partition; resolver and supervision partitions were reviewed
inline with the same coverage/falsifier matrix. This reduces reviewer redundancy, not inspected surface.

Report location: tier 2 spec-directory match.

## Scope and Context

- Review target: all current S07 worktree changes, including untracked Objective-C source, build/smoke scripts,
  arm64/x64 executables, tests, and obvious callers/consumers.
- Requirements baseline: `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md` post-change version; Required
  Context in that FIS is authoritative. Load-bearing Deeper Context anchors resolve to ADR-006, ADR-002, the S07
  recommendation, S01, and `docs/LEARNINGS.md`.
- Intent Context: S07 Intent, OC01–OC04, S01–S07, Structural Criteria, Work Areas, explicit non-goals, ADR-006,
  and `docs/PRODUCT.md`/PRD constraints inlined by the FIS.
- Project Rules Context: `CLAUDE.md`; `docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`;
  `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md`; `docs/ARCHITECTURE.md`; and
  `docs/UBIQUITOUS_LANGUAGE.md`.
- Reconciliation Ledger: none exists at
  `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.reconciliation-ledger.md`.

## Coverage Matrix

| Surface | Evidence read | Positive proof | Falsifier attempted | Result |
|---|---|---|---|---|
| OC01/S01 native window and process ownership | FIS; `tauriel_shell.m`; `native_shell.dart`; template caller; visual/process probes | Real WKWebView rendered the served page; frontmost 980×760 titled window; shell PID differs from Dart; Dart owns zero windows | Window before bind, same PID, hidden window, wrong title/size, Dart window-server ownership | covered |
| S02 startup ordering | `ffi_shell.dart`; `native_shell_test.dart`; `shell_protocol_test.dart` | Setup failure produces `TaurielStartupException` and records zero process starts | Setup fails before port handshake but shell still spawns | covered |
| OC02/S03 artifact diagnostics | `native_resolver.dart`; resolver tests; actual binaries | Missing, unsupported, wrong-arch, and Gatekeeper strings map to the shared taxonomy and include path/host | Absent file, unsupported ABI, bad CPU type, system-policy rejection | covered |
| OC03/S04 window close and Ctrl+C | monitor/lifecycle code; FFI tests; real window smoke | Clean close and real parent Ctrl+C stop both sides; port-rebind tests pass | Signal before process attach, interrupt reason lost, cleanup failure | covered; C02 resolved |
| OC03/S05 kill matrix | native stdin/kqueue watchers; kill smoke | Parent SIGKILL, shell SIGKILL, and kqueue with stdin independently held open all passed; no orphan/port leak | Each process killed; stdin EOF isolated from NOTE_EXIT | covered for attach mode; C01 covers blocked serve handshake |
| OC03/S06 asynchronous server crash | `runtime.dart`; `ffi_shell.dart`; crash tests | Server closes before reporting, shell terminates, port rebinds, and the causal error survives a throwing shell close | App cleanup throws; shell cleanup throws while failure is active | covered for shell cleanup – C02 resolved; C04 remains Note |
| OC01/S07 inspector flag | Dart argv tests; native parser; webview 0.12 Cocoa source | `debug:true` emits `--debug`; false omits it; shell passes the boolean to `webview_create`; upstream enables developer extras/inspectable only when true | False accidentally enables flag; true dropped between Dart/native/webview | covered |
| TI01 native helper/menu/focus | native source; binary symbols; real visual probe | App/Edit menus visible; source defines Cmd+Q/C/V; queued activation runs on Cocoa main loop; real window is frontmost | Missing menu, activation before event loop, absent webview symbols | covered; submenu automation blocked by macOS Accessibility, source-inspected |
| TI01 `--serve-cmd` | FIS discovered contract; native source; real serve smoke and oversized-line regression | Command reported URL, window-ready marker emitted, graceful close returned 0, child was gone; oversized unterminated input is rejected | No URL/newline, parent death during handshake, oversized first line | covered for URL framing – C03 resolved; C01 remains Note |
| TI02/TI03 resolution and spawn | resolver/lifecycle code and tests | Host path, argv, readiness marker, clean exit mapping, and public `Tauriel.run` signature pass | Missing marker with exit 0, nonzero exit, spawn exception, setup failure | covered |
| TI05 supervision relocation | core/FFI runtime and tests | Failure notification occurs after server close; monitor handles pre-attach reason; port releases; shell-close failure cannot replace the crash | Failure races shell exit; teardown throws; process not yet attached | C02 resolved; C04 remains Note |
| TI06 FFI retirement | deletions, barrel/pubspec/gitignore, repo-wide `rg` | No Dart webview symbols/AppKit calls remain; `ffi`/`ffigen` removed; analyzer clean | Deleted symbol still referenced by production, tests, exports, config, or docs | finding – G01 for authoritative docs; code wiring covered |
| TI07 artifacts/build/sign/package selection | source/script/README; `file`, `codesign`, hashes; Pub dry-run inventory | Thin arm64/x64 executable modes, valid ad-hoc signatures, documented hashes, both artifacts selected for publication | Wrong arch, invalid signature, missing executable bit, omitted Pub payload | covered; package-wide publish has unrelated pre-existing metadata/license blockers |
| Downstream bundle consumer | ADR-006; S07 non-goal; S11 FIS | ADR/FIS consistently assign `Contents/MacOS/tauriel_shell` placement to S11 | S11 implementation can pass while omitting the shell | finding – G02 |

## Guardrails Coverage

Guardrails Coverage: 8 checked, 0 findings.

Checked: native child owns thread 0; no Dart AppKit/webview calls; server remains on `127.0.0.1`; no custom
JS/native bridge; no Flutter/Node/npm; artifacts remain vendored/local; `Tauriel.run` and top-level setup contract
remain stable; changes stay within the ADR-006/S07 process topology. Sources: `CLAUDE.md` “Do Not / Never”,
`docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`, and the FIS Structural Criteria.

## Cross-Lens Synthesis

The code and gap lenses agree that the shipped attach-mode path is substantive and end-to-end. C02 now preserves
the causal runtime failure through shell/server cleanup, and C03 now rejects an unterminated oversized URL line.
The remaining C01/C04 findings are Note-routed edge paths. The documentation findings are reconciliation-class only
and do not reduce the gap scores. Refactor-invariant checks found no live Dart reference to the retired FFI layer;
they did find stale authoritative descriptions and the downstream S11 packaging omission.

## Code Findings

### C01 – Parent death can orphan a shell blocked in the serve-command URL handshake

- Reviewer: `andthen-review-critic`
- Severity: MEDIUM (Findings Filter downgraded from HIGH)
- Confidence: 100
- Location: `packages/tauriel_ffi/native/tauriel_shell.m:131`
- Scope relation: primary
- Finding: `start_serve_command()` blocks in `fgets()` before either stdin or kqueue parent-death watchdog is
  installed.
- Threatened assumption or invariant: parent death must terminate every shell state without leaving the shell,
  command child, or bound port behind.
- Evidence: the blocking first-line read occurs at lines 164–170; `getppid`, kqueue registration, and watchdog
  threads are created only at lines 280–292 and 379–395. A command that never emits a newline prevents supervision
  from starting.
- Impact: killing the launcher during this handshake can leave the shell and serve child alive. Severity is MEDIUM
  because `--serve-cmd` is required insurance but is not the v0.1 runtime topology.
- Suggested fix: establish parent-death monitoring before the command handshake and make the first-line wait
  cancellable or bounded; terminate the command subtree on cancellation.
- Verification needed: run a serve command that never emits a line, hold stdin open independently, kill the parent,
  and assert shell, command subtree, and port disappear.
- Class: `code-defect`
- Routing: Note – TI01 makes it primary, but the safe lifecycle/timeout design is not uniquely mechanical.

### C02 – RESOLVED – Runtime server failure was replaced when shell cleanup also failed

- Reviewer: `andthen-review-critic`
- Severity: MEDIUM
- Confidence: 100
- Status: RESOLVED
- Location: `packages/tauriel_ffi/lib/src/ffi_shell.dart:44`
- Scope relation: primary
- Finding: a `ServerIsolateFailure` thrown by either runtime-failure branch is replaced when `_shell.close()` throws
  from the enclosing `finally`.
- Threatened assumption or invariant: the causal server crash remains the developer-visible primary error while
  teardown errors remain secondary.
- Evidence: `FfiShell.run()` now records the active error/stack, executes shell and server cleanup independently,
  logs secondary cleanup failures, and rethrows the original with `Error.throwWithStackTrace`.
- Impact: cleared.
- Suggested fix: implemented.
- Verification needed: satisfied – the combined asynchronous crash + `_FakeShell(closeError: ...)` regression
  preserves `ServerIsolateFailure` and rebinds the port.
- Class: `code-defect`
- Routing: Cleared – the Fix-routed defect and regression are complete.

### C03 – RESOLVED – Oversized unterminated serve output was accepted as a truncated URL

- Reviewer: `andthen-review-critic`
- Severity: MEDIUM
- Confidence: 100
- Status: RESOLVED
- Location: `packages/tauriel_ffi/native/tauriel_shell.m:164`
- Scope relation: primary
- Finding: a full 4095-byte `fgets()` result without CR/LF is accepted as the complete reported URL.
- Threatened assumption or invariant: the discovered TI01 protocol consumes one complete newline-terminated first
  line, never a truncated prefix.
- Evidence: the parser now requires `strpbrk(..., "\r\n")` to find a terminator before accepting the URL and emits
  an explicit protocol error otherwise.
- Impact: cleared.
- Suggested fix: implemented.
- Verification needed: satisfied – the real host-binary regression emits 4096 bytes before newline and proves a
  nonzero exit, the protocol error, and no window-ready marker.
- Class: `code-defect`
- Routing: Cleared – the Fix-routed defect and real native regression are complete.

### C04 – App cleanup can erase the causal asynchronous server crash

- Reviewer: `andthen-review-critic`
- Severity: MEDIUM
- Confidence: 100
- Location: `packages/tauriel_core/lib/src/runtime.dart:180`
- Scope relation: primary
- Finding: if `app.close()` throws after an asynchronous crash, execution never sends `_ServerRuntimeFailed`; the
  zone handler ignores the cleanup error because the asynchronous-failure completer is already complete.
- Threatened assumption or invariant: resources close before reporting, but cleanup cannot replace or erase the
  crash that initiated teardown.
- Evidence: `await app?.close()` is at lines 236–239, before notification at lines 240–257. The zone callback at
  lines 181–184 records only the first failure.
- Impact: the parent receives only generic isolate-exit evidence and loses the original crash/stack.
- Suggested fix: capture cleanup failure separately, always notify with the original runtime failure, and attach or
  log cleanup detail.
- Verification needed: introduce a throwing app-resource close after an asynchronous crash; assert the original
  crash survives and the port releases.
- Class: `code-defect`
- Routing: Note – the invariant is clear, but a safe cleanup-failure seam and error-composition policy require design.

### Withdrawn – Ctrl+C needs signal escalation

The Findings Filter withdrew the Critic's HIGH candidate. Concrete falsifier: the controlled native child installs
no SIGINT handler, so SIGINT retains its terminating default; the real Ctrl+C window smoke confirms both processes
exit. A failed signal normally means the child has already exited, completing `exitCode`. No finding remains.

## Gap Findings

### G01 – Authoritative architecture and glossary still describe the retired Dart FFI topology

- Reviewer: Refactor Invariants / Gap Lens
- Severity: MEDIUM
- Confidence: 100
- Location: `docs/ARCHITECTURE.md:5`; `docs/ARCHITECTURE.md:12`; `docs/UBIQUITOUS_LANGUAGE.md:17`
- Scope relation: secondary
- Finding: the indexed Architecture and Ubiquitous Language documents still say Dart reaches the C library through
  pure FFI and that `tauriel_ffi` opens/owns the window, despite ADR-006 and the deletion of that entire layer.
- Threatened assumption or invariant: deletion completeness includes authoritative documentation consumers.
- Evidence: the worktree deletes `webview.dart`, generated bindings, ffigen config, exports, and dependencies; the
  cited documents retain the old mechanism while `CLAUDE.md` and ADR-006 describe the child process.
- Impact: future implementers receive contradictory component boundaries and canonical terminology.
- Suggested fix: describe `tauriel_ffi` as Dart-side shell-process resolution/supervision and `tauriel_shell` as the
  native process owning AppKit/Webview.
- Verification needed: repository search finds no current authoritative claim that Dart owns or directly calls the
  webview.
- Class: `spec-stale`
- Routing: Note – secondary documentation reconciliation; no implementation fix is authorized by this review.

### G02 – S11 can satisfy its bundle checks while omitting the required shell executable

- Reviewer: Boundary Pass / Gap Lens
- Severity: MEDIUM
- Confidence: 100
- Location: `docs/specs/0.1/s11-build-packaging-workflow.md:80`; `:152`; `:154`; `:252`
- Scope relation: secondary
- Finding: the future build/package FIS still copies and signs only `libwebview.dylib`; it never requires
  `Contents/MacOS/tauriel_shell`.
- Threatened assumption or invariant: S07's explicit bundle-placement deferral has a downstream owner whose proof
  cannot pass while producing a non-launchable app.
- Evidence: ADR-006 requires the shell beside the Dart executable, and S07 explicitly delegates this step to S11;
  S11's acceptance and verification text mentions only the dylib.
- Impact: a later S11 execution can pass its own tests while shipping an app whose default runtime cannot open a
  window.
- Suggested fix: amend/regenerate S11 with host-shell copy, executable mode, signing order, exact
  `Contents/MacOS/` placement, and bundle launch proof before S11 resumes.
- Verification needed: S11 tests fail when the helper is missing, misplaced, non-executable, or unsigned.
- Class: `spec-stale`
- Routing: Note – explicitly deferred to skipped S11 and outside S07 implementation scope.

## Refactor and Boundary Findings

- Deletion completeness: production Dart, tests, exports, pubspec, ffigen config, and generated binding references
  are removed. G01 records the authoritative documentation remnants.
- Lifecycle relocation: server cleanup now precedes runtime-failure notification and is executable in the passing
  crash/port test. C02 is resolved; C04 remains the separate child-isolate cleanup Note.
- Resolve-once/parameter threading: the resolved shell path is consumed once by the spawn path; no second path
  derivation or omitted correctness parameter was found.
- Partition boundary: G02 is the surviving S07-artifact → S11-bundle boundary defect. No contradictory partition
  result remained after synthesis.

## Critic Coverage

The delegated Critic attacked malformed/blocking serve handshakes, pre-attach termination, signal failure, process
exit races, cleanup exceptions, resolver taxonomy, stdin/kqueue coupling, source/binary drift, build/sign behavior,
and missing downstream consumers. It found no surviving weakness in exe-relative dylib resolution, current-host
artifact architecture/signature, attach-mode parent SIGKILL, shell SIGKILL propagation, kqueue-isolated death,
retired Dart bindings, or loopback startup ordering.

## Verification Evidence

- `dart test packages/tauriel_core` – 53/53 passed.
- `dart test packages/tauriel_ffi` – 18/18 passed after the debug-false regression was added.
- Affected rerun: `dart test packages/tauriel_ffi/test/shell_protocol_test.dart packages/tauriel_ffi/test/native_smoke_test.dart` – 11/11 passed, including both C02/C03 regressions.
- `dart analyze packages/tauriel_ffi` – no issues after remediation.
- `dart analyze` – no issues.
- `dart format --output=none --set-exit-if-changed ...` – 13 reviewed Dart files, 0 changes.
- `git diff --check` – passed.
- Existing direct evidence reused: Objective-C formatting clean; dual-arch native build/sign green; CLI AOT build
  green; real attach-mode smoke 473 ms; real `--serve-cmd` smoke exit 0 with child gone; real three-way kill matrix
  green.
- Visual/process validation: served page visible; frontmost 980×760 titled window; shell/Dart PIDs differ; Dart owns
  zero windows; native app/Edit menus visible; cleanup probe clean. Submenu inspection was blocked by macOS
  Accessibility, so Cmd+Q/C/V presence is source-confirmed rather than interactively confirmed.
- Artifact inspection: thin arm64/x64 Mach-O executables; valid ad-hoc signatures; README SHA-256 values match;
  webview symbols exist in both dylibs; shell links AppKit but not the dylib; Pub dry-run inventory includes both
  shell binaries. The dry-run's package LICENSE/metadata error predates S07 and is outside this story.

## Readiness and Remediation

- Code: **Ready**.
- Gap: **PASS** (Functionality 8, Completeness 10, Wiring 9).
- Mixed: **Ready**.
- Fix-routed: none; C02 and C03 are resolved.
- Note-routed: C01, C04, G01, G02.
- The recurring cleanup-causality trap matches `docs/LEARNINGS.md` “Nested cleanup preserves server shutdown”. The
  review remained read-only, so no Learnings or reconciliation ledger mutation was made.
