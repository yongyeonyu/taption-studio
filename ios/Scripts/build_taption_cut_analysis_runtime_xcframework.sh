#!/usr/bin/env bash
set -euo pipefail

# Builds the frozen TaptionCutAnalysisKit v1 public contract as an XCFramework.
# Publication is permitted only from the exact commit targeted by the annotated
# cut-analysis-v1.0.0 tag. Existing artifacts and lock files are never replaced.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
PACKAGE_ROOT="$IOS_ROOT/Packages/TaptionCutAnalysisKit"
LIBRARY_SOURCE_ROOT="$PACKAGE_ROOT/Sources/TaptionCutAnalysisKit"
LIBRARY_SOURCE_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Sources/TaptionCutAnalysisKit"
PROFILE_RELATIVE="$LIBRARY_SOURCE_RELATIVE/Resources/default-cut-analysis-profile-v1.json"
PACKAGE_MANIFEST_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Package.swift"
RUNTIME_PACKAGE_MANIFEST_RELATIVE="ios/Packages/TaptionCutAnalysisRuntime/Package.swift"
API_CONTRACT_RELATIVE="ios/Packages/TaptionCutAnalysisKit/API_CONTRACT.md"
BUILD_SCRIPT_RELATIVE="ios/Scripts/build_taption_cut_analysis_runtime_xcframework.sh"
BINARY_CONSUMER_RELATIVE="ios/Packages/TaptionCutAnalysisKit/Tests/TaptionCutAnalysisKitBinaryConsumer/TaptionCutAnalysisKitBinaryConsumer.swift"
BINARY_CONSUMER="$REPOSITORY_ROOT/$BINARY_CONSUMER_RELATIVE"

MODULE_NAME="TaptionCutAnalysisKit"
CONTRACT_VERSION="1.0.0"
CONTRACT_TAG="cut-analysis-v$CONTRACT_VERSION"
OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCutAnalysisRuntime"
VERIFY_EXISTING=0

SOURCE_PATHS=()
SOURCE_FILES=()
SOURCE_REVISION=""
SOURCE_SET_SHA256=""
PROFILE_SHA256=""
LOCKED_SOURCE_REVISION=""
PUBLISH_STARTED=0
PUBLISH_SUCCEEDED=0

usage() {
  cat <<'USAGE'
Usage: build_taption_cut_analysis_runtime_xcframework.sh [--output <directory>]
       build_taption_cut_analysis_runtime_xcframework.sh [--output <directory>] --verify-existing

Builds the tagged TaptionCutAnalysisKit v1.0.0 contract for arm64 iOS device,
arm64 iOS simulator and arm64 macOS consumers. The build always emits stable
module interfaces and typechecks a direct binary consumer against all slices.

  --output <directory>  Artifact and lock destination. Defaults to
                        ios/Packages/TaptionCutAnalysisRuntime.
  --verify-existing     Verify tag identity, source/profile/binary hashes,
                        embedded metadata, stable interfaces and binary
                        consumer typechecking without rebuilding.
USAGE
}

