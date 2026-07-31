# iOS Deep Spike – Stage B – 2026-07-11

## Executive verdict

**Stage B verdict: VALIDATED.** All device proof points B1–B4 passed on a
physically connected iPhone 13 mini using a Release/AOT app with Apple
Development signing and automatic provisioning.

**Full iOS deep-spike verdict: VALIDATED.** Stage A validated A1–A6 at the
unchanged Dart SDK pin and Tauriel seam inputs. The definition's evidence
boundary permits those results to compose with this physical-device pass. The
FR14 defer default does not fire; v0.2 iOS planning may proceed against the
selected architecture.

| Proof point | Verdict | Decisive evidence |
| --- | --- | --- |
| B1 – release/AOT on device | **VALIDATED** | Statically embedded `dart_engine`, linked AOT snapshot symbols, platform entropy, real signing/provisioning, no JIT entitlement, no writable+executable Mach-O segment, and successful physical-device execution. |
| B2 – selected transport | **VALIDATED** | The real cached Tauriel `Handler` rendered a page and streamed two named SSE events through `WKURLSchemeHandler`, with an observed reconnect between them. |
| B3 – lifecycle | **VALIDATED** | Same-process heartbeat gaps proved isolate suspension; WebKit stopped an unfinished scheme SSE; foreground reconnect succeeded. The localhost fallback closed port 49357, rebound port 49363, and reconnected after foregrounding. |
| B4 – cold start and size | **VALIDATED** | Three conservative host-command-to-page times were 586, 565, and 559 ms; median 565 ms. The 7,215,888-byte executable and 7,136 KiB signed bundle remain below the 15 MB hard ceiling. |

## Scope and evidence integrity

This was spike-only work. Probe source, the Xcode project, AOT products,
device logs, screenshot, and manifests are under
`.agent_temp/ios-deep-spike/`. No product transport abstraction or tracked
product surface was added. The only durable output is this report.

Before relying on Stage A, all retained manifests were verified from the
repository root with `shasum -a 256 -c`:

- `artifact-manifest.sha256`: 58/58 entries passed; manifest SHA-256
  `6a71eed2a86256f6a9eaa75d8f4ffd9d4c143f255327e1e17ca0d34b45304033`.
- `log-manifest.sha256`: 31/31 entries passed; manifest SHA-256
  `b9a8a31480297be41dbd6a35e84419983c38f48805a602e01fbc7d17542dd066`.
- `a2-tauriel-inputs.sha256`: 15/15 entries passed; manifest SHA-256
  `573ec44697f593333eff6ba5787dccfe7a072119b9ca364be14373c1f2eda540`.

The Handler seam and frontend asset hashes therefore did not drift. No Stage A
leg required rerunning for input change. The retained A5 XCFramework still
contained arm64 device and arm64 simulator slices and passed its ad-hoc
signature verification before final app linking. `build_runtime.sh` was not
rerun because it would replace the retained Xcode 26.5 baseline artifacts.

Stage B inputs and evidence are sealed by:

```sh
shasum -a 256 -c .agent_temp/ios-deep-spike/stage-b-inputs.sha256
shasum -a 256 -c .agent_temp/ios-deep-spike/stage-b-evidence.sha256
```

The durable anchor digests are:

- `stage-b-inputs.sha256`:
  `6e5602a46828071ca0b8b05936005c928562349ea23ab00963d436867ff2c8b1`;
- `stage-b-evidence.sha256`:
  `521e95ef6805f83b0dc90738447b8a44b6f6042b07b785908d4ef1d9533c906d`.

The input seal includes the current repository `htmax.min.js`; the evidence
seal includes the final app's copy. Both hash to
`08bf8ef9c6c683911677455a89cff2b79dc60817d742b016a1e56998cd98799f`.

Postscript: the follow-up entropy-API spike mechanically formatted the scratch
`StageBBridge.cc` while deriving its public-API consumer. The current input
seal reflects that behavior-preserving formatting. Its pre-format hash
`409b9afd2b86d3b2dbce4d0e3526b6ad01aa6c94904181a529a399bf3bbe4b09`
remains in `entropy-api-originals.sha256`; the signed Stage B executable and
evidence manifest are unchanged.

