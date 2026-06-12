# ADR Brief: Native Library Build & Distribution Strategy

**Status**: Pending analysis
**Context**: Tauriel v0.1 PRD (`docs/specs/tauriel-v0.1/prd.md`), F05/F08
**Priority**: High — affects developer setup experience, CI/CD, and `tauriel build` reliability

## Problem

Tauriel v0.1 requires `libwebview.dylib` (compiled from the `webview` C++ library) to be available at both development time (`tauriel run`) and in the final .app bundle (`tauriel build`). The PRD identifies `package:native_toolchain_c` as "High risk — experimental, API may change."

The question: how should native libraries be compiled, distributed, and resolved at runtime?

## Constraints

- `webview` C lib is C++ source (~1 file + headers), compiled with `clang++` and linked against `-framework WebKit -framework Cocoa`
- Compilation requires Xcode CLI tools (available on all dev Macs, but not on end-user Macs)
- `native_toolchain_c` is experimental (labs.dart.dev) — API may break between Dart SDK versions
- `dart compile exe` does NOT bundle native libraries — they must be placed alongside the binary or in the .app bundle manually
- macOS Gatekeeper requires all dylibs to be signed (ad-hoc for dev, Developer ID for distribution)
- v0.1 is macOS only (arm64 and x64), but the strategy should not preclude cross-platform in v0.2
- End users receiving the .app should NOT need Dart SDK, Xcode, or any build tools

## Options to Analyze

### Option A: Build hooks via `native_toolchain_c`

Use Dart's experimental build hook system. A `hook/build.dart` in `tauriel_ffi` compiles `webview` C++ source automatically during `dart pub get` / `dart run`.

```
tauriel_ffi/
  hook/build.dart          # Compiles webview source → libwebview.dylib
  src/webview/             # Vendored webview C++ source + headers
  lib/src/webview.g.dart   # ffigen-generated bindings
```

- **Pros**: Automatic, transparent to developer. Correct architecture for Dart ecosystem. Cached (only rebuilds on source change).
- **Cons**: Experimental API. May break on Dart SDK updates. Requires Xcode CLI tools. Build errors may be opaque. Adds `native_toolchain_c` + `hooks` + `code_assets` to dependency tree.

### Option B: Pre-built binaries checked into repo / published with package

Ship pre-compiled `libwebview.dylib` (arm64 + x64) in the `tauriel_ffi` package. No compilation step for the developer.

```
tauriel_ffi/
  native/
    macos-arm64/libwebview.dylib
    macos-x64/libwebview.dylib
  lib/src/
    native_resolver.dart   # Detects arch, loads correct dylib
    webview.g.dart
```

- **Pros**: Zero build tools required (no Xcode dependency for `tauriel run`). Deterministic — same binary for all developers. Simple to understand and debug. pub.dev supports package assets.
- **Cons**: Binary blobs in repo/package. Must rebuild and republish when webview C lib updates. pub.dev package size limit (~100MB, but dylibs are ~1-3MB each so fine). Must maintain per-arch builds. Still need signing.

### Option C: Build hook with pre-built fallback

Try build hook first; if it fails (no Xcode, wrong SDK, API change), fall back to pre-built binaries bundled in the package.

```dart
// hook/build.dart
try {
  await cBuilder.run(...);  // compile from source
} catch (e) {
  // Fall back to pre-built binary
  await copyPrebuiltBinary(input, output);
}
```

- **Pros**: Best of both worlds — automatic compilation when possible, reliable fallback otherwise. Graceful degradation.
- **Cons**: More complex build hook. Two code paths to maintain. Silent fallback may mask real build issues. Pre-built binary may be stale vs. source.

### Option D: CLI-managed compilation (`tauriel setup`)

Add a one-time `tauriel setup` command that compiles native libraries and caches them in a well-known location (`~/.tauriel/native/` or project-local).

```bash
$ tauriel setup          # compiles libwebview.dylib, caches in ~/.tauriel/native/
$ tauriel run            # uses cached dylib
$ tauriel build          # bundles cached dylib into .app
```

- **Pros**: Explicit, developer understands what's happening. One-time cost. Can provide clear error messages ("Xcode CLI tools not found"). Cache shared across projects.
- **Cons**: Extra step in getting started. Developer must remember to re-run after webview lib updates. Doesn't leverage Dart's build hook system.

## Evaluation Criteria

1. **Developer setup friction** — How many steps from `tauriel create` to `tauriel run`?
2. **Reliability** — Does it work consistently across Dart SDK versions and macOS versions?
3. **Debuggability** — When something fails, how clear is the error?
4. **Maintenance burden** — How much work to update when webview C lib releases a new version?
5. **Package size** — Impact on pub.dev package and project size?
6. **Cross-platform extensibility** — Does the strategy extend to Windows/Linux in v0.2?
7. **CI/CD compatibility** — Does it work in GitHub Actions / other CI environments?
8. **End-user experience** — Does the .app "just work" on recipient's Mac?

## References

- Research: `docs/research/06-dart-native-interop-docs.md` §4 (Native Assets & Build Hooks)
- Research: `docs/research/05-pure-ffi-deep-dive.md` §2 (webview C lib compilation)
- Dart build hooks docs: https://dart.dev/tools/hooks
- `native_toolchain_c` package: https://pub.dev/packages/native_toolchain_c
- webview C lib build instructions: https://github.com/webview/webview
