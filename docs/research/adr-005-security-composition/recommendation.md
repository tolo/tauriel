# ADR-005 Recommendation

**Chosen (user-ratified 2026-07-08): Option D — per-concern-typed mount security, coarse-valued in v0.1.**

`app.mount(handler, security: MountSecurity)`; v0.1 ships `MountSecurity.baseline` (default, full FR7 wrapper on the mount) and `MountSecurity.guest` (mount excluded from Tauriel CSRF/headers/error shaping; loud startup log + documented guest obligation). The type is per-concern internally so Option B's mixed values can land later without an API break. Binding is never configurable.

**Rationale**: keeps the fail-safe default and a two-path S06 test matrix; satisfies DartClaw R6 without UI rewrites; avoids the confirmed silent double-CSRF / header-clobber failures; defers granularity until a consumer actually needs mixed authority. Scored 83.5 vs B 81 / C 77 / A 70 (see `tradeoff-matrix.md`).

**Implementation path**: S01 keeps the mount slot API-shape-only; S06 wraps FR7 middleware per-slot (research §1) and proves the four validation gates in the ADR (baseline mount, guest mount, non-mounting app unchanged, startup log).

**Risks / mitigations**: unverifiable "guest provides equivalent protection" → loud startup log + docs; single-concern guests unsupported until granular values → accepted, no such consumer today.

**Confidence**: medium-high. **Reconsider if**: a consumer needs mixed authority (promote to B — additive), or WKWebView cookie reliability forces a header-only trellis_shelf mode whose token delivery changes the guest-adoption cost balance.