The evidence manifest includes the final signed executable, AOT dill and
object, device screenshot, CoreDevice JSON, simulator canary, runtime logs,
test logs, and concise B1–B4 extracts. Empty generator logs represent
successful quiet commands; the hashed generated outputs are the evidence.

## Common environment

- Repository: `/Users/tobias/Repos/Libs/tauriel/tauriel-sdk`
- Branch: `feature/mvp`
- Commit: `b1727a83f5d6b7159a58db6a62fa721cdc829e95`
- Tree: `4591659b5d593a70e9635ad026d31d2466d9aae0`
- macOS: 26.5.1, build 25F80, arm64
- Selected host toolchain: Xcode 27 Beta 3, Xcode build `27A5218g`, iOS SDK
  27.0, Swift 6.4, Apple clang 21.0
- Selected developer directory:
  `/Applications/Xcode-27.0.0-Beta.3.app/Contents/Developer`
- Retained Stage A baseline: Xcode 26.5 and iOS 26.5 Simulator
- Dart SDK: `/Users/tobias/develop/dart-sdk/sdk`
- Dart version: `3.13.0-282.0.dev`
- Dart commit: `bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1`
- Dart tree: `7065460b11fe8365e375ce85a813b003f863da2b`
- Device: Tobias's 13 mini, iPhone 13 mini (`iPhone14,4`), CoreDevice ID
  `B51125EE-94FA-506B-8647-84F7F31832F3`, connected over USB with Developer
  Mode enabled
- Device OS observed by CoreDevice: iOS 27.0, build `24A5380h`
- iOS 27 simulator canary: `Tauriel Stage B iOS 27`, UUID
  `31B47682-E803-4FD6-849A-8E64B5080D63`, runtime build `24A5380i`
- Signing: three valid identities; final app used Apple Development identity
  `TYCDYLTF4J`, team `94MKPE75NK`, and automatic wildcard provisioning profile
  UUID `f7a6a009-1171-4fe8-909e-e677d704666d`

### Toolchain and OS skew

Stage A's evidence baseline was Xcode 26.5/iOS 26.5. Per the definition's
skew rule, its pinned Dart runtime/XCFramework was retained unchanged while
Stage B host Swift, C++, snapshot assembly, linking, and signing used Xcode 27
Beta 3. Xcode 27 no longer accepts an iOS 14 deployment target, so the scratch
host target was raised to iOS 15. This does not alter the runtime pin or seam
inputs.

The physical device reported build `24A5380h`; the installed iOS 27 simulator
reported `24A5380i`. Those are recorded rather than inferring exact beta labels
from the UI.

### Required iOS 27 drift canary

The Stage A A3 scheme-handler probe was rebuilt with Xcode 27 and rerun on the
iOS 27 simulator before device work. The legacy host needed the UIScene
lifecycle expected by the beta SDK; after that host-only adjustment, the same
scheme/SSE mechanism passed progressive delivery, unfinished-task `stop`,
named event, and reconnect:

```text
A3_STOP_OBSERVED path=/cancel-stream didFinish=false
A3_VERDICT VALIDATED progressive=true namedEvent=true stop=true reconnect=true
```

The canary logs are `b0-a3-ios27-simulator-build.log` and
`b0-a3-ios27-simulator-runtime.log`; the app binary is retained as
`artifacts/A3SchemeProbe-iOS27.app/A3SchemeProbe`. The original Stage A source
and plist were then restored byte-for-byte, and all Stage A manifests passed
again. The temporary UIScene-adjusted source was not retained, so this canary
is supporting drift evidence, not a provenance claim that composes into any B
verdict. B2 directly proves the selected transport on iOS 27 with retained and
sealed source. No B leg failed, so the skew rule's failure cross-check was not
needed.

## B1 – AOT under device constraints

### Environment

B1 used the retained A5 `ios-arm64` static engine archive and a device-targeted
linked AOT snapshot object. UIKit remained on thread 0; a detached native
worker owned and serviced the Dart isolate. The Release app was built by Xcode
27 and signed through automatic provisioning.

