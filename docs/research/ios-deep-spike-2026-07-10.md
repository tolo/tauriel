# iOS Deep Spike – Stage A – 2026-07-10

## Executive verdict

**Stage A verdict: VALIDATED.** Every Stage A proof point, A1–A6, reached a
positive simulator verdict at the pinned Dart SDK revision.

**Full iOS deep-spike verdict: INCONCLUSIVE.** The definition's simulator
evidence rule reserves a full-spike `VALIDATED` verdict for Stage B physical
device evidence. Stage B must still prove release/AOT execution under device
W^X and signing constraints, the selected transport on device,
background/foreground behavior, cold start, and installed size.

| Proof point | Verdict | Result |
|---|---|---|
| A1 – embedding mechanism | **VALIDATED** | Both candidate routes execute AOT Dart in an arm64 iOS Simulator Swift host; static `dart_engine` wins. |
| A2 – threading model | **VALIDATED** | Swift owns thread 0; a worker-owned Dart isolate runs the real cached `TaurielApp.buildHandler`, command, and named SSE paths. |
| A3 – scheme-handler SSE | **VALIDATED** | Vendored htmax observes pre-finish bytes, named events, cancellation through `stop`, and reconnect. |
| A4 – localhost fallback | **VALIDATED** | The same embedded app and cached Handler serve a WKWebView from `127.0.0.1`. |
| A5 – build pipeline | **VALIDATED** | A pin-guarded script builds device and simulator product slices and creates a self-contained, link-tested XCFramework. |
| A6 – development loop | **VALIDATED** | Simulator JIT works; the v0.2 stance is macOS-first development, simulator smoke, and bundled AOT for shipped iOS builds. |

No early-refutation route fired. A3 selects `WKURLSchemeHandler` as the primary
v0.2 transport. A4 remains the proven fallback.

## Scope and evidence integrity

All probe code, apps, logs, screenshots, manifests, and generated runtime
packaging are under `.agent_temp/ios-deep-spike/`. The only durable output is
this report. No product surface or production `TaurielTransport` abstraction
was created.

The scratch tree contains two integrity manifests:

```text
b9a8a31480297be41dbd6a35e84419983c38f48805a602e01fbc7d17542dd066  .agent_temp/ios-deep-spike/log-manifest.sha256
6a71eed2a86256f6a9eaa75d8f4ffd9d4c143f255327e1e17ca0d34b45304033  .agent_temp/ios-deep-spike/artifact-manifest.sha256
```

Recheck them from the Tauriel repository root:

```sh
shasum -a 256 -c .agent_temp/ios-deep-spike/log-manifest.sha256
shasum -a 256 -c .agent_temp/ios-deep-spike/artifact-manifest.sha256
```

The Tauriel seam probes ran against branch `feature/mvp`, commit
`b1727a83f5d6b7159a58db6a62fa721cdc829e95`, tree
`4591659b5d593a70e9635ad026d31d2466d9aae0`. The repository already had a
large uncommitted v0.1 working set. The functional `buildHandler`, SSE, assets,
and security seams used by the probe were in that working set, not fully in
the recorded commit. These exact input hashes make that boundary explicit:

```text
25be2f41d4a881863d580aadfcd01b5e8939e60ab14a03a169f709c19b4c2933  packages/tauriel_core/lib/src/app.dart
fdfccd6056af0fde5ffa26de92e5ba5b444044753fa6d14ac502cde0242bb75f  packages/tauriel_core/lib/src/event_bus.dart
7b4e4f0caa1125fb5f42d8303017072de44d1727db7edcc483f23ead59c3a1fd  packages/tauriel_core/lib/tauriel_core.dart
08bf8ef9c6c683911677455a89cff2b79dc60817d742b016a1e56998cd98799f  packages/tauriel_components/assets/htmax.min.js
56d9b8c5fcefadca6d5ad5eb268f0f413283a86e8100fae76a1ba04cbc1b97dd  packages/tauriel_components/assets/tauriel.js
4698758379ffe0fc65807a24b969042ff2f4e96e43d1d8f843baf4286cdb733a  .dart_tool/package_config.json
```

The A2 compiler depfile identified every Tauriel source input. The complete
15-file working-tree input manifest is retained at
`.agent_temp/ios-deep-spike/a2-tauriel-inputs.sha256`, with manifest SHA-256
`573ec44697f593333eff6ba5787dccfe7a072119b9ca364be14373c1f2eda540`:

```text
4698758379ffe0fc65807a24b969042ff2f4e96e43d1d8f843baf4286cdb733a  .dart_tool/package_config.json
25be2f41d4a881863d580aadfcd01b5e8939e60ab14a03a169f709c19b4c2933  packages/tauriel_core/lib/src/app.dart
7560dfc163d5aa79e382f819710de4524383709b79020134064857b7329bd893  packages/tauriel_core/lib/src/asset_resolver.dart
1c4f4b26d4bd4c4461cbd224bf54e15e997077be7f026e45216c838390ac1f22  packages/tauriel_core/lib/src/command.dart
6ed2215825ce7299f09cabe555034af2fd2616c016ee44bb7f395ac8b1cde5f4  packages/tauriel_core/lib/src/config.dart
fdfccd6056af0fde5ffa26de92e5ba5b444044753fa6d14ac502cde0242bb75f  packages/tauriel_core/lib/src/event_bus.dart
6700cb067a9e9a2e4b454165d5909abe9fcf2e7dd0ded7dc6ef093643675abaa  packages/tauriel_core/lib/src/hx_partial.dart
0e44aa57ca01937ecdff6d0410ea964bc94eb6e78fdcebefc82561ba6f5ea9c6  packages/tauriel_core/lib/src/response.dart
f803bf40d77e42f9942381672b7187343f946e7d3a9801ba0bc7983e5d87f452  packages/tauriel_core/lib/src/route_slots.dart
00ba1578d048ee5b376d5aeaef8cb4c4a88dabb555400f8855e29f993a321f57  packages/tauriel_core/lib/src/runtime.dart
519b5dc0f1abeb1bd6016e2dc791a78388f73c7ea562e98b077b602910084437  packages/tauriel_core/lib/src/security.dart
64cf373a7151f13e224bf4ae14c5b4ec0c69decb31c850e62285712b928e60d0  packages/tauriel_core/lib/src/trellis_renderer.dart
7b4e4f0caa1125fb5f42d8303017072de44d1727db7edcc483f23ead59c3a1fd  packages/tauriel_core/lib/tauriel_core.dart
0e673454a68ec9537b0885cae2c63f194f6c8771f58fd207867e3a329add7e5a  packages/tauriel_core/pubspec.yaml
24622b4cd2b2c9db3b84f81b8411e6f5eee4ad08e233869d7e9b14fc61354428  pubspec.lock
```

