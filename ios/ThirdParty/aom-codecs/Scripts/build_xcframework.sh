#!/bin/sh
set -eu

export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
IOS_ROOT=$(CDPATH= cd -- "$ROOT_DIR/../.." && pwd)
OUTPUT="$ROOT_DIR/../../Packages/TaptionAOMCodecs/TaptionAOMCodecs.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-aom-codecs-3.14.1"
SOURCE_ROOT="$BUILD_ROOT/source"
ARCHIVE="$ROOT_DIR/Source/libaom-3.14.1.tar.gz"

source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

rm -rf "$BUILD_ROOT"
mkdir -p "$SOURCE_ROOT"
tar -xzf "$ARCHIVE" -C "$SOURCE_ROOT"

build_slice() {
    name=$1
    sdk=$2
    target=$3
    sdk_path=$(xcrun --sdk "$sdk" --show-sdk-path)
    build_dir="$BUILD_ROOT/$name-build"
    object_dir="$BUILD_ROOT/$name-objects"
    framework="$BUILD_ROOT/$name/TaptionAOMCodecs.framework"

    cmake -S "$SOURCE_ROOT" -B "$build_dir" \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SYSTEM_NAME=iOS \
        -DCMAKE_OSX_SYSROOT="$sdk" \
        -DCMAKE_OSX_ARCHITECTURES=arm64 \
        -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0 \
        -DBUILD_SHARED_LIBS=OFF \
        -DCONFIG_AV1_DECODER=0 \
        -DCONFIG_AV1_ENCODER=1 \
        -DCONFIG_REALTIME_ONLY=0 \
        -DENABLE_EXAMPLES=OFF \
        -DENABLE_TESTS=OFF \
        -DENABLE_TOOLS=OFF \
        -DENABLE_DOCS=OFF \
        -DAOM_TARGET_CPU=arm64 \
        -DCMAKE_C_FLAGS="-fvisibility=hidden -ffunction-sections -fdata-sections" \
        -DCMAKE_CXX_FLAGS="-fvisibility=hidden -ffunction-sections -fdata-sections"
    cmake --build "$build_dir" --target aom -j4

    mkdir -p "$object_dir" "$framework/Headers" "$framework/Modules"
    xcrun --sdk "$sdk" clang++ \
        -std=c++17 -target "$target" -isysroot "$sdk_path" \
        -fPIC -fvisibility=hidden -O2 \
        -I"$SOURCE_ROOT" -I"$build_dir" -I"$ROOT_DIR/Bridge" \
        -c "$ROOT_DIR/Bridge/TaptionAOMCodecs.cc" \
        -o "$object_dir/TaptionAOMCodecs.o"
    xcrun --sdk "$sdk" libtool -static -o "$framework/TaptionAOMCodecs" \
        "$build_dir/libaom.a" "$object_dir/TaptionAOMCodecs.o"

    cp "$ROOT_DIR/Bridge/TaptionAOMCodecs.h" \
        "$framework/Headers/TaptionAOMCodecs.h"
    printf '%s\n' \
        'framework module TaptionAOMCodecs {' \
        '    umbrella header "TaptionAOMCodecs.h"' \
        '    export *' \
        '}' > "$framework/Modules/module.modulemap"
    printf '%s\n' \
        '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0"><dict>' \
        '<key>CFBundleExecutable</key><string>TaptionAOMCodecs</string>' \
        '<key>CFBundleIdentifier</key><string>com.taption.codec.TaptionAOMCodecs</string>' \
        '<key>CFBundleName</key><string>TaptionAOMCodecs</string>' \
        '<key>CFBundlePackageType</key><string>FMWK</string>' \
        '<key>CFBundleShortVersionString</key><string>3.14.1</string>' \
        '<key>CFBundleVersion</key><string>1</string>' \
        '<key>MinimumOSVersion</key><string>18.0</string>' \
        '</dict></plist>' > "$framework/Info.plist"
}

build_slice device iphoneos arm64-apple-ios18.0
build_slice simulator iphonesimulator arm64-apple-ios18.0-simulator

rm -rf "$OUTPUT"
xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionAOMCodecs.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionAOMCodecs.framework" \
    -output "$OUTPUT"

taption_build_lock_release