while (( $# > 0 )); do
  case "$1" in
    --output)
      [[ $# -ge 2 ]] || { usage >&2; exit 2; }
      OUTPUT_DIRECTORY="$2"
      shift 2
      ;;
    --verify-existing)
      VERIFY_EXISTING=1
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
PROFILE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.profile.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"

SEAL_POLICY_PATHS=(
  "$PROFILE_RELATIVE"
  "$PACKAGE_MANIFEST_RELATIVE"
  "$RUNTIME_PACKAGE_MANIFEST_RELATIVE"
  "$API_CONTRACT_RELATIVE"
  "$BUILD_SCRIPT_RELATIVE"
  "$BINARY_CONSUMER_RELATIVE"
)

collect_source_paths() {
  local source_file relative_path tracked_paths current_paths
  SOURCE_PATHS=()
  SOURCE_FILES=()

  [[ -d "$LIBRARY_SOURCE_ROOT" ]] || {
    echo "Missing TaptionCutAnalysisKit source root." >&2
    exit 1
  }

  while IFS= read -r source_file; do
    relative_path="${source_file#"$REPOSITORY_ROOT/"}"
    SOURCE_PATHS+=("$relative_path")
    SOURCE_FILES+=("$source_file")
  done < <(find "$LIBRARY_SOURCE_ROOT" -type f -name '*.swift' -print | LC_ALL=C sort)

  (( ${#SOURCE_PATHS[@]} > 0 )) || {
    echo "TaptionCutAnalysisKit has no Swift library sources." >&2
    exit 1
  }

  tracked_paths="$({
    git -C "$REPOSITORY_ROOT" ls-files "$LIBRARY_SOURCE_RELATIVE"
  } | awk '/\.swift$/' | LC_ALL=C sort)"
  current_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  [[ "$tracked_paths" == "$current_paths" ]] || {
    echo "TaptionCutAnalysisKit source set differs from the tracked source set." >&2
    exit 1
  }
}

require_annotated_tag_at_revision() {
  local tag_name="$1"
  local expected_revision="$2"
  local tag_type tag_revision

  if ! tag_type="$(git -C "$REPOSITORY_ROOT" cat-file -t "refs/tags/$tag_name" 2>/dev/null)"; then
    echo "Missing frozen cut-analysis contract tag: $tag_name" >&2
    exit 1
  fi
  [[ "$tag_type" == "tag" ]] || {
    echo "Cut-analysis contract tag must be annotated: $tag_name" >&2
    exit 1
  }
  tag_revision="$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$tag_name^{commit}")"
  [[ "$tag_revision" == "$expected_revision" ]] || {
    echo "Cut-analysis contract tag does not target source revision $expected_revision." >&2
    exit 1
  }
}

verify_path_at_revision() {
  local relative_path="$1"
  local revision="$2"
  local locked_blob current_blob

  [[ -f "$REPOSITORY_ROOT/$relative_path" ]] || {
    echo "Missing frozen cut-analysis input: $relative_path" >&2
    exit 1
  }
  git -C "$REPOSITORY_ROOT" ls-files --error-unmatch "$relative_path" >/dev/null
  if ! git -C "$REPOSITORY_ROOT" diff --quiet "$revision" -- "$relative_path"; then
    echo "Refusing an uncommitted cut-analysis input: $relative_path" >&2
    exit 1
  fi
  if ! locked_blob="$(git -C "$REPOSITORY_ROOT" rev-parse "$revision:$relative_path" 2>/dev/null)"; then
    echo "Cut-analysis input is missing from source revision: $relative_path" >&2
    exit 1
  fi
  current_blob="$(git -C "$REPOSITORY_ROOT" hash-object "$REPOSITORY_ROOT/$relative_path")"
  [[ "$locked_blob" == "$current_blob" ]] || {
    echo "Cut-analysis input no longer matches source revision: $relative_path" >&2
    exit 1
  }
}

verify_frozen_inputs() {
  local revision="$1"
  local expected_source_paths locked_source_paths relative_path

  expected_source_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  locked_source_paths="$({
    git -C "$REPOSITORY_ROOT" ls-tree -r --name-only "$revision" -- "$LIBRARY_SOURCE_RELATIVE"
  } | awk '/\.swift$/' | LC_ALL=C sort)"
  [[ "$locked_source_paths" == "$expected_source_paths" ]] || {
    echo "TaptionCutAnalysisKit source set does not match source revision." >&2
    exit 1
  }

  for relative_path in "${SOURCE_PATHS[@]}" "${SEAL_POLICY_PATHS[@]}"; do
    verify_path_at_revision "$relative_path" "$revision"
  done
}

compute_input_hashes() {
  local source_hash_lines
  source_hash_lines="$(
    cd "$REPOSITORY_ROOT"
    shasum -a 256 "${SOURCE_PATHS[@]}"
  )"
  SOURCE_SET_SHA256="$(printf '%s\n' "$source_hash_lines" | shasum -a 256 | awk '{ print $1 }')"
  PROFILE_SHA256="$(shasum -a 256 "$REPOSITORY_ROOT/$PROFILE_RELATIVE" | awk '{ print $1 }')"
}

