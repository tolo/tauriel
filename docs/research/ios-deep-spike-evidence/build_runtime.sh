#!/bin/zsh
set -euo pipefail

SDK_ROOT=${DART_SDK_ROOT:-/Users/tobias/develop/dart-sdk/sdk}
DEPOT_TOOLS=${DEPOT_TOOLS:-/Users/tobias/develop/depot_tools}
SPIKE_ROOT=${SPIKE_ROOT:-/Users/tobias/Repos/Libs/tauriel/tauriel-sdk/.agent_temp/ios-deep-spike}
PIN=bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1

actual=$(git -C "$SDK_ROOT" rev-parse HEAD)
if [[ "$actual" != "$PIN" ]]; then
  print -u2 "Dart SDK pin mismatch: expected $PIN, got $actual"
  exit 2
fi

export PATH="$DEPOT_TOOLS:$PATH"
cd "$SDK_ROOT"
./tools/build.py --no-rbe --os=ios,ios_simulator --arch=arm64 --mode=product \
  runtime:libdart_aotruntime runtime/engine:dart_engine_aot_static

combine_slice() {
  local out=$1
  local destination=$2
  ./buildtools/ninja/ninja -C "$out" third_party/libcxx:libcxx third_party/libcxxabi:libcxxabi
  local -a support_objects
  support_objects=(
    "$out"/obj/third_party/libcxx/src/**/*.o(N)
    "$out"/obj/third_party/libcxxabi/src/**/*.o(N)
  )
  xcrun libtool -static -o "$destination" \
    "$out/obj/runtime/engine/libdart_engine_aot_static.a" \
    "${support_objects[@]}"
}

combined="$SPIKE_ROOT/artifacts/combined"
rm -rf "$combined"
mkdir -p "$combined/ios-arm64" "$combined/ios-arm64-simulator"
combine_slice xcodebuild/ProductIosARM64 "$combined/ios-arm64/libdart_engine_aot.a"
combine_slice xcodebuild/ProductIosSimARM64 "$combined/ios-arm64-simulator/libdart_engine_aot.a"

headers="$SPIKE_ROOT/artifacts/dart-engine-headers"
rm -rf "$headers"
mkdir -p "$headers/include"
cp runtime/engine/include/dart_engine.h "$headers/dart_engine.h"
cp runtime/include/*.h "$headers/include/"

xcframework="$SPIKE_ROOT/artifacts/DartEngineAot.xcframework"
rm -rf "$xcframework"
xcodebuild -create-xcframework \
  -library "$combined/ios-arm64/libdart_engine_aot.a" \
  -headers "$headers" \
  -library "$combined/ios-arm64-simulator/libdart_engine_aot.a" \
  -headers "$headers" \
  -output "$xcframework"

find "$xcframework" -type f -print0 | sort -z | xargs -0 shasum -a 256