The Stage A entropy finding was treated as a hard prerequisite. The WIP
`dart_engine` initializer still supplies no entropy callback. After
`DartEngine_CreateIsolate`, but before invoking any Tauriel code, the scratch
bridge installed `dart::bin::GetEntropy` through the pinned VM's private
`dart::Dart::set_entropy_source_callback`. The first Dart work called
`Random.secure()` before constructing the Tauriel app.

### Commands

The existing Xcode 26.5-built simulator-hosted generator tools at the exact
Dart pin compiled the current Tauriel seam to device AOT. Xcode 27 assembled
the emitted snapshot for arm64 iOS:

```sh
REPO=/Users/tobias/Repos/Libs/tauriel/tauriel-sdk
SDK=/Users/tobias/develop/dart-sdk/sdk
OUT=$SDK/xcodebuild/ReleaseIosSimARM64
SPIKE=$REPO/.agent_temp/ios-deep-spike

$OUT/clang_arm64/bootstrap_gen_kernel.exe \
  --packages=$REPO/.dart_tool/package_config.json \
  --platform=$OUT/clang_arm64/vm_platform.dill --aot \
  --output=$SPIKE/artifacts/stage_b/stage_b_probe.aot.dill \
  --depfile=$SPIKE/artifacts/stage_b/stage_b_probe.aot.dill.d \
  -Dsdk_hash=bfacaf1d6f \
  $SPIKE/src/stage_b_probe.dart

$OUT/clang_arm64/gen_snapshot --deterministic \
  --snapshot-kind=app-aot-assembly \
  --assembly=$SPIKE/artifacts/stage_b/stage_b_probe-ios.S \
  $SPIKE/artifacts/stage_b/stage_b_probe.aot.dill

DEVELOPER_DIR=/Applications/Xcode-27.0.0-Beta.3.app/Contents/Developer \
  xcrun --sdk iphoneos clang -target arm64-apple-ios15.0 \
  -c $SPIKE/artifacts/stage_b/stage_b_probe-ios.S \
  -o $SPIKE/artifacts/stage_b/stage_b_probe-ios.o

DEVELOPER_DIR=/Applications/Xcode-27.0.0-Beta.3.app/Contents/Developer \
  xcodebuild \
  -project $SPIKE/stage_b/StageBProbe.xcodeproj \
  -scheme StageBProbe -configuration Release \
  -destination id=B51125EE-94FA-506B-8647-84F7F31832F3 \
  -derivedDataPath $SPIKE/artifacts/stage_b/DerivedData \
  DEVELOPMENT_TEAM=94MKPE75NK CODE_SIGN_STYLE=Automatic \
  -allowProvisioningUpdates build
```

The app was installed and launched with CoreDevice, then inspected locally:

```sh
APP=$SPIKE/artifacts/stage_b/DerivedData/Build/Products/Release-iphoneos/StageBProbe.app
DEVICE=B51125EE-94FA-506B-8647-84F7F31832F3

xcrun devicectl device install app --device $DEVICE $APP
xcrun devicectl device process launch --device $DEVICE \
  --terminate-existing --console se.leafnode.tauriel.stageb

codesign --verify --deep --strict --verbose=4 $APP
codesign -d --entitlements :- $APP
nm -gU $APP/StageBProbe
otool -L $APP/StageBProbe
otool -l $APP/StageBProbe
```

### Evidence

The signed physical-device process emitted:

```text
B1_ENGINE_READY aot=true entropyCallback=platform linkedSnapshot=true workerMain=false
B1_ENTROPY VALIDATED value=4196436606 workerMain=false
B1_HANDLER_READY cached=true workerMain=false
B1_THREAD_OWNERSHIP ownsIsolate=true workerMain=false
```

The app passed strict code-sign verification. Its signature authority was
Apple Development, team `94MKPE75NK`; the entitlement set contained only the
application identifier, team identifier, and development `get-task-allow`.
There was no JIT or dynamic-code entitlement.