The vendored htmax file was 60,174 bytes. Re-running against the commit alone
would not reproduce A2/A4; use the full input manifest against the concurrent
v0.1 working set or a later commit containing those exact inputs. A durable
copy of the user's uncommitted product diff was intentionally not created:
the definition permits the concurrent working set, requires branch and commit
provenance, and restricts the spike's tracked output to this report.

## Common environment

The baseline environment was captured at
`2026-07-10 13:42:42 CEST (+0200)`; the rerun and final evidence audit
completed at `2026-07-10 14:05:34 CEST (+0200)` in the same environment.

| Input | Observed value |
|---|---|
| Host | macOS 26.5.1 (25F80), arm64, Apple M4 Pro |
| Xcode | 26.5 (17F42) at `/Applications/Xcode-26.5.0.app/Contents/Developer` |
| iPhoneOS / iPhoneSimulator SDK | 26.5 / 26.5 |
| Simulator runtime | iOS 26.5 (23F77) |
| Simulator device | iPhone 17 Pro, `E89CA2A4-D2EB-42BC-BBE5-73066D208A0F` |
| Swift | 6.3.2, swift-driver 1.148.6 |
| Apple clang | 21.0.0 (`clang-2100.1.1.101`) |
| Dart SDK checkout | `/Users/tobias/develop/dart-sdk/sdk` |
| Dart pin | tag `3.13.0-282.0.dev`, commit `bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1` |
| Dart tag object / tree | `4d441348b45e9f33242370bdba8b1d971619ca27` / `7065460b11fe8365e375ce85a813b003f863da2b` |
| depot_tools | `/Users/tobias/develop/depot_tools` |
| GN | 2457 (`b8becbd4f797`) |
| Ninja | 1.13.2 |
| Valid code-signing identities | 0; simulator apps and XCFramework used ad-hoc signing |

The SDK checkout stayed at the required pin. Its only local status entry was an
unrelated untracked `third_party/binaryen/.DS_Store`. The `3.12.1` fallback was
not used.

Common environment commands:

```sh
date '+%Y-%m-%d %H:%M:%S %Z (%z)'
sw_vers
uname -m
xcodebuild -version
xcode-select -p
xcrun --sdk iphoneos --show-sdk-version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun simctl list runtimes
xcrun simctl list devices 'iOS 26.5'
swift --version
clang --version
security find-identity -v -p codesigning
git -C /Users/tobias/develop/dart-sdk/sdk describe --tags --exact-match HEAD
git -C /Users/tobias/develop/dart-sdk/sdk rev-parse HEAD HEAD^{tree}
git branch --show-current
git rev-parse HEAD HEAD^{tree}
```

## A1 – Embedding mechanism bake-off

### Environment

A1 used the common environment, release-mode arm64 iOS Simulator builds, and
the SDK's `samples/embedder/program1.dart`. The host sanity gate compiled the
same WIP engine API for native macOS before any cross-build. Both produced app
binaries are Mach-O arm64, platform `IOSSIMULATOR`, SDK 26.5, minimum iOS 14.0.

### Commands

From the pinned Dart SDK checkout:

