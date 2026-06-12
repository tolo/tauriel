# Tauriel MVP Reboot Research

**Date:** 2026-06-12
**Purpose:** Re-evaluate the dormant v0.1 effort against the current state of the art: HTMX 4 (beta), Trellis as the templating layer, Hotwire (Turbo/Stimulus/Hotwire Native) as design inspiration, and a new requirement to target **macOS + iOS**.

---

## 1. v0.1 Status Assessment

v0.1 is **~20% complete** — an architectural sketch, not a near-finished release.

**Works today:** response types (`HtmlResponse`/`JsonResponse`/`RedirectResponse`), `AppConfig`, `EventBus` stream mechanics, `CommandRegistry` storage, background-isolate harness with port handshake and SIGINT handling, CLI arg parsing, workspace structure. `dart analyze` clean.

**Missing (all v0.1 launch blockers):**
- Shelf routing not wired — `buildHandler()` returns a stub; no `/command/*`, no `/events` SSE endpoint, no pages, no static assets
- Webview FFI not implemented — `DynamicLibrary.open()` is a TODO; no ffigen bindings, no `ffigen.yaml`
- CSRF not implemented
- HTMX/Shoelace not vendored (`VENDORS.md` is a placeholder)
- CLI `create`/`run` are stubs; `build` doesn't exist
- Zero tests
- Nothing committed — only the README is in git; all 370 LOC of code + all docs are untracked on `feature/mvp`

The three ADRs (001 isolate boundary, 002 native lib build/distribution, 003 asset resolution) are all still **Pending** — implementation was correctly blocked on them.

---

## 2. HTMX 4 (four.htmx.org)

- Ground-up rewrite (fetch()-based, informed by fixi.js). Current: **4.0.0-beta4** (2026-05-22), feature-complete, bug-fixes only; release targeted Summer 2026. 2.x is frozen (supported "in perpetuity" but no new features). License **0BSD**, zero deps, ~12.5 KB gzip single file; the **htmax bundle** ships htmx + 8 extensions (incl. SSE, WS) in one vendorable file.
- Key changes vs 2.x: explicit attribute inheritance (`:inherited` suffix), all statuses swap by default (`hx-status:NNN` per-status control), events renamed `htmx:<phase>:<system>`, `hx-disable`→`hx-ignore` (and `hx-disabled-elt`→`hx-disable` — rename trap), request header `HX-Trigger`→`HX-Source`, new `HX-Request-Type`, extensions loaded by script inclusion (no `hx-ext`).
- New and relevant to Tauriel: **streaming fetch responses** (long-running command output), **idiomorph in core** (`innerMorph`/`outerMorph` — state-preserving updates), **`<hx-partial>`** element for multi-region updates from one response/SSE event, sequential view transitions.
- **SSE rewritten**: `hx-sse:connect="/events"` — fetch + ReadableStream, **not EventSource**. Works over POST; named events dispatch as DOM events; `<hx-partial>` payloads update multiple regions per event. Built-in exponential-backoff reconnect. Caveat: `pauseOnBackground: true` default disconnects when the webview reports hidden — likely disable in a desktop shell.
- **Risk read:** for a greenfield framework shipping later in 2026, building on 4.0 beta is the right call — pinning 2.x means absorbing the full breaking migration within months. Pin `4.0.0-beta4` exactly; re-run `npx htmx.org@next upgrade-check` before 4.0.0 final.

## 3. Trellis (templating + more)

Trellis (`/Users/tobias/Repos/Libs/trellis/trellis-public`, MIT, Dart ^3.10) is a Thymeleaf-inspired pure-Dart template engine, core published on pub.dev at **v0.8.0** (900+ tests, mature), with a pre-release SDK around it:

- `trellis` — engine: `tl:*` attributes, expressions, filters, i18n, fragments (`tl:fragment`, parameterized), inheritance (`tl:extends`/`tl:define`), testing utilities. Templates are valid HTML (browser-previewable).
- `trellis_shelf` v0.1 — Shelf middleware: HTMX detection (`isHtmxRequest`, `htmxTarget`), smart full-page-vs-fragment rendering (`renderPage`/`renderFragment`/`renderOobFragments`), **CSRF middleware** (double-submit HMAC-SHA256), **security headers/CSP**.
- `trellis_dev` v0.1 — SSE browser hot reload. `trellis_css` v0.1 — Dart-native SASS + fragment-scoped CSS via `@scope`. `trellis_site` v0.2 — SSG. `trellis_cli` v0.3 — scaffolding (`htmx` starter template exists).

