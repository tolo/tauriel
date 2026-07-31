# ADR-005: Security Composition Around a Mounted External Handler

**Status**: Accepted (2026-07-09)
**Brief**: [005-brief-security-composition-mounted-handler.md](005-brief-security-composition-mounted-handler.md) (2026-07-05, from DartClaw R6) — joint decision with DartClaw as first mount-slot consumer.

## Context

S01 adds a mount slot where an externally-built Shelf `Handler` (guest UI router: pages, HTMX fragments, SSE) is served through Tauriel's transport seam (ADR-004). The FR7 baseline (`trellis_shelf` CSRF on all mutating methods, security headers, loopback binding) wraps the handler composition. A guest may carry its own security stack — DartClaw's UI normally applies its own middleware; hosted in-app, its outbound API leg carries auth.

Per concern (CSRF, headers/CSP, error surface): which side is authoritative for requests routed to the mount, and how is that expressed without weakening a non-mounting app?

**Fixed points** (outside the negotiation space): loopback `127.0.0.1` binding always, never configurable; transport blindness (ADR-004 rules); non-mounting apps get the full FR7 baseline with zero new configuration; CSRF stays `trellis_shelf`-implemented (upstream-patched if needed), never in-house.

**Weighted criteria**: fail-safe default 30% · double-application/conflict risk 20% · guest (DartClaw R6) adaptation cost 20% · v0.1 API surface + reversibility 15% · S06 testability 10% · iOS seam neutrality 5%.

## Decision

**Option D — per-concern-typed mount security, coarse-valued in v0.1.**

- `app.mount(handler, security: MountSecurity)` — `MountSecurity` is structurally per-concern (CSRF, headers, error surface), but v0.1 ships exactly two values:
  - **`MountSecurity.baseline`** *(default)* — the full FR7 wrapper applies to the mount: Tauriel CSRF (guest adopts the `csrf-token` meta / `X-CSRF-Token` contract), Tauriel security headers, Tauriel debug/production error shaping.
  - **`MountSecurity.guest`** — the mount slot is excluded from Tauriel's CSRF validation, header injection, and error shaping; the guest owns all three. Opt-out is explicit, scoped to the mount slot only, and surfaced loudly (startup log line + documented requirement that the guest provides equivalent protection).
- Mixed per-concern values (e.g. Tauriel headers + guest CSRF) are **not** shipped in v0.1; the per-concern type shape means they can be added later without breaking the public API (Option B is the documented evolution path).
- Binding is never part of `MountSecurity` — loopback is Tauriel's, always.
- Composition mechanics: the FR7 middleware wraps per-slot, not whole-pipeline — `trellis_shelf` middleware is plain scoped-composable Shelf `Middleware`, so under `guest` the mount slot simply sits outside the `trellisCsrf`/`trellisSecurityHeaders` wrap while every Tauriel-owned slot stays inside. No exemption predicates inside a shared middleware instance.
- A custom pre-mount route slot used with `guest` declares a side-effect-free `ownsUnsafeRequest` matcher. Tauriel fails handler construction if the matcher is missing because it cannot safely discover ownership by invoking a mutating handler before CSRF validation.

## Consequences

**Positive**: fail-safe default (an unprotected mutating surface requires an explicit, logged declaration); no silent double-application — exactly one side's CSRF and headers run per mount (research confirmed nested `trellisCsrf` requires satisfying both token schemes and nested header middleware silently overwrites per-key, so "both sides run" is a real failure, not a theoretical one); DartClaw mounts with `guest` and zero UI-layer rewrites (R6); two-path S06 test matrix; decision holds unchanged under the iOS scheme-handler transport (pure Handler-level composition).
**Negative**: "guest provides equivalent protection" is a trust statement Tauriel cannot verify (mitigated: loud startup log + docs); a guest wanting only one concern from Tauriel cannot express it until the granular values land (accepted — no such consumer exists today); custom pre-mount slots must declare unsafe-route ownership; one new public parameter + enum-like type in v0.1.

## Alternatives Considered

| Option | Score | Rejection |
|---|---|---|
| B — full per-concern authority in v0.1 | 81 | Best consumer fit but ships speculative granularity; no current consumer needs mixed authority — deferred, not rejected: D's type shape is B-forward-compatible |
| C — bare all-or-nothing flag | 77 | Same v0.1 behavior as D but the untyped flag makes later granularity an API break |
| A — baseline always on | 70 | Forces guest layout rewrites and hits the double-CSRF 403 wall for partially-adapted guests; fails the consumer this slot exists for |

## Validation Gates

S06 must prove at Handler level: (1) `baseline` mount — mutating guest requests validate against Tauriel CSRF and responses carry Tauriel headers; (2) `guest` mount — Tauriel CSRF/headers/error shaping absent on mount-routed requests, still present on all Tauriel-owned routes in the same app; (3) non-mounting app — byte-identical FR7 behavior, no new config surface; (4) `guest` startup log line emitted.

## Project Compliance

Upholds HTTP-as-IPC and ADR-004 transport blindness (composition is Handler-level only); preserves the CSRF + loopback rules — the loopback bind and the method-class-anchored CSRF invariant on Tauriel-owned routes are untouched by any mount configuration.

## References

- Trade-off artifacts: `docs/research/adr-005-security-composition/`
- `docs/specs/dartclaw-host-app-requirements.md` R1/R6 · `docs/specs/0.1/s01-runtime-lifecycle-and-transport-seam.md` (slot position, fall-through) · `docs/specs/0.1/s06-security-baseline.md` (FR7 baseline) · ADR-004
