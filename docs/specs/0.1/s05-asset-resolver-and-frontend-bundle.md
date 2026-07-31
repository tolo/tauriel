# Asset Resolver and Frontend Bundle

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S05

## Feature Overview and Goal

**Intent**: Tauriel apps need offline, stable, and packageable frontend assets served through the same transport-blind HTTP seam as the rest of the runtime so dev, build, and future transports do not drift.

**Expected Outcomes**:

- [OC01] App and framework assets resolve through one ordered, traversal-safe resolver chain with registered routes taking precedence over static files.
- [OC02] HTMX 4, the selected component path, base CSS, and Tauriel browser runtime files are available offline from stable `/assets/*` URLs with exact vendor metadata.
- [OC03] `tauriel build` can bundle the same app and framework assets by iterating the resolver chain instead of maintaining separate copy logic.
- [OC04] `tauriel.js` provides the client-side hooks needed by SSE refresh, request de-duplication, `data-permanent` preservation, and CSRF header attachment without implementing server-side security validation.

## Required Context

### From `docs/specs/0.1/plan.json` – "Story S05"
<!-- source: docs/specs/0.1/plan.json#stories.S05 -->
<!-- extracted: 2026-06-12 -->
> Scope: Provide the composite asset resolver, locked URL namespace, route/static precedence, traversal protection, asset enumeration for build, vendored HTMX 4/component/base assets, `VENDORS.md`, and `tauriel.js`/`tauriel.css` browser runtime assets. Includes offline rendering expectations and client hooks for SSE, refresh suppression, preservation, and CSRF header attachment; excludes the security server-side validation and default todo template.
>
> Source refs: FR5, FR11, US10, `prd.md#fr5-asset-serving--resolution`, `prd.md#fr11-vendored-frontend-bundle`, `prd.md#decisions-log`.
>
> Asset refs: `docs/adrs/003-asset-resolution-strategy.md`, `docs/STACK.md`, `docs/LEARNINGS.md`, `packages/tauriel_components/assets/VENDORS.md`.
>
> Notes: When existing docs mention HTMX 2.x or Shoelace as current, the rebooted PRD and ADRs are authoritative for v0.1 planning.

### From `docs/specs/0.1/plan.json` – "Shared Decisions Applying to S05"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> Route precedence is centralized: S01 defines handler composition and precedence; S02-S05 add commands, pages, events, and static assets into that order without each story inventing a router.
>
> Assets and templates use separate resolution paths: S05 owns the asset resolver and build enumeration contract; S03 owns Trellis template loading and must not use Trellis AssetLoader for AOT production.
>
> tauriel.js owns browser runtime glue: S05 owns vendored client runtime assets; S04 and S06 define the SSE and CSRF server contracts that tauriel.js must consume.
>
> PRD reboot wins over stale older docs: S05 and S13 must follow the rebooted PRD and ADRs when README, STACK, or ARCHITECTURE still mention HTMX 2.x or Shoelace as current defaults.

### From `docs/specs/0.1/prd.md` – "US10"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US10 | As a developer, I want HTMX and any selected UI components available offline | All frontend assets served from vendored `tauriel_components` files; the app renders fully with networking disabled | Must / P0 |