`otool` showed no Dart dylib dependency and the bundle contained no kernel
payload. `nm` found `_kDartSnapshotData` and `_kDartSnapshotText` in the signed
executable. Mach-O segment protections were:

```text
__PAGEZERO   max=0x0 init=0x0
__TEXT       max=0x5 init=0x5
__DATA_CONST max=0x3 init=0x3
__DATA       max=0x3 init=0x3
__LINKEDIT   max=0x1 init=0x1
```

No segment was both writable and executable. Successful execution on the
physical device is the decisive W^X/no-JIT check. Full build, install,
signature, symbol, dependency, protection, and runtime evidence is in the
`b1-*` logs named by `stage-b-evidence.sha256`.

The Xcode build emitted 13 `-Wshorten-64-to-32` warnings from pinned private VM
headers. It completed successfully; none originated in product code. A
supported public entropy initializer remains required before production work.

### Verdict

**B1: VALIDATED.** The selected static `dart_engine` mechanism executes linked
AOT Tauriel code under physical-device W^X constraints with real Apple signing
and provisioning. The proof includes the required platform entropy callback.

## B2 – Selected transport end-to-end on device

### Environment

B2 used the same signed B1 process in `scheme` mode. The Dart probe created a
real `TaurielApp`, generated a per-process CSRF secret, built and cached its
real Shelf `Handler`, and served page/assets/events through a Swift
`WKURLSchemeHandler`. The page used the repository's exact vendored
`htmax.min.js`; JavaScript observations returned through a
`WKScriptMessageHandler`.

### Commands

The B1 build/install/launch commands above started the selected transport. The
device console was retained through the first connection, intentional SSE end,
and automatic reconnect. A visual artifact was captured with:

```sh
xcrun devicectl device capture screenshot --device $DEVICE \
  --destination $SPIKE/artifacts/stage_b/stage-b-device.png
```

### Evidence

The integrated path rendered the page, opened an SSE request, delivered named
event 1, deliberately finished that connection, opened connection 2, and
delivered named event 2. The device-side aggregate assertion was:

```text
B2_VERDICT VALIDATED page=true sse=true namedEvent=true reconnect=true
```

This is not composition by assumption between separate Stage A probes: request
and cancellation crossed the actual Swift/C ABI/Dart boundary, the cached
Tauriel Handler generated the response stream, WebKit consumed it, and the
vendored frontend dispatched the named DOM event. The 1080×2340 physical-device
screenshot shows the rendered “Stage B device probe” page and `scheme`
transport without an error surface. Its SHA-256 is
`bddc3fa2b6b88179e4ba96f1d99db54763295b70871a59ed51a437e7c2ed5c72`.

### Verdict

**B2: VALIDATED.** Page render, SSE connect, named event, and reconnect all
worked end-to-end through the Stage A-selected `WKURLSchemeHandler` transport
on the physical device.

## B3 – Background/foreground lifecycle

### Environment

B3 used two separately launched modes of the same Release/AOT app. The scheme
leg kept an SSE task unfinished. The localhost fallback used an ephemeral
loopback `HttpServer`, explicitly closed it on resign-active, and rebound on
foreground. A 250 ms Dart heartbeat, process ID, and per-launch UUID
distinguished suspension from termination.

The user physically backgrounded and foregrounded each app run. This exercised
real UIKit/device lifecycle rather than process suspend/resume tooling.

### Commands

Scheme mode was the default launch. Localhost mode used the retained launch
argument:

```sh
xcrun devicectl device process launch --device $DEVICE \
  --terminate-existing --console \
  se.leafnode.tauriel.stageb localhost
```

For each run: wait for page/SSE readiness, physically send the app to the
background, leave it backgrounded long enough to observe suspension, then
foreground it and wait for the post-foreground named event. Console output was
captured without changing the process.

### Evidence

#### Selected scheme leg

The scheme run retained PID 771 and launch UUID
`577EDC27-908B-445C-8F8D-043778E65FEE` throughout:

