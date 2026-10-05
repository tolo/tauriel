# Roadmap

> Derived from `docs/specs/0.1/prd.md` scope. Phases are sequenced, not dated.

## Phase 1: v0.1 — macOS MVP
<!-- Goal: a Dart dev can create → run → build a shareable macOS app. -->

**Success Criteria:**
- [ ] Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`) – after the coordinated Trellis SDK release
- [ ] `tauriel create` → `run` → `build` produces a working macOS .app + .dmg
- [ ] Todo-list demo exercises commands, SSE push (incl. `app.refresh()`), Trellis templates, HTMX 4, pinned component library
- [ ] Dev-mode hot reload works (template/CSS instant; Dart reload or isolate-restart fallback)
- [ ] Core behaviors test-covered; `dart analyze` clean
- [x] iOS feasibility settled: S12 concluded `INCONCLUSIVE` on 2026-07-10 ([evidence](research/ios-feasibility-spike-2026-07-10.md)); the deep spike superseded it and concluded `VALIDATED` on 2026-07-11 ([Stage A](research/ios-deep-spike-2026-07-10.md), [Stage B](research/ios-deep-spike-stage-b-2026-07-11.md), [entropy](research/ios-deep-spike-entropy-api-2026-07-11.md))
- [ ] Dev-loop spike concluded
- [ ] README quick-start sufficient for independent setup
- [ ] ≥1 non-author early adopter creates and builds an app from the README

**Milestones:**
| Milestone | Target | Status |
|-----------|--------|--------|
| `tauriel_core` (commands, SSE push, Trellis rendering, asset resolution, security baseline) | v0.1 | In Progress |
| `tauriel_ffi` (macOS webview shell, pre-built signed dylibs) | v0.1 | In Progress |
| `tauriel_components` (vendored HTMX 4 + component library + tauriel.js) | v0.1 | In Progress |
| `tauriel_cli` (create/run/build, dev hot reload) | v0.1 | In Progress |
| Default todo-list template | v0.1 | In Progress |
| Spikes (dev-loop reload; iOS feasibility) | v0.1 | iOS deep spike `VALIDATED` 2026-07-11 (S12 `INCONCLUSIVE` superseded); dev-loop pending |

## Phase 2: v0.2 — Native polish + cross-platform
<!-- Goal: menu bar/tray, the iOS shell, and the first non-macOS desktop shells. iOS is a hard v0.2 commitment (user decision 2026-07-10), planned against docs/specs/0.2/ios-deep-spike.md.
     DartClaw (first flagship consumer) desktop milestone gates on tray + notifications;
     see docs/specs/dartclaw-host-app-requirements.md (REQ-003..REQ-007). -->

**Success Criteria:**
- [ ] macOS menu bar / system tray (ObjC shim; REQ-004 — includes app-alive-with-window-closed lifecycle change vs v0.1 FR1)
- [ ] Native notifications (`UNUserNotificationCenter` via ObjC shim; REQ-003)
- [ ] Deep links / custom URL scheme handler (REQ-005 — required by notification click-through)
- [ ] Secure storage primitive (Keychain FFI; REQ-006)
- [ ] iOS shell: thin Swift host, `WKURLSchemeHandler` transport adapter over the Shelf Handler (ADR-004), prebuilt signed `dart_engine` AOT XCFramework – stories carry the deep spike's carry-forward acceptance criteria (`docs/specs/0.2/ios-deep-spike.md`)
- [ ] Windows FFI shell (WebView2)
- [ ] Linux FFI shell (webkit2gtk)
- [ ] Path configuration + bridge components conventions

## Future / Backlog
<!-- Acknowledged, not yet scheduled (from PRD "Out of Scope"). -->

- Flutter shell fallback (`tauriel_flutter`), plugin system
- Multi-window, WebSocket channel, auto-updater
- SSE resilience hooks: wake-from-sleep / network-change shell events (REQ-007, v0.2+)
- Compile-time asset embedding, Android, release-pipeline signing automation (CI-held identities; v0.1 `tauriel build` gets opt-in Developer ID signing and notarization, decided 2026-10-05)
