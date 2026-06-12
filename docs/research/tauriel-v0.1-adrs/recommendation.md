# Recommendation — Tauriel v0.1 Architecture Decisions

**Date**: 2026-06-12 · **Status**: accepted by user 2026-06-12; formalized as ADR-001..004 (Proposed)

1. **ADR-001 — Option D**: top-level entrypoint; entire app constructed in the server isolate; main isolate surrenders to `webview_run()`. Preserves closure DX, iOS-symmetric, and enables the dev hot-reload stack (templates instant via Trellis devMode; Dart via VM-service reload with server-isolate-restart fallback). Hot reload confirmed as an MVP requirement during review.
2. **ADR-002 — Option A**: webview C lib via FFI + pre-built signed per-arch dylibs in `tauriel_ffi`. No experimental toolchain deps; zero build tools for app devs. Option E (unified Swift host) explicitly rejected for v0.1 — it would gate macOS on the unproven embedded-runtime path and kill hot reload; revisit if the iOS spike succeeds and native-UI ambitions grow.
3. **ADR-003 — Option D**: composite AssetResolver (dev fs → prod bundle) + Trellis's own TemplateLoader (FileSystemLoader devMode/bundle). Forced by Trellis AssetLoader being JIT-only; pattern proven in-family.
4. **ADR-004 — Option B**: the Shelf Handler is the seam; loopback HTTP is adapter #1, iOS scheme-handler is adapter #2 later; SSE = streamed response body; CSRF transport-independent; no reified interface until the iOS spike passes.

**Confidence**: high (001, 002, 004), medium-high (003 — LOC cost at pre-MVP size).

**Implementation path**: wire Shelf routing per 001+004 → vendor htmx 4 beta4 + integrate trellis/trellis_shelf → resolver + build bundling per 003 → CI dylib build/sign pipeline per 002. Parallel: iOS feasibility spike (Dart AOT embed + scheme-handler SSE) gates iOS on the roadmap; dev-loop spike validates VM-service hot reload.

**Reconsider if**: build hooks reach stable (002-B); iOS spike fails (drop iOS from roadmap, 004 still costs nothing); iOS spike succeeds + native-UI scope grows (002-E convergence); Shelf becomes a liability (004-A — unlikely).

Findings filter: 4/4 VALIDATED; required changes folded into the ADRs.
