# iOS Feasibility Spike – 2026-07-10

## Summary

The spike is **INCONCLUSIVE**. This machine can produce arm64 iOS AOT assembly and can exercise the shared Shelf `Handler` and SSE stream with `tauriel://localhost` request URIs, but it cannot supply the required physical-device proof. No iOS device, simulator runtime, or valid code-signing identity is available, and no standalone `libdart_aotruntime` build is present to link into the thin Swift host. The roadmap outcome is therefore **defer**. This does not block the v0.1 macOS MVP.

## Environment

Evidence was collected locally on 2026-07-10. Device identifiers and signing identity details are intentionally omitted.

| Input | Observed value |
|---|---|
| Host | macOS 26.5.1 (25F80), arm64, Apple M4 Pro |
| Xcode | 26.5 (17F42) |
| iPhoneOS SDK | 26.5 |
| Dart | 3.12.1 stable, macos_arm64 |
| Flutter artifact source | Flutter 3.44.1 stable, framework `924134a44c18`, engine `c416acfeb812` |
| Physical iOS devices visible to Xcode | 0 |
| Installed/available iOS simulator runtimes | 0 |
| Valid code-signing identities | 0 |
| Dart SDK source checkout | Not present under the inspected local development roots |
| Flutter iOS AOT artifacts | Present, including `ios-release/gen_snapshot_arm64` and `Flutter.xcframework` |

The stock Dart CLI does not expose an iOS AOT target. Current Dart documentation limits native executables to Windows, macOS, and Linux, with documented cross-compilation targets restricted to Linux. The SDK source has iOS build conditionals and a static `libdart_aotruntime` path, but that is a DIY source build rather than a packaged standalone-Dart workflow. The FIS term `dart_precompiled_runtime` is retained below for traceability; current SDK source names the corresponding configuration `libdart_aotruntime`.

## Commands

### Toolchain and proof-input inventory

```sh
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
xcrun xcdevice list | jq '[.[] | select(.platform == "com.apple.platform.iphoneos")] | length'
xcrun simctl list runtimes -j | jq '[.runtimes[] | select(.isAvailable == true)] | length'
security find-identity -v -p codesigning | awk '/valid identities found/{print $1}'
dart --version
flutter --version --machine
```

Observed results: Xcode 26.5, iPhoneOS 26.5, zero physical devices, zero available simulators/runtimes, zero valid signing identities, Dart 3.12.1, and Flutter 3.44.1 stable.

### Stock Dart iOS AOT attempt

```sh
dart compile aot-snapshot --target-os=ios hello.dart -o hello.aot
```

Exit 128:

```text
Unsupported target platform ios_arm64.
Supported target platforms: linux_arm, linux_arm64, linux_riscv64, linux_x64
```

### Flutter-toolchain arm64 iOS AOT supporting probe

The scratch program prints `TAURIEL_DART_AOT_OK`. With `FLUTTER_ROOT` set to the installed Flutter checkout:

```sh
$FLUTTER_ROOT/bin/cache/dart-sdk/bin/dartaotruntime \
  $FLUTTER_ROOT/bin/cache/artifacts/engine/darwin-x64/frontend_server_aot.dart.snapshot \
  --sdk-root $FLUTTER_ROOT/bin/cache/artifacts/engine/common/flutter_patched_sdk_product \
  --target=flutter --no-print-incremental-dependencies --aot --tfa --target-os ios \
  -Ddart.vm.profile=false -Ddart.vm.product=true \
  --output-dill hello-ios.dill hello.dart

$FLUTTER_ROOT/bin/cache/artifacts/engine/ios-release/gen_snapshot_arm64 \
  --snapshot_kind=app-aot-assembly --assembly=hello-ios.S hello-ios.dill

xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 \
  -c hello-ios.S -o hello-ios.o
file hello-ios.o
```

