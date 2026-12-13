#!/bin/sh
set -eu

# Adds an arm64 Mac Catalyst slice to TaptionDav1d.xcframework.
# The shipped iOS device and simulator slices are reused as they are, so their
# bytes do not change; only the new slice is compiled.

export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
IOS_ROOT=$(CDPATH= cd -- "$ROOT_DIR/../.." && pwd)
ARCHIVE="$ROOT_DIR/Source/dav1d-1.5.2.tar.xz"
OUTPUT="$IOS_ROOT/Packages/TaptionDav1d/TaptionDav1d.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-dav1d-1.5.2-catalyst"
SOURCE_ROOT="$BUILD_ROOT/source"
TARGET=arm64-apple-ios18.0-macabi
SDK=macosx

rm -rf "$BUILD_ROOT"
mkdir -p "$SOURCE_ROOT"
tar -xf "$ARCHIVE" -C "$SOURCE_ROOT" --strip-components=1

sdk_path=$(xcrun --sdk "$SDK" --show-sdk-path)
build_dir="$BUILD_ROOT/catalyst-build"
install_dir="$BUILD_ROOT/catalyst-install"
framework="$BUILD_ROOT/catalyst/TaptionDav1d.framework"
cross_file="$BUILD_ROOT/catalyst.cross"

printf '%s\n' \
    '[binaries]' \
    "c = '$(xcrun --sdk "$SDK" -f clang)'" \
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
    "c_args = ['-target', '$TARGET', '-isysroot', '$sdk_path']" \
    "c_link_args = ['-target', '$TARGET', '-isysroot', '$sdk_path']" \
    > "$cross_file"

meson setup "$build_dir" "$SOURCE_ROOT" \
    --cross-file "$cross_file" \
    --prefix "$install_dir" \
    --default-library static \
    -Denable_tools=false \
    -Denable_tests=false \
    -Dbuildtype=release
meson compile -C "$build_dir"
meson install -C "$build_dir"

mkdir -p "$framework/Headers" "$framework/Modules"
xcrun --sdk "$SDK" clang -target "$TARGET" -isysroot "$sdk_path" \
    -O2 -fPIC -I "$install_dir/include" -I "$ROOT_DIR/Bridge" \
    -c "$ROOT_DIR/Bridge/TaptionDav1d.c" -o "$BUILD_ROOT/catalyst-bridge.o"
xcrun --sdk "$SDK" libtool -static -o "$framework/TaptionDav1d" \
    "$install_dir/lib/libdav1d.a" "$BUILD_ROOT/catalyst-bridge.o"
cp "$ROOT_DIR/Bridge/TaptionDav1d.h" "$framework/Headers/TaptionDav1d.h"
cp "$OUTPUT/ios-arm64/TaptionDav1d.framework/Modules/module.modulemap" \
    "$framework/Modules/module.modulemap"
cp "$OUTPUT/ios-arm64/TaptionDav1d.framework/Info.plist" "$framework/Info.plist"

# A Catalyst app embeds frameworks as macOS bundles, which need the versioned
# layout (Versions/A with Current, Headers, Modules and Resources symlinks).
# The iOS slices keep their shallow layout.
mkdir -p "$framework/Versions/A/Resources"
mv "$framework/TaptionDav1d" "$framework/Headers" "$framework/Modules" "$framework/Versions/A/"
mv "$framework/Info.plist" "$framework/Versions/A/Resources/Info.plist"
ln -s A "$framework/Versions/Current"
for entry in TaptionDav1d Headers Modules Resources; do
    ln -s "Versions/Current/$entry" "$framework/$entry"
done

# Reuse the shipped iOS slices byte for byte.
mkdir -p "$BUILD_ROOT/device" "$BUILD_ROOT/simulator"
cp -R "$OUTPUT/ios-arm64/TaptionDav1d.framework" "$BUILD_ROOT/device/"
cp -R "$OUTPUT/ios-arm64-simulator/TaptionDav1d.framework" "$BUILD_ROOT/simulator/"

# Only the xcodebuild step is serialised with other sessions; the compile
# above writes to its own build root.
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionDav1d.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionDav1d.framework" \
    -framework "$framework" \
    -output "$BUILD_ROOT/out.xcframework"

for slice in ios-arm64 ios-arm64-simulator; do
    cmp "$OUTPUT/$slice/TaptionDav1d.framework/TaptionDav1d" \
        "$BUILD_ROOT/out.xcframework/$slice/TaptionDav1d.framework/TaptionDav1d"
done

rm -rf "$OUTPUT"
cp -R "$BUILD_ROOT/out.xcframework" "$OUTPUT"

taption_build_lock_release
