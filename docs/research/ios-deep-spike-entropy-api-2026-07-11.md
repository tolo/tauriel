# iOS Deep Spike – Entropy API Hardening – 2026-07-11

## Executive verdict

**Entropy API hardening verdict: VALIDATED.** A minimal additive public
`dart_engine` API passes an iOS `SecRandomCopyBytes` callback into
`Dart_Initialize` before the first isolate starts. A consumer built only from
the patched XCFramework's public headers executed signed Release/AOT code on
the physical iPhone, completed `Random.secure()`, initialized the real cached
Tauriel Handler, and passed the selected transport's page/SSE/reconnect path.

The Stage B planning caveat is therefore closed as a feasibility unknown. v0.2
still needs a normal implementation story to carry or upstream the retained
patch, add upstream-level API tests, and publish the patched signed
XCFramework. No private VM API is required by the application consumer.

| Proof | Verdict | Evidence |
| --- | --- | --- |
| C1 – public initialization hook | **VALIDATED** | `DartEngine_InitWithEntropySource` stores the already-public `Dart_EntropySource` and forwards it into the first `Dart_InitializeParams`. |
| C2 – reproducible packaged runtime | **VALIDATED** | The unchanged pin guard rebuilt arm64 device and simulator product slices; both XCFramework slices export the new symbol and header. |
| C3 – private-API-free consumer | **VALIDATED** | The retained consumer includes packaged `dart_engine.h` and `dart_api.h` plus public Security.framework only; private VM/bin headers and setters are absent. |
| C4 – signed device execution | **VALIDATED** | Physical-device Release/AOT emitted `entropyCallback=public-platform`, completed `Random.secure()`, initialized the Handler, rendered, streamed named SSE events, and reconnected. |
| C5 – constraints and size | **VALIDATED** | Apple Development signing, no JIT entitlement, no W+X segment, linked snapshots, and a 4,192-byte executable delta. |

## Scope and evidence integrity

This was a spike-only patch against the detached Dart SDK checkout and ignored
consumer scratch. No tracked Dart SDK, Tauriel product, or transport surface
was changed. The exact SDK patch, public consumer source/project, patched
XCFramework, build products, and logs are retained under
`.agent_temp/ios-deep-spike/`.

The evidence seals are:

```sh
shasum -a 256 -c .agent_temp/ios-deep-spike/entropy-api-inputs.sha256
shasum -a 256 -c .agent_temp/ios-deep-spike/entropy-api-evidence.sha256
```

Durable manifest anchors:

- `entropy-api-inputs.sha256`:
  `90b9497b99977d660d4efb93b149c8354b379ea5b6e926850849ef828dd4628e`;
- `entropy-api-evidence.sha256`:
  `1c5082b5ccaf1ca054edb18c7d3a2066a2385e90c0bc7e2951ab886f758757c3`.

The Dart SDK was restored after the builds. Its four patched files match their
pre-spike hashes in `entropy-api-originals.sha256`; `git status` contains only
the pre-existing untracked `third_party/binaryen/.DS_Store`. The retained patch
passes `git apply --check` against clean commit
`bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1`.

The original Stage A XCFramework, combined libraries, and header directory
were moved aside before the rebuild and restored afterward. The Stage A
artifact manifest still passes. The Stage B evidence manifest is unchanged and
passes. Its scratch C++ source was mechanically formatted while deriving the
new consumer; the Stage B report and input seal record that formatting-only
postscript and preserve the pre-format hash.

## Environment

- Repository: `/Users/tobias/Repos/Libs/tauriel/tauriel-sdk`
- Repository branch/commit: `feature/mvp` at
  `b1727a83f5d6b7159a58db6a62fa721cdc829e95`
- Dart SDK: `/Users/tobias/develop/dart-sdk/sdk`
- Dart version/commit: `3.13.0-282.0.dev`,
  `bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1`
- Runtime/XCFramework build toolchain: Xcode 26.5
- Consumer compile/sign toolchain: Xcode 27 Beta 3, build `27A5218g`
- Device: iPhone 13 mini (`iPhone14,4`), CoreDevice ID
  `B51125EE-94FA-506B-8647-84F7F31832F3`, iOS 27.0 build `24A5380h`
- Signing: Apple Development `TYCDYLTF4J`, team `94MKPE75NK`, automatic
  provisioning profile `f7a6a009-1171-4fe8-909e-e677d704666d`

## C1 – Public initialization hook

### Environment

The root cause is in the WIP `dart_engine`, not the VM API. Public
`runtime/include/dart_api.h` already defines:

```c
typedef bool (*Dart_EntropySource)(uint8_t* buffer, intptr_t length);
```

