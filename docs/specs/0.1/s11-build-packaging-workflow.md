# Build Packaging Workflow

**Plan**: docs/specs/0.1/plan.json
**Story-ID**: S11

## Feature Overview and Goal

**Intent**: Let Dart developers produce a shareable macOS Tauriel app without manual packaging work or hidden runtime dependencies.

**Expected Outcomes**

- [OC01] Developers can run `tauriel build` inside a Tauriel project and receive a macOS `.app` plus `.dmg` under `build/`, with path and size reported.
- [OC02] The packaged app is self-contained for the same host architecture: AOT executable, copied templates, resolver-enumerated web/framework assets, and the correct signed webview dylib.
- [OC03] Production packaging preserves v0.1 macOS distribution constraints: ad-hoc signing by default, macOS 12 bundle metadata, no hot reload, debug/inspector disabled, and Gatekeeper first-launch guidance in build output.
- [OC04] Invalid build attempts fail with actionable messages and leave no orphan or partial artifacts.

## Required Context

### From `docs/specs/0.1/plan.json` - "Story S11"
<!-- source: docs/specs/0.1/plan.json#stories.S11 -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> "id": "S11",
> "name": "Build packaging workflow",
> "phase": "P3",
> "wave": "W7",
> "dependsOn": ["S05", "S07", "S08", "S10"],
> "parallel": false,
> "risk": "high",
> "scope": "Make `tauriel build` compile the app AOT, assemble a macOS `.app`, copy templates and resolver-enumerated assets, include and re-sign the correct webview dylib, generate a `.dmg`, report output path/size, handle missing macOS tooling and Ctrl+C cleanup, and preserve the documented v0.1 Gatekeeper distribution contract. Excludes publish/readme polish beyond build-output messages.",
> "sourceRefs": ["FR10", "US08", "prd.md#fr10-cli--tauriel-build", "prd.md#flow-2-build-and-distribute", "prd.md#edge-cases"],
> "assetRefs": ["docs/adrs/002-native-library-distribution.md", "docs/adrs/003-asset-resolution-strategy.md"]

### From `docs/specs/0.1/plan.json` - "S11 Dependency Handoff"
<!-- source: docs/specs/0.1/plan.json#stories -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> S05 `docs/specs/0.1/s05-asset-resolver-and-frontend-bundle.md`: Provides the composite asset resolver, asset enumeration for build, and browser runtime assets. S11 consumes resolver enumeration instead of rediscovering package layouts.
>
> S07 `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md`: Provides the macOS webview C dylib package layout, host-architecture selection behavior, debug/production shell behavior, and dylib load diagnostics. S11 consumes those dylibs for bundle copy and re-signing.
>
> S08 `docs/specs/0.1/s08-create-command-and-todo-template.md`: Provides the generated Tauriel project/template fixture that `tauriel build` packages.
>
> S10 `docs/specs/0.1/s10-run-command-and-hot-reload.md`: Owns project detection, dev-mode run conventions, VM-service/restart behavior, CSRF-key preservation across restarts, and clean Ctrl+C shutdown for `tauriel run`. S11 consumes project-detection and CLI convention handoff only; build packaging must not change run-mode behavior.

### From `docs/specs/0.1/plan.json` - "S11 Shared Decisions"
<!-- source: docs/specs/0.1/plan.json#sharedDecisions -->
<!-- extracted: 2026-06-12 (plan.json untracked in worktree) -->
> Shelf Handler remains the seam: S01 produces one transport-blind Shelf Handler; S02-S06, S10-S12 must consume that handler without adding socket-specific assumptions or a custom transport interface.
>
> Assets and templates use separate resolution paths: S05 owns the asset resolver and build enumeration contract; S03 owns Trellis template loading and must not use Trellis AssetLoader for AOT production.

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

