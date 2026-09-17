# ADR-002: Native Layer & Distribution — webview C Lib with Pre-Built Signed Dylibs

**Status**: Proposed (2026-06-12)
**Supersedes brief**: `002-brief-native-library-distribution.md` (Pending analysis → resolved)
**Amended by**: [ADR-006](006-shell-process-composition.md) (2026-07-31) — the artifact set gains a signed `tauriel_shell` helper binary and the Dart-side webview FFI bindings retire. The distribution strategy decided here (pre-built, codesigned artifacts built in Tauriel CI, zero build tools for end users) is unchanged and now covers the shell binary too.

## Context

The macOS shell needs a native webview layer available at dev time (`tauriel run`) and inside the built `.app`. Re-scoped for the 2026-06 reboot: (a) macOS webview layer choice (webview C lib vs `package:objective_c` WKWebView bindings vs a Swift host), (b) build/distribution strategy. Constraints: **no experimental Dart toolchain dependencies in v0.1** (user-confirmed — excludes `native_toolchain_c`/build hooks); end users need zero build tools; iOS (v0.2; deep spike `VALIDATED` 2026-07-11) uses a thin Swift host regardless. Weighted criteria as in ADR-001.

## Decision

**Option A — webview C lib via `dart:ffi`, shipped as pre-built, codesigned, per-architecture dylibs inside `tauriel_ffi`.**

```
tauriel_ffi/
  native/macos-arm64/libwebview.dylib   # pre-built, signed
  native/macos-x64/libwebview.dylib
  native/macos-arm64/tauriel_shell      # pre-built, signed helper (ADR-006)
  native/macos-x64/tauriel_shell
  lib/src/native_resolver.dart          # arch detection → correct artifacts
  lib/src/webview.g.dart                # ffigen bindings — retired by ADR-006
```

- `tauriel run`: resolver loads the artifacts from the pub cache — no Xcode CLI tools required.
- `tauriel build`: re-signs both artifacts with the app identity. The dylib goes in `Contents/Frameworks/` (or `Resources/`); per ADR-006 the shell binary goes in `Contents/MacOS/`, beside the Dart executable — bundle identity inheritance was verified only at that path.
- Native builds happen in Tauriel's CI (clang++, `-framework WebKit -framework Cocoa`), not on developer machines.
- Notarization: every Mach-O in the bundle needs the hardened runtime, the shell binary included.

*(ADR-006 amendment: the shell binary and the `Contents/MacOS/` placement rule are new; `webview.g.dart` retires because the Dart process no longer calls the webview C API — the shell does, via `dlopen`.)*

## Consequences

**Positive**: zero-build-tool DX; deterministic (same binary for everyone); no experimental deps; dylibs ~1–3 MB/arch (well within pub.dev limits); debuggable failure modes.
**Negative**: binary blobs in the package; rebuild + republish on webview C lib updates; per-arch build matrix in CI; signing pipeline needed.

## Validation Gates (from findings filter)

- **Dev-mode dlopen smoke test**: `DynamicLibrary.open()` of the pub-cache dylib on a clean Mac with default Gatekeeper settings — the most likely first-run failure (quarantine/signature). Must pass before the ADR is Accepted.

## Alternatives Considered

| Option | Score | Rejection |
|---|---|---|
| B — CLI-managed compile (`tauriel setup`) | 3.60 | Extra setup step; requires Xcode CLT on every dev machine |
| C — `package:objective_c` WKWebView/NSWindow bindings now | 3.55 | Its support lib depends on the experimental hooks mechanism in standalone Dart (violates v0.1 constraint); no shipped precedent for a pure-Dart NSApplication+WKWebView app; ARC/main-thread pitfalls; weeks of binding work |
| D — C lib now + committed migration to objective_c at iOS milestone | 4.70* | *Inflated by assuming the migration is needed — it is not: iOS never uses the macOS native layer. Folded into A as an optional evolution, not a commitment |
| E — unified Swift host on macOS + iOS (added on review) | 2.98 | Imports iOS's worst problem onto the platform that doesn't have it: macOS would depend on the unproven embedded-Dart-runtime path (the iOS spike's subject), killing `dart compile exe` simplicity; dev loop needs a built/signed host with an embedded VM → no JIT, **no hot reload** (now an MVP requirement); drags Xcode into macOS dev. Symmetry is cosmetic — ADR-004's shared Handler is the symmetry that matters |

## Revisit Triggers

- Dart build hooks reach stable → reconsider source builds (Option B/hooks hybrid) for contributor workflows.
- iOS spike succeeds **and** v0.2+ native-UI ambitions grow (menu bar, sheets, multi-window) → reconsider Option E (converge macOS onto the proven Swift-host architecture).
- webview C lib gains/loses maintenance momentum → reconsider Option C.

## Project Compliance

Pure-Dart constraint upheld for v0.1 (the C lib is a vendored native dependency, not a runtime/toolchain). iOS thin-Swift-host concession is defined in ADR-004 / the v0.1 PRD reboot.

## References

- Trade-off artifacts: `docs/research/tauriel-v0.1-adrs/`
- `docs/research/05-pure-ffi-deep-dive.md` §2/§5; `docs/research/07-mvp-reboot-research.md` §5
- https://github.com/webview/webview · https://pub.dev/packages/objective_c · https://dart.dev/tools/hooks
