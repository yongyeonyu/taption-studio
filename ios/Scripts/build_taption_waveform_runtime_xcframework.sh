#!/usr/bin/env bash
set -euo pipefail

# Builds the two stabilized waveform geometry policies as a sealed binary
# dependency of TaptionCoreEngine. The canonical sources stay in the repository
# for review, but the package target excludes them: changing source alone cannot
# change the shipping app until this artifact is deliberately regenerated.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
PACKAGE_ROOT="$IOS_ROOT/Packages/TaptionCoreEngine"
MODULE_NAME="TaptionWaveformRuntime"
OUTPUT_DIRECTORY="$PACKAGE_ROOT/Binaries"
VERSION_SOURCE="$PACKAGE_ROOT/Sources/TaptionCoreEngine/Waveform/TaptionWaveformRuntimeVersion.swift"
BINARY_CONSUMER="$PACKAGE_ROOT/Tests/TaptionCoreEngineBinaryConsumer/TaptionWaveformRuntimeBinaryConsumer.swift"
VERIFY_BINARY_CONSUMER=0
VERIFY_EXISTING=0

SOURCE_PATHS=(
  "ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Waveform/WaveformRasterSafeWindowPolicy.swift"
  "ios/Packages/TaptionCoreEngine/Sources/TaptionCoreEngine/Waveform/WaveformRetainedPagePlan.swift"
)

usage() {
  cat <<'USAGE'
Usage: build_taption_waveform_runtime_xcframework.sh [--output <directory>] [--verify]
       build_taption_waveform_runtime_xcframework.sh [--output <directory>] --verify-existing

Builds the sealed TaptionWaveformRuntime.xcframework from the committed
waveform geometry sources for iOS device, iOS simulator and Apple-silicon
macOS package-test consumers. Existing artifacts are never overwritten.

  --output <directory>  Artifact and lock destination. Defaults to the
                        TaptionCoreEngine package's Binaries directory.
  --verify              Typecheck the direct binary-consumer fixture after
                        building.
  --verify-existing     Verify source and binary hashes, embedded metadata and
                        all three binary-consumer slices without rebuilding.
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
    --verify-existing)
      VERIFY_EXISTING=1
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

ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
SOURCE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.sources.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"

CONTRACT_VERSION="$(sed -nE 's/.*static let current = "([^"]+)".*/\1/p' "$VERSION_SOURCE" | head -n 1)"
if [[ -z "$CONTRACT_VERSION" ]]; then
  echo "Unable to read TaptionWaveformRuntimeVersion.current." >&2
  exit 1
fi

POLICY_SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse HEAD)"
LOCKED_POLICY_SOURCE_REVISION=""
SOURCE_FILES=()
for relative_path in "${SOURCE_PATHS[@]}"; do
  source_file="$REPOSITORY_ROOT/$relative_path"
  [[ -f "$source_file" ]] || {
    echo "Missing locked waveform source: $relative_path" >&2
    exit 1
  }
  git -C "$REPOSITORY_ROOT" ls-files --error-unmatch "$relative_path" >/dev/null
  if ! git -C "$REPOSITORY_ROOT" diff --quiet HEAD -- "$relative_path"; then
    echo "Refusing to freeze an uncommitted waveform source: $relative_path" >&2
    exit 1
  fi
  SOURCE_FILES+=("$source_file")
done

verify_binary_consumer() {
  local sdk_name="$1"
  local target_triple="$2"
  local framework_parent="$3"
  local sdk_path

  [[ -f "$BINARY_CONSUMER" ]] || {
    echo "Missing waveform binary-consumer fixture: $BINARY_CONSUMER" >&2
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

verify_metadata() {
  [[ -f "$METADATA_PATH" ]] || {
    echo "Missing waveform runtime metadata: $METADATA_PATH" >&2
    exit 1
  }
  local locked_module locked_version locked_revision
  locked_module="$(/usr/libexec/PlistBuddy -c 'Print :ModuleName' "$METADATA_PATH")"
  locked_version="$(/usr/libexec/PlistBuddy -c 'Print :ContractVersion' "$METADATA_PATH")"
  locked_revision="$(/usr/libexec/PlistBuddy -c 'Print :PolicySourceRevision' "$METADATA_PATH")"
  [[ "$locked_module" == "$MODULE_NAME" ]] || {
    echo "Waveform runtime module metadata mismatch." >&2
    exit 1
  }
  [[ "$locked_version" == "$CONTRACT_VERSION" ]] || {
    echo "Waveform runtime contract version mismatch." >&2
    exit 1
  }
  if ! git -C "$REPOSITORY_ROOT" cat-file -e "${locked_revision}^{commit}" 2>/dev/null; then
    echo "Waveform runtime policy-source revision is not available in this repository." >&2
    exit 1
  fi
  local relative_path locked_blob current_blob
  for relative_path in "${SOURCE_PATHS[@]}"; do
    if ! locked_blob="$(
      git -C "$REPOSITORY_ROOT" rev-parse "${locked_revision}:${relative_path}" 2>/dev/null
    )"; then
      echo "Waveform runtime source is missing from locked revision: $relative_path" >&2
      exit 1
    fi
    current_blob="$(git -C "$REPOSITORY_ROOT" hash-object "$REPOSITORY_ROOT/$relative_path")"
    [[ "$locked_blob" == "$current_blob" ]] || {
      echo "Waveform runtime source no longer matches locked revision: $relative_path" >&2
      exit 1
    }
  done
  LOCKED_POLICY_SOURCE_REVISION="$locked_revision"
}

verify_embedded_metadata() {
  local framework_info embedded_module embedded_version embedded_revision
  for framework_info in \
    "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/ios-arm64-simulator/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/macos-arm64/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/ios-arm64-maccatalyst/$MODULE_NAME.framework/Resources/Info.plist"
  do
    [[ -f "$framework_info" ]] || {
      echo "Missing waveform runtime framework metadata: $framework_info" >&2
      exit 1
    }
    embedded_module="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$framework_info")"
    embedded_version="$(
      /usr/libexec/PlistBuddy -c 'Print :TaptionWaveformRuntimeContractVersion' "$framework_info"
    )"
    embedded_revision="$(
      /usr/libexec/PlistBuddy -c 'Print :TaptionWaveformRuntimePolicySourceRevision' "$framework_info"
    )"
    [[ "$embedded_module" == "$MODULE_NAME" ]] || {
      echo "Embedded waveform runtime module metadata mismatch." >&2
      exit 1
    }
    [[ "$embedded_version" == "$CONTRACT_VERSION" ]] || {
      echo "Embedded waveform runtime contract version mismatch." >&2
      exit 1
    }
    [[ "$embedded_revision" == "$LOCKED_POLICY_SOURCE_REVISION" ]] || {
      echo "Embedded waveform runtime policy-source revision mismatch." >&2
      exit 1
    }
  done
}

