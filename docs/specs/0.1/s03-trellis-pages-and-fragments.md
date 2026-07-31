# Trellis Pages and Fragments

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S03

## Feature Overview and Goal

**Intent**: Let Tauriel app authors render maintainable Trellis pages and HTMX fragments through one server-side template system without coupling the core runtime to a browser-specific transport.

**Expected Outcomes**

- [OC01] Developers can register page routes that render full-page HTML from Trellis templates on normal navigation.
- [OC02] HTMX requests and command handlers can receive rendered Trellis fragments from the same template system.
- [OC03] Template loading works in development and production without Trellis `AssetLoader`.
- [OC04] Template failures are useful in debug mode and safe in production mode.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S03 Brief and Shared Decisions"
<!-- source: docs/specs/0.1/plan.json#stories.S03 -->
<!-- extracted: 2026-06-12 -->
> Scope: Add `app.page` and Trellis-backed full-page and HTMX-fragment rendering so navigation and fragment requests can use the same templates. Includes dev/prod template loader behavior, debug-vs-production render errors, and command-handler fragment integration points; excludes static asset resolution, security middleware, and the default todo template.
>
> Depends on: S01. Parallel with sibling W2 stories.
>
> Relevant shared decisions: Shelf Handler remains the seam; Server isolate owns app construction; Route precedence is centralized; Assets and templates use separate resolution paths.
>
> Notes: Trellis `AssetLoader` is out of scope for production template loading because it is JIT-only.