- `willResignActive` at 11:01:30.921 and `didEnterBackground` at 11:01:33.010.
- WebKit called `stop` on unfinished `/events` task 5 at 11:01:33.173 with
  application state 2; Dart confirmed subscription cancellation.
- Heartbeat 6350 occurred at monotonic 1,587,502 ms. Heartbeat 6351 occurred at
  1,604,350 ms in the same process – a 16,848 ms gap proving suspension and
  resumption rather than isolate termination.
- Foreground opened SSE connection 3, then the page received
  `named-event-3`; the B2 aggregate remained validated.

#### Localhost fallback leg

The localhost run retained PID 785 and launch UUID
`1BDDD2AE-393F-4FD8-8F2F-0DF264A91CEE`:

- Generation 1 bound loopback port 49357 and rendered/connected normally.
- `willResignActive` occurred at 11:06:17.207; the server closed port 49357 at
  11:06:17.215; `didEnterBackground` followed at 11:06:17.922.
- Heartbeats 900 and 901 had a 7,411 ms gap in the same process, demonstrating
  background grace followed by isolate suspension.
- On foreground, generation 2 bound port 49363, reloaded the page, connected
  SSE, delivered a named event, and emitted
  `B3_LOCALHOST_RECONNECT VALIDATED generation=2`.

This is the definition's socket teardown/rebind dance: the fallback policy
tears down the live loopback listener at resign-active, before suspension can
strand it, then rebinds and reloads on foreground. It intentionally does not
leave the old listener open to characterize an unsupported survival mode; the
proof point requires the teardown/rebind lifecycle, which is observed above.

The concise source evidence is in
`b1-b2-b3-scheme-evidence-extract.log` and
`b3-localhost-evidence-extract.log`; full consoles are retained alongside them.

### Verdict

**B3: VALIDATED.** On device, the isolate suspends rather than terminates;
WebKit stops an unfinished scheme SSE; htmax reconnects after foregrounding;
and the localhost fallback safely closes, rebinds to a new loopback port, and
reconnects.

## B4 – Cold start and installed size

### Environment

B4 measured the signed Release/AOT scheme app on the same physical device. The
PRD thresholds used as the structural criteria were `< 2 s` to first rendered
page and `< 15 MB` for AOT binary plus runtime excluding web assets. The PRD
separately labels approximately 5 MB as an aspiration, not a hard target.

The probe's original Swift `processStart` global was discovered during review
to be lazily initialized at its first use in `didFinishLaunching`; the
143–316 ms values in the original `b4-cold-start-*` logs therefore omit earlier
launch work and are not used for the verdict. B4 was rerun with a same-host
high-resolution timer starting immediately before CoreDevice invocation and
ending when the host received `B4_PAGE_RENDERED`. This deliberately
conservative duration
includes CoreDevice RPC, process launch, dyld/UIKit startup, Dart/WebKit work,
and console delivery. Passing that upper bound proves the app-only duration is
also below the threshold.

### Commands

Three separate launches used `--terminate-existing`; each produced a new PID
and launch UUID. The following command was run separately three times; the
Perl filter ended each bridged session after receiving `B4_PAGE_RENDERED`:

```sh
export START_EPOCH=$(perl -MTime::HiRes=time -e 'printf "%.6f", time')
xcrun devicectl device process launch --device $DEVICE \
  --terminate-existing --console se.leafnode.tauriel.stageb 2>&1 | \
  perl -MTime::HiRes=time -ne '
    print;
    if (/B4_PAGE_RENDERED/) {
      printf "B4_HOST_LAUNCH_TO_PAGE_MS=%.0f\n",
        (time - $ENV{START_EPOCH}) * 1000;
      exit 0;
    }
  '

# Size and installed-app metadata.
APP=$SPIKE/artifacts/stage_b/DerivedData/Build/Products/Release-iphoneos/StageBProbe.app

stat -f %z $APP/StageBProbe
du -sk $APP
find $APP -type f -exec stat -f '%z %N' {} \; | sort -nr
xcrun devicectl device info apps --device $DEVICE \
  --bundle-id se.leafnode.tauriel.stageb
```

### Evidence

Conservative host-invocation-to-page results were:

