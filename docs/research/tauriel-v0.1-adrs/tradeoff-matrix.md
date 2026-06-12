# Trade-off Matrix — Tauriel v0.1 Architecture Decisions

**Date**: 2026-06-12 · Scores 1–5 per criterion, weighted: iOS-readiness .25, DX .25, reliability .20, time-to-MVP .15, maintainability .15 (user-confirmed). Constraint: no experimental Dart toolchain deps in v0.1.

## ADR-001 — Isolate boundary

| Option | iOS | DX | Rel | MVP | Maint | **Weighted** |
|---|---|---|---|---|---|---|
| **D — top-level entrypoint, app in server isolate** | 5 | 4 | 5 | 4 | 5 | **4.60** ✅ |
| A — background-isolate setup fn | 5 | 4 | 5 | 4 | 4 | 4.45 |
| B — serializable command classes | 4 | 2 | 4 | 3 | 3 | 3.20 |
| C — single isolate + native threads | 3 | 5 | 1 | 2 | 2 | 2.80 |

## ADR-002 — Native layer & distribution (macOS)

| Option | iOS | DX | Rel | MVP | Maint | **Weighted** |
|---|---|---|---|---|---|---|
| **A — C lib + pre-built signed dylibs** | 4 | 5 | 5 | 4 | 4 | **4.45** ✅ |
| B — CLI-managed compile | 4 | 3 | 4 | 3 | 4 | 3.60 |
| C — objective_c bindings now | 5 | 4 | 2 | 2 | 4 | 3.55 |
| E — unified Swift host both platforms | 5 | 2 | 2 | 1.5 | 4 | 2.98 |

(Option D "C lib + committed objective_c migration" folded into A — the migration is unnecessary since iOS never uses the macOS native layer.)

## ADR-003 — Asset & template resolution

| Option | iOS | DX | Rel | MVP | Maint | **Weighted** |
|---|---|---|---|---|---|---|
| **D — composite AssetResolver + Trellis loaders** | 5 | 4 | 4 | 3 | 5 | **4.25** ✅ |
| A — filesystem + runtime detection | 3 | 4 | 4 | 4 | 3 | 3.60 |
| C — hybrid embed | 4 | 3 | 4 | 3 | 3 | 3.45 |
| B — embed all | 5 | 2 | 5 | 2 | 2 | 3.35 |

## ADR-004 — Transport seam

| Option | iOS | DX | Rel | MVP | Maint | **Weighted** |
|---|---|---|---|---|---|---|
| **B — Shelf Handler is the seam** | 5 | 5 | 5 | 5 | 4 | **4.85** ✅ |
| C — defer entirely | 2 | 5 | 4 | 5 | 3 | 3.75 |
| A — full custom transport interface | 5 | 3 | 3 | 2 | 4 | 3.50 |

## Findings filter

All four recommendations VALIDATED (0 downgraded, 0 withdrawn). Required changes folded into the ADRs: (R1) "not reliably sendable" wording; (R2) dev-mode Gatekeeper dlopen smoke test; (R3) PackageAssetResolver only with a confirmed consumer; (R4) no named transport interface until the iOS spike passes.