### From `docs/specs/0.1/prd.md` - "FR4: Trellis Template Rendering"
<!-- source: docs/specs/0.1/prd.md#fr4-trellis-template-rendering -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Pages and fragments rendered with the Trellis engine via `trellis_shelf` - HTMX-aware so the same template serves a full page on navigation and a fragment on an HTMX request.
>
> **Acceptance Criteria**:
> - [ ] `app.page('/path', ...)` renders a Trellis template as a full HTML page at `GET /path`.
> - [ ] HTMX requests (detected via `trellis_shelf`'s `isHtmxRequest`) receive fragment renders (`renderFragment`/`renderOobFragments`) from the same templates.
> - [ ] Command handlers can return rendered fragments (`tl:fragment`, parameterized).
> - [ ] Templates load via Trellis `FileSystemLoader` - `devMode: true` in dev (file-watch + cache invalidation), bundle-`Resources` path in production (ADR-003; Trellis's `AssetLoader` is JIT-only and must not be used).
> - [ ] Template syntax/render errors surface with template name and line in debug mode; generic 500 in production.
>
> **Inputs / Outputs**:
> - **Inputs**: template files under `templates/`; model data from handlers.
> - **Outputs**: full-page HTML or HTMX fragments.
>
> **Validation**: missing template -> 500 with the resolved search path in debug mode.
>
> **Error Handling**: render failure -> 500 (detail per mode); template not found -> explicit error, not a blank page.

### From `docs/specs/0.1/prd.md` - "Flow 3: Add a Custom Command with a Fragment Response"
<!-- source: docs/specs/0.1/prd.md#flow-3-add-a-custom-command-with-a-fragment-response -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> 1. Developer registers a command inside the top-level `setup` function that returns a rendered Trellis fragment.
> 2. The page posts to `/command/<name>` via `hx-post`; the fragment swaps into the target.
> 3. With hot reload running, the edit is testable without restarting the app.

### From `docs/specs/0.1/prd.md` - "FR1 Binding Constraint"
<!-- source: docs/specs/0.1/prd.md#fr1-app-lifecycle--isolate-boundary -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).

### From `docs/specs/0.1/prd.md` - "FR5 Binding Constraint"
<!-- source: docs/specs/0.1/prd.md#fr5-asset-serving--resolution -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).

### From `docs/adrs/003-asset-resolution-strategy.md` - "Decision"
<!-- source: docs/adrs/003-asset-resolution-strategy.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option D - composite `AssetResolver` in `tauriel_core`; Trellis templates via Trellis's own `TemplateLoader`.**
>
> - `AssetResolver` interface (`Future<AssetData?> resolve(String path)`) with an ordered chain:
>   - dev: `FileSystemResolver('web/')` + framework assets from their source locations
>   - prod: `BundleResourcesResolver` (relative to `Platform.resolvedExecutable`)
> - The same chain **enumerates assets for `tauriel build`** - bundling iterates resolvers, no separate copy logic.
> - Templates: `FileSystemLoader('templates/', devMode: true)` in dev (file-watch + cache invalidation = instant hot reload); `FileSystemLoader` over bundle Resources in prod. Trellis's `AssetLoader` is **not** used (JIT-only).
> - URL namespace locked (transport-independent): `/` + app paths -> `web/`; `/assets/*` -> framework assets; `/command/*` -> handlers; `/events` -> SSE.

### From `docs/LEARNINGS.md` - "Assets & AOT Builds"
<!-- source: docs/LEARNINGS.md#assets--aot-builds -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> - **Trellis AssetLoader is JIT-only** - `Isolate.resolvePackageUri` fails in AOT binaries on other machines; `tauriel build` must copy package assets/templates and load via filesystem/bundle paths.

## Deeper Context

- `docs/specs/0.1/prd.md#decisions-log` - Trellis, HTMX 4, ADR-001, ADR-003, and ADR-004 decision rows if implementation hits a cross-story trade-off.
- `docs/adrs/003-asset-resolution-strategy.md#project-compliance` - why the template loader choice supports hot-editable templates and the vendored-assets rule.

## Acceptance Scenarios

- [x] **S01 [OC01] [TI01,TI05] Registered page route renders full HTML**
  - **Given** a Tauriel app registers `/todos` with a Trellis template and model value `Ship S03`
  - **When** a non-HTMX `GET /todos` request is handled by the app's Shelf handler
  - **Then** the response is `200` `text/html; charset=utf-8`, contains `Ship S03`, and contains the full-page shell rendered from the template

- [x] **S02 [OC02] [TI02] HTMX navigation receives the matching fragment**
  - **Given** the same `/todos` page registration has a named fragment for its list region
  - **When** `GET /todos` is sent with the HTMX request header recognized by `trellis_shelf`
  - **Then** the response is `200` `text/html; charset=utf-8`, contains the rendered list fragment for `Ship S03`, and does not include the full-page shell

- [x] **S03 [OC02] [TI03] Command handler can return a rendered fragment**
  - **Given** a command handler has access to the same Trellis rendering surface as page handlers
  - **When** the handler returns a parameterized fragment for item `Ship S03`
  - **Then** the command response conversion produces an HTML fragment response that S02 command routing can send through `/command/<name>` without a separate template path

- [x] **S04 [OC03] [TI04] Template loading differs by runtime mode without AssetLoader**
  - **Given** development mode points at a source `templates/` directory and production mode points at a fixture bundle `Resources/templates/` directory
  - **When** a template is rendered after the source file changes in development and from the bundle fixture in production
  - **Then** development reflects the changed template on the next render, production resolves from the bundle path, and no Tauriel production template loader uses Trellis `AssetLoader`

- [x] **S05 [OC04] [TI06] Render errors are debug-detailed and production-safe**
  - **Given** one registered page references a missing template and another template contains a syntax/render error
  - **When** each page is requested in debug mode and production mode
  - **Then** debug responses are `500` responses naming the template plus line or resolved search path, while production responses are generic `500` responses with no template path, line, or stack details

## Structural Criteria

- [x] The public runtime still exposes a transport-blind Shelf `Handler`; no custom JS-native bridge or socket-specific abstraction is introduced.
- [x] Registered page routes do not consume the sibling route namespaces `/command/*`, `/events`, or `/assets/*`.
- [x] Existing `HtmlResponse`, `JsonResponse`, `RedirectResponse`, and `CommandHandler` source contracts remain compatible.
- [x] Production template rendering has no dependency on Trellis `AssetLoader` or `Isolate.resolvePackageUri`.

## Scope & Boundaries

### Work Areas
- `packages/tauriel_core/lib/src/app.dart` page registration, handler composition, and server-isolate-safe rendering access.
- Tauriel core Trellis rendering support for full pages, named fragments, OOB fragments, and error mapping.
- `packages/tauriel_core/lib/src/command.dart` and `packages/tauriel_core/lib/src/response.dart` command fragment return compatibility.
- `packages/tauriel_core/pubspec.yaml` and `packages/tauriel_core/lib/tauriel_core.dart` public package dependency/export surface.
- `packages/tauriel_core/test/` route, rendering, loader-mode, and error-mode coverage using real fixture templates.

### What We're NOT Doing
- Static asset resolver implementation - owned by S05; S03 only preserves route namespace boundaries and template loader separation.
- CSRF middleware or security headers - owned by S06; S03 must not hard-code security behavior.
- Default todo app template wiring - owned by S08; S03 provides reusable rendering primitives and tests with fixtures only.
- `tauriel run` hot reload orchestration - owned by S10; S03 only verifies Trellis dev-mode reload behavior at render level.
- General command routing semantics beyond rendered-fragment compatibility - owned by S02; S03 keeps the integration point compatible.

## Architecture Decision

**Approach**: Extend the S01 Shelf handler seam with a page registry and shared Trellis renderer configured during server-isolate app setup, using `trellis_shelf` for HTMX-aware full-page and fragment rendering.
**Why this over alternatives**: It follows FR4 and ADR-003, avoids custom browser IPC, and keeps templates on Trellis `FileSystemLoader` paths that survive AOT production.

## Technical Overview

Page handlers and command handlers should share one app-scoped rendering surface so full-page and fragment rendering cannot drift. Development and production differ only in loader root and cache behavior: source `templates/` with `devMode: true` for development, bundle `Resources/templates/` for production. The implementation may add small public types around page registration and rendered fragments, but they must flow through the existing `TaurielApp.buildHandler()` and `TaurielResponse` contracts instead of creating a parallel transport layer.

## Code Patterns & External References

```
# type | path#anchor                                      | why needed (intent)
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp | App API and Shelf handler seam to extend for page routes
file   | packages/tauriel_core/lib/src/command.dart#CommandHandler | Command-side return contract that rendered fragments must fit
file   | packages/tauriel_core/lib/src/response.dart#TaurielResponse | Response conversion shape and text/html content-type precedent
file   | packages/tauriel_core/pubspec.yaml#dependencies    | Package dependency surface for trellis and trellis_shelf
```

## Constraints & Gotchas

- **Constraint**: Construct Trellis loaders, page registrations, and rendering state inside the server isolate setup path - this preserves ADR-001 and avoids moving app state across isolates.
- **Constraint**: S01 owns the ordered route-slot API - page routing must consume the registered-page slot instead of replacing `TaurielApp.buildHandler()` or reordering sibling slots.
- **Critical**: Trellis `AssetLoader` is JIT-only - production templates must load from filesystem or bundle resources copied by build packaging.
- **Avoid**: Treating HTMX fragments as separate templates - use `trellis_shelf` HTMX detection and fragment/OOB rendering from the same template source.
- **ASSUMPTION**: Because S02 is parallel, S03 specifies command fragment return compatibility at the handler/response boundary; concrete `/command/<name>` routing remains S02's responsibility. Fragment responses ride S02's `HtmlResponse` (per the S02 FIS and PRD US12, `HtmlResponse` is the fragment vehicle, including fragments rendered by Trellis in S03) – S03 adds no dedicated fragment response type.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Registered page routes render full-page Trellis HTML
  - Follow `packages/tauriel_core/lib/src/app.dart#TaurielApp`; page registration must be available from setup and plug into the S01 registered-page route slot.
  - **Verify**: Test: a registered `/todos` page rendered through `TaurielApp.buildHandler()` returns `200`, `text/html; charset=utf-8`, and fixture model value `Ship S03` for a plain `GET`.

- [x] **TI02** HTMX requests render page fragments from the same registration
  - Use `trellis_shelf` HTMX request detection and fragment/OOB rendering; do not require duplicate fragment-only route registrations.
  - **Verify**: Test: the same `/todos` page with the HTMX request header returns only the named list fragment containing `Ship S03` and omits the full-page shell marker used by the fixture template.

- [x] **TI03** Command handlers can produce rendered fragment responses
  - Keep compatibility with `packages/tauriel_core/lib/src/command.dart#CommandHandler` and `packages/tauriel_core/lib/src/response.dart#TaurielResponse`; S02 owns final command route dispatch.
  - **Verify**: Test: a `CommandHandler`-compatible handler returns a rendered fragment response with `text/html; charset=utf-8` and body value `Ship S03`; existing `HtmlResponse`, `JsonResponse`, and `RedirectResponse` behavior remains unchanged.

- [x] **TI04** Runtime mode selects the correct Trellis `FileSystemLoader`
  - Dev mode uses source `templates/` with `devMode: true`; production uses bundle `Resources/templates/`; no production path uses Trellis `AssetLoader`.
  - **Verify**: Test: dev mode reflects a changed fixture template on the next render, production resolves from fixture `Resources/templates/`, and package source under `packages/tauriel_core/lib` contains no production `AssetLoader` usage.

- [x] **TI05** Page routing preserves sibling route namespaces and the Shelf handler seam
  - Route precedence stays centralized in the S01 route-slot API; page routes must not swallow `/command/*`, `/events`, or `/assets/*`, and S03 must not add a second router around the Handler.
  - **Verify**: Test: registered catch-all-like page paths never dispatch `/command/demo`, `/events`, or `/assets/tauriel.css` to the Trellis page renderer, while `/todos` still renders normally.

- [x] **TI06** Template failure responses follow debug and production contracts
  - Missing templates, syntax errors, and render errors all return explicit `500` responses; debug includes template name plus line or search path, production hides internal details.
  - **Verify**: Test: missing-template and broken-template fixtures return debug `500` bodies with template identifiers and line/search-path detail, and production `500` bodies without file paths, line numbers, stack traces, or blank success responses.

- [x] **TI07** Public exports and package checks cover the rendering contract
  - Export only the public page/rendering APIs needed by app authors; keep helper internals private and dependency declarations local to `tauriel_core`.
  - **Verify**: Test: a package consumer can import `package:tauriel_core/tauriel_core.dart` and use page plus fragment rendering APIs; package analysis and tests pass for the S01-S05 scenarios and structural criteria above.

### Testing Strategy

- Use real temporary template fixture directories for dev and production loader tests so string-only stubs cannot satisfy loader-mode behavior.
- Keep command fragment tests at the handler/response boundary unless S02 command routing is already present in the checkout.

### Validation

### Execution Contract

## Final Validation Checklist

## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

### Run: 2026-07-09 20:50 UTC – observations

#### NOTICED BUT NOT TOUCHING

- `packages/tauriel_core/lib/src/app.dart`: Quick-review Note – an in-flight first page model can create the lazy renderer after `close()` snapshots it; close-vs-render synchronization needs an explicit lifecycle decision before changing behavior.