**Implication for Tauriel:** `trellis` + `trellis_shelf` directly subsume F09 (CSRF), much of F02 (fragment/response rendering), and the deferred "leafy" templating plan — and add dev-mode hot reload. Tauriel core gets *thinner*: app shell, command routing, SSE event bus, native shell, packaging. Gaps to know: SDK packages are pre-release APIs; no form-handling package yet (PB-005 deferred); `trellis_shelf` CSRF is double-submit-cookie — verify cookie behavior inside WKWebView (custom-scheme contexts may need the header-only flow Tauriel v0.1 planned anyway).

## 4. Hotwire patterns worth adopting

(Inspiration only — HTMX 4 remains the wire library.)

1. **Morph-based refresh as the default push primitive** (Turbo 8): server emits one SSE "refresh" signal (with request-id de-dupe); client re-fetches current page and morphs it, preserving scroll/focus/permanent elements. Eliminates per-feature DOM-id bookkeeping; htmx 4's core idiomorph makes this nearly free. Expose as `app.refresh()`.
2. **Small fixed stream-action vocabulary** for high-frequency cases where full refresh is wasteful (Turbo's nine actions: append/prepend/before/after/replace/update/remove/morph/refresh). Typed Dart helpers → SSE events → htmx swaps/`<hx-partial>`. Cap the vocabulary deliberately.
3. **Path Configuration** (Hotwire Native): server-servable JSON mapping URL patterns → presentation (iOS: push/modal/native screen; macOS: window/sheet/panel). Navigation policy lives with the server, updates without redeploying the shell.
4. **Bridge Components, not a JS bridge**: named components exchanging small JSON messages over the *existing* HTTP/SSE channel (`POST /bridge/<component>`) to drive native UI (menus, toolbars, sheets). Keeps the "no custom JS↔native bridge" rule while matching Strada's discipline.
5. **State-in-HTML rule for client sprinkles** (Stimulus): client-only behavior stores state in attributes/DOM so it survives morphs and SSE swaps; self-initializes on inserted content. Document as a Tauriel guideline; keyboard-shortcut ergonomics (`keydown.esc` etc.) are the bar for desktop affordances.
6. **Frames-as-screens decomposition**: layout regions as independently routable fragments (lazy `hx-get` + `revealed` ≈ lazy turbo-frames) — the same fragment URLs become pushable native screens on iOS.
7. **`data-permanent` + scroll/focus preservation contract** from day one — desktop apps (persistent sidebars, open popovers, focused inputs) hit this harder than websites.

Notable market fact: **Hotwire Native supports iOS + Android only — no macOS/desktop**. A hypermedia-native desktop+mobile shell is an open niche.

## 5. macOS + iOS runtime architecture

**macOS (supported, low risk):** current plan stands — `dart compile exe`, Shelf on `127.0.0.1` in background isolate, main thread surrendered to the webview event loop. `.app` packaging without Xcode is a folder convention + `codesign`/`notarytool`. Two webview options:
- webview/webview C lib via FFI (v0.1 plan) — works, but **desktop-only with no iOS roadmap** (unanswered since 2022).
- `package:objective_c` (v9.4+, supports macOS *and* iOS, actively developed) + ffigen bindings straight to WKWebView/NSWindow — drops the C dependency, pure-Dart, but novel territory (no shipped precedent; main-thread discipline is the design constraint; `ffi_objc_main_thread` PoC proves the pattern).

**iOS (the hard part):** there is **no officially supported standalone Dart on iOS**. `dart compile` has no iOS target; JIT is impossible (W^X). The only proven path is what Flutter does: build `gen_snapshot` + static `dart_precompiled_runtime` from dart-lang/sdk source for arm64-ios and link the AOT snapshot into the app — unsupported, DIY, must be maintained across SDK releases. App Store-legal (it's exactly what Flutter ships).

Realistic iOS architecture (= Tauri v2's shape, the closest prior art):
- **Thin Swift host** (generated Xcode project) owns `UIApplicationMain`, `UIWindow`, `WKWebView`.
- **`WKURLSchemeHandler`** serves content over a custom scheme (`tauriel://localhost`) — WKWebView forbids registering http(s) handlers; Capacitor/Tauri both do this. Localhost sockets *are* allowed on iOS but die on backgrounding (restart-on-foreground dance) and need an ATS exception — acceptable for a dev-mode/MVP fallback, not the endgame.
- **SSE over custom scheme:** `EventSource` doesn't work on custom schemes, but **htmx 4's SSE is fetch-based** — `WKURLSchemeTask.didReceive` supports incremental delivery, so streaming plausibly works through the scheme handler. Must be validated by spike.

**Design consequence now:** abstract the transport ("loopback HTTP" vs "scheme-handler bridge") behind one interface in `tauriel_core`, and keep SSE delivery pluggable. Then `tauriel_core` stays identical while `tauriel_ffi` grows per-platform shells.

## 6. Decision / ADR impact

| Decision | Verdict |
|---|---|
| HTTP-as-IPC, no JS bridge | **Stands** — extend with Bridge Components convention (§4.4) |
| Pure Dart, no Flutter/Node/npm | **Stands** — iOS adds a thin Swift host (lifecycle owner only; all logic stays Dart). Needs an ADR amendment defining what "pure Dart" means on iOS |
| Vendored assets | **Stands** — vendor htmx 4 beta4 (htmax bundle); **re-verify Shoelace**: 2.x is superseded (Web Awesome 3.x) — choose and pin before vendoring |
| macOS-first | **Amend** — macOS-first *delivery* stands; architecture must be transport-abstracted for iOS from day one |
| CSRF + loopback bind | **Stands**, partially delegated to `trellis_shelf`; loopback bind is macOS-specific (iOS scheme-handler has no socket) |
| ADR 001 (isolate boundary) | Still pending, still blocking — resolve first |
| ADR 002 (native lib build/distribution) | Re-scope: add the webview-C-lib vs objective_c-bindings choice (macOS) and the iOS Swift-host/Dart-runtime question |
| ADR 003 (asset resolution) | Re-scope: Trellis template/asset loading + macOS .app bundle + iOS bundle resources |
| "Leafy" templating (deferred) | **Superseded by Trellis** |

## 7. Recommendation

**Re-plan v0.1 — do not create a v0.2.** Nothing was released; ~370 LOC of salvageable stubs exist; the foundations (templating, HTMX major version, platform scope) have all shifted. A revised v0.1 PRD is honest versioning.

Proposed shape:

- **v0.1 (MVP): macOS app, iOS-proofed architecture.** Stack: HTMX 4 beta4 + Trellis/trellis_shelf + Shoelace-successor (decide) + webview C lib FFI (keep — lowest-risk macOS path). Core: transport abstraction, command routing, SSE bus with `refresh` + stream-action vocabulary, CLI create/run/build, todo template, tests.
- **Parallel timeboxed spike (gates iOS on the roadmap): "Dart AOT on iOS".** Build gen_snapshot + static runtime from SDK source, link into a hello-world Swift host, render a WKWebView via scheme handler, stream an SSE event through it with htmx 4. Outcome decides whether iOS is v0.2 or deferred.
- **v0.2: iOS shell** (Swift host template, Xcode project generation in CLI, path-configuration, bridge components) — if the spike passes.

Process: revise the v0.1 PRD, run trade-off analysis to settle ADR 001–003 (with the re-scoped contexts above) plus a new ADR for the transport abstraction, then plan/execute.

---

## Sources

Full agent reports with per-claim URLs were produced 2026-06-12. Key primaries: four.htmx.org (docs/migration/extensions/hx-sse) · htmx.org/essays/the-fetchening · turbo.hotwired.dev, stimulus.hotwired.dev, native.hotwired.dev · dev.37signals.com (morphing) · dart.dev/tools/dart-compile, /tools/hooks, /interop/objective-c-interop · dart-lang/sdk#43984, #44230, #49673 · github.com/webview/webview/discussions/1170 · v2.tauri.app (architecture, iOS, migrate) · capacitorjs.com/docs/config · pub.dev/packages/objective_c · pub.dev/packages/trellis · local: trellis-public/, trellis-private/docs/specs/.