verify_lock_file_sets() {
  local expected_source_paths locked_source_paths expected_binary_paths locked_binary_paths
  expected_source_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  locked_source_paths="$(awk '{ print $2 }' "$SOURCE_LOCK" | LC_ALL=C sort)"
  [[ "$locked_source_paths" == "$expected_source_paths" ]] || {
    echo "Waveform runtime source file set does not match source lock." >&2
    exit 1
  }

  expected_binary_paths="$(
    cd "$OUTPUT_DIRECTORY"
    find "$MODULE_NAME.xcframework" -type f -print | LC_ALL=C sort
  )"
  locked_binary_paths="$(awk '{ print $2 }' "$BINARY_LOCK" | LC_ALL=C sort)"
  [[ "$locked_binary_paths" == "$expected_binary_paths" ]] || {
    echo "Waveform runtime artifact file set does not match binary lock." >&2
    exit 1
  }
}

verify_existing() {
  [[ -d "$ARTIFACT_PATH" ]] || {
    echo "Missing sealed waveform XCFramework: $ARTIFACT_PATH" >&2
    exit 1
  }
  [[ -f "$SOURCE_LOCK" && -f "$BINARY_LOCK" ]] || {
    echo "Missing waveform source or binary hash lock." >&2
    exit 1
  }
  verify_lock_file_sets
  (
    cd "$REPOSITORY_ROOT"
    shasum -a 256 -c "$SOURCE_LOCK"
  )
  (
    cd "$OUTPUT_DIRECTORY"
    shasum -a 256 -c "$(basename "$BINARY_LOCK")"
  )
  verify_metadata
  verify_embedded_metadata
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
  verify_binary_consumer macosx arm64-apple-macos15.0 "$ARTIFACT_PATH/macos-arm64"
  # The Catalyst slice is added by add_catalyst_slice_taption_waveform_runtime.sh.
  verify_binary_consumer macosx arm64-apple-ios18.0-macabi "$ARTIFACT_PATH/ios-arm64-maccatalyst"
  printf 'VERIFIED_XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
  printf 'CONTRACT_VERSION=%s\n' "$CONTRACT_VERSION"
  printf 'POLICY_SOURCE_REVISION=%s\n' "$LOCKED_POLICY_SOURCE_REVISION"
}

