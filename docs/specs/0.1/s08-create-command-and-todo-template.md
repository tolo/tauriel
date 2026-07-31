# Create Command and Todo Template

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S08

## Feature Overview and Goal

**Intent**: Give Dart developers a working Tauriel starter project that proves the framework's core patterns immediately after scaffolding.

**Expected Outcomes**

- [OC01] Developers can run `tauriel create <name>` and receive a valid Tauriel project with dependencies resolved and clear next steps.
- [OC02] The generated todo app demonstrates Command, Page, Trellis fragment, SSE refresh, named-event update, and `data-permanent` patterns through observable UI behavior.
- [OC03] The scaffolded frontend uses the rebooted v0.1 asset/runtime contract with vendored Tauriel assets, no CDN dependency, and no stale HTMX 2 or Shoelace-as-current assumptions.
- [OC04] Invalid or unsafe create attempts fail with actionable messages and leave no partial target output.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S08"
<!-- source: docs/specs/0.1/plan.json#stories.S08 -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> "id": "S08",
> "name": "Create command and todo template",
> "phase": "P2",
> "wave": "W4",
> "dependsOn": ["S02", "S03", "S04", "S05", "S06"],
> "parallel": true,
> "risk": "medium",
> "scope": "Make `tauriel create <name>` scaffold a runnable project from the default todo template and demonstrate the required Tauriel patterns: commands, Trellis pages/fragments, SSE refresh and named-event updates, `data-permanent`, selected component assets or base-CSS fallback, local path overrides before publication, and immediate `dart pub get` workflow. Excludes `tauriel run` orchestration and build packaging."
> "sourceRefs": ["FR8", "FR12", "US01", "prd.md#fr8-cli--tauriel-create", "prd.md#fr12-default-todo-template", "prd.md#flow-1-create-and-run-a-new-app"]
> "assetRefs": ["templates/default/", "docs/UBIQUITOUS_LANGUAGE.md"]

### From `docs/specs/0.1/plan.json` - "S08 Shared Decisions"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> Server isolate owns app construction: S01 establishes the top-level/static setup contract; S02-S04 and S08 rely on handlers, templates, and event state being constructed inside the server isolate.
>
> Assets and templates use separate resolution paths: S05 owns the asset resolver and build enumeration contract; S03 owns Trellis template loading and must not use Trellis AssetLoader for AOT production.
>
> tauriel.js owns browser runtime glue: S05 owns vendored client runtime assets; S04 and S06 define the SSE and CSRF server contracts that tauriel.js must consume.
>
> PRD reboot wins over stale older docs: S05 and S13 must follow the rebooted PRD and ADRs when README, STACK, or ARCHITECTURE still mention HTMX 2.x or Shoelace as current defaults.