verify_binary_consumer() {
  local sdk_name="$1"
  local target_triple="$2"
  local framework_parent="$3"
  local sdk_path

  [[ -f "$BINARY_CONSUMER" ]] || {
    echo "Missing cut-analysis binary-consumer fixture: $BINARY_CONSUMER" >&2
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

verify_slice() {
  local artifact_root="$1"
  local slice_name="$2"
  local module_triple="$3"
  local framework_path="$artifact_root/$slice_name/$MODULE_NAME.framework"
  local module_directory="$framework_path/Modules/$MODULE_NAME.swiftmodule"

  [[ -f "$framework_path/$MODULE_NAME" ]] || {
    echo "Missing cut-analysis framework executable for slice: $slice_name" >&2
    exit 1
  }
  [[ -f "$module_directory/$module_triple.swiftinterface" ]] || {
    echo "Missing stable cut-analysis module interface for slice: $slice_name" >&2
    exit 1
  }
  [[ -f "$module_directory/$module_triple.api.json" ]] || {
    echo "Missing cut-analysis API descriptor for slice: $slice_name" >&2
    exit 1
  }
  plutil -lint "$framework_path/Info.plist" >/dev/null
}

read_metadata_value() {
  local key="$1"
  /usr/libexec/PlistBuddy -c "Print :$key" "$METADATA_PATH"
}

verify_lock_file_sets() {
  local expected_source_paths locked_source_paths expected_profile_paths
  local locked_profile_paths expected_binary_paths locked_binary_paths

  expected_source_paths="$(printf '%s\n' "${SOURCE_PATHS[@]}" | LC_ALL=C sort)"
  locked_source_paths="$(awk '{ print $2 }' "$SOURCE_LOCK" | LC_ALL=C sort)"
  [[ "$locked_source_paths" == "$expected_source_paths" ]] || {
    echo "Cut-analysis source file set does not match source lock." >&2
    exit 1
  }

  expected_profile_paths="$PROFILE_RELATIVE"
  locked_profile_paths="$(awk '{ print $2 }' "$PROFILE_LOCK" | LC_ALL=C sort)"
  [[ "$locked_profile_paths" == "$expected_profile_paths" ]] || {
    echo "Cut-analysis profile file set does not match profile lock." >&2
    exit 1
  }

  expected_binary_paths="$(
    cd "$OUTPUT_DIRECTORY"
    find "$MODULE_NAME.xcframework" -type f -print | LC_ALL=C sort
  )"
  locked_binary_paths="$(awk '{ print $2 }' "$BINARY_LOCK" | LC_ALL=C sort)"
  [[ "$locked_binary_paths" == "$expected_binary_paths" ]] || {
    echo "Cut-analysis artifact file set does not match binary lock." >&2
    exit 1
  }
}

verify_metadata() {
  local locked_module locked_version locked_tag locked_revision
  local locked_source_hash locked_profile_hash tag_revision

  [[ -f "$METADATA_PATH" ]] || {
    echo "Missing cut-analysis lock metadata: $METADATA_PATH" >&2
    exit 1
  }
  locked_module="$(read_metadata_value ModuleName)"
  locked_version="$(read_metadata_value ContractVersion)"
  locked_tag="$(read_metadata_value ContractTag)"
  locked_revision="$(read_metadata_value SourceRevision)"
  locked_source_hash="$(read_metadata_value SourceSetSHA256)"
  locked_profile_hash="$(read_metadata_value ProfileSHA256)"

  [[ "$locked_module" == "$MODULE_NAME" ]] || {
    echo "Cut-analysis module metadata mismatch." >&2
    exit 1
  }
  [[ "$locked_version" == "$CONTRACT_VERSION" ]] || {
    echo "Cut-analysis contract version metadata mismatch." >&2
    exit 1
  }
  [[ "$locked_tag" == "$CONTRACT_TAG" ]] || {
    echo "Cut-analysis contract tag metadata mismatch." >&2
    exit 1
  }
  git -C "$REPOSITORY_ROOT" cat-file -e "${locked_revision}^{commit}" 2>/dev/null || {
    echo "Sealed cut-analysis revision is unavailable in this repository." >&2
    exit 1
  }
  require_annotated_tag_at_revision "$locked_tag" "$locked_revision"
  tag_revision="$(git -C "$REPOSITORY_ROOT" rev-parse "refs/tags/$locked_tag^{commit}")"
  [[ "$tag_revision" == "$locked_revision" ]] || {
    echo "Cut-analysis metadata and annotated tag resolve to different commits." >&2
    exit 1
  }

  verify_frozen_inputs "$locked_revision"
  compute_input_hashes
  [[ "$locked_source_hash" == "$SOURCE_SET_SHA256" ]] || {
    echo "Cut-analysis source-set hash metadata mismatch." >&2
    exit 1
  }
  [[ "$locked_profile_hash" == "$PROFILE_SHA256" ]] || {
    echo "Cut-analysis profile hash metadata mismatch." >&2
    exit 1
  }
  LOCKED_SOURCE_REVISION="$locked_revision"
}

verify_embedded_metadata() {
  local framework_info embedded_module embedded_version embedded_tag
  local embedded_revision embedded_source_hash embedded_profile_hash

  for framework_info in \
    "$ARTIFACT_PATH/ios-arm64/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/ios-arm64-simulator/$MODULE_NAME.framework/Info.plist" \
    "$ARTIFACT_PATH/macos-arm64/$MODULE_NAME.framework/Info.plist"
  do
    [[ -f "$framework_info" ]] || {
      echo "Missing cut-analysis framework metadata: $framework_info" >&2
      exit 1
    }
    embedded_module="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$framework_info")"
    embedded_version="$(/usr/libexec/PlistBuddy -c 'Print :TaptionCutAnalysisKitContractVersion' "$framework_info")"
    embedded_tag="$(/usr/libexec/PlistBuddy -c 'Print :TaptionCutAnalysisKitContractTag' "$framework_info")"
    embedded_revision="$(/usr/libexec/PlistBuddy -c 'Print :TaptionCutAnalysisKitSourceRevision' "$framework_info")"
    embedded_source_hash="$(/usr/libexec/PlistBuddy -c 'Print :TaptionCutAnalysisKitSourceSetSHA256' "$framework_info")"
    embedded_profile_hash="$(/usr/libexec/PlistBuddy -c 'Print :TaptionCutAnalysisKitProfileSHA256' "$framework_info")"
    [[ "$embedded_module" == "$MODULE_NAME" ]] || {
      echo "Embedded cut-analysis module metadata mismatch." >&2
      exit 1
    }
    [[ "$embedded_version" == "$CONTRACT_VERSION" ]] || {
      echo "Embedded cut-analysis version metadata mismatch." >&2
      exit 1
    }
    [[ "$embedded_tag" == "$CONTRACT_TAG" ]] || {
      echo "Embedded cut-analysis tag metadata mismatch." >&2
      exit 1
    }
    [[ "$embedded_revision" == "$LOCKED_SOURCE_REVISION" ]] || {
      echo "Embedded cut-analysis revision metadata mismatch." >&2
      exit 1
    }
    [[ "$embedded_source_hash" == "$SOURCE_SET_SHA256" ]] || {
      echo "Embedded cut-analysis source hash mismatch." >&2
      exit 1
    }
    [[ "$embedded_profile_hash" == "$PROFILE_SHA256" ]] || {
      echo "Embedded cut-analysis profile hash mismatch." >&2
      exit 1
    }
  done
}