```zsh
export PATH=/Users/tobias/develop/depot_tools:$PATH
cd /Users/tobias/develop/dart-sdk/sdk

# Host sanity gate.
./tools/build.py --mode=release --arch=arm64 --os=host \
  runtime/engine:dart_engine_aot_shared

# Both A1 candidates and both engine linkage forms.
./tools/build.py --mode=release --arch=arm64 --os=ios_simulator \
  runtime:libdart_aotruntime \
  runtime/engine:dart_engine_aot_shared \
  runtime/engine:dart_engine_aot_static

# Build the host gen_snapshot and sample AOT dill.
./tools/build.py --mode=release --arch=arm64 --os=ios_simulator \
  samples/embedder:program1_aot_gen_snapshot

OUT=xcodebuild/ReleaseIosSimARM64
SPIKE=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk/.agent_temp/ios-deep-spike

# The stock iOS sample rule emits an ELF snapshot. Generate linked assembly
# instead so the signed app contains kDartSnapshotData/kDartSnapshotText.
$OUT/clang_arm64/gen_snapshot --deterministic \
  --snapshot-kind=app-aot-assembly \
  --assembly=$SPIKE/artifacts/program1-ios-sim.S \
  $OUT/obj/samples/embedder/program1_aot.aot.dill
xcrun --sdk iphonesimulator clang \
  -target arm64-apple-ios14.0-simulator \
  -c $SPIKE/artifacts/program1-ios-sim.S \
  -o $SPIKE/artifacts/program1-ios-sim.o

# Compile both C++ bridges.
SDKROOT=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator clang++ -std=c++17 \
  -target arm64-apple-ios14.0-simulator -isysroot "$SDKROOT" \
  -I$PWD/runtime -I$PWD/runtime/engine \
  -c $SPIKE/src/A1EngineBridge.cc \
  -o $SPIKE/artifacts/A1EngineBridge.o
xcrun --sdk iphonesimulator clang++ -std=c++17 \
  -target arm64-apple-ios14.0-simulator -isysroot "$SDKROOT" \
  -I$PWD/runtime -c $SPIKE/src/A1RawBridge.cc \
  -o $SPIKE/artifacts/A1RawBridge.o

# Assemble the same-slice private support objects required by the WIP engine.
./buildtools/ninja/ninja -C $OUT \
  third_party/libcxx:libcxx third_party/libcxxabi:libcxxabi
find $OUT/obj/third_party/libcxx/src -name '*.o' -print0 | sort -z \
  | xargs -0 xcrun libtool -static -o $SPIKE/artifacts/libdart_libcxx.a
find $OUT/obj/third_party/libcxxabi/src -name '*.o' -print0 | sort -z \
  | xargs -0 xcrun libtool -static -o $SPIKE/artifacts/libdart_libcxxabi.a

COMMON=(
  -target arm64-apple-ios14.0-simulator -sdk "$SDKROOT" -parse-as-library
  -Xlinker -dead_strip
  -framework UIKit -framework CoreFoundation -framework CoreServices
  -framework Foundation -framework Security -ldl -lpthread
)
xcrun --sdk iphonesimulator swiftc \
  $SPIKE/src/A1EngineApp.swift \
  $SPIKE/artifacts/A1EngineBridge.o \
  $SPIKE/artifacts/program1-ios-sim.o \
  $OUT/obj/runtime/engine/libdart_engine_aot_static.a \
  $SPIKE/artifacts/libdart_libcxx.a \
  $SPIKE/artifacts/libdart_libcxxabi.a \
  "${COMMON[@]}" -o $SPIKE/artifacts/A1EngineProbe.app/A1EngineProbe
xcrun --sdk iphonesimulator swiftc \
  $SPIKE/src/A1RawApp.swift \
  $SPIKE/artifacts/A1RawBridge.o \
  $SPIKE/artifacts/program1-ios-sim.o \
  $OUT/obj/runtime/libdart_aotruntime.a \
  $OUT/obj/runtime/engine/libdart_engine_aot_static.a \
  $SPIKE/artifacts/libdart_libcxx.a \
  $SPIKE/artifacts/libdart_libcxxabi.a \
  "${COMMON[@]}" -o $SPIKE/artifacts/A1RawProbe.app/A1RawProbe
```

The successful host links compiled
`.agent_temp/ios-deep-spike/src/A1EngineBridge.cc` or `A1RawBridge.cc` plus the
matching Swift app, linked `program1-ios-sim.o`, and copied the matching plist
into an `.app`. The engine route linked
`libdart_engine_aot_static.a`. The low-level route placed
`libdart_aotruntime.a` first and the complete engine archive after it only to
satisfy private transitive VM dependencies. The latter executable's exported
symbol scan is the route check:

```sh
nm -gU .agent_temp/ios-deep-spike/artifacts/A1RawProbe.app/A1RawProbe \
  | grep -E 'DartEngine_|_Dart_(Initialize|CreateIsolate|Invoke)'
```

It reports public `Dart_*` symbols and no `DartEngine_*` symbol. A control link
using `libdart_aotruntime.a` without the dependency carrier was also attempted
and retained as the expected-failure log.

After copying each retained plist to its app bundle, the exact launch sequence
was:

```sh
UDID=E89CA2A4-D2EB-42BC-BBE5-73066D208A0F
SPIKE=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk/.agent_temp/ios-deep-spike

codesign --force --sign - --timestamp=none $SPIKE/artifacts/A1EngineProbe.app
xcrun simctl install $UDID $SPIKE/artifacts/A1EngineProbe.app
xcrun simctl launch --console $UDID dev.tauriel.spike.a1engine

codesign --force --sign - --timestamp=none $SPIKE/artifacts/A1RawProbe.app
xcrun simctl install $UDID $SPIKE/artifacts/A1RawProbe.app
xcrun simctl launch --console \
  $UDID dev.tauriel.spike.a1raw
```

### Evidence

Build logs:

- `.agent_temp/ios-deep-spike/logs/a1-host-sanity-build.log` – exit 0, 44.446 s.
- `.agent_temp/ios-deep-spike/logs/a1-ios-simulator-runtime-build.log` – exit 0, 69.533 s.
- `.agent_temp/ios-deep-spike/logs/a1-ios-simulator-program1-snapshot-tool-build.log` – exit 0, 60.248 s.
- `.agent_temp/ios-deep-spike/logs/a1-raw-only-link-failure.log` – expected unresolved private VM symbols when the raw archive is linked alone.
- `.agent_temp/ios-deep-spike/logs/a1-raw-linked-symbol-scan.log` – no `DartEngine_*` symbol.

Runtime logs:

```text
A1_SWIFT_HOST thread0=true
A1_ENGINE_RESULT route=dart_engine_static dartValue=program1 dartOnMain=false
A1_ENGINE_VERDICT VALIDATED

A1_RAW_SWIFT_HOST thread0=true
A1_RAW_RESULT route=libdart_aotruntime dartValue=program1 dartOnMain=false
A1_RAW_VERDICT VALIDATED
```

Key hashes:

