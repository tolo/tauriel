# Native Webview artifacts

Tauriel vendors Webview `0.12.0` from commit `3ab4b5d722438fc8a13e6ca830c5e2372d19a01d` under its MIT license.
The source is [webview/webview](https://github.com/webview/webview/tree/0.12.0); upstream publishes source, not release dylibs.

The two thin libraries were built independently with Apple Clang and the Webview CMake target `webview_core_shared`:

```sh
cmake -S webview -B build-ARCH -G "Unix Makefiles" \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES=ARCH \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=10.9 \
  -DWEBVIEW_BUILD_SHARED_LIBRARY=ON \
  -DWEBVIEW_BUILD_STATIC_LIBRARY=OFF \
  -DWEBVIEW_BUILD_EXAMPLES=OFF \
  -DWEBVIEW_BUILD_TESTS=OFF \
  -DWEBVIEW_BUILD_DOCS=OFF \
  -DWEBVIEW_ENABLE_CHECKS=OFF \
  -DWEBVIEW_ENABLE_PACKAGING=OFF \
  -DWEBVIEW_INSTALL_TARGETS=OFF
cmake --build build-ARCH --config Release --target webview_core_shared --parallel
codesign --force --sign - --timestamp=none libwebview.dylib
```

Run once with `ARCH=arm64` and once with `ARCH=x86_64`.

The `tauriel_shell` executable is built from `tauriel_shell.m` against AppKit. It loads the matching dylib from its
own directory at runtime, so it does not link against a build-machine path. From a clean checkout on macOS, build and
ad-hoc sign both thin executables with:

```sh
packages/tauriel_ffi/native/build_shell.sh all
```

Pass `arm64` or `x86_64` instead of `all` to build one architecture. The script rejects missing dylibs, unexpected
architectures, compile warnings, and invalid signatures. App developers do not run these commands; this documented
maintainer procedure is the native release pipeline until repository CI exists. S11 replaces the package signatures
when assembling the final `.app` identity.

Validate the host artifacts and real window launch under the current Gatekeeper policy with:

```sh
dart run packages/tauriel_ffi/tool/macos_webview_smoke.dart
dart run packages/tauriel_ffi/tool/macos_shell_kill_smoke.dart
```

Current ad-hoc-signed artifact checksums:

| Path | SHA-256 |
|---|---|
| `macos-arm64/libwebview.dylib` | `6a07ecf7bf5c0e3fbaf290ac99aa190cb45615626a22171a44d3dde13fc2301c` |
| `macos-x64/libwebview.dylib` | `a7dcc69f54a0a40c83490aab377da9803dd0ff251749b6915e36924919fbdf79` |
| `macos-arm64/tauriel_shell` | `ce93bf15dd9b2a615bfab10157681eadf3c829599d849bb88d214a9afd72858c` |
| `macos-x64/tauriel_shell` | `bd055eca5c8d3824f4e93801ed363ed5d421e8e11ff017f171216cabbdb248d2` |
