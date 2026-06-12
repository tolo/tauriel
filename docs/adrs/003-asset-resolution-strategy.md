# ADR-003: Asset & Template Resolution — Composite Resolver + Trellis Loaders

**Status**: Proposed (2026-06-12)
**Supersedes brief**: `003-brief-asset-resolution-strategy.md` (Pending analysis → resolved)

## Context

Tauriel serves app assets (`web/`), framework assets (HTMX 4, component lib, `tauriel.js`/`.css` from `tauriel_components`), and — new since the reboot — **Trellis templates**. These must resolve in dev (source run, pub cache) and prod (macOS `.app` `Contents/Resources/`, later iOS bundle). Hard constraint discovered in analysis: **Trellis's `AssetLoader` is documented JIT-only** — `Isolate.resolvePackageUri` fails for AOT binaries deployed elsewhere — proving runtime package-URI resolution cannot serve production. Build-time copying plus a location abstraction is therefore *forced*, not chosen.

## Decision

**Option D — composite `AssetResolver` in `tauriel_core`; Trellis templates via Trellis's own `TemplateLoader`.**

- `AssetResolver` interface (`Future<AssetData?> resolve(String path)`) with an ordered chain:
  - dev: `FileSystemResolver('web/')` + framework assets from their source locations
  - prod: `BundleResourcesResolver` (relative to `Platform.resolvedExecutable`)
- The same chain **enumerates assets for `tauriel build`** — bundling iterates resolvers, no separate copy logic.
- Templates: `FileSystemLoader('templates/', devMode: true)` in dev (file-watch + cache invalidation = instant hot reload); `FileSystemLoader` over bundle Resources in prod. Trellis's `AssetLoader` is **not** used (JIT-only).
- URL namespace locked (transport-independent): `/` + app paths → `web/`; `/assets/*` → framework assets; `/command/*` → handlers; `/events` → SSE.

## Consequences

**Positive**: dev/prod parity (same URLs, same code path); hot-editable assets and templates in dev; `tauriel build` stays simple; adding the iOS bundle later = one new resolver, zero core changes; mirrors Trellis's shipped `CompositeLoader`/`ThemeAwareLoader` pattern (in-family precedent).
**Negative**: ~150–250 LOC of abstraction at a pre-MVP project size (honest cost; upper bound of acceptable).

## Scope Trim (from findings filter)

Build the dev-only `PackageAssetResolver` (pub-cache resolution of `tauriel_components` assets) **only if** dev mode cannot serve framework assets from a plain filesystem path. Confirm a real consumer before writing it. *Update (2026-06-12, v0.1 PRD FR5): consumer confirmed – scaffolded apps depending on hosted `tauriel_components`; the minimal `package_config.json` lookup is in scope; anything beyond it remains trimmed.*

## Alternatives Considered

| Option | Score | Rejection |
|---|---|---|
| A — filesystem-only + runtime context detection | 3.60 | Ad-hoc dual mode becomes triple with iOS; gets rewritten the moment `tauriel build` needs asset enumeration |
| C — hybrid (embed small core, filesystem for big bundles) | 3.45 | Two serving mechanisms to document and maintain |
| B — embed all framework assets as Dart constants | 3.35 | Impractical for icon/font-heavy component libs; no hot-edit; regenerate on every version bump |

## Project Compliance

Upholds vendored-assets rule (no CDN); template hot reload supports the new MVP dev-loop requirement (ADR-001).

## References

- Trade-off artifacts: `docs/research/tauriel-v0.1-adrs/`
- Trellis loader API: `trellis-public/packages/trellis/lib/src/loaders/` (TemplateLoader, FileSystemLoader, CompositeLoader; AssetLoader JIT-only per `docs/guides/framework-integration.md`)
- `docs/research/07-mvp-reboot-research.md` §3/§6
