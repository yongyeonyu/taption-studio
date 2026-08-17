#!/usr/bin/env bash
set -euo pipefail

# Builds the frozen, UI-free TaptionCoreEngine contract as an XCFramework.
#
# The app intentionally continues to consume Packages/TaptionCoreEngine as a
# local source package. This script is an explicit distribution path for a
# consumer that needs the frozen public contract; it must not be used to
# silently swap the app's canonical source integration for a binary.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
PACKAGE_ROOT="$IOS_ROOT/Packages/TaptionCoreEngine"
SOURCE_ROOT="$PACKAGE_ROOT/Sources/TaptionCoreEngine"
SOURCE_ROOT_RELATIVE="ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine"
API_CONTRACT_RELATIVE="ios/Packages/TaptionCoreEngine/API_CONTRACT.md"
VERSION_SOURCE="$SOURCE_ROOT/TaptionCoreEngineVersion.swift"
BINARY_CONSUMER="$PACKAGE_ROOT/Tests/TaptionCoreEngineBinaryConsumer/TaptionCoreEngineBinaryConsumer.swift"
MODULE_NAME="TaptionCoreEngine"
OUTPUT_DIRECTORY="$IOS_ROOT/build/TaptionCoreEngineXCFramework"
VERIFY_BINARY_CONSUMER=0

usage() {
  cat <<'USAGE'
Usage: build_taption_core_engine_xcframework.sh [--output <directory>] [--verify]

Builds TaptionCoreEngine.xcframework with arm64 iOS device and simulator
slices. The output is a distribution artifact only; the app continues to use
the local Swift package source.

  --output <directory>  Destination directory. Existing XCFrameworks are not
                        overwritten. Defaults to ios/build/TaptionCoreEngineXCFramework.
  --verify              Typecheck the public binary-consumer fixture against
                        each generated framework slice.
USAGE
}

