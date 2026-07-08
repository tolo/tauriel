# ADR Brief: Security Middleware Composition Around a Mounted External Handler

**Status**: Pending analysis
**Context**: Tauriel v0.1 plan S01/S06 (`docs/specs/0.1/plan.json`), DartClaw host-app requirements R1/R6 (`docs/specs/dartclaw-host-app-requirements.md`), ADR-004
**Priority**: High — must resolve before S06 (security baseline) executes; joint decision with DartClaw as first mount-slot consumer

## Problem

S01 adds a mount slot where an externally-built Shelf `Handler` (a guest UI router: pages, HTMX fragment endpoints, SSE streams) is served through Tauriel's transport seam. Tauriel's FR7 security baseline (trellis_shelf CSRF on all mutating methods, security headers, loopback-only binding) wraps the whole handler composition. A guest handler may carry its own security expectations — DartClaw's UI stack normally applies its own auth/security middleware server-side; hosted in-app, its outbound API leg carries auth instead.

The question: per security concern, which side is authoritative when an external handler is mounted, and how is that expressed without weakening the default Tauriel app?

## Fixed Points (outside this ADR's negotiation space)

- Loopback binding: `127.0.0.1` only, never configurable, never trusted alone (FR7, ADR-004 discipline rule 1). No mount configuration may widen the bind or exempt itself from it.
- Transport blindness: no security decision may rely on remote address, connection counts, or port identity (ADR-004 rule 2).
- Apps that don't mount an external handler get the full FR7 baseline with no new configuration surface.
- CSRF stays `trellis_shelf`-implemented (or upstream-patched) — no in-house CSRF, on either side of the seam.

## Concerns to Assign

1. **CSRF validation** on mutating requests routed to the mounted handler — Tauriel's middleware, the guest's own, or double-applied?
   The guest's templates don't render Tauriel's `csrfToken` meta contract unless adapted, so baseline-on breaks guest mutations unless the guest adopts the token contract or the slot is exempted.
2. **Security headers / CSP** on mounted-handler responses — Tauriel default headers, guest-supplied, or merge precedence?
3. **Error surface** — debug/production 403/500 behavior for requests inside the mounted handler.

## Options to Analyze

### Option A: Baseline always on (no configuration)

The FR7 wrapper applies to every slot including the mount. Guests must adopt Tauriel's token contract (render the `csrf-token` meta, accept `X-CSRF-Token`).

- **Pros**: One invariant, no configuration surface, no way to ship an unprotected app by accident. Simplest to test.
- **Cons**: Forces guest UI changes (token meta in guest layouts); double-applies if the guest keeps its own middleware; blocks guests whose mutation surface can't adopt the contract.

### Option B: Per-concern authority declared at mount time

`app.mount(handler, security: ...)` (shape TBD) declares, per concern (CSRF, headers), whether Tauriel or the guest is authoritative. Defaults to Tauriel-authoritative (baseline-on). Opt-out is explicit, scoped to the mount slot only, and surfaced loudly (e.g. startup log + doc requirement that the guest provides equivalent protection).

- **Pros**: Matches R6's actual need; default stays safe; Tauriel routes are never affected; the declaration is auditable.
- **Cons**: New public API surface in v0.1; two composition paths to test; "guest provides equivalent protection" is a trust statement Tauriel can't verify.

### Option C: All-or-nothing mount exemption

A single flag: the mounted handler is either inside the baseline (Option A behavior) or entirely outside it (guest owns CSRF *and* headers; binding still Tauriel's).

- **Pros**: Smaller API than B; still explicit; easy to reason about.
- **Cons**: Coarse — a guest wanting Tauriel headers but its own CSRF (or vice versa) can't express it; encourages full opt-out when only one concern conflicts.

## Evaluation Criteria

1. **Fail-safe default** — can a developer end up with an unprotected mutating surface without an explicit, visible decision?
2. **Guest adaptation cost** — how much must an existing Shelf+HTMX codebase (DartClaw) change to mount cleanly?
3. **Double-application risk** — can both sides' CSRF/headers run and conflict silently?
4. **API surface added to v0.1** — size and reversibility of the public contract.
5. **Testability** — can S06 prove the composition matrix at the Handler level?
6. **iOS seam neutrality** — decision holds unchanged under the scheme-handler transport (ADR-004).

## References

- `docs/specs/dartclaw-host-app-requirements.md` R1, R6 — consumer requirement and suggested shape
- `docs/specs/0.1/s01-runtime-lifecycle-and-transport-seam.md` — mount slot position and fall-through semantics
- `docs/specs/0.1/s06-security-baseline.md` — FR7 baseline this must compose with
- `docs/adrs/004-transport-seam.md` — transport-blind discipline rules