### From `docs/specs/0.1/plan.json` - "Binding Constraints"
<!-- source: docs/specs/0.1/plan.json#bindingConstraints -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> `webview_run()` owns the main thread; the entire app is constructed and run in the server isolate via a top-level `setup` entrypoint (ADR-001).
>
> CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** - loopback binding is never trusted alone, and htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored, not POST-anchored.
>
> Shelf binds `127.0.0.1` only - never `0.0.0.0`.
>
> HTMX 4 vendored as the **htmax bundle** (htmx + extensions incl. SSE) pinned exactly at `4.0.0-beta4` (BSD-0-Clause); `npx htmx.org@next upgrade-check` re-run before 4.0.0 final (framework-maintainer tooling only - never a project, app, or runtime dependency; the no-npm rule governs shipped artifacts).
>
> `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).
>
> v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.
>
> Default on inconclusive expiry of the timebox: iOS is deferred from the roadmap until the spike is re-run (recorded as a roadmap decision; the timebox itself is set at planning time).

### From `docs/specs/0.1/prd.md` - "US01"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US01 | As a developer, I want to scaffold a new Tauriel project so I can start building quickly | `tauriel create myapp` creates a runnable project with the todo-list template, pubspec, and correct structure; `tauriel run` works immediately | Must / P0

### From `docs/specs/0.1/prd.md` - "FR8: CLI - `tauriel create`"
<!-- source: docs/specs/0.1/prd.md#fr8-cli--tauriel-create -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Scaffold a new Tauriel project from the default template.
>
> **Acceptance Criteria**:
> - [ ] `tauriel create <name>` creates the project directory with the todo-list template, package name substituted.
> - [ ] Generated project includes `pubspec.yaml` (depending on `tauriel_core` + `tauriel_ffi`), `lib/main.dart` with the `Tauriel.run` + top-level `setup` shape (ADR-001), `templates/` with Trellis templates, and `web/` with static assets.
> - [ ] Runs `dart pub get` after scaffolding; prints next-steps instructions.
> - [ ] Pre-publish/CI mode (flag or auto-detect): emits `pubspec_overrides.yaml` pointing at local Tauriel package paths, so `create -> run` works before the packages are on pub.dev.
> - [ ] Error if the directory already exists.
>
> **Validation**: project name must be a valid Dart package name; otherwise an actionable error.
>
> **Error Handling**: existing directory -> error, no partial writes; `dart pub get` failure -> project still created, error printed with "run `dart pub get` manually" guidance.

### From `docs/specs/0.1/prd.md` - "FR12: Default Todo Template"
<!-- source: docs/specs/0.1/prd.md#fr12-default-todo-template -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Starter project demonstrating all core Tauriel patterns - the artifact `tauriel create` scaffolds and the v0.1 demo. Must-level because FR8 (Must) scaffolds from it and the launch criteria require it.
>
> **Acceptance Criteria**:
> - [ ] Todo CRUD (add, toggle, delete) via commands called with `hx-post`.
> - [ ] Rendering via Trellis templates: full page + fragments from the same templates.
> - [ ] SSE demonstrated both ways: `app.refresh()` for list updates and a named-event badge counter via stream actions.
> - [ ] `data-permanent` demonstrated (e.g. a filter input that survives refresh morphs).
> - [ ] Components from the selected pinned library (or base-CSS-only styling if the Decisions Log fallback bottoms out); clean styling from base CSS.
> - [ ] Code commented to teach the patterns; works immediately after `tauriel create` + `tauriel run`.
>
> **Outputs**: working todo app; in-memory state (no database).

### From `docs/specs/0.1/prd.md` - "Flow 1: Create and Run a New App"
<!-- source: docs/specs/0.1/prd.md#flow-1-create-and-run-a-new-app -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> 1. Developer runs `tauriel create myapp`; CLI scaffolds the todo template and runs `dart pub get`.
> 2. Developer runs `cd myapp && tauriel run`.
> 3. Server isolate starts (JIT, VM service on), binds `127.0.0.1` on an auto-assigned port; native window opens at the served URL.
> 4. Todo app renders from Trellis templates with HTMX 4 and selected components (or base CSS if the component fallback is used).

### From `docs/specs/0.1/prd.md` - "Decisions Log"
<!-- source: docs/specs/0.1/prd.md#decisions-log -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Component library: **decide and pin before vendoring** (candidate Web Awesome Core 3.x) | Old plan's Shoelace 2.x is superseded by Web Awesome Core 3.x (MIT); Web Awesome Pro components/themes/patterns/assets are excluded unless redistribution terms are explicitly accepted. Decision point: before FR11 vendoring starts. Fallback if verification fails: Shoelace 2.x accepted-as-frozen -> plain Trellis + base CSS only. Blocking only for FR11/FR12 vendoring work, not for core | Shoelace 2.x (superseded); Fluent UI; Material Web

## Deeper Context

- `docs/UBIQUITOUS_LANGUAGE.md#core-framework` - canonical terms for Command, Command Context, Event Bus, Page, IPC, Shell, Webview, Vendored assets, and App Config.
- `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md#testing` - project-level `dart test` and `dart analyze` command shapes.
- `templates/default/` - current default template asset ref; it is intentionally in scope for this story.

## Acceptance Scenarios

- [x] **S01 [OC01] [TI01,TI02,TI03] Valid create scaffolds a dependency-resolved project**
  - **Given** a valid Dart package name `myapp` and no existing `myapp/` directory
  - **When** the developer runs `tauriel create myapp`
  - **Then** `myapp/` contains `pubspec.yaml`, `pubspec_overrides.yaml` when pre-publication mode is active, `lib/main.dart`, `templates/`, and `web/`; the package name is substituted; `dart pub get` has been run or an actionable manual-run warning is printed; and next steps include `cd myapp` plus `tauriel run`

- [x] **S02 [OC04] [TI01] Invalid or existing target fails without partial output**
  - **Given** an invalid project name or an already existing target directory
  - **When** the developer runs `tauriel create <name>`
  - **Then** the CLI exits non-zero with a specific message for the invalid name or existing directory and does not leave a newly-created partial target directory behind

- [x] **S03 [OC02] [TI04] Todo CRUD flows through Command handlers and Trellis fragments**
  - **Given** the generated todo app is running against the S02-S06 runtime contracts
  - **When** the developer adds, toggles, and deletes todos through HTMX controls using `hx-post`
  - **Then** in-memory todo state changes and the visible list updates through Trellis-rendered fragments without a database or page-specific JavaScript command bridge

