# Release Readiness and Docs

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S13

## Feature Overview and Goal

**Intent**: Make the v0.1 public release surface honest, independently usable, and aligned with the rebooted PRD before anyone follows the docs or publishes packages.

**Expected Outcomes**

- [OC01] A Dart developer can follow the README quick-start and understand the v0.1 create/run/build path, macOS requirements, and Gatekeeper first-launch contract.
- [OC02] Public docs and package metadata describe the rebooted v0.1 stack without stale HTMX 2.x or Shoelace-as-current claims.
- [OC03] The release checklist proves every v0.1 launch criterion with evidence or a named blocking dependency from S08, S10, S11, or S12.
- [OC04] Early-adopter validation has a clear script and feedback capture path that can be run by a non-author before declaring v0.1 done.

## Required Context

### From `docs/specs/0.1/plan.json` – "Story S13"
<!-- source: docs/specs/0.1/plan.json#stories.S13 -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> "id": "S13",
> "name": "Release readiness and docs",
> "phase": "P4",
> "wave": "W9",
> "dependsOn": ["S08", "S10", "S11", "S12"],
> "parallel": false,
> "risk": "medium",
> "scope": "Bring the v0.1 release surface into alignment with the rebooted PRD: README quick-start, package descriptions and publish readiness, stale frontend-version docs, Trellis companion package publish precondition, launch-criteria verification, and early-adopter validation instructions. Excludes implementing missing product features; those stay in their owning stories.",
> "sourceRefs": ["REQ-001", "Launch Criteria", "prd.md#executive-summary", "prd.md#moscow-prioritization", "docs/ROADMAP.md", "docs/PRODUCT-BACKLOG.md"],
> "assetRefs": ["README.md", "docs/PRODUCT.md", "docs/ARCHITECTURE.md", "docs/STACK.md", "docs/DECISIONS.md"],
> "notes": "This story should remove or explicitly qualify stale HTMX 2.x and Shoelace language in docs once S05 resolves the component-library pin path."

### From `docs/specs/0.1/plan.json` – "Dependency Handoff"
<!-- source: docs/specs/0.1/plan.json#stories -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> S08 FIS: `docs/specs/0.1/s08-create-command-and-todo-template.md`. S08 owns `tauriel create <name>` and the default todo template.
>
> S10 FIS: `docs/specs/0.1/s10-run-command-and-hot-reload.md`. S10 owns `tauriel run`, hot reload, CSRF key persistence across restarts, reload status output, and clean Ctrl+C shutdown.
>
> S11 FIS: `docs/specs/0.1/s11-build-packaging-workflow.md`. S11 owns `tauriel build`, .app/.dmg packaging, resolver-enumerated assets, dylib signing, output path/size reporting, macOS tooling errors, cleanup, and Gatekeeper build-output messaging.
>
> S12 FIS: `docs/specs/0.1/s12-ios-feasibility-spike.md`. S12 owns the iOS go/no-go/defer roadmap decision; FR14 gates the roadmap, not the v0.1 release.

### From `docs/specs/0.1/plan.json` – "Shared Decision Applying to S13"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> PRD reboot wins over stale older docs: S05 and S13 must follow the rebooted PRD and ADRs when README, STACK, or ARCHITECTURE still mention HTMX 2.x or Shoelace as current defaults.

### From `docs/specs/0.1/plan.json` – "Binding Constraints"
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