All three commands exited 0. `hello-ios.S` was 3,143,092 bytes and contained the expected Dart VM/isolate snapshot symbols. `file` reported `hello-ios.o: Mach-O 64-bit object arm64`; `xcrun vtool -show-build hello-ios.o` reported platform `IOS`, minimum OS 15.0.

### Shared Shelf `Handler` and SSE supporting probe

The scratch Dart probe constructs `final handler = app.buildHandler()`, maps a `tauriel://localhost/` request to a Shelf `Request`, consumes the returned body, connects to `tauriel://localhost/events`, receives a named event, cancels the stream, reconnects, and receives a second named event.

```sh
dart run .agent_temp/ios-feasibility-spike/scheme_handler_probe.dart
```

Exit 0:

```text
TAURIEL_SHELF_SCHEME_OK status=200
TAURIEL_SSE_RECONNECT_OK connections=2 namedEvents=2
```

This proves that `TaurielApp.buildHandler` has no socket-identity dependency for these requests. It does not prove the Swift-to-Dart ABI bridge or WebKit delivery.

### Spike-only Swift adapter compile probe

The untracked scratch adapter maps a `WKURLSchemeTask` request to a Shelf-shaped request, forwards the status and headers, sends each streamed chunk with `didReceive`, leaves an SSE body open until completion, and cancels the body subscription when WebKit calls `stop`.

```sh
xcrun --sdk iphoneos swiftc -target arm64-apple-ios15.0 \
  -sdk "$(xcrun --sdk iphoneos --show-sdk-path)" \
  -parse-as-library -emit-object TaurielSchemeHandler.swift \
  -o TaurielSchemeHandler.o
file TaurielSchemeHandler.o
```

Exit 0; `file` reported `TaurielSchemeHandler.o: Mach-O 64-bit object arm64`, and `xcrun vtool -show-build` reported platform `IOS`, minimum OS 15.0, SDK 26.5. The adapter is spike-only and does not introduce a production `TaurielTransport` abstraction.

### Vendored htmx inputs

```sh
shasum -a 256 packages/tauriel_components/assets/htmax.min.js \
  packages/tauriel_components/assets/tauriel.js
rg -n "pauseOnBackground" packages/tauriel_components/assets/tauriel.js
```

Observed hashes:

```text
08bf8ef9c6c683911677455a89cff2b79dc60817d742b016a1e56998cd98799f  htmax.min.js
56d9b8c5fcefadca6d5ad5eb268f0f413283a86e8100fae76a1ba04cbc1b97dd  tauriel.js
```

`tauriel.js` sets htmx 4 fetch-based SSE `pauseOnBackground: false`.

## Evidence

### Dart AOT in a thin Swift host

**State: INCONCLUSIVE.** The installed Flutter toolchain successfully generated and assembled an arm64 iOS AOT snapshot containing the `TAURIEL_DART_AOT_OK` program. That is supporting build evidence only. The program was not linked to a standalone `dart_precompiled_runtime`/`libdart_aotruntime`, installed on an arm64 iOS device, or observed executing in a Swift host.

Exact blockers:

- no physical iOS device is visible to Xcode;
- no valid code-signing identity is installed;
- the stock Dart CLI rejects `ios_arm64`;
- no Dart SDK source checkout or standalone iOS `libdart_aotruntime` build is available locally;
- the cached `Flutter.xcframework` is a supported Flutter-engine path, not evidence for a standalone-Dart embed API.

### `WKURLSchemeTask` to Shelf `Request`

**State: supporting host proof; device boundary unvalidated.** The existing `TaurielApp.buildHandler` accepted a Shelf `Request` whose URI was `tauriel://localhost/` and served a response without a socket, loopback identity, or named transport interface. A spike-only Swift `WKURLSchemeHandler` adapter compiled for arm64 iOS and models response-first, incremental `didReceive` chunks, terminal completion/error, and cancellation on `stop`.

The missing seam is the actual in-process Swift-to-Dart ABI bridge plus an executing Dart runtime. Without that bridge and a runnable device host, `WKURLSchemeTask → Shelf Request → TaurielApp.buildHandler` cannot be observed end to end. This is not evidence against ADR-004; it leaves the scheme-handler leg unproven.