- [x] **S04 [OC02,OC03] [TI05,TI06] SSE refresh, named events, and permanent UI state are visible in the template**
  - **Given** the generated todo app contains enough todos to scroll, focus is inside the filter input, and that filter input is marked with `data-permanent`
  - **When** a todo command triggers list refresh behavior and a named-event badge counter update
  - **Then** the list refreshes via Tauriel's SSE/htmx runtime contract, the badge changes through a named stream action, and the filter input value, focus, and scroll position survive the morph

- [x] **S05 [OC01,OC03] [TI02,TI03,TI06] Scaffolded project is offline-runtime clean**
  - **Given** the developer is using the scaffold before Tauriel packages are published
  - **When** the generated project is inspected and dependencies are resolved
  - **Then** local Tauriel package path overrides are available, frontend references target vendored Tauriel assets, no CDN or npm runtime dependency is required, and stale HTMX 2 or Shoelace-as-current references are absent

## Structural Criteria

- [x] `tauriel create` remains a CLI-only story: no `tauriel run` orchestration, native shell startup, or build packaging behavior is implemented here.
- [x] The default template remains an in-memory demo fixture: no database, persistence layer, or app-specific storage abstraction is introduced.
- [x] Automated tests cover create success, create rejection, template substitution, pre-publication path overrides, and template pattern presence.

## Scope & Boundaries

### Work Areas
- `apps/tauriel_cli/lib/src/commands/create_command.dart`
- `apps/tauriel_cli/bin/tauriel.dart`
- `apps/tauriel_cli/test/`
- `templates/default/pubspec.yaml`
- `templates/default/lib/main.dart`
- `templates/default/templates/`
- `templates/default/web/`

### What We're NOT Doing
- `tauriel run` orchestration - owned by S10; S08 only creates files compatible with that future command.
- Build packaging, app bundles, DMGs, signing, or Gatekeeper messaging - owned by S11.
- Database or persistence for todos - FR12 requires in-memory state only.
- New component-library selection - S08 consumes the S05/FR11 decision or uses the base-CSS fallback.
- Custom JavaScript-to-native bridge - Tauriel IPC remains HTMX + SSE over localhost HTTP.

## Architecture Decision

**Approach**: Treat `templates/default/` as the executable starter-app fixture and make `tauriel create` a deterministic template copier/substituter that runs `dart pub get`.
**Why this over alternatives**: A real template fixture proves the same files developers receive, while a code generator or synthetic demo would duplicate framework behavior and drift from S10/S11 consumers.

## Technical Overview

`CreateCommand` should validate input, create the target from `templates/default/`, substitute the package name, optionally emit `pubspec_overrides.yaml` for local workspace packages, and run `dart pub get`. The template itself should demonstrate framework patterns using the post-S06 runtime APIs: top-level setup/server-isolate shape, commands for todo mutations, Trellis pages/fragments, and SSE-driven refresh/named updates through Tauriel browser assets. The generated project is the integration fixture later used by `tauriel run` and `tauriel build`, but those commands remain out of scope here.

## Code Patterns & External References

```
# type | path#anchor or url | why needed (intent)
file   | apps/tauriel_cli/lib/src/commands/create_command.dart#CreateCommand | CLI command surface for create validation, copy, pub-get, and messages
file   | apps/tauriel_cli/bin/tauriel.dart#main | CommandRunner registration pattern
file   | apps/tauriel_cli/pubspec.yaml | CLI dependencies and test package baseline
file   | templates/default/lib/main.dart#main | Current template entrypoint to promote into the todo fixture
file   | templates/default/pubspec.yaml | Current generated package metadata and dependency surface
file   | templates/default/web/index.html | Current frontend asset references that must align with rebooted v0.1 assets
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp | app command, emit, event, handler, and serve surface
file   | packages/tauriel_core/lib/src/response.dart#HtmlResponse | fragment response shape for command-driven HTMX updates
file   | packages/tauriel_components/assets/VENDORS.md | vendored asset pin registry and stale asset references
```

## Constraints & Gotchas

- **Critical**: No CDN, npm, Node, or Flutter dependency in generated runtime artifacts - use vendored Tauriel assets and Dart packages only.
- **Constraint**: `templates/` are copied wholesale, while `web/` and framework assets must stay compatible with the S05 resolver/enumeration contract.
- **Avoid**: Treating the current Shoelace references as authoritative - the rebooted PRD makes Web Awesome/base CSS fallback the current decision path.
- **Constraint**: The generated app must use a top-level setup/app-construction shape compatible with server-isolate construction from ADR-001.
- **Avoid**: Implementing server-side CSRF validation in this story - S06 owns validation, while S08 demonstrates client/template compatibility with the existing runtime glue.