```text
24dfa8fcee00660f50ca8eaca714ba68ac3e8df5ecf3110b38de3b301e72078e  program1-ios-sim.o
9904c19931d7b22e70f16030a23e316a4362068febed76736bb0b3a0ce362db0  A1EngineProbe
f4e7caf7bd15ff2e18d4a5a9805f8aeac8b9d21929f17a40eb3603477b85529e  A1RawProbe
```

The static engine wrapper is the practical winner:

- It supplies isolate creation, scheduler, microtask, and shutdown mechanics
  that the raw route would have to recreate.
- The shared library builds, but its current install name is build-tree
  relative and unsuitable for an iOS application without further packaging.
- `DartEngine_AotSnapshotFromFile` uses dynamic loading; an iOS app must use
  linked snapshot symbols instead.
- The static archive still depends on Dart's private libc++ objects. A5 folds
  those into the packaged archive.

A functional gap was found and isolated. The current `dart_engine`
initializer passes no `entropy_source` to `Dart_Initialize`. A dedicated probe
therefore records:

```text
A1_ENGINE_RESULT route=dart_engine_static dartValue=ERROR_ENTROPY Unsupported operation: No source of cryptographically secure random numbers available. dartOnMain=false
A1_ENGINE_VERDICT REFUTED
```

That local harness verdict refutes entropy readiness of the unmodified WIP
engine initializer; it does not refute the separately successful AOT execution
mechanism. v0.2's embedder must provide an iOS platform entropy callback before
running application/security code. This is a planning requirement, not
optional cleanup.

The Flutter engine is explicitly rejected as the runtime host. It would turn
the pure-Dart Tauriel shell into a Flutter embedder and violate the spike's
constraint; it was not a third bake-off candidate.

### Verdict

**A1: VALIDATED.** Both specified mechanisms execute linked AOT Dart in a thin
Swift simulator host. Select static `dart_engine` plus linked snapshot symbols,
private support objects, and a platform entropy callback for v0.2 planning.

## A2 – Threading model

### Environment

A2 used the A1 static-engine winner and compiled the current Tauriel working
tree into AOT. `UIApplicationMain` remained on thread 0. A detached C++ worker
created, entered, and serviced one Dart isolate. The Swift and Dart boundary
used C ABI functions only; no production abstraction was added.

The precise probe source hashes are in
`.agent_temp/ios-deep-spike/artifact-manifest.sha256`, notably
`a2_a4_probe.dart`, `A2A4Bridge.cc`, and `A2A4App.swift`.

### Commands

The A1 host compiler converted the probe to AOT dill and linked assembly:

```sh
SDK=/Users/tobias/develop/dart-sdk/sdk
OUT=$SDK/xcodebuild/ReleaseIosSimARM64
REPO=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk
SPIKE=$REPO/.agent_temp/ios-deep-spike

$OUT/clang_arm64/bootstrap_gen_kernel.exe \
  --packages=$REPO/.dart_tool/package_config.json \
  --platform=$OUT/vm_platform.dill --aot \
  --output=$SPIKE/artifacts/a2_a4_probe.aot.dill \
  --depfile=$SPIKE/artifacts/a2_a4_probe.aot.dill.d \
  -Dsdk_hash=bfacaf1d6f \
  $SPIKE/src/a2_a4_probe.dart

$OUT/clang_arm64/gen_snapshot --deterministic \
  --snapshot-kind=app-aot-assembly \
  --assembly=$SPIKE/artifacts/a2-a4-ios-sim.S \
  $SPIKE/artifacts/a2_a4_probe.aot.dill
xcrun --sdk iphonesimulator clang \
  -target arm64-apple-ios14.0-simulator \
  -c $SPIKE/artifacts/a2-a4-ios-sim.S \
  -o $SPIKE/artifacts/a2-a4-ios-sim.o

SDKROOT=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator clang++ -std=c++17 \
  -target arm64-apple-ios14.0-simulator -isysroot "$SDKROOT" \
  -I$SDK/runtime -I$SDK/runtime/engine \
  -c $SPIKE/src/A2A4Bridge.cc \
  -o $SPIKE/artifacts/A2A4Bridge.o

mkdir -p $SPIKE/artifacts/A2A4Probe.app
xcrun --sdk iphonesimulator swiftc \
  -target arm64-apple-ios14.0-simulator -sdk "$SDKROOT" -parse-as-library \
  $SPIKE/src/A2A4App.swift \
  $SPIKE/artifacts/A2A4Bridge.o \
  $SPIKE/artifacts/a2-a4-ios-sim.o \
  $OUT/obj/runtime/engine/libdart_engine_aot_static.a \
  $SPIKE/artifacts/libdart_libcxx.a \
  $SPIKE/artifacts/libdart_libcxxabi.a \
  -Xlinker -dead_strip \
  -Xlinker -u -Xlinker _TaurielProbeReport \
  -Xlinker -u -Xlinker _TaurielProbeWaitForCancel \
  -framework UIKit -framework WebKit -framework CoreFoundation \
  -framework CoreServices -framework Foundation -framework Security \
  -ldl -lpthread \
  -o $SPIKE/artifacts/A2A4Probe.app/A2A4Probe

cp $SPIKE/src/A2A4Info.plist $SPIKE/artifacts/A2A4Probe.app/Info.plist
cp $REPO/packages/tauriel_components/assets/htmax.min.js \
  $SPIKE/artifacts/A2A4Probe.app/htmax.min.js
codesign --force --sign - --timestamp=none $SPIKE/artifacts/A2A4Probe.app
xcrun simctl install E89CA2A4-D2EB-42BC-BBE5-73066D208A0F \
  $SPIKE/artifacts/A2A4Probe.app
xcrun simctl launch --terminate-running-process --console \
  E89CA2A4-D2EB-42BC-BBE5-73066D208A0F dev.tauriel.spike.a2a4
```