while (( $# > 0 )); do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      OUTPUT_DIRECTORY="$2"
      shift 2
      ;;
    --verify)
      VERIFY_BINARY_CONSUMER=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      usage >&2
      exit 2
      ;;
  esac
done

if [[ ! -f "$VERSION_SOURCE" || ! -d "$SOURCE_ROOT" ]]; then
  echo "TaptionCoreEngine package source is missing." >&2
  exit 1
fi

CONTRACT_VERSION="$(sed -nE 's/.*static let current = "([^"]+)".*/\1/p' "$VERSION_SOURCE" | head -n 1)"
if [[ -z "$CONTRACT_VERSION" ]]; then
  echo "Unable to read TaptionCoreEngineVersion.current." >&2
  exit 1
fi

CONTRACT_TAG="engine-v$CONTRACT_VERSION"
if ! git -C "$REPOSITORY_ROOT" rev-parse -q --verify "refs/tags/$CONTRACT_TAG" >/dev/null; then
  echo "Missing frozen engine contract tag: $CONTRACT_TAG" >&2
  exit 1
fi

if [[ -n "$(git -C "$REPOSITORY_ROOT" ls-files --others -- "$SOURCE_ROOT_RELATIVE")" ]] \
    || ! git -C "$REPOSITORY_ROOT" diff --quiet "$CONTRACT_TAG" -- \
      "$SOURCE_ROOT_RELATIVE" "$API_CONTRACT_RELATIVE"; then
  echo "TaptionCoreEngine source/API differs from frozen contract tag: $CONTRACT_TAG" >&2
  echo "Create an approved engine contract version and tag before rebuilding." >&2
  exit 1
fi

SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-list -n 1 "$CONTRACT_TAG")"
ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
if [[ -e "$ARTIFACT_PATH" ]]; then
  echo "Refusing to overwrite existing XCFramework: $ARTIFACT_PATH" >&2
  exit 1
fi

mkdir -p "$OUTPUT_DIRECTORY"

source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

SCRATCH_DIRECTORY="$(mktemp -d "$OUTPUT_DIRECTORY/.${MODULE_NAME}.work.XXXXXX")"

cleanup() {
  local exit_code=$?
  if [[ -n "${SCRATCH_DIRECTORY:-}" && -d "$SCRATCH_DIRECTORY" && "$SCRATCH_DIRECTORY" == "$OUTPUT_DIRECTORY/.${MODULE_NAME}.work."* ]]; then
    rm -rf "$SCRATCH_DIRECTORY" || true
  fi
  taption_build_lock_release || true
  return "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

SOURCE_FILES=()
while IFS= read -r source_file; do
  # The app-facing source package resolves these public names through the
  # sealed TaptionWaveformRuntime dependency. The standalone full-engine
  # distribution remains monolithic, so compile the canonical policy sources
  # below and omit only the package compatibility aliases.
  if [[ "$(basename "$source_file")" == "TaptionWaveformRuntimeCompatibility.swift" ]]; then
    continue
  fi
  SOURCE_FILES+=("$source_file")
done < <(find "$SOURCE_ROOT" -type f -name '*.swift' -print | sort)

if (( ${#SOURCE_FILES[@]} == 0 )); then
  echo "TaptionCoreEngine has no Swift sources." >&2
  exit 1
fi

create_info_plist() {
  local plist_path="$1"
  local platform_name="$2"

  plutil -create xml1 "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $MODULE_NAME" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.core-engine" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string 18.0" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string $platform_name" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCoreEngineContractVersion string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCoreEngineContractTag string $CONTRACT_TAG" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCoreEngineSourceRevision string $SOURCE_REVISION" "$plist_path"
}

compile_slice() {
  local sdk_name="$1"
  local target_triple="$2"
  local module_triple="$3"
  local platform_name="$4"
  local slice_name="$5"
  local slice_root="$SCRATCH_DIRECTORY/$slice_name"
  local framework_path="$slice_root/$MODULE_NAME.framework"
  local frame_module_dir="$framework_path/Modules/$MODULE_NAME.swiftmodule"
  local sdk_path

  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  mkdir -p "$frame_module_dir"
  create_info_plist "$framework_path/Info.plist" "$platform_name"

  xcrun --sdk "$sdk_name" swiftc \
    -parse-as-library \
    -target "$target_triple" \
    -sdk "$sdk_path" \
    -language-mode 6 \
    -O \
    -enable-library-evolution \
    -emit-library \
    -emit-module \
    -module-name "$MODULE_NAME" \
    -emit-module-path "$frame_module_dir/$module_triple.swiftmodule" \
    -emit-module-interface-path "$frame_module_dir/$module_triple.swiftinterface" \
    -emit-api-descriptor-path "$frame_module_dir/$module_triple.api.json" \
    -o "$framework_path/$MODULE_NAME" \
    -Xlinker -install_name \
    -Xlinker "@rpath/$MODULE_NAME.framework/$MODULE_NAME" \
    "${SOURCE_FILES[@]}"

  [[ -f "$framework_path/$MODULE_NAME" ]] || {
    echo "Framework executable was not emitted for $slice_name." >&2
    exit 1
  }
  [[ -f "$frame_module_dir/$module_triple.swiftinterface" ]] || {
    echo "Stable module interface was not emitted for $slice_name." >&2
    exit 1
  }
  plutil -lint "$framework_path/Info.plist" >/dev/null
}

verify_binary_consumer() {
  local sdk_name="$1"
  local target_triple="$2"
  local framework_parent="$3"
  local sdk_path

  [[ -f "$BINARY_CONSUMER" ]] || {
    echo "Missing public binary-consumer fixture: $BINARY_CONSUMER" >&2
    exit 1
  }
  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  xcrun --sdk "$sdk_name" swiftc \
    -typecheck \
    -target "$target_triple" \
    -sdk "$sdk_path" \
    -F "$framework_parent" \
    "$BINARY_CONSUMER"
}

compile_slice iphoneos arm64-apple-ios18.0 arm64-apple-ios iPhoneOS ios-device
compile_slice iphonesimulator arm64-apple-ios18.0-simulator arm64-apple-ios-simulator iPhoneSimulator ios-simulator

xcodebuild -create-xcframework \
  -framework "$SCRATCH_DIRECTORY/ios-device/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/ios-simulator/$MODULE_NAME.framework" \
  -output "$ARTIFACT_PATH"

plutil -lint "$ARTIFACT_PATH/Info.plist" >/dev/null
[[ -d "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework" ]] || {
  echo "Missing arm64 iOS device framework slice." >&2
  exit 1
}
[[ -d "$ARTIFACT_PATH/ios-arm64-simulator/$MODULE_NAME.framework" ]] || {
  echo "Missing arm64 iOS simulator framework slice." >&2
  exit 1
}

if (( VERIFY_BINARY_CONSUMER )); then
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
fi

printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