### From `docs/specs/0.1/prd.md` - "US08"
<!-- source: docs/specs/0.1/prd.md#user-stories -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> US08 | As a developer, I want to build a distributable macOS app | `tauriel build` produces an .app bundle + .dmg containing the AOT binary, signed dylibs, templates, and web assets; the .app runs on another Mac of the same architecture | Must / P0

### From `docs/specs/0.1/prd.md` - "FR10: CLI - `tauriel build`"
<!-- source: docs/specs/0.1/prd.md#fr10-cli--tauriel-build -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Compile and package the app for macOS distribution.
>
> **Acceptance Criteria**:
> - [ ] `dart compile exe` produces the AOT binary.
> - [ ] The signed `libwebview.dylib` for the target architecture is copied into the bundle (`Contents/Frameworks/` or `Resources/`) and re-signed with the app identity (ADR-002). Default identity: ad-hoc (`codesign -s -`); a real Developer ID is optional via flag. Distribution signing/notarization stays manual and out of scope.
> - [ ] `web/` and framework assets are bundled into `Contents/Resources/` by iterating the FR5 resolver chain; `templates/` is copied wholesale into `Contents/Resources/` as a named exception (templates ride Trellis's `FileSystemLoader`, not the resolver chain - ADR-003).
> - [ ] `.app` bundle generated with `Info.plist` (CFBundleIdentifier, CFBundleName, CFBundleVersion, CFBundleExecutable, LSMinimumSystemVersion 12.0); `.dmg` generated; output in `build/` with path and size printed.
> - [ ] The built .app launches and serves templates/assets correctly on a machine without Dart installed (same architecture). v0.1 distribution contract: an ad-hoc-signed app transferred to another Mac is quarantined by Gatekeeper - the recipient must right-click -> Open (or clear the quarantine attribute) on first launch; `tauriel build` output and the README state this until notarization lands.
> - [ ] Production mode in the built app: debug/inspector off, generic error responses, AOT (hot reload absent by nature).
> - [ ] Actionable error if required macOS tooling (e.g. `codesign`) is missing.
>
> **Inputs / Outputs**:
> - **Inputs**: project source; build flags.
> - **Outputs**: `build/<App>.app` + `build/<App>.dmg`.
>
> **Validation**: refuses to build outside a Tauriel project.
>
> **Error Handling**: Ctrl+C during build cleans up partial artifacts; signing failure reported with remediation steps.

### From `docs/specs/0.1/prd.md` - "FR5: Asset Serving & Resolution"
<!-- source: docs/specs/0.1/prd.md#fr5-asset-serving--resolution -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Description**: Composite `AssetResolver` in `tauriel_core` per ADR-003 - an ordered chain that serves app assets (`web/`) and framework assets (`tauriel_components`) identically in dev and production, and enumerates assets for `tauriel build`.
>
> - [ ] `tauriel build` bundles `web/` and framework assets by iterating the same resolver chain - no separate copy logic for assets; `templates/` is the named exception, copied wholesale (FR10, ADR-003).

### From `docs/specs/0.1/prd.md` - "Flow 2: Build and Distribute"
<!-- source: docs/specs/0.1/prd.md#flow-2-build-and-distribute -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> 1. Developer runs `tauriel build`.
> 2. CLI compiles AOT, assembles the .app (binary + signed dylib + templates + web assets + Info.plist), generates the .dmg, prints path and size.
> 3. Recipient opens the .dmg, drags the app to Applications, and right-click -> Opens it on first launch (Gatekeeper quarantine on ad-hoc-signed apps - the documented v0.1 contract until notarization lands) - no Dart, no internet required.

### From `docs/specs/0.1/prd.md` - "Edge Cases"
<!-- source: docs/specs/0.1/prd.md#edge-cases -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> | Template missing in production bundle | Explicit 500 (debug names the search path) - never a blank page | Rebuild; wholesale `templates/` copy in `tauriel build` prevents drift |
> | Recipient's Mac blocks the ad-hoc-signed app (Gatekeeper) | Expected for v0.1: quarantined first launch | Right-click -> Open (or clear quarantine attribute) - documented contract (FR10) |
> | Dylib blocked by Gatekeeper/quarantine on first run | Load error distinguishing signature/quarantine cause with remediation | ADR-002 smoke-test gate exists to prevent this shipping |
> | `tauriel run`/`build` outside a Tauriel project | Actionable error ("not a Tauriel project") | Developer runs `tauriel create` first |
> | Ctrl+C during `tauriel build` | Partial artifacts cleaned up | Re-run build |

### From `docs/adrs/002-native-library-distribution.md` - "Decision"
<!-- source: docs/adrs/002-native-library-distribution.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option A - webview C lib via `dart:ffi`, shipped as pre-built, codesigned, per-architecture dylibs inside `tauriel_ffi`.**
>
> - `tauriel run`: resolver loads the dylib from the pub cache - no Xcode CLI tools required.
> - `tauriel build`: copies the dylib into `Contents/Frameworks/` (or `Resources/`) and re-signs it with the app identity.
> - Dylib builds happen in Tauriel's CI (clang++, `-framework WebKit -framework Cocoa`), not on developer machines.

### From `docs/adrs/003-asset-resolution-strategy.md` - "Decision"
<!-- source: docs/adrs/003-asset-resolution-strategy.md#decision -->
<!-- extracted: 070e1fd04286d50dc9e74b09c1f178f11232e4d3 -->
> **Option D - composite `AssetResolver` in `tauriel_core`; Trellis templates via Trellis's own `TemplateLoader`.**
>
> - The same chain **enumerates assets for `tauriel build`** - bundling iterates resolvers, no separate copy logic.
> - Templates: `FileSystemLoader('templates/', devMode: true)` in dev (file-watch + cache invalidation = instant hot reload); `FileSystemLoader` over bundle Resources in prod. Trellis's `AssetLoader` is **not** used (JIT-only).

## Deeper Context

- `docs/specs/0.1/s05-asset-resolver-and-frontend-bundle.md` - S05 resolver enumeration and vendored asset contract consumed by S11.
- `docs/specs/0.1/s07-macos-webview-shell-and-dylibs.md` - S07 native dylib layout, architecture selection, and load diagnostics consumed by S11.
- `docs/specs/0.1/s08-create-command-and-todo-template.md` - S08 generated project/template fixture consumed by S11 build smoke tests.
- `docs/specs/0.1/s10-run-command-and-hot-reload.md` - S10 project-detection and CLI conventions consumed by S11 when executing.
- `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md#build` - baseline `dart compile exe` command shape.
- `docs/UBIQUITOUS_LANGUAGE.md#overloaded-terms` - canonical distinction between CLI `Build` and Dart AOT compile.

## Acceptance Scenarios

- [ ] **S01 [OC01,OC03] [TI01,TI02,TI03,TI06] Valid project build produces reported `.app` and `.dmg` outputs**
  - **Given** a valid Tauriel project created from the default template and all required macOS tools are available
  - **When** the developer runs `tauriel build`
  - **Then** the command exits successfully, writes `build/<App>.app` and `build/<App>.dmg`, and prints both output path and size plus the v0.1 Gatekeeper first-launch guidance.

- [ ] **S02 [OC02] [TI03,TI04,TI05] Bundle contents are self-contained and use S05/S07 handoff contracts**
  - **Given** S05 exposes resolver-enumerated app/framework assets and S07 exposes per-architecture signed `libwebview.dylib` files
  - **When** `tauriel build` assembles the macOS bundle
  - **Then** `Contents/MacOS/` contains the AOT executable, `Contents/Resources/` contains copied `templates/` plus resolver-enumerated `web/` and framework assets, and `Contents/Frameworks/` or `Contents/Resources/` contains the host-architecture `libwebview.dylib` re-signed with the selected identity.

- [ ] **S03 [OC02,OC03] [TI07] Built app launches in production mode without Dart or internet**
  - **Given** the built `.app` is copied to a same-architecture Mac without a Dart SDK installed and network access is disabled
  - **When** the recipient opens the app after satisfying Gatekeeper's expected v0.1 first-launch step
  - **Then** the app serves templates and assets from its bundle, production debug/inspector behavior is off, hot reload is absent, and missing template/assets failures are explicit rather than blank pages.

- [ ] **S04 [OC04] [TI01,TI08] Non-project and missing-tool builds fail before durable output**
  - **Given** the current directory is not a Tauriel project or required macOS tooling such as `codesign` or `.dmg` creation support is missing
  - **When** the developer runs `tauriel build`
  - **Then** the command fails with an actionable message naming the missing precondition and leaves no completed `.app` or `.dmg` in `build/`.

- [ ] **S05 [OC04] [TI05,TI08] Interrupted or failed signing build cleans up partial artifacts**
  - **Given** a build is interrupted with Ctrl+C or dylib/app signing fails
  - **When** the build command handles the interruption or signing error
  - **Then** temporary staging output is removed, final `build/<App>.app` and `build/<App>.dmg` are not left in a misleading success state, and signing failures include remediation steps.

## Structural Criteria

- [ ] `tauriel build` is a CLI packaging story only; it does not change dev-mode hot reload behavior owned by S10.
- [ ] Runtime and build asset manifests do not diverge; `web/` and framework assets are bundled from S05 resolver enumeration, while `templates/` remain a wholesale copy exception.
- [ ] App developers are not required to install Xcode CLI build dependencies beyond standard macOS signing tooling needed by `tauriel build`.
- [ ] README release polish remains out of scope for S11; S11 satisfies the Gatekeeper contract through build-output messages, while S13 owns release documentation alignment.
- [ ] Binary plus dylib size evidence covers the PRD hard ceiling `< 15 MB` and is reported for S13 release readiness.

## Scope & Boundaries

### Work Areas
- `apps/tauriel_cli/bin/tauriel.dart` command registration surface.
- `apps/tauriel_cli/lib/src/commands/` build command and shared CLI/project-detection helpers.
- `apps/tauriel_cli/test/` build command, bundle inspection, process failure, and fixture tests.
- macOS `.app` staging layout: `Contents/MacOS/`, `Contents/Resources/`, `Contents/Frameworks/`, and `Info.plist`.
- Asset/template bundling integration with S05 resolver enumeration and S08 generated project layout.
- `tauriel_ffi` native dylib packaging handoff from S07, including selected identity re-signing.

### What We're NOT Doing
- Release README polish - S11 scope excludes it; S13 owns release-readiness documentation.
- Distribution notarization or Developer ID onboarding - FR10 says Developer ID is optional and notarization remains manual/out of scope.
- Universal/fat binary output - v0.1 builds per host architecture; cross-arch/universal packaging is outside this story.
- Native dylib compilation pipeline - ADR-002 says dylibs are pre-built in Tauriel CI; S11 only copies and re-signs them.
- `tauriel run` hot reload behavior - S10 owns dev-mode orchestration and restart semantics.

## Architecture Decision

**Approach**: Implement `tauriel build` as CLI orchestration over existing Dart compile, S05 asset enumeration, S08 project layout, and S07 native dylib outputs, staging into a macOS bundle before `.dmg` creation.
**Why this over alternatives**: Reusing those handoff contracts prevents runtime/build drift, avoids app-developer native build tools, and keeps distribution packaging separate from dev-mode run behavior.

## Technical Overview

`BuildCommand` should validate it is running inside a Tauriel project, stage into a temporary build directory, compile the app entrypoint with `dart compile exe`, lay out `Contents/MacOS`, `Contents/Resources`, `Contents/Frameworks`, and `Info.plist`, then sign the executable, copied dylib, and app bundle before creating the `.dmg`. Asset packaging must call the S05 resolver enumeration surface for `web/` and framework assets; templates are copied wholesale from the project template path because Trellis production loading uses filesystem bundle resources. On success, move/rename only completed artifacts into `build/`; on failure or Ctrl+C, remove staging output before reporting.

## Code Patterns & External References

```
# type | path#anchor or url                                                        | why needed (intent)
file   | apps/tauriel_cli/bin/tauriel.dart#main                                    | CommandRunner registration pattern for adding `build`
file   | apps/tauriel_cli/lib/src/commands/create_command.dart#CreateCommand       | Existing args Command shape and usageException pattern
file   | apps/tauriel_cli/lib/src/commands/run_command.dart#RunCommand             | S10-owned project-detection and CLI convention surface when available
file   | apps/tauriel_cli/pubspec.yaml                                             | CLI dependencies, SDK, and test baseline
file   | packages/tauriel_core/lib/src/app.dart#TaurielApp.buildHandler            | Production smoke app serves through the shared Shelf Handler seam
file   | packages/tauriel_components/lib/src/asset_bundle.dart#AssetBundle         | Current vendored asset path surface; prefer S05 resolver output if replaced
file   | packages/tauriel_ffi/lib/src/ffi_shell.dart#FfiShell                      | Native shell production/debug behavior and dylib loader integration
file   | templates/default/pubspec.yaml                                            | Generated project dependency surface for build fixture
file   | templates/default/lib/main.dart#main                                      | Current app entrypoint fixture until S08 replaces it
doc    | docs/adrs/002-native-library-distribution.md#decision                     | Dylib copy/re-sign contract
doc    | docs/adrs/003-asset-resolution-strategy.md#decision                       | Resolver enumeration and template-copy contract
```

## Constraints & Gotchas

- **Critical**: Do not create a separate build-time asset manifest - S05's resolver enumeration is the build input for `web/` and framework assets.
- **Critical**: `templates/` are not resolver assets - copy them wholesale into bundle resources for Trellis production `FileSystemLoader`.
- **Constraint**: Default signing is ad-hoc via `codesign -s -`; Developer ID is optional by flag, and notarization remains manual/out of scope.
- **Avoid**: Treating `docs/STACK.md` or `docs/ARCHITECTURE.md` HTMX 2.x/Shoelace language as authoritative - the rebooted PRD/plan constraints win.
- **Constraint**: S10 owns run-mode behavior; S11 may consume its project-detection and CLI conventions, but must avoid changing hot reload or run-mode shutdown semantics.

## Implementation Plan

### Implementation Tasks

- [ ] **TI01** Build command is registered and rejects non-Tauriel projects before staging output
  - Register `BuildCommand` from `apps/tauriel_cli/bin/tauriel.dart#main`; follow `CreateCommand`/`RunCommand` command shape. Reuse S10 project-detection helpers if they exist at execution time; otherwise keep detection minimal and build-scoped.
  - **Verify**: `dart test apps/tauriel_cli --name "build rejects non Tauriel project before creating build output"` asserts an actionable "not a Tauriel project" error and no completed `build/<App>.app` or `build/<App>.dmg`.

- [ ] **TI02** AOT compile step produces the bundle executable with production flags
  - Compile the project entrypoint with `dart compile exe`; production mode must keep hot reload absent and debug/inspector disabled through the App Config/shell contracts available after S07/S10.
  - **Verify**: `dart test apps/tauriel_cli --name "build compiles app entrypoint to Contents MacOS executable in production mode"` asserts the compile invocation, executable path under `Contents/MacOS/`, and production/debug flag propagation.

- [ ] **TI03** macOS `.app` bundle metadata matches the FR10 contract
  - Generate `Info.plist` with `CFBundleIdentifier`, `CFBundleName`, `CFBundleVersion`, `CFBundleExecutable`, and `LSMinimumSystemVersion` set to `12.0`; keep output under `build/<App>.app` only after staging succeeds. Identity source (resolved 2026-07-08, `docs/DECISIONS.md#still-current` "macOS bundle identity (FR10)"): `CFBundleVersion` from pubspec `version`; `CFBundleExecutable` and the `<App>` output name from pubspec `name`; `CFBundleName` from the optional `tauriel: displayName` key (defaults to `name`); `CFBundleIdentifier` from `tauriel: bundleId`, defaulting to `com.tauriel.<name>` with a loud build warning to set a real reverse-DNS id before distributing.
  - **Verify**: `dart test apps/tauriel_cli --name "build writes macOS app bundle Info plist and executable layout"` asserts the five plist keys, `LSMinimumSystemVersion` value `12.0`, executable layout, pubspec-derived name/version values, and the distribution warning when `tauriel: bundleId` is absent (default `com.tauriel.<name>` used).

- [ ] **TI04** Bundle resources come from resolver enumeration plus wholesale templates copy
  - Consume S05's enumerable resolver surface for `web/` and framework assets; copy project `templates/` wholesale as the named ADR-003 exception and do not use Trellis `AssetLoader`.
  - **Verify**: `dart test apps/tauriel_cli --name "build bundles resolver enumerated assets and copies templates wholesale"` asserts resolver-enumerated `web/` and framework assets in `Contents/Resources/`, copied `templates/`, and no separate framework asset copy manifest.

- [ ] **TI05** Host-architecture webview dylib is copied and re-signed with the selected identity
  - Use the S07 native dylib layout and architecture resolver; copy the host dylib into `Contents/Frameworks/` or `Contents/Resources/`, sign with `codesign -s -` by default, and support an optional Developer ID identity flag.
  - **Verify**: `dart test apps/tauriel_cli --name "build copies host libwebview dylib and signs executable dylib and app"` asserts host-architecture selection, `libwebview.dylib` placement, default `codesign -s -`, optional identity forwarding, and signing failure remediation text.

- [ ] **TI06** DMG output is generated and reported with path, size, and Gatekeeper guidance
  - Create `build/<App>.dmg` from the completed `.app`; print `.app` path, `.dmg` path, human-readable size, and the v0.1 right-click/Open or quarantine-clear guidance.
  - **Verify**: `dart test apps/tauriel_cli --name "build creates dmg and reports paths sizes and Gatekeeper guidance"` asserts output includes `build/<App>.app`, `build/<App>.dmg`, size, `right-click`, `Open`, and `quarantine`.

- [ ] **TI07** Built-app smoke validation proves same-architecture self-contained launch
  - Add a smoke path or test fixture that launches the staged app where feasible; at minimum inspect the bundle to prove no Dart SDK, internet, or source-tree asset dependency is required for serving templates/assets.
  - **Verify**: `dart test apps/tauriel_cli --name "built app smoke serves bundled templates assets size and no Dart SDK or network"` covers a same-architecture smoke run or documented skip with bundle inspection for executable, templates, resolver assets, dylib, and binary+dylib size under `15 MB` or a recorded blocker.

- [ ] **TI08** Failure and interruption paths clean staging output and report next actions
  - Handle missing `codesign`/`.dmg` tooling, signing failure, invalid project, and Ctrl+C by cleaning temp staging directories and avoiding misleading completed artifacts.
  - **Verify**: `dart test apps/tauriel_cli --name "build failures and ctrl c clean staging output"` asserts missing-tool errors, signing-failure remediation, Ctrl+C cleanup, and absence of completed `.app`/`.dmg` after failure.

### Testing Strategy

- Use temporary directories for project fixtures, build staging, and failure-path assertions; never write build-test artifacts into the repository root.
- Wrap external process invocations (`dart compile exe`, `codesign`, `.dmg` creation, app launch) behind a small testable process runner so tests can assert command lines and failure cleanup deterministically.
- Keep one integration smoke for a generated S08 project when local macOS tooling is available; allow a documented skip only for unavailable same-architecture launch prerequisites.

### Validation


### Execution Contract

- Before implementation, re-read S05, S07, S08, and S10 current FIS/status paths from `docs/specs/0.1/plan.json`; consume S10 FIS if it exists by then.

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

_No observations recorded yet._