if (( VERIFY_EXISTING )); then
  verify_existing
  exit 0
fi

if [[ -e "$ARTIFACT_PATH" || -e "$SOURCE_LOCK" || -e "$BINARY_LOCK" || -e "$METADATA_PATH" ]]; then
  echo "Refusing to overwrite an existing sealed waveform runtime or lock." >&2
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

create_info_plist() {
  local plist_path="$1"
  local platform_name="$2"
  local minimum_os_version="$3"

  plutil -create xml1 "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $MODULE_NAME" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.waveform-runtime" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string $minimum_os_version" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string $platform_name" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionWaveformRuntimeContractVersion string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionWaveformRuntimePolicySourceRevision string $POLICY_SOURCE_REVISION" "$plist_path"
}

compile_slice() {
  local sdk_name="$1"
  local target_triple="$2"
  local module_triple="$3"
  local platform_name="$4"
  local slice_name="$5"
  local minimum_os_version="$6"
  local slice_root="$SCRATCH_DIRECTORY/$slice_name"
  local framework_path="$slice_root/$MODULE_NAME.framework"
  local framework_module_dir="$framework_path/Modules/$MODULE_NAME.swiftmodule"
  local sdk_path

  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  mkdir -p "$framework_module_dir"
  create_info_plist "$framework_path/Info.plist" "$platform_name" "$minimum_os_version"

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
    -emit-module-path "$framework_module_dir/$module_triple.swiftmodule" \
    -emit-module-interface-path "$framework_module_dir/$module_triple.swiftinterface" \
    -emit-api-descriptor-path "$framework_module_dir/$module_triple.api.json" \
    -o "$framework_path/$MODULE_NAME" \
    -Xlinker -install_name \
    -Xlinker "@rpath/$MODULE_NAME.framework/$MODULE_NAME" \
    "${SOURCE_FILES[@]}"

  [[ -f "$framework_path/$MODULE_NAME" ]] || {
    echo "Framework executable was not emitted for $slice_name." >&2
    exit 1
  }
  [[ -f "$framework_module_dir/$module_triple.swiftinterface" ]] || {
    echo "Stable module interface was not emitted for $slice_name." >&2
    exit 1
  }
  plutil -lint "$framework_path/Info.plist" >/dev/null
}

compile_slice iphoneos arm64-apple-ios18.0 arm64-apple-ios iPhoneOS ios-device 18.0
compile_slice iphonesimulator arm64-apple-ios18.0-simulator arm64-apple-ios-simulator iPhoneSimulator ios-simulator 18.0
compile_slice macosx arm64-apple-macos15.0 arm64-apple-macos MacOSX macos 15.0

xcodebuild -create-xcframework \
  -framework "$SCRATCH_DIRECTORY/ios-device/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/ios-simulator/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/macos/$MODULE_NAME.framework" \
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
[[ -d "$ARTIFACT_PATH/macos-arm64/$MODULE_NAME.framework" ]] || {
  echo "Missing arm64 macOS framework slice." >&2
  exit 1
}

(
  cd "$REPOSITORY_ROOT"
  shasum -a 256 "${SOURCE_PATHS[@]}"
) > "$SOURCE_LOCK"
(
  cd "$OUTPUT_DIRECTORY"
  find "$MODULE_NAME.xcframework" -type f -print \
    | LC_ALL=C sort \
    | while IFS= read -r artifact_file; do
        shasum -a 256 "$artifact_file"
      done
) > "$BINARY_LOCK"

plutil -create xml1 "$METADATA_PATH"
/usr/libexec/PlistBuddy -c "Add :ModuleName string $MODULE_NAME" "$METADATA_PATH"
/usr/libexec/PlistBuddy -c "Add :ContractVersion string $CONTRACT_VERSION" "$METADATA_PATH"
/usr/libexec/PlistBuddy -c "Add :PolicySourceRevision string $POLICY_SOURCE_REVISION" "$METADATA_PATH"
/usr/libexec/PlistBuddy -c "Add :SourceLockFile string $(basename "$SOURCE_LOCK")" "$METADATA_PATH"
/usr/libexec/PlistBuddy -c "Add :BinaryLockFile string $(basename "$BINARY_LOCK")" "$METADATA_PATH"

if (( VERIFY_BINARY_CONSUMER )); then
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
  verify_binary_consumer macosx arm64-apple-macos15.0 "$ARTIFACT_PATH/macos-arm64"
fi

printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'CONTRACT_VERSION=%s\n' "$CONTRACT_VERSION"
printf 'POLICY_SOURCE_REVISION=%s\n' "$POLICY_SOURCE_REVISION"