### From `docs/specs/0.1/prd.md` – "Executive Summary Launch Criteria"
<!-- source: docs/specs/0.1/prd.md#executive-summary -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Success Metrics** (launch criteria - required to declare v0.1 done):
> - Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`) - precondition: `trellis_shelf`/`trellis_dev` published to pub.dev first (coordinated Trellis release; pub.dev rejects path/git dependencies).
> - `tauriel create` -> `tauriel run` -> `tauriel build` produces a working macOS .app + .dmg.
> - Todo-list demo app exercises commands, SSE push (including `app.refresh()`), Trellis templates, HTMX 4, and the selected component library when pinned (or base-CSS-only styling if the component-pin fallback bottoms out - see Decisions Log).
> - Dev-mode hot reload works: template/CSS edits visible in under 2 seconds without restart; Dart code changes applied via reload or automatic server-isolate restart.
> - Core behaviors covered by automated tests (routing, command dispatch, SSE bus, CSRF enforcement, asset resolution); `dart analyze` and the test suite pass clean.
> - FR13 dev-loop spike concluded with a recorded outcome; FR14 iOS spike concluded **or explicitly deferred with a recorded roadmap decision** (FR14's outcome gates the roadmap, never the v0.1 release).
> - README quick-start sufficient for independent setup.
> - **Post-launch validation**: at least one non-author early adopter creates and builds an app from the README; DX pain points collected to prioritize v0.2.

### From `docs/specs/0.1/prd.md` – "MoSCoW P0/P1 Release Boundary"
<!-- source: docs/specs/0.1/prd.md#moscow-prioritization -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> ### Must Have (P0) - MVP blockers
> - FR1 app lifecycle & isolate boundary; FR2 command system; FR3 SSE bus & push vocabulary; FR4 Trellis rendering; FR5 asset resolution; FR6 macOS shell; FR7 security baseline; FR8 create; FR9 run + hot reload (template/CSS + restart fallback); FR10 build; FR11 vendored bundle; FR12 todo template (launch-criteria demo + FR8 dependency); FR13 dev-loop spike.
> - Packages published to pub.dev (after the coordinated Trellis release - see Dependencies); README quick-start sufficient for independent setup.
> - Automated tests for core behaviors; clean analyze.
>
> ### Should Have (P1)
> - FR14 iOS feasibility spike (gates roadmap, not release).
> - FR9 VM-service fast-path reload (pending FR13 outcome).
> - `AppConfig` full surface (US09); API reference docs beyond the quick-start; pub.dev listing polish (scores, examples).

### From `docs/ROADMAP.md` – "Phase 1: v0.1 - macOS MVP"
<!-- source: docs/ROADMAP.md#phase-1-v01--macos-mvp -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Success Criteria:**
> - [ ] Packages published to pub.dev (`tauriel_core`, `tauriel_ffi`, `tauriel_components`, `tauriel_cli`) - after the coordinated Trellis SDK release
> - [ ] `tauriel create` -> `run` -> `build` produces a working macOS .app + .dmg
> - [ ] Todo-list demo exercises commands, SSE push (incl. `app.refresh()`), Trellis templates, HTMX 4, pinned component library
> - [ ] Dev-mode hot reload works (template/CSS instant; Dart reload or isolate-restart fallback)
> - [ ] Core behaviors test-covered; `dart analyze` clean
> - [ ] Dev-loop spike concluded; iOS feasibility spike concluded or deferred with a recorded roadmap decision
> - [ ] README quick-start sufficient for independent setup
> - [ ] >=1 non-author early adopter creates and builds an app from the README

### From `docs/PRODUCT-BACKLOG.md` – "REQ-001"
<!-- source: docs/PRODUCT-BACKLOG.md#validated -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | REQ-001 | v0.1 MVP (rebooted 2026-06-12) - create/run/build macOS app with commands, SSE push, Trellis templates, HTMX 4, dev hot reload | Must | US01-US16 (see PRD) | In Progress |

### From `docs/specs/0.1/prd.md` – "Dependencies"
<!-- source: docs/specs/0.1/prd.md#dependencies -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | `trellis_shelf` v0.8.0 (unpublished companion package) | CSRF middleware, security headers, HTMX-aware rendering - replaces planned in-house work; pre-release API risk. **Must be published to pub.dev before `tauriel_core` can publish** (pub.dev rejects path/git deps) |
> | `trellis_dev` v0.8.0 (unpublished companion package) | Dev-mode SSE browser reload - part of the FR9 hot-reload stack. Same pub.dev publish precondition as `trellis_shelf` |
> | HTMX 4.0.0-beta4 / htmax bundle (BSD-0-Clause) | Frontend wire library incl. fetch-based SSE and idiomorph; pinned exactly; upgrade-check before final |
> | Component library (Web Awesome Core 3.x candidate) | UI components - **decision to pin before vendoring** (see Decisions Log); Pro assets excluded unless redistribution terms are explicitly accepted |

### From `README.md` – "Known Stale Frontend References"
<!-- source: README.md#how-it-works -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> README currently says: "HTMX + Shoelace" and "`tauriel_components` | Vendored HTMX 2.x + Shoelace 2.x + base CSS".

### From `docs/ARCHITECTURE.md` – "Known Stale Frontend References"
<!-- source: docs/ARCHITECTURE.md#key-components -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Architecture currently says: "`tauriel_components` | Vendored frontend assets: HTMX 2.x, Shoelace 2.x, base CSS" and "`default` template | Starter todo-list app demonstrating commands, SSE, HTMX, Shoelace."

### From `docs/STACK.md` – "Known Stale Frontend References"
<!-- source: docs/STACK.md#frameworks--libraries -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Stack currently says: "HTMX | 2.x (vendored)" and "Shoelace | 2.x (vendored)".

### From `docs/DECISIONS.md` – "Known Stale Frontend References"
<!-- source: docs/DECISIONS.md#still-current -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> Decisions currently says: "Vendored frontend assets: HTMX + Shoelace bundled in `tauriel_components`; no CDN, no runtime internet."

## Deeper Context

- `docs/PRODUCT.md#success-metrics` - high-level launch criteria and post-launch validation wording to keep consistent with the PRD.
- `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md#code-quality` - `dart analyze` and test command shapes for release-checklist validation.
- `docs/specs/0.1/s08-create-command-and-todo-template.md` - existing S08 FIS path for create/template evidence handoff.
- `docs/specs/0.1/s10-run-command-and-hot-reload.md` - existing S10 FIS path for run/hot-reload evidence handoff.
- `docs/specs/0.1/s11-build-packaging-workflow.md` - existing S11 FIS path for build/packaging evidence handoff.
- `docs/specs/0.1/s12-ios-feasibility-spike.md` - existing S12 FIS path for iOS roadmap decision evidence handoff.

