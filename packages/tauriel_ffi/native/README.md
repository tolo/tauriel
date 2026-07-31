# Native Webview libraries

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

Run once with `ARCH=arm64` and once with `ARCH=x86_64`. App developers do not run these commands; Tauriel CI produces and signs release artifacts. S11 replaces the package signature when assembling the final `.app` identity.

Current ad-hoc-signed artifact checksums:

| Path | SHA-256 |
|---|---|
| `macos-arm64/libwebview.dylib` | `6a07ecf7bf5c0e3fbaf290ac99aa190cb45615626a22171a44d3dde13fc2301c` |
| `macos-x64/libwebview.dylib` | `a7dcc69f54a0a40c83490aab377da9803dd0ff251749b6915e36924919fbdf79` |
