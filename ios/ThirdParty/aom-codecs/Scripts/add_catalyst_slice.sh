#!/bin/sh
set -eu

# Adds an arm64 Mac Catalyst slice to TaptionAOMCodecs.xcframework.
# The shipped iOS device and simulator slices are reused as they are, so their
# bytes do not change; only the new slice is compiled.

export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
IOS_ROOT=$(CDPATH= cd -- "$ROOT_DIR/../.." && pwd)
OUTPUT="$IOS_ROOT/Packages/TaptionAOMCodecs/TaptionAOMCodecs.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-aom-codecs-3.14.1-catalyst"
SOURCE_ROOT="$BUILD_ROOT/source"
ARCHIVE="$ROOT_DIR/Source/libaom-3.14.1.tar.gz"
TARGET=arm64-apple-ios18.0-macabi
SDK=macosx

rm -rf "$BUILD_ROOT"
mkdir -p "$SOURCE_ROOT"
tar -xzf "$ARCHIVE" -C "$SOURCE_ROOT"

sdk_path=$(xcrun --sdk "$SDK" --show-sdk-path)
build_dir="$BUILD_ROOT/catalyst-build"
object_dir="$BUILD_ROOT/catalyst-objects"
framework="$BUILD_ROOT/catalyst/TaptionAOMCodecs.framework"
flags="-target $TARGET -fvisibility=hidden -ffunction-sections -fdata-sections"

cmake -S "$SOURCE_ROOT" -B "$build_dir" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=Darwin \
    -DCMAKE_OSX_SYSROOT="$sdk_path" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="" \
    -DBUILD_SHARED_LIBS=OFF \
    -DCONFIG_AV1_DECODER=0 \
    -DCONFIG_AV1_ENCODER=1 \
    -DCONFIG_REALTIME_ONLY=0 \
    -DENABLE_EXAMPLES=OFF \
    -DENABLE_TESTS=OFF \
    -DENABLE_TOOLS=OFF \
    -DENABLE_DOCS=OFF \
    -DAOM_TARGET_CPU=arm64 \
    -DCMAKE_C_FLAGS="$flags" \
    -DCMAKE_CXX_FLAGS="$flags"
cmake --build "$build_dir" --target aom -j4

mkdir -p "$object_dir" "$framework/Headers" "$framework/Modules"
xcrun --sdk "$SDK" clang++ \
    -std=c++17 -target "$TARGET" -isysroot "$sdk_path" \
    -fPIC -fvisibility=hidden -O2 \
    -I"$SOURCE_ROOT" -I"$build_dir" -I"$ROOT_DIR/Bridge" \
    -c "$ROOT_DIR/Bridge/TaptionAOMCodecs.cc" \
    -o "$object_dir/TaptionAOMCodecs.o"
xcrun --sdk "$SDK" libtool -static -o "$framework/TaptionAOMCodecs" \
    "$build_dir/libaom.a" "$object_dir/TaptionAOMCodecs.o"

cp "$ROOT_DIR/Bridge/TaptionAOMCodecs.h" "$framework/Headers/TaptionAOMCodecs.h"
cp "$OUTPUT/ios-arm64/TaptionAOMCodecs.framework/Modules/module.modulemap" \
    "$framework/Modules/module.modulemap"
cp "$OUTPUT/ios-arm64/TaptionAOMCodecs.framework/Info.plist" "$framework/Info.plist"

# A Catalyst app embeds frameworks as macOS bundles, which need the versioned
# layout (Versions/A with Current, Headers, Modules and Resources symlinks).
# The iOS slices keep their shallow layout.
mkdir -p "$framework/Versions/A/Resources"
mv "$framework/TaptionAOMCodecs" "$framework/Headers" "$framework/Modules" "$framework/Versions/A/"
mv "$framework/Info.plist" "$framework/Versions/A/Resources/Info.plist"
ln -s A "$framework/Versions/Current"
for entry in TaptionAOMCodecs Headers Modules Resources; do
    ln -s "Versions/Current/$entry" "$framework/$entry"
done

# Reuse the shipped iOS slices byte for byte.
mkdir -p "$BUILD_ROOT/device" "$BUILD_ROOT/simulator"
cp -R "$OUTPUT/ios-arm64/TaptionAOMCodecs.framework" "$BUILD_ROOT/device/"
cp -R "$OUTPUT/ios-arm64-simulator/TaptionAOMCodecs.framework" "$BUILD_ROOT/simulator/"

# Only the xcodebuild step is serialised with other sessions; the compile
# above writes to its own build root.
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

rm -rf "$BUILD_ROOT/out.xcframework"
xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionAOMCodecs.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionAOMCodecs.framework" \
    -framework "$framework" \
    -output "$BUILD_ROOT/out.xcframework"

for slice in ios-arm64 ios-arm64-simulator; do
    cmp "$OUTPUT/$slice/TaptionAOMCodecs.framework/TaptionAOMCodecs" \
        "$BUILD_ROOT/out.xcframework/$slice/TaptionAOMCodecs.framework/TaptionAOMCodecs"
done

rm -rf "$OUTPUT"
cp -R "$BUILD_ROOT/out.xcframework" "$OUTPUT"

taption_build_lock_release