## Acceptance Scenarios

- [ ] **S01 [OC01] [TI02] README quick-start works as the independent setup path**
  - **Given** a Dart developer on macOS with no local project knowledge
  - **When** they follow the README from prerequisites through `tauriel create myapp`, `tauriel run`, and `tauriel build`
  - **Then** the README states the required commands, v0.1 macOS support, no Node/npm/CDN runtime dependency, and the Gatekeeper right-click Open or quarantine-clearing first-launch contract

- [ ] **S02 [OC02] [TI03,TI04] Public docs use the rebooted frontend contract**
  - **Given** the README, product docs, architecture docs, stack docs, decisions registry, and package descriptions are inspected
  - **When** the current frontend stack is described
  - **Then** unqualified current-state references to HTMX 2.x or Shoelace are absent, HTMX 4 htmax `4.0.0-beta4` is named where version specificity matters, and the component-library state is described as pinned by S05 or base-CSS fallback rather than Shoelace-as-current

- [ ] **S03 [OC03] [TI01,TI05] Launch criteria are evidence-tracked, not asserted**
  - **Given** S08, S10, S11, and S12 have FIS handoff paths but their release evidence may still be incomplete
  - **When** the release-readiness checklist is generated
  - **Then** each PRD and Roadmap v0.1 criterion is mapped to evidence, a command to run, or an unresolved owning story, including NFR thresholds for startup `< 2 s`, command response `< 50 ms`, SSE delivery `< 100 ms`, reload/restart timing, and binary+dylib `< 15 MB`; the checklist does not mark S10/S11-dependent run/build gates as complete without evidence from those stories

