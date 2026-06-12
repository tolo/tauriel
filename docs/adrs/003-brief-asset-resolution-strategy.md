# ADR Brief: Asset Resolution Strategy (Dev vs Production)

**Status**: Pending analysis
**Context**: Tauriel v0.1 PRD (`docs/specs/tauriel-v0.1/prd.md`), F04/F08/F10
**Priority**: High — affects static asset serving, `tauriel build`, and `tauriel_components` integration

## Problem

Tauriel serves two categories of static assets via Shelf:

1. **App assets** — developer's HTML/CSS/JS in `web/` directory
2. **Framework assets** — HTMX, Shoelace, `tauriel.js`, base CSS from `tauriel_components` package

These assets must be resolvable in two distinct runtime contexts:

- **Development** (`tauriel run`): Dart runs from source, `web/` is a local directory, `tauriel_components` assets are in the pub cache
- **Production** (.app bundle): AOT binary in `Contents/MacOS/`, assets must be in `Contents/Resources/`

The Shelf static handler needs a strategy to locate assets in both modes without the developer configuring paths manually.

## Constraints

- `dart compile exe` produces a single binary — does NOT embed filesystem assets
- .app bundle structure is fixed: `Contents/MacOS/binary`, `Contents/Resources/assets`
- `tauriel_components` is a separate pub package — its assets are in the pub cache during dev
- Developer's `web/` directory may reference framework assets (e.g., `<script src="/assets/htmx.min.js">`)
- Framework and app assets must be served under a unified URL namespace (no conflicting paths)
- Asset paths in HTML should be the same in dev and production (no rewriting)
- Research mentions two strategies: embedded assets (string constants) vs filesystem assets

## Options to Analyze

### Option A: Filesystem-only with runtime path detection

Shelf resolves asset directories at startup based on runtime context detection.

```dart
String resolveAssetDir() {
  final exe = Platform.resolvedExecutable;
  final bundleResources = '${File(exe).parent.parent.path}/Resources/web';
  if (Directory(bundleResources).existsSync()) {
    return bundleResources;  // Production: .app bundle
  }
  return 'web';  // Development: project directory
}
```

- Framework assets (`tauriel_components`): resolved from package via `package:` URI in dev, copied to `Resources/assets/` during `tauriel build`
- URL mapping: `/` → `web/index.html`, `/assets/*` → framework assets

**Pros**: Simple, debuggable (assets are real files). Hot-editable in dev (change HTML, reload browser).
**Cons**: Two path resolution modes. `tauriel build` must know which framework assets to copy. Package asset resolution from pub cache is non-trivial.

### Option B: Embedded framework assets + filesystem app assets

Framework assets (HTMX, Shoelace, tauriel.js, base CSS) are embedded as Dart string constants at compile time. App assets (`web/`) are filesystem-only.

```dart
// Generated or manual in tauriel_components:
const htmxJs = r'''(function(){...})()''';
const shoelaceCss = r'''...''';

// Shelf handler serves embedded assets at /assets/*
// and filesystem assets at /* from web/
```

- `tauriel build` only needs to copy `web/` to Resources — framework assets are in the binary

**Pros**: Framework assets always available (no file resolution). Smaller .app (no duplicate framework files). Simpler `tauriel build`.
**Cons**: Binary size increase (~2-3MB for HTMX + Shoelace). Can't hot-edit framework assets. Shoelace includes many files (icons, fonts, per-component JS) — embedding all is impractical. Regenerate constants on every Shoelace version bump.

### Option C: Hybrid — embedded core, filesystem for large bundles

Embed small critical assets (HTMX ~15KB, tauriel.js ~2KB, base CSS ~5KB). Serve Shoelace from filesystem (it's ~2MB with fonts/icons and has many individual files).

```
Embedded: htmx.min.js, tauriel.js, tauriel-base.css
Filesystem: shoelace/ directory (themes, components, icons, fonts)
```

**Pros**: Core assets always available. Shoelace remains file-based (easier to update, hot-edit in dev). Pragmatic split.
**Cons**: Two serving mechanisms. Must document which assets are embedded vs filesystem. Shoelace path resolution still needs dev/prod detection.

### Option D: Virtual filesystem abstraction

Create an `AssetResolver` that abstracts the source. Framework and app assets register via a unified interface. The resolver handles dev vs production transparently.

```dart
abstract class AssetResolver {
  Future<List<int>?> resolve(String path);
}

class CompositeResolver implements AssetResolver {
  final List<AssetResolver> resolvers;  // checked in order
  // FileSystemResolver('web/')
  // PackageAssetResolver('tauriel_components', 'assets/')
  // EmbeddedResolver({'/assets/htmx.min.js': htmxBytes})
}
```

Shelf handler delegates to the `CompositeResolver`. `tauriel build` uses the same resolver to enumerate all assets for bundling.

**Pros**: Clean abstraction. Extensible (developers could add custom resolvers). Single serving mechanism. `tauriel build` can iterate all assets for bundling.
**Cons**: Abstraction overhead. More code in `tauriel_core`. May be over-engineered for v0.1.

## Evaluation Criteria

1. **Dev/prod parity** — Same URL paths, same behavior, no surprises
2. **Build simplicity** — How complex is `tauriel build` asset bundling?
3. **Developer experience** — Can developers edit HTML and see changes immediately?
4. **Framework asset updates** — How easy to bump HTMX/Shoelace versions?
5. **Binary size impact** — How much do embedded assets add to the AOT binary?
6. **Implementation complexity** — LOC and conceptual overhead in `tauriel_core`
7. **Extensibility** — Can developers add custom asset directories?

## Additional Context

### URL namespace design (to be decided alongside)

| URL pattern | Source |
|---|---|
| `/` | `web/index.html` |
| `/css/*`, `/js/*`, `/img/*` | `web/css/`, `web/js/`, `web/img/` |
| `/assets/htmx.min.js` | `tauriel_components` |
| `/assets/shoelace/*` | `tauriel_components` |
| `/assets/tauriel.js` | `tauriel_components` |
| `/assets/tauriel.css` | `tauriel_components` |
| `/command/*` | Command handlers |
| `/events` | SSE endpoint |

Framework assets under `/assets/` prefix keeps them separate from app assets. This convention should be locked in regardless of resolution strategy.

## References

- PRD: `docs/specs/tauriel-v0.1/prd.md` — F04, F08, F10
- Research: `docs/research/04-tauriel-research.md` §6 (Asset Strategy — Option A/B/Hybrid)
- macOS .app bundle structure: https://developer.apple.com/library/archive/documentation/CoreFoundation/Conceptual/CFBundles/BundleTypes/BundleTypes.html