### From `docs/specs/0.1/prd.md` – "FR5: Asset Serving & Resolution"
<!-- source: docs/specs/0.1/prd.md#fr5-asset-serving--resolution -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Composite `AssetResolver` in `tauriel_core` per ADR-003 – an ordered chain that serves app assets (`web/`) and framework assets (`tauriel_components`) identically in dev and production, and enumerates assets for `tauriel build`.
>
> **Acceptance Criteria**:
> - [ ] `AssetResolver` interface (`Future<AssetData?> resolve(String path)`) with an ordered chain: dev = filesystem (`web/` + framework source locations); prod = bundle Resources relative to `Platform.resolvedExecutable`.
> - [ ] URL namespace locked and transport-independent: `/` + app paths → registered pages, falling back to `web/`; `/assets/*` → framework assets; `/command/*` → handlers; `/events` → SSE.
> - [ ] Routing precedence: registered routes (pages, commands, `/events`) win; static asset resolution is the fallback for unmatched GET paths.
> - [ ] `GET /` serves the app's index (a registered page in the default template; `web/index.html` as static fallback when no page is registered); all `web/` files served with correct MIME types.
> - [ ] Directory traversal prevented (path validation); missing assets → 404.
> - [ ] `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain – no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).
> - [ ] Dev-mode framework assets resolve via the project's `package_config.json` to locate `tauriel_components` in the pub cache (dev-only; not `Isolate.resolvePackageUri`, so no AOT concern). Anything beyond that lookup stays behind the ADR-003 scope trim (confirm a real consumer first).

### From `docs/specs/0.1/prd.md` – "FR11: Vendored Frontend Bundle"
<!-- source: docs/specs/0.1/prd.md#fr11-vendored-frontend-bundle -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: All frontend assets vendored in `tauriel_components` – no CDN, no internet at runtime.
>
> **Acceptance Criteria**:
> - [ ] HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only – never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).
> - [ ] Component library vendored only after the pin decision (Decisions Log): candidate is Web Awesome Core 3.x (MIT; Shoelace 2.x superseded); Pro components/themes/patterns/assets are excluded unless redistribution terms are explicitly accepted. Decision point: before FR11 vendoring work starts. Fallback ordering if verification fails: Shoelace 2.x accepted-as-frozen → plain Trellis + base CSS only.
> - [ ] Base CSS with custom properties for light/dark theme tokens.
> - [ ] `tauriel.js`: CSRF token attachment from the rendered `csrfToken` meta contract (FR7), request-id attachment + refresh suppression (FR3), SSE configuration (`pauseOnBackground: false`) + reconnect re-fetch handler (FR3), `data-permanent` element preservation through morphs (via the htmx 4 morph hook – verify the hook exists alongside FR13-adjacent work; it is a Hotwire convention, not a native htmx capability; default if no sufficient hook exists: `tauriel.js` implements preservation via pre/post-morph element capture, or the `data-permanent` contract downgrades to Should with a recorded decision), component-library form integration as needed.
> - [ ] Assets served at stable `/assets/*` paths (FR5).
> - [ ] `VENDORS.md` documents exact versions, licenses, and upgrade procedure.

### From `docs/specs/0.1/prd.md` – "FR7 Binding Constraint for Client Token Attachment"
<!-- source: docs/specs/0.1/prd.md#fr7-security-baseline -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.

### From `docs/specs/0.1/prd.md` – "FR11 Binding Constraint for HTMX"
<!-- source: docs/specs/0.1/prd.md#fr11-vendored-frontend-bundle -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).

### From `docs/specs/0.1/prd.md` – "FR5 Binding Constraint for Build Enumeration"
<!-- source: docs/specs/0.1/prd.md#fr5-asset-serving--resolution -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).

### From `docs/specs/0.1/prd.md` – "Decisions Log"
<!-- source: docs/specs/0.1/prd.md#decisions-log -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> HTMX 4 (pin `4.0.0-beta4`, htmax bundle) instead of 2.x | Greenfield framework shipping after 4.0 final; pinning 2.x means absorbing the full breaking migration within months. Beta4 is feature-complete; fetch-based SSE is required by the iOS transport design | HTMX 2.x (frozen; migration debt) |
>
> SSE via htmx 4 fetch-based extension, `pauseOnBackground: false` | Desktop windows report hidden states; the stream must persist. Fetch-based SSE also rides custom-scheme transports (iOS) | EventSource-based SSE (incompatible with custom schemes) |
>
> Hotwire-inspired push conventions: morph-refresh default (`app.refresh()`), capped stream-action vocabulary, `data-permanent`/scroll-preservation contract | Eliminates per-feature DOM-id bookkeeping; idiomorph in htmx 4 core makes it nearly free; desktop apps hit state-preservation harder than websites | Per-event swap wiring only (old plan – kept as the low-level tier) |
>
> ADR-003 Option D – composite `AssetResolver` + Trellis `FileSystemLoader` (devMode/bundle) | Forced: Trellis `AssetLoader` is JIT-only, so runtime package-URI resolution cannot serve AOT production; same chain enumerates assets for `tauriel build` | Filesystem-only with context detection; embed-as-Dart-constants |
>
> Component library: **decide and pin before vendoring** (candidate Web Awesome Core 3.x) | Old plan's Shoelace 2.x is superseded by Web Awesome Core 3.x (MIT); Web Awesome Pro components/themes/patterns/assets are excluded unless redistribution terms are explicitly accepted. Decision point: before FR11 vendoring starts. Fallback if verification fails: Shoelace 2.x accepted-as-frozen → plain Trellis + base CSS only. Blocking only for FR11/FR12 vendoring work, not for core | Shoelace 2.x (superseded); Fluent UI; Material Web |

### From `docs/adrs/003-asset-resolution-strategy.md` – "Decision"
<!-- source: docs/adrs/003-asset-resolution-strategy.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option D — composite `AssetResolver` in `tauriel_core`; Trellis templates via Trellis's own `TemplateLoader`.**
>
> - `AssetResolver` interface (`Future<AssetData?> resolve(String path)`) with an ordered chain:
>   - dev: `FileSystemResolver('web/')` + framework assets from their source locations
>   - prod: `BundleResourcesResolver` (relative to `Platform.resolvedExecutable`)
> - The same chain **enumerates assets for `tauriel build`** — bundling iterates resolvers, no separate copy logic.
> - Templates: `FileSystemLoader('templates/', devMode: true)` in dev (file-watch + cache invalidation = instant hot reload); `FileSystemLoader` over bundle Resources in prod. Trellis's `AssetLoader` is **not** used (JIT-only).
> - URL namespace locked (transport-independent): `/` + app paths → `web/`; `/assets/*` → framework assets; `/command/*` → handlers; `/events` → SSE.

## Deeper Context

- `docs/LEARNINGS.md#assets--aot-builds` – why `Isolate.resolvePackageUri` is unsafe for production asset loading.
- `docs/LEARNINGS.md#htmx--sse` – htmx 4 SSE is fetch-based and must not pause when the webview is hidden.
- `docs/STACK.md#frameworks--libraries` – currently stale HTMX 2.x/Shoelace rows; use only as a drift target, not authority.
- `packages/tauriel_components/assets/VENDORS.md#vendored-assets` – existing vendor manifest stub to replace with exact v0.1 vendor metadata.

## Acceptance Scenarios

- [x] **S01 [OC01,OC02] [TI01,TI02,TI04,TI06] Stable asset URLs serve app and framework assets offline**
  - **Given** a Tauriel app has `web/index.html`, `web/app.css`, and vendored `tauriel_components` assets including `tauriel.js`, `tauriel.css`, and the HTMX 4 htmax bundle
  - **When** the app is served with networking disabled and the browser requests `GET /`, `GET /app.css`, `GET /assets/tauriel.js`, `GET /assets/tauriel.css`, and the vendored htmax bundle URL
  - **Then** every existing asset returns bytes with the correct MIME type, no request points to a CDN or npm-hosted URL, and missing assets return 404

- [x] **S02 [OC01] [TI01,TI02] Registered routes take precedence over static fallback and unsafe paths fail closed**
  - **Given** registered command, page, and event routes exist alongside files under `web/`
  - **When** requests target `/command/<name>`, `/events`, a registered page path, an unmatched GET path backed by `web/`, and traversal forms such as `/../pubspec.yaml` or `/assets/../VENDORS.md`
  - **Then** registered routes handle their namespaces before static resolution, unmatched safe GET paths can fall back to `web/`, and traversal attempts return 404 without reading outside resolver roots

- [x] **S03 [OC01,OC03] [TI01,TI03] Build bundling enumerates the runtime resolver chain**
  - **Given** app assets live under `web/` and framework assets live under `tauriel_components`
  - **When** build code asks the asset system for files to place under `Contents/Resources/`
  - **Then** the emitted file list comes from the same resolver chain used at runtime, includes app `web/` and framework assets, excludes `templates/`, and has no duplicate separate copy manifest for framework assets

- [x] **S04 [OC02] [TI04,TI06,TI07] Vendored frontend metadata reflects the rebooted PRD**
  - **Given** the existing component package still describes HTMX 2.x or Shoelace as current in S05-owned asset metadata
  - **When** vendoring is complete
  - **Then** `packages/tauriel_components/assets/VENDORS.md` records exact versions, licenses, and upgrade procedure for `4.0.0-beta4` htmax and the chosen component path or base-CSS fallback, and S05-owned public package comments/exports no longer advertise stale HTMX 2.x/Shoelace defaults

- [x] **S05 [OC04] [TI05] Tauriel browser runtime wires htmx 4 integration hooks**
  - **Given** rendered HTML exposes the `csrfToken` meta contract, htmx 4 is loaded from `/assets/*`, the page is scrolled, focus is inside a form control, and a filter input is marked with `data-permanent`
  - **When** HTMX sends mutating requests, receives a Tauriel refresh or stream-action SSE frame, reconnects SSE, and morphs DOM containing a `data-permanent` element
  - **Then** `tauriel.js` attaches `X-CSRF-Token` and `X-Tauriel-Request-ID`, suppresses self-originated refreshes, configures `pauseOnBackground: false`, re-fetches after reconnect, applies the SSE frame to an observable DOM update in `< 100 ms` on the local browser test host, and preserves scroll position, focused control, and `data-permanent` elements through morphs or records the required downgrade decision if the htmx hook cannot support it

## Structural Criteria

- [x] The Shelf `Handler` remains the transport seam; S05 does not introduce a JS-native bridge or socket-specific transport abstraction.
- [x] Trellis templates keep their separate `FileSystemLoader` path and are not routed through `AssetResolver`; `templates/` remains a build-copy exception.
- [x] The project ships no runtime npm dependency and no CDN dependency; any `npx htmx.org@next upgrade-check` usage is documented as maintainer tooling only.
- [x] Server-side CSRF validation behavior remains owned by S06; S05 only attaches the client header/token contract consumed by that story.
- [x] Refresh morph preservation covers scroll position and focused control as well as `data-permanent`; a test that only proves `data-permanent` is insufficient.
- [x] Browser-side SSE handling includes user-visible DOM update timing evidence for the PRD `< 100 ms` threshold; server-frame timing from S04 alone is insufficient.

## Scope & Boundaries

### Work Areas
- `packages/tauriel_core/lib/src/` asset resolver types, filesystem/bundle/package resolvers, path validation, MIME metadata, and enumeration API
- S01 route-slot consumers for framework assets and app `web/` static fallback
- `packages/tauriel_components/assets/` vendored htmax, selected component assets or base-CSS fallback, `tauriel.js`, `tauriel.css`, and vendor metadata
- `packages/tauriel_components/lib/src/asset_bundle.dart#AssetBundle` and package export names for the frontend asset contract
- Build-facing resolver enumeration surface consumed later by S11
- Unit/integration fixtures covering asset serving, enumeration, traversal rejection, and browser runtime hooks

### What We're NOT Doing
- Server-side CSRF validation – S06 owns validation, rejection behavior, and security middleware.
- Default todo template wiring – S08 owns template usage of assets and components.
- macOS `.app` assembly or `.dmg` generation – S11 consumes resolver enumeration but owns packaging.
- Project-wide stale documentation cleanup in README, `docs/STACK.md`, or `docs/ARCHITECTURE.md` – S13 owns broad release-doc reconciliation; S05 owns package asset metadata and S05-touched comments only.
- Any custom JavaScript-native bridge – the architecture requires HTMX/SSE over HTTP as IPC.

## Architecture Decision

**Approach**: Implement ADR-003 Option D: a composite `AssetResolver` in `tauriel_core`, with framework browser assets vendored and described by `tauriel_components`.
**Why this over alternatives**: Runtime serving and build bundling need one resolver contract, while Trellis templates stay on their dedicated loader path because package URI asset loading is JIT-only.

## Technical Overview

The runtime resolver owns bytes, MIME type, safe path normalization, and optional asset enumeration. S05 plugs framework assets and app `web/` fallback into S01's ordered route slots after registered pages, commands, and `/events`. Framework assets are exposed only under `/assets/*`; app `web/` assets remain at app paths. `tauriel_components` owns the browser files and metadata, while `tauriel_core` owns serving and enumeration. S11 should be able to bundle by asking the resolver chain for enumerable assets, not by rediscovering package layout.

## Code Patterns & External References

```
# type | path#anchor                                                      | why needed
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler    | Handler integration point for route precedence and static fallback
file   | packages/tauriel_core/lib/tauriel_core.dart                       | Public export surface for resolver contracts
file   | packages/tauriel_components/lib/src/asset_bundle.dart#AssetBundle | Existing frontend asset locator to align with HTMX 4/Web Awesome/base CSS
file   | packages/tauriel_components/lib/tauriel_components.dart            | Component package public export surface
file   | packages/tauriel_components/assets/VENDORS.md#vendored-assets     | Vendor metadata target
doc    | docs/adrs/003-asset-resolution-strategy.md#decision               | Resolver and template separation decision
doc    | docs/LEARNINGS.md#assets--aot-builds                              | AOT trap for package URI asset loading
doc    | docs/LEARNINGS.md#htmx--sse                                       | htmx 4 fetch-based SSE hidden-window trap
```

## Constraints & Gotchas

- **Constraint**: Rebooted PRD and ADR-003 beat stale HTMX 2.x/Shoelace language – package-owned S05 surfaces must reflect HTMX 4 and the selected component/fallback path.
- **Critical**: Do not use `Isolate.resolvePackageUri` for production asset resolution – use `package_config.json` only for dev-mode framework assets, and bundle resources relative to `Platform.resolvedExecutable` in prod.
- **Constraint**: `/assets/*`, `/command/*`, and `/events` are stable reserved namespaces – static fallback must not shadow registered command/event/page routes.
- **Avoid**: Separate runtime and build asset manifests – S11 depends on enumeration from this resolver chain.
- **Constraint**: Component pin is resolved (2026-07-08, `docs/DECISIONS.md#still-current` "Component library pin (FR11)"): vendor Web Awesome Core pinned exactly at `3.10.0` (MIT) – built Core dist assets only, never Pro assets – and record exact version, license, source, and upgrade procedure in `VENDORS.md`. The PRD fallback order (Shoelace 2.x accepted-as-frozen → base-CSS only) applies only if the pin fails in practice, with the change recorded.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Asset resolver chain resolves app, framework, and bundle resources safely
  - Provide `AssetResolver`/`AssetData` contracts in `tauriel_core`, with filesystem, bundle-resource, and minimal dev `package_config.json` framework resolution; keep production off `Isolate.resolvePackageUri`.
  - **Verify**: `dart test packages/tauriel_core --name "AssetResolver resolves web, package_config framework, and bundle assets; traversal returns null/404 without reading outside roots; Isolate.resolvePackageUri is not used"`

- [x] **TI02** Tauriel handler serves registered routes before static asset fallbacks
  - Consume S01's framework-asset and app-static route slots; `/command/*`, `/events`, and registered pages win before static files, while `GET /` can fall back to `web/index.html`.
  - **Verify**: `dart test packages/tauriel_core --name "routing precedence keeps /command/*, /events, registered pages before static fallback; GET / falls back to web/index.html; /assets/* serves framework assets"`

- [x] **TI03** Build asset enumeration is shared with runtime resolution
  - Resolver chain exposes enumerable app/framework assets for future S11 packaging, including destination paths under `Contents/Resources/`; `templates/` is explicitly excluded as the Trellis loader exception.
  - **Verify**: `dart test packages/tauriel_core --name "asset enumeration includes web and framework assets for Contents/Resources and excludes templates without a separate framework copy manifest"`

- [x] **TI04** Frontend bundle is vendored, pinned, and documented without runtime npm/CDN
  - Place the HTMX 4 htmax bundle and the pinned component library – Web Awesome Core exactly `3.10.0` (MIT; built Core dist assets only, never Pro) – under `packages/tauriel_components/assets/`; `VENDORS.md` records exact versions, licenses, sources, and upgrade procedure.
  - **Verify**: `rg "4\\.0\\.0-beta4" packages/tauriel_components/assets packages/tauriel_components/lib && rg "BSD-0-Clause" packages/tauriel_components/assets/VENDORS.md && rg "upgrade-check" packages/tauriel_components/assets/VENDORS.md && rg "Web Awesome Core 3\\.10\\.0" packages/tauriel_components/assets/VENDORS.md && rg "MIT" packages/tauriel_components/assets/VENDORS.md && bash -lc '! rg "https://(cdn|unpkg|esm|jsdelivr)|npm install" packages/tauriel_components/assets packages/tauriel_components/lib'`

- [x] **TI05** `tauriel.js` supplies Tauriel browser hooks over htmx 4
  - Browser runtime attaches `X-CSRF-Token` from `csrfToken`, emits `X-Tauriel-Request-ID`, suppresses self refreshes, configures `pauseOnBackground: false`, reconnect re-fetches, applies refresh/stream-action frames to DOM updates under `< 100 ms` on the local browser test host, and preserves scroll, focus, and `data-permanent` via verified htmx 4 morph hook or recorded fallback decision.
  - **Verify**: `./tool/verify_tauriel_components.sh`

- [x] **TI06** `tauriel.css` provides base theme tokens at stable asset URLs
  - Base CSS is served through `/assets/tauriel.css` and includes light/dark custom properties usable with or without a component library.
  - **Verify**: `dart test packages/tauriel_components --name "tauriel.css exposes light and dark custom properties and is served at /assets/tauriel.css"`

- [x] **TI07** Public exports expose resolver and component asset contracts without stale defaults
  - Export new core resolver contracts and component asset locators; S05-owned comments/descriptions no longer present HTMX 2.x or Shoelace as current defaults.
  - **Verify**: `dart test packages/tauriel_core packages/tauriel_components && rg "AssetResolver" packages/tauriel_core/lib && rg "AssetData" packages/tauriel_core/lib && rg "tauriel.js|tauriel.css|htmax" packages/tauriel_components/lib && bash -lc '! rg "HTMX 2.x|Shoelace 2.x|shoelaceDir" packages/tauriel_components/lib packages/tauriel_core/lib'`

### Testing Strategy

- Browser-runtime tests may use a JS-capable harness or static contract tests, but they must prove the named observable headers/config/preservation behavior, not only that files exist.
- Offline expectations are proved by tests that reject CDN/npm URL references in vendored runtime files and by route tests that serve all required browser assets from `/assets/*`.

### Validation


### Execution Contract


## Final Validation Checklist


## Implementation Observations

> _Managed by exec-spec post-implementation – append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

### Run: 2026-07-09 – observations

#### IMPLEMENTATION NOTES

- `htmax.min.js` keeps the pinned `4.0.0-beta4` upstream hash and records a separate vendored hash after repairing one missing IIFE separator that otherwise aborts later bundled extensions.
- Web Awesome Core excludes non-runtime skill docs and its network-backed optional theme; the default icon resolver no longer falls back to remote Font Awesome hosts when no local icon path is configured.
- HTMX 4 morphing uses the pinned runtime's `outerMorph` swap style and registered `htmx_before_morph_node` hook, with a DOMParser fallback. Full-page reconnect refreshes omit `HX-Request` so Trellis returns the full shell.
