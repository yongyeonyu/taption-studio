#!/bin/sh
set -eu

# Apple libtool otherwise records wall-clock timestamps in every archive
# member, making byte-identical source rebuilds impossible.
export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
OUTPUT="$ROOT_DIR/../../Packages/TaptionWebMCodecs/TaptionWebMCodecs.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-webm-codecs"
VPX="$BUILD_ROOT/libvpx"
WEBM="$BUILD_ROOT/libwebm"
OPUS="$BUILD_ROOT/opus"

python3 - "$BUILD_ROOT" <<'PY'
from pathlib import Path
import shutil
import sys

path = Path(sys.argv[1])
if path.name != "taption-webm-codecs":
    raise SystemExit(f"Refusing to clean unexpected build path: {path}")
shutil.rmtree(path, ignore_errors=True)
PY
mkdir -p "$VPX" "$WEBM" "$OPUS"
tar -xzf "$ROOT_DIR/Source/libvpx-1.15.2.tar.gz" -C "$VPX" --strip-components=1
tar -xzf "$ROOT_DIR/Source/libwebm-1.0.0.32.tar.gz" -C "$WEBM" --strip-components=1
tar -xzf "$ROOT_DIR/Source/opus-1.5.2.tar.gz" -C "$OPUS" --strip-components=1
(cd "$VPX" && patch -p1 < "$ROOT_DIR/Patches/libvpx-ios-arm64-simulator.patch")

build_slice() {
    name=$1
    sdk=$2
    target=$3
    vpx_target=$4
    sdk_path=$(xcrun --sdk "$sdk" --show-sdk-path)
    vpx_build="$BUILD_ROOT/vpx-$name"
    opus_build="$BUILD_ROOT/opus-$name"
    object_dir="$BUILD_ROOT/$name-objects"
    framework="$BUILD_ROOT/$name/TaptionWebMCodecs.framework"

    mkdir -p "$vpx_build" "$object_dir" "$framework/Headers" "$framework/Modules"
    (cd "$vpx_build" && "$VPX/configure" \
        --target="$vpx_target" \
        --disable-examples --disable-tools --disable-docs --disable-unit-tests \
        --enable-pic --enable-vp8 --enable-vp9 \
        --disable-vp8-encoder --disable-vp9-encoder \
        --enable-vp9-highbitdepth)
    make -C "$vpx_build" -j4

    cmake -S "$OPUS" -B "$opus_build" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SYSTEM_NAME=iOS \
        -DCMAKE_OSX_SYSROOT="$sdk" \
        -DCMAKE_OSX_ARCHITECTURES=arm64 \
        -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0 \
        -DBUILD_SHARED_LIBS=OFF \
        -DOPUS_BUILD_PROGRAMS=OFF \
        -DOPUS_BUILD_TESTING=OFF \
        -DOPUS_CUSTOM_MODES=OFF
    cmake --build "$opus_build" --target opus -j4

    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$WEBM/mkvparser/mkvparser.cc" -o "$object_dir/mkvparser.o"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$WEBM/mkvparser/mkvreader.cc" -o "$object_dir/mkvreader.o"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$ROOT_DIR/Bridge/TaptionWebMCodecs.cc" -o "$object_dir/TaptionWebMCodecs.o"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$WEBM/mkvmuxer/mkvmuxer.cc" -o "$object_dir/mkvmuxer.o"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$WEBM/mkvmuxer/mkvmuxerutil.cc" -o "$object_dir/mkvmuxerutil.o"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$WEBM" -I"$VPX" -I"$OPUS/include" -I"$ROOT_DIR/Bridge" \
        -c "$WEBM/mkvmuxer/mkvwriter.cc" -o "$object_dir/mkvwriter.o"
    xcrun --sdk "$sdk" libtool -static -o "$framework/TaptionWebMCodecs" \
        "$vpx_build/libvpx.a" "$opus_build/libopus.a" \
        "$object_dir/mkvparser.o" "$object_dir/mkvreader.o" \
        "$object_dir/mkvmuxer.o" "$object_dir/mkvmuxerutil.o" \
        "$object_dir/mkvwriter.o" "$object_dir/TaptionWebMCodecs.o"

    cp "$ROOT_DIR/Bridge/TaptionWebMCodecs.h" "$framework/Headers/TaptionWebMCodecs.h"
    printf '%s\n' \
        'framework module TaptionWebMCodecs {' \
        '    umbrella header "TaptionWebMCodecs.h"' \
        '    export *' \
        '}' > "$framework/Modules/module.modulemap"
    printf '%s\n' \
        '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0"><dict>' \
        '<key>CFBundleExecutable</key><string>TaptionWebMCodecs</string>' \
        '<key>CFBundleIdentifier</key><string>com.taption.codec.TaptionWebMCodecs</string>' \
        '<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>' \
        '<key>CFBundleName</key><string>TaptionWebMCodecs</string>' \
        '<key>CFBundlePackageType</key><string>FMWK</string>' \
        '<key>CFBundleShortVersionString</key><string>1.1.1</string>' \
        '<key>CFBundleVersion</key><string>3</string>' \
        '<key>MinimumOSVersion</key><string>18.0</string>' \
        '</dict></plist>' > "$framework/Info.plist"
}

build_slice device iphoneos arm64-apple-ios18.0 arm64-darwin-gcc
build_slice simulator iphonesimulator arm64-apple-ios18.0-simulator arm64-iphonesimulator-gcc

python3 - "$OUTPUT" <<'PY'
from pathlib import Path
import shutil
import sys

path = Path(sys.argv[1])
if path.name != "TaptionWebMCodecs.xcframework":
    raise SystemExit(f"Refusing to replace unexpected output path: {path}")
shutil.rmtree(path, ignore_errors=True)
PY
xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionWebMCodecs.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionWebMCodecs.framework" \
    -output "$OUTPUT"
