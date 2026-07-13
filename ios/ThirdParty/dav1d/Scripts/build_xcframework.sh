#!/bin/sh
set -eu

# Apple libtool otherwise records wall-clock timestamps in every archive
# member, making byte-identical source rebuilds impossible.
export ZERO_AR_DATE=1

ROOT_DIR=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
ARCHIVE="$ROOT_DIR/Source/dav1d-1.5.2.tar.xz"
OUTPUT="$ROOT_DIR/../../Packages/TaptionDav1d/TaptionDav1d.xcframework"
BUILD_ROOT="${TMPDIR:-/tmp}/taption-dav1d-1.5.2"
SOURCE_ROOT="$BUILD_ROOT/source"

rm -rf "$BUILD_ROOT"
mkdir -p "$SOURCE_ROOT"
tar -xf "$ARCHIVE" -C "$SOURCE_ROOT" --strip-components=1

build_slice() {
    name=$1
    sdk=$2
    target=$3
    minimum_flag=$4
    sdk_path=$(xcrun --sdk "$sdk" --show-sdk-path)
    build_dir="$BUILD_ROOT/$name-build"
    install_dir="$BUILD_ROOT/$name-install"
    framework="$BUILD_ROOT/$name/TaptionDav1d.framework"
    cross_file="$BUILD_ROOT/$name.cross"

    case "$sdk" in
        iphoneos|iphonesimulator) system=ios ;;
        *) exit 2 ;;
    esac

    printf '%s\n' \
        '[binaries]' \
        "c = '$(xcrun --sdk "$sdk" -f clang)'" \
        "ar = '$(xcrun --sdk "$sdk" -f ar)'" \
        "strip = '$(xcrun --sdk "$sdk" -f strip)'" \
        "pkg-config = 'false'" \
        '' \
        '[host_machine]' \
        "system = '$system'" \
        "cpu_family = 'aarch64'" \
        "cpu = 'arm64'" \
        "endian = 'little'" \
        '' \
        '[built-in options]' \
        "c_args = ['$minimum_flag', '-arch', 'arm64', '-isysroot', '$sdk_path']" \
        "c_link_args = ['$minimum_flag', '-arch', 'arm64', '-isysroot', '$sdk_path']" \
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
    xcrun --sdk "$sdk" clang -target "$target" -isysroot "$sdk_path" \
        -O2 -fPIC -I "$install_dir/include" -I "$ROOT_DIR/Bridge" \
        -c "$ROOT_DIR/Bridge/TaptionDav1d.c" -o "$BUILD_ROOT/$name-bridge.o"
    xcrun --sdk "$sdk" libtool -static -o "$framework/TaptionDav1d" \
        "$install_dir/lib/libdav1d.a" "$BUILD_ROOT/$name-bridge.o"
    cp "$ROOT_DIR/Bridge/TaptionDav1d.h" "$framework/Headers/TaptionDav1d.h"
    printf '%s\n' \
        'framework module TaptionDav1d {' \
        '    umbrella header "TaptionDav1d.h"' \
        '    export *' \
        '}' > "$framework/Modules/module.modulemap"
    printf '%s\n' \
        '<?xml version="1.0" encoding="UTF-8"?>' \
        '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
        '<plist version="1.0"><dict>' \
        '<key>CFBundleExecutable</key><string>TaptionDav1d</string>' \
        '<key>CFBundleIdentifier</key><string>com.taption.codec.TaptionDav1d</string>' \
        '<key>CFBundleName</key><string>TaptionDav1d</string>' \
        '<key>CFBundlePackageType</key><string>FMWK</string>' \
        '<key>MinimumOSVersion</key><string>18.0</string>' \
        '</dict></plist>' > "$framework/Info.plist"
}

build_slice device iphoneos arm64-apple-ios18.0 -miphoneos-version-min=18.0
build_slice simulator iphonesimulator arm64-apple-ios18.0-simulator -mios-simulator-version-min=18.0

rm -rf "$OUTPUT"
xcodebuild -create-xcframework \
    -framework "$BUILD_ROOT/device/TaptionDav1d.framework" \
    -framework "$BUILD_ROOT/simulator/TaptionDav1d.framework" \
    -output "$OUTPUT"