- [ ] **S04 [OC02,OC03] [TI04,TI05] Package publish readiness is explicit about the Trellis precondition**
  - **Given** pub.dev publication requires publishable package metadata and no path/git dependencies in published packages
  - **When** package metadata and release checklist entries are reviewed
  - **Then** the Tauriel package descriptions match the rebooted stack, `trellis_shelf` and `trellis_dev` publication are named as preconditions before Tauriel package publishing, and dry-run publish checks are listed as release gates rather than silently assumed complete

- [ ] **S05 [OC04] [TI06] Early-adopter validation can be run by a non-author**
  - **Given** v0.1 release gates have implementation evidence or named blockers
  - **When** a non-author early adopter follows the validation instructions
  - **Then** they can create, run, build, first-launch the app on macOS, and record DX feedback without relying on undocumented maintainer knowledge

## Structural Criteria

- [ ] S13 does not implement missing product behavior from S08, S10, S11, or S12; it documents evidence and blockers only.
- [ ] Docs do not declare v0.1 launch-ready while S10/S11 run/build contracts or their evidence remain unresolved.
- [ ] Stale frontend references are either removed or explicitly historical/superseded; no current docs imply HTMX 2.x or Shoelace 2.x is the rebooted v0.1 default.
- [ ] Public docs preserve hard constraints: pure Dart, no Flutter, no Node/npm runtime dependency, no CDN runtime dependency, no custom JS-native bridge, `127.0.0.1` binding, and CSRF on all mutating requests.

## Scope & Boundaries

### Work Areas
- `README.md`
- `docs/specs/0.1/release-readiness.md`
- `docs/PRODUCT.md`, `docs/ROADMAP.md`, and `docs/PRODUCT-BACKLOG.md`
- `docs/ARCHITECTURE.md`, `docs/STACK.md`, and `docs/DECISIONS.md`
- Package pubspecs: `packages/tauriel_core/pubspec.yaml`, `packages/tauriel_ffi/pubspec.yaml`, `packages/tauriel_components/pubspec.yaml`, `apps/tauriel_cli/pubspec.yaml`
- Early-adopter validation instructions and feedback capture artifact

### What We're NOT Doing
- Implementing `tauriel create`, `tauriel run`, `tauriel build`, the native shell, or the todo template - owned by S08/S10/S11 and their dependencies.
- Publishing packages to pub.dev - S13 prepares metadata/checklists and records the Trellis companion precondition; actual publication remains a release operation.
- Choosing or vendoring the component library - owned by S05/FR11; S13 documents the resolved pin or the base-CSS fallback.
- Running the iOS spike - owned by S12; S13 consumes its go/no-go/defer result for release readiness.
- Adding API reference docs beyond the README quick-start - PRD classifies that as P1 polish, not a v0.1 blocker.

## Architecture Decision

**Approach**: Treat release readiness as documentation and evidence reconciliation over existing story outputs, with one checklist artifact tying PRD launch criteria to commands, blockers, and dependency FIS paths.
**Why this over alternatives**: The PRD needs an honest release gate, while product implementation and spike evidence remain owned by their stories.

## Technical Overview

S13 is a final documentation pass, not a product implementation pass. The key deliverable is a release-readiness checklist that points to existing story evidence where available and names unresolved run/build blockers where S10/S11 are not yet complete. README and metadata changes should make the happy path usable, but must not overstate publication, component-library pinning, iOS readiness, or build availability before the owning stories provide proof.

## Code Patterns & External References

```
# type | path#anchor or path                                      | why needed
doc    | docs/specs/0.1/prd.md#executive-summary                 | Launch criteria and post-launch validation contract
doc    | docs/specs/0.1/prd.md#moscow-prioritization             | P0/P1 release boundary
doc    | docs/ROADMAP.md#phase-1-v01--macos-mvp                  | Roadmap success criteria to reconcile/check off
doc    | docs/PRODUCT-BACKLOG.md#validated                        | REQ-001 traceability
doc    | docs/specs/0.1/s08-create-command-and-todo-template.md   | Existing create/template handoff evidence path
doc    | docs/specs/0.1/s12-ios-feasibility-spike.md              | Existing iOS decision handoff evidence path
file   | README.md                                                | Public quick-start and distribution guidance
file   | docs/ARCHITECTURE.md                                     | Stale frontend/docs reconciliation surface
file   | docs/STACK.md                                            | Stack/version reconciliation surface
file   | docs/DECISIONS.md                                        | Current decision registry reconciliation surface
file   | packages/tauriel_components/pubspec.yaml                 | Stale package description surface
```