`dart_engine` initialized `Dart_InitializeParams` lazily during first-isolate
creation but left `entropy_source` null. The Stage B private setter worked only
after that initialization and required private VM/bin headers.

### Patch

The retained `dart-engine-entropy-api.patch` adds:

```c
DART_EXPORT bool DartEngine_InitWithEntropySource(
    Dart_EntropySource entropy_source,
    char** error);
```

The engine stores the process-lifetime callback under its lifecycle mutex and
assigns it to `Dart_InitializeParams.entropy_source` immediately before the
first `Dart_Initialize`. The existing `DartEngine_Init` remains source/ABI
compatible and delegates to the no-callback path. A conflicting callback
configured after the first isolate is rejected.

The patch touches only:

- `runtime/engine/include/dart_engine.h`;
- `runtime/engine/dart_engine_impl.cc`;
- `runtime/engine/engine.h`;
- `runtime/engine/engine.cc`.

### Commands

```sh
SDK=/Users/tobias/develop/dart-sdk/sdk
SPIKE=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk/.agent_temp/ios-deep-spike

git -C $SDK apply --check $SPIKE/dart-engine-entropy-api.patch
git -C $SDK apply $SPIKE/dart-engine-entropy-api.patch

DEVELOPER_DIR=/Applications/Xcode-26.5.0.app/Contents/Developer \
PATH=/Users/tobias/develop/depot_tools:$PATH \
  $SDK/tools/build.py --no-rbe --mode=release --arch=arm64 --os=host \
  runtime/engine:dart_engine_aot_static
```

### Evidence

The host static-engine target compiled successfully. The patch applies cleanly
at the exact pin and introduces no VM-internal API change. The consumer API
uses the VM's existing public callback typedef.

### Verdict

**C1: VALIDATED.** A narrow additive `dart_engine` entry point can provide
entropy at the correct initialization boundary without exposing VM internals.

## C2 – Reproducible packaged runtime

### Environment

The Stage A pin-guarded `build_runtime.sh` was reused with Xcode 26.5. Baseline
outputs were preserved separately so the prior evidence set remained intact.

### Commands

```sh
cd /Users/tobias/Repos/Libs/tauriel/tauriel-sdk
export DEVELOPER_DIR=/Applications/Xcode-26.5.0.app/Contents/Developer

# Preserve the Stage A outputs before the script replaces its output paths.
mkdir -p .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline
mv .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework \
  .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/
mv .agent_temp/ios-deep-spike/artifacts/combined \
  .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/
mv .agent_temp/ios-deep-spike/artifacts/dart-engine-headers \
  .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/

zsh .agent_temp/ios-deep-spike/build_runtime.sh

mv .agent_temp/ios-deep-spike/artifacts/DartEngineAot.xcframework \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAotEntropy.xcframework
mv .agent_temp/ios-deep-spike/artifacts/combined \
  .agent_temp/ios-deep-spike/artifacts/combined-entropy
mv .agent_temp/ios-deep-spike/artifacts/dart-engine-headers \
  .agent_temp/ios-deep-spike/artifacts/dart-engine-headers-entropy

mv .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/DartEngineAot.xcframework \
  .agent_temp/ios-deep-spike/artifacts/
mv .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/combined \
  .agent_temp/ios-deep-spike/artifacts/
mv .agent_temp/ios-deep-spike/artifacts/entropy-api-baseline/dart-engine-headers \
  .agent_temp/ios-deep-spike/artifacts/

# Restore the preserved baseline paths, then seal the new artifact.
codesign --force --sign - --timestamp=none \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAotEntropy.xcframework
codesign --verify --deep --strict --verbose=4 \
  .agent_temp/ios-deep-spike/artifacts/DartEngineAotEntropy.xcframework
```

### Evidence

Both product targets rebuilt at the unchanged pin. The new XCFramework has
arm64 device and arm64 simulator slices. Both public headers contain
`DartEngine_InitWithEntropySource`; both static libraries export it. The
XCFramework passes strict ad-hoc signature verification.

After packaging, the SDK patch was reversed with `git apply --reverse`. A
second Xcode 27 consumer build using the retained project succeeded while the
SDK checkout was clean, proving that the consumer needs only the packaged
headers and library.

### Verdict

**C2: VALIDATED.** The existing pinned two-slice pipeline produces a
self-contained XCFramework carrying the public entropy API.

## C3 – Private-API-free consumer

### Environment

The retained consumer is
`.agent_temp/ios-deep-spike/entropy_api/StageBBridgePublicEntropy.cc` with
`StageBEntropyProbe.xcodeproj`. Its header and library search paths point only
at `DartEngineAotEntropy.xcframework`.

### Implementation

The platform callback is:

