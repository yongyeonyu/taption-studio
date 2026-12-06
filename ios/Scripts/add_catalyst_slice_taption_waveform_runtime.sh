#!/usr/bin/env bash
set -euo pipefail

# Adds an arm64 Mac Catalyst slice to the sealed TaptionWaveformRuntime.xcframework.
#
# The slice is compiled from the same locked sources and carries the same
# contract version and policy-source revision as the sealed slices. The three
# existing slices are copied, not rebuilt, and compared file by file before the
# artifact is replaced; only the XCFramework Info.plist and the new slice enter
# the binary lock as changes.
#
# A Catalyst app embeds and signs the framework as a macOS bundle, so this slice
# uses the versioned (Versions/A) layout.

IOS_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPOSITORY_ROOT="$(cd "$IOS_ROOT/.." && pwd)"
MODULE_NAME="TaptionWaveformRuntime"
OUTPUT_DIRECTORY="$IOS_ROOT/Packages/TaptionCoreEngine/Binaries"
ARTIFACT_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.xcframework"
SOURCE_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.sources.sha256"
BINARY_LOCK="$OUTPUT_DIRECTORY/$MODULE_NAME.binary.sha256"
METADATA_PATH="$OUTPUT_DIRECTORY/$MODULE_NAME.lock.plist"
SLICE="ios-arm64-maccatalyst"
TARGET_TRIPLE="arm64-apple-ios18.0-macabi"
MODULE_TRIPLE="arm64-apple-ios-macabi"
EXISTING_SLICES=(ios-arm64 ios-arm64-simulator macos-arm64)

[[ -d "$ARTIFACT_PATH" && -f "$SOURCE_LOCK" && -f "$BINARY_LOCK" && -f "$METADATA_PATH" ]] || {
  echo "Missing sealed waveform runtime or its locks." >&2
  exit 1
}
[[ ! -e "$ARTIFACT_PATH/$SLICE" ]] || {
  echo "The sealed waveform runtime already has a Catalyst slice." >&2
  exit 1
}

# The sealed state must be intact before anything is added to it.
( cd "$REPOSITORY_ROOT" && shasum -a 256 -c "$SOURCE_LOCK" >/dev/null )
( cd "$OUTPUT_DIRECTORY" && shasum -a 256 -c "$(basename "$BINARY_LOCK")" >/dev/null )

CONTRACT_VERSION="$(/usr/libexec/PlistBuddy -c 'Print :ContractVersion' "$METADATA_PATH")"
POLICY_SOURCE_REVISION="$(/usr/libexec/PlistBuddy -c 'Print :PolicySourceRevision' "$METADATA_PATH")"
SOURCE_FILES=()
while IFS= read -r relative_path; do
  SOURCE_FILES+=("$REPOSITORY_ROOT/$relative_path")
done < <(awk '{ print $2 }' "$SOURCE_LOCK")

SCRATCH_DIRECTORY="$(mktemp -d "${TMPDIR:-/tmp}/${MODULE_NAME}.catalyst.XXXXXX")"
source "$IOS_ROOT/Scripts/build_lock.sh"
cleanup() {
  local exit_code=$?
  rm -rf "$SCRATCH_DIRECTORY" || true
  taption_build_lock_release || true
  return "$exit_code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

framework_path="$SCRATCH_DIRECTORY/catalyst/$MODULE_NAME.framework"
version_root="$framework_path/Versions/A"
module_dir="$version_root/Modules/$MODULE_NAME.swiftmodule"
info_plist="$version_root/Resources/Info.plist"
mkdir -p "$module_dir" "$version_root/Resources"

plutil -create xml1 "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string $MODULE_NAME" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string com.taption.waveform-runtime" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleName string $MODULE_NAME" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string FMWK" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $CONTRACT_VERSION" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string 1" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :MinimumOSVersion string 18.0" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms array" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleSupportedPlatforms:0 string MacOSX" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :TaptionWaveformRuntimeContractVersion string $CONTRACT_VERSION" "$info_plist"
/usr/libexec/PlistBuddy -c "Add :TaptionWaveformRuntimePolicySourceRevision string $POLICY_SOURCE_REVISION" "$info_plist"

sdk_path="$(xcrun --sdk macosx --show-sdk-path)"
xcrun --sdk macosx swiftc \
  -parse-as-library \
  -target "$TARGET_TRIPLE" \
  -sdk "$sdk_path" \
  -language-mode 6 \
  -O \
  -enable-library-evolution \
  -emit-library \
  -emit-module \
  -module-name "$MODULE_NAME" \
  -emit-module-path "$module_dir/$MODULE_TRIPLE.swiftmodule" \
  -emit-module-interface-path "$module_dir/$MODULE_TRIPLE.swiftinterface" \
  -emit-api-descriptor-path "$module_dir/$MODULE_TRIPLE.api.json" \
  -o "$version_root/$MODULE_NAME" \
  -Xlinker -install_name \
  -Xlinker "@rpath/$MODULE_NAME.framework/Versions/A/$MODULE_NAME" \
  "${SOURCE_FILES[@]}"

ln -s A "$framework_path/Versions/Current"
ln -s "Versions/Current/$MODULE_NAME" "$framework_path/$MODULE_NAME"
ln -s Versions/Current/Modules "$framework_path/Modules"
ln -s Versions/Current/Resources "$framework_path/Resources"

framework_arguments=()
for slice in "${EXISTING_SLICES[@]}"; do
  mkdir -p "$SCRATCH_DIRECTORY/$slice"
  cp -R "$ARTIFACT_PATH/$slice/$MODULE_NAME.framework" "$SCRATCH_DIRECTORY/$slice/"
  framework_arguments+=(-framework "$SCRATCH_DIRECTORY/$slice/$MODULE_NAME.framework")
done

taption_build_lock_acquire
xcodebuild -create-xcframework \
  "${framework_arguments[@]}" \
  -framework "$framework_path" \
  -output "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework"

for slice in "${EXISTING_SLICES[@]}"; do
  diff -r "$ARTIFACT_PATH/$slice" "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework/$slice"
done
[[ -d "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework/$SLICE/$MODULE_NAME.framework" ]] || {
  echo "Missing Catalyst framework slice." >&2
  exit 1
}

rm -rf "$ARTIFACT_PATH"
cp -R "$SCRATCH_DIRECTORY/$MODULE_NAME.xcframework" "$ARTIFACT_PATH"
(
  cd "$OUTPUT_DIRECTORY"
  find "$MODULE_NAME.xcframework" -type f -print \
    | LC_ALL=C sort \
    | while IFS= read -r artifact_file; do
        shasum -a 256 "$artifact_file"
      done
) > "$BINARY_LOCK"

printf 'XCFRAMEWORK=%s\n' "$ARTIFACT_PATH"
printf 'ADDED_SLICE=%s\n' "$SLICE"
printf 'CONTRACT_VERSION=%s\n' "$CONTRACT_VERSION"
printf 'POLICY_SOURCE_REVISION=%s\n' "$POLICY_SOURCE_REVISION"
