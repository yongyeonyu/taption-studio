#!/bin/sh
set -eu

# Adds an arm64 Mac Catalyst slice to TaptionWebRTCAPM.xcframework.
# The shipped iOS device and simulator libraries are reused as they are, so
# their bytes do not change; only the new slice is compiled.
#
# WEBRTC_APM_SOURCE must point at a checkout of the pinned upstream commit
# recorded in SOURCE.md. meson fetches the abseil-cpp subproject named by the
# upstream wrap file.

export ZERO_AR_DATE=1

PINNED_COMMIT=846fe90a289f58b7c9303a635142aa2c7caa93e5
ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
IOS_ROOT=$(CDPATH= cd -- "$ROOT_DIR/../.." && pwd)
OUTPUT="$ROOT_DIR/TaptionWebRTCAPM.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-webrtc-apm-catalyst"
TARGET=arm64-apple-ios18.0-macabi
SDK=macosx

: "${WEBRTC_APM_SOURCE:?Set WEBRTC_APM_SOURCE to the pinned webrtc-audio-processing checkout}"
[ "$(git -C "$WEBRTC_APM_SOURCE" rev-parse HEAD)" = "$PINNED_COMMIT" ] || {
    echo "WEBRTC_APM_SOURCE is not at the pinned commit $PINNED_COMMIT" >&2
    exit 1
}

rm -rf "$BUILD_ROOT"
mkdir -p "$BUILD_ROOT"

sdk_path=$(xcrun --sdk "$SDK" --show-sdk-path)
build_dir="$BUILD_ROOT/build"
install_dir="$BUILD_ROOT/install"
cross_file="$BUILD_ROOT/catalyst.cross"
slice_dir="$BUILD_ROOT/catalyst"
# UIKit and the other iOS frameworks of a Catalyst build live under iOSSupport.
ios_support="$sdk_path/System/iOSSupport/System/Library/Frameworks"

printf '%s\n' \
    '[binaries]' \
    "c = '$(xcrun --sdk "$SDK" -f clang)'" \
    "cpp = '$(xcrun --sdk "$SDK" -f clang++)'" \
    "ar = '$(xcrun --sdk "$SDK" -f ar)'" \
    "strip = '$(xcrun --sdk "$SDK" -f strip)'" \
    "pkg-config = 'false'" \
    '' \
    '[host_machine]' \
    "system = 'darwin'" \
    "subsystem = 'ios'" \
    "cpu_family = 'aarch64'" \
    "cpu = 'arm64'" \
    "endian = 'little'" \
    '' \
    '[built-in options]' \
    "c_args = ['-target', '$TARGET', '-isysroot', '$sdk_path', '-iframework', '$ios_support']" \
    "cpp_args = ['-target', '$TARGET', '-isysroot', '$sdk_path', '-iframework', '$ios_support']" \
    "c_link_args = ['-target', '$TARGET', '-isysroot', '$sdk_path', '-iframework', '$ios_support']" \
    "cpp_link_args = ['-target', '$TARGET', '-isysroot', '$sdk_path', '-iframework', '$ios_support']" \
    > "$cross_file"

meson setup "$build_dir" "$WEBRTC_APM_SOURCE" \
    --cross-file "$cross_file" \
    --prefix "$install_dir" \
    --default-library static \
    -Dbuildtype=release \
    -Dneon=enabled
meson compile -C "$build_dir"
meson install -C "$build_dir"

mkdir -p "$slice_dir/Headers"
xcrun --sdk "$SDK" clang++ -std=c++17 -target "$TARGET" -isysroot "$sdk_path" \
    -O2 -fPIC -DWEBRTC_MAC -DWEBRTC_IOS -DWEBRTC_POSIX -DWEBRTC_LIBRARY_IMPL \
    -I "$install_dir/include" -I "$install_dir/include/webrtc-audio-processing-2" \
    -I "$WEBRTC_APM_SOURCE" -I "$WEBRTC_APM_SOURCE/webrtc" \
    -I "$ROOT_DIR/Bridge" \
    -c "$ROOT_DIR/Bridge/TaptionWebRTCAPMBridge.cpp" \
    -o "$BUILD_ROOT/TaptionWebRTCAPMBridge-catalyst.o"
find "$build_dir" -name '*.a' -print | LC_ALL=C sort > "$BUILD_ROOT/archives.txt"
# shellcheck disable=SC2046
xcrun --sdk "$SDK" libtool -static -o "$slice_dir/libTaptionWebRTCAPM-catalyst.a" \
    "$BUILD_ROOT/TaptionWebRTCAPMBridge-catalyst.o" $(cat "$BUILD_ROOT/archives.txt")
cp "$ROOT_DIR/Bridge/TaptionWebRTCAPMBridge.h" "$slice_dir/Headers/TaptionWebRTCAPMBridge.h"

# Only the xcodebuild step is serialised with other sessions; the compile
# above writes to its own build root.
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

xcodebuild -create-xcframework \
    -library "$OUTPUT/ios-arm64/libTaptionWebRTCAPM-ios.a" \
    -headers "$OUTPUT/ios-arm64/Headers" \
    -library "$OUTPUT/ios-arm64-simulator/libTaptionWebRTCAPM-sim.a" \
    -headers "$OUTPUT/ios-arm64-simulator/Headers" \
    -library "$slice_dir/libTaptionWebRTCAPM-catalyst.a" \
    -headers "$slice_dir/Headers" \
    -output "$BUILD_ROOT/out.xcframework"

cmp "$OUTPUT/ios-arm64/libTaptionWebRTCAPM-ios.a" \
    "$BUILD_ROOT/out.xcframework/ios-arm64/libTaptionWebRTCAPM-ios.a"
cmp "$OUTPUT/ios-arm64-simulator/libTaptionWebRTCAPM-sim.a" \
    "$BUILD_ROOT/out.xcframework/ios-arm64-simulator/libTaptionWebRTCAPM-sim.a"

rm -rf "$OUTPUT"
cp -R "$BUILD_ROOT/out.xcframework" "$OUTPUT"

taption_build_lock_release
