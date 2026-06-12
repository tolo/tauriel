# Roadmap

> Derived from `docs/specs/tauriel-v0.1/prd.md` scope. Phases are sequenced, not dated.

## Phase 1: v0.1 — macOS MVP
<!-- Goal: a Dart dev can create → run → build a shareable macOS app. -->

**Success Criteria:**
- [ ] Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`)
- [ ] `tauriel create` → `run` → `build` produces a working macOS .app + .dmg
- [ ] Todo-list demo exercises commands, SSE events, HTMX, Shoelace
- [ ] README quick-start sufficient for independent setup
- [ ] ≥1 non-author early adopter creates and builds an app from the README

**Milestones:**
| Milestone | Target | Status |
|-----------|--------|--------|
| `tauriel_core` (commands, SSE, pages, assets, CSRF) | v0.1 | In Progress |
| `tauriel_ffi` (macOS webview shell) | v0.1 | In Progress |
| `tauriel_components` (vendored HTMX + Shoelace) | v0.1 | In Progress |
| `tauriel_cli` (create/run/build) | v0.1 | In Progress |
| Default todo-list template | v0.1 | In Progress |

## Phase 2: v0.2 — Native polish + cross-platform
<!-- Goal: menu bar/tray and the first non-macOS shells. -->

**Success Criteria:**
- [ ] macOS menu bar / system tray (ObjC shim)
- [ ] Windows FFI shell (WebView2)
- [ ] Linux FFI shell (webkit2gtk)

## Future / Backlog
<!-- Acknowledged, not yet scheduled (from PRD "Out of Scope"). -->

- Flutter shell fallback (`tauriel_flutter`), hot reload / file watching, plugin system
- Multi-window, WebSocket channel, auto-updater, custom protocol handler (`tauriel://`)
- Compile-time asset embedding, leafy templating (`dart-leaf`), mobile (iOS/Android), code-signing automation
