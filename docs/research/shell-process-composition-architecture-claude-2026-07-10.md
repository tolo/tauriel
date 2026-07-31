# Architecture Trade-off Report — macOS Shell Process Composition (S07 Blocker)

Mode: trade-off · Date: 2026-07-10 · Agent: claude
Artifacts: `adr-006-shell-process-composition/{research,tradeoff-matrix,recommendation}.md`
Experiments: `.agent_temp/s07-mainthread-troubleshooting/`

## Executive Summary

S07 is blocked because standalone Dart can never execute on macOS OS thread 0 (verified:
thread 0 parked in `Dart_RunLoop`; unchanged in Dart 3.13 beta; AppKit/WKWebView require
thread 0). Four compositions were scored against user-confirmed weights across two
research+experiment rounds (five research agents, eight local experiments, 11/11 findings
filter-validated). **Recommended: ADR-006 adopting Option 1 — the app's Dart process
spawns a prebuilt signed native shell helper child that owns its own thread 0** (4.25 vs
4.13 for the launcher-parent inverse; both PoC-proven, the prod-shaped bundle probe
passed on macOS 26.5 including identity, focus, quit cascade, and kill matrix).
Confidence medium-high; mandatory multi-version CI identity smoke; Option 2 is the
standing fallback via a dual-capable shell binary.

## How to Read This Report

Scores 1–5 per criterion; weighted total = Σ(weight × score). Weights: DX 25%,
reliability/lifecycle 25%, time-to-MVP 20%, maintainability 15%, iOS/future 15%
(user-confirmed; iOS reduced from ADR-001's 25% after the 2026-07-10 iOS spike defer).
"Gate" = blocking validation criterion in the ADR-002 tradition.

## Decision Context

- **Core question**: which process/thread composition gives Tauriel its native macOS
  webview shell, given standalone Dart cannot own thread 0.
- **Constraints**: pure-Dart app-dev experience (prebuilt signed artifacts, no Xcode);
  HTTP-as-IPC/Shelf-Handler seam untouched (ADR-004); hot reload MVP-mandatory (ADR-001);
  prefer Dart 3.12 stable (3.13-dependent options scored on verified capability + timing,
  per user amendment).
- **Success criteria**: S07 native probe passes; OC01–OC04 satisfiable; `tauriel run`
  hot-reload loop intact; `tauriel build` yields a double-clickable `.app`.
- **Dealbreakers**: Xcode for app devs; breaking HTMX+SSE-as-IPC; losing hot reload.

## Candidate Options

1. **Dart parent + native shell helper child** — app binary stays entrypoint; spawns
   signed helper owning its own thread 0 (PoC `SHELL_HELPER_POC_OK`; bundle probe
   `BUNDLE_PROBE_OK`).
2. **Native launcher parent + Dart AOT server child** — launcher is `CFBundleExecutable`
   (PoC `LAUNCHER_POC_OK`).
3. **Single-process embedded Dart VM** — `dart_engine`/`dart_dll`; source-build-only today.
4. **Defer S07 for Dart 3.13** — empirically refuted (beta probes; APIs are
   custom-embedder-scoped; standalone embedder unchanged).
Hybrid (1-in-dev/2-in-prod) rejected: no precedent, dev/prod topology divergence.

## Comparison Matrix

| Criterion (wt) | O1 | O2 | O3 | O4 |
|---|---|---|---|---|
| DX (.25) | **5** | 3.5 | 3 | 2 |
| Reliability (.25) | **4** | 5 | 2 | 1 |
| Time-to-MVP (.20) | **4** | 4 | 1 | 0 |
| Maintainability (.15) | **4** | 4 | 2 | 3 |
| iOS/future (.15) | **4** | 4 | 5 | 3 |
| **Weighted** | **4.25** | **4.13** | 2.50 | 1.65 |

Full justifications: `adr-006-shell-process-composition/tradeoff-matrix.md`.

## Risks and Mitigations (chosen option)

Undocumented bundle-identity contract + zero shipping precedent → gate executed on
macOS 26.5, kept as multi-version CI smoke; dual-capable shell makes the O2 flip a
build-layout change. Orphans → verified both kill directions. Activation → explicit
`activateIgnoringOtherApps:` (empirically required). Menu title + TCC attribution →
open items in S07 gates (TCC equivalence is inference, not tested). MAS sandbox →
out of v0.1 scope, revisit trigger recorded.

## Recommendation

Adopt Option 1 as ADR-006 (details + implementation path:
`adr-006-shell-process-composition/recommendation.md`). Reconciliation on adoption:
amend ADR-001/ADR-002, reword PRD FR1/FR6, rework the CLAUDE.md main-thread Never-rule,
update S07 FIS + Learnings. ADR-004 untouched.

## Alternatives Worth Reconsidering

- **O2** if the identity smoke ever fails or zero-precedent is judged disqualifying.
- **O3** when `dart_engine` ships packaged (also the iOS-shell path; Dart 3.13 APIs are
  the enabling machinery).
- **O4** only if the Dart standalone embedder itself changes (#38315).
