# Architecture Trade-off Report — Tauriel v0.1 ADRs

**Mode**: trade-off · **Date**: 2026-06-12 · **Agent**: claude
**Location trace**: tier-2 substituted destination (Project Document Index `Research` row → `docs/research/`).

## Executive Summary

Four linked architecture decisions for the re-planned Tauriel v0.1 (macOS MVP on HTMX 4 + Trellis, iOS-proofed) were analyzed against user-confirmed weighted criteria and formalized as ADR-001..004 (Proposed). Decisions: (1) the app is constructed inside the background server isolate via a top-level entrypoint, preserving closure-based DX and enabling dev hot reload; (2) the macOS shell keeps the webview C lib, shipped as pre-built signed dylibs — no experimental toolchain deps, and a unified-Swift-host alternative was explicitly rejected for v0.1; (3) assets resolve through a composite resolver and templates through Trellis's own loaders, forced by Trellis's AssetLoader being JIT-only; (4) the Shelf `Handler` is the macOS/iOS transport seam — loopback HTTP now, scheme-handler adapter later, SSE as streamed response bodies, CSRF transport-independent. An adversarial findings filter validated all four (0 downgraded/withdrawn); its required changes are folded into the ADRs.

## How to Read This Report

Options scored 1–5 per criterion; weighted sum shown. Weights (user-confirmed): **iOS-readiness .25 · DX .25 · reliability .20 · time-to-MVP .15 · maintainability .15**. ✅ = chosen. Full matrices: [tradeoff-matrix.md](tauriel-v0.1-adrs/tradeoff-matrix.md). Evidence: [research.md](tauriel-v0.1-adrs/research.md).

## Decision Context

- **Core questions**: isolate boundary for handlers (ADR-001); macOS native layer + native-lib distribution (ADR-002); dev/prod asset + Trellis template resolution (ADR-003); macOS/iOS transport abstraction thickness (ADR-004).
- **Constraints**: pure Dart, no Flutter/Node/npm (iOS concession: thin Swift lifecycle host); HTMX 4 beta4 + Trellis/trellis_shelf; server in background isolate; vendored assets; macOS-first delivery; **no experimental Dart toolchain deps in v0.1**; **dev hot reload is an MVP requirement** (added at the recommendation gate).
- **Success criteria**: working `create → run → build` macOS .app; `app.command('name', closure)` DX; iOS addable without core rewrite; end users need zero build tools.
- **Dealbreakers**: requires Flutter; permanently blocks iOS; AppKit calls off the main thread.

## Candidate Options & Scores

| Decision | Chosen | Score | Runner-up |
|---|---|---|---|
| ADR-001 isolate boundary | D — entrypoint, app in server isolate | 4.60 | A 4.45 · B 3.20 · C 2.80 |
| ADR-002 native layer | A — C lib + pre-built signed dylibs | 4.45 | B 3.60 · C 3.55 · E 2.98 |
| ADR-003 assets/templates | D — composite resolver + Trellis loaders | 4.25 | A 3.60 · C 3.45 · B 3.35 |
| ADR-004 transport | B — Shelf Handler is the seam | 4.85 | C 3.75 · A 3.50 |

## Risks & Mitigations (chosen options)

| Risk | Mitigation |
|---|---|
| VM-service hot reload with blocked main isolate unverified | Dev-loop spike; guaranteed fallback = server-isolate restart from the same entrypoint (ADR-001) |
| Pub-cache dylib fails Gatekeeper dlopen on clean machine | Explicit validation gate before ADR-002 acceptance; ad-hoc signing in CI |
| webview C lib maintenance risk | Small API surface; revisit triggers recorded (hooks-stable, objective_c, Swift-host convergence) |
| Resolver over-engineering at pre-MVP size (~150–250 LOC) | Scope trim: PackageAssetResolver only with a confirmed dev-mode consumer (ADR-003) |
| SSE over iOS custom scheme unproven | Spike-gated; htmx 4 fetch-based SSE makes it plausible; ADR-004 costs ~nothing if iOS slips |
| Shelf as load-bearing public dependency | Accepted: Dart-team-maintained standard; preserves trellis_shelf leverage |

## Recommendation

See [recommendation.md](tauriel-v0.1-adrs/recommendation.md). Confidence: high (001/002/004), medium-high (003). Implementation order: routing (001+004) → htmx 4 + Trellis integration → resolver + build (003) → dylib CI pipeline (002); iOS feasibility spike and dev-loop spike run in parallel.

## Alternatives Worth Reconsidering If Conditions Change

- **Build hooks reach stable** → source-built natives (ADR-002 B/hooks hybrid) for contributors.
- **iOS spike succeeds + native-UI scope grows (v0.2+)** → unified Swift host (ADR-002 E) and/or objective_c bindings (C).
- **iOS spike fails** → drop iOS from the roadmap; ADR-004's seam still costs nothing.
- **Trellis SDK API churn** (pre-1.0 packages) → pin versions; core engine is stable.

## Findings Filter Verdicts

4 VALIDATED, 0 downgraded, 0 withdrawn. Required changes (all applied): R1 sendability wording; R2 Gatekeeper dlopen gate; R3 PackageAssetResolver trim; R4 defer named transport interface.
