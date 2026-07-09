# ADR-005 Trade-off Matrix

Options: **A** baseline always on (guest adopts token contract) · **B** per-concern authority declared at mount · **C** all-or-nothing exemption flag · **D** C→B hybrid (per-concern-typed, coarse-valued in v0.1: `baseline` / `guest` only).

Scores 0–10 per criterion, weighted to /100.

| Criterion | Wt | A | B | C | D |
|---|---|---|---|---|---|
| Fail-safe default | 30% | 10 → 30 | 8 → 24 | 7 → 21 | 8 → 24 |
| Double-application / conflict risk | 20% | 4 → 8 | 9 → 18 | 8 → 16 | 8 → 16 |
| Guest (DartClaw R6) adaptation cost | 20% | 2 → 4 | 9 → 18 | 7 → 14 | 8 → 16 |
| v0.1 API surface + reversibility | 15% | 10 → 15 | 6 → 9 | 8 → 12 | 9 → 13.5 |
| S06 testability | 10% | 8 → 8 | 7 → 7 | 9 → 9 | 9 → 9 |
| iOS seam neutrality | 5% | 10 → 5 | 10 → 5 | 10 → 5 | 10 → 5 |
| **Total** | | **70** | **81** | **77** | **83.5** |

Notes:
- A's guest cost/conflict scores reflect the confirmed double-CSRF 403 wall and forced layout rewrites (research §3, §5).
- C loses reversibility to D because an untyped flag makes later per-concern granularity a public API break.
- B loses API-surface points for shipping granularity with no consumer needing mixed authority in v0.1 (YAGNI); its consumer-fit edge over D is small because DartClaw is served by all-out `guest`.
- iOS neutrality does not discriminate: all options are pure Handler-level composition (ADR-004).