## Implementation Plan

### Implementation Tasks

- [x] **TI01** Create command accepts only safe project names and protects existing paths
  - Validate Dart package names before filesystem writes; reject existing target directories before creating any files; keep messages actionable through `Command.usageException` or the existing CLI error path.
  - **Verify**: `dart test apps/tauriel_cli --name "create rejects invalid package names and existing directories without partial output"` asserts invalid names, existing directories, non-zero exit behavior, and no partial target directory.

- [x] **TI02** Scaffold output is generated from the default template with package-name substitution
  - Copy `templates/default/` into the target, substitute package/display placeholders in `pubspec.yaml`, `lib/main.dart`, template files, and web metadata, then run `dart pub get` from the generated project.
  - **Verify**: `dart test apps/tauriel_cli --name "create copies default template substitutes package name and runs dart pub get"` asserts generated `pubspec.yaml`, `lib/main.dart`, `templates/`, `web/`, substituted `myapp`, pub-get invocation, and next-step output containing `cd myapp` and `tauriel run`.

- [x] **TI03** Pre-publication scaffolds resolve local Tauriel packages
  - Support the PRD-required pre-publish/CI path by emitting `pubspec_overrides.yaml` with local `tauriel_core`, `tauriel_ffi`, and `tauriel_components` path dependencies when the workspace packages are not expected to resolve from pub.dev.
  - **Verify**: `dart test apps/tauriel_cli --name "create emits local Tauriel path overrides before publication"` asserts `pubspec_overrides.yaml` names `tauriel_core`, `tauriel_ffi`, and `tauriel_components` with local `path:` entries.

- [x] **TI04** Default template exposes todo CRUD through Command handlers and Trellis fragments
  - Shape `templates/default/lib/main.dart` and `templates/default/templates/` around in-memory todos, `hx-post` controls, Command handlers, and shared Trellis rendering for full Page and fragment responses.
  - **Verify**: `dart test apps/tauriel_cli --name "default template demonstrates todo crud commands and Trellis fragments"` asserts add, toggle, and delete command flows update in-memory state and return HTML fragments containing the expected todo item/list state.

- [x] **TI05** Default template demonstrates refresh and named SSE updates with permanent UI state
  - Use the S04/S05 runtime contract to show `app.refresh()` list updates, a named-event badge counter, and a filter/control marked `data-permanent` whose value, focus, and scroll context survive morph refresh.
  - **Verify**: `dart test apps/tauriel_cli --name "default template includes refresh named sse badge focus scroll and data-permanent filter"` asserts template/runtime fixture output contains `data-permanent`, named SSE badge wiring, enough list content to exercise scroll preservation, focusable filter markup, and a command path that emits refresh plus badge update behavior.

- [x] **TI06** Template frontend uses vendored Tauriel assets without stale runtime references
  - Align `templates/default/web/` with `tauriel.js`, base CSS, the HTMX 4 htmax bundle, and the selected component assets or base-CSS fallback; remove CDN, npm, HTMX 2, and Shoelace-as-current references.
  - **Verify**: `rg -n "https?://|unpkg|cdn|npm|htmx.min.js|shoelace|HTMX 2|Shoelace" templates/default` returns no stale runtime references.

- [x] **TI07** Create/template workflow is covered by CLI and fixture validation tests
  - Add focused tests under `apps/tauriel_cli/test/` that exercise successful create, rejection paths, package substitution, local overrides, template pattern presence, and generated-project dependency resolution boundaries.
  - **Verify**: `dart test apps/tauriel_cli && dart analyze apps/tauriel_cli templates/default` passes and the test names cover create success, create rejection, template substitution, local overrides, and todo-template patterns.

### Testing Strategy

- Use temporary directories for create-command tests so success and failure paths can assert filesystem effects without touching the repository root.
- Mock or wrap the `dart pub get` process invocation where needed, but keep one generated-project dependency-resolution smoke test if the local workspace allows it.
- Template behavior can be tested through Dart fixtures and rendered HTML assertions; persistent browser/E2E coverage belongs to later run-mode validation.

### Validation


### Execution Contract


## Final Validation Checklist


## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see `data-contract.md` (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see `automation-mode.md`. Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

- **Title**: Prime SSE connections before broadcast events
  - **Description**: Subscribe to the Event Bus, emit an immediate valid SSE comment, and disable Shelf output buffering before forwarding named frames.
  - **Rationale**: Live browser validation exposed that headers alone did not activate the HTMX 4 reader before the first broadcast, so the starter's refresh and badge events were lost even though direct Event Bus tests passed.
  - **Traced from**: TI05
  - **Date**: 2026-07-10