Swift supplied method, command URI, events URI, CSRF cookie, and CSRF header to
the C++ worker, which copied their storage before detaching and passed all five
values to Dart's `runStageA`. Dart returned the actual command body and a
base64-encoded raw SSE frame through the C ABI callback. Swift validated both,
then called `A2A4CancelSse`; Dart's subscription did not cancel until that
host-originated signal crossed the C ABI.

### Evidence

The probe constructs one `TaurielApp`, registers a real command, mounts the
spike page as a guest surface, and caches `app.buildHandler()`. It opens the
production `/events` response, marshals a Swift-originated command request
through the same Handler, exercises the real CSRF validator with host-supplied
headers, returns the command response and named SSE frame to Swift, and
propagates Swift cancellation back to the Dart stream subscription. It then
calls `Dart_SetCurrentThreadOwnsIsolate` and queries
`Dart_GetCurrentThreadOwnsIsolate`.

`.agent_temp/ios-deep-spike/logs/a2-a4-simulator-runtime.log` records:

```text
A2_SWIFT_HOST thread0=true
A2_SWIFT_REQUEST method=POST command=tauriel://localhost/command/probe events=tauriel://localhost/events headers=cookie,csrf
A2_HOST_COMMAND_RESPONSE VALIDATED status=200 body=true
A2_HOST_SSE_CHUNK VALIDATED namedEvent=true
A2_HOST_CANCEL_REQUEST sent=true
A2_HOST_SSE_CANCELLED VALIDATED
A2_DIRECT VALIDATED handlerCached=true commandStatus=200 namedSse=true hostMarshalled=true fields=method,commandUri,eventsUri,cookie,csrf responseMarshalled=true cancellationMarshalled=true workerMain=false
A2_PIN_API true workerMain=false
A2_VERDICT VALIDATED offMain=true hostRequest=true hostResponse=true hostCancel=true command=true namedSse=true pinApi=true
```

The final A2/A4 executable hash is
`53fd1c1b6f89c1b53f257b3be5c9d6bc2ba32c680e8da2467e7fe9129adfbee6`.
The exact AOT dill hash is
`a775175055dce602b79a4878b7898f6c45eab507e8323d3e8f1b3410f654acd4`.

The pinning API is useful evidence, but it does not move an isolate, choose a
worker, or marshal calls to Swift. It only marks and checks ownership of the
current isolate thread. The dedicated worker and host queue remain required.

