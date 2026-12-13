#!/bin/sh
set -eu

# Adds an arm64 Mac Catalyst slice to TaptionWebMCodecs.xcframework.
# The shipped iOS device and simulator slices are reused as they are, so their
# bytes do not change; only the new slice is compiled.

export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
IOS_ROOT=$(CDPATH= cd -- "$ROOT_DIR/../.." && pwd)
OUTPUT="$IOS_ROOT/Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-webm-codecs-catalyst"
VPX="$BUILD_ROOT/libvpx"
WEBM="$BUILD_ROOT/libwebm"
OPUS="$BUILD_ROOT/opus"
TARGET=arm64-apple-ios18.0-macabi
SDK=macosx

rm -rf "$BUILD_ROOT"
mkdir -p "$VPX" "$WEBM" "$OPUS"
tar -xzf "$ROOT_DIR/Source/libvpx-1.15.2.tar.gz" -C "$VPX" --strip-components=1
tar -xzf "$ROOT_DIR/Source/libwebm-1.0.0.32.tar.gz" -C "$WEBM" --strip-components=1
tar -xzf "$ROOT_DIR/Source/opus-1.5.2.tar.gz" -C "$OPUS" --strip-components=1
(cd "$VPX" && patch -p1 < "$ROOT_DIR/Patches/libvpx-ios-arm64-simulator.patch")

sdk_path=$(xcrun --sdk "$SDK" --show-sdk-path)
vpx_build="$BUILD_ROOT/vpx-catalyst"
opus_build="$BUILD_ROOT/opus-catalyst"
object_dir="$BUILD_ROOT/catalyst-objects"
framework="$BUILD_ROOT/catalyst/TaptionWebMCodecs.framework"
abi_flags="-target $TARGET -isysroot $sdk_path"

mkdir -p "$vpx_build" "$object_dir" "$framework/Headers" "$framework/Modules"
# configure links a test program, so the linker needs the Catalyst target too.
(cd "$vpx_build" && LDFLAGS="$abi_flags" "$VPX/configure" \
    --target=arm64-darwin23-gcc \
    --extra-cflags="$abi_flags" --extra-cxxflags="$abi_flags" \
    --disable-examples --disable-tools --disable-docs --disable-unit-tests \
    --enable-pic --enable-vp8 --enable-vp9 \
    --disable-vp8-encoder --disable-vp9-encoder \
    --enable-vp9-highbitdepth)
make -C "$vpx_build" -j4

cmake -S "$OPUS" -B "$opus_build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_SYSTEM_NAME=Darwin \
    -DCMAKE_OSX_SYSROOT="$sdk_path" \
    -DCMAKE_OSX_ARCHITECTURES=arm64 \
    -DCMAKE_OSX_DEPLOYMENT_TARGET="" \
    -DCMAKE_C_FLAGS="-target $TARGET" \
    -DBUILD_SHARED_LIBS=OFF \
    -DOPUS_BUILD_PROGRAMS=OFF \
    -DOPUS_BUILD_TESTING=OFF \
    -DOPUS_CUSTOM_MODES=OFF
cmake --build "$opus_build" --target opus -j4

compile() {
    xcrun --sdk "$SDK" clang++ \
        -std=c++17 -target "$TARGET" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$1" -o "$object_dir/$2.o"
}
compile "$WEBM/mkvparser/mkvparser.cc" mkvparser
compile "$WEBM/mkvparser/mkvreader.cc" mkvreader
compile "$ROOT_DIR/Bridge/TaptionWebMCodecs.cc" TaptionWebMCodecs
compile "$WEBM/mkvmuxer/mkvmuxer.cc" mkvmuxer
compile "$WEBM/mkvmuxer/mkvmuxerutil.cc" mkvmuxerutil
compile "$WEBM/mkvmuxer/mkvwriter.cc" mkvwriter
xcrun --sdk "$SDK" libtool -static -o "$framework/TaptionWebMCodecs" \
    "$vpx_build/libvpx.a" "$opus_build/libopus.a" \
    "$object_dir/mkvparser.o" "$object_dir/mkvreader.o" \
    "$object_dir/mkvmuxer.o" "$object_dir/mkvmuxerutil.o" \
    "$object_dir/mkvwriter.o" "$object_dir/TaptionWebMCodecs.o"

cp "$ROOT_DIR/Bridge/TaptionWebMCodecs.h" "$framework/Headers/TaptionWebMCodecs.h"
cp "$OUTPUT/ios-arm64/TaptionWebMCodecs.framework/Modules/module.modulemap" \
    "$framework/Modules/module.modulemap"
cp "$OUTPUT/ios-arm64/TaptionWebMCodecs.framework/Info.plist" "$framework/Info.plist"

# A Catalyst app embeds frameworks as macOS bundles, which need the versioned
# layout (Versions/A with Current, Headers, Modules and Resources symlinks).
# The iOS slices keep their shallow layout.
mkdir -p "$framework/Versions/A/Resources"
mv "$framework/TaptionWebMCodecs" "$framework/Headers" "$framework/Modules" "$framework/Versions/A/"
mv "$framework/Info.plist" "$framework/Versions/A/Resources/Info.plist"
ln -s A "$framework/Versions/Current"
for entry in TaptionWebMCodecs Headers Modules Resources; do
    ln -s "Versions/Current/$entry" "$framework/$entry"
done

# Reuse the shipped iOS slices byte for byte.
mkdir -p "$BUILD_ROOT/device" "$BUILD_ROOT/simulator"
cp -R "$OUTPUT/ios-arm64/TaptionWebMCodecs.framework" "$BUILD_ROOT/device/"
cp -R "$OUTPUT/ios-arm64-simulator/TaptionWebMCodecs.framework" "$BUILD_ROOT/simulator/"

# Only the xcodebuild step is serialised with other sessions; the compile
# above writes to its own build root.
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionWebMCodecs.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionWebMCodecs.framework" \
    -framework "$framework" \
    -output "$BUILD_ROOT/out.xcframework"

for slice in ios-arm64 ios-arm64-simulator; do
    cmp "$OUTPUT/$slice/TaptionWebMCodecs.framework/TaptionWebMCodecs" \
        "$BUILD_ROOT/out.xcframework/$slice/TaptionWebMCodecs.framework/TaptionWebMCodecs"
done

rm -rf "$OUTPUT"
cp -R "$BUILD_ROOT/out.xcframework" "$OUTPUT"

taption_build_lock_release