verify_existing() {
  collect_source_paths
  [[ -d "$ARTIFACT_PATH" ]] || {
    echo "Missing sealed cut-analysis XCFramework: $ARTIFACT_PATH" >&2
    exit 1
  }
  [[ -f "$SOURCE_LOCK" && -f "$PROFILE_LOCK" && -f "$BINARY_LOCK" ]] || {
    echo "Missing cut-analysis source, profile or binary hash lock." >&2
    exit 1
  }

  verify_metadata
  verify_lock_file_sets
  (
    cd "$REPOSITORY_ROOT"
    shasum -a 256 -c "$SOURCE_LOCK"
    shasum -a 256 -c "$PROFILE_LOCK"
  )
  (
    cd "$OUTPUT_DIRECTORY"
    shasum -a 256 -c "$(basename "$BINARY_LOCK")"
  )
  verify_embedded_metadata
  verify_slice "$ARTIFACT_PATH" ios-arm64 arm64-apple-ios
  verify_slice "$ARTIFACT_PATH" ios-arm64-simulator arm64-apple-ios-simulator
  verify_slice "$ARTIFACT_PATH" macos-arm64 arm64-apple-macos
  verify_binary_consumer iphoneos arm64-apple-ios18.0 "$ARTIFACT_PATH/ios-arm64"
  verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$ARTIFACT_PATH/ios-arm64-simulator"
  verify_binary_consumer macosx arm64-apple-macos15.0 "$ARTIFACT_PATH/macos-arm64"

  printf 'VERIFIED_XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
  printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
  printf 'SOURCE_REVISION=%s\n' "$LOCKED_SOURCE_REVISION"
  printf 'SOURCE_SET_SHA256=%s\n' "$SOURCE_SET_SHA256"
  printf 'PROFILE_SHA256=%s\n' "$PROFILE_SHA256"
}