## Constraints & Gotchas

- **ASSUMPTION**: S10 and S11 now have FIS handoff paths, but release readiness must still mark their gates unresolved until those stories provide implementation evidence.
- **Constraint**: `trellis_shelf` and `trellis_dev` must publish before Tauriel packages that depend on them can publish; checklist and README must not imply Tauriel publication is unblocked before that.
- **Avoid**: Replacing stale Shoelace text with Web Awesome as a done decision unless S05/FR11 has actually resolved and vendored it; use "selected component library when pinned" or "base-CSS fallback" where unresolved.
- **Critical**: No npm means no project/app/runtime dependency; the PRD allows `npx htmx.org@next upgrade-check` only as maintainer tooling before HTMX final.
- **NOTICED**: `docs/DECISIONS.md` still says CSRF is validated on POST; the rebooted PRD requires all mutating non-GET/HEAD/OPTIONS methods. S13 should reconcile that doc wording, not change security behavior.
- **Constraint**: Release readiness aggregates NFR evidence from owning stories rather than re-measuring from scratch: startup S07, command latency S02, SSE latency S04/S05, reload/restart S09/S10, binary size S11.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Release-readiness checklist maps every launch criterion to evidence or blocker
  - Create or update a v0.1 checklist under `docs/specs/0.1/` with rows for PRD/ROADMAP launch criteria, NFR thresholds, owning story, evidence path/command, and status; cite S02/S04/S07/S08/S10/S11/S12 FIS paths and keep gates unresolved until implementation evidence exists.
  - **Verify**: `rg -n "Launch criterion|Owning story|Evidence|Blocker|S02|S04|S07|S08|S10|S11|S12|< 2 s|< 50 ms|< 100 ms|< 15 MB|trellis_shelf|trellis_dev" docs/specs/0.1/release-readiness.md`

- [ ] **TI02** README quick-start is sufficient for independent create/run/build setup
  - Cover prerequisites, install/use command shape, `tauriel create myapp`, `tauriel run`, `tauriel build`, macOS v0.1 support, first-launch Gatekeeper handling, and no Node/npm/CDN runtime dependency; do not claim unavailable commands are complete before their stories are done.
  - **Verify**: `rg -n "tauriel create myapp|tauriel run|tauriel build|Dart SDK|macOS|Gatekeeper|right-click|Node|npm|CDN" README.md`

- [ ] **TI03** Product, roadmap, and backlog docs align with v0.1 launch and validation semantics
  - Keep REQ-001 and v0.1 success criteria traceable to the rebooted PRD; add or preserve early-adopter validation as a pre-release/post-launch gate without marking it complete prematurely.
  - **Verify**: `rg -n "REQ-001|README quick-start|early adopter|DX feedback|create.*run.*build|iOS.*deferred|roadmap decision" docs/PRODUCT.md docs/ROADMAP.md docs/PRODUCT-BACKLOG.md docs/specs/0.1/release-readiness.md`

- [ ] **TI04** Stale frontend-version docs are reconciled to the rebooted contract
  - Update `README.md`, `docs/ARCHITECTURE.md`, `docs/STACK.md`, `docs/DECISIONS.md`, and package descriptions so current v0.1 wording uses HTMX 4 htmax and a selected/pending component library or base-CSS fallback; historical/superseded mentions must be qualified.
  - **Verify**: `! rg -n "HTMX 2\\.x|Shoelace 2\\.x|HTMX \\+ Shoelace|HTMX, Shoelace|Shoelace \\(vendored\\)" README.md docs/ARCHITECTURE.md docs/STACK.md docs/DECISIONS.md packages/tauriel_components/pubspec.yaml`