### htmx 4 fetch-based SSE and reconnect

**State: supporting Dart proof; WebKit behavior unvalidated.** The host probe consumed the production streamed Shelf response, observed `: connected`, received a named event, interrupted the stream, reconnected, and received another named event. The vendored htmax beta4 input and `pauseOnBackground: false` configuration are present.

No device evidence shows fetch-based SSE receiving bytes from delayed `WKURLSchemeTask.didReceive` calls. Official WebKit tests establish that `fetch()` can reach a registered custom scheme, and Apple permits repeated incremental `didReceive` calls, but no public contract located for this spike guarantees that an indefinitely open custom-scheme response becomes progressive JavaScript `ReadableStream` chunks before `didFinish`. Named event dispatch and reconnect through WebKit therefore remain unproven.

### Background and foreground lifecycle

**State: not observed.** With no runnable iOS host, the app could not be backgrounded or foregrounded. Effects on the Dart server isolate and in-flight SSE responses are unknown. A rerun must record whether the isolate is suspended or terminated, whether WebKit calls `stop`, whether the response is resumed or replaced, and whether htmx reconnects after foregrounding.

## Evidence References

- [Dart compile documentation](https://dart.dev/tools/dart-compile) – packaged native targets and supported cross-compilation surface.
- [Dart compile target allow-list](https://github.com/dart-lang/sdk/blob/main/pkg/dartdev/lib/src/commands/compile.dart#L1171-L1205) – the CLI's current supported cross targets.
- [Dart runtime iOS build conditions](https://github.com/dart-lang/sdk/blob/main/runtime/BUILD.gn#L112-L120) and [runtime library target](https://github.com/dart-lang/sdk/blob/main/runtime/BUILD.gn#L364-L400) – source-build evidence, not packaged support.
- [Flutter add-to-app](https://docs.flutter.dev/add-to-app) and [`FlutterEngine`](https://api.flutter.dev/ios-embedder/interface_flutter_engine.html) – the supported Flutter-host analogue.
- [`WKURLSchemeHandler`](https://developer.apple.com/documentation/webkit/wkurlschemehandler) and [`WKURLSchemeTask.didReceive(_:)`](https://developer.apple.com/documentation/webkit/wkurlschemetask/didreceive(_:)-8t5f8) – custom-scheme and incremental-data contracts.
- [WebKit custom-scheme fetch API test](https://github.com/WebKit/WebKit/blob/main/Tools/TestWebKitAPI/Tests/WebKit/WKWebView/WKURLSchemeHandler-1.mm#L873-L925) – fetch reaches a registered scheme handler; it does not prove SSE streaming.

## Verdict

**INCONCLUSIVE**

The run produced useful supporting evidence but neither validated nor refuted the required device chain:

```text
arm64 iOS AOT build: supporting pass
Dart AOT execution in Swift host on device: not run – missing runtime/device/signing
WKURLSchemeHandler → shared Shelf Handler on device: not run – missing runtime bridge/device
htmx named SSE event and reconnect through incremental didReceive: not run – missing runnable WebKit host
background/foreground lifecycle: not run – missing runnable host
```

## Outcome

**Outcome: defer**

iOS is deferred until this spike is re-run with all of the following:

1. a physical arm64 iOS device visible to Xcode and a working signing path;
2. a pinned Dart SDK source revision and reproducible iOS `libdart_aotruntime` build, or an explicit decision to use the Flutter engine instead of standalone Dart;
3. a thin Swift host with the real Swift-to-Dart request/stream bridge;
4. the vendored htmx 4 page loaded from `tauriel://localhost`;
5. logs proving first SSE bytes arrive before stream completion, named-event dispatch, forced cancellation, reconnect, and background/foreground behavior.

This defer removes iOS shell delivery from the active v0.2 commitment until evidence changes. It does not add an iOS deliverable to v0.1 and does not block the macOS MVP.