if (( VERIFY_EXISTING )); then
  verify_existing
  exit 0
fi

collect_source_paths
SOURCE_REVISION="$(git -C "$REPOSITORY_ROOT" rev-parse HEAD)"
require_annotated_tag_at_revision "$CONTRACT_TAG" "$SOURCE_REVISION"
verify_frozen_inputs "$SOURCE_REVISION"
compute_input_hashes

for output_path in "$ARTIFACT_PATH" "$SOURCE_LOCK" "$PROFILE_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
  if [[ -e "$output_path" ]]; then
    echo "Refusing to overwrite an existing cut-analysis artifact or lock: $output_path" >&2
    exit 1
  fi
done

mkdir -p "$OUTPUT_DIRECTORY"
source "$IOS_ROOT/Scripts/build_lock.sh"
taption_build_lock_acquire

SCRATCH_DIRECTORY="$(mktemp -d "$OUTPUT_DIRECTORY/.${MODULE_NAME}.work.XXXXXX")"
SCRATCH_ARTIFACT="$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework"
SCRATCH_SOURCE_LOCK="$SCRATCH_DIRECTORY/$(basename "$SOURCE_LOCK")"
SCRATCH_PROFILE_LOCK="$SCRATCH_DIRECTORY/$(basename "$PROFILE_LOCK")"
SCRATCH_BINARY_LOCK="$SCRATCH_DIRECTORY/$(basename "$BINARY_LOCK")"
SCRATCH_METADATA="$SCRATCH_DIRECTORY/$(basename "$METADATA_PATH")"

cleanup() {
  local exit_code=$?
  if (( PUBLISH_STARTED && ! PUBLISH_SUCCEEDED )); then
    rm -rf "$ARTIFACT_PATH" || true
    rm -f "$SOURCE_LOCK" "$PROFILE_LOCK" "$BINARY_LOCK" "$METADATA_PATH" || true
  fi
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
  /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.cut-analysis-kit" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string $minimum_os_version" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string $platform_name" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractVersion string $CONTRACT_VERSION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitContractTag string $CONTRACT_TAG" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceRevision string $SOURCE_REVISION" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitSourceSetSHA256 string $SOURCE_SET_SHA256" "$plist_path"
  /usr/libexec/PlistBuddy -c "Add :TaptionCutAnalysisKitProfileSHA256 string $PROFILE_SHA256" "$plist_path"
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
  local module_directory="$framework_path/Modules/$MODULE_NAME.swiftmodule"
  local sdk_path

  sdk_path="$(xcrun --sdk "$sdk_name" --show-sdk-path)"
  mkdir -p "$module_directory"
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
    -emit-module-path "$module_directory/$module_triple.swiftmodule" \
    -emit-module-interface-path "$module_directory/$module_triple.swiftinterface" \
    -emit-api-descriptor-path "$module_directory/$module_triple.api.json" \
    -o "$framework_path/$MODULE_NAME" \
    -Xlinker -install_name \
    -Xlinker "@rpath/$MODULE_NAME.framework/$MODULE_NAME" \
    "${SOURCE_FILES[@]}"

  verify_slice "$SCRATCH_DIRECTORY" "$slice_name" "$module_triple"
}