- [ ] **TI05** Package metadata and publish gates are explicit
  - Ensure published package pubspec descriptions match the rebooted stack and checklist entries include package publish dry-runs plus the Trellis companion package precondition; root workspace remains unpublished.
  - **Verify**: `rg -n "description:|repository:|issue_tracker:|topics:|publish_to: none|dart pub publish --dry-run|trellis_shelf|trellis_dev" pubspec.yaml packages/tauriel_core/pubspec.yaml packages/tauriel_ffi/pubspec.yaml packages/tauriel_components/pubspec.yaml apps/tauriel_cli/pubspec.yaml docs/specs/0.1/release-readiness.md`

- [ ] **TI06** Early-adopter validation instructions are runnable and capture feedback
  - Provide a concise non-author validation script/checklist covering create, run, build, first launch, no-internet/runtime expectation, and feedback capture fields for blockers, confusing docs, and DX pain points.
  - **Verify**: `rg -n "Early-adopter validation|non-author|create|run|build|first launch|feedback|DX pain|blocker|no internet" docs/specs/0.1/release-readiness.md README.md`

- [ ] **TI07** Release docs preserve hard product constraints
  - Audit public docs touched by S13 for pure Dart, no Flutter, no Node/npm runtime, no CDN runtime, HTMX/SSE over localhost as IPC, loopback-only binding, and transport-independent CSRF wording.
  - **Verify**: `rg -n "pure Dart|No Flutter|no Node|no npm|no CDN|HTTP.*IPC|SSE.*IPC|127\\.0\\.0\\.1|CSRF.*mutating" README.md docs/PRODUCT.md docs/ARCHITECTURE.md docs/STACK.md docs/DECISIONS.md docs/specs/0.1/release-readiness.md`

### Testing Strategy

- [TI01-TI07] This is documentation and metadata work; use targeted `rg` checks for prescribed release wording plus `dart analyze` after pubspec edits to catch invalid workspace metadata.

### Validation

- [TI05,TI07] Run `dart pub get` and `dart analyze` after pubspec metadata edits. Package publish dry-runs can remain checklist gates if blocked by unpublished Trellis companion packages or incomplete S10/S11 implementation evidence.

### Execution Contract

- [TI01] Create the release checklist before broad doc edits so every subsequent wording change traces to a launch criterion, dependency blocker, or early-adopter validation step.

## Final Validation Checklist

- [ ] `rg -n "HTMX 2\\.x|Shoelace 2\\.x|HTMX \\+ Shoelace|HTMX, Shoelace|Shoelace \\(vendored\\)" README.md docs/ARCHITECTURE.md docs/STACK.md docs/DECISIONS.md packages/tauriel_components/pubspec.yaml` returns no unqualified current-state stale frontend references.
- [ ] `rg -n "S10|S11|unresolved|blocked|pending|evidence" docs/specs/0.1/release-readiness.md` shows run/build gates are not silently marked complete before S10/S11 implementation evidence exists.
- [ ] `rg -n "US09|US14|AppConfig|app.use|deferred|P1|P2" docs/specs/0.1/release-readiness.md docs/specs/0.1/plan.json docs/specs/0.1/s01-runtime-lifecycle-and-transport-seam.md` shows full AppConfig polish and middleware customization are explicitly tracked rather than lost.

## Implementation Observations

> _Managed by exec-spec post-implementation - append-only. Tag semantics: see [`data-contract.md`](data-contract.md) (FIS Mutability Contract, tag definitions). AUTO_MODE assumption-recording: see [`automation-mode.md`](automation-mode.md). Spec authors: leave this section empty._

Discovered Requirements entries use this shape:

- **Title**: short imperative phrase
- **Description**: 1-2 sentences on the discovered requirement
- **Rationale**: why it was missed in original spec
- **Interpretation** (AUTO_MODE only): the conservative interpretation chosen and why
- **Traced from**: task ID where the discovery occurred
- **Date**: YYYY-MM-DD

_No observations recorded yet._