```cpp
bool PlatformEntropy(uint8_t* buffer, intptr_t length) {
  if (buffer == nullptr || length < 0) return false;
  return SecRandomCopyBytes(
             kSecRandomDefault, static_cast<size_t>(length), buffer) ==
         errSecSuccess;
}
```

It is passed through `DartEngine_InitWithEntropySource` before
`DartEngine_CreateIsolate`. The consumer no longer includes
`include/bin/dart_io_api.h` or `vm/dart.h` and no longer calls
`dart::Dart::set_entropy_source_callback`.

### Commands

```sh
rg 'vm/dart|bin/dart_io|set_entropy_source|/Users/tobias/develop/dart-sdk' \
  .agent_temp/ios-deep-spike/entropy_api

DEVELOPER_DIR=/Applications/Xcode-27.0.0-Beta.3.app/Contents/Developer \
xcodebuild \
  -project .agent_temp/ios-deep-spike/entropy_api/StageBEntropyProbe.xcodeproj \
  -scheme StageBProbe -configuration Release \
  -destination id=B51125EE-94FA-506B-8647-84F7F31832F3 \
  -derivedDataPath .agent_temp/ios-deep-spike/artifacts/entropy_api/FinalDerivedData \
  DEVELOPMENT_TEAM=94MKPE75NK CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates build
```

### Evidence

The private-path scan returned no matches. The clean-SDK packaged-consumer
rebuild completed and signed successfully. Xcode's compile/link transcript
shows only the entropy XCFramework header and library search paths.

### Verdict

**C3: VALIDATED.** Application code can supply iOS entropy using only stable
public platform and packaged embedder APIs.

## C4 – Signed Release/AOT device execution

### Commands

```sh
APP=.agent_temp/ios-deep-spike/artifacts/entropy_api/FinalDerivedData/Build/Products/Release-iphoneos/StageBProbe.app
DEVICE=B51125EE-94FA-506B-8647-84F7F31832F3

xcrun devicectl device install app --device $DEVICE $APP
xcrun devicectl device process launch --device $DEVICE \
  --terminate-existing --console se.leafnode.tauriel.stageb
```

### Evidence

The physical-device process emitted, in order:

```text
B1_ENGINE_READY aot=true entropyCallback=public-platform linkedSnapshot=true workerMain=false
B1_ENTROPY VALIDATED value=3394198105 workerMain=false
B1_HANDLER_READY cached=true workerMain=false
B1_THREAD_OWNERSHIP ownsIsolate=true workerMain=false
B2_VERDICT VALIDATED page=true sse=true namedEvent=true reconnect=true
```

`Random.secure()` executes at the start of Dart `_start`, before construction
of `TaurielApp` and its Handler. The ordering therefore proves that the public
callback reached the VM before Tauriel security initialization, not merely
that an unrelated platform RNG call succeeded.

### Verdict

**C4: VALIDATED.** The supported public hook works in the signed physical-device
Release/AOT path and removes the Stage B private setter.

## C5 – Signing, W^X, and size

### Evidence

- Strict app signature verification passed with Apple Development identity
  `TYCDYLTF4J` and team `94MKPE75NK`.
- Entitlements remain application ID, team ID, and development
  `get-task-allow`; there is no JIT/dynamic-code entitlement.
- Mach-O protections remain `__TEXT` r-x, `__DATA_CONST`/`__DATA` rw-, and
  `__LINKEDIT` r--; no segment is writable and executable.
- Linked `_kDartSnapshotData` and `_kDartSnapshotText` remain present.
- The patched executable is 7,220,080 bytes versus the Stage B baseline
  7,215,888 bytes: +4,192 bytes.
- The signed app bundle is 7,140 KiB versus 7,136 KiB: +4 KiB.
- The result remains well below the 15 MB hard ceiling.

### Verdict

**C5: VALIDATED.** The public hook does not alter the established signing/W^X
model and has negligible size impact.

## Overall verdict and planning consequence

```text
C1 – VALIDATED
C2 – VALIDATED
C3 – VALIDATED
C4 – VALIDATED
C5 – VALIDATED
Entropy API hardening spike – VALIDATED
Full iOS deep spike – VALIDATED (unchanged)
```

The former caveat is now a bounded delivery requirement:

1. Carry or upstream `dart-engine-entropy-api.patch` at the pinned SDK revision.
2. Add upstream-level tests for callback forwarding, null/backward-compatible
   initialization, and rejection of conflicting late configuration.
3. Build, sign, publish, and provenance-lock the resulting XCFramework.
4. Use a process-lifetime, thread-safe cryptographic platform callback;
   callbacks must fill the requested buffer completely, must not re-enter Dart,
   and cannot vary per isolate because the VM is process-global.

Those are implementation and release-engineering tasks, not unresolved iOS
feasibility questions.
