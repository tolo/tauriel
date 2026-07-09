# ADR-005 Research — trellis_shelf Composition Facts

Source: `~/Repos/Libs/trellis/trellis-public/packages/trellis_shelf/` (read 2026-07-08). Facts that moved the decision:

1. **Scopability** — `trellisCsrf(...)` returns a plain Shelf `Middleware` (`csrf_middleware.dart:61,75`); it can wrap any sub-`Handler` (a Cascade branch / route slot), so per-slot composition needs no upstream changes. Path exemption inside one instance exists but is exact-match only (`excludedPaths`, `csrf_middleware.dart:66,78-81`) — unsuitable for exempting an arbitrary mounted router.
2. **Failure behavior** — 403 `Response.forbidden('CSRF token mismatch')`, short-circuits before the inner handler runs (`csrf_middleware.dart:87-118`).
3. **Token modes** — double-submit HMAC-SHA256 cookie (`__csrf`, configurable) + `X-CSRF-Token` header / `_csrf` form field. **No header-only mode and no meta-tag delivery exist upstream** — S06's "patch upstream" contingency is load-bearing if WKWebView cookies prove unreliable.
4. **Header semantics** — `trellisSecurityHeaders()` sets 5 headers via per-key replace (Shelf `Response.change`): outer instance silently **overwrites** an inner handler's values for those keys (e.g. a guest CSP), preserves all other headers.
5. **Double-application is a real failure** — nested `trellisCsrf` instances: outer validates first; a mutating request must satisfy *both* token schemes to reach the handler → guest mutations 403 until the guest adopts the host contract. Nested header middleware: silent per-key overwrite. Neither is covered by upstream tests (inferred from code).

Consumer side (from `docs/specs/dartclaw-host-app-requirements.md` R1/R6): DartClaw's UI stack normally applies its own auth/security middleware; hosted in-app, its API leg carries auth. Guest templates do not render Tauriel's `csrfToken` meta unless adapted.