compile_slice iphoneos arm64-apple-ios18.0 arm64-apple-ios iPhoneOS ios-device 18.0
compile_slice iphonesimulator arm64-apple-ios18.0-simulator arm64-apple-ios-simulator iPhoneSimulator ios-simulator 18.0
compile_slice macosx arm64-apple-macos15.0 arm64-apple-macos MacOSX macos 15.0

xcodebuild -create-xcframework \
  -framework "$SCRATCH_DIRECTORY/ios-device/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/ios-simulator/$MODULE_NAME.framework" \
  -framework "$SCRATCH_DIRECTORY/macos/$MODULE_NAME.framework" \
  -output "$SCRATCH_ARTIFACT"

plutil -lint "$SCRATCH_ARTIFACT/Info.plist" >/dev/null
verify_slice "$SCRATCH_ARTIFACT" ios-arm64 arm64-apple-ios
verify_slice "$SCRATCH_ARTIFACT" ios-arm64-simulator arm64-apple-ios-simulator
verify_slice "$SCRATCH_ARTIFACT" macos-arm64 arm64-apple-macos

verify_binary_consumer iphoneos arm64-apple-ios18.0 "$SCRATCH_ARTIFACT/ios-arm64"
verify_binary_consumer iphonesimulator arm64-apple-ios18.0-simulator "$SCRATCH_ARTIFACT/ios-arm64-simulator"
verify_binary_consumer macosx arm64-apple-macos15.0 "$SCRATCH_ARTIFACT/macos-arm64"

(
  cd "$REPOSITORY_ROOT"
  shasum -a 256 "${SOURCE_PATHS[@]}"
) > "$SCRATCH_SOURCE_LOCK"
(
  cd "$REPOSITORY_ROOT"
  shasum -a 256 "$PROFILE_RELATIVE"
) > "$SCRATCH_PROFILE_LOCK"
(
  cd "$SCRATCH_DIRECTORY"
  find "$MODULE_NAME.xcframework" -type f -print \
    | LC_ALL=C sort \
    | while IFS= read -r artifact_file; do
        shasum -a 256 "$artifact_file"
      done
) > "$SCRATCH_BINARY_LOCK"

plutil -create xml1 "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :ModuleName string $MODULE_NAME" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :ContractVersion string $CONTRACT_VERSION" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :ContractTag string $CONTRACT_TAG" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :SourceRevision string $SOURCE_REVISION" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :SourceSetSHA256 string $SOURCE_SET_SHA256" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :ProfileSHA256 string $PROFILE_SHA256" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :SourceLockFile string $(basename "$SOURCE_LOCK")" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :ProfileLockFile string $(basename "$PROFILE_LOCK")" "$SCRATCH_METADATA"
/usr/libexec/PlistBuddy -c "Add :BinaryLockFile string $(basename "$BINARY_LOCK")" "$SCRATCH_METADATA"
plutil -lint "$SCRATCH_METADATA" >/dev/null

for output_path in "$ARTIFACT_PATH" "$SOURCE_LOCK" "$PROFILE_LOCK" "$BINARY_LOCK" "$METADATA_PATH"; do
  [[ ! -e "$output_path" ]] || {
    echo "Refusing to overwrite an artifact created during this build: $output_path" >&2
    exit 1
  }
done

PUBLISH_STARTED=1
mv "$SCRATCH_ARTIFACT" "$ARTIFACT_PATH"
mv "$SCRATCH_SOURCE_LOCK" "$SOURCE_LOCK"
mv "$SCRATCH_PROFILE_LOCK" "$PROFILE_LOCK"
mv "$SCRATCH_BINARY_LOCK" "$BINARY_LOCK"
mv "$SCRATCH_METADATA" "$METADATA_PATH"

verify_existing
PUBLISH_SUCCEEDED=1

printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'CONTRACT_TAG=%s\n' "$CONTRACT_TAG"
printf 'SOURCE_REVISION=%s\n' "$SOURCE_REVISION"
printf 'SOURCE_SET_SHA256=%s\n' "$SOURCE_SET_SHA256"
printf 'PROFILE_SHA256=%s\n' "$PROFILE_SHA256"
