# Trade-off Report — Security Composition Around a Mounted External Handler (ADR-005)

**Mode**: architecture `--mode trade-off` · **Date**: 2026-07-08 · **Outcome**: ADR-005 written (`docs/adrs/005-security-composition-mounted-handler.md`), registered in `docs/DECISIONS.md`.

## Executive Summary

When an externally-built Shelf handler is mounted into Tauriel's S01 slot order, v0.1 expresses security authority with a per-concern-*typed* but coarse-*valued* parameter: `app.mount(handler, security: MountSecurity)` with exactly `MountSecurity.baseline` (default — full FR7 wrapper applies to the mount) and `MountSecurity.guest` (mount excluded from Tauriel CSRF/headers/error shaping; explicit, loudly logged). The type shape makes Option B's mixed per-concern values a non-breaking later addition. Binding stays loopback-only and non-configurable. Ratified by the user 2026-07-08; scored 83.5/100 vs B 81, C 77, A 70.

## How to Read This Report

Scores are 0–10 per criterion, multiplied by the criterion weight into a /100 total. Weights were user-confirmed before research. "Research §n" cites `adr-005-security-composition/research.md`.

## Decision Context

Core question, fixed points (loopback always; transport blindness; zero-config full baseline for non-mounting apps; trellis_shelf CSRF only), success criteria, and dealbreakers per the ADR-005 brief — user-confirmed unchanged. First consumer: DartClaw (R1/R6).

## Candidate Options

- **A** — baseline always on; guest adopts Tauriel's token contract.
- **B** — per-concern authority (CSRF, headers) declared at mount; default Tauriel-authoritative.
- **C** — all-or-nothing exemption flag.
- **D** — C→B hybrid: C's two behaviors, B's type shape. **(chosen)**

## Weighted Scores

| Criterion | Wt | A | B | C | D |
|---|---|---|---|---|---|
| Fail-safe default | 30% | 30 | 24 | 21 | 24 |
| Double-application risk | 20% | 8 | 18 | 16 | 16 |
| Guest adaptation cost | 20% | 4 | 18 | 14 | 16 |
| API surface + reversibility | 15% | 15 | 9 | 12 | 13.5 |
| S06 testability | 10% | 8 | 7 | 9 | 9 |
| iOS seam neutrality | 5% | 5 | 5 | 5 | 5 |
| **Total** | | **70** | **81** | **77** | **83.5** |

## Load-Bearing Evidence

- Nested `trellisCsrf` instances require satisfying **both** token schemes → an unadapted guest's mutations all 403 (research §5) — kills A for the actual consumer.
- `trellisSecurityHeaders` does silent per-key overwrite → a guest CSP is clobbered unless authority is declared (research §4).
- `trellisCsrf` is plain scoped-composable Shelf middleware → per-slot wrapping is mechanically clean; no upstream change needed for D (research §1).
- Upstream has **no header-only CSRF mode** — orthogonal to this ADR but load-bearing for S06's WKWebView contingency (research §3).

## Risks and Mitigations

| Option | Key risk | Mitigation |
|---|---|---|
| D (chosen) | Unverifiable "guest provides equivalent protection" | Loud startup log + documented obligation |
| D (chosen) | Single-concern guests unsupported in v0.1 | Accepted — no such consumer; granular values are additive |
| B | Speculative API in v0.1 | (why deferred) |
| C | Later granularity = API break | (why rejected in favor of D) |
| A | Guest 403 wall + layout rewrites | (why rejected) |

## Recommendation

See `adr-005-security-composition/recommendation.md` — Option D, confidence medium-high, implementation path via S01 (API shape) + S06 (composition + validation gates).

## Alternatives Worth Reconsidering

- **B** if any consumer needs mixed authority (additive promotion, no break).
- Re-examine the guest-adoption cost balance if WKWebView cookie reliability forces a header-only trellis_shelf mode.

## Artifacts

`docs/research/adr-005-security-composition/` — `research.md`, `tradeoff-matrix.md`, `recommendation.md`, `adr.md`.