```text
run 1: 586 ms
run 2: 565 ms
run 3: 559 ms
median: 565 ms
maximum: 586 ms
threshold: 2,000 ms
```

Each full log contains a distinct PID/run UUID and both the app page marker and
host duration. The sealed summary is `b4-host-cold-start-summary.log`.

The final signed app measurements were:

- executable, including statically linked Dart runtime and AOT snapshot:
  7,215,888 bytes;
- signed local install bundle: 7,136 KiB allocated by `du`;
- excluded web asset `htmax.min.js`: 60,174 bytes;
- embedded provisioning profile: 14,816 bytes.

CoreDevice confirmed the installed bundle ID, developer-app state, and device
path but did not expose remote allocated bytes. The signed local `.app` is
therefore the reproducible install-payload proxy; the executable is the direct
PRD binary-plus-runtime comparison. Both are below 15 MB. The 7.22 MB
executable is above the approximately 5 MB product aspiration and leaves
optimization headroom, but it does not fail the stated hard criterion.

### Verdict

**B4: VALIDATED.** All cold starts were comfortably below 2 seconds and the
signed runtime-bearing executable/bundle remained below the 15 MB hard ceiling.

## Cross-cutting verification

After device evidence collection:

```text
codesign --verify --deep --strict: PASS
Stage A artifact manifest: 58/58 PASS
Stage A log manifest: 31/31 PASS
Stage A Tauriel input manifest: 15/15 PASS
packages/tauriel_core tests: 53 PASS
packages/tauriel_components VM/static tests: 3 PASS
packages/tauriel_components browser test: 1 PASS
plist lint: PASS
Xcode project lint: PASS
TaurielTransport/TODO/FIXME/XXX scan in Stage B sources: none
```

`dart analyze .agent_temp/ios-deep-spike/src/stage_b_probe.dart` reported four
`depend_on_referenced_packages` info diagnostics because the ignored scratch
file intentionally lives outside a Dart package. Its imports resolve through
the repository package config, the AOT compilation succeeded, and no tracked
package metadata was changed for the probe.

## Architecture and planning outcome

The composed evidence supports these v0.2 inputs:

1. Ship a pinned, provenance-recorded, signed XCFramework containing the static
   `dart_engine` device and simulator slices.
2. Compile application code to linked AOT snapshot symbols for Release/device
   builds; do not depend on JIT, writable executable pages, a Dart dylib, or a
   kernel sidecar.
3. Keep UIKit/WebKit on the main thread and give one native worker ownership of
   the Dart isolate. Marshal requests, response chunks, cancellation, and
   lifecycle messages across a narrow C ABI.
4. Make `WKURLSchemeHandler` the primary transport. Preserve localhost as the
   fallback with explicit background close and foreground rebind/reload.
5. Add a supported `dart_engine` initializer hook for an iOS platform entropy
   callback before Tauriel security code runs. The private VM setter used here
   is evidence of feasibility, not production API.
6. Use UIScene lifecycle on the Xcode 27/iOS 27 host and model scheme-task
   cancellation plus frontend reconnect as normal background behavior.
7. Track the 7.22 MB runtime-bearing executable against the 15 MB gate and
   approximately 5 MB aspiration as the shipping artifact is hardened.

No production `TaurielTransport` abstraction was created or implied by this
spike. That design belongs in the v0.2 FIS.

## Overall verdict and stop condition

```text
B1 – VALIDATED
B2 – VALIDATED
B3 – VALIDATED
B4 – VALIDATED
Stage B – VALIDATED

A1 – VALIDATED (Stage A evidence composed)
A2 – VALIDATED (Stage A evidence composed)
A3 – VALIDATED (Stage A evidence composed and iOS 27 canary passed)
A4 – VALIDATED (Stage A evidence composed)
A5 – VALIDATED (Stage A evidence composed)
A6 – VALIDATED (Stage A evidence composed)
Stage A – VALIDATED

Full iOS deep spike – VALIDATED
```

This is an evidence-complete FR14 outcome. No prerequisite is missing, no proof
point is left without a verdict, and the defer default does not fire.