The upstream watch check also corrects the definition's date: the Dart-level
pinning change is commit
[`488ba69e`](https://github.com/dart-lang/sdk/commit/488ba69e41c36aeb77c80de759b6661f84940ffa),
landed 2026-05-27 PDT. The APIs are present at the required pin. As of this
run, the stable channel was 3.12.2 and the 3.13 line was not stable.

### Verdict

**A2: VALIDATED.** The required threading shape works: Swift owns OS thread 0,
Dart remains on a dedicated worker, and host-marshalled command plus named SSE
execute through the real cached Tauriel Handler. Plan the pinning call as an
ownership guard, not as a threading architecture.

## A3 – SSE through `WKURLSchemeHandler`

### Environment

A3 used the iOS 26.5 Simulator's real WebKit and the exact 60,174-byte vendored
`htmax.min.js` whose SHA-256 is
`08bf8ef9c6c683911677455a89cff2b79dc60817d742b016a1e56998cd98799f`.
The page origin and all requests were `tauriel://localhost`.

This leg deliberately isolates the sleeper unknown: WebKit's progressive
delivery behavior. The scheme handler's byte source is native Swift rather
than the Dart Handler. A2 separately proves the embedded Dart Handler can
produce the command and streamed SSE responses; the Stage A conclusion is the
composition of A2 and A3.

### Commands

```sh
REPO=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk
SPIKE=$REPO/.agent_temp/ios-deep-spike
SDKROOT=$(xcrun --sdk iphonesimulator --show-sdk-path)

mkdir -p $SPIKE/artifacts/A3SchemeProbe.app
xcrun --sdk iphonesimulator swiftc \
  -target arm64-apple-ios14.0-simulator -sdk "$SDKROOT" \
  -parse-as-library $SPIKE/src/A3SchemeProbe.swift \
  -framework UIKit -framework WebKit \
  -o $SPIKE/artifacts/A3SchemeProbe.app/A3SchemeProbe
cp $SPIKE/src/A3Info.plist $SPIKE/artifacts/A3SchemeProbe.app/Info.plist
cp $REPO/packages/tauriel_components/assets/htmax.min.js \
  $SPIKE/artifacts/A3SchemeProbe.app/htmax.min.js
codesign --force --sign - --timestamp=none $SPIKE/artifacts/A3SchemeProbe.app
xcrun simctl install E89CA2A4-D2EB-42BC-BBE5-73066D208A0F \
  $SPIKE/artifacts/A3SchemeProbe.app
xcrun simctl launch --console \
  E89CA2A4-D2EB-42BC-BBE5-73066D208A0F dev.tauriel.spike.a3
```

The handler returns `HTTPURLResponse` with status 200 and a content type before
streaming bytes. Using a status-bearing HTTP response is required by htmax;
an initial generic `URLResponse` experiment did not establish the htmx
connection and was corrected before the verdict run.

### Evidence

`.agent_temp/ios-deep-spike/logs/a3-simulator-runtime.log` records all four
required observations:

```text
A3_MAIN_THREAD ownedBySwift=true
A3_CANCEL_CHUNK_SENT beforeDidFinish=true
A3_JS_EVENT progressive
A3_STOP_OBSERVED path=/cancel-stream didFinish=false
A3_HANDLER_CHUNK connection=1 beforeDidFinish=true
A3_NAMED_CHUNK_SENT connection=1 phase=first
A3_JS_EVENT named-first
A3_FORCED_STREAM_END connection=1
A3_JS_EVENT htmx-connection-1
A3_HANDLER_CHUNK connection=2 beforeDidFinish=true
A3_NAMED_CHUNK_SENT connection=2 phase=reconnect
A3_JS_EVENT named-reconnect
A3_VERDICT VALIDATED progressive=true namedEvent=true stop=true reconnect=true
```

The first JavaScript `ReadableStream` read completed before `didFinish`.
Aborting that fetch caused WebKit to call `stop` while the task was unfinished.
A separate htmax SSE connection dispatched the named event, was forcibly
finished, reconnected, and dispatched a second named event. The app binary hash
is `4b53554234f5c308c461ec109c71d83294745c9c83ccd53446e6efde07b8c7d8`.

### Verdict

**A3: VALIDATED for Stage A.** iOS 26.5 Simulator WebKit progressively exposes
custom-scheme bytes to JavaScript, propagates cancellation, and supports htmax
named SSE events plus reconnect. Select the scheme-handler transport as the
primary v0.2 leg. Physical-device confirmation remains B2.

## A4 – Localhost fallback

### Environment

A4 ran inside the same `A2A4Probe.app` process and Dart isolate as A2. It used
the same `TaurielApp` and identical cached `Handler`, then called the real
`app.serve()` on the default loopback host `127.0.0.1`. WKWebView loaded the
returned ephemeral port over HTTP.

### Commands

A4 used the A2 build, sign, install, and launch commands. The app copied the
same vendored htmax input into its bundle. The functional localhost result can
be rerun with:

```sh
xcrun simctl install E89CA2A4-D2EB-42BC-BBE5-73066D208A0F \
  .agent_temp/ios-deep-spike/artifacts/A2A4Probe.app
xcrun simctl launch --console \
  E89CA2A4-D2EB-42BC-BBE5-73066D208A0F dev.tauriel.spike.a2a4
```

The visual evidence was captured with:

```sh
xcrun simctl io E89CA2A4-D2EB-42BC-BBE5-73066D208A0F screenshot \
  .agent_temp/ios-deep-spike/artifacts/a4-localhost.png
```

### Evidence

`.agent_temp/ios-deep-spike/logs/a2-a4-simulator-runtime.log` records:

```text
A4_PORT 58776 host=127.0.0.1 sameHandler=true workerMain=false
A4_LOAD http://127.0.0.1:58776/
A4_JS_EVENT page-loaded
A4_JS_EVENT sse-connected-0
A4_JS_EVENT named-event-command
A4_VERDICT VALIDATED localhost=true page=true namedSse=true
```

The screenshot is 1206×2622 and visibly shows `A4 localhost fallback` in the
WKWebView rather than an error page. Its SHA-256 is
`b9ddefbabd2944d0741534856fb257c8a81e7181c0bc2cdc73306eb5508b6fb1`.

The page route was mounted as a guest route to avoid conflating this transport
proof with the A1 entropy gap. The real production `app.serve()` and `/events`
paths were used. A2 covers the real command and CSRF path in the same app and
Handler.

Background socket death and rebind behavior were not tested here because the
definition assigns that device-only physics to B3.

### Verdict

**A4: VALIDATED.** The same embedded Tauriel app and cached Handler function
through loopback Shelf HTTP and WKWebView. Retain localhost as the fallback;
do not select it over the validated A3 primary.

## A5 – Reproducible build pipeline

### Environment

A5 used product-mode arm64 builds for both `ios` and `ios_simulator` at the
unchanged Dart pin. There were no valid Apple signing identities, as expected
for Stage A. The generated XCFramework was ad-hoc signed to prove bundle
sealing and consumer tooling; distribution signing and provisioning belong to
B1 and release CI.

### Commands

The retained script is
`.agent_temp/ios-deep-spike/build_runtime.sh`, SHA-256
`baf2f33e767a726b8fd4e97a130d9c8039ae9218edd6a06e8bf6dbd104bfe21f`.
It fails before building if the SDK `HEAD` differs from the required pin.

```sh
cd /Users/tobias/Repos/Libs/tauriel/tauriel-sdk
zsh .agent_temp/ios-deep-spike/build_runtime.sh
```

Its build and packaging core is:

```sh
./tools/build.py --no-rbe --os=ios,ios_simulator --arch=arm64 --mode=product \
  runtime:libdart_aotruntime runtime/engine:dart_engine_aot_static

./buildtools/ninja/ninja -C xcodebuild/ProductIosARM64 \
  third_party/libcxx:libcxx third_party/libcxxabi:libcxxabi
./buildtools/ninja/ninja -C xcodebuild/ProductIosSimARM64 \
  third_party/libcxx:libcxx third_party/libcxxabi:libcxxabi

# The script uses xcrun libtool -static to combine each engine archive with
# its same-slice private libc++/libc++abi objects, then:
xcodebuild -create-xcframework \
  -library <ios-arm64/libdart_engine_aot.a> -headers <headers> \
  -library <ios-arm64-simulator/libdart_engine_aot.a> -headers <headers> \
  -output .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework

codesign --force --sign - --timestamp=none \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework
codesign --verify --deep --strict --verbose=4 \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework
```

A consumer link then used the simulator XCFramework library, public headers,
the A1 Swift host and bridge, and the linked AOT snapshot object. No sidecar
private libc++ archives were supplied:

```sh
xcrun --sdk iphonesimulator swiftc \
  -target arm64-apple-ios14.0-simulator \
  -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -parse-as-library \
  .agent_temp/ios-deep-spike/src/A1EngineApp.swift \
  .agent_temp/ios-deep-spike/artifacts/A1EngineBridge.o \
  .agent_temp/ios-deep-spike/artifacts/program1-ios-sim.o \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework/ios-arm64-simulator/libdart_engine_aot.a \
  -Xlinker -dead_strip \
  -framework UIKit -framework CoreFoundation -framework Foundation \
  -framework Security -framework CoreServices \
  -ldl -lpthread \
  -o .agent_temp/ios-deep-spike/artifacts/a5-xcframework-consumer-link
```

### Evidence

Both product builds completed successfully. A second scripted run reported no
Ninja work for the product runtime targets, recreated the package, and produced
the same combined archive hashes.

| Artifact | Bytes | SHA-256 |
|---|---:|---|
| device `libdart_aotruntime.a` | 6,910,832 | `67c655e6ba179e4a7e10d062efe292c26d8607ad441887b519209a9c169107b0` |
| simulator `libdart_aotruntime.a` | 6,557,168 | `611281e56049d98c540a3d4ecdda2add58deebc8cc6ff91109ff52bbc98348c9` |
| device engine archive before support objects | 249,107,528 | `ee7e8cdf0a35f3221e34b64e325204d1698c95173daaebc7829690be497e9858` |
| simulator engine archive before support objects | 249,033,472 | `5de57e40e353e5085bcc089cc131e4d633229084ea60e15f1d99e4828acefc6b` |
| self-contained device XCFramework library | 260,798,440 | `af77c446e0d461d37afd1c3d989e25c9dce8405fb647153e0a94044fd4c16493` |
| self-contained simulator XCFramework library | 260,785,624 | `5f002993c638f4696864b9a2ac4141118ed3fb8c3b1b35992c1dd4ddf29bb729` |
| link-tested simulator consumer | 10,797,360 | `b1620585208baba4e0e797ca08ba2ffac74e7a6d221824c07355092c0c3bc0d4` |

`DartEngineAot.xcframework` is 509,824 KiB on disk. Its `Info.plist` hash is
`81fc449e741bc65798c3e12a519f25e4700e0abb35458b39f037e3e9bed24ab0`
and declares exactly `ios-arm64` plus `ios-arm64-simulator`. Strict code-sign
verification succeeded; `codesign -dv` records `Signature=adhoc`. The full
logs are:

- `.agent_temp/ios-deep-spike/logs/a5-product-runtime-build.log`
- `.agent_temp/ios-deep-spike/logs/a5-scripted-rebuild-xcframework.log`
- `.agent_temp/ios-deep-spike/logs/a5-xcframework-signature.log`
- `.agent_temp/ios-deep-spike/logs/a5-xcframework-consumer-link.log`

The roughly 500 MiB package contains unstripped static archives, so it is not a
shipping-size estimate. Dead stripping reduced the probe consumer to about
10.8 MiB. Release CI must own deterministic stripping, symbols, Apple signing,
provenance, and size regression checks.

### Verdict

**A5: VALIDATED.** The pin-guarded two-slice product build and self-contained
XCFramework packaging are repeatable and consumer-link clean. v0.2 should ship
prebuilt signed artifacts from CI, not build the SDK inside the app project.
Device-valid Apple signing remains B1, not a Stage A claim.

## A6 – Development-loop stance

### Environment

A6 used a release-mode `dart_engine_jit_static` arm64 simulator build and a
linked kernel dill. It intentionally tests simulator development convenience,
not App Store deployment or physical-device runtime policy.

### Commands

```sh
cd /Users/tobias/develop/dart-sdk/sdk
./tools/build.py --no-rbe --os=ios_simulator --arch=arm64 --mode=release \
  runtime/engine:dart_engine_jit_static

OUT=xcodebuild/ReleaseIosSimARM64
SPIKE=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk/.agent_temp/ios-deep-spike
$OUT/clang_arm64/bootstrap_gen_kernel.exe \
  --packages=.dart_tool/package_config.json \
  --platform=$OUT/vm_platform.dill --link-platform \
  --output=$SPIKE/artifacts/program1.kernel.dill \
  samples/embedder/program1.dart

SDKROOT=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator clang++ -std=c++17 \
  -target arm64-apple-ios14.0-simulator -isysroot "$SDKROOT" \
  -I$PWD/runtime -I$PWD/runtime/engine \
  -c $SPIKE/src/A6JitBridge.cc \
  -o $SPIKE/artifacts/A6JitBridge.o

mkdir -p $SPIKE/artifacts/A6JitProbe.app
xcrun --sdk iphonesimulator swiftc \
  -target arm64-apple-ios14.0-simulator -sdk "$SDKROOT" -parse-as-library \
  $SPIKE/src/A6JitApp.swift $SPIKE/artifacts/A6JitBridge.o \
  $OUT/obj/runtime/engine/libdart_engine_jit_static.a \
  $SPIKE/artifacts/libdart_libcxx.a \
  $SPIKE/artifacts/libdart_libcxxabi.a \
  -Xlinker -dead_strip \
  -framework UIKit -framework CoreFoundation -framework CoreServices \
  -framework Foundation -framework Security -ldl -lpthread \
  -o $SPIKE/artifacts/A6JitProbe.app/A6JitProbe

cp $SPIKE/src/A6JitInfo.plist $SPIKE/artifacts/A6JitProbe.app/Info.plist
cp $SPIKE/artifacts/program1.kernel.dill \
  $SPIKE/artifacts/A6JitProbe.app/program1.kernel.dill
codesign --force --sign - --timestamp=none $SPIKE/artifacts/A6JitProbe.app
xcrun simctl install E89CA2A4-D2EB-42BC-BBE5-73066D208A0F \
  $SPIKE/artifacts/A6JitProbe.app
xcrun simctl launch --console \
  E89CA2A4-D2EB-42BC-BBE5-73066D208A0F dev.tauriel.spike.a6jit
```

The scratch `A6JitBridge.cc` loads that kernel through
`DartEngine_KernelFromFile`, invokes `getValue`, and returns it to Swift.

### Evidence

`.agent_temp/ios-deep-spike/logs/a6-ios-simulator-jit-runtime-build.log`
records a successful 27.405-second build. Runtime evidence is:

```text
A6_SWIFT_HOST thread0=true
A6_JIT_RESULT dartValue=program1 dartOnMain=false
A6_JIT_VERDICT VALIDATED
```

The kernel dill SHA-256 is
`c580c1f189cba261a353f36f09cf6c57341233c5651408048700b1782c3915c2`;
the app binary SHA-256 is
`42e254dae81649088d3d2183ecb5e1e0d550e2c095a16aafa1d048002228ad36`.

The contract's shorthand “devices do not” permit JIT is too absolute.
Controlled developer/debug workflows can use JIT on physical iOS devices.
The product boundary is narrower and firmer: shipped/profile/release iOS must
be treated as AOT-only and must not depend on downloaded executable Dart code.
Apple requires executable code to be signed and App Review Guideline 2.5.2
restricts downloaded code that changes application behavior. Sources:

- [Apple App Review Guideline 2.5.2](https://developer.apple.com/app-store/review/guidelines/#software-requirements)
- [Apple platform code-signing process](https://support.apple.com/guide/security/app-code-signing-process-sec7c917bf14/web)
- [Apple runtime process security](https://support.apple.com/guide/security/security-of-runtime-process-sec15bfe098e/web)
- [Dart JIT and AOT overview](https://dart.dev/overview#dart-native-machine-code-jit-and-aot)

The resulting v0.2 product decision is:

1. Develop and hot reload primarily on macOS against the same Tauriel core and
   `Handler`.
2. Use iOS Simulator as a deployment and WebKit smoke target; simulator JIT is
   useful but not release-fidelity evidence.
3. Bundle signed AOT runtime and snapshot artifacts for profile/release iOS.
4. Require a physical-device release/AOT pass for B1. A debug/JIT device run
   would not satisfy it.

The current CLI does not yet implement this end-to-end workflow;
`apps/tauriel_cli/lib/src/commands/run_command.dart` remains a TODO. A6
validates the intended stance and mechanisms, not a finished v0.2 CLI.

### Verdict

**A6: VALIDATED.** Simulator JIT is viable for smoke/debug use, while macOS is
the primary development loop and shipped iOS is a bundled AOT deploy target.
Carry that explicit product decision into v0.2 planning.

## Cross-cutting verification

The Tauriel working-tree seams used by A2/A4 were also checked with their real
test suites:

```sh
dart test packages/tauriel_core
./tool/verify_tauriel_components.sh
rg -n 'TaurielTransport|remoteAddress|connectionInfo|0\.0\.0\.0' \
  packages/tauriel_core/lib packages/tauriel_components/lib
```

Results:

- `packages/tauriel_core`: 53 tests passed.
- Tauriel components: 3 VM/static tests and 1 compiled browser-runtime test
  passed.
- Transport-assumption scan: no matches.
- `.agent_temp/ios-deep-spike/artifacts/a4-localhost.png` was visually checked;
  it shows the expected page without a WebKit error surface.

Logs are retained as `tauriel-core-tests.log`,
`tauriel-components-verification.log`, and `transport-assumption-scan.log` in
the Stage A scratch log directory.

## Architecture and planning outcome

Stage A supports this v0.2 planning baseline:

1. Embed the pinned standalone Dart runtime through the static WIP
   `dart_engine` API; do not use Flutter Engine.
2. Compile application Dart to linked AOT snapshot symbols. Do not load a
   snapshot dynamically from the bundle.
3. Keep UIKit/Swift on OS thread 0 and one Dart isolate on a dedicated worker.
   Marshal request and response work across a C ABI queue.
4. Add a platform entropy callback before any Tauriel application/security
   initialization.
5. Bridge `WKURLSchemeTask` to the transport-blind cached Shelf `Handler`.
   Use `WKURLSchemeHandler` as primary and the proven `127.0.0.1` server as
   fallback.
6. Produce device and simulator runtime slices in pinned CI and distribute a
   stripped, signed XCFramework with provenance and size checks.
7. Keep macOS as the primary hot-reload loop, simulator as iOS smoke, and AOT
   as the release deployment model.

The upstream `runtime/engine` API remains source-only and work in progress.
The selected design therefore needs a narrow internal embedder boundary and a
pin-upgrade test matrix, but this spike does not create that production
abstraction.

## Overall verdict and next stop condition

```text
A1 – VALIDATED
A2 – VALIDATED
A3 – VALIDATED
A4 – VALIDATED
A5 – VALIDATED
A6 – VALIDATED
Stage A – VALIDATED
Full iOS deep spike – INCONCLUSIVE
```

Per FR14, the defer default still applies to full iOS shell planning until
Stage B completes. The next run is Stage B only at the same SDK pin and Tauriel
seam inputs. It must execute B1–B4 on the physical arm64 iPhone. If the pin or
the hashed Handler/assets change materially, rerun the affected Stage A leg
before relying on this evidence.
